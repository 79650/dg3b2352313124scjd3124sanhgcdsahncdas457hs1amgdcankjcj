-- Qustah · Scroll Spy
-- Collects what a scroll sniper needs, only by reading (nothing in the game is hooked or changed):
--   1. workspace.GLOBALTIME: every value under it (the spawn times the game keeps there; they don't change)
--   2. statz.unlocked: what you have unlocked (to tell which scrolls you still need)
--   3. scroll-like objects in workspace now, and every one that appears or goes while it watches (where, when, inside)
--   4. the game's own spawn board (the grid of item icons that shows map, time "AM/PM EST" and rarity when you point
--      at one): where it is and every icon on it (name, image) - open the board once before running, if it's a menu
--   5. the game's client scripts that mention GLOBALTIME / clienttell / scrolls / spawns, decompiled and saved
-- Run it on a normal map (Ember, Obelisk...); best a few minutes before a spawn time, so one shows up while it watches.
--   Report:  QustahSpy/scrolls/report_<PlaceId>.txt (also copied to the clipboard)
--   Scripts: QustahSpy/scrolls/<PlaceId>/words/<topic>/<path>.lua
--   Values:  QustahSpy/scrolls/<PlaceId>/values/<path>.txt (any value too long for the report, in full)

local watchSeconds = 60           -- how long to watch for scrolls appearing / going (0: don't wait)
local decompileTimeout = 45       -- seconds one script may take to decompile; a slower one is skipped and listed
local maxPerTopic = 60
local wordTopics = {
    { topic = "Global time", words = { "GLOBALTIME", "clienttell" } },
    { topic = "Scroll spawns", words = { "scrollspawn", "spawnscroll", "itemspawn", "spawnitem", "despawn", "scrollpart" } },
    { topic = "Scrolls", words = { "scroll", "Scroll" } },
    { topic = "Unlocked", words = { "unlocked" } },
    { topic = "Spawn board", words = { "AM/PM", "EST", "Rarity" } },
}
local scrollWords = { "scroll" }  -- object names with one of these (any case) count as scroll-like
-- (and any Model with an "sh" part: the game names a spawned scroll by its code, e.g. bunnyrealitywarp, and the
-- hub's snipe looks for exactly these, under workspace and workspace.GLOBALTIME)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")
if not game:IsLoaded() then game.Loaded:Wait() end
local player = Players.LocalPlayer
while not player do
    Players:GetPropertyChangedSignal("LocalPlayer"):Wait()
    player = Players.LocalPlayer
end
-- a full name without your player name in it (reports get shared)
local function full(inst) return (inst:GetFullName():gsub(player.Name, "<you>")) end

local dir = "QustahSpy/scrolls"
local placeDir = dir .. "/" .. game.PlaceId
local function folder(path)
    pcall(function()
        local built = ""
        for part in path:gmatch("[^/]+") do
            built = built == "" and part or (built .. "/" .. part)
            if isfolder and not isfolder(built) then makefolder(built) end
        end
    end)
end
folder(placeDir)
local function safeName(text) return (text:gsub("[^%w%._%-]", "_")) end

----- status line at the top of the screen -----
local status
pcall(function()
    local holder = Instance.new("ScreenGui")
    holder.Name = "QustahScrollSpy"
    holder.ResetOnSpawn = false
    holder.DisplayOrder = 999
    holder.IgnoreGuiInset = true
    local label = Instance.new("TextLabel")
    label.AnchorPoint = Vector2.new(0.5, 0)
    label.Position = UDim2.new(0.5, 0, 0, 8)
    label.AutomaticSize = Enum.AutomaticSize.X
    label.Size = UDim2.new(0, 0, 0, 26)
    label.BackgroundColor3 = Color3.fromRGB(18, 18, 20)
    label.BackgroundTransparency = 0.15
    label.BorderSizePixel = 0
    label.Font = Enum.Font.GothamMedium
    label.TextSize = 13
    label.TextColor3 = Color3.fromRGB(235, 235, 240)
    label.Text = "Scroll Spy"
    local padding = Instance.new("UIPadding")
    padding.PaddingLeft, padding.PaddingRight = UDim.new(0, 12), UDim.new(0, 12)
    padding.Parent = label
    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, 6)
    corner.Parent = label
    label.Parent = holder
    local parent = (gethui and gethui()) or game:GetService("CoreGui")
    for _, place in ipairs({ parent, player:FindFirstChildOfClass("PlayerGui") }) do      -- one from an earlier run
        local old = place and place:FindFirstChild("QustahScrollSpy")
        if old then old:Destroy() end
    end
    if not pcall(function() holder.Parent = parent end) then holder.Parent = player:FindFirstChildOfClass("PlayerGui") end
    status = { holder = holder, label = label }
end)
local function say(text)
    if status then pcall(function() status.label.Text = "Scroll Spy · " .. text end) end
end
local function notify(text)
    pcall(function() StarterGui:SetCore("SendNotification", { Title = "Scroll Spy", Text = text, Duration = 6 }) end)
end

local lines = {
    "Qustah Scroll Spy - PlaceId " .. game.PlaceId .. " - " .. os.date("%Y-%m-%d %H:%M:%S") .. " (your PC) / "
        .. os.date("!%Y-%m-%d %H:%M:%S") .. " UTC",
}
local function add(text) lines[#lines + 1] = text end
local function clock() return os.date("%H:%M:%S") .. " / " .. os.date("!%H:%M:%S") .. "Z" end

-- a value as text: long ones go to their own file and the report keeps the start
local function valueOf(inst)
    local ok, v = pcall(function() return inst.Value end)
    if not ok or v == nil then return nil end
    local text = typeof(v) == "Instance" and full(v) or tostring(v)
    if #text > 300 then
        folder(placeDir .. "/values")
        local file = placeDir .. "/values/" .. safeName(full(inst)) .. ".txt"
        pcall(writefile, file, text)
        return text:sub(1, 300) .. string.format(" ... (%d chars, full in %s)", #text, file:sub(#dir + 2))
    end
    return text
end
local function attributesOf(inst)
    local ok, attrs = pcall(function() return inst:GetAttributes() end)
    if not ok or not next(attrs) then return "" end
    local parts = {}
    for k, v in pairs(attrs) do parts[#parts + 1] = k .. "=" .. tostring(v) end
    table.sort(parts)
    return "  {" .. table.concat(parts, ", ") .. "}"
end

notify("Watching for " .. watchSeconds .. " s, then decompiling (a minute or two)")

----- 1. GLOBALTIME -----
say("reading GLOBALTIME")
add("")
add("===== workspace.GLOBALTIME")
local globalTime = workspace:FindFirstChild("GLOBALTIME")
if globalTime then
    local all = { globalTime }
    for _, d in ipairs(globalTime:GetDescendants()) do all[#all + 1] = d end
    for _, d in ipairs(all) do
        local v = valueOf(d)
        add(string.format("  %-14s %s%s%s", d.ClassName, full(d), v and (" = " .. v) or "", attributesOf(d)))
    end
else
    add("  not here")
end

----- 2. statz.unlocked -----
say("reading statz.unlocked")
add("")
add("===== statz.unlocked")
local statz = player:FindFirstChild("statz")
local unlocked = statz and statz:FindFirstChild("unlocked")
if unlocked then
    local children = unlocked:GetChildren()
    table.sort(children, function(a, b) return a.Name:lower() < b.Name:lower() end)
    add(string.format("  %d entries", #children))
    for _, c in ipairs(children) do
        local v = valueOf(c)
        add(string.format("  %-14s %s%s%s%s", c.ClassName, c.Name, v and (" = " .. v) or "",
            #c:GetChildren() > 0 and (" (" .. #c:GetChildren() .. " children)") or "", attributesOf(c)))
    end
else
    add("  not here")
end

----- 3. scroll-like objects -----
local function scrollLike(inst)
    if inst:IsA("Model") and inst:FindFirstChild("sh") then return true end
    local name = inst.Name:lower()
    for _, w in ipairs(scrollWords) do if name:find(w, 1, true) then return true end end
    return false
end
-- one with an sh part: is it in reach (the snipe skips one below -1000 or above 2000), can it be clicked, do u own it
local function shInfo(inst)
    local sh = inst:IsA("Model") and inst:FindFirstChild("sh")
    if not (sh and sh:IsA("BasePart")) then return "" end
    local cd = sh:FindFirstChildWhichIsA("ClickDetector")
    local u = player:FindFirstChild("statz") and player.statz:FindFirstChild("unlocked")
    local own = u and (u:FindFirstChild(inst.Name) or u:FindFirstChild(inst.Name .. "scroll"))
    local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
    return string.format("\n        sh: in reach %s · click %s · owned %s · %s studs away",
        tostring(sh.Position.Y > -1000 and sh.Position.Y < 2000),
        cd and ("range " .. tostring(cd.MaxActivationDistance)) or "NO ClickDetector",
        tostring(own ~= nil), root and string.format("%.0f", (sh.Position - root.Position).Magnitude) or "?")
end
local function describe(inst)
    local where = ""
    local part = inst:IsA("BasePart") and inst or (inst:IsA("Model") and (inst.PrimaryPart or inst:FindFirstChildWhichIsA("BasePart", true)))
    if part then
        local p = part.Position
        where = string.format("  at (%.0f, %.0f, %.0f)", p.X, p.Y, p.Z)
    end
    local inside = {}
    for _, c in ipairs(inst:GetChildren()) do
        local v = valueOf(c)
        inside[#inside + 1] = c.Name .. "[" .. c.ClassName .. "]" .. (v and ("=" .. v) or "")
        if #inside >= 12 then inside[#inside + 1] = "..." break end
    end
    return string.format("%s  %s%s%s%s%s", inst.ClassName, full(inst), where, attributesOf(inst),
        #inside > 0 and ("\n        has: " .. table.concat(inside, ", ")) or "", shInfo(inst))
end
say("looking for scrolls in workspace")
add("")
add("===== Scroll-like objects now (name has: " .. table.concat(scrollWords, ", ") .. ")")
local seenScroll = {}
local count = 0
for _, d in ipairs(workspace:GetDescendants()) do
    if scrollLike(d) and not (d.Parent and seenScroll[d.Parent]) then
        seenScroll[d] = true
        count += 1
        if count <= 80 then add("  " .. describe(d)) end
    end
end
if count == 0 then add("  none") elseif count > 80 then add(string.format("  ... %d in all", count)) end

----- watch: scrolls that come and go -----
local events = {}
local connections = {}
connections[#connections + 1] = workspace.DescendantAdded:Connect(function(d)
    task.defer(function()                                             -- (let its children arrive first: sh comes after)
        if seenScroll[d] or not d.Parent or not scrollLike(d) or (d.Parent and seenScroll[d.Parent]) then return end
        seenScroll[d] = true
        if #events < 600 then events[#events + 1] = clock() .. "  NEW " .. describe(d) end
    end)
end)
connections[#connections + 1] = workspace.DescendantRemoving:Connect(function(d)
    if seenScroll[d] and #events < 600 then events[#events + 1] = clock() .. "  GONE " .. full(d) end
end)
for left = watchSeconds, 1, -1 do
    say(string.format("watching for scrolls: %d s left (%d seen)", left, #events))
    task.wait(1)
end
for _, c in ipairs(connections) do pcall(function() c:Disconnect() end) end
add("")
add(string.format("===== Watched %d s for scrolls (your PC time / UTC): %d events", watchSeconds, #events))
for _, e in ipairs(events) do add("  " .. e) end
if #events == 0 then add("  none came or went") end

----- 4. the game's spawn board -----
say("looking for the spawn board")
add("")
add("===== Spawn board (text with \"AM/PM\", \"EST\" or \"Rarity\")")
local boards = {}
local function textOf(o)
    local ok, t = pcall(function() return o.Text end)
    return ok and type(t) == "string" and t or nil
end
local function scan(root)
    for _, d in ipairs(root:GetDescendants()) do
        if d:IsA("TextLabel") or d:IsA("TextButton") then
            local t = textOf(d)
            if t and (t:find("AM/PM", 1, true) or t:find("EST", 1, true) or t:find("Rarity", 1, true)) then
                local gui = d:FindFirstAncestorWhichIsA("LayerCollector") or d.Parent
                boards[gui] = boards[gui] or {}
                table.insert(boards[gui], d)
            end
        end
    end
end
pcall(scan, player:FindFirstChildOfClass("PlayerGui") or player)
pcall(scan, StarterGui)                                              -- (the board's template, even before it's opened)
pcall(scan, workspace)
pcall(scan, ReplicatedStorage)
local any = false
for gui, labels in pairs(boards) do
    any = true
    add("  in " .. gui.ClassName .. "  " .. full(gui))
    for _, l in ipairs(labels) do add("    " .. full(l) .. " = " .. (textOf(l) or "")) end
    -- every image on it (the item icons) with the names around them
    local images = 0
    for _, d in ipairs(gui:GetDescendants()) do
        if (d:IsA("ImageLabel") or d:IsA("ImageButton")) and d.Image ~= "" then
            images += 1
            if images <= 150 then
                local extra = {}
                for _, c in ipairs(d:GetChildren()) do
                    local v = valueOf(c) or textOf(c)
                    if v then extra[#extra + 1] = c.Name .. "=" .. v end
                end
                add(string.format("    img %s  %s%s%s", full(d), d.Image, attributesOf(d), #extra > 0 and ("  [" .. table.concat(extra, ", ") .. "]") or ""))
            end
        end
    end
    if images > 150 then add(string.format("    ... %d images in all", images)) end
end
if not any then add("  no text found (the board may fill its text in only when you point at an icon)") end
-- GUI objects whose name sounds like it: where to look in the game for the board
add("")
add("===== GUI objects named like a spawn board (spawn / scroll / item / board / time / schedule)")
local named = 0
for _, root in ipairs({ player:FindFirstChildOfClass("PlayerGui") or player, StarterGui, ReplicatedStorage }) do
    pcall(function()
        for _, d in ipairs(root:GetDescendants()) do
            if d:IsA("GuiBase") or d:IsA("Folder") then
                local n = d.Name:lower()
                for _, w in ipairs({ "spawn", "scroll", "item", "board", "time", "schedule" }) do
                    if n:find(w, 1, true) then
                        named += 1
                        if named <= 80 then
                            local kids = #d:GetChildren()
                            add(string.format("  %-14s %s%s", d.ClassName, full(d), kids > 0 and (" (" .. kids .. " children)") or ""))
                        end
                        break
                    end
                end
            end
        end
    end)
end
if named == 0 then add("  none") elseif named > 80 then add(string.format("  ... %d in all", named)) end

----- 5. client scripts about time, scrolls and spawns -----
local decompiler = decompile or (syn and syn.decompile)
local function isClient(s)
    if s:IsA("LocalScript") or s:IsA("ModuleScript") then return true end
    local ok, context = pcall(function() return s.RunContext end)
    return ok and context == Enum.RunContext.Client
end
local sources, skipped = {}, {}
local function sourceOf(s)
    if sources[s] == nil then
        sources[s] = false
        local done, result = false, nil
        local thread = task.spawn(function()
            local ok, text = pcall(decompiler, s)
            result = ok and type(text) == "string" and text or nil
            done = true
        end)
        local waited = 0
        while not done and waited < decompileTimeout do waited += task.wait(0.1) end
        if done then sources[s] = result or false else
            skipped[#skipped + 1] = full(s)
            pcall(task.cancel, thread)
        end
        task.wait()
    end
    return sources[s] or nil
end
add("")
if decompiler then
    say("finding the game's client scripts")
    local all, seen, hashes = {}, {}, {}
    local npcFolder = workspace:FindFirstChild("npc")
    local function noise(s)
        if npcFolder and s:IsDescendantOf(npcFolder) then return true end
        for _, other in ipairs(Players:GetPlayers()) do
            if other ~= player and other.Character and s:IsDescendantOf(other.Character) then return true end
        end
        return false
    end
    local function take(s)
        if typeof(s) ~= "Instance" or not s:IsA("LuaSourceContainer") or seen[s] or not isClient(s) then return end
        seen[s] = true
        if noise(s) then return end
        local ok, hash = pcall(function() return getscripthash and getscripthash(s) end)
        if ok and hash then
            if hashes[hash] then return end
            hashes[hash] = true
        end
        all[#all + 1] = s
    end
    pcall(function() for _, s in ipairs(getscripts and getscripts() or {}) do take(s) end end)
    pcall(function() for _, s in ipairs(getloadedmodules and getloadedmodules() or {}) do take(s) end end)
    for _, inst in ipairs({ player, workspace, ReplicatedStorage }) do
        for _, d in ipairs(inst:GetDescendants()) do take(d) end
    end
    for i, s in ipairs(all) do
        say(string.format("decompiling the game's scripts: %d / %d · %s", i, #all, s.Name))
        sourceOf(s)
        if i % 25 == 0 then task.wait() end
    end
    add(string.format("===== Client scripts by topic (%d decompiled; saved under %d/words/)", #all, game.PlaceId))
    for _, group in ipairs(wordTopics) do
        say("saving scripts about " .. group.topic)
        local hits = {}
        for _, s in ipairs(all) do
            local text = sources[s]
            if text then
                for _, word in ipairs(group.words) do
                    if text:find(word, 1, true) then hits[#hits + 1] = { s, word } break end
                end
            end
        end
        add(string.format("  %s: %d script(s)%s", group.topic, #hits, #hits > maxPerTopic and (" (first " .. maxPerTopic .. " saved)") or ""))
        local topicDir = placeDir .. "/words/" .. safeName(group.topic)
        if #hits > 0 then folder(topicDir) end
        for i, hit in ipairs(hits) do
            if i > maxPerTopic then break end
            local s = hit[1]
            pcall(writefile, topicDir .. "/" .. safeName(full(s)) .. ".lua", "-- " .. full(s) .. " [" .. s.ClassName .. "]\n" .. sources[s])
            add(string.format("    %-12s %s  (has %s)", s.ClassName, full(s), hit[2]))
        end
    end
    if #skipped > 0 then
        add("")
        add(string.format("===== Skipped: took over %d s to decompile (%d)", decompileTimeout, #skipped))
        for _, name in ipairs(skipped) do add("  " .. name) end
    end
else
    add("===== Client scripts: no decompile() in this executor")
end

local report = table.concat(lines, "\n")
local reportPath = dir .. "/report_" .. game.PlaceId .. ".txt"
pcall(writefile, reportPath, report)
pcall(function() if setclipboard then setclipboard(report) end end)
print(report)
say("done · report copied, also in " .. reportPath)
notify("Done - report copied, also in " .. reportPath)
task.delay(15, function() if status then pcall(function() status.holder:Destroy() end) end end)
