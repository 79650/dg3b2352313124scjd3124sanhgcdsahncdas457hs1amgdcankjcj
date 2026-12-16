-- Qustah · Event Spy
-- Finds the requests the game sends the server through startevent (like "trainkenmaster", "arenateleport", "spin"),
-- two ways:
--   1. Read: decompiles the game's client scripts and lists every FireServer("...") / InvokeServer("...") with a
--      text first argument, by script (startevent ones first). Needs decompile() on the executor.
--   2. Watch: while it runs, writes down every FireServer / InvokeServer the game itself makes (not executor
--      scripts), with its arguments; press the game's buttons (mentor, training, teleports...) to see theirs.
--      Needs hookmetamethod on the executor. The constant "fixmouse" / "key" traffic of combat.update is left out.
-- The report goes to the console, the clipboard and QustahSpy/events.txt. F8 copies it again, F7 stops watching.

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local StarterGui = game:GetService("StarterGui")
local player = Players.LocalPlayer

local env = getgenv and getgenv() or _G
if env.QustahEventSpy then pcall(env.QustahEventSpy.Stop) end
local spy = { running = true, connections = {} }
env.QustahEventSpy = spy

local filePath = "QustahSpy/events.txt"
local quiet = { fixmouse = true, key = true, mouse1 = true, mouse2 = true }   -- combat.update's steady traffic

local function notify(text)
    pcall(function() StarterGui:SetCore("SendNotification", { Title = "Event Spy", Text = text, Duration = 5 }) end)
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
local function noteCall(remote, method, args)
    local first = args[1]
    if type(first) == "string" and quiet[first] then return end
    local shown = {}
    for i = 1, math.min(#args, 6) do shown[i] = fmt(args[i]) end
    local name = remote.Name
    local key = name .. ":" .. method .. "(" .. (type(first) == "string" and string.format("%q", first) or typeof(first)) .. ")"
    local entry = calls[key]
    if entry then entry.count += 1 return end
    entry = { count = 1, first = os.clock() - started, example = string.format("%s:%s(%s)", remote:GetFullName(), method, table.concat(shown, ", ")) }
    calls[key] = entry
    callOrder[#callOrder + 1] = key
    print(string.format("[Event Spy] %.1f s  %s", entry.first, entry.example))
    save()
end
local hooked = false
if hookmetamethod and getnamecallmethod then
    local old
    old = hookmetamethod(game, "__namecall", function(self, ...)
        if spy.running and not (checkcaller and checkcaller()) then
            pcall(function(...)
                local method = getnamecallmethod()
                if (method == "FireServer" or method == "InvokeServer") and typeof(self) == "Instance" then
                    local args = table.pack(...)
                    task.defer(noteCall, self, method, args)
                end
            end, ...)
        end
        return old(self, ...)
    end)
    spy.unhook = function() pcall(hookmetamethod, game, "__namecall", old) end
    hooked = true
end

----- the report -----
function report()
    local lines = { "Qustah Event Spy", "PlaceId " .. game.PlaceId .. " - " .. os.date("%Y-%m-%d %H:%M:%S"), "" }
    lines[#lines + 1] = string.format("===== Seen while watching (%d)%s", #callOrder, hooked and "" or " - no hookmetamethod here")
    for _, key in ipairs(callOrder) do
        local e = calls[key]
        lines[#lines + 1] = string.format("  x%-3d %6.1f s  %s", e.count, e.first, e.example)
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
    return table.concat(lines, "\n")
end

----- keys -----
spy.connections[#spy.connections + 1] = UserInputService.InputBegan:Connect(function(input, typing)
    if typing then return end
    if input.KeyCode == Enum.KeyCode.F8 then
        local text = report()
        if setclipboard then setclipboard(text) notify("Copied") else print(text) end
    elseif input.KeyCode == Enum.KeyCode.F7 then
        spy.Stop()
    end
end)
function spy.Stop()
    if not spy.running then return end
    spy.running = false
    for _, c in ipairs(spy.connections) do pcall(function() c:Disconnect() end) end
    if spy.unhook then spy.unhook() end
    local text = report()
    pcall(function() if writefile then writefile(filePath, text) end end)
    if setclipboard then pcall(setclipboard, text) end
    notify("Stopped - report copied")
    if env.QustahEventSpy == spy then env.QustahEventSpy = nil end
end

notify(hooked and "Watching - press the game's buttons - F8 copy - F7 stop" or "No hookmetamethod: reading scripts only")
task.spawn(function()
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
