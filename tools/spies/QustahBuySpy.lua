-- Qustah · Buy Spy
-- Writes down, in order, everything that happens around one action (buying something, talking to a mentor...):
--   what the game sends the server (FireServer / InvokeServer, with arguments; needs hookmetamethod),
--   what the server sends back (every RemoteEvent's OnClientEvent on your player and in ReplicatedStorage),
--   Robux purchase prompts and their results,
--   values that change, and what is added to / removed from your player, your character and the workspace,
--   texts that appear on your screen (messages, notifications).
-- Left out: combat.update's steady fixmouse / key traffic, the weather, the aim marker and the second counter
-- (changestring). Run it, do the action, then press F8: the timeline is copied (also kept in QustahSpy/buy.txt).
-- F7 stops.

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local StarterGui = game:GetService("StarterGui")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local MarketplaceService = game:GetService("MarketplaceService")
local player = Players.LocalPlayer

local env = getgenv and getgenv() or _G
if env.QustahBuySpy then pcall(env.QustahBuySpy.Stop) end
local spy = { running = true, connections = {} }
env.QustahBuySpy = spy

local maxLines = 1500
local filePath = "QustahSpy/buy.txt"
local quietCalls = { fixmouse = true, key = true, mouse1 = true, mouse2 = true }
local quietValues = { changestring = true }
local started = os.clock()
local lines = {}

local function notify(text)
    pcall(function() StarterGui:SetCore("SendNotification", { Title = "Buy Spy", Text = text, Duration = 5 }) end)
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
    return inst:GetFullName()
end

local saveQueued = false
local function text()
    return table.concat({ "Qustah Buy Spy", "PlaceId " .. game.PlaceId .. " - " .. os.date("%Y-%m-%d %H:%M:%S"), "" }, "\n")
        .. table.concat(lines, "\n")
end
local function save()
    if saveQueued then return end
    saveQueued = true
    task.delay(1, function()
        saveQueued = false
        local body = text()
        pcall(function()
            if not writefile then return end
            if makefolder and isfolder and not isfolder("QustahSpy") then makefolder("QustahSpy") end
            writefile(filePath, body)
        end)
        if setclipboard then pcall(setclipboard, body) end
    end)
end
local function log(kind, message)
    if not spy.running or #lines >= maxLines then return end
    local line = string.format("%7.2f s  %-10s %s", os.clock() - started, kind, message)
    lines[#lines + 1] = line
    print("[Buy Spy] " .. line)
    save()
end

local function ignored(inst)
    local folder = workspace:FindFirstChild("projectileparent")
    if folder and inst:IsDescendantOf(folder) then
        local top = inst
        while top.Parent ~= folder do top = top.Parent end
        return top.Name == "rain" or top.Name:sub(-5) == "mouse"
    end
    return false
end

----- you -> server -----
local hooked = false
if hookmetamethod and getnamecallmethod then
    local old
    old = hookmetamethod(game, "__namecall", function(self, ...)
        if spy.running and not (checkcaller and checkcaller()) then
            pcall(function(...)
                local method = getnamecallmethod()
                if (method == "FireServer" or method == "InvokeServer") and typeof(self) == "Instance" then
                    local args = table.pack(...)
                    if type(args[1]) == "string" and quietCalls[args[1]] then return end
                    task.defer(log, "SEND", string.format("%s:%s(%s)", where(self), method, argsOf(args)))
                end
            end, ...)
        end
        return old(self, ...)
    end)
    spy.unhook = function() pcall(hookmetamethod, game, "__namecall", old) end
    hooked = true
end

----- server -> you -----
local listened = setmetatable({}, { __mode = "k" })
local function listen(remote)
    if listened[remote] or not remote:IsA("RemoteEvent") then return end
    listened[remote] = true
    connect(remote.OnClientEvent, function(...)
        local args = table.pack(...)
        log("RECEIVE", string.format("%s(%s)", where(remote), argsOf(args)))
    end)
end
for _, root in ipairs({ player, ReplicatedStorage, workspace }) do
    for _, d in ipairs(root:GetDescendants()) do listen(d) end
    connect(root.DescendantAdded, listen)
end

----- Robux prompts -----
connect(MarketplaceService.PromptProductPurchaseFinished, function(_, id, bought)
    log("ROBUX", string.format("product %d finished, bought = %s", id, tostring(bought)))
end)
connect(MarketplaceService.PromptGamePassPurchaseFinished, function(_, id, bought)
    log("ROBUX", string.format("gamepass %d finished, bought = %s", id, tostring(bought)))
end)
connect(MarketplaceService.PromptPurchaseFinished, function(_, id, bought)
    log("ROBUX", string.format("asset %d finished, bought = %s", id, tostring(bought)))
end)

----- values and things -----
local hookedValues = setmetatable({}, { __mode = "k" })
local function hookValue(d)
    if hookedValues[d] or not d:IsA("ValueBase") or quietValues[d.Name] or ignored(d) then return end
    hookedValues[d] = true
    local last = d.Value
    connect(d.Changed, function()
        local now = d.Value
        log("VALUE", string.format("%s: %s -> %s", where(d), fmt(last), fmt(now)))
        last = now
    end)
end
local function added(d)
    if ignored(d) then return end
    hookValue(d)
    if d:IsA("GuiObject") or d:IsA("LayerCollector") or d:IsA("UIBase") then return end
    local extra = d:IsA("ValueBase") and ("  Value = " .. fmt(d.Value)) or ""
    log("ADDED", string.format("%s [%s]%s", where(d), d.ClassName, extra))
end
local function removed(d)
    if ignored(d) or d:IsA("GuiObject") or d:IsA("LayerCollector") or d:IsA("UIBase") then return end
    log("REMOVED", string.format("%s [%s]", where(d), d.ClassName))
end
for _, d in ipairs(player:GetDescendants()) do hookValue(d) end
if player.Character then for _, d in ipairs(player.Character:GetDescendants()) do hookValue(d) end end
connect(player.DescendantAdded, added)
connect(player.DescendantRemoving, removed)
connect(workspace.DescendantAdded, added)
connect(workspace.DescendantRemoving, removed)

----- texts on screen -----
local gui = player:FindFirstChildOfClass("PlayerGui")
if gui then
    local function watchText(d)
        if not (d:IsA("TextLabel") or d:IsA("TextButton")) then return end
        connect(d:GetPropertyChangedSignal("Text"), function()
            if d.Text ~= "" and d.Visible then log("TEXT", string.format("%s = %q", d:GetFullName():sub(#gui:GetFullName() + 2), d.Text)) end
        end)
    end
    for _, d in ipairs(gui:GetDescendants()) do watchText(d) end
    connect(gui.DescendantAdded, function(d)
        watchText(d)
        if (d:IsA("TextLabel") or d:IsA("TextButton")) and d.Text ~= "" then
            log("TEXT", string.format("new %s = %q", d:GetFullName():sub(#gui:GetFullName() + 2), d.Text))
        end
    end)
end

----- keys -----
connect(UserInputService.InputBegan, function(input, typing)
    if typing then return end
    if input.KeyCode == Enum.KeyCode.F8 then
        if setclipboard then setclipboard(text()) notify(#lines .. " lines copied") else print(text()) end
    elseif input.KeyCode == Enum.KeyCode.F7 then
        spy.Stop()
    end
end)
function spy.Stop()
    if not spy.running then return end
    spy.running = false
    for _, c in ipairs(spy.connections) do pcall(function() c:Disconnect() end) end
    if spy.unhook then spy.unhook() end
    local body = text()
    pcall(function() if writefile then writefile(filePath, body) end end)
    if setclipboard then pcall(setclipboard, body) end
    notify("Stopped - timeline copied")
    if env.QustahBuySpy == spy then env.QustahBuySpy = nil end
end

log("START", hooked and "watching (calls to the server too)" or "watching (no hookmetamethod: calls to the server are not seen)")
notify("Watching - do the action now - F8 copy - F7 stop")
