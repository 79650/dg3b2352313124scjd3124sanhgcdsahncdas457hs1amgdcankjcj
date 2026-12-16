-- Qustah · Path Check
-- Checks, on the server you are on, every game object QustahShindo relies on (by feature), then decompiles the game's
-- client scripts that run those features and looks for the remote commands the hub sends. Nothing in the game is
-- hooked or changed: it only reads. Run it once per place type (the main menu's spin screen, a normal map like Ember,
-- your mentor's map, My Home, the sensei fight...): an object that belongs to another place shows as "not here".
--   Report:  QustahSpy/pathcheck/report_<PlaceId>.txt (also copied to the clipboard)
--   Scripts: QustahSpy/pathcheck/<PlaceId>/<feature>/<path>.lua, one file per decompiled client script, and
--            QustahSpy/pathcheck/<PlaceId>/words/<topic>/ for every client script that mentions a topic's words
-- Path marks in the list below:
--   !  the hub indexes it directly (no checks on the way): if it is gone, that feature quietly does nothing
--   ?  only there sometimes (a state, an event, a mission, another map): missing is fine
--   *  any child: "3 / 40" means 3 of the 40 children have the rest of the path

local scanRemotes = true          -- decompile every client script and look for the hub's remote commands (slow: ~1 min)
-- with scanRemotes: every client script whose code mentions one of these words is also saved, by topic, to
-- QustahSpy/pathcheck/<PlaceId>/words/<topic>/ (the main menu's spin screen, the RC shop, the mentor...)
local wordTopics = {
    { topic = "Spin", words = { '"spin"', "spinBREATHING", "spinrace", "spins", "genkai", "RaceCustom" } },
    { topic = "Mentor", words = { "sensei", "trainkenmaster", "dailytrainings", "currentmission" } },
    { topic = "Daily and claims", words = { "dailyquest", "mainmission", '"claim"', '"claim2"' } },
    { topic = "Shop and loadout", words = { "RYOshop", "RCGENKAI", "4hourshop", "breathingstyle", "fightingstyle" } },
    { topic = "Teleport", words = { "arenateleport", "TeleportService" } },
}
local maxPerTopic = 60
local decompileTimeout = 45       -- seconds one script may take to decompile; a slower one is skipped and listed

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

----- what the hub relies on, by feature -----
local features = {
    { name = "Basics", paths = {
        "!Player.statz", "Player.startevent", "char.combat.update", "Player.currentmission", "Player.leaderstats.Rank",
        "Player.incombat", "Player.gamepasses", "Gui.notifui.keymove.Tex", "!Gui.Main", "?Main.ingame.Missionstory.title",
        "workspace.VC.RemoteEvent", "char.Humanoid.Animator",
    } },
    { name = "Place markers", note = "what tells the hub which kind of place this is", paths = {
        "?workspace.dungeons", "?workspace.cutscene", "?workspace.bossbattle", "?workspace.arena", "?workspace.EggEvent",
    } },
    { name = "NPC farm / kill aura", paths = {
        "workspace.npc", "workspace.npc.*.npctype", "workspace.npc.*.Humanoid", "workspace.npc.*.HumanoidRootPart",
        "workspace.npc.*.Head", "?workspace.npc.*.antiexploit", "?workspace.npc.*.fullsusanoo",
    }, decompile = { "workspace.npc" } },
    { name = "Green scroll farm", paths = {
        "?workspace.missiongivers", "?workspace.missiongivers.*.Head.givemission.color", "?workspace.missiongivers.*.Talk.typ",
        "?workspace.missiongivers.*.CLIENTTALK", "?workspace.missiongivers.*.HumanoidRootPart", "?workspace.missiongivers.*.position.p1",
        "?Player.currentmission.Value.amount",
    } },
    { name = "Boss farm / boss missions", paths = {
        "?workspace.bossdropmission.missions", "?workspace.bossdropmission.missions.*.missiongiver",
        "statz.mission", "statz.mission.dailyquest1.objective", "statz.mission.dailyquest1.claim",
        "statz.mission.dailyquest1.amount", "statz.mission.dailyquest1.maxamount",
    } },
    { name = "Auto rank / stats", paths = {
        "statz.lvl.lvl", "statz.spins", "statz.prestige.rank", "statz.mastery.points",
    } },
    { name = "Mentor", paths = {
        "statz.currentsensei", "statz.senseifolder", "statz.senseifolder.*.dailytrainings", "statz.senseifolder.*.completed",
        "?workspace.sensei.missions", "?workspace.sensei.missions.*.missiongiver.CLIENTTALK",
        "?workspace.sensei.missions.*.missiongiver.HumanoidRootPart", "?workspace.sensei.MAINSCRIPT.missiontypes",
        "?workspace.[Ken Mentor].HumanoidRootPart", "?workspace.Terrain.<you>.kunaiaim", "ReplicatedStorage.STORYMISSIONS",
    }, decompile = { "workspace.sensei", "ReplicatedStorage.STORYMISSIONS" } },
    { name = "Daily", paths = {
        "statz.mission.dailyquest1", "statz.mainmission", "statz.mainmission.arena", "statz.mainmission.storymissions",
    } },
    { name = "Spin", paths = {
        "ReplicatedStorage.alljutsu", "ReplicatedStorage.alljutsu.*.ELEMENT", "ReplicatedStorage.alljutsu.*.KG",
        "ReplicatedStorage.alljutsu.ALLKENSTYLES", "ReplicatedStorage.alljutsu.FIGHTINGSTYLES",
        "?workspace.RAREKGS", "?workspace.RAREKGS.*.tim", "Main.RaceCustom.Frame.ScrollingFrame",
        "!statz.unlocked", "!statz.main", "!statz.main.element1", "!statz.main.kg1", "statz.race", "statz.spins",
    }, decompile = { "Main.RaceCustom" } },
    { name = "Loadout", paths = {
        "!Main.RYOshop.Shoplimited.BossTabb.bg1.kg.name", "Main.RYOshop.ShopItems", "Main.RYOshop.ShopItems.bigshop",
        "Main.RYOshop.ShopItems.limitedshop", "!Main.Blur", "!Main.ingame.Menu", "!workspace.RCGENKAI.item1", "!workspace.[4hourshop].item1",
        "!statz.breathingstyle", "!statz.fightingstyle",
    }, decompile = { "Main.RYOshop" } },
    { name = "Character colors / outfit", paths = {
        "statz.character", "statz.character.haircolor", "statz.character.beardcolor", "statz.character.skin",
        "statz.character.acc1", "statz.character.acc2",
    } },
    { name = "Teleports", paths = {
        "workspace.spawns", "?workspace.SpawnLocation", "?workspace.map2.duel", "?workspace.WANTED.Model",
        "?workspace.map.<you>apartment",
    } },
    { name = "Silent aim / ESP", paths = {
        "statz.duel", "statz.keys", "statz.keys.*.cooldown", "char.combat.mode", "?char.stayonground", "?char.owner",
        "?char.fakehealth", "workspace.projectileparent",
    } },
    { name = "Movement", paths = {
        "char.combat.deflect", "?char.combat.attacked", "?char.combat.landed", "?char.HumanoidRootPart.dashvelocity",
        "?char.HumanoidRootPart.DashAttachment", "?char.HumanoidRootPart.flyattachment",
    } },
    { name = "Mechanics / fixes", paths = {
        "Gui.Passive", "Gui.Passive.Skydiving", "Gui.Passive.Flight", "Gui.Passive.WallWalking",
        "?Main.DAMAGETRACKER.damageopponent.bg.name", "char.combat.damagecounter", "?char.HumanoidRootPart.KO",
        "Scripts.EFFECTS", "?workspace.Terrain.Clouds", "?workspace.sky", "?workspace.GLOBALTIME", "workspace.map",
    }, decompile = { "Gui.Passive" } },
}

-- the remote commands the hub sends: startevent:FireServer("x", ...) and combat.update:FireServer("x", ...)
local hubCommands = {
    startevent = { "addstat", "arenateleport", "band", "claim", "claim2", "maxlvlpres2", "spin", "spinBREATHING", "spinrace",
        "trainkenmaster", "haircolor", "beardcolor", "skin", "acc1", "acc2", "acc3", "acc4" },
    update = { "key", "mouse1", "mouse2", "rushw", "takemovement2", "fixmouse", "sublog", "puppetboost", "accept" },
}

----- reading paths -----
local roots = {
    Player = function() return player end,
    statz = function() return player:FindFirstChild("statz") end,
    char = function() return player.Character end,
    workspace = function() return workspace end,
    ReplicatedStorage = function() return ReplicatedStorage end,
    Gui = function() return player:FindFirstChildOfClass("PlayerGui") end,
    Main = function() local gui = player:FindFirstChildOfClass("PlayerGui") return gui and gui:FindFirstChild("Main") end,
    Scripts = function() return player:FindFirstChildOfClass("PlayerScripts") end,
}

-- "a.[b c].d" -> { "a", "b c", "d" }; <you> is your name
local function split(path)
    local parts = {}
    path = path:gsub("<you>", player.Name)
    local i = 1
    while i <= #path do
        if path:sub(i, i) == "[" then
            local close = path:find("]", i, true)
            parts[#parts + 1] = path:sub(i + 1, close - 1)
            i = close + 2
        else
            local dot = path:find(".", i, true) or (#path + 1)
            parts[#parts + 1] = path:sub(i, dot - 1)
            i = dot + 1
        end
    end
    return parts
end

-- follows parts from inst: the deepest object reached, how many parts were found, and (for *) how many children matched
local function follow(inst, parts, from)
    for i = from, #parts do
        local name = parts[i]
        if name == "*" then
            local children = inst:GetChildren()
            local matched, example, deepest, depth = 0, nil, nil, i - 1
            for _, child in ipairs(children) do
                local got, n = follow(child, parts, i + 1)
                if n == #parts then
                    matched += 1
                    example = example or got
                elseif n > depth then
                    deepest, depth = got, n
                end
            end
            if matched > 0 then return example, #parts, matched, #children end
            return deepest or inst, depth, 0, #children
        elseif name == "Value" and inst:IsA("ObjectValue") then
            if not inst.Value then return inst, i - 1 end
            inst = inst.Value
        else
            local child = inst:FindFirstChild(name)
            if not child then return inst, i - 1 end
            inst = child
        end
    end
    return inst, #parts
end

local function describe(inst)
    local text = inst.ClassName
    if inst:IsA("ValueBase") then
        local ok, value = pcall(function() return inst.Value end)
        if ok then
            value = typeof(value) == "Instance" and full(value) or tostring(value)
            if #value > 40 then value = value:sub(1, 40) .. "..." end
            text = text .. " = " .. value
        end
    end
    local count = #inst:GetChildren()
    if count > 0 then text = text .. ", " .. count .. " inside" end
    return text
end

local function check(raw)
    local mark = raw:match("^[!?]") or ""
    local path = raw:sub(#mark + 1)
    local parts = split(path)
    local getRoot = roots[parts[1]]
    local root = getRoot and getRoot()
    if not root then
        return (mark == "?" and "  --   " or "  MISS ") .. path .. "   (no " .. parts[1] .. " here)", mark ~= "?"
    end
    local got, found, matched, total = follow(root, parts, 2)
    if found == #parts then
        local wild = matched and string.format("  (%d / %d)", matched, total) or ""
        return "  ok   " .. path .. "   [" .. describe(got) .. "]" .. wild, false
    end
    local reached = table.concat(parts, ".", 1, math.max(found, 1))
    if mark == "?" then return "  --   " .. path .. "   (not here; stops after " .. reached .. ")", false end
    return "  MISS " .. path .. "   (stops after " .. reached .. ")" .. (mark == "!" and "   ! read directly: that feature does nothing without it" or ""), true
end

----- files -----
local dir = "QustahSpy/pathcheck"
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
local decompiler = decompile or (syn and syn.decompile)
local function isClient(s)
    if s:IsA("LocalScript") or s:IsA("ModuleScript") then return true end
    local ok, context = pcall(function() return s.RunContext end)
    return ok and context == Enum.RunContext.Client
end
local sources = {}                 -- script -> its decompiled text (each script decompiled once)
local skipped = {}                 -- scripts the decompiler took too long on
local function sourceOf(s)
    if sources[s] == nil then
        sources[s] = false
        if decompiler then
            -- in its own thread, so one huge or stuck script cannot hold up the rest (when the executor's decompile
            -- waits, as most do; one that never yields simply finishes first)
            local done, result = false, nil
            local thread = task.spawn(function()
                local ok, text = pcall(decompiler, s)
                result = ok and type(text) == "string" and text or nil
                done = true
            end)
            local waited = 0
            while not done and waited < decompileTimeout do waited += task.wait(0.1) end
            if done then
                sources[s] = result or false
            else
                skipped[#skipped + 1] = full(s)
                pcall(task.cancel, thread)
            end
        end
        task.wait()
    end
    return sources[s] or nil
end

----- run -----
local function notify(text)
    pcall(function() StarterGui:SetCore("SendNotification", { Title = "Path Check", Text = text, Duration = 6 }) end)
end
notify("Checking... (" .. (scanRemotes and "about a minute" or "a few seconds") .. ")")

-- a small line of text at the top of the screen saying what it is doing right now
local status
pcall(function()
    local holder = Instance.new("ScreenGui")
    holder.Name = "QustahPathCheck"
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
    label.Text = "Path Check"
    local padding = Instance.new("UIPadding")
    padding.PaddingLeft, padding.PaddingRight = UDim.new(0, 12), UDim.new(0, 12)
    padding.Parent = label
    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, 6)
    corner.Parent = label
    label.Parent = holder
    local parent = (gethui and gethui()) or game:GetService("CoreGui")
    for _, place in ipairs({ parent, player:FindFirstChildOfClass("PlayerGui") }) do      -- one from an earlier run
        local old = place and place:FindFirstChild("QustahPathCheck")
        if old then old:Destroy() end
    end
    if not pcall(function() holder.Parent = parent end) then holder.Parent = player:FindFirstChildOfClass("PlayerGui") end
    status = { holder = holder, label = label }
end)
local function say(text)
    if status then pcall(function() status.label.Text = "Path Check · " .. text end) end
end

local placeNames = { [4616652839] = "main menu", [5451410109] = "My Home", [8184506020] = "sensei fight",
    [5451398863] = "Narumaki's map", [6901575446] = "Jiso Seishin's map", [5451401540] = "Shindai Akuma's map",
    [5431071837] = "Ryuji Kenichi's map" }
local lines = {
    "Qustah Path Check - PlaceId " .. game.PlaceId .. " (" .. (placeNames[game.PlaceId] or "a map") .. ") - " .. os.date("%Y-%m-%d %H:%M:%S"),
    "(ok: there · MISS: missing, the hub needs it · --: not here, fine on this place)",
}
local missing = {}
for _, feature in ipairs(features) do
    say("checking paths: " .. feature.name)
    lines[#lines + 1] = ""
    lines[#lines + 1] = "===== " .. feature.name .. (feature.note and ("  (" .. feature.note .. ")") or "")
    for _, raw in ipairs(feature.paths) do
        local ok, line, bad = pcall(check, raw)
        if not ok then line, bad = "  ERR  " .. raw .. "   (" .. tostring(line) .. ")", true end
        lines[#lines + 1] = line
        if bad then missing[#missing + 1] = feature.name .. ": " .. raw end
    end
    -- the client scripts under this feature's objects
    for _, root in ipairs(feature.decompile or {}) do
        local parts = split(root)
        local base = roots[parts[1]] and roots[parts[1]]()
        local inst, found = base, 0
        if base then inst, found = follow(base, parts, 2) end
        if base and found == #parts then
            local scripts = {}
            for _, d in ipairs(inst:GetDescendants()) do
                if d:IsA("LuaSourceContainer") then scripts[#scripts + 1] = d end
            end
            lines[#lines + 1] = string.format("  scripts in %s: %d", root, #scripts)
            for _, s in ipairs(scripts) do
                if isClient(s) then
                    local text = sourceOf(s)
                    local file = placeDir .. "/" .. safeName(feature.name) .. "/" .. safeName(full(s)) .. ".lua"
                    if text then
                        folder(placeDir .. "/" .. safeName(feature.name))
                        pcall(writefile, file, "-- " .. full(s) .. " [" .. s.ClassName .. "]\n" .. text)
                        lines[#lines + 1] = "    " .. s.ClassName .. "  " .. full(s) .. "  -> " .. file:sub(#dir + 2)
                    else
                        lines[#lines + 1] = "    " .. s.ClassName .. "  " .. full(s) .. "  (could not decompile)"
                    end
                else
                    lines[#lines + 1] = "    Script  " .. full(s) .. "  (server script: not readable)"
                end
            end
        else
            lines[#lines + 1] = "  scripts in " .. root .. ": not here"
        end
    end
end

-- the hub's remote commands, looked for in the game's own client code
if scanRemotes and decompiler then
    say("finding the game's client scripts")
    -- every client script once: none from NPCs or other players' characters (thousands of copies of the same Animate),
    -- and of scripts with the same code (same hash) only the first
    local all = {}
    local seen, hashes = {}, {}
    local npcFolder = workspace:FindFirstChild("npc")
    local function noise(s)
        if npcFolder and s:IsDescendantOf(npcFolder) then return true end
        for _, other in ipairs(Players:GetPlayers()) do
            if other ~= player and other.Character and s:IsDescendantOf(other.Character) then return true end
        end
        return false
    end
    local function add(s)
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
    pcall(function() for _, s in ipairs(getscripts and getscripts() or {}) do add(s) end end)
    pcall(function() for _, s in ipairs(getloadedmodules and getloadedmodules() or {}) do add(s) end end)
    for _, inst in ipairs({ player, workspace, ReplicatedStorage }) do
        for _, d in ipairs(inst:GetDescendants()) do add(d) end
    end
    local where = {}
    for i, s in ipairs(all) do
        say(string.format("decompiling the game's scripts: %d / %d · %s", i, #all, s.Name))
        local text = sourceOf(s)
        if text then
            for _, pattern in ipairs({ ':FireServer%(%s*"([^"]+)"', ":FireServer%(%s*'([^']+)'" }) do
                for arg in text:gmatch(pattern) do
                    where[arg] = where[arg] or {}
                    if #where[arg] < 3 then where[arg][#where[arg] + 1] = full(s) end
                end
            end
        end
        if i % 25 == 0 then task.wait() end
    end
    if #skipped > 0 then
        lines[#lines + 1] = ""
        lines[#lines + 1] = string.format("===== Skipped: took over %d s to decompile (%d)", decompileTimeout, #skipped)
        for _, name in ipairs(skipped) do lines[#lines + 1] = "  " .. name end
    end
    -- scripts by topic
    lines[#lines + 1] = ""
    lines[#lines + 1] = "===== Client scripts by topic (saved under " .. game.PlaceId .. "/words/)"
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
        lines[#lines + 1] = string.format("  %s: %d script(s)%s", group.topic, #hits, #hits > maxPerTopic and (" (first " .. maxPerTopic .. " saved)") or "")
        local topicDir = placeDir .. "/words/" .. safeName(group.topic)
        if #hits > 0 then folder(topicDir) end
        for i, hit in ipairs(hits) do
            if i > maxPerTopic then break end
            local s = hit[1]
            pcall(writefile, topicDir .. "/" .. safeName(full(s)) .. ".lua", "-- " .. full(s) .. " [" .. s.ClassName .. "]\n" .. sources[s])
            lines[#lines + 1] = string.format("    %-12s %s  (has %s)", s.ClassName, full(s), hit[2])
        end
    end
    lines[#lines + 1] = ""
    lines[#lines + 1] = string.format("===== Remote commands the hub sends (looked for in %d client scripts)", #all)
    for remote, list in pairs(hubCommands) do
        lines[#lines + 1] = "  " .. remote .. ":"
        for _, arg in ipairs(list) do
            local found = where[arg]
            lines[#lines + 1] = string.format("    %-14s %s", arg, found and ("game sends it too: " .. table.concat(found, ", "))
                or "not in the client code (the server may still take it)")
        end
    end
elseif scanRemotes then
    lines[#lines + 1] = ""
    lines[#lines + 1] = "===== Remote commands: no decompile() in this executor"
end

table.insert(lines, 3, "")
table.insert(lines, 4, #missing == 0 and "Nothing the hub needs is missing here." or ("Missing here (" .. #missing .. "):"))
for i, m in ipairs(missing) do table.insert(lines, 4 + i, "  " .. m) end

local report = table.concat(lines, "\n")
local reportPath = dir .. "/report_" .. game.PlaceId .. ".txt"
pcall(writefile, reportPath, report)
pcall(function() if setclipboard then setclipboard(report) end end)
print(report)
notify((#missing == 0 and "All there" or (#missing .. " missing")) .. " - report copied, also in " .. reportPath)
say("done: " .. (#missing == 0 and "nothing missing" or (#missing .. " missing")) .. " · report copied to the clipboard")
task.delay(8, function() if status then pcall(function() status.holder:Destroy() end) end end)
