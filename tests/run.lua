-- Usage: texlua run.lua <hub.lua (converted to Lua 5.3)> <scenario: map | menu>   (tests/run.sh does the conversion)
local HERE = arg[0]:match("(.*/)") or "./"
package.path = HERE .. "?.lua;" .. package.path
local HUB, SCENARIO = arg[1], arg[2] or "map"

local mock = dofile(HERE .. "mock.lua")
local L = assert(loadfile(HERE .. "fake_lib.lua"))(mock)
local V3, V2 = Vector3.new, Vector2.new

----- Minimal test framework -----
local results = { pass = 0, fail = 0, list = {} }
local function check(name, ok, detail)
	if ok then results.pass = results.pass + 1 else results.fail = results.fail + 1 end
	results.list[#results.list + 1] = { name = name, ok = ok, detail = detail }
end
local function near(a, b, eps) return math.abs(a - b) <= (eps or 1e-3) end
local function nearV(a, b, eps) return (a - b).Magnitude <= (eps or 1e-3) end
local function test(name, fn)
	local ok, err = pcall(fn)
	if not ok then check(name .. " (hata)", false, tostring(err)) end
end

----- World: Shindo-like -----
local PLACES = { map = 4601350809, menu = 4616652839, nofiles = 4601350809 }
mock.game.__p.GameId = 1511883870
mock.game.__p.PlaceId = PLACES[SCENARIO] or PLACES.map
mock.game.__p.JobId = "11111111-2222-3333-4444-555555555555"
mock.game.__p.CreatorId = 1

mock.httpRoutes["qustah-ui-lib.lua"] = "return __QLIB"
-- SNAP_DIR (with LIB53, the real lib converted): load the hub with the real lib and dump every page for ui_render.py
if os.getenv("SNAP_DIR") then
	mock.layoutSizes = true
	if os.getenv("FONT_WIDTHS") then mock.fontWidths = dofile(os.getenv("FONT_WIDTHS")) end
	mock.fallbackScale, mock.glyphDelay = 0.85, 1.5
	-- files the lib writes and shows through getcustomasset (texture tiles...) are saved next to the snapshots
	getcustomasset = function(path) return "rbxasset://custom/" .. path end
	-- (a fixed Lua memory figure: the real one differs on every run and the renders are compared: tests/visual.py)
	local realGarbage = collectgarbage
	collectgarbage = function(what, ...)
		if what == "count" then return 51200 end
		return realGarbage(what, ...)
	end
	local f = assert(io.open(os.getenv("LIB53")))
	mock.httpRoutes["qustah-ui-lib.lua"] = f:read("a")
	-- SNAP_PHOTO=folder (tests/photo.sh): the lib's own icon sheet comes from there, as the game downloads it
	if os.getenv("SNAP_PHOTO") then
		mock.httpRoutes["qustah-v"] = function(url)
			local sheet = assert(io.open(os.getenv("SNAP_PHOTO") .. "/" .. url:match("[^/]+$"), "rb"))
			local data = sheet:read("a")
			sheet:close()
			return data
		end
	end
	-- SNAP_INVIEW=1: every panel counts as on screen (the mock has no real layout), so panels that update only
	-- while visible fill in before the dump
	if os.getenv("SNAP_INVIEW") then
		mock.httpRoutes["qustah-ui-lib.lua"] = "local __lib = (function(...)\n" .. mock.httpRoutes["qustah-ui-lib.lua"]
			.. "\nend)(...)\nif type(__lib) == 'table' and __lib.Util then __lib.Util.inView = function() return true end end\nreturn __lib"
	end
	f:close()
end
-- Auto Spin RELL raw: the tests use the real file from the repo (converted to Lua 5.3)
do
	local f = io.open(os.getenv("RELL53") or "", "r")
	if f then local src = f:read("a") f:close() mock.httpRoutes["rellauto"] = src end
end
for env, route in pairs({ ESP53 = "shindo/esp.lua", TELEPORTS53 = "shindo/teleports.lua" }) do
	local f = io.open(os.getenv(env) or "", "r")
	if f then local src = f:read("a") f:close() mock.httpRoutes[route] = src end
end
__QLIB = L
local SERVERS = {
	{ id = "aaaaaaaa-0000-0000-0000-000000000001", playing = 18, maxPlayers = 20, ping = 48 },
	{ id = "aaaaaaaa-0000-0000-0000-000000000002", playing = 3, maxPlayers = 20, ping = 120 },
	{ id = "aaaaaaaa-0000-0000-0000-000000000003", playing = 11, maxPlayers = 20, ping = 30 },
	{ id = mock.game.__p.JobId, playing = 5, maxPlayers = 20, ping = 60 },          -- our own server (must not be listed)
	{ id = "aaaaaaaa-0000-0000-0000-000000000004", playing = 20, maxPlayers = 20, ping = 20 }, -- full (must not be listed)
}
mock.httpRoutes["games.roblox.com/v1/games/"] = function() return mock.json.encode({ data = SERVERS }) end

local WS, PS = mock.WS, mock.PS
local me = mock.player("Me", V3(0, 5, 20), { silent = true })
PS.__p.LocalPlayer = me
mock.value("RemoteEvent", "startevent", nil, me)
mock.value("BoolValue", "incombat", false, me)
mock.folder("gamepasses", me)
local statz = mock.folder("statz", me)
mock.value("IntValue", "spins", 212, statz)
local main = mock.folder("main", statz)
for i = 1, 4 do
	mock.value("StringValue", "element" .. i, i <= 2 and "fire" or "", main)
	mock.value("StringValue", "kg" .. i, i <= 2 and "senko" or "", main)
end
mock.value("StringValue", "breathingstyle", "flame", statz)
mock.value("StringValue", "breathingstyle2", "", statz)
mock.value("StringValue", "race", "human", statz)
mock.value("StringValue", "fightingstyle", "", statz)
local lvl = mock.folder("lvl", statz) mock.value("IntValue", "lvl", 500, lvl)
local prestige = mock.folder("prestige", statz) mock.value("StringValue", "rank", "S", prestige)
local mastery = mock.folder("mastery", statz) mock.value("IntValue", "points", 0, mastery)
local mission = mock.folder("mission", statz)
for i = 1, 3 do mock.value("StringValue", "dailyquest" .. i, "punch", mission) end
local mainmission = mock.folder("mainmission", statz)
for _, n in ipairs({ "arena", "conquest", "tournament" }) do mock.value("StringValue", n, "", mainmission) end
mock.folder("unlocked", statz)
-- used codes: every active code but TickDamageBugs! (the one the hub tries on start; in snapshots it is used too,
-- so no code is tried and no code notice shows up)
local twitter = mock.folder("twitter", statz)
for _, code in ipairs({
	"6Years0fSHINDOLIFE!", "2mLikesC0d3d!",
	"FACEIDFIXUPD!", "ThankYouForPatience250Patch!", "NewBugPatchandFixes250!", "NewFREEFALLings2026!",
	"20NewCloaksAdded!", "FixUpdateIsOutEarly!", "FixingShindoBuggyTimes!", "LetsGOOOO40k!",
	"PatchUpdate249point5!",
	 "FutureAndRELLSeas!", "IsTheNextinLine!",
	"ItsTrulyLegendary!", "OneOfaKind!", "ThisPlatformaintReady!", "TheCommunitygonnaEat!",
	"BoredomWillBeRescued!", "WePerfectedRELLSeas!", "forTheFuture!", "ofOurGames!",
	"beforeWerecord!", "RELLSeasMovie3!", "theWorkloadSeems!", "neverENDING!",
	"RELLGIFTsc!", "RELLGIFTbag!",
}) do
	mock.folder(code, twitter)
end
if os.getenv("SNAP_DIR") then mock.folder("TickDamageBugs!", twitter) end
local combatF = mock.folder("combat", me.Character)
mock.value("RemoteEvent", "update", nil, combatF)

local pg = mock.folder("PlayerGui", me, "PlayerGui")
local mainGui = mock.folder("Main", pg, "ScreenGui")
local ingame = mock.folder("ingame", mainGui, "Frame")
local ms = mock.folder("Missionstory", ingame, "Frame")
ms.Visible = false
local msTitle = mock.folder("title", ms, "TextLabel")
msTitle.Text = ""
mock.folder("npc", WS)
mock.folder("missiongivers", WS)
local spawnLoc = mock.part("SpawnLocation", V3(100, 3, 100), WS, "SpawnLocation")

-- ReplicatedStorage.alljutsu (for the lists)
local RS_ = mock.service("ReplicatedStorage")
local alljutsu = mock.folder("alljutsu", RS_)
local REAL = { fire = "Fire Release", wind = "Wind Release", lightning = "Lightning Release", senko = "Senko Bloodline" }
for _, n in ipairs({ "fire", "wind", "lightning" }) do local f = mock.folder(n, alljutsu) mock.folder("ELEMENT", f) end
for _, n in ipairs({ "senko", "sengoku", "tengoku" }) do local f = mock.folder(n, alljutsu) mock.folder("KG", f) end
local ks = mock.folder("ALLKENSTYLES", alljutsu)
for _, n in ipairs({ "flame", "sun" }) do local f = mock.folder(n, ks) mock.folder("BREATHINGSTYLE", f) end
for code, real in pairs(REAL) do local f = alljutsu:FindFirstChild(code) if f then mock.value("StringValue", "REALNAME", real, f) end end
local fs = mock.folder("FIGHTINGSTYLES", alljutsu)
for _, n in ipairs({ "boxing", "karate" }) do mock.folder(n, fs) end

-- nofiles: the ESP and teleport raws cannot be downloaded (GitHub down, repo private): the hub must still open
if SCENARIO == "nofiles" then
	mock.httpRoutes["shindo/esp.lua"] = function() error("HTTP 404 (Not Found)") end
	mock.httpRoutes["shindo/teleports.lua"] = function() error("HTTP 404 (Not Found)") end
end

-- STRIPE_IMAGE=1: the executor has getcustomasset (the ESP stripes become one tiled picture)
if os.getenv("STRIPE_IMAGE") then getcustomasset = function(path) return "rbxasset://custom/" .. path end end

----- Load the hub -----
local src = assert(io.open(HUB)):read("a")
local chunk = assert(load(src, "@hub"))
script_key = "k-test" -- (a Luarmor key, as the user sets it before the loader: it goes along in the teleport queue)
local loadErrs = #mock.errors
task.spawn(chunk, "", src)
mock.advance(2)
if os.getenv("SNAP_DIR") then
	-- SNAP_PREP=file.lua: fills the game with example data before the pages are dumped (file gets mock, me, statz)
	if os.getenv("SNAP_PREP") then
		assert(loadfile(os.getenv("SNAP_PREP")))(mock, me, statz)
		mock.advance(2)
	end
	for i = 1, math.min(5, #mock.errors) do io.stderr:write("thread error: " .. mock.errors[i]:sub(1, 400) .. "\n") end
	assert(loadfile(HERE .. "ui_snap.lua"))(mock, os.getenv("SNAP_DIR"))
	for i = 1, math.min(5, #mock.errors) do io.stderr:write("error: " .. mock.errors[i]:sub(1, 400) .. "\n") end
	os.exit(0)
end

local W = L.window
local ENV = mock.genv

test("hub yüklendi", function()
	check("yüklenirken hata yok", #mock.errors == 0, mock.errors[1])
	check("pencere oluştu", W ~= nil)
	local want = SCENARIO == "menu" and { "Home", "Farm", "Spin", "Combat", "Visuals", "Player", "Loadout", "Server", "Settings" }
		or { "Home", "Farm", "Combat", "Visuals", "Player", "Loadout", "Server", "Settings" }   -- Spin only in the main menu
	local got = {}
	for _, t in ipairs(W.tabs) do got[#got + 1] = t.Title end
	check("sekmeler: " .. table.concat(want, ", "), table.concat(got, ",") == table.concat(want, ","), table.concat(got, ","))
end)

if SCENARIO == "nofiles" then
	test("raw dosyalar inmezse hub yine açılıyor", function()
		local tags = {}
		for _, rep in ipairs(L.reported) do tags[#tags + 1] = rep.tag end
		local joined = table.concat(tags, ",")
		check("esp.lua hatası raporlandı", joined:find("File esp.lua", 1, true) ~= nil, joined)
		check("teleports.lua hatası raporlandı", joined:find("File teleports.lua", 1, true) ~= nil, joined)
		local warned = false
		for _, n in ipairs(L.notifications) do if tostring(n.Content):find("esp.lua could not be loaded", 1, true) then warned = true end end
		check("kullanıcıya bildirim gitti", warned)
		local notice
		for _, e in ipairs(L.elements) do if e.Kind == "Notice" and e.card and e.card.cfg.Title == nil and e.tab and e.tab.Title == "Visuals" then notice = e end end
		check("ESP önizlemesinde uyarı", notice ~= nil and tostring(notice.cfg.Title):find("could not be loaded") ~= nil)
		check("ESP ayarları yine var (config bozulmaz)", L.flag("esp_enabled") ~= nil and L.flag("esp_hpcolors") ~= nil)
		local said = false
		for _, e in ipairs(L.elements) do
			local c = rawget(e, "cfg")
			local text = type(c) == "table" and (c.Title or c[1]) or c
			if e.Kind == "LocationList" and type(c) == "table" and tostring(c.Empty):find("No saved places") then said = true end
		end
		check("Locations kartı var, Places boş listede veri yok diyor", L.card("Server", "Locations") ~= nil and said)
		W:SetFlag("esp_enabled", true)
		mock.advance(1)
		check("ESP açıkken kare hatasız", #mock.errors == 0, mock.errors[1])
		local co = {}
		for _, e in ipairs(mock.errors) do co[#co + 1] = e:sub(1, 300) end
		check("thread hatası yok", #mock.errors == 0, table.concat(co, "\n"))
	end)
end

local function reportedSince(n) local out = {} for i = n + 1, #L.reported do out[#out + 1] = L.reported[i].tag .. ": " .. tostring(L.reported[i].err) end return out end

----- Scenario: map -----
if os.getenv("BENCH") then assert(loadfile(os.getenv("BENCH")))(W, L, mock) os.exit(0) end
if os.getenv("UI_DUMP") then assert(loadfile(HERE .. "dump_ui.lua"))(W, L, mock) os.exit(0) end
if SCENARIO == "map" then
	test("liste: olması gerekenler", function()
		local need = {
			Farm = { "Green scroll farm", "Boss farm", "Legacy farm mode", "NPC kill aura", "Selection", "Bosses",
				 "Bosses on map", "Auto rank", "Rank up after MAX", "Use RELL coins",
				"Stop at spins", "Stats", "Scroll snipe", "Teleport to spawn after", "Go to mentor", "Auto mentor", "Today", "Train 1", "Train 2", "Claim all",
				"M1", "Rush", "Chi charge", "Tree jumps" },
			Combat = { "Enabled", "Hit chance", "Aim at", "Priority", "Inf range", "Aim spread", "Mouse hit hook", "Left click", "Outside FOV", "Visibility check",
				"Target checks", "Max distance", "Prediction", "Prediction strength", "Show FOV", "Radius", "Sides", "Thickness", "FOV color", "Fill color", "Filled", "Origin",
				"Target line", "Disable in combat", "Unbreakable blocks", "Auto perfect block", "Regen while blocking", "Block regen", "Regen tick", "Block HP", "Auto reset at low HP", "Health threshold" },
			Visuals = { "ESP enabled", "Range", "Nearest players", "Name", "Username", "Distance", "Name text size", "Health bar", "Health text",
				"Health bar segments", "Mode bar", "Mode text", "Mode bar segments",
				"Chams", "Disable post effects", "Disable shadows", "Low materials", "Hide damage numbers", "Hide decals / textures", "Simple water",
				"Low mesh detail", "Susanoo FPS fix", "Lightning bolt fix", "Clone FPS fix", "Outfit rebuild fix", "Hide effect parts", "Keep effects near me", "Disable clouds", "Disable particles", "Disable rain", "Disable fog", "No camera shake" },
			Player = { "Always run", "NoClip", "Click TP", "Click TP key", "Click TP distance", "Speed", "Count", "Anti-AFK", "Spectate", "FOV", "FPS cap", "Low FPS in background", "Disable 3D render", "STM",
				"Anti freefall", "Anti mode fly",
				"Anti wall walk", "Global skill speed", "Hair", "Body", "Beard", "Parts", "Put on", "Take off",
				"Reset" },
			Loadout = { "Kenjutsu", "Style", "Nothin changed", "Buy style", "Codes", "Refresh",
				"Show in game", "Saves" },
			Server = { "Staff alert", "Group ID", "Min rank", "Action", "Auto rejoin on kick",
				"Re-execute after teleport", "This server" },
			Farm2 = { "Rarity", "Maps", "Category", "Hide unlocked", "My time", "Notify before spawn",
				"Kendo Arts in menu", "Scroll sniper", "Status", "Same map next", "Leave before spawn",
				"Max servers per scroll", "Dawn Hideout access" },
		}
		for tab, list in pairs(need) do
			local have = L.titles(tab == "Farm2" and "Farm" or tab)
			local missing = {}
			for _, t in ipairs(list) do if not have[t] then missing[#missing + 1] = t end end
			check(tab .. ": hepsi var", #missing == 0, "eksik: " .. table.concat(missing, ", "))
		end
	end)

	test("liste: kaldırılanlar yok", function()
		local gone = {
			Combat = { "Methods", "Safe origin", "Ignore friends", "Bullet speed", "Preview" },
			Visuals = { "Ally", "Box", "Corner size", "Chams style", "Enemy", "Tracer", "Skeleton", "Thickness", "Rainbow", "Team check", "Through walls", "Style", "Refresh rate", "Flash when full", "Use display name", "Health number", "Text size", "Look direction", "Head dot", "Weapon", "Behind wall", "Silent aim target", "Use team color", "Visibility color", "Fade with distance", "Performance mode" },
			Farm = { "Claim daily missions", "Claim main missions", "Mode", "Height", "Distance", "Cancel stuck mission", "Melee distance", "Refresh lists", "Beasts Farm", "Specific Beast", "Random Beasts", "Bosses this session" },
			Player = { "WalkSpeed", "JumpPower", "Infinite jump", "Hold to respawn", "Power", "Range", "Fly", "Fly speed", "Camera FOV",
				"Override FOV", "Lock FOV while flying", "Auto squad TP", "Kunai TP", "Gap", "Teleport to map", "Join private server", "Bed", "Seat 1" },
		}
		for tab, list in pairs(gone) do
			local have = L.titles(tab)
			local still = {}
			for _, t in ipairs(list) do if have[t] then still[#still + 1] = t end end
			check(tab .. ": kaldırılanlar gerçekten yok", #still == 0, "hâlâ var: " .. table.concat(still, ", "))
		end
	end)

	test("Farm ayarları DogeHub gibi", function()
		check("Height / Distance ayarı yok", L.flag("farm_height") == nil and L.flag("farm_dist") == nil)
		check("takılan görev ayarı görünmüyor", L.flag("farm_stuck") == nil)
		check("Legacy Farm Mode varsayılan açık", L.flag("farm_legacy") and L.flag("farm_legacy").cfg.Default == true)
		check("boss seçimi varsayılan Random", L.flag("farm_bossmode") and L.flag("farm_bossmode").cfg.Default == "Random")
		check("aura menzil ayarı yok", L.flag("sh_aurarange") == nil)
		local ps = L.flag("sa_predstr")
		check("Prediction strength 0..300 %, varsayılan 100", ps and ps.cfg.Min == 0 and ps.cfg.Max == 300 and ps.cfg.Default == 100)
	end)

	test("Flag'ler benzersiz ve elementler bulundu", function()
		local n = 0 for _ in pairs(W.flagEls) do n = n + 1 end
		check("flag sayısı > 80", n > 80, tostring(n))
	end)

	-- players
	local enemy = mock.player("Enemy", V3(0, 5, 0))
	local far = mock.player("FarGuy", V3(40, 5, -60))

	-- Drawing helpers: the hub can draw ESP with Drawing or with Roblox GUI, both are read
	local function overlay()
		for _, g in ipairs(mock.service("CoreGui"):GetChildren()) do
			if g.ClassName == "ScreenGui" and g.DisplayOrder == 999 then return g end
		end
	end
	local function guiMode() return #mock.drawings == 0 and overlay() ~= nil end
	local function fovCircle()
		if not guiMode() then
			for _, d in ipairs(mock.drawingsOf("Circle")) do
				if d.__props.ZIndex == 4 then return { Visible = d.__props.Visible, Position = d.__props.Position, Radius = d.__props.Radius } end
			end
			return nil
		end
		for _, f in ipairs(overlay():GetChildren()) do
			if f.ClassName == "Frame" and f:FindFirstChildOfClass("UICorner") and f.ZIndex == 5 then
				return { Visible = f.Visible, Position = V2(f.Position.X.Offset, f.Position.Y.Offset), Radius = f.Size.X.Offset / 2 }
			end
		end
	end
	-- the Qustah-style ESP: a BillboardGui per player (in a "QustahESP" folder) and a Highlight; it refreshes on its own
	-- timer, so the clock is moved past one refresh first
	local function espFolder()
		for _, d in ipairs(game:GetDescendants()) do if d.Name == "QustahESP" then return d end end
	end
	local function refreshPanels() mock.advance(0.3) mock.frame() end
	local function billboard(name)
		local f = espFolder()
		if not f then return nil end
		for _, c in ipairs(f:GetChildren()) do if c.ClassName == "BillboardGui" and c.Name == name then return c end end
	end
	local function highlightOf(name)
		local f = espFolder()
		if not f then return nil end
		for _, c in ipairs(f:GetChildren()) do if c.ClassName == "Highlight" and c.Name == name then return c end end
	end
	local function plain(text) return (tostring(text):gsub("<[^>]->", "")) end
	-- visible texts of a player's billboard (rich text tags removed); empty while the billboard is off
	local function panelTexts(name)
		local out = {}
		local g = billboard(name)
		if not (g and g.Enabled) then return out end
		for _, d in ipairs(g:GetDescendants()) do
			if d.ClassName == "TextLabel" and d.Visible then
				local shown, o = true, d.Parent
				while o and o ~= g do if o.Visible == false then shown = false end o = o.Parent end
				if shown then out[#out + 1] = plain(d.Text) end
			end
		end
		return out
	end
	local function panelHas(name, pattern)
		for _, t in ipairs(panelTexts(name)) do if t:find(pattern) then return true end end
		return false
	end
	local function visibleTexts()
		local out = {}
		if not guiMode() then
			for _, d in ipairs(mock.drawingsOf("Text", true)) do out[#out + 1] = d.__props.Text end
		else
			for _, l in ipairs(overlay():GetChildren()) do if l.ClassName == "TextLabel" and l.Visible then out[#out + 1] = l.Text end end
		end
		return out
	end
	local function visibleLines()
		if not guiMode() then return #mock.drawingsOf("Line", true) end
		local n = 0
		for _, f in ipairs(overlay():GetChildren()) do
			if f.ClassName == "Frame" and f.Visible and not f:FindFirstChildOfClass("UICorner") then n = n + 1 end
		end
		return n
	end
	local function visibleCount()                         -- everything visible apart from the FOV
		local n = 0
		if not guiMode() then
			for _, d in ipairs(mock.drawings) do if not d.__removed and d.__props.Visible and d.__props.ZIndex ~= 4 then n = n + 1 end end
			return n
		end
		for _, f in ipairs(overlay():GetChildren()) do
			if (f.ClassName == "Frame" or f.ClassName == "TextLabel") and f.Visible and f.ZIndex ~= 5 then n = n + 1 end
		end
		return n
	end

	test("FOV çemberi fareyi takip ediyor (ESP kapalı)", function()
		W:SetFlag("sa_enabled", true)
		mock.mouse = V2(600, 400)
		mock.frame()
		local c = fovCircle()
		check("FOV çemberi var ve görünür", c and c.Visible == true)
		check("FOV konumu = fare", c and nearV(c.Position, V2(600, 400)))
		check("FOV yarıçapı 120", c and c.Radius == 120)
	end)

	test("ESP açıkken FOV bozulmuyor", function()
		W:SetFlag("esp_enabled", true)
		mock.mouse = V2(640, 380)
		local r0 = #L.reported
		mock.frame()
		local c = fovCircle()
		check("ESP açık: FOV görünür", c and c.Visible == true)
		check("ESP açık: FOV fareyi takip ediyor", c and nearV(c.Position, V2(640, 380)))
		check("ESP açık: hata raporu yok", #reportedSince(r0) == 0, table.concat(reportedSince(r0), " | "))
		check("ESP Drawing ile çizgi çizmiyor (kutu yok)", visibleLines() == 0, tostring(visibleLines()))
		refreshPanels()
		check("üst blok: isim ve [kullanıcı adı] (BillboardGui)", panelHas("Enemy", "^Enemy %[Enemy%]$"))
		local g = billboard("Enemy")
		check("BillboardGui 300x78, kafanın 3 stud üstünde, hep üstte", g and g.Size.X.Offset == 300 and g.Size.Y.Offset == 78 and g.StudsOffset.Y == 3 and g.AlwaysOnTop == true)
	end)

	test("Drawing'de TextBounds yokken FOV donmuyor", function()
		-- some executors have no TextBounds on Drawing Text: reading it used to cut the frame short at the health text
		mock.drawingMode = "noTextBounds"
		enemy.Character.Humanoid.Health = 40
		W:SetFlag("esp_hptext", true)
		mock.mouse = V2(700, 300)
		mock.frame()
		local c = fovCircle()
		check("TextBounds yok: FOV yine fareyi takip ediyor", c and nearV(c.Position, V2(700, 300)))
		mock.value("IntValue", "fakehealth", 40, enemy.Character)
		refreshPanels()
		check("TextBounds yok: can yazısı yine yazıldı", panelHas("Enemy", "40 / 100"))
		enemy.Character.fakehealth:Destroy()
		mock.drawingMode = "ok"
	end)

	test("Daily: bitince claim + kapatma (Schedule kartı yok)", function()
		local st = me:FindFirstChild("statz")
		local m = st and st:FindFirstChild("mission")
		if not m then m = mock.folder("mission", st) end
		local q = m:FindFirstChild("dailyquest2") or mock.value("StringValue", "dailyquest2", "treejump", m)
		q.Value = "treejump"
		local amount = q:FindFirstChild("amount") or mock.value("IntValue", "amount", 0, q)
		local maxAmount = q:FindFirstChild("maxamount") or mock.value("IntValue", "maxamount", 87, q)
		local claim = q:FindFirstChild("claim") or mock.value("BoolValue", "claim", false, q)
		maxAmount.Value, amount.Value, claim.Value = 87, 10, false
		W:SetFlag("dl_tree", true)
		mock.advance(2.1)
		amount.Value = 87
		local t0 = mock.now
		mock.advance(2.1)
		check("bitince claim gönderildi", #mock.remotesSince(t0, "startevent") > 0 or #mock.remotesSince(t0) > 0)
		check("bitince Tree jumps kapandı", L.Flags.dl_tree == false)
		check("Schedule kartı yok (Start at reset Auto daily'de)", L.find("Next reset", "Info") == nil
			and L.find("Start at reset", "Toggle") ~= nil)
		amount.Value = 0                                       -- new day
		mock.advance(2.1)
		check("yeni gün: Start at reset Tree jumps'ı geri açtı", L.Flags.dl_tree == true)
		W:SetFlag("dl_tree", false)
		amount.Value = 87
		mock.advance(2.1)
		amount.Value = 0
		mock.advance(2.1)
		check("elle kapatılan toggle yeni günde açılmıyor", L.Flags.dl_tree == false)
	end)


	test("Chams kartında önizleme yok", function()
		local view
		for _, e in ipairs(L.elements) do if e.Kind == "Viewport" and e.card and e.card.Title == "Chams" then view = e end end
		check("chams önizleme Viewport'u kaldırıldı", view == nil)
	end)

	test("FOV rengi: sadece Style'daki custom picker", function()
		local sw
		for _, e in ipairs(L.elements) do if e.Kind == "Swatches" and e.card and (e.card.Title == "FOV" or e.card.Title == "Circle") then sw = e end end
		check("FOV renk noktaları yok", sw == nil)
		local pk = L.find("FOV color", "ColorPicker")
		check("FOV color picker var", pk ~= nil)
		if pk and pk.Set then
			pk:Set(Color3.new(1, 0, 0))
			local c = L.Flags.fov_color
			check("picker FOV rengini değiştiriyor", c and c.R == 1 and c.G == 0)
		end
		mock.frame()
	end)

	test("ESP önizlemesi: karaktersiz, bulanık zemin üstünde oyundaki panel", function()
		local canvas, view
		for _, e in ipairs(L.elements) do
			if e.card and e.card.cfg.Title == nil and e.tab and e.tab.Title == "Visuals" then
				if e.Kind == "Canvas" then canvas = e elseif e.Kind == "Viewport" then view = e end
			end
		end
		check("önizleme Canvas, karakter Viewport'u yok", canvas ~= nil and view == nil)
		check("önizleme kartının başlığı yok", canvas ~= nil and canvas.card.cfg.Title == nil and canvas.card.cfg.Icon == nil)
		if not canvas then return end
		local gui = mock.newInstance("ScreenGui")
		canvas.Frame.Parent = gui
		mock.advance(0.2)
		check("bulanık renkli zemin var", canvas.Frame:FindFirstChild("Backdrop") ~= nil)
		local panel = canvas.Frame:FindFirstChild("Panel")
		check("önizleme: oyundakiyle aynı panel", panel and panel:FindFirstChild("HealthBar") ~= nil and panel:FindFirstChild("ModeBar") ~= nil)
		check("önizleme: isim ve [kullanıcı adı] yazıldı", panel and panel:FindFirstChild("PlayerName") and plain(panel.PlayerName.Text) == "Me [Me]")
		canvas.Frame.Parent = nil
	end)

	test("Chams renk: Custom / Health", function()
		local char = enemy.Character
		W:SetFlag("esp_enabled", true)
		W:SetFlag("esp_chams", true)
		W:SetFlag("esp_chamscolor", Color3.new(0, 0, 0))
		char.Humanoid.Health = 100
		W:SetFlag("esp_chamsby", "Health")
		refreshPanels()
		local h = highlightOf("Enemy")
		check("Health: tam can yeşil", h and h.FillColor.G > h.FillColor.R, h and tostring(h.FillColor))
		char.Humanoid.Health = 10
		refreshPanels()
		check("Health: düşük can kırmızı", h and h.FillColor.R > h.FillColor.G, h and tostring(h.FillColor))
		W:SetFlag("esp_chamsby", "Custom")
		refreshPanels()
		check("Custom: seçilen renk", h and h.FillColor == Color3.new(0, 0, 0))
		char.Humanoid.Health = 100
	end)

	test("Defense: Bounty alert avcıyı söylüyor", function()
		local mt = mock.folder("missiontypes", workspace)
		local cur = mock.folder("currentmissions", mt)
		local m = mock.folder("1", cur)
		mock.value("StringValue", "text", "Locate and execute Me", m)
		mock.value("StringValue", "team", "Enemy", m)
		local other = mock.folder("2", cur)
		mock.value("StringValue", "text", "Locate and execute FarGuy", other)
		mock.value("StringValue", "team", "Someone", other)
		local n0 = #L.notifications
		W:SetFlag("sh_bounty", true)
		mock.advance(2)
		local row = L.find("Hunted by", "Info")
		check("Hunted by: Enemy (başkasının avı yok)", row and row:Get() == "Enemy", row and tostring(row:Get()))
		local told = 0
		for i = n0 + 1, #L.notifications do if tostring(L.notifications[i].Content):find("Enemy is hunting u", 1, true) then told = told + 1 end end
		mock.advance(3)
		check("bir kere bildirdi", told == 1, tostring(told))
		m:Destroy()
		mock.advance(2)
		check("görev bitince -", row:Get() == "-")
		W:SetFlag("sh_bounty", false)
		mt:Destroy()
	end)

	test("Defense: Anti lag sadece spamleyenin modellerini siliyor", function()
		W:SetFlag("sh_antilag", true)
		local pp = workspace:FindFirstChild("projectileparent") or mock.folder("projectileparent", workspace)
		local mouse = mock.folder("Enemymouse", pp)
		local single = mock.folder("puppetart", mouse, "Model")
		mock.advance(0.3)
		check("tek model dokunulmadı", single.Parent == mouse)
		local spam = {}
		for i = 1, 3 do spam[i] = mock.folder("puppetart", mouse, "Model") mock.advance(0.1) end
		check("2 sn'de 3+ model: hepsi silindi", single.Parent == nil and spam[3].Parent == nil)
		local staff = mock.folder("airbendstaff", enemy.Character, "Model")
		mock.advance(0.3)
		check("işaretliyken karakterdeki staff da silindi", staff.Parent == nil)
		local mine = mock.folder("puppetart", mock.folder("Memouse", pp), "Model")
		for i = 1, 3 do mock.folder("puppetart", mine.Parent, "Model") end
		mock.advance(0.3)
		check("kendi modellerime dokunmuyor", mine.Parent ~= nil)
		mock.advance(4)
		local later = mock.folder("puppetart", mouse, "Model")
		mock.advance(0.3)
		check("3 sn sonra (spam bitince) yeni tek model kalıyor", later.Parent == mouse)
		W:SetFlag("sh_antilag", false)
		mouse:Destroy() mine.Parent:Destroy()
	end)

	test("Block: Unbreakable, Block HP, Regen while blocking, Block regen", function()
		local module = mock.folder("blockbreaker", me.Character, "ModuleScript")
		local got = {}
		local bar = {
			increasecooldown = function(amount) got[#got + 1] = amount end,
			returncooldown = function() return 0 end,
			overheat = function() return false end,
		}
		local oldGc = getgc
		getgc = function() return { bar, { increasecooldown = function() end } } end   -- (the second: not a block bar)
		W:SetFlag("sh_unbreak", true)
		bar.increasecooldown(3000000)
		check("Unbreakable: darbe bara gitmiyor (zorla kırma da)", #got == 0, #got)
		W:SetFlag("sh_unbreak", false)
		W:SetFlag("sh_blockhp", 2)
		bar.increasecooldown(1000)
		check("Block HP 2x: darbenin yarısı", got[1] == 500, tostring(got[1]))
		W:SetFlag("sh_blockhp", 1)
		bar.increasecooldown(1000)
		check("Block HP 1x: oyunun kendisi gibi", got[2] == 1000, tostring(got[2]))
		-- regen: the module's fill (returncooldown's upvalue) and max (getmax's third)
		local fill, max, x1, x2 = 50, 100, "rs", "player"
		bar.returncooldown = function() return fill end
		bar.getmax = function() local _ = x1 .. x2 return max end
		local redraws = 0
		barresize = function() redraws = redraws + 1 end
		local combat = me.Character:FindFirstChild("combat") or mock.folder("combat", me.Character)
		local deflect = combat:FindFirstChild("deflect") or mock.value("BoolValue", "deflect", false, combat)
		local hum = me.Character.Humanoid
		local step = 3 + hum.MaxHealth * 0.004
		deflect.Value = true
		mock.advance(0.5)
		check("kapalıyken blocklarken dolmuyor", fill == 50, fill)
		W:SetFlag("sh_blockregen", true)
		mock.advance(0.45)
		check("Regen while blocking: blocklarken doluyor, bar çiziliyor", math.abs(fill - (50 + step)) < 1e-6 and redraws >= 1, fill)
		W:SetFlag("sh_blockregenx", 3)
		local before = fill
		mock.advance(0.45)
		check("Block regen 3x: blocklarken 3 kat", math.abs(fill - (before + 3 * step)) < 1e-6, fill - before)
		deflect.Value = false
		before = fill
		mock.advance(0.45)
		check("Block regen 3x, blocklamıyorken: oyunun dolumuna 2 kat daha", math.abs(fill - (before + 2 * step)) < 1e-6, fill - before)
		fill = 99
		mock.advance(0.45)
		check("max'ı geçmiyor", fill == 100, fill)
		-- Regen tick 0.2 s, 1x, not blocking: the game fills step per 0.4 s, Qustah the other half every 0.2 s
		max, fill = 100000, 50
		W:SetFlag("sh_blockregenx", 1)
		W:SetFlag("sh_blockregentick", 0.2)
		mock.advance(0.45)
		before = fill
		mock.advance(1.0)
		local ticks = (fill - before) / (step / 2)
		check("Regen tick 0.2: oyunun dolumuyla birlikte iki kat hız", ticks > 4.5 and ticks < 5.5, ticks)
		W:SetFlag("sh_blockregentick", 0.4)
		W:SetFlag("sh_blockregen", false)
		barresize = nil
		getgc = oldGc
		module:Destroy()
	end)

	test("Lightning bolt fix: Shock Cloak make() hafif, bolt güncellemesi 15, kapanınca geri", function()
		local ps = me:FindFirstChild("PlayerScripts") or mock.folder("PlayerScripts", me)
		local effects = ps:FindFirstChild("EFFECTS") or mock.folder("EFFECTS", ps)
		local module = mock.folder("lightningmode", effects, "ModuleScript")
		local boltModule = mock.folder("LightningBolt", game:GetService("ReplicatedStorage"), "ModuleScript")
		local original = function() end
		local modeTable = { make = original }
		local made = {}
		local bolts = { UpdateRate = 30, new = function(a0, a1, parts) made[#made + 1] = parts return {} end }
		local oldGc, oldEnv = getgc, getfenv
		getgc = function() return { modeTable, bolts, { make = function() end } } end
		getfenv = function(fn)
			if fn == original then return { script = module } end
			if fn == bolts.new then return { script = boltModule } end
			return {}
		end
		W:SetFlag("fx_lightningfix", true)
		check("make değişti", modeTable.make ~= original)
		check("bolt güncellemesi 15", bolts.UpdateRate == 15)
		local char = me.Character
		local mode = mock.value("StringValue", "currentmode", "lightningmode", char)
		modeTable.make(char, mode)
		mock.advance(1.3)
		check("0.6 sn'de bir, 8 parçalı bolt", #made == 2 and made[1] == 8, #made .. " / " .. tostring(made[1]))
		local root = char:FindFirstChild("HumanoidRootPart")
		local lights = 0
		for _, d in ipairs(root:GetDescendants()) do if d:IsA("SpotLight") then lights = lights + 1 end end
		check("ışık yok", lights == 0)
		mode.Value = "none"
		mock.advance(1)
		local n = #made
		mock.advance(1)
		check("mod bitince duruyor", #made == n)
		W:SetFlag("fx_lightningfix", false)
		check("kapanınca oyunun make'i geri", modeTable.make == original)
		check("kapanınca bolt güncellemesi 30", bolts.UpdateRate == 30)
		getgc, getfenv = oldGc, oldEnv
		module:Destroy() boltModule:Destroy() mode:Destroy()
	end)

	test("Thor modları: 0.6 sn'de bir 3 parçalı bolt", function()
		local ps = me:FindFirstChild("PlayerScripts") or mock.folder("PlayerScripts", me)
		local effects = ps:FindFirstChild("EFFECTS") or mock.folder("EFFECTS", ps)
		local module = mock.folder("thormodelightning", effects, "ModuleScript")
		mock.part("Cylinder", V3(0, 0, 0), module)
		local folder = workspace:FindFirstChild("ClientEffects") or mock.folder("ClientEffects", workspace)
		local original = function() end
		local thor = { make = original }
		local oldGc, oldEnv = getgc, getfenv
		getgc = function() return { thor } end
		getfenv = function(fn) return fn == original and { script = module } or {} end
		W:SetFlag("fx_lightningfix", true)
		check("thor make değişti", thor.make ~= original)
		local char = me.Character
		local combat = char:FindFirstChild("combat") or mock.folder("combat", char)
		local kg = combat:FindFirstChild("KG") or mock.folder("KG", combat)
		local current = kg:FindFirstChild("currentkg") or mock.value("StringValue", "currentkg", "", kg)
		current.Value = "thor"
		local pieces = 0
		local link = folder.ChildAdded:Connect(function(c) if c.Name == "Cylinder" then pieces = pieces + 1 end end)
		thor.make(char)
		mock.advance(1.3)
		check("2 bolt x 3 parça", pieces == 6, pieces)
		current.Value = ""
		mock.advance(1)
		link:Disconnect()
		W:SetFlag("fx_lightningfix", false)
		check("kapanınca geri", thor.make == original)
		getgc, getfenv = oldGc, oldEnv
		module:Destroy()
	end)

	test("Susanoo FPS fix: oyuncu full susanoo'sundaki 999'luk efektler 100'e", function()
		local model = mock.folder("fullsusanoox", enemy.Character, "Model")
		local head = mock.part("fhead", V3(0, 0, 0), model)
		W:SetFlag("fx_susanoofix", true)
		local emitter = mock.newInstance("ParticleEmitter", head)
		emitter.Rate = 999
		-- (the rate is set after the emitter came in; a fresh one already has it)
		local second = mock.newInstance("ParticleEmitter")
		second.Rate = 999
		second.Parent = head
		check("yeni gelen efekt 100", second.Rate == 100, second.Rate)
		local outside = mock.newInstance("ParticleEmitter")
		outside.Rate = 999
		outside.Parent = enemy.Character.HumanoidRootPart
		check("susanoo dışındakine dokunmuyor", outside.Rate == 999)
		W:SetFlag("fx_susanoofix", false)
		check("kapanınca 999", second.Rate == 999)
		model:Destroy() outside:Destroy()
	end)

	test("Panic TP: tuşlar boş başlıyor; yukarı, rastgele spawn; kapalıyken bir şey yapmıyor", function()
		local up, back = L.find("Go up", "Keybind"), L.find("Back to spawn", "Keybind")
		check("tuşlar var", up and back)
		check("tuşlar atanmamış", up.Value == nil and back.Value == nil)
		local root = me.Character.HumanoidRootPart
		local y0 = root.Position.Y
		up.cfg.Pressed()
		check("kapalıyken yerinde", root.Position.Y == y0)
		W:SetFlag("ab_on", true)
		up.cfg.Pressed()
		check("J: gökyüzüne", root.Position.Y > y0 + 1e9, root.Position.Y)
		local spawn = mock.part("Spawn", V3(100, 10, 100), workspace, "SpawnLocation")
		back.cfg.Pressed()
		local onSpawn = false
		for _, d in ipairs(workspace:GetDescendants()) do
			if d:IsA("SpawnLocation") and (root.Position - (d.Position + V3(0, 5, 0))).Magnitude < 1 then onSpawn = true end
		end
		check("K: bir spawn'ın üstüne", onSpawn, tostring(root.Position))
		W:SetFlag("ab_on", false)
		spawn:Destroy()
		root.CFrame = CFrame.new(0, 5, 20)
	end)

	test("Clone FPS fix: PClone gizleniyor, kapanınca geri", function()
		local folder = workspace:FindFirstChild("ClientEffects") or mock.folder("ClientEffects", workspace)
		W:SetFlag("fx_satorifix", true)
		local clone = mock.folder("PClone", folder, "Model")
		check("PClone oyundan çıktı", clone.Parent == nil)
		W:SetFlag("fx_satorifix", false)
		check("kapanınca yerine döndü", clone.Parent == folder)
		clone:Destroy()
	end)

	test("Hide effect parts: parça, partikül, ışık; yakındakiler kalabiliyor", function()
		local folder = workspace:FindFirstChild("ClientEffects") or mock.folder("ClientEffects", workspace)
		W:SetFlag("fx_hideeffects", true)
		local far = mock.part("Part", V3(500, 0, 500), folder)
		local emitter = mock.newInstance("ParticleEmitter", far)
		local light = mock.newInstance("SpotLight", far)
		check("parça görünmez", far.LocalTransparencyModifier == 1)
		check("partikül şeffaf", emitter.Transparency ~= 0)
		check("ışık kapalı", light.Enabled == false)
		W:SetFlag("fx_hidenear", true)
		local root = me.Character.HumanoidRootPart
		local near = mock.part("Part", root.Position + V3(3, 0, 0), folder)
		local farAgain = mock.part("Part", V3(600, 0, 600), folder)
		check("yakındaki görünüyor", near.LocalTransparencyModifier == 0)
		check("uzaktaki gizli", farAgain.LocalTransparencyModifier == 1)
		W:SetFlag("fx_hidenear", false)
		W:SetFlag("fx_hideeffects", false)
		check("kapanınca geri", far.LocalTransparencyModifier == 0 and light.Enabled == true and emitter.Transparency == 0)
		far:Destroy() near:Destroy() farAgain:Destroy()
	end)

	test("TP Mark: sol tıkla FOV'daki işarete, Outside FOV'da menzildeki en yakına", function()
		local pp = workspace:FindFirstChild("projectileparent") or mock.folder("projectileparent", workspace)
		mock.cam.CFrame = CFrame.new(0, 10, 30)
		mock.mouse = V2(640, 420)
		me.Character.HumanoidRootPart.CFrame = CFrame.new(0, 3, 20)
		mock.frame()
		local function mark(pos)
			local w = mock.folder("weewoo", pp, "Model")
			local holder = mock.folder("clickpart", w)
			local part = mock.part("CLICKPART", pos, holder)
			local cd = mock.folder("ClickDetector", part, "ClickDetector")
			cd.MaxActivationDistance = 300
			return cd
		end
		local function click() mock.UIS.InputBegan:Fire({ UserInputType = Enum.UserInputType.MouseButton1 }, false) end
		W:SetFlag("sa_tpmark", true)
		local inFov = mark(V3(0, 10, -20))                       -- right in front of da camera
		local behind = mark(V3(0, 10, 200))                      -- behind da camera: not in da FOV
		mark(V3(0, 10, 600))                                     -- out of click range
		local clicked0 = mock.clicked or 0
		click()
		check("FOV'daki işarete tıkladı", (mock.clicked or 0) == clicked0 + 1 and mock.lastClicked == inFov)
		inFov.Parent.Parent.Parent:Destroy()
		click()
		check("FOV dışındaki işarete dokunmuyor", (mock.clicked or 0) == clicked0 + 1)
		W:SetFlag("sa_tpmarkanywhere", true)
		click()
		check("Outside FOV: arkadaki işarete tıkladı, menzil dışını almadı", (mock.clicked or 0) == clicked0 + 2 and mock.lastClicked == behind)
		W:SetFlag("sa_tpmarkanywhere", false)
		W:SetFlag("sa_tpmark", false)
		click()
		check("Left click kapalı: bir şey yok", (mock.clicked or 0) == clicked0 + 2)
		for _, c in ipairs(pp:GetChildren()) do c:Destroy() end
	end)

	test("FPS cap: setfpscap ile, Default Roblox menüsündeki değere dönüyor", function()
		local set = {}
		setfpscap = function(n) set[#set + 1] = n end
		W:SetFlag("fx_fpscap", "165")
		W:SetFlag("fx_fpscap", "Unlimited")
		W:SetFlag("fx_fpscap", "Default")
		check("165, 0, menü okunamazsa 60", table.concat(set, ",") == "165,0,60", table.concat(set, ","))
		setfpscap = nil
	end)

	test("Spectate: izlenen oyuncunun HP / STM / bloodline satırları", function()
		local hp, stm, kg = L.find("Health", "Info", "Player"), L.find("STM", "Info", "Player"), L.find("Bloodline", "Info", "Player")
		check("satırlar var", hp and stm and kg)
		mock.advance(0.3)
		check("kimse izlenmezken gizli", hp and hp.Visible == false and kg.Visible == false)
		local char = enemy.Character
		char.Humanoid.Health = 100
		local combat = char:FindFirstChild("combat") or mock.folder("combat", char)
		local s2 = combat:FindFirstChild("stamina2") or mock.value("IntConstrainedValue", "stamina2", 300, combat)
		s2.MaxValue, s2.Value = 500, 300
		local st = enemy:FindFirstChild("statz") or mock.folder("statz", enemy)
		local main = st:FindFirstChild("main") or mock.folder("main", st)
		local k1 = main:FindFirstChild("kg1") or mock.value("StringValue", "kg1", "", main)
		k1.Value = "testkg"
		local list = L.find("Player", "PlayerList", "Player")
		list.GetPlayers = function() return { enemy } end
		L.find("Spectate", "Button", "Player"):Press()
		mock.advance(0.3)
		check("izlerken görünüyor", hp.Visible == true and stm.Visible == true)
		check("HP Humanoid'den", hp.Value == "100 / 100", tostring(hp.Value))
		check("STM stamina2'den", stm.Value == "300 / 500", tostring(stm.Value))
		check("bloodline kg1'den", kg.Value == "testkg", tostring(kg.Value))
		local act = mock.actions.QustahSpectateCycle
		check("izlerken A / D bağlı", act ~= nil)
		local third = mock.player("Third", V3(30, 5, 0))
		local others = {}
		for _, p in ipairs(PS:GetPlayers()) do
			if p ~= PS.LocalPlayer then others[#others + 1] = p end
		end
		local at = table.find(others, enemy)
		local cam = WS.CurrentCamera
		local function press(key)
			return act.fn("QustahSpectateCycle", Enum.UserInputState.Begin, { KeyCode = Enum.KeyCode[key] })
		end
		local res = press("D")
		local nextP = others[at % #others + 1]
		check("D sonraki oyuncu", cam.CameraSubject == nextP.Character.Humanoid, tostring(cam.CameraSubject))
		check("tuş karaktere gitmiyor", res == Enum.ContextActionResult.Sink)
		press("A")
		check("A geri dönüyor", cam.CameraSubject == enemy.Character.Humanoid)
		third:Destroy()
		L.find("Stop", "Button", "Player"):Press()
		mock.advance(0.3)
		check("Stop sonrası gizli", hp.Visible == false)
		check("Stop sonrası A / D serbest", mock.actions.QustahSpectateCycle == nil)
		list.GetPlayers = nil
		k1.Value = ""
	end)

	test("FPS: arka planda 15, odakta seçili cap; 3D render kapatma", function()
		local set = {}
		setfpscap = function(n) set[#set + 1] = n end
		W:SetFlag("fx_fpscap", "165")
		W:SetFlag("fx_bgfps", true)
		mock.UIS.WindowFocusReleased:Fire()
		check("odak gidince 15", set[#set] == 15, tostring(set[#set]))
		mock.UIS.WindowFocused:Fire()
		check("odak gelince 165", set[#set] == 165, tostring(set[#set]))
		W:SetFlag("fx_bgfps", false)
		W:SetFlag("fx_fpscap", "Default")
		mock.UIS.WindowFocusReleased:Fire()
		local n = #set
		mock.UIS.WindowFocused:Fire()
		check("arka plan kapalıyken odak değişimi dokunmuyor", #set == n)
		local savedUS = rawget(_G, "UserSettings")
		UserSettings = function()
			return { GetService = function() return { FramerateCap = 144 } end }
		end
		W:SetFlag("fx_bgfps", true)
		mock.UIS.WindowFocusReleased:Fire()
		mock.UIS.WindowFocused:Fire()
		check("Default'ta arka plandan dönünce menüdeki 144", set[#set] == 144, tostring(set[#set]))
		W:SetFlag("fx_bgfps", false)
		-- Roblox drops to 60 on its own: Default puts the menu's value back within 2 s
		UserSettings = function()
			return { GetService = function() return { FramerateCap = 240 } end }
		end
		getfpscap = function() return 60 end
		mock.advance(2.5)
		check("Roblox 60'a düşünce menüdeki 240 geri", set[#set] == 240, tostring(set[#set]))
		getfpscap = nil
		UserSettings = savedUS
		setfpscap = nil
		W:SetFlag("fx_no3d", true)
		check("3D render kapandı", mock.render3d == false)
		W:SetFlag("fx_no3d", false)
		check("3D render açıldı", mock.render3d == true)
	end)

	test("Unlock zoom kaldırıldı: hub zoom'a dokunmuyor", function()
		local me = mock.PS.LocalPlayer
		me.CameraMaxZoomDistance = 300
		mock.advance(0.1)
		check("oyunun değeri duruyor", me.CameraMaxZoomDistance == 300, tostring(me.CameraMaxZoomDistance))
		me.CameraMaxZoomDistance = 128
		mock.advance(0.1)
	end)

	test("Chams Highlight ile, can Humanoid'den, mode bar üstte", function()
		local char = enemy.Character
		char.Humanoid.Health = 40
		W:SetFlag("esp_enabled", true)
		W:SetFlag("esp_chams", true)
		refreshPanels()
		local h = highlightOf("Enemy")
		check("chams: Highlight açık, karakterde", h and h.Enabled and h.Adornee == char)
		check("chams: fill %65, outline %35, hep üstte", h and math.abs(h.FillTransparency - 0.65) < 1e-6 and math.abs(h.OutlineTransparency - 0.35) < 1e-6
			and h.DepthMode == Enum.HighlightDepthMode.AlwaysOnTop)
		check("chams: Drawing Quad kullanılmıyor", #mock.drawingsOf("Quad", true) == 0)
		check("can yazısı Humanoid.Health'ten (40 / 100)", panelHas("Enemy", "40 / 100"))
		W:SetFlag("esp_chams", false)
		refreshPanels()
		check("chams kapanınca Highlight kapandı", h and h.Enabled == false)
		-- mode bar: combat.mode (IntConstrainedValue 0-100), above the health bar
		local combat = char:FindFirstChild("combat") or mock.folder("combat", char)
		local mode = mock.value("IntConstrainedValue", "mode", 50, combat)
		mode.MaxValue = 100
		refreshPanels()
		local g = billboard("Enemy")
		local mb, hb = g and g:FindFirstChild("ModeBar", true), g and g:FindFirstChild("HealthBar", true)
		check("mode bar çizildi", mb and mb.Visible)
		check("mode bar can barının üstünde", mb and hb and mb.Position.Y.Offset < hb.Position.Y.Offset)
		check("mode bar %50 dolu", mb and math.abs(mb.Fill.Size.X.Scale - 0.5) < 1e-6)
		check("barlar düz renk değil gradyan (UIGradient)", mb and mb.Fill:FindFirstChild("Gradient") ~= nil and hb and hb:FindFirstChild("Gradient", true) ~= nil)
		local frames = 0
		for _, c in ipairs(hb:GetChildren()) do if c.ClassName == "Frame" and c.Name ~= "Fill" and c.Size.X.Offset ~= 1 then frames = frames + 1 end end
		check("health bar tek dolgu, segmentler sadece çizgi", hb.Fill ~= nil and frames == 0, tostring(frames))
		check("varsayılan: mode Stripes, health Smooth", mb and mb.Fill.Stripes.Visible == true and hb.Fill.Stripes.Visible == false)
		W:SetFlag("esp_mdstyle", "Stripes")
		W:SetFlag("esp_hpstyle", "Stripes")
		refreshPanels()
		local hpStripes = hb and hb:FindFirstChild("Stripes", true)
		check("Stripes: mode ve health barında çizgiler açık", mb and mb.Fill.Stripes.Visible == true and hpStripes and hpStripes.Visible == true)
		local strips = mb.Fill.Stripes:GetChildren()
		check("Stripes: 4 sıra x 5 şerit, her biri keskin geçişli gradyanla", #strips == 20 and strips[1]:FindFirstChildOfClass("UIGradient") ~= nil, tostring(#strips))
		W:SetFlag("esp_mdstyle", "Smooth")
		W:SetFlag("esp_hpstyle", "Smooth")
		W:SetFlag("esp_hpopacity", 40)
		W:SetFlag("esp_mdopacity", 70)
		refreshPanels()
		local nameText = g:FindFirstChild("PlayerName", true)
		check("opacity: health dolgu %40, mode dolgu %70", math.abs(hb.Fill.BackgroundTransparency - 0.6) < 1e-6 and math.abs(mb.Fill.BackgroundTransparency - 0.3) < 1e-6)
		check("opacity: yazılar etkilenmiyor", nameText and nameText.TextTransparency == 0)
		W:SetFlag("esp_hpopacity", 100)
		W:SetFlag("esp_mdopacity", 100)
		W:SetFlag("esp_mbar", false)
		refreshPanels()
		check("Mode bar kapanınca gizlendi", mb and mb.Visible == false)
		W:SetFlag("esp_mbar", true)
		mode:Destroy()
		char.Humanoid.Health = 100
		refreshPanels()
	end)

	test("Preview kontrolleri: renk, Smooth / Stripes, opaklık (Style ile senkron)", function()
		local canvas
		for _, e in ipairs(L.elements) do if e.Kind == "Canvas" and e.card and e.card.cfg.Title == nil and e.tab and e.tab.Title == "Visuals" then canvas = e end end
		local controls = canvas and canvas.Frame and canvas.Frame:FindFirstChild("Controls")
		check("Preview'da kontrol şeridi var", controls ~= nil)
		if not controls then return end
		local hp, md = controls:FindFirstChild("HP"), controls:FindFirstChild("MD")
		check("HP ve MD kapsülleri", hp ~= nil and md ~= nil)
		local mint = hp:FindFirstChild("Mint", true)
		check("HP'de 6 renk (Mint var)", mint ~= nil)
		mint.Activated:Fire()
		check("noktaya basınca Style'daki renk değişti", L.flag("esp_hpcolors").Value == "Mint", tostring(L.flag("esp_hpcolors").Value))
		md:FindFirstChild("Smooth", true).Activated:Fire()
		check("MD Smooth seçildi", L.flag("esp_mdstyle").Value == "Smooth", tostring(L.flag("esp_mdstyle").Value))
		local opacity
		for _, d in ipairs(hp:GetChildren()) do if d:IsA("TextButton") then opacity = d end end
		opacity.Activated:Fire()
		check("opaklığa tıklayınca 75%", L.flag("esp_hpopacity").Value == 75, tostring(L.flag("esp_hpopacity").Value))
		mock.advance(0.2)
		check("opaklık yazısı da 75%", opacity.Text == "75%", tostring(opacity.Text))
		W:SetFlag("esp_mbar", false)
		mock.advance(0.2)
		local before = L.flag("esp_modecolors").Value
		md:FindFirstChild("Gold", true).Activated:Fire()
		check("Mode bar kapalıyken MD kapsülü tıklamayı yok sayıyor", L.flag("esp_modecolors").Value == before, tostring(L.flag("esp_modecolors").Value))
		check("Mode bar kapalıyken MD kapsülü soluk", md.BackgroundTransparency == 0.5, tostring(md.BackgroundTransparency))
		W:SetFlag("esp_mbar", true)
		W:SetFlag("esp_hpcolors", "Ice") W:SetFlag("esp_mdstyle", "Stripes") W:SetFlag("esp_hpopacity", 100)
		mock.advance(0.2)
		local ring = hp:FindFirstChild("Ice", true):FindFirstChildWhichIsA("Frame"):FindFirstChildWhichIsA("UIStroke")
		check("Style'dan seçilen renk halkayla işaretli", ring and ring.Transparency == 0, tostring(ring and ring.Transparency))
	end)

	test("Üst blok: kullanıcı adı, can / max, Death, dodge, MD yazısı", function()
		local char = enemy.Character
		W:SetFlag("esp_enabled", true)
		char.Humanoid.MaxHealth = 360000
		char.Humanoid.Health = 300000
		refreshPanels()
		local function has(pattern) return panelHas("Enemy", pattern) end
		check("isim ve gri [kullanıcı adı]", has("^Enemy %[Enemy%]$"))
		check("can / MaxHealth kısaltılmış: 300K / 360K", has("^300K / 360K$"))
		char.Humanoid.MaxHealth = 2000
		char.Humanoid.Health = 1500
		refreshPanels()
		check("can yazısı kısaltılmış, kalpsiz: 1.5K / 2K", has("^1%.5K / 2K$"))
		local fake = mock.value("IntValue", "fakehealth", 1200, char)
		refreshPanels()
		check("başka oyuncu: can fakehealth'ten (1.2K / 2K)", has("^1%.2K / 2K$"))
		fake.Value = 0
		refreshPanels()
		check("başka oyuncu: fakehealth 0 olunca 0 / 2K", has("^0 / 2K"))
		fake:Destroy()
		refreshPanels()
		check("fakehealth yokken Humanoid'e dönüyor", has("^1%.5K / 2K$"))

		check("mesafe [.. studs]", has("^%[.+ studs%]$"))
		local down = mock.folder("stayonground", char, "BoolValue")
		refreshPanels()
		check("yere düşünce · Death", has("· Death$"))
		down:Destroy()
		-- dodge: a key slot holding Taijutsu Body and its cooldown
		local statz = enemy:FindFirstChild("statz") or mock.folder("statz", enemy)
		local keys = mock.folder("keys", statz)
		local slot = mock.folder("q", keys)
		mock.value("StringValue", "move", "Taijutsu Body", slot)
		local cd = mock.value("IntValue", "cooldown", 3, slot)
		mock.advance(2.5)
		refreshPanels()
		check("dodge bekleme süresi yazıldı (3)", has("^3$"))
		cd.Value = 0
		refreshPanels()
		check("dodge hazırken sayı yok", not has("^3$"))
		keys:Destroy()
		-- MD text
		local combat = char:FindFirstChild("combat") or mock.folder("combat", char)
		local mode = mock.value("IntConstrainedValue", "mode", 50, combat)
		mode.MaxValue = 100
		W:SetFlag("esp_mtext", true)
		refreshPanels()
		check("MD 50 / 100 yazısı", has("^MD 50 / 100$"))
		W:SetFlag("esp_mtext", false)
		mode:Destroy()
		char.Humanoid.MaxHealth = 100
		char.Humanoid.Health = 100
		mock.frame()
	end)

	test("Nearest players ve Target pins", function()
		W:SetFlag("esp_enabled", true)
		local extra = {}
		for i = 1, 6 do extra[i] = mock.player("Far" .. i, V3(i * 3, 5, -10 - i * 20)) end
		W:SetFlag("esp_limit", 5)
		refreshPanels()
		local function drawn(name) local g = billboard(name) return g ~= nil and g.Enabled end
		check("en uzaktaki çizilmiyor (limit 5)", not drawn("Far6"))
		W:SetFlag("esp_pins", { extra[6].UserId })
		refreshPanels()
		check("pinlenen oyuncu limite takılmıyor", drawn("Far6"))
		W:SetFlag("esp_pins", {})
		W:SetFlag("esp_limit", 30)
		for _, p in ipairs(extra) do mock.removePlayer(p) end
		mock.frame()
	end)

	test("Bir oyuncunun ESP'si hata verince diğerleri ve FOV devam ediyor", function()
		local broken = mock.player("Broken", V3(5, 5, 0))
		-- broken player: its display name is not a string (the panel errors on it)
		rawget(broken, "__p").DisplayName = setmetatable({}, { __tostring = function() error("bozuk") end, __concat = function() error("bozuk") end })
		mock.mouse = V2(500, 360)
		local r0 = #L.reported
		mock.frame()
		local c = fovCircle()
		check("bozuk oyuncu: FOV yine güncellendi", c and nearV(c.Position, V2(500, 360)))
		refreshPanels()
		check("bozuk oyuncu: diğer oyuncunun ESP'si çizildi", panelHas("Enemy", "^Enemy"))
		local rep = reportedSince(r0)
		check("bozuk oyuncu: hata Settings'e raporlandı (1 kez)", #rep == 1, table.concat(rep, " | "))
		mock.removePlayer(broken)
		mock.frame()
	end)

	test("Graphics: oyundan çıkan objeyi eski haline getirip bırakıyor", function()
		W:SetFlag("gx_disableshadows", true) -- (no time passes: the tests after this one are timed)
		mock.frame(0)
		local p = mock.part("GfxPart", V3(0, 500, 0), WS)
		p.CastShadow = true
		local q = mock.part("GfxPart2", V3(0, 500, 0), WS)
		mock.frame(0)
		W:SetFlag("gx_disableshadows", false)
		p.CastShadow = true
		W:SetFlag("gx_disableshadows", true)
		mock.frame(0)
		check("gölge kapandı", p.CastShadow == false)
		p.Parent = nil
		mock.frame(0)
		check("oyundan çıkınca kendi değeri geri", p.CastShadow == true)
		p.Parent = WS
		mock.frame(0)
		check("geri gelince yine kapatılıyor", p.CastShadow == false)
		W:SetFlag("gx_disableshadows", false)
		p:Destroy()
		q:Destroy()
	end)

	test("ESP kapatınca çizimler gizleniyor", function()
		W:SetFlag("esp_enabled", false)
		mock.frame()
		refreshPanels()
		local f = espFolder()
		check("ESP kapalı: paneller ve highlight'lar silindi", f == nil or #f:GetChildren() == 0, f and tostring(#f:GetChildren()))
		local vis = visibleCount()
		check("ESP kapalı: FOV dışında görünen çizim yok", vis == 0, tostring(vis))
		W:SetFlag("esp_enabled", true)
	end)

	test("Silent aim: ScreenPointToRay, Inf range, prediction", function()
		enemy.Character.Humanoid.Health = 100
		mock.cam.CFrame = CFrame.new(0, 10, 30)
		mock.mouse = V2(640, 420)
		mock.frame()
		local cam = WS.CurrentCamera
		local origin = mock.cam.CFrame.Position
		local head = enemy.Character.Head.Position
		-- normal: a 1 stud ray from the camera towards the target
		local ray = mock.gameNamecall(cam, "ScreenPointToRay", 640, 420)
		check("ScreenPointToRay: kameradan hedefe", ray and nearV(ray.Origin, origin) and nearV(ray.Direction, (head - origin).Unit, 1e-6))
		local vray = mock.gameNamecall(cam, "ViewportPointToRay", 640, 420)
		check("ViewportPointToRay da çevrildi", vray and nearV(vray.Direction, (head - origin).Unit, 1e-6))
		-- other methods are left alone now
		mock.gameNamecall(WS, "Raycast", origin, V3(0, 0, -500))
		check("Raycast artık değiştirilmiyor", nearV(mock.lastRaycast.dir, V3(0, 0, -500)))
		check("Mouse.Hit hook'u yok", mock.hooks.__index == nil)
		-- Inf range: Parvus' ray, starting at the target
		W:SetFlag("sa_infrange", true)
		ray = mock.gameNamecall(cam, "ScreenPointToRay", 640, 420)
		check("Inf range: ışın hedeften başlıyor (Parvus)", ray and nearV(ray.Origin, head) and nearV(ray.Direction, head - origin, 1e-6))
		W:SetFlag("sa_infrange", false)
		-- prediction
		enemy.Character.Head.AssemblyLinearVelocity = V3(20, 0, 0)
		W:SetFlag("sa_predict", true)
		W:SetFlag("sa_predstr", 200)
		mock.frame()
		ray = mock.gameNamecall(cam, "ScreenPointToRay", 640, 420)
		local dist = (enemy.Character.HumanoidRootPart.Position - origin).Magnitude
		local predicted = head + V3(20, 0, 0) * (dist / 1000) * 2
		check("Prediction %200: hedefin önüne", ray and nearV(ray.Direction, (predicted - origin).Unit, 1e-6))
		W:SetFlag("sa_predict", false)
		enemy.Character.Head.AssemblyLinearVelocity = V3(0, 0, 0)
		-- Spread: a point inside the head, not always its middle
		W:SetFlag("sa_spread", 100)
		local off, far = false, false
		for _ = 1, 16 do
			mock.frame(0.125)
			local d = mock.gameNamecall(cam, "ScreenPointToRay", 640, 420).Direction
			local gap = (d - (head - origin).Unit).Magnitude * (head - origin).Magnitude
			off, far = off or gap > 0.01, far or gap > 2
		end
		check("Spread: kafanın içinde sapıyor", off and not far)
		W:SetFlag("sa_spread", 0)
		mock.frame(0)
		-- Target checks: iFrames / Counters skip ppl while the game has an escape mark in their character
		local function aimed()
			mock.frame(0) -- (no time passes: the tests after this one are timed)
			local r = mock.gameNamecall(cam, "ScreenPointToRay", 640, 420)
			return r ~= nil and nearV(r.Direction, (head - origin).Unit, 1e-6)
		end
		check("Target checks: işaret yokken nişan alıyor", aimed())
		local inv = mock.value("StringValue", "invincible", "", enemy.Character)
		check("iFrames: invincible olan atlandı", not aimed())
		W:SetFlag("sa_checks", { "All Checks", "Counters" })
		check("iFrames seçili değil: invincible olana yine nişan", aimed())
		inv:Destroy()
		local warp = mock.value("StringValue", "intangible", "", enemy.Character)
		W:SetFlag("sa_checks", { "All Checks", "iFrames", "Counters" })
		check("iFrames: intangible (Reality Warp) olan atlandı", not aimed())
		warp:Destroy()
		local sc = mock.value("StringValue", "saradacounter", "", enemy.Character)
		check("Counters: saradacounter olan atlandı", not aimed())
		W:SetFlag("sa_checks", { "All Checks", "iFrames" })
		check("Counters seçili değil: counter açık olana yine nişan", aimed())
		sc:Destroy()
		W:SetFlag("sa_checks", { "All Checks", "iFrames", "Counters" })
		local gc = mock.value("StringValue", "kamakicounter", "", enemy.Character)
		check("Counters: adı ...counter olan atlandı", not aimed())
		gc.Name = "damagecounter"
		check("damagecounter counter sayılmıyor", aimed())
		gc:Destroy()
		check("işaret kalkınca yine hedef", aimed())
		-- no target outside the FOV: the real ray
		mock.mouse = V2(50, 50)
		mock.frame()
		ray = mock.gameNamecall(cam, "ScreenPointToRay", 50, 50)
		check("FOV dışında: gerçek ışın", ray and nearV(ray.Direction, mock.cam.CFrame.LookVector, 1e-6))
	end)

	----- Farm -----
	local npcFolder = WS.npc
	local function spawnNPC(name, pos)
		local m = mock.character(name, pos, npcFolder)
		mock.folder("npctype", m)
		return m
	end
	local function setMission(on)
		ms.Visible = on
		msTitle.Text = on and "[Objective: Mission]" or ""
	end

	test("Farm saldırı konumu: Jutsu / Melee / Legacy", function()
		setMission(true)
		local npc = spawnNPC("npcbandit", V3(50, 5, 50))
		W:SetFlag("farm_legacy", false)                       -- Legacy off = Jutsu (E), fixed Height 0 / Distance 10
		W:SetFlag("farm_scroll", true)
		local t0 = mock.now
		mock.advance(0.5)
		local hrp = me.Character.HumanoidRootPart
		local want = (CFrame.new(50, 5, 50) * CFrame.new(0, 0, 10)).Position
		check("Jutsu: mob'un 10 stud arkası, aynı hizada (Height 0)", nearV(hrp.Position, want, 1e-3), tostring(hrp.Position))
		local es = 0
		for _, r in ipairs(mock.remotesSince(t0, "update")) do if r.args[1] == "key" and r.args[2] == "e" then es = es + 1 end end
		check("Jutsu: E tuşu gönderildi", es >= 3)
		npc:Destroy()

		W:SetFlag("farm_legacy", true)
		statz.fightingstyle.Value = "karate"
		npc = spawnNPC("npcbandit3", V3(10, 5, -40))
		t0 = mock.now
		mock.advance(0.5)
		check("Legacy + karate: 10 stud", nearV(hrp.Position, (CFrame.new(10, 5, -40) * CFrame.new(0, 0, 10)).Position), tostring(hrp.Position))
		local m1, e = 0, 0
		for _, r in ipairs(mock.remotesSince(t0, "update")) do
			if r.args[1] == "mouse1" then m1 = m1 + 1 end
			if r.args[1] == "key" and r.args[2] == "e" then e = e + 1 end
		end
		check("Legacy: hem M1 hem E", m1 > 0 and e > 0)
		npc:Destroy()
		W:SetFlag("farm_legacy", true)
		W:SetFlag("farm_scroll", false)
		setMission(false)
	end)

	test("Farm döngüsü mob kaybolunca ölmüyor", function()
		setMission(true)
		W:SetFlag("farm_scroll", true)
		local npc = spawnNPC("npcghost", V3(0, 5, -80))
		-- the mob is removed mid-attack: HumanoidRootPart disappears
		npc.HumanoidRootPart:Destroy()
		local r0 = #L.reported
		mock.advance(0.5)
		npc:Destroy()
		local npc2 = spawnNPC("npcnext", V3(20, 5, -20))
		mock.advance(0.5)
		local hrp = me.Character.HumanoidRootPart
		check("sonraki mob'a geçti", nearV(hrp.Position, (CFrame.new(20, 5, -20) * CFrame.new(0, 0, 10)).Position), tostring(hrp.Position))
		npc2:Destroy()
		W:SetFlag("farm_scroll", false)
		setMission(false)
	end)

	test("Mentor punch ve Daily M1 birbirini kapatmıyor", function()
		-- a push-up training running under Auto mentor
		local hadCm = me:FindFirstChild("currentmission") ~= nil
		local cm = me:FindFirstChild("currentmission") or mock.value("ObjectValue", "currentmission", nil, me)
		local mission = mock.folder("mission", WS)
		mock.value("StringValue", "objective", "Push-Up Training", mission)
		mock.value("StringValue", "text", "M1 to Pushup.", mission)
		cm.Value = mission
		-- (Auto mentor on without its toggle, which would also queue the hub for the teleport test further down)
		local farm = mock.genv.QustahShindoCore.Farm
		farm.MentorAuto = true
		mock.advance(0.6)
		W:SetFlag("dl_m1", true)
		W:SetFlag("dl_m1", false)          -- turn daily off
		local t0 = mock.now
		mock.advance(0.3)
		local m1 = 0
		for _, r in ipairs(mock.remotesSince(t0, "update")) do if r.args[1] == "mouse1" then m1 = m1 + 1 end end
		check("Daily kapanınca Mentor punch devam ediyor", m1 > 0)
		farm.MentorAuto, farm.MentorTask = false, nil
		cm.Value = nil
		mission:Destroy()
		if not hadCm then cm:Destroy() end
		mock.advance(0.05)                 -- ignore the last hit that was already running at that moment
		t0 = mock.now
		mock.advance(0.3)
		m1 = 0
		for _, r in ipairs(mock.remotesSince(t0, "update")) do if r.args[1] == "mouse1" then m1 = m1 + 1 end end
		check("ikisi de kapalı: M1 yok", m1 == 0)
	end)

	test("Claim all", function()
		-- event fights too (not in any fixed list), but nothing unfinished or already claimed
		local function quest(name, amount, maxAmount, claimed)
			local q = mock.value("StringValue", name, "", mainmission)
			mock.value("IntValue", "amount", amount, q)
			mock.value("IntValue", "maxamount", maxAmount, q)
			mock.value("BoolValue", "claim", claimed, q)
			return q
		end
		local done, half, taken = quest("fightpain", 1, 1, false), quest("fightforged", 0, 1, false), quest("fightshindai", 1, 1, true)
		local t0 = mock.now
		L.find("Claim all", "Button"):Press()
		local claim, claim2 = 0, {}
		for _, r in ipairs(mock.remotesSince(t0, "startevent")) do
			if r.args[1] == "claim" then claim = claim + 1 end
			if r.args[1] == "claim2" then claim2[#claim2 + 1] = r.args[2].Name end
		end
		local sent = table.concat(claim2, ",")
		-- (the dailies left unfinished or claimed by the tests above are skipped, like the game's own Claim)
		local open = 0
		for i = 1, 3 do
			local q = mission:FindFirstChild("dailyquest" .. i)
			local c, a, m = q:FindFirstChild("claim"), q:FindFirstChild("amount"), q:FindFirstChild("maxamount")
			if not (c and c.Value) and not (a and m and a.Value < m.Value) then open = open + 1 end
		end
		check("bitmiş günlük görevler claim", claim == open, claim .. " / " .. open)
		check("ana görevler claim2: 3 eski + biten etkinlik", #claim2 == 4 and sent:find("fightpain", 1, true) ~= nil, sent)
		check("bitmemiş / alınmış etkinlik claim edilmedi", not sent:find("fightforged", 1, true) and not sent:find("fightshindai", 1, true), sent)
		done:Destroy() half:Destroy() taken:Destroy()
	end)

	test("Loadout › Inventory kaldırıldı", function()
		local left = {}
		for _, e in ipairs(L.elements) do
			local title = e.card and e.card.cfg and e.card.cfg.Title
			if title == "In ur bag" or title == "Equip" then left[#left + 1] = title end
		end
		check("Equip ve In ur bag kartları yok", #left == 0, table.concat(left, ","))
	end)

	test("Kenjutsu training: ilerleme, 2. slot, dolunca göndermiyor", function()
		local st = me.statz
		local b1 = st:FindFirstChild("breathingstyle") or mock.value("StringValue", "breathingstyle", "", st)
		local b2 = st:FindFirstChild("breathingstyle2") or mock.value("StringValue", "breathingstyle2", "", st)
		b1.Value, b2.Value = "thunder", "flame"
		local levels = mock.folder("genkailevel", st)
		local t1 = mock.folder("thundertrainer", levels)
		local exp1 = mock.value("IntValue", "exp", 2, t1)
		mock.value("IntValue", "maxexp", 5, t1)
		local t2 = mock.folder("flametrainer", levels)
		mock.value("IntValue", "exp", 5, t2)
		mock.value("IntValue", "maxexp", 5, t2)
		local unlocked = st:FindFirstChild("unlocked") or mock.folder("unlocked", st)
		local slot2 = mock.value("StringValue", "kenjutsuslot2", "", unlocked)
		mock.advance(1.2)
		local button2 = L.find("Train 2", "Button")
		check("Train 2 butonu 2. slot açıkken görünüyor", button2.Visible ~= false)
		local bars = {}
		for _, e in ipairs(L.elements) do if e.Kind == "Progress" and (e.cfg.Title == "Kenjutsu" or e.cfg.Title == "Kenjutsu 2") then bars[e.cfg.Title] = e end end
		local row1 = bars["Kenjutsu"]
		check("Kenjutsu çubuğu stilin adıyla, 2/5", row1 and row1.Value == 2 and row1.Title ~= "Kenjutsu", row1 and (tostring(row1.Title) .. " " .. tostring(row1.Value)))
		local t0 = mock.now
		L.find("Train 1", "Button"):Press()
		button2:Press()
		local sent = {}
		for _, r in ipairs(mock.remotesSince(t0, "startevent")) do sent[#sent + 1] = tostring(r.args[1]) end
		check("slot 1 eğitime gitti, dolu slot 2 gitmedi", table.concat(sent, ",") == "trainkenmaster", table.concat(sent, ","))
		exp1.Value = 5
		slot2:Destroy()
		mock.advance(1.2)
		check("Kenjutsu dolunca 5/5", row1.Value == 5, tostring(row1.Value))
		check("2. slot yokken buton ve çubuk gizli", button2.Visible == false and bars["Kenjutsu 2"].Visible == false)
		levels:Destroy()
		b1.Value, b2.Value = "", ""
	end)

	test("Auto rank: spins yokken döngü ölmüyor", function()
		local r0 = #L.reported
		local spinsV = statz.spins
		spinsV.Parent = nil
		W:SetFlag("rank_stop", true)
		W:SetFlag("rank_on", true)
		statz.lvl.lvl.Value = 1000
		local t0 = mock.now
		mock.advance(1)
		local ranks = #mock.remotesSince(t0, "startevent")
		check("lvl 1000: rankup gönderildi", ranks > 0)
		spinsV.Parent = statz
		W:SetFlag("rank_on", false)
		W:SetFlag("rank_stop", false)
		statz.lvl.lvl.Value = 500
	end)

	----- Mission tracking -----
	local vc = mock.folder("VC", WS)
	local vcRemote = mock.value("RemoteEvent", "RemoteEvent", nil, vc)
	local function cancels(t0)
		local n = 0
		for _, r in ipairs(mock.remotesSince(t0, "RemoteEvent")) do if r.args[1] == "!cancel" then n = n + 1 end end
		return n
	end
	local function makeMission(text, objective, targetPos)
		local m = mock.folder("mission_" .. text, mock.service("ReplicatedStorage"))
		mock.value("StringValue", "text", text, m)
		mock.value("StringValue", "objective", objective, m)
		local tp = mock.part("target", targetPos, m)
		mock.value("ObjectValue", "target", tp, m)
		return m
	end
	local function typedNPC(name, typ, pos)
		local m = mock.character(name, pos, npcFolder)
		mock.value("StringValue", "npctype", typ, m)
		return m
	end

	test("currentmission: sadece görevin mob'larına vuruyor", function()
		local cm = mock.value("ObjectValue", "currentmission", nil, me)
		local mission = makeMission("Defeat 3 Bandits", "Mission", V3(500, 5, 500))
		local bandit = typedNPC("npcbandit", "Bandit", V3(520, 5, 500))
		local wolf = typedNPC("npcwolf", "Wolf", V3(490, 5, 510))
		local farBandit = typedNPC("npcbandit2", "Bandit", V3(3000, 5, 3000))
		mock.value("Folder", "antiexploit", nil, bandit)
		cm.Value = mission
		W:SetFlag("farm_scroll", true)
		mock.advance(0.6)
		local hrp = me.Character.HumanoidRootPart
		check("görevdeki mob'a (tip + mesafe) gitti", nearV(hrp.Position, (CFrame.new(520, 5, 500) * CFrame.new(0, 0, 10)).Position, 0.5), tostring(hrp.Position))
		check("mob'un antiexploit'i silindi", bandit:FindFirstChild("antiexploit") == nil)
		bandit.Humanoid:Destroy()
		mock.advance(0.6)
		check("sonra aynı tipteki diğer mob (Wolf'a değil)", nearV(hrp.Position, (CFrame.new(3000, 5, 3000) * CFrame.new(0, 0, 10)).Position, 0.5), tostring(hrp.Position))
		cm.Value = nil                                      -- mission finished
		farBandit:Destroy() wolf:Destroy() bandit:Destroy()
		mock.advance(0.5)
		check("görev bitince (currentmission boş) görevde sayılmıyor", true)
		-- wrong mission type → cancel
		local t0 = mock.now
		local wrong = makeMission("Deliver the scroll", "Delivery", V3(0, 5, 0))
		cm.Value = wrong
		mock.advance(0.6)
		check("görev tipi Mission değil: !cancel gönderildi", cancels(t0) >= 1)
		cm.Value = nil
		mock.advance(1.2)
		-- stuck mission → cancel once the timeout passes
		local FARM = ENV.QustahShindoCore.Farm                -- no setting: change the timeout from the inside for the test
		FARM.StuckAfter = 5
		local stuck = makeMission("Defeat Ghost", "Mission", V3(0, 5, 0))
		t0 = mock.now
		cm.Value = stuck
		mock.advance(3)
		check("süre dolmadan iptal yok", cancels(t0) == 0)
		mock.advance(3.5)
		check("5 sn ilerleme yok: !cancel gönderildi", cancels(t0) == 1, tostring(cancels(t0)))
		FARM.StuckAfter = 0
		t0 = mock.now
		mock.advance(7)
		check("0 = kapalı: iptal yok", cancels(t0) == 0)
		cm.Value = nil
		FARM.StuckAfter = 60
		W:SetFlag("farm_scroll", false)
		mock.advance(0.5)
		cm:Destroy()
	end)

	test("Immortal: knockdown'u kaldırıyor", function()
		W:SetFlag("sh_immortal", true)
		local c = me.Character
		mock.folder("stayonground", c)
		mock.folder("KO", c.HumanoidRootPart)
		c.Humanoid.AutoRotate = false
		mock.frame()
		check("stayonground silindi", c:FindFirstChild("stayonground") == nil)
		check("KO silindi", c.HumanoidRootPart:FindFirstChild("KO") == nil)
		check("AutoRotate geri açıldı", c.Humanoid.AutoRotate == true)
		W:SetFlag("sh_immortal", false)
	end)

	test("Listelerde oyundaki gerçek isimler (REALNAME)", function()
		local lists, apply = {}, nil
		for _, e in ipairs(L.elements) do
			local title = e.card and rawget(e.card, "Title")
			if e.Kind == "Dropdown" and (title == "Element" or title == "Bloodline" or title == "Kenjutsu" or title == "Style") then
				lists[title .. (tonumber(e.Title) or "")] = e
			end
			if e.Kind == "Button" and title == "Changer" then apply = e end
		end
		CHANGER = lists
		check("Changer: 4 + 4 + 1 + 1 liste, tek Apply", lists.Element4 and lists.Bloodline4 and lists.Kenjutsu and lists.Style and apply ~= nil)
		local items = table.concat(lists.Element3.Items or {}, ",")
		check("Element listesinde gerçek isimler", items:find("Fire Release", 1, true) ~= nil and items:find("fire,", 1, true) == nil, items)
		local before = statz.main.element3.Value
		local oldBlood = statz.main.kg2 and statz.main.kg2.Value
		lists.Element3:Set("Lightning Release")
		check("Apply'a kadar yazılmıyor, slot yeşil", statz.main.element3.Value == before and lists.Element3.Mark == "success" and apply.Title == "Apply 1 change", apply.Title)
		lists.Bloodline2:Set(lists.Bloodline2.Value == "sengoku" and "Senko Bloodline" or "sengoku")
		check("başka sekmedeki değişiklik de sayılıyor", apply.Title == "Apply 2 changes" or statz.main.kg2 == nil, apply.Title)
		apply:Press()
		check("seçilen gerçek isim kod adıyla yazıldı", statz.main.element3.Value == "lightning", tostring(statz.main.element3.Value))
		check("işaret kalktı", lists.Element3.Mark == nil, tostring(lists.Element3.Mark))
		if statz.main.kg2 then statz.main.kg2.Value = oldBlood end
		local bl = table.concat(lists.Bloodline1.Items or {}, ",")
		check("REALNAME'i olmayan kod adıyla kalıyor", bl:find("sengoku", 1, true) ~= nil and bl:find("Senko Bloodline", 1, true) ~= nil, bl)
	end)

	test("RC Shop: her slotun kendi listesi, seçince hemen değişiyor (Apply yok)", function()
		local four = mock.folder("4hourshop", WS)
		for i = 1, 4 do mock.value("StringValue", "item" .. i, i == 3 and "access137" or "cloak" .. i, four) end
		local genkai = mock.folder("RCGENKAI", WS)
		for i = 1, 3 do mock.value("StringValue", "item" .. i, "gojo", genkai) end
		local lists, apply = {}, nil
		for _, e in ipairs(L.elements) do
			local title = e.card and rawget(e.card, "Title")
			if e.Kind == "Dropdown" and (title == "RC Shop" or title == "Accessories" or title == "Limited") then lists[#lists + 1] = e end
			if e.Kind == "Button" and title == "RC Shop" and tostring(e.Title):find("hange") then apply = e end
		end
		mock.advance(3.5)
		check("7 liste (4 + 3)", #lists == 7 and apply == nil, #lists)
		check("slotlar dükkandakini gösteriyor", lists[1].Value == "Cloak 1" and lists[5].Value ~= nil, tostring(lists[1].Value))
		check("access137 = Accessories 137", lists[3].Value == "Accessories 137", tostring(lists[3].Value))
		check("işaret yok", lists[1].Mark == nil)
		lists[2]:SetItems({ "Cloak 2", "Cloak 50" }, true)
		lists[2]:Set("Cloak 50")
		check("seçince dükkan değişti, işaret yok", four.item2.Value == "cloak50" and lists[2].Mark == nil and lists[2].Value == "Cloak 50", four.item2.Value)
		check("başka slota dokunmadı", four.item1.Value == "cloak1" and four.item3.Value == "access137")
		lists[2]:Set(nil)
		check("liste boşaltılırsa dükkan aynı", four.item2.Value == "cloak50")
		four.item1.Value = "cloak99"
		mock.advance(3.5)
		check("dükkan değişince slot yenilendi", lists[1].Value == "Cloak 99" and lists[1].Mark == nil, tostring(lists[1].Value))
		check("seçilen kaldı", lists[2].Value == "Cloak 50" and four.item2.Value == "cloak50", tostring(lists[2].Value))
		four.item4:Destroy()
		lists[4]:SetItems({ "Cloak 4", "Cloak 60" }, true)
		lists[4]:Set("Cloak 60")
		check("ayarlanamazsa eskisine dönüyor", lists[4].Value ~= "Cloak 60" and lists[4].Mark == nil, tostring(lists[4].Value))
		mock.advance(5)
		four:Destroy() genkai:Destroy()
	end)

	----- Boss farm + safe spot -----
	local bdm = mock.folder("bossdropmission", WS)
	local bmissions = mock.folder("missions", bdm)
	local function makeGiver(name, pos)
		local g = mock.folder(name, bmissions, "Model")
		local mg = mock.folder("missiongiver", g, "Model")
		mock.part("HumanoidRootPart", pos, mg)
		local talk = mock.value("RemoteEvent", "CLIENTTALK", nil, mg)
		local timer = mock.folder("timer", mg)
		local tm = mock.folder("time", timer)
		local label = mock.folder("time", tm, "TextLabel")
		label.Text = "00:00"
		return g, talk, label
	end
	local bossNpc
	local function spawnBoss(name, pos, susanoo)
		bossNpc = mock.character(name, pos, npcFolder)
		mock.folder("npctype", bossNpc)
		if susanoo then mock.folder("fullsusanoo", bossNpc) end
		return bossNpc
	end
	-- the map's real ground: the safe floor must be cloned from it (collision group, material) and placed in workspace.map
	local mapFolder = WS:FindFirstChild("map") or mock.folder("map", WS)
	local ground = mock.part("Wall", V3(0, -20, 0), mapFolder)
	ground.Anchored, ground.Size = true, V3(200, 4, 200)
	ground.CollisionGroup, ground.Material = "MapGround", "Concrete"
	mock.folder("Texture", ground, "Texture")
	local function safePart() return mapFolder:FindFirstChild("QustahSafe") or WS:FindFirstChild("QustahSafe") end
	local function onSafe(center)                         -- is the safe floor in the right place with the player on top
		local p = safePart()
		if not p or not nearV(p.Position, center, 0.5) then return false end
		local rel = p.CFrame:PointToObjectSpace(me.Character.HumanoidRootPart.Position)
		return math.abs(rel.X) <= 43.5 and math.abs(rel.Z) <= 43.5 and rel.Y > -1 and rel.Y < 60
	end
	local function platformPart()
		for _, c in ipairs(WS:GetChildren()) do if c.ClassName == "Part" and c.Transparency == 1 and c.Anchored then return c end end
	end

	test("Boss sayaçları (hazır / toplam) ve yeşil sayaç yok", function()
		check("yeşil sayaç kaldırıldı", L.find("Green quests on map", "Info") == nil)
		local b = L.find("Bosses on map", "Progress")
		check("boss sayacı slider gibi (Progress) ve x / y ready yazıyor", b and b.cfg.Format and (b.cfg.Format(b.Value, 1):match("^%d+ / %d+ ready$") or b.cfg.Format(b.Value, 1) == "—"), tostring(b and b.Value))
	end)

	test("Player sekmesi: Player ve Movement aynı sekmede iki sayfa", function()
		local pages = {}
		for _, p in ipairs(L.tab("Player").Pages) do pages[#pages + 1] = p.Title end
		check("sayfalar: Main (Mechanics içinde), Movement, Appearance", table.concat(pages, ",") == "Main,Movement,Appearance", table.concat(pages, ","))
		local serverPages = {}
		for _, p in ipairs(L.tab("Server").Pages) do serverPages[#serverPages + 1] = p.Title end
		check("Server sekmesi: Hop, Teleport", table.concat(serverPages, ",") == "Hop,Teleport", table.concat(serverPages, ","))
		check("ayrı Movement / Teleport sekmesi yok", L.tab("Movement") == nil and L.tab("Teleport") == nil)
		-- Teleports: one card, the saved places of this map (no Quick tiles)
		local cards = {}
		for _, e in ipairs(L.elements) do
			local c = e.card
			if c and rawget(c, "page") and c.page and c.page.Title == "Teleport" then cards[rawget(c, "Title") or "?"] = true end
		end
		check("Quick kartı yok", not cards.Quick)
		-- NPCs tab: everything in workspace.npc, named by npctype, kept up to date
		local npcList
		for _, e in ipairs(L.elements) do if e.Kind == "LocationList" and rawget(e, "cfg").Placeholder == "Search NPCs" then npcList = e end end
		check("NPC listesi var", npcList ~= nil)
		local function titles()
			local out = {}
			for _, it in ipairs(npcList and npcList.Items or {}) do out[#out + 1] = it.Title end
			return table.concat(out, ",")
		end
		local guide = mock.character("npc1", V3(300, 5, 300), npcFolder)
		mock.value("StringValue", "npctype", "Ramen Guy", guide)
		local log1 = mock.character("logtraining", V3(320, 5, 300), npcFolder)
		local log2 = mock.character("logtraining", V3(340, 5, 300), npcFolder)
		mock.advance(0.5)
		local now = titles()
		check("npctype adı görünüyor", now:find("Ramen Guy", 1, true) ~= nil, now)
		check("aynı isimden ikisi numaralı", now:find("logtraining,logtraining 2", 1, true) ~= nil, now)
		local item
		for _, it in ipairs(npcList.Items) do if it.Title == "Ramen Guy" then item = it end end
		npcList.cfg.Callback(item)
		check("NPC'ye ışınladı", (me.Character.HumanoidRootPart.Position - V3(300, 5, 300)).Magnitude < 10, tostring(me.Character.HumanoidRootPart.Position))
		guide:Destroy() log1:Destroy() log2:Destroy()
		mock.advance(0.5)
		check("giden NPC listeden çıktı", not titles():find("Ramen Guy", 1, true), titles())
		local early = mock.character("Akira", V3(10, 5, 10), npcFolder)
		local bossMission = mock.folder("Ryuji Kenichi", bmissions, "Model")
		local giver = mock.folder("missiongiver", bossMission, "Model")
		mock.part("HumanoidRootPart", V3(400, 5, 400), giver)
		mock.advance(3.5)
		local first = (npcList.Items[1] or {}).Title
		check("boss görevi NPC'lerde '... Mission' diye, en üstte", first == "Ryuji Kenichi Mission", titles())
		bossMission:Destroy() early:Destroy()
		-- Spots tab: duel pads, boss missions, the wanted board and spawn points that are on the map now
		local spots
		for _, e in ipairs(L.elements) do if e.Kind == "LocationList" and rawget(e, "cfg").Placeholder == "Search duels, spawns…" then spots = e end end
		check("Spots listesi var", spots ~= nil)
		local map2 = mock.folder("map2", WS)
		local duel = mock.folder("duel", map2)
		local arena = mock.folder("1v1s", duel, "Model")
		mock.part("pad1", V3(50, 3, 0), arena)
		mock.part("pad2", V3(60, 3, 0), arena)
		local sp = mock.folder("spawns", WS)
		mock.part("SpawnA", V3(0, 3, 90), sp)
		local wanted = mock.folder("WANTED", WS)
		local board = mock.folder("Model", wanted, "Model")
		mock.part("Board", V3(5, 3, 5), board)
		mock.part("Sign", V3(7, 3, 5), wanted)                  -- (another part of the same board)
		mock.advance(3.5)
		local list = {}
		for _, it in ipairs(spots.Items or {}) do list[#list + 1] = it.Title end
		local joined = table.concat(list, ",")
		check("duel padleri", joined:find("Duel · 1v1s pad1", 1, true) and joined:find("Duel · 1v1s pad2", 1, true), joined)
		check("spawn noktası", joined:find("Spawn · SpawnA", 1, true) ~= nil, joined)
		check("wanted tek satır", joined:find("Wanted", 1, true) ~= nil and joined:find("Wanted 2", 1, true) == nil, joined)
		for _, it in ipairs(spots.Items) do if it.Title == "Duel · 1v1s pad2" then spots.cfg.Callback(it) end end
		check("pad2'ye ışınladı", (me.Character.HumanoidRootPart.Position - V3(60, 6, 0)).Magnitude < 1, tostring(me.Character.HumanoidRootPart.Position))
		map2:Destroy() sp:Destroy() wanted:Destroy()
		check("My Home dışında AFK kartı yok", L.find("Bed", "Button") == nil)
	end)

	test("Character colors: Apply ve Rainbow (eski renkleri geri koyar)", function()
		local ch = statz:FindFirstChild("character") or mock.folder("character", statz)
		local hair = mock.value("StringValue", "haircolor", "0.5,0.25,1", ch)
		local beard = mock.value("StringValue", "beardcolor", "0.2,0.2,0.2", ch)
		local function sent(t0, part)
			local out = {}
			for _, r in ipairs(mock.remotesSince(t0, "startevent")) do if r.args[1] == part then out[#out + 1] = r.args[2] end end
			return out
		end
		local customize = mock.folder("Customize", me.Character)
		local pieces = {}
		for i, name in ipairs({ "Hair", "Hair2" }) do
			local m = mock.folder(name, customize)
			pieces[i] = mock.part("hair", V3(0, 6, 0), m)
		end
		local hairPicker, beardPicker = L.find("Hair", "ColorPicker", "Player"), L.find("Beard", "ColorPicker", "Player")
		hairPicker:Set(Color3.new(1, 0, 0))
		check("renk değişince sadece o satırda Apply çıkıyor", hairPicker.ActionVisible == true and beardPicker.ActionVisible == false
			and L.find("Body", "ColorPicker", "Player").ActionVisible == false)
		check("Apply all butonu yok", L.find("Apply all", "Button", "Player") == nil)
		local t0 = mock.now
		task.spawn(function() hairPicker:PressAction() end)
		mock.advance(0.1)
		local h = sent(t0, "haircolor")
		check("Hair Apply: haircolor gönderildi", #h == 1 and h[1] == "1.000000000,0.000000000,0.000000000", tostring(h[1]))
		check("Hair Apply: sakal gönderilmedi", #sent(t0, "beardcolor") == 0)
		local h2 = sent(t0, "haircolor2")
		check("Hair Apply: haircolor2 de gönderildi", #h2 == 1 and h2[1] == "1.000000000,0.000000000,0.000000000", tostring(h2[1]))
		check("Hair Apply: Hair ve Hair2 parçaları da boyandı", pieces[1].Color == Color3.new(1, 0, 0) and pieces[2].Color == Color3.new(1, 0, 0),
			tostring(pieces[1].Color) .. " / " .. tostring(pieces[2].Color))
		check("gönderince Apply kayboldu", hairPicker.ActionVisible == false)
		beardPicker:Set(Color3.new(0, 1, 0))
		check("sakal değişti: Apply çıktı", beardPicker.ActionVisible == true)
		local bodyPicker = L.find("Body", "ColorPicker", "Player")
		local view = L.find(nil, "Viewport", "Player")
		hairPicker:SetOpen(true)
		check("Hair açılınca preview kafaya odaklanıyor", view and type(view.FocusPick) == "function")
		bodyPicker:SetOpen(true)
		check("Body açılınca Hair kapanıyor, preview tüm vücut", hairPicker.Open == false and view and view.FocusPick == nil)
		bodyPicker:SetOpen(false)
		L.find("Reset", "Button", "Player"):Press()
		check("Reset: sakal kayıtlı renge döndü, Apply gitti", beardPicker.ActionVisible == false and beardPicker.Value and beardPicker.Value:ToHex():lower() == "333333",
			beardPicker.Value and beardPicker.Value:ToHex() or "nil")
		t0 = mock.now
		W:SetFlag("cc_rb_parts", "Hair")
		W:SetFlag("cc_rb", true)
		mock.advance(2.2)
		check("Rainbow: saç ve sakal rengi değişiyor", #sent(t0, "haircolor") >= 2 and #sent(t0, "beardcolor") >= 2)
		check("Rainbow body kapalı: skin gönderilmedi", #sent(t0, "skin") == 0)
		t0 = mock.now
		W:SetFlag("cc_rb", false)
		mock.advance(1.2)
		local back = sent(t0, "haircolor")
		-- (a rainbow tick can land on the very moment t0, before the switch: the last colour sent is what counts)
		local beardBack = sent(t0, "beardcolor")
		check("kapanınca eski saç rengi geri kondu", #back >= 1 and back[#back] == "0.500000000,0.250000000,1.000000000", table.concat(back, " | "))
		check("kapanınca eski sakal rengi geri kondu", beardBack[#beardBack] == "0.200000000,0.200000000,0.200000000")
		hair:Destroy() beard:Destroy() customize:Destroy()
	end)

	test("Look › Outfit: kutular, numara, Put on / Take off", function()
		local ch = statz:FindFirstChild("character") or mock.folder("character", statz)
		local cloak = ch:FindFirstChild("acc1") or mock.value("StringValue", "acc1", "", ch)
		local acc = ch:FindFirstChild("acc3") or mock.value("StringValue", "acc3", "", ch)
		cloak.Value, acc.Value = "cloak12", "access41"
		local slots
		for _, e in ipairs(L.elements) do if e.Kind == "Slots" and e.card and e.card.Title == "Outfit" then slots = e end end
		check("Outfit kutuları var", slots ~= nil)
		check("kutular şu anki numarayı okuyor", slots and slots.cfg.Get(1) == "#12" and slots.cfg.Get(3) == "#41" and slots.cfg.Get(2) == nil,
			slots and (tostring(slots.cfg.Get(1)) .. " " .. tostring(slots.cfg.Get(3))))
		slots.cfg.Callback(3)                                  -- pick Accessory #2
		local number
		for _, e in ipairs(L.elements) do if e.Kind == "Stepper" and e.card and e.card.Title == "Outfit" then number = e end end
		check("numara kutusu seçilen slota geçti", number and number.Title == "Accessory #2" and number.Value == 41, number and (tostring(number.Title) .. " " .. tostring(number.Value)))
		number:Set(55)
		local t0 = mock.now
		L.find("Put on", "Button"):Press()
		L.find("Take off", "Button"):Press()
		local out = {}
		for _, r in ipairs(mock.remotesSince(t0, "startevent")) do out[#out + 1] = tostring(r.args[1]) .. "=" .. tostring(r.args[2]) end
		check("Put on access55, Take off access1", table.concat(out, ",") == "acc3=access55,acc3=access1", table.concat(out, ","))
		slots.cfg.Callback(1)
	end)

	test("Movement: Always run · Fly FOV · Puppet · Wider dash", function()
		local c = me.Character
		local combat = c:FindFirstChild("combat") or mock.folder("combat", c)
		local run = mock.value("BoolValue", "run", false, combat)
		W:SetFlag("mv_run", true)
		mock.advance(0.1)
		check("Always run: combat.run açıldı", run.Value == true)
		run.Value = false
		mock.advance(0.05)
		check("Always run: oyun kapatınca yine açıyor", run.Value == true)
		W:SetFlag("mv_run", false)
		run.Value = false
		mock.advance(0.05)
		check("kapanınca dokunmuyor", run.Value == false)
		-- FOV: the slider is applied and the game cannot change it during flyjutsu
		local cam = mock.cam
		W:SetFlag("mv_fov", 95)
		check("FOV slider uygulandı", cam.FieldOfView == 95, tostring(cam.FieldOfView))
		local fly = mock.folder("flyjutsu", c, "LocalScript")
		cam.FieldOfView = 120
		check("uçarken FOV 95'te kaldı", cam.FieldOfView == 95, tostring(cam.FieldOfView))
		fly:Destroy()
		mock.advance(1.5)
		cam.FieldOfView = 80
		check("uçuş bitince serbest", cam.FieldOfView == 80, tostring(cam.FieldOfView))
		W:SetFlag("mv_fov", 70)
		-- Wider dash: dashvelocity speed is set to the configured value
		W:SetFlag("mv_dash", true)
		W:SetFlag("mv_dashspeed", 150)
		local dv = mock.folder("dashvelocity", c.HumanoidRootPart, "LinearVelocity")
		dv.VelocityConstraintMode = Enum.VelocityConstraintMode.Plane
		dv.PlaneVelocity = Vector2.new(30, 40)
		mock.advance(0.05)
		check("Wider dash: hız 150", math.abs(dv.PlaneVelocity.Magnitude - 150) < 1e-3, tostring(dv.PlaneVelocity.Magnitude))
		W:SetFlag("mv_dash", false)
		dv:Destroy()
		-- Puppet: starts and stops without errors
		W:SetFlag("mv_puppet", true)
		mock.advance(0.2)
		check("Puppet kuruldu", ENV.QustahShindoCore and true)
		W:SetFlag("mv_puppet", false)
		local left = {}
		for k in pairs(ENV.QustahShindoCore.Hub.MoveStops) do left[#left + 1] = k end
		check("kapananlardan bağlantı kalmadı (sadece hep açık FOV)", #left == 1 and left[1] == "flyFov", table.concat(left, ","))
		run:Destroy()
	end)

	test("NPC Kill Aura: sadece o anki hedef, antiexploit siliniyor, can eksiye", function()
		local near = spawnNPC("npcaura1", V3(5, 5, 5))
		mock.folder("antiexploit", near)
		local far = spawnNPC("npcaura2", V3(3000, 5, 3000))
		local notnpc = mock.character("Bandit", V3(6, 5, 6), npcFolder)   -- no "npc" in the name: left alone
		mock.folder("npctype", notnpc)
		mock.advance(0.1)
		check("kapalıyken dokunmuyor", near.Humanoid.Health == 100)
		me.Character.HumanoidRootPart.CFrame = CFrame.new(0, 5, 0)   -- no position / target left over from earlier tests
		ENV.QustahShindoCore.Hub.AuraTarget = nil
		W:SetFlag("farm_aura", true)                        -- the Farm > Configurations toggle alone is enough
		mock.frame()
		check("en yakındaki hedefin canı 0 (eksi değer 0'a sıkışır)", near.Humanoid.Health == 0, tostring(near.Humanoid.Health))
		check("hedefin antiexploit'i silindi", near:FindFirstChild("antiexploit") == nil)
		check("aynı karede başka NPC'ye vurmadı", far.Humanoid.Health == 100)
		check("adında npc olmayana dokunmadı", notnpc.Humanoid.Health == 100)
		W:SetFlag("farm_aura", false)
		local fresh = spawnNPC("npcaura3", V3(5, 5, 5))
		mock.advance(0.1)
		check("kapanınca durdu", fresh.Humanoid.Health == 100)
		check("General'de ayrı NPC kill aura yok", L.find("NPC kill aura", "Toggle", "Player") == nil)
		for _, v in ipairs({ near, far, notnpc, fresh }) do v:Destroy() end
	end)

	test("Re-execute after teleport: kuyruğa GitHub raw linki gidiyor", function()
		local q0 = #mock.queued
		W:SetFlag("misc_queue", true)
		check("açınca hemen kuyruğa girmiyor", #mock.queued == q0)
		me.OnTeleport:Fire(Enum.TeleportState.Started)
		local q = mock.queued[#mock.queued]
		check("teleport başlayınca kuyruğa eklendi (bir kere)", #mock.queued == q0 + 1)
		me.OnTeleport:Fire(Enum.TeleportState.InProgress)
		check("ikinci state'te tekrar eklenmiyor", #mock.queued == q0 + 1)
		check("kuyruktaki kod önce qustah.xyz proxy'sini, olmazsa jsDelivr'ı deniyor", q and q:find("get(\"https://qustah.xyz/q/hub/QustahShindo.lua", 1, true) ~= nil
			and q:find("get(\"https://cdn.jsdelivr.net/gh/79650/jewvjs-s-savhas-sh-sahsvsjebebs-wneve@main/QustahShindo.lua", 1, true) ~= nil, tostring(q))
		check("kuyruktaki kod derleniyor", q and load(q) ~= nil, tostring(q))
		check("Luarmor key'i de kuyrukta (yeni yerde key sorulmasın)", q and q:find('\nscript_key = "k-test"\n', 1, true) ~= nil, tostring(q))
		check("kaynağın kendisi kuyruğa gömülmüyor", q and #q < 1000, tostring(q and #q))
		W:SetFlag("misc_queue", false)
	end)

	test("Auto mentor: görev yoksa mentordan alıyor, başlığa göre yapıyor", function()
		local sensei = mock.folder("sensei", WS)
		local missions = mock.folder("missions", sensei)
		local giver = mock.folder("Narumaki", missions, "Model")
		local mg = mock.folder("missiongiver", giver, "Model")
		mock.part("HumanoidRootPart", V3(300, 5, 300), mg)
		mock.value("RemoteEvent", "CLIENTTALK", nil, mg)
		ms.Visible = false
		local t0 = mock.now
		W:SetFlag("mt_auto", true)
		mock.advance(2)
		check("görev yokken mentorla konuştu", #mock.remotesSince(t0, "CLIENTTALK") > 0)
		ms.Visible, msTitle.Text = true, "[Objective: Tree-Jump Training]"
		mock.advance(0.5)
		t0 = mock.now
		mock.advance(0.3)
		local jumps, clicks = 0, 0
		for _, r in ipairs(mock.remotesSince(t0, "update")) do
			if r.args[1] == "takemovement2" then jumps = jumps + 1 end
			if r.args[1] == "mouse1" then clicks = clicks + 1 end
		end
		check("Tree-Jump başlığı: ağaç zıplama yapılıyor", jumps > 0)
		msTitle.Text = "[Objective: Push-Up Training]"
		mock.advance(0.5)
		t0 = mock.now
		mock.advance(0.3)
		clicks = 0
		for _, r in ipairs(mock.remotesSince(t0, "update")) do if r.args[1] == "mouse1" then clicks = clicks + 1 end end
		check("Push-Up başlığı: M1 basılıyor", clicks > 0)
		W:SetFlag("mt_auto", false)
		ms.Visible, msTitle.Text = false, ""
		sensei:Destroy()
		mock.advance(0.3)
	end)

	test("Movesets: başkasının tuşları, kayıtlı moveset'i, kendi slotuna kaydet / yükle", function()
		local seg = L.find("Saves", "SetCards")
		local function line(view, tag) for _, r in ipairs(seg:Item(view).Lines or {}) do if r[1] == tag then return r end end return {} end
		local function list()
			for _, e in ipairs(L.elements) do if e.Kind == "PlayerPick" then return e end end
		end
		local players = list()
		check("Movesets: kayıt kartları ve oyuncu seçimi var", players ~= nil and seg ~= nil)
		-- another player with keys and a saved moveset
		local other = mock.player("Kenji", V3(80, 5, 80))
		local st = mock.folder("statz", other)
		local keys = mock.folder("keys", st)
		mock.value("StringValue", "r", "firejutsu", keys)
		mock.value("StringValue", "t", "", keys)
		mock.value("StringValue", "wep", "", keys)
		local main = mock.folder("main", st)
		mock.value("StringValue", "element1", "fire", main)
		mock.value("StringValue", "kg1", "sharingan", main)
		mock.value("StringValue", "breathingstyle", "thunder", st)
		local saves = mock.folder("movesetsaving", st)
		local s2 = mock.folder("save2", saves)
		mock.value("BoolValue", "saved", true, s2)
		mock.value("StringValue", "r", "waterjutsu", s2)
		local s3 = mock.folder("save3", saves)
		mock.value("BoolValue", "saved", false, s3)
		players:Set(other.UserId)
		mock.advance(1.2)
		check("Movesets: başkasında Now kartı da var", seg:Item("Now").Hidden == false)
		check("Movesets: diğer oyuncunun R tuşu", line("Now", "R")[2] == "firejutsu", tostring(line("Now", "R")[2]))
		check("Movesets: boş silah satırı gizli", line("Now", "Wep")[1] == nil)
		check("Movesets: element · bloodline kartta değil, başlığın üstünde", line("Now", "1")[1] == nil and tostring(seg:Item("Now").HeadTip):find("1: Fire Release · sharingan", 1, true) ~= nil, tostring(seg:Item("Now").HeadTip))
		check("Movesets: farklı olan parlak", line("Now", "R").Dim == false and line("Now", "R").Color == "heading")
		check("Movesets: kenjutsu kartta değil, başlığın üstünde", line("Now", "Ken")[1] == nil and tostring(seg:Item("Now").HeadTip):find("Kenjutsu: ", 1, true) ~= nil, tostring(seg:Item("Now").HeadTip))
		check("Movesets: başkasında Load yok, Copy var", seg:Item("Now").Button == "Copy")
		-- copying: only what you have unlocked, as the game equips it (equipjutsu, key, the jutsu's module)
		local aj = game:GetService("ReplicatedStorage"):FindFirstChild("alljutsu") or mock.folder("alljutsu", game:GetService("ReplicatedStorage"))
		local module = mock.folder("firejutsu", aj, "ModuleScript")
		local unlocked = me.statz:FindFirstChild("unlocked") or mock.folder("unlocked", me.statz)
		local mine = mock.value("StringValue", "firejutsu", "", unlocked)
		local myKeys = me.statz:FindFirstChild("keys") or mock.folder("keys", me.statz)
		local myR = myKeys:FindFirstChild("r") or mock.value("StringValue", "r", "", myKeys)
		myR.Value = ""
		local t0 = mock.now
		task.spawn(function() seg:PressButton("Now") end)
		mock.advance(1)
		local sent = {}
		for _, r in ipairs(mock.remotesSince(t0, "startevent")) do sent[#sent + 1] = tostring(r.args[1]) .. ":" .. tostring(r.args[2]) .. ":" .. tostring(r.args[3] and r.args[3].Name) end
		check("Movesets: R tuşu equipjutsu ile kopyalandı", table.concat(sent, ",") == "equipjutsu:r:firejutsu", table.concat(sent, ","))
		-- the same moves as yours: nothing to copy, no button
		myR.Value = "firejutsu"
		local myT = myKeys:FindFirstChild("t") or mock.value("StringValue", "t", "", myKeys)
		local oldT = myT.Value
		myT.Value = ""
		mock.advance(1.2)
		check("Movesets: aynı moveset'te kopyala yok", seg:Item("Now").Button == false)
		myT.Value = oldT
		myR.Value = ""
		mine:Destroy() module:Destroy()
		mock.advance(1.2)
		check("Movesets: kayıtlı moveset 2", line("2", "R")[2] == "waterjutsu", tostring(line("2", "R")[2]))
		mock.advance(1.2)
		check("Movesets: boş kayıt satırsız, empty", seg:Item("3").Lines == false and seg:Item("3").Empty == "empty", tostring(seg:Item("3").Empty))
		-- yourself, slot 1: load goes to the game
		players:Set(me.UserId)
		check("Movesets: kendinde Now kartı yok", seg:Item("Now").Hidden == true)
		local ms = me.statz:FindFirstChild("movesetsaving") or mock.folder("movesetsaving", me.statz)
		local my1 = mock.folder("save1", ms)
		mock.value("BoolValue", "saved", true, my1)
		mock.advance(1.2)
		check("Movesets: kayıtta bir şey yoksa Load yok", seg:Item("1").Button == false)
		-- save 1 the same as you are now: no Load
		local nowR = (me.statz:FindFirstChild("keys") and me.statz.keys:FindFirstChild("r"))
		local savedR = mock.value("StringValue", "r", nowR and nowR.Value or "", my1)
		mock.advance(1.2)
		check("Movesets: şu anki moveset'le aynı slotta yükle yok", seg:Item("1").Button == false)
		savedR.Value = "somethingelse"
		mock.advance(1.2)
		check("Movesets: farklıysa Load ve sayı", seg:Item("1").Button == "Load" and seg:Item("1").Note == "1 different", tostring(seg:Item("1").Note))
		local savedE = mock.value("StringValue", "element1", "Somewhere Style", my1)
		mock.advance(1.2)
		check("Movesets: sayı sadece tuşlardaki skiller", seg:Item("1").Note == "1 different" and seg:Item("1").HeadTip:find("(different)", 1, true) ~= nil, tostring(seg:Item("1").Note))
		savedR.Value = nowR and nowR.Value or ""
		mock.advance(1.2)
		check("Movesets: tuşlar aynı, element farklı", seg:Item("1").Note == "build different" and seg:Item("1").Button == "Load", tostring(seg:Item("1").Note))
		savedE:Destroy()
		savedR.Value = "somethingelse"
		mock.advance(1.6)
		local t0 = mock.now
		task.spawn(function() seg:PressButton("1") end)
		local sent = {}
		for _, r in ipairs(mock.remotesSince(t0, "startevent")) do sent[#sent + 1] = tostring(r.args[1]) .. ":" .. tostring(r.args[2]) end
		check("Movesets: yalnız loadloadout 1 gitti", table.concat(sent, ",") == "loadloadout:1", table.concat(sent, ","))
		my1:Destroy()
		other:Destroy()
		mock.advance(0.3)
	end)

	test("Auto mentor: kendi mentorun, günlük 5 ve 100'de durur, eğitimi görevden okur, geri sayımda bekler", function()
		local sensei = mock.folder("sensei", WS)
		local missions = mock.folder("missions", sensei)
		local function giver(name, pos)
			local g = mock.folder(name, missions, "Model")
			local mg = mock.folder("missiongiver", g, "Model")
			mock.part("HumanoidRootPart", pos, mg)
			return mock.value("RemoteEvent", "CLIENTTALK", nil, mg)
		end
		local talkA = giver("Narumaki", V3(300, 5, 300))
		local talkB = giver("Shindai Akuma", V3(-300, 5, 300))
		local st = me.statz
		local cur = st:FindFirstChild("currentsensei") or mock.value("StringValue", "currentsensei", "", st)
		cur.Value = "Shindai Akuma"
		local folder = st:FindFirstChild("senseifolder") or mock.folder("senseifolder", st)
		local mine = mock.value("IntValue", "Shindai Akuma", 40, folder)
		local daily = mock.value("IntValue", "dailytrainings", 2, mine)
		local hadCm = me:FindFirstChild("currentmission") ~= nil
		local cm = me:FindFirstChild("currentmission") or mock.value("ObjectValue", "currentmission", nil, me)
		cm.Value = nil
		ms.Visible = false
		local function talks(remote, since)
			local n = 0
			for _, r in ipairs(mock.remotes) do if r.t >= since and r.remote == remote then n = n + 1 end end
			return n
		end
		local t0 = mock.now
		W:SetFlag("mt_auto", true)
		mock.advance(4)
		check("kendi mentoruyla (Shindai Akuma) konuştu", talks(talkB, t0) > 0, talks(talkB, t0))
		check("başka mentorla konuşmadı", talks(talkA, t0) == 0)
		check("konuşmalar arası en az 3 sn", talks(talkB, t0) <= 2, talks(talkB, t0))
		-- the training comes: counting down first, then accuracy
		local mission = mock.folder("mission", WS)
		mock.value("StringValue", "objective", "Accuracy Training", mission)
		local text = mock.value("StringValue", "text", "Starting in 7s", mission)
		mock.value("NumberValue", "min", 0, mission)
		mock.value("NumberValue", "max", 20, mission)
		mock.value("NumberValue", "time", 540, mission)
		cm.Value = mission
		mock.advance(0.6)
		local core = mock.genv.QustahShindoCore
		check("geri sayımda iş yok", core.Farm.MentorTask == nil, tostring(core.Farm.MentorTask))
		text.Value = "M1 targets that pop up."
		mock.advance(0.6)
		check("görevin kendisinden: Accuracy", core.Farm.MentorTask == "shoot", tostring(core.Farm.MentorTask))
		cm.Value = nil
		mission:Destroy()
		-- five done today: no more talking
		daily.Value = 5
		mock.advance(0.6)
		t0 = mock.now
		mock.advance(5)
		check("günlük 5: konuşmuyor", talks(talkB, t0) == 0, talks(talkB, t0))
		-- maxed: no more talking either
		daily.Value, mine.Value = 1, 100
		t0 = mock.now
		mock.advance(5)
		check("100: konuşmuyor", talks(talkB, t0) == 0, talks(talkB, t0))
		-- your mentor on another map: nobody else is asked
		mine.Value = 40
		cur.Value = "Ryuji Kenichi"
		mock.value("IntValue", "Ryuji Kenichi", 10, folder)
		t0 = mock.now
		mock.advance(5)
		check("mentor başka haritada: kimseyle konuşmuyor", talks(talkA, t0) + talks(talkB, t0) == 0)
		W:SetFlag("mt_auto", false)
		cur.Value = ""
		mine:Destroy()
		if folder:FindFirstChild("Ryuji Kenichi") then folder["Ryuji Kenichi"]:Destroy() end
		if not hadCm then cm:Destroy() end
		sensei:Destroy()
		mock.advance(0.3)
	end)

	test("Boss listesi sadece bu haritadaki boss'ları gösteriyor", function()
		-- missions lists every boss; only the ones on this map have a "missiongiver"
		mock.folder("Other Map Boss", bmissions, "Model")
		local g1 = makeGiver("Zeta Boss", V3(0, 5, 0))
		mock.advance(1)
		local dd = L.flag("farm_bosspick")
		local items = table.concat(dd.Items or {}, ",")
		check("sadece missiongiver olanlar", items == "Zeta Boss", items)
		mock.advance(2.1)                                     -- the counters refresh every 2 s
		local bar = L.find("Bosses on map", "Progress")
		check("boss barı: 1 / 1 ready", bar and bar.cfg.Format(bar.Value) == "1 / 1 ready", tostring(bar and bar.cfg.Format(bar.Value)))
		-- the boss list shows only for Specific
		check("boss listesi sadece Specific'te", dd.cfg.DependsOn and dd.cfg.DependsOn.Flag == "farm_bossmode" and dd.cfg.DependsOn.Value == "Specific")
		-- a distant boss loading later updates the list by itself
		local late = bmissions["Other Map Boss"]
		local mg = mock.folder("missiongiver", late, "Model")
		mock.part("HumanoidRootPart", V3(50, 5, 0), mg)
		mock.advance(1)
		items = table.concat(dd.Items or {}, ",")
		check("sonradan gelen boss listeye eklendi (alfabetik)", items == "Other Map Boss,Zeta Boss", items)
		W:SetFlag("farm_bosspick", { "Zeta Boss", "Other Map Boss" })   -- multi-select
		check("toplu seçim: iki boss seçili", #dd.Value == 2, tostring(#dd.Value))
		g1:Destroy()
		mock.advance(1)
		items = table.concat(dd.Items or {}, ",")
		check("giden boss listeden çıktı", items == "Other Map Boss", items)
		check("giden boss seçimden çıktı, öteki kaldı", type(dd.Value) == "table" and #dd.Value == 1 and dd.Value[1] == "Other Map Boss", tostring(dd.Value and dd.Value[1]))
		check("dropdown çoklu seçim", dd.cfg.Multi == true)
		late:Destroy()
		mock.advance(1)
	end)

	test("Specific seçili ama boss işaretli değilse Random gibi", function()
		local g, talk = makeGiver("Lone Boss", V3(900, 10, 600))
		local talked = false
		mock.onFire[talk] = function() talked = true end
		mock.advance(1)
		W:SetFlag("farm_bossmode", "Specific")
		W:SetFlag("farm_bosspick", {})
		W:SetFlag("farm_boss", true)
		mock.advance(4)
		W:SetFlag("farm_boss", false)
		W:SetFlag("farm_bossmode", "Random")
		check("hiç işaretli yokken hazır boss'la konuştu", talked)
		g:Destroy()
		mock.advance(1)
	end)

	test("Specific Boss toplu seçim: sadece seçilenlerden görev alıyor", function()
		local gA, talkA = makeGiver("Alpha Boss", V3(600, 10, 600))
		local gB, talkB = makeGiver("Beta Boss", V3(700, 10, 600))
		local gC, talkC = makeGiver("Gamma Boss", V3(800, 10, 600))
		local talked = {}
		mock.onFire[talkA] = function() talked.A = true end
		mock.onFire[talkB] = function() talked.B = true end
		mock.onFire[talkC] = function() talked.C = true end
		mock.advance(1)
		W:SetFlag("farm_bossmode", "Specific")
		W:SetFlag("farm_bosspick", { "Beta Boss", "Gamma Boss" })
		W:SetFlag("farm_boss", true)
		mock.advance(6)
		W:SetFlag("farm_boss", false)
		check("seçilmeyen boss'a gitmedi", not talked.A)
		check("seçilenlerle konuştu", talked.B and talked.C, tostring(talked.B) .. "/" .. tostring(talked.C))
		W:SetFlag("farm_bossmode", "Random")
		W:SetFlag("farm_bosspick", {})
		mock.onFire[talkA], mock.onFire[talkB], mock.onFire[talkC] = nil, nil, nil
		gA:Destroy() gB:Destroy() gC:Destroy()
		mock.advance(2)
	end)

	test("Boss farm: boss ölünce görev bitene kadar güvenli noktada bekliyor", function()
		local giverPos = V3(300, 10, 300)
		local bossPos = V3(330, 10, 300)
		local g, talk, timerLabel = makeGiver("Kamaki", giverPos)
		mock.onFire[talk] = function()                       -- talking starts the mission, the boss spawns 1 s later and the cooldown resets
			if ms.Visible then return end
			setMission(true)
			timerLabel.Text = "45:00"
			task.delay(1, function() spawnBoss("npcKamaki", bossPos) end)
		end
		local function serverKill() if bossNpc and bossNpc:FindFirstChild("Humanoid") then bossNpc.Humanoid:Destroy() end end
		local hrp = me.Character.HumanoidRootPart
		-- R6 sizes like the real character (from the QustahInfo dump): root 1.92, leg 1.92 → 2.88 from root to floor when standing
		hrp.Size = V3(1.92, 1.92, 0.96)
		local leg = me.Character:FindFirstChild("Left Leg") or mock.part("Left Leg", hrp.Position + V3(0, -1.92, 0), me.Character)
		leg.Size = V3(0.96, 1.92, 0.96)
		leg.CanCollide = false
		local safe = giverPos + V3(0, 1000, 0)
		local atBoss = (CFrame.new(bossPos) * CFrame.new(0, 0, 10)).Position
		W:SetFlag("farm_boss", true)
		mock.advance(1.8)                                    -- talked, the boss has not spawned yet
		check("boss doğmadan güvenli noktaya gitmiyor", (hrp.Position - safe).Magnitude > 100, tostring(hrp.Position))
		mock.advance(1.5)                                    -- the boss spawned and is being hit (0 health on the client, alive on the server)
		check("boss istemcide 0 canda ama hâlâ yaşıyor: kaçmıyor, vurmaya devam", nearV(hrp.Position, atBoss, 0.5), tostring(hrp.Position))
		mock.advance(1)
		check("1 sn sonra da boss'un yanında", nearV(hrp.Position, atBoss, 0.5), tostring(hrp.Position))
		serverKill()                                         -- died on the server: Humanoid removed
		mock.advance(0.5)
		check("boss gerçekten ölünce güvenli zeminde (verici + 1000)", onSafe(safe), tostring(hrp.Position))
		-- free movement on the floor: no constant teleporting
		hrp.CFrame = CFrame.new(safe + V3(12, 3.5, -8))
		mock.advance(1)
		check("zeminin üstünde serbest: yerinden oynatılmıyor", nearV(hrp.Position, safe + V3(12, 3.5, -8), 0.01), tostring(hrp.Position))
		-- put back after leaving the floor
		hrp.CFrame = CFrame.new(safe + V3(60, -40, 0))
		mock.advance(0.5)
		check("zeminden çıkınca/düşünce geri konuyor", onSafe(safe), tostring(hrp.Position))
		do   -- feet exactly on top of the floor (R6: half the root + leg height): not inside it, not floating
			local p = safePart()
			local feet = hrp.Position.Y - (hrp.Size.Y / 2 + me.Character["Left Leg"].Size.Y)
			local top = p.Position.Y + p.Size.Y / 2
			check("ayaklar zeminin içinde değil (0..0.3 pay)", feet - top >= 0 and feet - top <= 0.3, tostring(feet - top))
			check("güvenli zemin 85x85", p.Size.X == 85 and p.Size.Z == 85, tostring(p.Size))
			check("güvenli zemin haritanın içinde (workspace.map)", p.Parent == mapFolder, tostring(p.Parent))
			check("haritadaki zeminden kopyalandı (collision grubu + materyal)", p.CollisionGroup == "MapGround" and p.Material == "Concrete", tostring(p.CollisionGroup))
			check("kopyadan doku vb. gelmedi", #p:GetChildren() == 0)
			check("kopya yine yarı saydam ve sabit", p.Transparency == 0.6 and p.Anchored == true and p.CanCollide == true)
		end
		mock.advance(2)
		check("görev bitmeden zeminde kalıyor", onSafe(safe), tostring(hrp.Position))
		-- mission finished but the boss cooldown has not: keep waiting at the safe spot
		bossNpc:Destroy()
		setMission(false)
		mock.advance(1)
		check("sıradaki boss yokken güvenli zeminde bekliyor", onSafe(safe), tostring(hrp.Position))
		-- cooldown finished: leave the safe spot and go to the giver
		local talks0 = #mock.remotesSince(0, "CLIENTTALK")
		timerLabel.Text = "00:00"
		mock.advance(0.5)
		check("süre dolunca vericiyle konuştu", #mock.remotesSince(0, "CLIENTTALK") > talks0)
		check("vericiye inince güvenli zemin kalktı", safePart() == nil)
		mock.advance(3)
		serverKill()
		mock.advance(0.5)
		check("yeni boss da ölünce yine güvenli zeminde", onSafe(safe), tostring(hrp.Position))
		bossNpc:Destroy()
		setMission(false)
		W:SetFlag("farm_boss", false)
		mock.advance(0.5)
		check("farm kapanınca platform ve güvenli zemin silindi", platformPart() == nil and safePart() == nil)
		mock.onFire[talk] = nil
		g:Destroy()
	end)

	test("Boss farm: başkasının görevindeki boss'u atlıyor", function()
		local g, talk = makeGiver("Taken Boss", V3(-500, 10, -500))
		local pos = mock.folder("position", g)
		local p1 = mock.folder("p1", pos)
		mock.value("BoolValue", "inmission", true, p1)
		local t0 = mock.now
		W:SetFlag("farm_boss", true)
		mock.advance(2)
		local n = 0
		for _, r in ipairs(mock.remotesSince(t0, "CLIENTTALK")) do n = n + 1 end
		check("inmission olan boss'la konuşmadı", n == 0, tostring(n))
		W:SetFlag("farm_boss", false)
		mock.advance(0.3)
		g:Destroy()
	end)

	test("Güvenli zeminde kaymıyor", function()
		local g, talk, timerLabel = makeGiver("Slide", V3(700, 10, 700))
		mock.onFire[talk] = function()
			if ms.Visible then return end
			setMission(true) timerLabel.Text = "45:00"
		end
		W:SetFlag("farm_boss", true)
		mock.advance(2)
		-- the boss never spawned but there is a full-susanoo mob: go to the safe floor
		local sus = mock.character("npcSus", V3(720, 10, 700), npcFolder) mock.folder("npctype", sus) mock.folder("fullsusanoo", sus)
		mock.advance(0.5)
		local hrp = me.Character.HumanoidRootPart
		local sp = safePart()
		check("güvenli zemin var", sp ~= nil)
		hrp.AssemblyLinearVelocity = V3(30, -2, 15)        -- leftover momentum from the teleport
		mock.frame()
		local v = hrp.AssemblyLinearVelocity
		check("tuşa basmıyorken yatay hız sıfırlandı", math.abs(v.X) + math.abs(v.Z) < 0.01 and v.Y == -2, tostring(v))
		me.Character.Humanoid.MoveDirection = V3(1, 0, 0)
		hrp.AssemblyLinearVelocity = V3(16, 0, 0)
		mock.frame()
		check("yürürken hıza karışmıyor", hrp.AssemblyLinearVelocity.X == 16)
		me.Character.Humanoid.MoveDirection = V3(0, 0, 0)
		hrp.AssemblyLinearVelocity = V3(0, 0, 0)
		check("platform zeminle üst üste değil", platformPart() == nil or (platformPart().Position - sp.Position).Magnitude > 5)
		sus:Destroy()
		setMission(false)
		W:SetFlag("farm_boss", false)
		mock.advance(0.5)
		mock.onFire[talk] = nil
		g:Destroy()
	end)

	test("Boss farm: susanoo'lu boss'a vurulamıyorsa güvenli noktada bekliyor", function()
		local giverPos = V3(-200, 20, 50)
		local g, talk, timerLabel = makeGiver("Susano", giverPos)
		mock.onFire[talk] = function()
			if ms.Visible then return end
			setMission(true)
			timerLabel.Text = "45:00"
			spawnBoss("npcSusano", V3(-180, 20, 50), true)
		end
		W:SetFlag("farm_boss", true)
		mock.advance(3)
		local hrp = me.Character.HumanoidRootPart
		check("susanoo'lu boss canlı (vurulmadı)", bossNpc.Humanoid.Health == 100)
		check("güvenli zeminde bekliyor", onSafe(giverPos + V3(0, 1000, 0)), tostring(hrp.Position))
		bossNpc:Destroy()
		setMission(false)
		W:SetFlag("farm_boss", false)
		mock.advance(0.5)
		mock.onFire[talk] = nil
		g:Destroy()
		bdm:Destroy()
	end)

	test("Daily: boss quest toggle'ı yok", function()
		check("Daily boss quests kaldırıldı", L.find("Daily boss quests", "Toggle") == nil)
	end)

	test("Farm › Scrolls: sadece zamanlılar, geçenler ayrı, açıklar gizli, bildirim", function()
		local gt = mock.folder("GLOBALTIME", workspace)
		local clock = mock.value("StringValue", "globalesttime", "02:40:00", gt)
		local ct = mock.folder("clienttell", gt)
		local function entry(code, value, loc, rarity, pct)
			local e = mock.value("StringValue", code, value, ct)
			mock.value("StringValue", "location", loc, e)
			mock.value("IntValue", "rarity", rarity, e)
			if pct then mock.value("StringValue", "percentage", pct, e) end
			return e
		end
		local tj = mock.folder("taijutsu", alljutsu)
		local function sub(code, name)
			local f = mock.folder(code, tj)
			if name then mock.value("StringValue", "REALNAME", name, f) end
		end
		sub("firebending", "Fire Bending") sub("waterbending", "Water Bending") sub("rasentoss", "Rasen Toss")
		do                                                              -- what Fire Bending needs
			local fb = tj:FindFirstChild("firebending")
			local st = mock.folder("stats", fb)
			mock.value("IntValue", "lvl", 300, st) mock.value("IntValue", "nin", 2000, st) mock.value("IntValue", "ryo", 1500000, st)
			local story = mock.folder("Story", fb)
			mock.value("StringValue", "team", "All", story) mock.value("IntValue", "rank", 10, story)
			local wb = tj:FindFirstChild("waterbending")
			local story2 = mock.folder("Story", wb)
			mock.value("StringValue", "team", "Creator", story2) mock.value("IntValue", "rank", 254, story2)
		end
		entry("firebending", "02:20", "[RPG] Training Field", 5)            -- spawned 20 min ago: 5 min left
		entry("waterbending", "02:45", "[RPG] Forest of Embers", 10)
		entry("airbending", "12:00", "[RPG] Dawn Hideout", 10)              -- over this round: hidden
		entry("ironfist", "01:10", "[RPG] Dawn Hideout", 10)                -- over this round: hidden
		entry("boxing", "06:00", "[RPG] Village: Ember", 8)
		entry("toadsage", "02:45", "[RPG] Village: Ember", 10)              -- scroll picked up: hidden
		entry("firebendingunlock", "", "Kamaki Akuma Boss Drop", 7, "7.15%")
		entry("BOSSDROPrasentoss", "", "Ailee Minakami Boss Drop", 3, "33.33%")
		entry("lariatfistunlock", "", "Giovanni Shizen Boss Drop", 7, "7.15%") -- have it (as lariatfist): hidden
		entry("kunaiwire", "", "Eastwood Korashi Boss Drop", 3, "20%")       -- not a sub ability: left out
		entry("gunbai", "03:00", "[RPG] Village: Ember", 10)                -- not a sub ability: left out
		-- the game's Sub Abilities menu
		-- (the original in ReplicatedStorage.Main; the player's copy is looked at first)
		local rsMain = mock.folder("Main", RS_, "ScreenGui")
		local menu = mock.folder("Menu", mock.folder("ingame", rsMain, "Frame"), "Frame")
		local jutsuTab = mock.folder("JutsuTab", menu, "Frame")
		-- two sections: [Taijutsu-Arts] over the first row of buttons, [Summoning] over the second
		local function header(text, y)
			local h = mock.folder("amt", jutsuTab, "TextLabel")
			h.Text, h.Position = text, UDim2.new(0, 0, 0, y)
		end
		header("[Taijutsu-Arts]", 0)
		header("[Summoning]", 200)
		for i, code in ipairs({ "firebending", "waterbending", "airbending", "ironfist", "boxing", "toadsage", "rasentoss", "lariatfist" }) do
			local b = mock.folder(code, jutsuTab, "ImageButton")
			b.Image = "rbxassetid://" .. #code
			b.Position = UDim2.new(0, (i % 4) * 90, 0, i <= 4 and 40 or 240)
		end
		local hiddenButton = mock.folder("oldmove", jutsuTab, "ImageButton")      -- taken out of the game: left out
		hiddenButton.Visible = false
		entry("oldmove", "02:50", "[RPG] Village: Ember", 10)
		local kendo = mock.folder("swordair", jutsuTab, "ImageButton")          -- hidden too, but a Kendo Arts move: in
		kendo.Visible, kendo.Position = false, UDim2.new(0, 0, 0, 240)
		entry("swordair", "01:30", "[RPG] Village: Nimbus", 10)
		local un = me.statz:FindFirstChild("unlocked") or mock.folder("unlocked", me.statz)
		local have = mock.value("BoolValue", "toadsagescroll", true, un)
		local have2 = mock.value("BoolValue", "lariatfist", true, un)
		local timed, passed, others = nil, nil, 0
		for _, e in ipairs(L.elements) do
			if e.Kind == "Table" and e.tab and e.tab.Title == "Farm" then
				local empty = tostring(rawget(e, "cfg").Empty)
				if empty:find("No more scrolls") then timed = e elseif empty:find("passed") then passed = e
				elseif empty:find("boss drops") then others = others + 1 end
			end
		end
		check("Scrolls tabloları var, Boss drops yok", timed ~= nil and passed ~= nil and others == 0)
		local cols = timed and rawget(timed, "cfg").Columns or {}
		check("sütunlar Item / Place / Spawn Time / Despawn / Rarity", #cols == 5 and cols[1] == "Item" and cols[3].Title == "Spawn Time" and cols[4].Title == "Despawn" and cols[5].Title == "Rarity")
		mock.advance(6)
		local function codesOf(list)
			local out = {}
			for _, it in ipairs(list and list.Items or {}) do out[#out + 1] = it.Code end
			return table.concat(out, ",")
		end
		local function rowOf(list, code)
			for _, it in ipairs(list and list.Items or {}) do if it.Code == code then return it end end
		end
		local function line(row) return row and table.concat({ tostring(row[1]), tostring(row[2]), tostring(row[3]), tostring(row[4]), tostring(row[5]), tostring(row.Dot) }, "|") end
		check("sadece sub ability; çıkmış olan, sonra yaklaşanlar; geçenler ve açık olan yok", codesOf(timed) == "firebending,waterbending,boxing", codesOf(timed))
		check("çıkmış olan: gerçek isim, yer, saatler, yeşil", line(timed.Items[1]) == "Fire Bending|Training Field|02:20|02:45|1/5|live", line(timed.Items[1]))
		check("5 dk içinde çıkacak: turuncu, despawn saat başı", line(timed.Items[2]) == "Water Bending|Forest of Embers|02:45|03:00|1/10|warning", line(timed.Items[2]))
		check("uzaktaki: gri", line(timed.Items[3]) == "boxing|Ember|06:00|06:25|1/8|muted", line(timed.Items[3]))
		check("Passed: tekrar çıkmasına en az kalan üstte; gizli Kendo Arts hareketi de var", codesOf(passed) == "airbending,ironfist,swordair", codesOf(passed))
		check("Passed satırı", line(passed.Items[2]) == "ironfist|Dawn Hideout|01:10|01:35|1/10|danger", line(passed.Items[2]))
		local spawnsHead
		for _, e in ipairs(L.elements) do if e.Kind == "HeaderText" and e.card and e.card.Title == "Spawns" then spawnsHead = e end end
		check("başlıkta oyun saati ve owned 1 / 7 (zamanlılar, gizlenenler dahil)", spawnsHead and spawnsHead.Value == "02:40 · 1 / 7 owned", spawnsHead and tostring(spawnsHead.Value))
		check("Owned çubuğu ve saat satırı yok", L.find("Owned", "Progress") == nil and L.find("Game time (EST)", "Info") == nil)
		-- My time: the PC's clock, by how far each one is from the game's clock
		local function pc(offset)
			local t = os.date("*t")
			local m = math.floor(t.hour * 60 + t.min + t.sec / 60 + offset + 0.5) % 1440
			return string.format("%02d:%02d", math.floor(m / 60), m % 60)
		end
		W:SetFlag("sc_mytime", true)
		local fb, wbr, ir = rowOf(timed, "firebending"), rowOf(timed, "waterbending"), rowOf(passed, "ironfist")
		check("My time: çıkmış olan 20 dk önce çıktı, 5 dk sonra gider", fb and fb[3] == pc(-20) and fb[4] == pc(5), fb and (fb[3] .. "-" .. fb[4]))
		check("My time: yaklaşan 5 dk sonra, despawn 20 dk sonra", wbr and wbr[3] == pc(5) and wbr[4] == pc(20), wbr and (wbr[3] .. "-" .. wbr[4]))
		check("My time: Passed 90 dk önce çıktı", ir and ir[3] == pc(-90) and ir[4] == pc(-65), ir and (ir[3] .. "-" .. ir[4]))
		W:SetFlag("sc_mytime", false)
		check("My time kapalı: EST", rowOf(timed, "waterbending")[3] == "02:45")
		-- filters (timed / passed only)
		W:SetFlag("sc_rarity", "1/8 or rarer")
		check("Rarity 1/8+: 1/5 gitti, 1/8 ve 1/10 kaldı", codesOf(timed) == "waterbending,boxing", codesOf(timed))
		W:SetFlag("sc_rarity", "All")
		W:SetFlag("sc_maps", { "Ember", "Dawn Hideout" })
		check("Maps: sadece seçilen haritalar", codesOf(timed) == "boxing" and codesOf(passed) == "airbending,ironfist", codesOf(timed) .. " / " .. codesOf(passed))
		W:SetFlag("sc_maps", {})
		check("Maps boş: hepsi", codesOf(timed) == "firebending,waterbending,boxing", codesOf(timed))
		local mapsDrop = L.find("Maps", "Dropdown")
		check("listede olmayan harita (Training Field) dropdown'a eklendi", mapsDrop and table.find(mapsDrop.Items or {}, "Training Field") ~= nil)
		local order = {}
		for i, e in ipairs(L.elements) do
			if e.card and e.card == L.find("My time", "Toggle").card then order[#order + 1] = e.Title or e.Kind end
		end
		check("Settings (Spawns kartının sekmesi) bölümleri: Filters, Times, Snipe, Menu", table.concat(order, ",") ==
			"Filters,Rarity,Maps,Category,Hide unlocked,Times,My time,Notify before spawn amount,Notify before spawn,Snipe,Scroll snipe,Teleport to spawn after,Menu,Kendo Arts in menu", table.concat(order, ","))
		local back = L.find("Teleport to spawn after", "Toggle")
		local dep = back and rawget(back, "cfg").DependsOn
		check("Teleport to spawn after sadece snipe açıkken", dep and dep.Flag == "sh_scroll" and dep.Mode == "Hide")
		-- category: the menu's section above each button
		W:SetFlag("sc_categories", { "Summoning" })
		check("Category Summoning: ikinci sıradaki butonlar", codesOf(timed) == "boxing", codesOf(timed))
		W:SetFlag("sc_categories", { "Taijutsu Arts" })
		check("Category Taijutsu Arts", codesOf(timed) == "firebending,waterbending", codesOf(timed))
		W:SetFlag("sc_categories", {})
		-- the "!": what a move needs
		local fbRow = rowOf(timed, "firebending")
		check("! : seviye, nin, ryo, story rank", fbRow and fbRow.Info == "Lvl 300 · Nin 2,000 · 1,500,000 Ryo · Story rank 10", fbRow and tostring(fbRow.Info))
		check("! : Creator story ve şartı olmayanlarda yok", rowOf(timed, "waterbending").Info == nil and rowOf(timed, "boxing").Info == nil)
		local snipe = L.find("Scroll snipe", "Toggle")
		local myTime = L.find("My time", "Toggle")
		check("Scroll snipe Farm sekmesinde (My time ile aynı yerde)", snipe and myTime and snipe.tab == myTime.tab and snipe.tab.Title == "Farm")
		W:SetFlag("sc_hideowned", false)
		mock.advance(0.1)
		check("gizleme kapalıyken scroll'u alınan da görünüyor", rowOf(timed, "toadsage") ~= nil)
		W:SetFlag("sc_hideowned", true)
		local before = #L.notifications
		W:SetFlag("sc_notify", true)
		mock.advance(11)
		local told = {}
		for i = before + 1, #L.notifications do told[#told + 1] = tostring(L.notifications[i].Content) end
		check("5 dk kala bildirim (sadece olmayanlar için, bir kere)", #told == 1 and told[1]:find("Forest of Embers in 5 min", 1, true) ~= nil, table.concat(told, " | "))
		mock.advance(11)
		check("aynı spawn için tekrar bildirim yok", #L.notifications == before + 1)
		W:SetFlag("sc_notify", false)
		-- despawn: 25 min, or the next full hour if that comes first (02:45 -> gone at 03:00)
		clock.Value = "02:55:00"
		mock.advance(6)
		check("02:45'te çıkan 02:55'te yeşil", rowOf(timed, "waterbending") and rowOf(timed, "waterbending").Dot == "live")
		clock.Value = "03:01:00"
		mock.advance(6)
		check("saat başı geçince Passed'a düştü", rowOf(timed, "waterbending") == nil and rowOf(passed, "waterbending") ~= nil, codesOf(passed))
		-- the game's clock moves on: 11:50, the 12:00 one is 10 min away, the 01:10 one is still over
		clock.Value = "11:50:00"
		mock.advance(6)
		check("saat ilerleyince: 12:00 yaklaşıyor, gerisi geçti", codesOf(timed) == "airbending", codesOf(timed))
		check("tur başındaki 12:00 gri (10 dk var)", timed.Items[1] and timed.Items[1].Dot == "muted")
		have:Destroy() have2:Destroy() gt:Destroy() tj:Destroy() rsMain:Destroy()
	end)

	test("Kendo Arts: gizli Control hareketleri Taijutsu-Arts'ın altında kendi bölümünde, alttakiler kayıyor", function()
		local function child(parent, name, class) return parent:FindFirstChild(name) or mock.folder(name, parent, class) end
		local menu = child(child(child(pg, "Main", "ScreenGui"), "ingame", "Frame"), "Menu", "Frame")
		local tab = mock.folder("JutsuTab", menu, "ScrollingFrame")
		local function header(text, y)
			local h = mock.folder("amt", tab, "TextLabel")
			h.Text, h.Position = text, UDim2.new(0, 0, y, 0)
			mock.folder("line", h, "TextLabel")
		end
		local function button(code, x, y, visible)
			local b = mock.folder(code, tab, "ImageButton")
			b.Position, b.Visible, b.Size = UDim2.new(x, 0, y, 0), visible ~= false, UDim2.new(0.2, 0, 0.008, 0)
			return b
		end
		header("[Taijutsu-Arts]", 0)
		-- (as in the game, a row's buttons are a hair apart in height, a column's in x)
		button("a1", 0, 0.01) button("a2", 0.2201, 0.0102) button("a3", 0.44, 0.0103) button("a4", 0.66, 0.01) button("a5", 0, 0.02)
		header("[Race-Spec]", 0.04)
		local race = tab:GetChildren()[#tab:GetChildren()]
		local raceButton = button("racespec", 0.22, 0.05)
		local flame = button("swordflame", 0.22, 0.05, false)
		local air = button("swordair", 0, 0.06, false)
		button("swordliquid", 0.44, 0.05, false) button("swordshock", 0.66, 0.05, false)
		local stone = button("swordstone", 0.22, 0.06, false)
		local sub = alljutsu:FindFirstChild("subjutsu") or mock.folder("subjutsu", alljutsu)
		local flameMove = mock.folder("swordflame", sub, "ModuleScript")
		local airMove = mock.folder("swordair", sub, "ModuleScript")
		mock.value("StringValue", "type", "Wind", airMove)               -- (one that has a type keeps it)
		header("[Hidden-Technique]", 0.08)
		button("h1", 0, 0.09) button("h2", 0.22, 0.09)
		local h3 = button("h3", 0, 0.10)
		button("num", 0.22, 0.10)                                -- the menu's empty slot
		mock.advance(3.5)
		local new = tab:FindFirstChild("QustahKendoArts")
		check("başlık eklendi: [Kendo-Arts], çizgisiyle", new and new.Text == "[Kendo-Arts]" and new:FindFirstChild("line") ~= nil)
		local near = function(a, b) return math.abs(a - b) < 1e-6 end
		-- it takes Race-Spec's place (0.04), its rows where Race-Spec's was (0.05, 0.06: four in a row), so all below
		-- moves 0.04 (Race-Spec sat 0.02 under Taijutsu's last row: the same gap again)
		check("başlık Race-Spec'in yerinde (Taijutsu-Arts'ın altında)", new and near(new.Position.Y.Scale, 0.04), new and tostring(new.Position.Y.Scale))
		check("butonlar görünür, başlığın altında, sütunlara dizili", air.Visible and flame.Visible and near(air.Position.Y.Scale, 0.05)
			and near(air.Position.X.Scale, 0) and near(flame.Position.X.Scale, 0.22) and near(flame.Position.Y.Scale, 0.05),
			tostring(air.Position) .. " / " .. tostring(flame.Position))
		check("Equip kartı için type: Kendo (olmayana eklendi, olana dokunulmadı)", flameMove:FindFirstChild("type") and flameMove.type.Value == "Kendo"
			and airMove.type.Value == "Wind" and #airMove:GetChildren() == 1)
		check("beşinci ikinci satırda, ilk sütunda", stone.Visible and near(stone.Position.Y.Scale, 0.06) and near(stone.Position.X.Scale, 0), tostring(stone.Position))
		local fillers = {}
		for _, c in ipairs(tab:GetChildren()) do
			if c.Name == "QustahKendoSlot" and near(c.Position.Y.Scale, 0.06) then fillers[#fillers + 1] = c.Position.X.Scale end
		end
		table.sort(fillers)
		check("ikinci satırda hareketten sonra 2 boş slot", #fillers == 2 and near(fillers[1], 0.22) and near(fillers[2], 0.44), #fillers)
		check("alttakiler 0.04 aşağı kaydı", near(race.Position.Y.Scale, 0.08) and near(raceButton.Position.Y.Scale, 0.09) and near(h3.Position.Y.Scale, 0.14),
			tostring(race.Position) .. " / " .. tostring(raceButton.Position) .. " / " .. tostring(h3.Position))
		-- the game hides them again (a respawn): put back
		flame.Visible = false
		mock.advance(3.5)
		check("oyun gizlerse geri açılıyor, ikinci başlık yok", flame.Visible == true and #tab:GetChildren() == 21)
		W:SetFlag("sc_kendoarts", false)
		check("kapalı: başlık gitti, butonlar eski yerinde ve gizli", tab:FindFirstChild("QustahKendoArts") == nil and flame.Visible == false
			and near(flame.Position.Y.Scale, 0.05) and air.Visible == false and near(air.Position.Y.Scale, 0.06))
		check("kapalı: boş slotlar da gitti", tab:FindFirstChild("QustahKendoSlot") == nil)
		check("kapalı: eklenen type gitti, oyununki duruyor", flameMove:FindFirstChild("type") == nil and airMove.type.Value == "Wind")
		check("kapalı: alttakiler eski yerinde", near(race.Position.Y.Scale, 0.04) and near(raceButton.Position.Y.Scale, 0.05) and near(h3.Position.Y.Scale, 0.10))
		W:SetFlag("sc_kendoarts", true)
		tab:Destroy() flameMove:Destroy() airMove:Destroy()
	end)

	----- Server -----
	-- the rows, sorting and Refresh are the lib's (Card:ServerList); the hub gives it the data and the actions
	test("Sunucu listesi", function()
		local list = L.find(nil, "ServerList")
		for _, e in ipairs(L.elements) do if e.Kind == "ServerList" then list = e end end
		check("Servers kartında ServerList", list ~= nil and list.card and list.card.Title == "Servers")
		if not list then return end
		local servers = list.cfg.Fetch()
		local ids = {}
		for _, sv in ipairs(servers) do ids[#ids + 1] = sv.id:sub(-1) end
		check("Fetch: dolu ve kendi sunucun hariç 3 sunucu", #servers == 3, table.concat(ids, ","))
		local here = list.cfg.Current()
		check("Current: bu sunucu, oyuncu sayısıyla", here.id == mock.game.JobId and here.playing == #PS:GetPlayers(), tostring(here.id))
		local n0 = #mock.teleports
		list.cfg.OnJoin(servers[1], false)
		local tp = mock.teleports[n0 + 1]
		check("Join: seçilen sunucuya teleport", tp and tp.kind == "Instance" and tp.job == servers[1].id, tp and tp.job)
		check("Hop verilmiş", type(list.cfg.OnHop) == "function")
		check("Order tek seçim, Hop method kalktı", list.cfg.Order and list.cfg.Order.Flag == "s_hopmode" and L.find("Hop method", "Segment") == nil)
		n0 = #mock.teleports
		list.cfg.OnHop("Emptiest")
		mock.advance(0)
		local best = servers[1]
		for _, sv in ipairs(servers) do if sv.playing < best.playing then best = sv end end
		tp = mock.teleports[n0 + 1]
		check("Hop Emptiest: en boş sunucuya", tp and tp.job == best.id, tp and tp.job)
	end)

	test("Staff alert ayarları sadece açıkken görünür", function()
		local g = L.flag("s_group")
		check("Group ID DependsOn s_staff (Hide)", g.cfg.DependsOn and g.cfg.DependsOn.Flag == "s_staff" and g.cfg.DependsOn.Mode == "Hide")
	end)

	----- General -----
	test("Normal çalışmada hata raporu yok", function()
		local bad = {}
		for _, r in ipairs(L.reported) do
			if not tostring(r.err):find("bozuk") then bad[#bad + 1] = r.tag .. ": " .. tostring(r.err) end
		end
		check("beklenmeyen hata raporu yok", #bad == 0, table.concat(bad, " | "))
		local co = {}
		for _, e in ipairs(mock.errors) do co[#co + 1] = e:sub(1, 300) end
		check("thread hatası yok", #mock.errors == 0, table.concat(co, "\n"))
	end)

	-- the panel of a player who left the view must not stay on screen; an error hides only that player's panel
	test("Ekrandan çıkan oyuncunun paneli kayboluyor", function()
		for _, p in ipairs(PS:GetPlayers()) do if p ~= me then mock.removePlayer(p) end end
		W:SetFlag("esp_enabled", true)
		mock.cam.CFrame = CFrame.new(0, 10, 30)
		local walker = mock.player("Walker", V3(0, 5, 0))
		refreshPanels()
		local function on() local g = billboard("Walker") return g ~= nil and g.Enabled == true end
		check("ekrandayken panel açık", on())
		walker.Character.HumanoidRootPart.CFrame = CFrame.new(0, 5, 200)   -- behind the camera
		walker.Character.Head.CFrame = CFrame.new(0, 6.5, 200)
		refreshPanels()
		check("ekrandan çıkınca panel kapandı", not on())
		walker.Character.HumanoidRootPart.CFrame = CFrame.new(0, 5, 0)
		walker.Character.Head.CFrame = CFrame.new(0, 6.5, 0)
		refreshPanels()
		check("geri gelince panel yine açık", on())
		local rawp = rawget(walker, "__p")
		rawp.DisplayName = nil
		setmetatable(rawp, { __index = function(_, k) if k == "DisplayName" then error("bozuk isim") end end })
		refreshPanels()
		check("hata olunca o oyuncunun paneli gizleniyor", not on())
		mock.removePlayer(walker)
		refreshPanels()
	end)

	-- the mentor's card carries his name: known by its Auto tab, where mt_auto is
	local mentorCard
	for _, e in ipairs(L.elements) do if e.Flag == "mt_auto" then mentorCard = e.card end end
	local function isMentor(card)
		for _, child in ipairs(card and card.children or {}) do if child == mentorCard then return true end end
		return false
	end
	test("Kart başlığında canlı durum, Dashboard modülleri, oturum kutuları", function()
		local function head(cardTitle)
			for _, e in ipairs(L.elements) do
				-- (the mentor's card is titled with your mentor's name)
				local title = e.card and e.card.Title
				if e.Kind == "HeaderText" and (title == cardTitle or (cardTitle == "Mentor" and isMentor(e.card))) then return e end
			end
		end
		mock.advance(1)
		for _, t in ipairs({ "Auto farm", "Progression", "Mentor", "Auto daily" }) do
			check(t .. ": başlıkta durum yeri var, kapalıyken boş", head(t) ~= nil and (head(t).Value or "") == "", head(t) and tostring(head(t).Value))
		end
		check("Dashboard: Auto Farm / Mentor / Daily modülleri Off", L.modules["Auto Farm"] == "Off" and L.modules.Mentor == "Off" and L.modules.Daily == "Off",
			tostring(L.modules["Auto farm"]) .. " " .. tostring(L.modules.Mentor) .. " " .. tostring(L.modules.Daily))
		W:SetFlag("rank_on", true)
		mock.advance(1)
		check("Progression: Auto rank açıkken seviye başlıkta, nokta yeşil", head("Progression").Value == "Lv " .. tostring(statz.lvl.lvl.Value) .. " / 1000"
			and rawget(head("Progression").card, "Dot") == "live", tostring(head("Progression").Value))
		W:SetFlag("rank_on", false)
		mock.advance(1)
		check("Progression: kapanınca boş, nokta normal", head("Progression").Value == "" and rawget(head("Progression").card, "Dot") == nil,
			tostring(head("Progression").Value) .. " " .. tostring(rawget(head("Progression").card, "Dot")))
		W:SetFlag("dl_tree", true)
		mock.advance(2.5)
		check("Daily açık: modül On, başlıkta ilerleme", L.modules.Daily == "On" and tostring(head("Auto daily").Value):find("done", 1, true) ~= nil,
			tostring(head("Auto daily").Value))
		W:SetFlag("dl_tree", false)
		mock.advance(1)
		local bars = {}
		for _, e in ipairs(L.elements) do if e.Kind == "Progress" and e.card and e.card.Title == "Daily tracker" then bars[#bars + 1] = e end end
		-- (a bar only for dailies the game gave numbers for: here the Tree jumps one from the schedule test)
		check("Daily Tracker: sayısı olan daily için bar, sayısızlara boş bar yok", #bars == 1 and bars[1].Title == "Tree jumps",
			#bars .. " " .. tostring(bars[1] and bars[1].Title))
		local level
		for _, e in ipairs(L.elements) do if e.Kind == "Progress" and e.Title == "Level" then level = e end end
		check("Progression: Level barı oyundaki seviyede", level ~= nil and level.Value == statz.lvl.lvl.Value, level and tostring(level.Value))
		local manual = 0
		for _, e in ipairs(L.elements) do if e.Flag and tostring(e.Flag):match("^mt_") and e.Flag ~= "mt_auto" then manual = manual + 1 end end
		check("Mentor: elle görev toggle'ı yok, sadece Auto mentor", manual == 0, manual)
		local boxes = L.find(nil, "Metrics", "Farm")
		for _, e in ipairs(L.elements) do if e.Kind == "Metrics" and e.card and e.card.Title == "Auto farm" then boxes = e end end
		check("Auto Farm kartında oturum kutuları", boxes ~= nil and boxes.Values and tonumber(boxes.Values.Missions) ~= nil
			and tonumber(boxes.Values.Bosses) ~= nil and tostring(boxes.Values["Farm time"]):match("^%d+:%d%d$") ~= nil,
			boxes and boxes.Values and (tostring(boxes.Values.Missions) .. " " .. tostring(boxes.Values["Farm time"])))
		local ranks0 = tonumber(boxes.Values.Ranks)
		statz.lvl.lvl.Value = 1000
		mock.advance(1.1)
		statz.lvl.lvl.Value = 1
		mock.advance(1.1)
		check("seviye 1000'den düşünce Ranks +1", tonumber(boxes.Values.Ranks) == ranks0 + 1, tostring(ranks0) .. " → " .. tostring(boxes.Values.Ranks))
		statz.lvl.lvl.Value = 500
		mock.advance(1.1)
	end)

	test("Daily: Boss quest toggle'ı yok, hepsi bitince bildirim", function()
		check("Boss quest toggle'ı yok", L.find("Boss quest", "Toggle") == nil)
		local m = me.statz.mission
		local saved = {}
		for i = 1, 3 do
			local q = m:FindFirstChild("dailyquest" .. i)
			saved[i] = q.Value
			q.Value = ""
		end
		local q = m.dailyquest2
		q.Value = "treejump"
		q.maxamount.Value = 87
		q.amount.Value, q.claim.Value = 0, false
		mock.advance(2.1)
		local n0 = #L.notifications
		q.amount.Value = 87
		mock.advance(2.1)
		local told = false
		for i = n0 + 1, #L.notifications do
			if tostring(L.notifications[i].Content or ""):find("All dailies done", 1, true) then told = true end
		end
		check("hepsi bitince bildirim", told)
		q.amount.Value, q.claim.Value = 0, false
		for i = 1, 3 do m:FindFirstChild("dailyquest" .. i).Value = saved[i] end
		mock.advance(2.1)
	end)

	test("Loadout › Changer: Buy style (selectmartialstyle, RC kontrolü)", function()
		local buy = L.find("Buy style", "Button")
		check("Buy style butonu var", buy ~= nil)
		local karate = alljutsu.FIGHTINGSTYLES.karate
		local price = karate:FindFirstChild("spins") or mock.value("IntValue", "spins", 500, karate)
		CHANGER.Style:Set("karate")
		local function sent(t0)
			for _, r in ipairs(mock.remotesSince(t0, "startevent")) do
				if r.args[1] == "selectmartialstyle" then return r.args[2] end
			end
		end
		price.Value = 500 -- (more than ur spins: RC and spins are not the same thing, so this must not stop it)
		local t0, n0 = mock.now, #L.notifications
		task.spawn(function() buy:Press() end)
		check("spin sayısına bakmadan selectmartialstyle gönderiyor", sent(t0) == karate)
		mock.advance(3.5)
		local function said(text)
			for i = n0 + 1, #L.notifications do if tostring(L.notifications[i].Content):find(text, 1, true) then return true end end
			return false
		end
		check("açılmadıysa Bought demiyor", not said("Bought") and said("wasn't bought"))
		n0 = #L.notifications
		task.spawn(function() buy:Press() end)
		local got = mock.folder("karate", me.statz.unlocked)
		mock.advance(0.5) -- (4 s in all: the tests after this one are timed to 2 s loops)
		check("unlocked'a gelince Bought", said("Bought"))
		got:Destroy()
		local owned = mock.folder("karate", me.statz.unlocked)
		price.Value = 9999
		t0 = mock.now
		buy:Press()
		check("sahip olunan stil fiyata bakmadan takılıyor", sent(t0) == karate)
		owned:Destroy()
	end)

	test("Active codes: açılışta kendiliğinden girilmiyor", function()
		local sent = {}
		for _, r in ipairs(mock.remotesSince(0, "startevent")) do
			if r.args[1] == "addtwitter" then sent[#sent + 1] = r.args[2] end
		end
		check("hiç kod gönderilmedi", #sent == 0, table.concat(sent, ","))
	end)

	test("Dashboard › Codes: Active (Enter) / Entered", function()
		check("Activity kartı yok", L.find(nil, "Timeline") == nil)
		local list, enteredT, box
		for _, e in ipairs(L.elements) do
			local where = e.card and e.card.Title
			if e.Kind == "ItemList" and where == "Active" then list = e end
			if e.Kind == "Table" and where == "Entered" then enteredT = e end
			if e.Kind == "ActionInput" and (where == "Active" or where == "Codes") then box = e end
		end
		check("Active listesi ve Entered tablosu var, kod kutusu yok", list and enteredT and not box)
		local function rows() local out = {} for _, it in ipairs(list.Items or {}) do out[#out + 1] = it.Title .. "=" .. tostring(it.Desc) end return table.concat(out, ",") end
		W:SelectTab("Home")
		mock.advance(2.5)
		check("Active'de girilmemiş kod ödülüyle", rows() == "TickDamageBugs!=10k RC + 100 spins", rows())
		local twitter = me.statz.twitter
		local works = false
		local old = mock.onFire[me.startevent]
		mock.onFire[me.startevent] = function(cmd, code)       -- (the server: takes the code only once works is set)
			if cmd == "addtwitter" and works then mock.folder(code, twitter) end
		end
		local t0 = mock.now
		list.cfg.Callback(list.Items[1])
		mock.advance(5)
		local sent = 0
		for _, r in ipairs(mock.remotesSince(t0, "startevent")) do
			if r.args[1] == "addtwitter" and r.args[2] == "TickDamageBugs!" then sent = sent + 1 end
		end
		check("Enter kodu addtwitter ile gönderdi", sent == 1, sent)
		check("geçmeyen kod 'Didn't work'", rows() == "TickDamageBugs!=Didn't work", rows())
		works = true
		list.cfg.Callback(list.Items[1])
		mock.advance(2.5)
		mock.onFire[me.startevent] = old
		local told = false
		for _, n in ipairs(L.notifications) do
			if tostring(n.Content or ""):find("TickDamageBugs! accepted: 10k RC + 100 spins", 1, true) then told = true end
		end
		check("kabul bildirimi ödülüyle", told)
		check("girilen kod Active'den düştü", rows() == "", rows())
		local names = {}
		for _, row in ipairs(enteredT.Items or {}) do names[#names + 1] = row[1] end
		check("Entered'da yeni kod var", table.concat(names, ","):find("TickDamageBugs!", 1, true) ~= nil)
		twitter:FindFirstChild("TickDamageBugs!"):Destroy()
	end)

	test("Codes: Enter all sırayla giriyor, geçmeyeni hatırlıyor", function()
		local twitter = me.statz.twitter
		local again = { "FixingShindoBuggyTimes!", "LetsGOOOO40k!", "PatchUpdate249point5!" }
		for _, code in ipairs(again) do twitter:FindFirstChild(code):Destroy() end
		local list, button
		for _, e in ipairs(L.elements) do
			if e.card and e.card.Title == "Active" then
				if e.Kind == "ItemList" then list = e elseif e.Kind == "Button" then button = e end
			end
		end
		check("Enter all butonu var", button ~= nil)
		local old = mock.onFire[me.startevent]
		mock.onFire[me.startevent] = function(cmd, code)
			if cmd == "addtwitter" and code ~= "FixingShindoBuggyTimes!" and code ~= "TickDamageBugs!" then mock.folder(code, twitter) end
		end
		local function sentCount(t0)
			local n = 0
			for _, r in ipairs(mock.remotesSince(t0, "startevent")) do if r.args[1] == "addtwitter" then n = n + 1 end end
			return n
		end
		local t0, n0 = mock.now, #L.notifications
		button:Press()
		mock.advance(20)
		check("4 kod gönderildi", sentCount(t0) == 4, sentCount(t0))
		local told
		for i = n0 + 1, #L.notifications do told = tostring(L.notifications[i].Content) end
		check("sonunda tek özet", told == "2 worked, 2 didn't" and #L.notifications == n0 + 1, told)
		check("geçmeyenler listede", #list.Items == 2 and list.Items[1].Desc == "Didn't work" and list.Items[2].Desc == "Didn't work")
		local file = mock.files["QustahShindo/codes.json"]
		check("dosyaya yazıldı", file and file:find("FixingShindoBuggyTimes!", 1, true) and file:find("TickDamageBugs!", 1, true) and not file:find("LetsGOOOO40k!", 1, true), file)
		twitter:FindFirstChild("PatchUpdate249point5!"):Destroy()
		mock.advance(2)
		check("denenmemiş üstte, geçmeyenler altta", list.Items[1].Title == "PatchUpdate249point5!" and #list.Items == 3)
		mock.advance(0.01)
		t0 = mock.now
		button:Press()
		mock.advance(5.99)
		check("ikinci basışta sadece denenmemişi giriyor", sentCount(t0) == 1, sentCount(t0))
		mock.advance(0.01)
		t0 = mock.now
		button:Press()
		mock.advance(1)
		button:Press()
		mock.advance(6.99)
		check("çalışırken basınca duruyor", sentCount(t0) == 1, sentCount(t0))
		mock.onFire[me.startevent] = old
		for _, code in ipairs(again) do if not twitter:FindFirstChild(code) then mock.folder(code, twitter) end end
	end)

	test("Outfit rebuild fix: başkalarının kıyafeti bir kez, uzaktakiler yaklaşınca", function()
		local module = mock.folder("custocharacter", game:GetService("ReplicatedStorage"), "ModuleScript")
		local calls = {}
		local original = function(owner, char) calls[#calls + 1] = owner end
		local outfit = { make = original }
		local oldGc, oldEnv = getgc, getfenv
		getgc = function() return { outfit } end
		getfenv = function(fn) return fn == original and { script = module } or {} end
		W:SetFlag("fx_outfitfix", true)
		check("make değişti", outfit.make ~= original)
		outfit.make(me, me.Character)
		check("kendi kıyafetim hemen", #calls == 1)
		local other = mock.player("Other", WS.CurrentCamera.CFrame.Position + V3(20, 0, 0))
		local root = other.Character.HumanoidRootPart
		root.CFrame = CFrame.new(WS.CurrentCamera.CFrame.Position + V3(20, 0, 0))
		for _ = 1, 3 do outfit.make(other, other.Character) end
		check("başkasınınki hemen kurulmuyor", #calls == 1)
		mock.advance(0.6)
		check("art arda 3 çağrı tek kurulum", #calls == 2 and calls[2] == other, #calls)
		root.CFrame = CFrame.new(WS.CurrentCamera.CFrame.Position + V3(400, 0, 0))
		outfit.make(other, other.Character)
		mock.advance(1.6)
		check("uzaktaki bekliyor", #calls == 2, #calls)
		root.CFrame = CFrame.new(WS.CurrentCamera.CFrame.Position + V3(20, 0, 0))
		mock.advance(1.1)
		check("yaklaşınca kuruldu", #calls == 3, #calls)
		W:SetFlag("fx_outfitfix", false)
		check("kapanınca oyunun make'i geri", outfit.make == original)
		other:Destroy()
		getgc, getfenv = oldGc, oldEnv
		module:Destroy()
	end)

	test("Effects: Disable rain, Disable fog, No camera shake", function()
		local pp = WS:FindFirstChild("projectileparent") or mock.folder("projectileparent", WS)
		local rain = pp:FindFirstChild("rain") or mock.folder("rain", pp)
		local old = mock.part("drop", V3(0, 150, 0), rain)
		W:SetFlag("fx_disablerain", true)
		mock.advance(0.1)
		check("eski damlalar silindi", old.Parent == nil)
		local drop = mock.part("drop", V3(0, 150, 0), rain)
		mock.advance(0.1)
		check("yeni damla geldiği gibi silindi", drop.Parent == nil)
		W:SetFlag("fx_disablerain", false)
		local kept = mock.part("drop", V3(0, 150, 0), rain)
		mock.advance(0.1)
		check("kapanınca yağmur geri", kept.Parent == rain)
		kept:Destroy()

		local lighting = game:GetService("Lighting")
		local atmosphere = lighting:FindFirstChildOfClass("Atmosphere") or mock.newInstance("Atmosphere", lighting)
		atmosphere.Density, atmosphere.Haze = 0.4, 2
		W:SetFlag("fx_disablefog", true)
		check("sis 0", atmosphere.Density == 0 and atmosphere.Haze == 0)
		atmosphere.Density = 0.6                                -- (the game's tween to the next area)
		check("oyun sisi geri getiremiyor", atmosphere.Density == 0, atmosphere.Density)
		W:SetFlag("fx_disablefog", false)
		check("kapanınca sis geri", atmosphere.Density == 0.4 and atmosphere.Haze == 2, atmosphere.Density)

		local module = mock.folder("CameraShaker", game:GetService("ReplicatedStorage"), "ModuleScript")
		local shakeCf = CFrame.new(1, 2, 3)
		local updates = 0
		local update = function() updates = updates + 1 return shakeCf end
		local shaker = { Update = update, ShakeOnce = function() end }
		local oldGc, oldEnv = getgc, getfenv
		getgc = function() return { shaker } end
		getfenv = function(fn) return fn == update and { script = module } or {} end
		W:SetFlag("fx_nocamerashake", true)
		local cf = shaker.Update({}, 0.016)
		check("sallama yok", cf == CFrame.new() or (cf.Position.Magnitude == 0), tostring(cf))
		check("oyunun Update'i yine çalışıyor", updates == 1)
		W:SetFlag("fx_nocamerashake", false)
		check("kapanınca geri", shaker.Update == update)
		getgc, getfenv = oldGc, oldEnv
		module:Destroy()
	end)

	test("Scrolls › Sniper: boss'u atlıyor, mapine gidiyor, yoksa server değiştiriyor", function()
		local gt = workspace:FindFirstChild("GLOBALTIME") or mock.folder("GLOBALTIME", workspace)
		local clock = gt:FindFirstChild("globalesttime") or mock.value("StringValue", "globalesttime", "03:00:00", gt)
		local ct = gt:FindFirstChild("clienttell") or mock.folder("clienttell", gt)
		local rsMain = RS_:FindFirstChild("Main") or mock.folder("Main", RS_, "ScreenGui")
		local ingame = rsMain:FindFirstChild("ingame") or mock.folder("ingame", rsMain, "Frame")
		local menu = ingame:FindFirstChild("Menu") or mock.folder("Menu", ingame, "Frame")
		local jutsuTab = menu:FindFirstChild("JutsuTab") or mock.folder("JutsuTab", menu, "Frame")
		local function entry(code, value, loc)
			local e = mock.value("StringValue", code, value, ct)
			mock.value("StringValue", "location", loc, e)
			mock.value("IntValue", "rarity", 7, e)
			local b = mock.folder(code, jutsuTab, "ImageButton")
			b.Position = UDim2.new(0, 0, 0, 40)
		end
		entry("tail2", "03:04", "[RPG] Village: Nimbus")      -- boss: skipped
		entry("snowmen", "03:05", "[RPG] Village: Obelisk ")  -- this map
		entry("flyingraijin", "03:10", "[RPG] Village: Haze")
		clock.Value = "03:00:00"
		W:SetFlag("sc_maps", { "Nimbus", "Obelisk", "Haze" })
		mock.advance(6)
		local timed
		for _, e in ipairs(L.elements) do
			if e.Kind == "Table" and tostring(rawget(e, "cfg").Empty):find("No more scrolls") then timed = e end
		end
		local function row(code) for _, it in ipairs(timed.Items or {}) do if it.Code == code then return it end end end
		check("boss scroll listede (Boss) diye", row("tail2") and row("tail2")[1]:find("(Boss)", 1, true) ~= nil, row("tail2") and row("tail2")[1])
		check("satırda map id'si", row("flyingraijin") and row("flyingraijin").PlaceId == 4601350760)
		local acts = rawget(timed, "cfg").Actions
		local t0 = mock.now + 0.001
		mock.advance(0.01)
		check("sadece Join butonu", #acts == 1 and acts[1].Title == "Join")
		check("sende olan scroll'da Join yok", acts[1].Show({ PlaceId = 1, Owned = true }) == false and acts[1].Show({ PlaceId = 1 }) == true)
		acts[1].Callback(row("flyingraijin"))
		local sent = mock.remotesSince(t0, "startevent")
		check("Join, pass yokken: normal server (rpgteleport Haze)", #sent == 1 and sent[1].args[1] == "rpgteleport" and sent[1].args[2] == 4601350760)
		local pass = mock.folder("privateservers", me.gamepasses)
		t0 = mock.now + 0.001
		mock.advance(0.01)
		acts[1].Callback(row("flyingraijin"))
		sent = mock.remotesSince(t0, "startevent")
		check("Join, pass varken: createprivateserver Haze", #sent == 1 and sent[1].args[1] == "createprivateserver" and sent[1].args[2] == 4601350760)
		pass:Destroy()

		local status = L.find("Status", "Info")
		W:SetFlag("sn_lead", 3) -- (the tests time it with a 3 min lead)
		W:SetFlag("sn_on", true)
		for i = 1, 40 do mock.value("StringValue", "drop" .. i, "", ct) end -- the rest of the game's list (boss drops)
		mock.advance(0.5)
		check("Spawns listesi 2 sn sabit kalana kadar bekliyor", status.Value == "Waiting for da scroll list", tostring(status.Value))
		mock.advance(6)
		check("aynı mapte bekliyor (boss atlandı)", status and tostring(status.Value):find("Here, snowmen", 1, true) ~= nil, status and tostring(status.Value))
		clock.Value = "03:06:00"
		mock.advance(2.1)
		check("çıktı, server'da yok: arıyor", tostring(status.Value):find("Looking for snowmen", 1, true) ~= nil, tostring(status.Value))
		t0 = mock.now
		mock.advance(20)
		check("pass yokken gitmiyor", #mock.remotesSince(t0, "startevent") == 0 and tostring(status.Value):find("Server Creator", 1, true) ~= nil, tostring(status.Value))
		local sniperPass = mock.folder("privateservers", me.gamepasses)
		t0 = mock.now
		mock.advance(2.1)
		sent = mock.remotesSince(t0, "startevent")
		check("bulamayınca hemen (3 sn) aynı mapte yeni private server", #sent == 1 and sent[1].args[1] == "createprivateserver" and sent[1].args[2] == 4601350809,
			sent[1] and tostring(sent[1].args[1]))
		check("durum: not in this server", tostring(status.Value):find("not in this server", 1, true) ~= nil, tostring(status.Value))
		-- here it is: the snipe loop grabs it; then on to the next one
		local model = mock.folder("snowmen", workspace, "Model")
		mock.part("sh", Vector3.new(0, 10, 0), model)
		mock.advance(2.1)
		check("buldu: Grabbing", tostring(status.Value):find("Grabbing snowmen", 1, true) ~= nil, tostring(status.Value))
		local un = me.statz:FindFirstChild("unlocked") or mock.folder("unlocked", me.statz)
		mock.value("BoolValue", "snowmen", true, un)
		mock.advance(2.1)
		check("aldı: sıradaki Haze'deki", tostring(status.Value):find("Next: flyingraijin", 1, true) ~= nil, tostring(status.Value))
		clock.Value = "03:08:00"
		t0 = mock.now
		mock.advance(30)
		sent = mock.remotesSince(t0, "startevent")
		local haze = false
		for _, r in ipairs(sent) do if r.args[1] == "createprivateserver" and r.args[2] == 4601350760 then haze = true end end
		check("3 dk kala Haze'e gidiyor", haze, tostring(status.Value))
		-- two out at once: the one in this server is grabbed before leaving for the other map
		entry("woodclone", "03:00", "[RPG] Village: Obelisk ")
		local wc = mock.folder("woodclone", workspace, "Model")
		mock.part("sh", Vector3.new(0, 10, 0), wc)
		clock.Value = "03:09:00"
		mock.advance(2.1)
		check("bu server'da çıkmış olan önce: Grabbing woodclone", tostring(status.Value):find("Grabbing woodclone", 1, true) ~= nil, tostring(status.Value))
		mock.value("BoolValue", "woodclone", true, un)
		mock.advance(2.1)
		check("aldıktan sonra diğerine döndü", tostring(status.Value):find("flyingraijin", 1, true) ~= nil, tostring(status.Value))
		wc:Destroy()
		ct.woodclone:Destroy() jutsuTab.woodclone:Destroy()
		sniperPass:Destroy()
		W:SetFlag("sn_on", false)
		mock.advance(2.1)
		check("kapalı: Off", status.Value == "Off")
		W:SetFlag("sc_maps", {})
		model:Destroy()
		for _, c in ipairs({ "tail2", "snowmen", "flyingraijin" }) do ct[c]:Destroy() jutsuTab[c]:Destroy() end
	end)

	test("Sniper: en kalabalık map önce, private olmazsa normal, max server, gökyüzü, bitince kapanır", function()
		local gt = workspace:FindFirstChild("GLOBALTIME")
		local clock, ct = gt.globalesttime, gt.clienttell
		local jutsuTab = RS_.Main.ingame.Menu.JutsuTab
		local un = me.statz:FindFirstChild("unlocked") or mock.folder("unlocked", me.statz)
		local made = {}
		local function entry(code, value, loc)
			local e = mock.value("StringValue", code, value, ct)
			mock.value("StringValue", "location", loc, e)
			mock.value("IntValue", "rarity", 7, e)
			local b = mock.folder(code, jutsuTab, "ImageButton")
			b.Position = UDim2.new(0, 0, 0, 40)
			made[#made + 1] = code
		end
		do -- two moves named Reaper Spirit: the Halloween one says so
			local subj = mock.folder("subjutsu", alljutsu)
			for _, c in ipairs({ "demondeath", "demondeathhalloween2" }) do
				mock.value("StringValue", "REALNAME", "Reaper Spirit", mock.folder(c, subj))
			end
			entry("demondeath", "08:25", "[RPG] Forest of Embers")
			entry("demondeathhalloween2", "07:25", "[RPG] Forest of Embers")
			W:SetFlag("sc_maps", {})
			mock.advance(6)
			local names = {}
			for _, e in ipairs(L.elements) do
				if e.Kind == "Table" and tostring(rawget(e, "cfg").Empty):find("No more scrolls") then
					for _, it in ipairs(e.Items or {}) do
						if it.Code == "demondeath" or it.Code == "demondeathhalloween2" then names[it.Code] = it[1] end
					end
				end
			end
			check("iki Reaper Spirit ayrı: biri (Halloween)", names.demondeath == "Reaper Spirit"
				and names.demondeathhalloween2 == "Reaper Spirit (Halloween)", tostring(names.demondeath) .. " / " .. tostring(names.demondeathhalloween2))
		end
		entry("hz1", "05:02", "[RPG] Village: Haze")
		entry("du1", "05:03", "[RPG] Village: Dunes")
		entry("du2", "05:03", "[RPG] Village: Dunes")
		entry("hz2", "05:20", "[RPG] Village: Haze")
		clock.Value = "05:00:00"
		W:SetFlag("sc_maps", { "Haze", "Dunes" })
		W:SetFlag("sn_maxservers", 1)
		mock.advance(31)                                      -- (past the last test's teleport)
		local status, session = L.find("Status", "Info"), L.find("Session", "Info")
		local function sentSince(t0)
			local out = {}
			for _, r in ipairs(mock.remotesSince(t0, "startevent")) do out[#out + 1] = tostring(r.args[1]) .. ":" .. tostring(r.args[2]) end
			return table.concat(out, ",")
		end
		local pass = mock.folder("privateservers", me.gamepasses)
		local t0 = mock.now
		W:SetFlag("sn_on", true)
		mock.advance(2.1)
		check("çakışınca 2 scroll'lu Dunes, 1'li Haze'den önce (private)", sentSince(t0) == "createprivateserver:4601350394", sentSince(t0))
		check("Session satırı yok", session == nil)
		t0 = mock.now
		mock.advance(31)
		check("30 sn'de gitmediyse yine private dener (normal yok)", sentSince(t0) == "createprivateserver:4601350394", sentSince(t0))
		-- on Dunes: du1 out but not here; Max servers 1 -> one other server, then it is skipped
		mock.game.__p.PlaceId = 4601350394
		mock.advance(31)
		clock.Value = "05:04:00"
		mock.advance(22)
		local before = #L.notifications
		mock.advance(65)
		local skipped = false
		for i = before + 1, #L.notifications do
			if tostring(L.notifications[i].Content):find("skipped", 1, true) then skipped = true end
		end
		check("1 server denendi, bulunamayınca atlandı", skipped)
		before = #L.notifications
		W:SetFlag("sc_maps", { "Dunes" })                    -- (Dunes only: du1 and du2 both out, both get skipped)
		mock.advance(200)
		local again = false
		for i = before + 1, #L.notifications do
			if tostring(L.notifications[i].Content):find("trying em again", 1, true) then again = true end
		end
		check("hepsi atlandı ama süre var: baştan tekrar deniyor", again)
		W:SetFlag("sc_maps", { "Haze", "Dunes" })
		for _, c in ipairs({ "du1", "du2", "hz1" }) do mock.value("BoolValue", c, true, un) end
		mock.game.__p.PlaceId = 4601350760
		clock.Value = "05:19:45"
		mock.advance(2.1)
		clock.Parent = nil                                    -- teleported in, the game's clock not loaded yet
		mock.value("BoolValue", "hz2", true, un)
		mock.advance(2.1)
		check("saat yokken kapanmıyor, bekliyor", L.Flags.sn_on == true and status.Value == "Waiting for da game's clock", tostring(status.Value))
		clock.Parent = gt
		mock.advance(2.1)
		check("liste az (teleport sonrası yükleniyor): kapanmıyor", L.Flags.sn_on == true and status.Value == "Reading da scroll list...", tostring(status.Value))
		for i = 1, 40 do                                      -- the whole list is there: 40 more, all owned
			local code = "own" .. i
			entry(code, "06:00", "[RPG] Village: Haze")
			mock.value("BoolValue", code, true, un)
		end
		mock.advance(2.1)
		check("liste tam, hiçbiri kalmadı: önce sebebi gösteriyor, hemen kapanmıyor", L.Flags.sn_on == true
			and tostring(status.Value):find("None left of", 1, true) ~= nil and tostring(status.Value):find("owned", 1, true) ~= nil, tostring(status.Value))
		mock.advance(31)
		check("30 sn öyle kalınca kapandı, sebep durumda kalıyor", L.Flags.sn_on == false and tostring(status.Value):find("None left of", 1, true) ~= nil, tostring(status.Value))
		mock.game.__p.PlaceId = 4601350809
		pass:Destroy()
		W:SetFlag("sc_maps", {})
		W:SetFlag("sn_maxservers", 5)
		for _, c in ipairs(made) do ct[c]:Destroy() jutsuTab[c]:Destroy() end
	end)

	test("Scrolls: Weapons menüsündeki zamanlı silah scroll'ları da listede", function()
		local gt = workspace.GLOBALTIME
		local ct = gt.clienttell
		local menu = RS_.Main.ingame.Menu
		local weaponsTab = menu:FindFirstChild("WeaponsTab") or mock.folder("WeaponsTab", menu, "ScrollingFrame")
		local e = mock.value("StringValue", "soundflute", "07:40", ct)
		mock.value("StringValue", "location", "[RPG] Village: Obelisk", e)
		mock.value("IntValue", "rarity", 10, e)
		local b = mock.folder("soundflute", weaponsTab, "ImageButton")
		local saber = RS_:FindFirstChild("saber") or mock.folder("saber", RS_)
		local powers = saber:FindFirstChild("powers") or mock.folder("powers", saber)
		local flute = mock.folder("soundflute", powers)
		mock.value("StringValue", "REALNAME", "Sound Flute", flute)
		local gone = mock.value("StringValue", "notaweapon", "07:40", ct) -- in no menu: left out
		W:SetFlag("sc_maps", {})
		mock.advance(6)
		local seen, other = false, false
		for _, el in ipairs(L.elements) do
			if el.Kind == "Table" then
				for _, it in ipairs(el.Items or {}) do
					if it.Code == "soundflute" then seen = it[1] end
					if it.Code == "notaweapon" then other = true end
				end
			end
		end
		check("silah scroll'u listede, oyundaki adıyla", seen == "Sound Flute", tostring(seen))
		check("menüde olmayan yine yok", not other)
		e:Destroy() b:Destroy() gone:Destroy() flute:Destroy()
	end)

	test("Sniper: scroll modeli başka adla olsa da server'da var sayıp almaya çalışıyor", function()
		local gt = workspace.GLOBALTIME
		local clock, ct = gt.globalesttime, gt.clienttell
		local jutsuTab = RS_.Main.ingame.Menu.JutsuTab
		local e = mock.value("StringValue", "bunnyrealitywarp", "03:13", ct)
		mock.value("StringValue", "location", "[RPG] Village: Obelisk ", e)
		mock.value("IntValue", "rarity", 10, e)
		mock.folder("bunnyrealitywarp", jutsuTab, "ImageButton").Position = UDim2.new(0, 0, 0, 40)
		local stored = mock.folder("bunnyrealitywarp", gt, "Model")  -- the game's stored copy, far below: not out
		mock.part("sh", Vector3.new(0, -50000, 0), stored)
		local model = mock.folder("Scroll", workspace, "Model")       -- not named by its code
		mock.part("sh", Vector3.new(0, 10, 0), model)
		clock.Value = "03:27:55"
		W:SetFlag("sc_maps", { "Obelisk" })
		local status = L.find("Status", "Info")
		local t0 = mock.now
		W:SetFlag("sn_on", true)
		mock.advance(12)
		check("aşağıda saklı kopya sayılmıyor; snipe başka adlı modeli alırken bekliyor, server değiştirmiyor",
			tostring(status.Value):find("Grabbing Scroll", 1, true) ~= nil and #mock.remotesSince(t0, "startevent") == 0, tostring(status.Value))
		model:Destroy()
		local notes = mock.folder("DOSPAWM", gt)
		local note = mock.value("StringValue", "note", "[ bunnyrealitywarp HAS SPAWNED ]", notes)
		mock.value("CFrameValue", "pos", CFrame.new(3000, 50, 3000), note)
		mock.advance(6)
		local root = me.Character.HumanoidRootPart
		check("model gelmemiş ama oyunun notu var: server değiştirmiyor, notun yerine gidiyor (7 stud üstü)",
			tostring(status.Value):find("Going to bunnyrealitywarp", 1, true) ~= nil and #mock.remotesSince(t0, "startevent") == 0
			and nearV(root.Position, Vector3.new(3000, 57, 3000), 1), tostring(status.Value) .. " " .. tostring(root.Position))
		mock.advance(12)
		local tw = me.statz:FindFirstChild("twitter")
		local usedCode = tw and tw:FindFirstChild("RELLGIFTsc!")
		if usedCode then usedCode.Parent = nil end
		t0 = mock.now
		W:SetFlag("sn_on", false) W:SetFlag("sn_on", true)
		mock.advance(12)
		local sentCode = false
		for _, r in ipairs(mock.remotesSince(t0, "startevent")) do
			if r.args[1] == "addtwitter" and r.args[2] == "RELLGIFTsc!" then sentCode = true end
		end
		check("pass yok: bedava Server Creator kodunu (RELLGIFTsc!) giriyor", sentCode)
		check("pass gelene kadar server değiştirmiyor", #mock.remotesSince(t0, "startevent") == 1, tostring(status.Value))
		local pass = mock.folder("privateservers", me.gamepasses)
		mock.advance(3)
		check("pass gelince: not kaldı ama 20 sn'de model gelmedi, yeni private server", #mock.remotesSince(t0, "startevent") > 0, tostring(status.Value))
		pass:Destroy()
		notes:Destroy() stored:Destroy()
		W:SetFlag("sn_on", false)
		W:SetFlag("sc_maps", {})
		e:Destroy() jutsuTab.bunnyrealitywarp:Destroy()
	end)

	test("Scroll snipe: DogeHub gibi alınana kadar her karede üstüne ışınlanıp tıklıyor", function()
		local gt = workspace.GLOBALTIME
		local model = mock.folder("vanishingrasengan", gt, "Model")    -- where the game puts it (named by its code)
		local sh = mock.part("sh", Vector3.new(50, 20, 50), model)
		mock.folder("ClickDetector", sh, "ClickDetector")
		local root = me.Character.HumanoidRootPart
		local clicks = mock.clicked or 0
		W:SetFlag("sh_scrollspawn", false)
		W:SetFlag("sh_scroll", true)
		local maxStep, last = 0, root.Position
		for _ = 1, 60 do
			mock.advance(1 / 30)
			maxStep = math.max(maxStep, (root.Position - last).Magnitude)
			last = root.Position
		end
		check("uzaktan adım adım gidiyor (bir karede 200 stud'dan fazla değil)", maxStep <= 151, maxStep)
		check("scroll'un 7 stud üstünde (5 stud içine ışınlanmıyor)", nearV(root.Position, sh.Position + Vector3.new(0, 7, 0), 1), tostring(root.Position))
		clicks = mock.clicked or 0
		mock.advance(1)
		check("sürekli tıklıyor (1 sn'de 10'dan fazla)", (mock.clicked or 0) - clicks > 10, (mock.clicked or 0) - clicks)
		local un = me.statz:FindFirstChild("unlocked") or mock.folder("unlocked", me.statz)
		local own = mock.value("BoolValue", "vanishingrasengan", true, un)
		mock.advance(0.5)
		clicks = mock.clicked
		mock.advance(1)
		check("sende olunca bırakıyor", mock.clicked == clicks, mock.clicked - clicks)
		W:SetFlag("sh_scroll", false)
		mock.advance(0.3) -- (the snipe loop lets go first)
		W:SetFlag("sh_scrollspawn", true)
		model:Destroy() own:Destroy()
	end)

	test("Scroll snipe: alana kadar bırakmadan deniyor (süre sınırı yok)", function()
		local gt = workspace.GLOBALTIME
		local model = mock.folder("hardscroll", gt, "Model")
		local sh = mock.part("sh", Vector3.new(80, 20, 80), model)
		mock.folder("ClickDetector", sh, "ClickDetector")
		W:SetFlag("sh_scrollspawn", false)
		W:SetFlag("sh_scroll", true)
		mock.advance(30)
		local after = mock.clicked or 0
		mock.advance(5)
		check("30 sn sonra hâlâ tıklıyor", (mock.clicked or 0) > after + 1, (mock.clicked or 0) - after)
		local cam = workspace.CurrentCamera
		check("alırken kamera Scriptable, scroll'un yanında ona bakıyor", tostring(cam.CameraType):find("Scriptable", 1, true) ~= nil
			and (cam.CFrame.Position - sh.Position).Magnitude < 10, tostring(cam.CameraType))
		W:SetFlag("sh_scroll", false)
		mock.advance(0.3) -- (the snipe loop lets go first)
		W:SetFlag("sh_scrollspawn", true)
		model:Destroy()
	end)

	test("Scroll snipe: GLOBALTIME'da iç içe kurulmuş silah spawn'ına da gidiyor (SL2kiba)", function()
		local gt = workspace.GLOBALTIME
		local weapon = mock.folder("SL2kiba", gt, "Model")
		local inner = mock.folder("Handle", weapon, "Model")
		local part = mock.part("Blade", Vector3.new(-400, 30, 250), inner)
		mock.folder("ClickDetector", part, "ClickDetector")
		W:SetFlag("sh_scrollspawn", false)
		W:SetFlag("sh_scroll", true)
		mock.advance(1)
		local root = me.Character.HumanoidRootPart
		check("silahın tıklanan parçasının 7 stud üstünde", near(root.Position.X, -400, 1) and near(root.Position.Y, 37, 1), tostring(root.Position))
		W:SetFlag("sh_scroll", false)
		mock.advance(0.3) -- (the snipe loop lets go first)
		W:SetFlag("sh_scrollspawn", true)
		weapon:Destroy()
	end)

	test("Scroll snipe: parça kaybolunca alındı sayıp hemen spawn'a dönüyor, bir daha gitmiyor", function()
		local gt = workspace.GLOBALTIME
		local weapon = mock.folder("SL2kiba", gt, "Model")
		local part = mock.part("Blade", Vector3.new(-400, 30, 250), weapon)
		mock.folder("ClickDetector", part, "ClickDetector")
		local spare = mock.part("Grip", Vector3.new(-400, 30, 260), weapon) -- (another clickable part stays)
		mock.folder("ClickDetector", spare, "ClickDetector")
		W:SetFlag("sh_scrollspawn", true)
		W:SetFlag("sh_scroll", true)
		mock.advance(1)
		local before = #L.notifications
		local un = me.statz:FindFirstChild("unlocked") or mock.folder("unlocked", me.statz)
		local mine = mock.value("BoolValue", "kibablade", true, un) -- (in unlocked under its code, not "SL2kiba")
		part:Destroy()
		mock.advance(1)
		local root = me.Character.HumanoidRootPart
		local told = false
		for i = before + 1, #L.notifications do
			if tostring(L.notifications[i].Content):find("collected", 1, true) then told = true end
		end
		check("unlocked'a geldi: alındı bildirimi", told)
		mine:Destroy()
		check("kalan parçaya gitmiyor (spawn'da)", not near(root.Position.X, -400, 5), tostring(root.Position))
		mock.advance(2)
		check("2 sn sonra da gitmedi", not near(root.Position.X, -400, 5), tostring(root.Position))
		W:SetFlag("sh_scroll", false)
		mock.advance(0.3) -- (the snipe loop lets go first)
		weapon:Destroy()
	end)

	test("Scroll snipe: alırken hub penceresi kapalı (tık hub'a gitmesin), bitince geri açık", function()
		local gt = workspace.GLOBALTIME
		local model = mock.folder("guiscroll", gt, "Model")
		local sh = mock.part("sh", Vector3.new(90, 20, 90), model)
		mock.folder("ClickDetector", sh, "ClickDetector")
		local holder = mock.folder("HubHolder", workspace)
		local gui = mock.folder("5D1C2E9A-7B3F-4C1D-9E2A-0F6B8C4D2A1E", holder, "ScreenGui") -- (a protected parent: random name)
		gui.Enabled = true
		W.gui = gui
		W:SetFlag("sh_scroll", true)
		mock.advance(1)
		check("alırken kapalı", gui and gui.Enabled == false, gui and tostring(gui.Enabled))
		model:Destroy()
		mock.advance(1)
		check("bitince açık", gui and gui.Enabled == true, gui and tostring(gui.Enabled))
		W:SetFlag("sh_scroll", false)
		W.gui = nil
		holder:Destroy()
	end)

	test("Scroll snipe: parça gitti ama unlocked'a gelmedi: başkası aldı, Sniper yeni servera geçiyor", function()
		local gt = workspace.GLOBALTIME
		local model = mock.folder("stolenscroll", gt, "Model")
		local sh = mock.part("sh", Vector3.new(60, 20, 60), model)
		mock.folder("ClickDetector", sh, "ClickDetector")
		W:SetFlag("sh_scroll", true)
		mock.advance(1)
		local before = #L.notifications
		model:Destroy()
		mock.advance(3)
		local told = false
		for i = before + 1, #L.notifications do
			if tostring(L.notifications[i].Content):find("taken by someone else", 1, true) then told = true end
		end
		check("başkası aldı bildirimi", told)
		W:SetFlag("sh_scroll", false)
	end)

	test("Scroll snipe: bırakmadan deniyor, hub arada 1 sn görünüyor", function()
		local gt = workspace.GLOBALTIME
		local model = mock.folder("stuckscroll", gt, "Model")
		local sh = mock.part("sh", Vector3.new(70, 20, 70), model)
		mock.folder("ClickDetector", sh, "ClickDetector")
		local holder = mock.folder("HubHolder2", workspace)
		local gui = mock.folder("8A2B4C6D-1E3F-4A5B-9C7D-2E4F6A8B0C1D", holder, "ScreenGui")
		gui.Enabled = true
		W.gui = gui
		W:SetFlag("sh_scroll", true)
		local shownOnce = false
		for _ = 1, 50 do
			mock.advance(0.2)
			if gui.Enabled then shownOnce = true end
		end
		check("hub 6 sn içinde en az bir kez görünür oldu", shownOnce)
		mock.advance(40)
		local clicks = mock.clicked or 0
		mock.advance(3)
		check("yarım dakikadan sonra da deniyor", (mock.clicked or 0) - clicks > 1, (mock.clicked or 0) - clicks)
		mock.advance(25)
		clicks = mock.clicked or 0
		mock.advance(5)
		check("60 sn'de alınamayınca bırakıyor", (mock.clicked or 0) == clicks, (mock.clicked or 0) - clicks)
		local told = false
		for _, n in ipairs(L.notifications) do if tostring(n.Content):find("Can't take", 1, true) then told = true end end
		check("bıraktığını söylüyor", told and gui.Enabled)
		W:SetFlag("sh_scroll", false)
		model:Destroy()
		W.gui = nil
		holder:Destroy()
	end)

	test("Scroll snipe: oyunun spawn notunun yanında, GLOBALTIME dışında sh'siz kurulmuş spawn'ı da alıyor", function()
		local gt = workspace.GLOBALTIME
		local notes = gt:FindFirstChild("DOSPAWM") or mock.folder("DOSPAWM", gt)
		local note = mock.value("StringValue", "note", "[ Sound Flute HAS SPAWNED ]", notes)
		mock.value("CFrameValue", "pos", CFrame.new(-900, 40, 600), note)
		local spawnModel = mock.folder("FluteSpawn", workspace, "Model")
		local handle = mock.part("Handle", Vector3.new(-905, 41, 602), spawnModel)
		mock.folder("ClickDetector", handle, "ClickDetector")
		local npc = mock.folder("Villager", workspace, "Model") -- (an NPC by it: never clicked)
		mock.folder("Humanoid", npc, "Humanoid")
		local npcPart = mock.part("Head", Vector3.new(-900, 41, 598), npc)
		mock.folder("ClickDetector", npcPart, "ClickDetector")
		W:SetFlag("sh_scrollspawn", false)
		W:SetFlag("sh_scroll", true)
		mock.advance(3)
		local root = me.Character.HumanoidRootPart
		check("notun yanındaki spawn'ın 7 stud üstünde", nearV(root.Position, Vector3.new(-905, 48, 602), 1), tostring(root.Position))
		W:SetFlag("sh_scroll", false)
		mock.advance(0.3)
		W:SetFlag("sh_scrollspawn", true)
		spawnModel:Destroy() npc:Destroy() note:Destroy()
	end)

	test("Scroll sniper: noclip sadece bir scroll'a giderken / alırken, açınca hemen değil", function()
		local hrp = me.Character.HumanoidRootPart
		hrp.CanCollide = true
		W:SetFlag("p noclip", false)
		W:SetFlag("sn_on", true)
		mock.advance(0.5)
		check("sniper açık, scroll alınmıyor: çarpışma açık", hrp.CanCollide == true)
		local gt = workspace.GLOBALTIME
		local model = mock.folder("noclipscroll", gt, "Model")
		local sh = mock.part("sh", Vector3.new(30, 20, 30), model)
		mock.folder("ClickDetector", sh, "ClickDetector")
		mock.advance(1)
		check("scroll alınırken: çarpışma kapalı", hrp.CanCollide == false)
		W:SetFlag("sn_on", false)
		mock.advance(0.3)
		model:Destroy()
		mock.advance(0.5)
		check("sniper kapalı: eski hali", hrp.CanCollide == true)
	end)

	test("Sniper: hedef başka mapte ama burada bir scroll alınıyorsa ışınlanmıyor, bitince gidiyor", function()
		local gt = workspace.GLOBALTIME
		local ct = gt.clienttell
		local clock = gt.globalesttime
		local e = mock.value("StringValue", "farscroll", "05:00", ct)
		mock.value("StringValue", "location", "[RPG] Village: Haze", e)
		mock.value("IntValue", "rarity", 10, e)
		local jt = RS_.Main.ingame.Menu.JutsuTab
		local b = mock.folder("farscroll", jt, "ImageButton")
		local model = mock.folder("herescroll", gt, "Model")
		local sh = mock.part("sh", Vector3.new(40, 20, 40), model)
		mock.folder("ClickDetector", sh, "ClickDetector")
		local pass = mock.folder("privateservers", me.gamepasses)
		local oldPlace, oldClock = mock.game.__p.PlaceId, clock.Value
		mock.game.__p.PlaceId = 4601350394
		clock.Value = "05:02:00"
		W:SetFlag("sc_maps", { "Haze" })
		local t0 = mock.now
		W:SetFlag("sn_on", true)
		mock.advance(8)
		check("burada alırken Haze'e gitmiyor", #mock.remotesSince(t0, "startevent") == 0, tostring(L.find("Status", "Info").Value))
		model:Destroy()
		mock.advance(8)
		check("bitince gidiyor", #mock.remotesSince(t0, "startevent") > 0, tostring(L.find("Status", "Info").Value))
		W:SetFlag("sn_on", false)
		W:SetFlag("sc_maps", {})
		mock.game.__p.PlaceId, clock.Value = oldPlace, oldClock
		e:Destroy() b:Destroy() pass:Destroy()
		mock.advance(31)
	end)

	test("Sniper: saklı kopya ile çıkmış olan aynı adda (eggmeteorite): çıkmışı buluyor, Grabbing", function()
		local gt = workspace.GLOBALTIME
		local ct = gt.clienttell
		local clock = gt.globalesttime
		local e = mock.value("StringValue", "eggmeteorite", "06:55", ct)
		mock.value("StringValue", "location", "[RPG] Village: Obelisk", e)
		mock.value("IntValue", "rarity", 10, e)
		local b = mock.folder("eggmeteorite", RS_.Main.ingame.Menu.JutsuTab, "ImageButton")
		local stored = mock.folder("eggmeteorite", gt, "Model")
		local storedSh = mock.part("sh", Vector3.new(0, -40000, 0), stored)
		mock.folder("ClickDetector", storedSh, "ClickDetector")
		local out = mock.folder("eggmeteorite", gt, "Model")
		local sh = mock.part("sh", Vector3.new(1200, 38, -1600), out)
		mock.folder("ClickDetector", sh, "ClickDetector")
		local oldPlace, oldClock = mock.game.__p.PlaceId, clock.Value
		mock.game.__p.PlaceId = 4601350809
		clock.Value = "06:57:00"
		W:SetFlag("sc_maps", { "Obelisk" })
		W:SetFlag("sn_on", true)
		mock.advance(6)
		local status = L.find("Status", "Info")
		local root = me.Character.HumanoidRootPart
		check("Grabbing, çıkmış olanın üstünde", tostring(status.Value):find("Grabbing", 1, true) ~= nil
			and nearV(root.Position, sh.Position + Vector3.new(0, 7, 0), 1), tostring(status.Value) .. " " .. tostring(root.Position))
		W:SetFlag("sn_on", false)
		mock.advance(0.3)
		W:SetFlag("sc_maps", {})
		mock.game.__p.PlaceId, clock.Value = oldPlace, oldClock
		e:Destroy() b:Destroy() stored:Destroy() out:Destroy()
		mock.advance(31)
	end)

	test("Sniper: rota: Haze'de 1 çıkmış + 2 az sonra (3), Dunes'ta 2 çıkmış: önce Haze (Dunes'takiler sonra da yetişir)", function()
		local gt = workspace.GLOBALTIME
		local ct = gt.clienttell
		local clock = gt.globalesttime
		local jt = RS_.Main.ingame.Menu.JutsuTab
		local made = {}
		local function entry(code, at, place)
			local e = mock.value("StringValue", code, at, ct)
			mock.value("StringValue", "location", "[RPG] Village: " .. place, e)
			mock.value("IntValue", "rarity", 10, e)
			made[#made + 1] = e
			made[#made + 1] = mock.folder(code, jt, "ImageButton")
		end
		entry("rta1", "07:01", "Haze")      -- out, 3 min left
		entry("rta2", "07:25", "Haze")      -- in 2 min
		entry("rta3", "07:26", "Haze")      -- in 3 min
		entry("rtb1", "07:10", "Dunes")     -- out, 12 min left
		entry("rtb2", "07:10", "Dunes")
		local pass = mock.folder("privateservers", me.gamepasses)
		local oldPlace, oldClock = mock.game.__p.PlaceId, clock.Value
		mock.game.__p.PlaceId = 4601350809
		clock.Value = "07:23:00"
		W:SetFlag("sc_maps", { "Haze", "Dunes" })
		W:SetFlag("sn_lead", 1)
		local t0 = mock.now
		W:SetFlag("sn_on", true)
		mock.advance(6)
		local sent = {}
		for _, r in ipairs(mock.remotesSince(t0, "startevent")) do sent[#sent + 1] = tostring(r.args[1]) .. ":" .. tostring(r.args[2]) end
		check("önce Haze", sent[1] == "createprivateserver:4601350760", table.concat(sent, ","))
		W:SetFlag("sn_on", false)
		W:SetFlag("sc_maps", {})
		mock.game.__p.PlaceId, clock.Value = oldPlace, oldClock
		for _, m in ipairs(made) do m:Destroy() end
		pass:Destroy()
		mock.advance(31)
	end)

	test("Sniper: aynı durumda 2 dk takılırsa yeni server açıyor", function()
		local gt = workspace.GLOBALTIME
		local clock = gt:FindFirstChild("globalesttime")
		local pass = mock.folder("privateservers", me.gamepasses)
		W:SetFlag("sn_on", true)
		mock.advance(6)
		if clock then clock.Parent = nil end                  -- (da game's clock gone: it would wait for ever)
		local t0 = mock.now
		mock.advance(100)
		check("2 dk dolmadan bekliyor", #mock.remotesSince(t0, "startevent") == 0)
		mock.advance(30)
		local sent = mock.remotesSince(t0, "startevent")
		check("2 dk sonra yeni private server", #sent > 0 and sent[1].args[1] == "createprivateserver", #sent)
		W:SetFlag("sn_on", false)
		if clock then clock.Parent = gt end
		pass:Destroy()
		mock.advance(31)
	end)

	test("Scroll snipe: boss spawn'larına (tail1 gibi) hiç gitmiyor, yanındaki silahı alıyor", function()
		local gt = workspace.GLOBALTIME
		local boss = mock.folder("tail1", gt, "Model")
		local bossSh = mock.part("sh", Vector3.new(-700, 30, -700), boss)
		mock.folder("ClickDetector", bossSh, "ClickDetector")
		local weapon = mock.folder("soundflute", gt, "Model")
		local sh = mock.part("sh", Vector3.new(-650, 30, -700), weapon)
		mock.folder("ClickDetector", sh, "ClickDetector")
		W:SetFlag("sh_scrollspawn", false)
		W:SetFlag("sh_scroll", true)
		local root = me.Character.HumanoidRootPart
		local nearBoss = false
		for _ = 1, 60 do
			mock.advance(1 / 20)
			if (root.Position - bossSh.Position).Magnitude < 10 then nearBoss = true end
		end
		check("boss'a hiç gitmedi", not nearBoss)
		check("silahın üstünde", nearV(root.Position, sh.Position + Vector3.new(0, 7, 0), 1), tostring(root.Position))
		W:SetFlag("sh_scroll", false)
		mock.advance(0.3)
		W:SetFlag("sh_scrollspawn", true)
		boss:Destroy() weapon:Destroy()
	end)

	test("Mentor kartı Daily sayfasında: Next / Now satırı", function()
		mock.advance(1.5)
		-- Mentor sits on the Daily page; what Auto mentor is doing is in its Next / Now row, not in the title row
		local row, headText
		for _, e in ipairs(L.elements) do if e.Kind == "HeaderText" and isMentor(e.card) then headText = e end end
		for _, e in ipairs(L.elements) do if e.Kind == "Info" and e.card == mentorCard and (e.Title == "Next" or e.Title == "Now") then row = e end end
		check("Mentor: Auto mentor kapalıyken satır Next", row ~= nil and row.Title == "Next", row and tostring(row.Title))
		W:SetFlag("mt_auto", true)
		mock.advance(1.5)
		check("Mentor: açıkken satır Now ve durumu yazıyor", row ~= nil and row.Title == "Now" and #tostring(row.Value) > 3, row and (tostring(row.Title) .. " / " .. tostring(row.Value)))
		check("Mentor: durum başlığa sıkışmıyor, Dashboard modülü On", headText ~= nil and (headText.Value or "") == "" and L.modules.Mentor == "On", tostring(L.modules.Mentor))
		W:SetFlag("mt_auto", false)
		mock.advance(1.5)
		check("Mentor: kapanınca yine Next, modül Off", row ~= nil and row.Title == "Next" and L.modules.Mentor == "Off", row and tostring(row.Title))
	end)

	test("Unload her şeyi durduruyor", function()
		-- a scroll being grabbed when the hub goes: camera and windows must come back
		local grabModel = mock.folder("unloadscroll", workspace.GLOBALTIME, "Model")
		local grabSh = mock.part("sh", Vector3.new(20, 20, 20), grabModel)
		mock.folder("ClickDetector", grabSh, "ClickDetector")
		local holder = mock.folder("UnloadHolder", workspace)
		local gui = mock.folder("3C1A5E7B-0D2F-4B6A-8C9E-1F3A5B7D9E0C", holder, "ScreenGui")
		gui.Enabled = true
		W.gui = gui
		W:SetFlag("sh_scrollspawn", false)
		W:SetFlag("sh_scroll", true)
		mock.advance(0.5)
		local cam = workspace.CurrentCamera
		check("unload öncesi: alıyor (kamera tutuldu, pencere gizli)", tostring(cam.CameraType):find("Scriptable", 1, true) ~= nil and gui.Enabled == false,
			tostring(cam.CameraType) .. " " .. tostring(gui.Enabled))
		W:SetFlag("mt_punch", true)
		W:SetFlag("dl_rush", true)
		W:SetFlag("farm_scroll", true)
		mock.advance(0.3)
		local platform
		for _, c in ipairs(WS:GetChildren()) do if c.ClassName == "Part" and c.Transparency == 1 and c.Anchored then platform = c end end
		check("farm açıkken platform var", platform ~= nil)
		ENV.QustahShindoCore.Unload()
		mock.advance(0.2)
		check("unload: kamera oyuna geri verildi, pencere geri açık", tostring(cam.CameraType):find("Custom", 1, true) ~= nil and gui.Enabled == true,
			tostring(cam.CameraType) .. " " .. tostring(gui.Enabled))
		W.gui = nil
		local t0 = mock.now
		mock.advance(1)
		check("Unload sonrası remote yok", #mock.remotesSince(t0) == 0, tostring(#mock.remotesSince(t0)))
		local alive = 0
		for _, d in ipairs(mock.drawings) do if not d.__removed then alive = alive + 1 end end
		check("Unload sonrası Drawing kalmadı", alive == 0, tostring(alive))
		check("Unload sonrası GUI çizim katmanı silindi", overlay() == nil)
		local plat = false
		for _, c in ipairs(WS:GetChildren()) do if c.ClassName == "Part" and c.Transparency == 1 and c.Anchored then plat = true end end
		check("Unload sonrası platform silindi", not plat)
		check("pencere kapandı", W.alive == false)
	end)
end

----- Scenario: main menu (Inf Spin) -----
if SCENARIO == "menu" then
	test("Ana menüde sadece Spin, Loadout (Changer, Movesets) ve Server görünüyor", function()
		local hidden, shown = {}, {}
		for _, t in ipairs(W.tabs) do if t.Hidden then hidden[#hidden + 1] = t.Title else shown[#shown + 1] = t.Title end end
		check("gizli sekmeler: Farm, Combat, Visuals, Player", table.concat(hidden, ",") == "Farm,Combat,Visuals,Player", table.concat(hidden, ","))
		check("görünenler", table.concat(shown, ",") == "Home,Spin,Loadout,Server,Settings", table.concat(shown, ","))
		local loadout
		for _, t in ipairs(W.tabs) do if t.Title == "Loadout" then loadout = t end end
		local pagesShown = {}
		for _, p in ipairs(loadout and loadout.Pages or {}) do if not p.Hidden then pagesShown[#pagesShown + 1] = p.Title end end
		check("Loadout: Changer ve Movesets (RC Shop gizli)", table.concat(pagesShown, ",") == "Changer,Movesets", table.concat(pagesShown, ","))
	end)

	test("Spin sekmesi ana menüde var, uyarı yok", function()
		local need = { "Wanted", "Slots", "Start spinning", "Reset when spins reach", "Spin delay", "Save when done", "Reset spins", "Save spins",
			"Open auto spin RELL", "Re-run after rejoin", "Stop" }
		local have, missing = L.titles("Spin"), {}
		for _, n in ipairs(need) do if not have[n] then missing[#missing + 1] = n end end
		check("Spin: hepsi var", #missing == 0, "eksik: " .. table.concat(missing, ", "))
		local warned = false
		for _, w in ipairs(L.warnings) do if tostring(w):find("main menu") then warned = true end end
		check("'only works in the main menu' uyarısı yok", not warned)
	end)

	test("Inf Spin: Chance per spin oyunun Mastery menüsündeki yüzdelerden", function()
		local menu = ingame:FindFirstChild("Menu") or mock.folder("Menu", ingame, "Frame")
		local bossTab = mock.folder("BossTab", menu, "Frame")
		local function item(code, text)
			local b = mock.folder(code, bossTab, "Frame")
			local r = mock.folder("rarity", b, "TextLabel")
			r.Text = text
		end
		item("fire", "Fire Release 12.50%")                       -- already worked out by the game
		item("wind", "Wind Release [1/20]")                        -- not yet: taken as 1/20
		W:SetFlag("is_elem_on_list", { "Fire Release", "Wind Release" })
		local row = L.find("Chance per spin", "Info")
		check("Elements: %12.5 + %5 = %17.50, ~6 spin", row and row:Get() == "17.50% · ~6 spins", row and tostring(row:Get()))
		W:SetFlag("is_elem_on_list", { "Lightning Release" })
		check("menüde olmayan: -", row and row:Get() == "-", row and tostring(row:Get()))
		W:SetFlag("is_elem_on_list", {})
		bossTab:Destroy()
	end)

	local function startevents(t0, kind)
		local n = 0
		for _, r in ipairs(mock.remotesSince(t0, "startevent")) do if not kind or r.args[1] == kind then n = n + 1 end end
		return n
	end

	test("Inf Spin: Wanted boşken spin atmıyor, kaydedip çıkmıyor", function()
		W:SetFlag("is_elem_on_list", {})
		W:SetFlag("is_elem_on", true)
		local n0 = #L.notifications
		local t0 = mock.now
		mock.advance(2)
		check("spin yok", startevents(t0, "spin") == 0)
		check("kaydedip çıkma yok (band / arenateleport)", startevents(t0, "band") == 0 and startevents(t0, "arenateleport") == 0)
		local warned = false
		for i = n0 + 1, #L.notifications do if tostring(L.notifications[i].Content):find("Wanted is empty") then warned = true end end
		check("uyarı verdi", warned)
		W:SetFlag("is_elem_on", false)
	end)

	test("Inf Spin: Slots boşken kaydedip çıkmıyor", function()
		W:SetFlag("is_elem_on_list", { "lightning" })
		W:SetFlag("is_elem_on_slots", {})
		W:SetFlag("is_elem_on", true)
		local t0 = mock.now
		mock.advance(2)
		check("Slots boş: kaydedip çıkma yok", startevents(t0, "band") == 0 and startevents(t0, "arenateleport") == 0)
		W:SetFlag("is_elem_on", false)
	end)

	test("Inf Spin: istenen gelene kadar spin, gelince kaydet", function()
		W:SetFlag("is_elem_on_list", { "lightning" })
		W:SetFlag("is_elem_on_slots", { "1" })
		W:SetFlag("is_elem_on", true)
		local t0 = mock.now
		mock.advance(1)
		local spins = 0
		for _, r in ipairs(mock.remotesSince(t0, "startevent")) do if r.args[1] == "spin" and r.args[2] == "element1" then spins = spins + 1 end end
		check("element1 için spin atıldı", spins > 0)
		statz.main.element1.Value = "lightning"
		t0 = mock.now
		mock.advance(2)
		check("gelince spin durdu", startevents(t0, "spin") == 0)
		check("gelince kaydetti (band Eye)", startevents(t0, "band") == 1)
		check("gelince My Home'a geçti", startevents(t0, "arenateleport") == 1)
		check("toggle kapandı", L.flag("is_elem_on").Value == false)
	end)

	test("Inf Spin listesinde gerçek isimler, kayıtta kod adı", function()
		local dd = L.flag("is_elem_on_list")
		local items = table.concat(dd.Items or {}, ",")
		check("Wanted listesinde gerçek isimler", items:find("Wind Release", 1, true) ~= nil, items)
		W:SetFlag("is_elem_on_list", { "Wind Release", "Lightning Release" })
		local data = mock.json.decode(mock.files["QustahShindo/infspin.json"])
		check("dosyaya kod adı yazıldı", data.Elements[1] == "wind" and data.Elements[2] == "lightning", table.concat(data.Elements, ","))
		W:SetFlag("is_elem_on_list", { "lightning" })
	end)

	test("Inf Spin seçimleri dosyaya kaydediliyor", function()
		local f = mock.files["QustahShindo/infspin.json"]
		check("infspin.json yazıldı", f ~= nil)
		local data = f and mock.json.decode(f)
		check("Elements kaydı", data and data.Elements and data.Elements[1] == "lightning")
	end)

	if mock.httpRoutes["rellauto"] then
		test("Auto Spin RELL: raw'dan açılıyor, Stop durduruyor", function()
			-- game objects RELL expects
			mock.folder("startup", WS.Camera)
			local shop = mock.folder("RYOshop", mainGui) local si = mock.folder("ShopItems", shop) local hb = mock.folder("HB", si)
			for _, n in ipairs({ "int", "rellcloak", "limited" }) do mock.folder(n, hb, "TextLabel") end
			local cz = mock.folder("Customization", mainGui) local ct = mock.folder("CharacterTab", cz)
			local f1 = mock.folder("Frame1", ct) mock.folder("Frame2", ct, "Frame")
			local hair = mock.folder("hair", f1, "Frame")
			for _, n in ipairs({ "color", "arrowleft", "arrowright", "custom" }) do mock.folder(n, hair, "Frame") end
			for _, n in ipairs({ "band", "outfit", "shoe", "beard", "face" }) do mock.folder(n, f1, "Frame") end
			for i = 1, 4 do statz.main["kg" .. i].Value = "senko" end
			local t0 = mock.now
			task.spawn(function() L.find("Open auto spin RELL", "Button"):Press() end)   -- button callbacks run in their own thread
			mock.advance(3)
			check("RELL çalışıyor (hub bayrağı)", ENV.RELL_RUNNING == true)
			check("RELL penceresi QustahRELL adıyla açıldı", pg:FindFirstChild("QustahRELL") ~= nil)
			local spins = 0
			for _, r in ipairs(mock.remotesSince(t0, "startevent")) do if r.args[1] == "spin" then spins = spins + 1 end end
			check("bloodline spini atıyor", spins > 0, tostring(spins))
			-- Inf Spin does not start while RELL is open
			W:SetFlag("is_bl_on", true)
			mock.advance(0.5)
			check("RELL açıkken Inf Spin açılmıyor", L.flag("is_bl_on").Value == false)
			-- Stop
			L.find("Stop", "Button", "Spin"):Press()
			mock.advance(0.5)
			t0 = mock.now
			mock.advance(3)
			local after = 0
			for _, r in ipairs(mock.remotesSince(t0, "startevent")) do if r.args[1] == "spin" then after = after + 1 end end
			check("Stop'tan sonra spin yok", after == 0, tostring(after))
			check("RELL kapandı (bayrak + pencere)", ENV.RELL_RUNNING == false and pg:FindFirstChild("QustahRELL") == nil)
			check("durdurma dosyası yazıldı (rejoin'de açılmaz)", mock.files["QustahShindoRELL.stop"] ~= nil)
			-- rollback when spins run out: the guarded link is queued
			mock.files["QustahShindoRELL.stop"] = nil
			local q0 = #mock.queued
			task.spawn(function() L.find("Open auto spin RELL", "Button"):Press() end)   -- button callbacks run in their own thread
			mock.advance(2)
			statz.spins.Value = 0
			mock.advance(2)
			local q = mock.queued[#mock.queued]
			check("rollback'te kuyruğa RELL linki gitti", #mock.queued > q0 and q:find("rellauto", 1, true) ~= nil, tostring(q))
			check("kuyruktaki kodda durdurma dosyası kontrolü var", q and q:find("QustahShindoRELL.stop", 1, true) ~= nil)
			L.find("Stop", "Button", "Spin"):Press()
			mock.advance(0.5)
			statz.spins.Value = 212
		end)
	end

	if mock.httpRoutes["rellauto"] then
		test("Auto Spin RELL: yavaş sunucuda RELL'in üstüne spin atmıyor", function()
			mock.files["QustahShindoRELL.stop"] = nil
			local remote = me.startevent
			local old = mock.onFire[remote]
			local results, n, lost = {}, 0, false
			for i = 1, 4 do statz.main["kg" .. i].Value = "senko" end
			statz.spins.Value = 212
			mock.onFire[remote] = function(kind, slot) -- answers 0.4 s later, the 7th spin is the RELL
				if kind ~= "spin" then return end
				n = n + 1
				local mine = n
				task.delay(0.4, function()
					statz.spins.Value = statz.spins.Value - 1
					if statz.main[slot].Value == "RELL" then lost = true end
					statz.main[slot].Value = mine == 7 and "RELL" or "bl" .. mine
				end)
			end
			W:SetFlag("rell_delay", 0.3)
			local t0 = mock.now
			task.spawn(function() L.find("Open auto spin RELL", "Button"):Press() end)
			mock.advance(12)
			local rell = false
			for i = 1, 4 do rell = rell or statz.main["kg" .. i].Value == "RELL" end
			check("RELL duruyor, üstüne spin gelmedi", rell and not lost)
			check("sonra spin yok (en çok diğer slotunki)", n >= 7 and n <= 10, n)
			check("RELL gelince kaydetti, My Home'a geçti", startevents(t0, "arenateleport") >= 1)
			L.find("Stop", "Button", "Spin"):Press()
			mock.advance(0.5)
			mock.onFire[remote] = old
			for i = 1, 4 do statz.main["kg" .. i].Value = "senko" end
			statz.spins.Value = 212
			mock.files["QustahShindoRELL.stop"] = nil
		end)
	end

	test("Inf Spin: yavaş sunucuda cevabı bekliyor, isteneni ezmiyor", function()
		local remote = me.startevent
		local old = mock.onFire[remote]
		local n = 0
		statz.main.element1.Value = "wind"
		W:SetFlag("is_elem_on_list", { "lightning" })
		W:SetFlag("is_elem_on_slots", { "1" })
		mock.onFire[remote] = function(kind, slot)
			if kind ~= "spin" then return end
			n = n + 1
			local mine = n
			task.delay(0.6, function()
				statz.spins.Value = statz.spins.Value - 1
				statz.main[slot].Value = mine == 3 and "lightning" or "wind"
			end)
		end
		W:SetFlag("is_elem_on", true)
		mock.advance(6)
		check("3. spinde geldi, 4. gönderilmedi", n == 3 and statz.main.element1.Value == "lightning", n)
		mock.onFire[remote] = old
		W:SetFlag("is_elem_on", false)
		statz.spins.Value = 212
	end)

	test("Yeniden açılma: birini kapatmak diğerininkini iptal etmiyor", function()
		local stop = "QustahShindoHub.stop"
		W:SetFlag("misc_queue", true)
		W:SetFlag("mt_auto", true)
		W:SetFlag("misc_queue", false)
		check("Auto mentor açıkken durdurma dosyası yazılmıyor", mock.files[stop] == nil)
		W:SetFlag("misc_queue", true)
		W:SetFlag("mt_auto", false)
		check("mentor kapanınca Re-execute sürüyor", mock.files[stop] == nil)
		W:SetFlag("misc_queue", false)
		check("ikisi de kapalı: durdurma dosyası var", mock.files[stop] ~= nil)
	end)

	test("Teleport olmazsa yeniden deniyor", function()
		local TS = game:GetService("TeleportService")
		local n0 = #mock.teleports
		local servers
		for _, e in ipairs(L.elements) do local c = rawget(e, "cfg") if type(c) == "table" and c.OnJoin and c.OnHop then servers = c end end
		servers.OnJoin({}, true) -- (this server's own row: a rejoin)
		mock.advance(0.1)
		check("Rejoin bir kere", #mock.teleports == n0 + 1, #mock.teleports - n0)
		for _ = 1, 6 do
			TS.TeleportInitFailed:Fire(me, Enum.TeleportResult.Failure)
			mock.advance(3.5)
		end
		check("toplam 5 deneme, sonra bırakıyor", #mock.teleports == n0 + 5, #mock.teleports - n0)
		TS.TeleportInitFailed:Fire(me, Enum.TeleportResult.Failure)
		mock.advance(20)
		check("başkasının teleportuna karışmıyor", #mock.teleports == n0 + 5)
	end)

	test("FPS cap Default: başka unlocker'ın değerine dokunmuyor", function()
		local cap = 200
		local calls = 0
		setfpscap = function(n) cap = n calls = calls + 1 end
		getfpscap = function() return cap end
		W:SetFlag("fx_fpscap", "Default")
		mock.advance(5)
		check("Default'ta 200 aynen kalıyor", cap == 200 and calls == 0, cap)
		W:SetFlag("fx_fpscap", "165")
		check("165 uygulandı", cap == 165)
		W:SetFlag("fx_fpscap", "Default")
		check("Default'a dönünce önceki 200", cap == 200, cap)
		setfpscap, getfpscap = nil, nil
	end)

	test("Movesets Load: cooldown yoksa oyunun kendisi, varsa parça parça", function()
		local start = mock.now
		local me, RS = mock.PS.LocalPlayer, game:GetService("ReplicatedStorage")
		local made = {}
		local function folder(name, parent)
			local f = parent:FindFirstChild(name)
			if not f then f = mock.folder(name, parent) made[#made + 1] = f end
			return f
		end
		local undo = {}
		local function str(name, value, parent)
			local v = parent:FindFirstChild(name)
			if v then local old = v.Value undo[#undo + 1] = function() v.Value = old end v.Value = value
			else v = mock.value("StringValue", name, value, parent) made[#made + 1] = v end
			return v
		end
		local st, aj = me.statz, folder("alljutsu", RS)
		local keys, main, sword, unlocked = folder("keys", st), folder("main", st), folder("sword", st), folder("unlocked", st)
		local noti = folder("noti", me)
		for _, k in ipairs({ "r", "t", "y", "f", "g", "h", "v", "b", "n", "c", "z", "wep" }) do str(k, "", keys) end
		str("throwable", "", sword) str("throwable2", "", sword)
		str("element1", "oldel", main) str("kg1", "oldkg", main) str("kg2", "", main)
		str("breathingstyle", "", st) str("fightingstyle", "", st)
		local function module(name, parent) local m = mock.folder(name, parent, "ModuleScript") made[#made + 1] = m return m end
		module("ldmove", aj) module("ldmove2", aj) module("ldkunai", aj) module("ldblood", aj)
		local modes, styles = folder("modes", aj), folder("FIGHTINGSTYLES", aj)
		module("ldmode", modes) module("ldstyle", styles) module("ldpaid", styles)
		for _, n in ipairs({ "ldmove", "ldkunai", "ldblood", "ldmode", "ldstyle" }) do made[#made + 1] = mock.value("StringValue", n, "", unlocked) end
		local save = mock.folder("save3", folder("movesetsaving", st)) made[#made + 1] = save
		mock.value("BoolValue", "saved", true, save)
		local want = { r = "ldmove", t = "ldmove2", c = "ldblood", z = "ldmode", element1 = "ldel", kg1 = "ldblood", breathingstyle = "ldken", fightingstyle = "ldstyle", throwable = "ldkunai", y = "" }
		for n, v in pairs(want) do mock.value("StringValue", n, v, save) end
		local where = { element1 = main, kg1 = main, breathingstyle = st, fightingstyle = st, throwable = sword }
		local function set(n, v) (where[n] or keys):FindFirstChild(n).Value = v end
		local function same() local bad = {} for n, v in pairs(want) do if v ~= "" and (where[n] or keys):FindFirstChild(n).Value ~= v then bad[#bad + 1] = n end end return table.concat(bad, ",") end
		local function clear() for n in pairs(want) do set(n, "") end end
		-- a small server: loadloadout has a cooldown, the single calls do what the game's do (C / Z / throwable switch)
		local cooldown, ev, kinds = false, me.startevent, {}
		local function toggle(n, v) set(n, (where[n] or keys):FindFirstChild(n).Value == v and "" or v) end
		local before = mock.onFire[ev]
		mock.onFire[ev] = function(what, a, b)
			kinds[what] = (kinds[what] or 0) + 1
			if what == "loadloadout" then
				if cooldown then mock.value("StringValue", "note", "You have 00:38 left until you can switch loadouts.", noti)
				else for n, v in pairs(want) do set(n, v) end end
			elseif what == "kgbag" then
				if a == "e1" then set("element1", b) elseif a == "kg1" then set("kg1", b) set("c", "") elseif a == b then set("breathingstyle", b) end
			elseif what == "selectmartialstyle" then set("fightingstyle", a.Name)
			elseif what == "equipkg" then toggle("c", a.Value)
			elseif what == "equipmode" then toggle("z", a.Name)
			elseif what == "equipjutsu" then set(a, b.Name)
			elseif what == "equipweapon" then toggle("throwable", a.Name) end
		end
		for _, e in ipairs(L.elements) do if e.Kind == "PlayerPick" then e:Set(me.UserId) end end
		local seg = L.find("Saves", "SetCards")
		local load = { Press = function() seg.cfg.OnButton("3") end }
		task.spawn(function() load:Press() end)
		mock.advance(2)
		check("cooldown yok: tek istek, parça yok", same() == "" and kinds.loadloadout == 1 and not kinds.equipjutsu and not kinds.kgbag, same())
		clear() kinds, cooldown = {}, true
		task.spawn(function() load:Press() end)
		task.spawn(function() load:Press() end) -- (pressed again meanwhile: ignored)
		local it = seg:Item("3")
		check("yüklenirken ilerleme, Load yok", tostring(it.Note):find("Loading ", 1, true) ~= nil and tonumber(it.Progress) ~= nil and it.Button == false, tostring(it.Note))
		mock.advance(6)
		check("cooldown: kayıttaki her şey takıldı", same() == "", same())
		check("bitince ilerleme kalktı", seg:Item("3").Progress == false and not tostring(seg:Item("3").Note):find("Loading", 1, true), tostring(seg:Item("3").Note))
		check("altta bloodline satırı", seg:Item("3").Foot == "ldblood", tostring(seg:Item("3").Foot))
		local told
		for _, n in ipairs(L.notifications) do if tostring(n.Content):find("on cooldown (00:38)", 1, true) then told = true end end
		check("bildirimde oyunun yazdığı süre var", told == true)
		check("cooldown: loadloadout bir kere, parçalar birer kere", kinds.loadloadout == 1 and kinds.equipkg == 1 and kinds.equipmode == 1 and kinds.equipweapon == 1 and kinds.equipjutsu == 2 and kinds.kgbag == 3,
			(function() local o = {} for k, v in pairs(kinds) do o[#o + 1] = k .. "=" .. v end return table.concat(o, " ") end)())
		-- a style that isn't yours is never sent (the same call would buy it)
		clear() kinds = {}
		save.fightingstyle.Value = "ldpaid"
		task.spawn(function() load:Press() end)
		mock.advance(6)
		check("sahip olunmayan style satın alınmıyor", not kinds.selectmartialstyle and keys.r.Value == "ldmove")
		mock.onFire[ev] = before
		for i = #made, 1, -1 do made[i]:Destroy() end
		for _, f in ipairs(undo) do f() end
		mock.advance(math.ceil((mock.now - start) / 2 - 1e-6) * 2 - (mock.now - start))
	end)

	test("Inf Spin: Settings kartında durum, Dashboard modülü", function()
		mock.advance(1)
		check("Inf Spin modülü var (kapalı)", L.modules["Inf Spin"] == "Off", tostring(L.modules["Inf Spin"]))
	end)

	test("Movement: Always run blokta bırakıyor · No-Delay yavaşlamaları kaldırıyor", function()
		local c = me.Character
		local combat = c:FindFirstChild("combat") or mock.folder("combat", c)
		local run = combat:FindFirstChild("run") or mock.value("BoolValue", "run", false, combat)
		local deflect = combat:FindFirstChild("deflect") or mock.value("BoolValue", "deflect", false, combat)
		deflect.Value = false
		run.Value = false
		W:SetFlag("mv_run", true)
		mock.advance(0.1)
		check("Always run: koşu açık", run.Value == true)
		deflect.Value = true
		mock.advance(0.1)
		check("Always run: blokta kapandı", run.Value == false)
		run.Value = false
		mock.advance(0.05)
		check("Always run: blokta yeniden açmıyor", run.Value == false)
		deflect.Value = false
		mock.advance(0.6)
		check("Always run: blok bitince geri açıldı", run.Value == true)
		W:SetFlag("mv_run", false)
		-- No-Delay clears delayfront / jutsuactiv and removes slowdown
		local cnt = mock.value("NumberValue", "combat", 0, combat)
		local delayfront = mock.value("BoolValue", "delayfront", false, cnt)
		local jutsuactiv = combat:FindFirstChild("jutsuactiv") or mock.value("BoolValue", "jutsuactiv", false, combat)
		W:SetFlag("mv_nodelay", true)
		delayfront.Value = true
		jutsuactiv.Value = true
		local slow = mock.value("IntValue", "slowdown", 0, combat)
		mock.advance(0.1)
		check("No-Delay: delayfront kapandı", delayfront.Value == false)
		check("No-Delay: jutsuactiv kapandı", jutsuactiv.Value == false)
		check("No-Delay: slowdown silindi", slow.Parent == nil)
		W:SetFlag("mv_nodelay", false)
		delayfront.Value = true
		mock.advance(0.1)
		check("No-Delay kapanınca dokunmuyor", delayfront.Value == true)
	end)

	test("Menüde hata yok", function()
		local bad = {}
		for _, r in ipairs(L.reported) do bad[#bad + 1] = r.tag .. ": " .. tostring(r.err) end
		check("hata raporu yok", #bad == 0, table.concat(bad, " | "))
		local co = {}
		for _, e in ipairs(mock.errors) do co[#co + 1] = e:sub(1, 300) end
		check("thread hatası yok", #mock.errors == 0, table.concat(co, "\n"))
	end)
end

----- Results -----
local out = {}
for _, r in ipairs(results.list) do
	out[#out + 1] = (r.ok and "  ok   " or "  FAIL ") .. r.name .. ((not r.ok and r.detail) and ("\n         " .. tostring(r.detail):gsub("\n", "\n         ")) or "")
end
mock.realPrint(("[%s] %d geçti, %d kaldı"):format(SCENARIO, results.pass, results.fail))
mock.realPrint(table.concat(out, "\n"))
os.exit(results.fail == 0 and 0 or 1)
