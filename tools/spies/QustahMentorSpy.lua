-- Qustah · Mentor Spy
-- Follows a whole mentor day, across teleports (the sensei fight is another place): run it once, do the trainings by
-- hand, it starts again by itself on every server you are sent to, until F7.
--   Log (QustahSpy/mentor_log.txt, one file for the whole day, each server under its own header):
--     your mission (currentmission: objective, text, min / max / time) as it changes,
--     your mentor values (statz.currentsensei, statz.senseifolder: progress, dailytrainings...),
--     what the game sends the server and what the server sends you (needs hookmetamethod),
--     what is added to / removed from your player, your character, workspace.Terrain.<you> and workspace.sensei
--     (training tools like pushup / aiming / deflecting, kunai targets...), values inside them (amt...),
--     the game's messages (Player.noti) and teleports.
--   Dump (QustahSpy/mentor_dump_<PlaceId>.txt, once per place): the workspace's top level, and the decompiled client
--     scripts of workspace.sensei, ReplicatedStorage.STORYMISSIONS and, on the sensei fight, of the whole map.
-- F8 copies the log. F7 stops it here and on the next servers.
-- autoCopy: the whole log is kept in your clipboard by itself, a second after each new line, before a teleport and on F7.
-- hookCalls: off by default, as hooking the game's calls stopped the mentor from giving a training (the server's
-- answer never came). true: what the game sends the server is written down too; turn it back off if a training
-- does not start.

local hookCalls = false
local autoCopy = true

local body = "local HOOK_CALLS, AUTO_COPY = " .. tostring(hookCalls) .. ", " .. tostring(autoCopy) .. "\n" .. [==========[
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local StarterGui = game:GetService("StarterGui")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
-- after a teleport the queued copy starts before the game has loaded and before LocalPlayer exists
if not game:IsLoaded() then game.Loaded:Wait() end
local player = Players.LocalPlayer
while not player do
    Players:GetPropertyChangedSignal("LocalPlayer"):Wait()
    player = Players.LocalPlayer
end

local env = getgenv and getgenv() or _G
if env.QustahMentorSpy then pcall(env.QustahMentorSpy.Stop, true) end
local spy = { running = true, connections = {} }
env.QustahMentorSpy = spy

local dir = "QustahSpy"
local logPath, stopPath, runPath = dir .. "/mentor_log.txt", dir .. "/mentor_spy.stop", dir .. "/mentor_spy_run.lua"
local fightPlace = 8184506020
local quietCalls = { fixmouse = true, key = true, mouse1 = true, mouse2 = true, takemovement2 = true }
local quietValues = { changestring = true }
pcall(function() if makefolder and isfolder and not isfolder(dir) then makefolder(dir) end end)

local function notify(text)
    pcall(function() StarterGui:SetCore("SendNotification", { Title = "Mentor Spy", Text = text, Duration = 5 }) end)
end
local function connect(signal, fn)
    local c = signal:Connect(function(...) if spy.running then pcall(fn, ...) end end)
    spy.connections[#spy.connections + 1] = c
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
            if n > 8 then parts[#parts + 1] = "..." break end
            parts[#parts + 1] = tostring(k) .. "=" .. fmt(x)
        end
        return "{" .. table.concat(parts, ", ") .. "}"
    end
    return tostring(v)
end
local function argsOf(args)
    local shown = {}
    for i = 1, math.min(args.n or #args, 8) do shown[i] = fmt(args[i]) end
    return table.concat(shown, ", ")
end
local function where(inst)
    local character = player.Character
    if character and (inst == character or inst:IsDescendantOf(character)) then
        return "[you]" .. (inst == character and "" or " " .. inst:GetFullName():sub(#character:GetFullName() + 2))
    end
    if inst == player or inst:IsDescendantOf(player) then return "Player." .. inst:GetFullName():sub(#player:GetFullName() + 2) end
    return (inst:GetFullName():gsub(player.Name, "<you>"))
end

----- the log: appended to one file for the whole day -----
local pending = {}
local function flush()
    if #pending == 0 then return false end
    local chunk = table.concat(pending, "\n") .. "\n"
    table.clear(pending)
    pcall(function()
        if appendfile and isfile and isfile(logPath) then appendfile(logPath, chunk)
        elseif writefile then writefile(logPath, ((isfile and isfile(logPath) and readfile(logPath)) or "") .. chunk) end
    end)
    return true
end
local function copyLog()
    if not (setclipboard and readfile) then return false end
    local ok, all = pcall(readfile, logPath)
    return ok and all and pcall(setclipboard, all) or false
end
-- writes what is waiting and, with autoCopy, puts the whole log in the clipboard
local function save()
    if flush() and AUTO_COPY then copyLog() end
end
local started = os.clock()
local function log(kind, message)
    if not spy.running then return end
    local line = string.format("%s %7.2f s  %-8s %s", os.date("%H:%M:%S"), os.clock() - started, kind, message)
    pending[#pending + 1] = line
    print("[Mentor Spy] " .. line)
end
task.spawn(function() while spy.running do task.wait(1) save() end end)
pending[#pending + 1] = ""
pending[#pending + 1] = string.format("===== %s  PlaceId %d%s", os.date("%Y-%m-%d %H:%M:%S"), game.PlaceId, game.PlaceId == fightPlace and "  (sensei fight)" or "")

local function ignored(inst)
    local folder = workspace:FindFirstChild("projectileparent")
    if folder and inst:IsDescendantOf(folder) then return true end
    return false
end

----- you -> server, server -> you -----
if not HOOK_CALLS then
    log("NOTE", "calls to the server not watched (hookCalls = false)")
elseif hookmetamethod and getnamecallmethod then
    local old
    -- (only looks: the call itself goes on untouched, the writing happens a moment later)
    local function watchCall(self, ...)
        if spy.running and not checkcaller() then
            local method = getnamecallmethod()
            if method == "FireServer" or method == "InvokeServer" then
                local args = table.pack(...)
                task.defer(function()
                    if type(args[1]) == "string" and quietCalls[args[1]] then return end
                    pcall(log, "SEND", string.format("%s:%s(%s)", where(self), method, argsOf(args)))
                end)
            end
        end
        return old(self, ...)
    end
    old = hookmetamethod(game, "__namecall", newcclosure and newcclosure(watchCall) or watchCall)
    spy.unhook = function() pcall(hookmetamethod, game, "__namecall", old) end
else
    log("NOTE", "no hookmetamethod: what the game sends the server is not seen")
end
local listened = setmetatable({}, { __mode = "k" })
local function listen(remote)
    if listened[remote] or not remote:IsA("RemoteEvent") then return end
    listened[remote] = true
    connect(remote.OnClientEvent, function(...) log("RECEIVE", string.format("%s(%s)", where(remote), argsOf(table.pack(...)))) end)
end
for _, root in ipairs({ player, ReplicatedStorage, workspace:FindFirstChild("sensei") }) do
    for _, d in ipairs(root:GetDescendants()) do listen(d) end
    connect(root.DescendantAdded, listen)
end
-- texts on screen (the mentor's dialogue, "come back when...", notifications)
local gui = player:FindFirstChildOfClass("PlayerGui") or player:WaitForChild("PlayerGui", 10)
if gui then
    local seenText = {}
    local function watchText(d)
        if not (d:IsA("TextLabel") or d:IsA("TextButton")) then return end
        connect(d:GetPropertyChangedSignal("Text"), function()
            local t = d.Text
            if t ~= "" and #t > 3 and not t:match("^[%d:%.%s/%%]+$") and seenText[d] ~= t then
                seenText[d] = t
                log("TEXT", string.format("%s = %q", d.Name, t))
            end
        end)
    end
    for _, d in ipairs(gui:GetDescendants()) do watchText(d) end
    connect(gui.DescendantAdded, watchText)
end

----- values -----
local hooked = setmetatable({}, { __mode = "k" })
local function hookValue(d)
    if hooked[d] or not d:IsA("ValueBase") or quietValues[d.Name] then return end
    hooked[d] = true
    local last = d.Value
    connect(d.Changed, function()
        local now = d.Value
        log("VALUE", string.format("%s: %s -> %s", where(d), fmt(last), fmt(now)))
        last = now
    end)
end
local function watchTree(root, logAdds)
    hookValue(root)
    for _, d in ipairs(root:GetDescendants()) do hookValue(d) end
    connect(root.DescendantAdded, function(d)
        hookValue(d)
        if logAdds and not d:IsA("GuiObject") and not d:IsA("LayerCollector") then
            log("ADDED", string.format("%s [%s]%s", where(d), d.ClassName, d:IsA("ValueBase") and ("  = " .. fmt(d.Value)) or ""))
        end
    end)
    if logAdds then
        connect(root.DescendantRemoving, function(d)
            if not d:IsA("GuiObject") and not d:IsA("LayerCollector") then log("REMOVED", string.format("%s [%s]", where(d), d.ClassName)) end
        end)
    end
end
for _, child in ipairs(player:GetChildren()) do
    if not child:IsA("PlayerGui") and not child:IsA("PlayerScripts") then watchTree(child, true) end
end
connect(player.ChildAdded, function(child) if not child:IsA("PlayerGui") then watchTree(child, true) log("ADDED", "Player." .. child.Name .. " [" .. child.ClassName .. "]") end end)
if player.Character then watchTree(player.Character, true) end
connect(player.CharacterAdded, function(c) log("NOTE", "new character") watchTree(c, true) end)
-- the mission object: every value inside it (min / max / time / text...) as it changes
local currentWatched
local function watchMission()
    local cm = player:FindFirstChild("currentmission")
    local mission = cm and cm.Value
    if mission and mission ~= currentWatched then
        currentWatched = mission
        local parts = {}
        for _, d in ipairs(mission:GetDescendants()) do
            if d:IsA("ValueBase") then parts[#parts + 1] = d.Name .. "=" .. fmt(d.Value) end
        end
        log("MISSION", mission:GetFullName() .. "  " .. table.concat(parts, ", "))
        watchTree(mission, true)
    end
end
task.spawn(function() while spy.running do watchMission() task.wait(0.25) end end)
-- training things outside you: workspace.Terrain.<you> (kunai targets) and workspace.sensei
local function watchOutside(name)
    local function attach(f) if f then watchTree(f, true) log("NOTE", "watching " .. where(f)) end end
    if name == "terrain" then
        attach(workspace.Terrain:FindFirstChild(player.Name))
        connect(workspace.Terrain.ChildAdded, function(c) if c.Name == player.Name then attach(c) end end)
    else
        attach(workspace:FindFirstChild(name))
    end
end
watchOutside("terrain")
watchOutside("sensei")
-- top-level things that come and go in the workspace (a training area, the fight arena...)
connect(workspace.ChildAdded, function(c) if not ignored(c) and not Players:GetPlayerFromCharacter(c) then log("ADDED", "Workspace." .. c.Name .. " [" .. c.ClassName .. "]") end end)
connect(workspace.ChildRemoved, function(c) if not Players:GetPlayerFromCharacter(c) then log("REMOVED", "Workspace." .. c.Name .. " [" .. c.ClassName .. "]") end end)
connect(player.OnTeleport, function(state, placeId) log("TELEPORT", tostring(state) .. " -> " .. tostring(placeId)) save() end)

----- the dump: once per place -----
task.spawn(function()
    local dumpPath = dir .. "/mentor_dump_" .. game.PlaceId .. ".txt"
    if isfile and isfile(dumpPath) then return end
    task.wait(5)
    local decompiler = decompile or (syn and syn.decompile)
    local lines = { "Mentor dump - PlaceId " .. game.PlaceId, "", "===== Workspace (top level)" }
    for _, c in ipairs(workspace:GetChildren()) do
        if not Players:GetPlayerFromCharacter(c) then lines[#lines + 1] = "  " .. c.Name .. " [" .. c.ClassName .. "]  (" .. #c:GetDescendants() .. " inside)" end
    end
    local roots = { workspace:FindFirstChild("sensei"), ReplicatedStorage:FindFirstChild("STORYMISSIONS") }
    if game.PlaceId == fightPlace then roots[#roots + 1] = workspace end
    local done = {}
    for _, root in ipairs(roots) do
        if root then
            for _, s in ipairs(root:GetDescendants()) do
                if s:IsA("LuaSourceContainer") and not done[s] then
                    local character = s:FindFirstAncestorOfClass("Model")
                    if not (character and Players:GetPlayerFromCharacter(character)) then
                        done[s] = true
                        lines[#lines + 1] = ""
                        lines[#lines + 1] = "----- " .. s:GetFullName() .. " [" .. s.ClassName .. "]"
                        local server = s:IsA("Script") and not s:IsA("LocalScript")
                        if server then
                            lines[#lines + 1] = "(server script)"
                        elseif decompiler then
                            local ok, source = pcall(decompiler, s)
                            lines[#lines + 1] = ok and source or ("(could not decompile: " .. tostring(source) .. ")")
                        else
                            lines[#lines + 1] = "(no decompile() here)"
                        end
                        task.wait()
                    end
                end
            end
        end
    end
    pcall(function() if writefile then writefile(dumpPath, table.concat(lines, "\n")) end end)
    log("NOTE", "dump written: " .. dumpPath)
end)

----- next servers: this spy runs again by itself -----
local queue = queue_on_teleport or (syn and syn.queue_on_teleport)
if queue then queue('if isfile and isfile("' .. runPath .. '") and not isfile("' .. stopPath .. '") then loadstring(readfile("' .. runPath .. '"))() end') end

----- keys -----
connect(UserInputService.InputBegan, function(input, typing)
    if typing then return end
    if input.KeyCode == Enum.KeyCode.F8 then
        flush()
        if copyLog() then notify("Log copied") end
    elseif input.KeyCode == Enum.KeyCode.F7 then
        spy.Stop(false)
    end
end)
function spy.Stop(replaced)
    if not spy.running then return end
    log("NOTE", replaced and "restarted" or "stopped")
    save()
    spy.running = false
    for _, c in ipairs(spy.connections) do pcall(function() c:Disconnect() end) end
    if spy.unhook then spy.unhook() end
    if not replaced then
        pcall(function() if writefile then writefile(stopPath, "1") end end)
        notify("Stopped - it won't start on the next servers")
    end
    if env.QustahMentorSpy == spy then env.QustahMentorSpy = nil end
end

log("START", "mentor " .. tostring(player:FindFirstChild("statz") and player.statz:FindFirstChild("currentsensei") and player.statz.currentsensei.Value or "?"))
notify("Watching - do ur trainings - " .. (AUTO_COPY and "log auto-copied" or "F8 copy log") .. " - F7 stop")
]==========]

-- the first run: the spy saved for the next servers, a fresh stop switch, then started here
pcall(function()
    if makefolder and isfolder and not isfolder("QustahSpy") then makefolder("QustahSpy") end
    if writefile then writefile("QustahSpy/mentor_spy_run.lua", body) end
    if isfile and delfile and isfile("QustahSpy/mentor_spy.stop") then delfile("QustahSpy/mentor_spy.stop") end
end)
loadstring(body)()
