-- Qustah · Event Spy
-- Finds the requests the game sends the server through startevent (like "trainkenmaster", "arenateleport", "spin"),
-- two ways:
--   1. Read: decompiles the game's client scripts and lists every FireServer("...") / InvokeServer("...") with a
--      text first argument, by script (startevent ones first). Needs decompile() on the executor.
--   2. Watch: while it runs, writes down every FireServer / InvokeServer the game itself makes (not executor
--      scripts), with its arguments; press the game's buttons (mentor, training, teleports...) to see theirs.
--      Needs hookmetamethod on the executor. The constant "fixmouse" / "key" traffic of combat.update is left out.
--      Each call also shows which script sent it (getcallingscript) and a ready-to-run line that sends it again.
--   3. HTTP: every HttpGet / HttpPost / request() made while it runs (by the game or by executor scripts), with its URL.
--   4. Memory: searches what the game has loaded (getgc) for the words below (or getgenv().QustahSpyWords): texts in
--      tables, function names and function constants, with the script each one comes from.
-- The report goes to the console, the clipboard and QustahSpy/events.txt. F8 copies it again, F6 searches the memory
-- again, F7 stops watching.

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local StarterGui = game:GetService("StarterGui")
local player = Players.LocalPlayer

local env = getgenv and getgenv() or _G
if env.QustahEventSpy then pcall(env.QustahEventSpy.Stop) end
local spy = { running = true, connections = {} }
env.QustahEventSpy = spy

local filePath = "QustahSpy/events.txt"
local memoryWords = env.QustahSpyWords or { "addtwitter", "twitter" }
local quiet = { fixmouse = true, key = true, mouse1 = true, mouse2 = true }   -- combat.update's steady traffic

local function notify(text)
    pcall(function() StarterGui:SetCore("SendNotification", { Title = "Event Spy", Text = text, Duration = 5 }) end)
end
-- ur name out of everything written
local function clean(text)
    text = tostring(text):gsub(player.Name, "<you>")
    if player.DisplayName ~= player.Name then text = text:gsub(player.DisplayName, "<you>") end
    return (text:gsub(tostring(player.UserId), "<id>"))
end
-- a Lua expression that gives the value back (for the ready-to-run lines)
local function lua(v, depth)
    depth = depth or 0
    local t = typeof(v)
    if t == "string" then return string.format("%q", v) end
    if t == "number" or t == "boolean" or t == "nil" then return tostring(v) end
    if t == "Instance" then
        if v == player then return 'game:GetService("Players").LocalPlayer' end
        local names, object = {}, v
        while object and object.Parent and object.Parent ~= game do
            if object == player then
                table.insert(names, 1, 'game:GetService("Players").LocalPlayer')
                return table.concat(names, "")
            end
            table.insert(names, 1, string.format("[%q]", object.Name))
            object = object.Parent
        end
        if not (object and object.Parent == game) then return "nil --[[ " .. v.Name .. " is not in the game ]]" end
        table.insert(names, 1, string.format('game:GetService("%s")', object.ClassName))
        return table.concat(names, "")
    end
    if t == "Vector3" then return string.format("Vector3.new(%s, %s, %s)", v.X, v.Y, v.Z) end
    if t == "Vector2" then return string.format("Vector2.new(%s, %s)", v.X, v.Y) end
    if t == "CFrame" then return "CFrame.new(" .. table.concat({ v:GetComponents() }, ", ") .. ")" end
    if t == "Color3" then return string.format("Color3.new(%s, %s, %s)", v.R, v.G, v.B) end
    if t == "EnumItem" then return tostring(v) end
    if t == "table" then
        if depth > 3 then return "{ --[[ deeper ]] }" end
        local parts = {}
        for k, x in pairs(v) do
            local key = type(k) == "string" and k:match("^[%a_][%w_]*$") and k or ("[" .. lua(k, depth + 1) .. "]")
            parts[#parts + 1] = key .. " = " .. lua(x, depth + 1)
        end
        return "{ " .. table.concat(parts, ", ") .. " }"
    end
    return "nil --[[ " .. t .. " ]]"
end
local function fmt(v)
    local t = typeof(v)
    if t == "string" then return string.format("%q", v) end
    if t == "Instance" then return v:GetFullName() end
    if t == "Vector3" then return string.format("Vector3(%.1f, %.1f, %.1f)", v.X, v.Y, v.Z) end
    if t == "CFrame" then local p = v.Position return string.format("CFrame(%.1f, %.1f, %.1f)", p.X, p.Y, p.Z) end
    if t == "table" then
        local parts, n = {}, 0
        for k, x in pairs(v) do
            n += 1
            if n > 6 then parts[#parts + 1] = "..." break end
            parts[#parts + 1] = tostring(k) .. "=" .. fmt(x)
        end
        return "{" .. table.concat(parts, ", ") .. "}"
    end
    return tostring(v)
end

----- 1. Read the scripts -----
local found = {}                                -- "name" -> { scripts = { path = true }, startevent = bool }
local foundOrder = {}
local scanned, failed = 0, 0
local function scan()
    local decompiler = decompile or (syn and syn.decompile)
    if not decompiler then return "no decompile() here: only watching" end
    local seen, list = {}, {}
    local function add(s)
        if typeof(s) == "Instance" and (s:IsA("LocalScript") or s:IsA("ModuleScript")) and not seen[s] then
            seen[s] = true
            list[#list + 1] = s
        end
    end
    if getscripts then for _, s in ipairs(getscripts()) do add(s) end end
    if getloadedmodules then for _, s in ipairs(getloadedmodules()) do add(s) end end
    for _, s in ipairs(game:GetDescendants()) do add(s) end
    for index, s in ipairs(list) do
        local ok, source = pcall(decompiler, s)
        if ok and type(source) == "string" then
            scanned += 1
            local usesStart = source:find("startevent", 1, true) ~= nil
            local path = s.Parent and s:GetFullName() or ("nil." .. s.Name)
            for method, name in source:gmatch(":(%a+Server)%(%s*\"([^\"]+)\"") do
                if method == "FireServer" or method == "InvokeServer" then
                    local entry = found[name]
                    if not entry then
                        entry = { scripts = {}, startevent = false }
                        found[name] = entry
                        foundOrder[#foundOrder + 1] = name
                    end
                    entry.scripts[path] = true
                    entry.startevent = entry.startevent or usesStart
                end
            end
        else
            failed += 1
        end
        if index % 20 == 0 then task.wait() end
    end
    return nil
end

----- 2. Watch the calls -----
local calls, callOrder = {}, {}                 -- key -> { count, first, example }
local started = os.clock()
local report
local saveQueued = false
local function save()
    if saveQueued then return end
    saveQueued = true
    task.delay(1, function()
        saveQueued = false
        local text = report()
        pcall(function()
            if not writefile then return end
            if makefolder and isfolder and not isfolder("QustahSpy") then makefolder("QustahSpy") end
            writefile(filePath, text)
        end)
        if setclipboard then pcall(setclipboard, text) end
    end)
end
local function noteCall(remote, method, args, caller)
    local first = args[1]
    if type(first) == "string" and quiet[first] then return end
    local shown, code = {}, {}
    for i = 1, math.min(args.n or #args, 6) do shown[i] = fmt(args[i]) end
    for i = 1, args.n or #args do code[i] = lua(args[i]) end
    local name = remote.Name
    local key = name .. ":" .. method .. "(" .. (type(first) == "string" and string.format("%q", first) or typeof(first)) .. ")"
    local from = "unknown script"
    if typeof(caller) == "Instance" then
        local ok, full = pcall(function() return caller:GetFullName() end)
        from = ok and full or caller.Name
    end
    local entry = calls[key]
    if entry then
        entry.count += 1
        if not entry.callers[from] then
            entry.callers[from] = true
            entry.callerOrder[#entry.callerOrder + 1] = from
        end
        return
    end
    entry = {
        count = 1,
        first = os.clock() - started,
        example = string.format("%s:%s(%s)", remote:GetFullName(), method, table.concat(shown, ", ")),
        code = lua(remote) .. ":" .. method .. "(" .. table.concat(code, ", ") .. ")",
        callers = { [from] = true },
        callerOrder = { from },
    }
    calls[key] = entry
    callOrder[#callOrder + 1] = key
    print(clean(string.format("[Event Spy] %.1f s  %s  <- %s", entry.first, entry.example, from)))
    save()
end

----- 3. HTTP -----
local httpLog = {}
local function noteHttp(kind, method, url, byExecutor)
    if #httpLog >= 300 then return end
    httpLog[#httpLog + 1] = string.format("%6.1f s  %-8s %-5s %s%s", os.clock() - started, kind, method, tostring(url),
        byExecutor and "   [executor script]" or "   [game]")
    save()
end
local httpHooks = {}
if hookfunction then
    local wrap = newcclosure or function(f) return f end
    for _, name in ipairs({ "request", "http_request" }) do
        local fn = rawget(env, name) or (getfenv and getfenv()[name])
        if type(fn) == "function" and not httpHooks[fn] then
            local old
            old = hookfunction(fn, wrap(function(options, ...)
                if spy.running and type(options) == "table" then
                    pcall(noteHttp, name, tostring(options.Method or "GET"), options.Url, true)
                end
                return old(options, ...)
            end))
            httpHooks[fn] = old
        end
    end
end
local hooked = false
if hookmetamethod and getnamecallmethod then
    local old
    local httpMethods = { HttpGet = true, HttpGetAsync = true, HttpPost = true, HttpPostAsync = true, GetAsync = true, PostAsync = true, RequestAsync = true }
    old = hookmetamethod(game, "__namecall", function(self, ...)
        if spy.running then
            pcall(function(...)
                local method = getnamecallmethod()
                if method == "FireServer" or method == "InvokeServer" then
                    if typeof(self) == "Instance" and not (checkcaller and checkcaller()) then
                        local args = table.pack(...)
                        local caller = getcallingscript and getcallingscript() or nil
                        task.defer(noteCall, self, method, args, caller)
                    end
                elseif httpMethods[method] then
                    local first = ...
                    local url = type(first) == "table" and first.Url or first
                    task.defer(noteHttp, method, method:find("Post") and "POST" or "GET", url, checkcaller and checkcaller())
                end
            end, ...)
        end
        return old(self, ...)
    end)
    spy.unhook = function() pcall(hookmetamethod, game, "__namecall", old) end
    hooked = true
end

----- 4. Memory -----
local memory = {}                               -- word -> list of hit lines
local memoryNote = nil
local function scriptOf(fn)
    local ok, fenv = pcall(getfenv, fn)
    local s = ok and type(fenv) == "table" and rawget(fenv, "script")
    if typeof(s) == "Instance" then
        local okN, full = pcall(function() return s:GetFullName() end)
        return okN and full or s.Name
    end
    local okS, source = pcall(debug.info, fn, "s")
    return okS and source or "?"
end
local function searchMemory()
    if not getgc then memoryNote = "no getgc() here" return end
    table.clear(memory)
    local words = {}
    for _, w in ipairs(memoryWords) do
        words[#words + 1] = w:lower()
        memory[w] = {}
    end
    local function hit(i, line)
        local list = memory[memoryWords[i]]
        if #list < 150 then list[#list + 1] = line end
    end
    local function look(text, i)
        return type(text) == "string" and #text < 2000 and text:lower():find(words[i], 1, true) ~= nil
    end
    local ok, all = pcall(getgc, true)
    if not ok or type(all) ~= "table" then memoryNote = "getgc failed" return end
    for n, object in ipairs(all) do
        local t = type(object)
        if t == "function" then
            local okN, fname = pcall(debug.info, object, "n")
            local okC, consts = false, nil
            if debug.getconstants then okC, consts = pcall(debug.getconstants, object) end
            for i in ipairs(words) do
                if okN and look(fname, i) then hit(i, "function " .. fname .. "  in " .. scriptOf(object)) end
                if okC and type(consts) == "table" then
                    for _, c in pairs(consts) do
                        if look(c, i) then
                            hit(i, string.format("constant %q  in function %s of %s", c, okN and fname ~= "" and fname or "(anonymous)", scriptOf(object)))
                            break
                        end
                    end
                end
            end
        elseif t == "table" then
            pcall(function()
                for k, v in next, object do
                    for i in ipairs(words) do
                        if look(k, i) then hit(i, string.format("table key %q = %s", k, fmt(v))) end
                        if look(v, i) then hit(i, string.format("table value %q (key %s)", v, fmt(k))) end
                    end
                end
            end)
        end
        if n % 2000 == 0 then task.wait() end
    end
    memoryNote = string.format("%d objects searched", #all)
end

----- the report -----
function report()
    local lines = { "Qustah Event Spy", "PlaceId " .. game.PlaceId .. " - " .. os.date("%Y-%m-%d %H:%M:%S"), "" }
    lines[#lines + 1] = string.format("===== Seen while watching (%d)%s", #callOrder, hooked and "" or " - no hookmetamethod here")
    for _, key in ipairs(callOrder) do
        local e = calls[key]
        lines[#lines + 1] = string.format("  x%-3d %6.1f s  %s", e.count, e.first, e.example)
        lines[#lines + 1] = "          from: " .. table.concat(e.callerOrder, ", ")
        lines[#lines + 1] = "          again: " .. e.code
    end
    lines[#lines + 1] = ""
    lines[#lines + 1] = string.format("===== HTTP (%d)", #httpLog)
    for _, line in ipairs(httpLog) do lines[#lines + 1] = "  " .. line end
    lines[#lines + 1] = ""
    lines[#lines + 1] = "===== Memory (" .. (memoryNote or "searching...") .. ")"
    for _, w in ipairs(memoryWords) do
        local list = memory[w] or {}
        lines[#lines + 1] = string.format("  -- %q: %d", w, #list)
        for _, line in ipairs(list) do lines[#lines + 1] = "    " .. line end
    end
    lines[#lines + 1] = ""
    lines[#lines + 1] = string.format("===== In the scripts (%d names, %d scripts read, %d not readable)", #foundOrder, scanned, failed)
    local sorted = table.clone(foundOrder)
    table.sort(sorted, function(a, b)
        if found[a].startevent ~= found[b].startevent then return found[a].startevent end
        return a:lower() < b:lower()
    end)
    for _, name in ipairs(sorted) do
        local scripts = {}
        for path in pairs(found[name].scripts) do scripts[#scripts + 1] = path end
        table.sort(scripts)
        lines[#lines + 1] = string.format("  %-28s %s  <- %s", string.format("%q", name), found[name].startevent and "[startevent]" or "            ",
            table.concat(scripts, ", "))
    end
    return clean(table.concat(lines, "\n"))
end

----- keys -----
spy.connections[#spy.connections + 1] = UserInputService.InputBegan:Connect(function(input, typing)
    if typing then return end
    if input.KeyCode == Enum.KeyCode.F8 then
        local text = report()
        if setclipboard then setclipboard(text) notify("Copied") else print(text) end
    elseif input.KeyCode == Enum.KeyCode.F6 then
        notify("Searching memory...")
        task.spawn(function()
            searchMemory()
            save()
            notify("Memory searched - F8 copies")
        end)
    elseif input.KeyCode == Enum.KeyCode.F7 then
        spy.Stop()
    end
end)
function spy.Stop()
    if not spy.running then return end
    spy.running = false
    for _, c in ipairs(spy.connections) do pcall(function() c:Disconnect() end) end
    if spy.unhook then spy.unhook() end
    for fn, old in pairs(httpHooks) do pcall(hookfunction, fn, old) end
    local text = report()
    pcall(function() if writefile then writefile(filePath, text) end end)
    if setclipboard then pcall(setclipboard, text) end
    notify("Stopped - report copied")
    if env.QustahEventSpy == spy then env.QustahEventSpy = nil end
end

notify(hooked and "Watching - press the game's buttons - F8 copy - F6 memory - F7 stop" or "No hookmetamethod: reading scripts only")
task.spawn(function()
    searchMemory()
    local problem = scan()
    if problem then notify(problem) end
    local text = report()
    print(text)
    if setclipboard then pcall(setclipboard, text) end
    pcall(function()
        if not writefile then return end
        if makefolder and isfolder and not isfolder("QustahSpy") then makefolder("QustahSpy") end
        writefile(filePath, text)
    end)
    notify(string.format("Scripts read: %d names found - list copied", #foundOrder))
end)
