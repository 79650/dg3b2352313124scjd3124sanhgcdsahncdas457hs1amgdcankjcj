-- QustahSpy in the mock Roblox with the real UI lib: a round of a game is spied once, a few seconds in; a game already
-- spied is not spied again; a game the hub does not know gets its map's tree; the reports are kept across runs.
-- Usage: texlua spy_run.lua <QustahSpy.lua converted to Lua 5.3> <qustah-ui-lib.lua converted>
local HERE = arg[0]:match("(.*/)") or "./"
package.path = HERE .. "?.lua;" .. package.path
local SPY, LIB, MINIGAMES = arg[1], arg[2], arg[3]

local mock = dofile(HERE .. "mock.lua")
local V3 = Vector3.new

local results = { pass = 0, fail = 0, list = {} }
local function check(name, ok, detail)
	if ok then results.pass = results.pass + 1 else results.fail = results.fail + 1 end
	results.list[#results.list + 1] = { name = name, ok = ok, detail = detail }
end
local function test(name, fn)
	local ok, err = pcall(fn)
	if not ok then check(name .. " (hata)", false, tostring(err)) end
end
local function finish()
	io.write(("[spy] %d geçti, %d kaldı\n"):format(results.pass, results.fail))
	for _, r in ipairs(results.list) do
		if not r.ok then io.write("  FAIL ", r.name, "\n         ", tostring(r.detail), "\n") end
	end
	os.exit(results.fail == 0 and 0 or 1)
end

local me = mock.player("Me", V3(0, 5, 0), { silent = true })
mock.folder("PlayerGui", me, "PlayerGui")
mock.PS.__p.LocalPlayer = me
mock.httpRoutes["qustah-ui-lib.lua"] = (function() local f = assert(io.open(LIB)) local s = f:read("a") f:close() return s end)()

local function mk(class, name, parent, props)
	local o = Instance.new(class)
	o.Name = name
	for k, v in pairs(props or {}) do o[k] = v end
	o.Parent = parent
	return o
end
local vals = mk("Folder", "WorkspaceVals", workspace)
local mname = mk("StringValue", "mname", vals, { Value = "" })
local roundon = mk("BoolValue", "roundon", vals, { Value = false })
local inround = mk("BoolValue", "inround", me, { Value = false })
-- the game's own minigame list (ReplicatedStorage.MinigameCategories), two helper games among them
local categories = mk("ModuleScript", "MinigameCategories", game:GetService("ReplicatedStorage"))
require = function(module)
	if module == categories then
		return { MinigamesList = { Luck = { "Cake Delivery", "Crumble Island" }, Other = { "Lava Forecast", "Pipeworks", "Avalanche" },
			Versus = { "Ring Diver", "Laser Tag" } } }
	end
	error("require: " .. tostring(module))
end

local function load()
	assert(loadfile(SPY))()
	mock.advance(1)
	return mock.genv.QustahSpy
end
local function consoleText()
	local lines = {}
	for _, d in ipairs(game:GetDescendants()) do
		if d.ClassName == "TextLabel" and d.Name == "Line" and d.Parent then lines[#lines + 1] = d.Text end
	end
	return table.concat(lines, "\n")
end
local function saved()
	local data = mock.files["QustahSpy/spied.json"]
	return data and game:GetService("HttpService"):JSONDecode(data) or {}
end
local function guiHas(text)
	for _, d in ipairs(game:GetDescendants()) do if d.ClassName == "TextLabel" and d.Text == text then return true end end
	return false
end
-- one round of a game: in it for `seconds`, then out
local function play(name, seconds, during)
	mname.Value, roundon.Value, inround.Value = name, true, true
	mock.advance(seconds)
	if during then during() end
	inround.Value, roundon.Value = false, false
	mock.advance(1)
end

local W
test("açılıyor", function() W = load() end)
check("pencere açıldı", W ~= nil)
if not W then finish() end
check("yüklenirken hata yok", #mock.errors == 0, table.concat(mock.errors, "\n"))
check("tablo: helper'sız 5 oyun, 0 / 5", guiHas("0 / 5 spied") and guiHas("Lava Forecast") and not guiHas("Cake Delivery"))
-- the spy knows every game QustahMinigames has a helper for (its games table: one map = "..." each); a helper added
-- there and not here would be spied as a game without one
if MINIGAMES then
	local f = io.open(MINIGAMES)
	local source = f and f:read("a") or ""
	if f then f:close() end
	local helpers = 0
	for _ in source:gmatch('key = "[^"]+", map = "[^"]+"') do helpers = helpers + 1 end
	check(("helper listesi QustahMinigames'le aynı (%d oyun)"):format(helpers), helpers > 0 and guiHas(("Da %d wit a helper too, to check dem"):format(helpers)))
end

test("helper'lı oyun spy'lanmıyor", function()
	mk("Model", "Cake Delivery", workspace)
	play("Cake Delivery", 8)
	check("Cake Delivery spy'lanmadı", saved()["Cake Delivery"] == nil)
	check("son round'larda: Has a helper", guiHas("Has a helper"))
end)

test("Helper games açıkken helper'lı oyun da spy'lanıyor", function()
	W:SetFlag("helpers", true)
	mock.advance(0.2)
	check("tablo: 0 / 45 (5 + 40 helper'lı)", guiHas("0 / 45 spied"))
	mk("Model", "Ring Diver", workspace)
	play("Ring Diver", 7)
	local s = saved()["Ring Diver"]
	check("Ring Diver spy'landı, kendi kontrolüyle", s ~= nil and s.report:find("Rings", 1, true) ~= nil)
	W:SetFlag("helpers", false)
	mock.advance(0.2)
	check("kapatınca tablo 0 / 5", guiHas("0 / 5 spied"))
end)

test("listedeki yeni oyun", function()
	local map = mk("Model", "Lava Forecast", workspace)
	local parts = mk("Folder", "Tiles", map)
	for i = 1, 3 do mk("IntValue", "hp", mk("Part", "Tile", parts), { Value = 3 }) end
	for i = 1, 4 do mk("IntValue", "range", mk("Model", "1," .. i, parts), { Value = i }) end
	mk("IntValue", "wave", map, { Value = 2 })
	mk("Script", "LavaScript", parts)
	mk("ClickDetector", "ClickDetector", mk("Part", "Button", map))
	mname.Value, roundon.Value = "Lava Forecast", true
	mock.advance(2)
	check("round'da değilken spy'lamıyor", saved()["Lava Forecast"] == nil)
	inround.Value = true
	mock.advance(3)
	check("5 s dolmadan spy'lamıyor", saved()["Lava Forecast"] == nil)
	mock.advance(3)
	local s = saved()["Lava Forecast"]
	check("5 s sonra spy'ladı", s ~= nil)
	local r = s and s.report or ""
	check("rapor: harita ağacı", r:find("Tiles (Folder)", 1, true) ~= nil, r)
	check("rapor: sınıf sayıları", r:find("classes: ", 1, true) ~= nil and r:find("Part 4", 1, true) ~= nil, r)
	check("rapor: değerler", r:find("wave = 2", 1, true) ~= nil, r)
	check("rapor: scriptler", r:find("Tiles.LavaScript (Script)", 1, true) ~= nil, r)
	check("rapor: tıklanabilirler", r:find("Button.ClickDetector click", 1, true) ~= nil, r)
	check("rapor: aynı satırlar bir kere (x3)", r:find("Tiles.Tile.hp = 3 (x3)", 1, true) ~= nil, r)
	check("rapor: sadece sayısı farklı satırlar bir kere (x4)", r:find("Tiles.1,1.range = 1 (x4)", 1, true) ~= nil, r)
	check("rapor: senin değerlerin yok artık", r:find("your values", 1, true) == nil and r:find("your tools", 1, true) == nil, r)
	check("rapor: · yok, - var", r:find("·", 1, true) == nil and r:find("no helper for this game yet - map", 1, true) ~= nil, r)
	inround.Value, roundon.Value = false, false
	mock.advance(1)
	check("tablo: 1 / 5", guiHas("1 / 5 spied"))
	play("Lava Forecast", 8)
	local again = saved()["Lava Forecast"]
	check("tekrar spy'ladı: round 2", again.rounds == 2, again.rounds)
	check("yeni bi şey yoksa rapora bi şey eklemiyor", again.report == r, again.report)
	check("son round'larda: Nothing new", guiHas("Nothing new"))
	mk("Script", "SpikeScript", mk("Part", "Spike", map))
	play("Lava Forecast", 8)
	local third = saved()["Lava Forecast"].report
	check("yeni bilgi: sadece yeni satırlar eklendi", third:find("-- new in round 3", 1, true) ~= nil
		and third:find("Spike.SpikeScript (Script)", 1, true) ~= nil and select(2, third:gsub("Tiles.LavaScript", "")) == 1, third)
	check("son round'larda: New info", guiHas("New info"))
	check("tablo: Spied x3", guiHas("Spied x3"))
	map:Destroy()
end)

test("listede olmayan oyun", function()
	mk("Part", "Spawn", mk("Folder", "Spawns", mk("Model", "Brand New", workspace)))
	play("Brand New", 7)
	local s = saved()["Brand New"]
	check("listede olmayan oyun da spy'landı", s ~= nil and s.report:find("Spawns (Folder)", 1, true) ~= nil)
end)

test("Mode Off ve Ask", function()
	W:SetFlag("mode", "Off")
	mk("Model", "Pipeworks", workspace)
	play("Pipeworks", 8)
	check("Off: spy'lamıyor", saved()["Pipeworks"] == nil)
	check("son round'larda: Spy off", guiHas("Spy off"))
	W:SetFlag("mode", "Ask")
	play("Pipeworks", 8, function()
		check("Ask: sormadan spy'lamıyor", saved()["Pipeworks"] == nil)
		local button
		for _, gui in ipairs(game:GetDescendants()) do
			if gui.ClassName == "ScreenGui" and gui.Name == "QustahUI_Notifications" then
				for _, d in ipairs(gui:GetDescendants()) do
					local label = d.ClassName == "TextButton" and d:FindFirstChildWhichIsA("TextLabel", true)
					if d.ClassName == "TextButton" and (d.Text == "Spy" or (label and label.Text == "Spy")) then button = d end
				end
			end
		end
		check("Ask: Spy / Skip diye soruyor", button ~= nil)
		if button then button.Activated:Fire({}) end
		mock.advance(1)
		check("Ask: Spy deyince spy'lıyor", saved()["Pipeworks"] ~= nil)
	end)
	W:SetFlag("mode", "Auto")
end)

test("Spy now round dışında çalışmıyor", function()
	mk("Model", "Odd One", workspace)
	mname.Value, roundon.Value, inround.Value = "Odd One", true, false
	mock.advance(1)
	for _, d in ipairs(W.gui:GetDescendants()) do
		if d.ClassName == "TextLabel" and d.Text == "Spy now" then
			local button = d:FindFirstAncestorWhichIsA("TextButton") or d.Parent
			if button.Activated then button.Activated:Fire({}) end
		end
	end
	mock.advance(0.5)
	check("round dışında Spy now spy'lamadı", saved()["Odd One"] == nil)
	roundon.Value = false
	mock.advance(1)
end)

test("zaman çizelgesi ve oyun dosyası", function()
	local map = mk("Model", "Avalanche", workspace)
	local stone = mk("Part", "stone", map)
	local remote = mk("RemoteEvent", "Shake", map)
	local warn = mk("BillboardGui", "EXM", mk("Part", "Warn", map), { Enabled = false })
	local hud = mk("ScreenGui", "GameHud", me.PlayerGui)
	local timer = mk("TextLabel", "Timer", hud, { Text = "30" })
	local bar = mk("TextLabel", "Notification", mk("Frame", "NotificationBar", mk("ScreenGui", "GameGui", me.PlayerGui)), { Text = "" })
	local pass = mk("TextLabel", "timer", mk("ScreenGui", "FrontGui", me.PlayerGui), { Text = "05:00" })
	local rnum = mk("IntValue", "rnum", me, { Value = 1 })
	play("Avalanche", 2, function()
		mk("Part", "emerald", map)
		local flag = mk("BoolValue", "dohighlight", map, { Value = false })
		mock.advance(5)
		flag.Value = true
		for i = 1, 5 do mk("Part", "rock", map) end
		for i = 1, 7 do mk("Part", "shell : " .. (60 + i), map) end
		local wave = Instance.new("Model")
		wave.Name = "Wave"
		for i = 1, 4 do mk("Part", "Boulder", wave) end
		wave.Parent = map
		stone.Transparency, stone.CanCollide = 1, false
		remote.OnClientEvent:Fire(1, 2)
		remote.OnClientEvent:Fire(3, 4)
		timer.Text = "29"
		warn.Enabled = true
		for i = 9, 5, -1 do bar.Text = "The clash will begin in " .. i .. " seconds" end
		bar.Text = "Good work!"
		pass.Text, rnum.Value = "04:59", 2
		mk("IntValue", "score", me, { Value = 0 }).Value = 5
		local uis = game:GetService("UserInputService")
		for _ = 1, 3 do uis.InputBegan:Fire({ UserInputType = Enum.UserInputType.Keyboard, KeyCode = Enum.KeyCode.F }, true) end
		mk("BodyVelocity", "Push", me.Character.HumanoidRootPart)
		mock.advance(5)
		check("dosya round ortasında yazıldı", mock.files["QustahSpy/Avalanche.txt"] ~= nil)
	end)
	local t = saved()["Avalanche"] and saved()["Avalanche"].timeline or ""
	check("çizelge: emerald saniyesiyle", t:find("s  %+ emerald %(Part%)") ~= nil, t)
	check("çizelge: değer değişimi", t:find("dohighlight = true", 1, true) ~= nil, t)
	check("çizelge: tekrar edenler sayılıyor (x5)", t:find("rock (Part) (x5)", 1, true) ~= nil, t)
	check("çizelge: sadece sayısı farklı eklenenler: 3'ü yazılıyor, gerisi sayılıyor", t:find("+ shell : 63 (Part)", 1, true) ~= nil
		and t:find("shell : 64", 1, true) == nil and t:find("+ shell : # (Part) more like these (x4)", 1, true) ~= nil, t)
	check("çizelge: eklenen model tek satır", t:find("+ Wave (Model)", 1, true) ~= nil and t:find("Boulder", 1, true) == nil, t)
	check("detaylı: parça görünürlüğü", t:find("stone: Transparency 0 -> 1", 1, true) ~= nil, t)
	check("detaylı: parça katılığı", t:find("stone: CanCollide true -> false", 1, true) ~= nil, t)
	check("detaylı: remote (x2)", t:find("remote Shake fired (2 args) (x2)", 1, true) ~= nil, t)
	check("detaylı: ekran yazısı", t:find("screen GameHud.Timer = 29", 1, true) ~= nil, t)
	check("çizelge: senin değerin", t:find("your score", 1, true) ~= nil, t)
	check("detaylı: işaret açıldı (BillboardGui)", t:find("Warn.EXM.Enabled = true", 1, true) ~= nil, t)
	check("bildirim: sadece sayısı değişen mesaj tek satır (x5)", t:find("NotificationBar.Notification = The clash will begin in 9 seconds (x5)", 1, true) ~= nil, t)
	check("bildirim: farklı mesaj ayrı satır", t:find("NotificationBar.Notification = Good work!", 1, true) ~= nil, t)
	check("basılan tuşlar (x3)", t:find("you pressed F (x3)", 1, true) ~= nil, t)
	check("itilme (BodyVelocity)", t:find("you pushed: BodyVelocity in HumanoidRootPart", 1, true) ~= nil, t)
	check("lobi yazıları ve değerleri yok", t:find("FrontGui", 1, true) == nil and t:find("rnum", 1, true) == nil, t)
	local file = mock.files["QustahSpy/Avalanche.txt"] or ""
	check("oyun dosyasında rapor + çizelge", file:find("== Avalanche", 1, true) ~= nil and file:find("-- timeline --", 1, true) ~= nil)
	check("son round'larda: Spied + timeline", guiHas("Spied + timeline"))
	map:Destroy()
end)

test("round ortası probe (Big Bomb Boom detonatörleri)", function()
	local map = mk("Model", "Big Bomb Boom", workspace)
	local ds = mk("Model", "Ds", mk("Model", "Map1", map))
	local real = mk("Model", "D1", ds)
	mk("Part", "Button", real)
	real:SetAttribute("Real", true)
	mk("Part", "Button", mk("Model", "D2", ds))
	play("Big Bomb Boom", 14)
	local t = saved()["Big Bomb Boom"] and saved()["Big Bomb Boom"].timeline or ""
	check("probe: detonatörün özellikleri çizelgede", t:find("probe: Map1.Ds.D1 attributes {Real=true} made of Part 1", 1, true) ~= nil
		and t:find("probe: Map1.Ds.D2 attributes {} made of Part 1", 1, true) ~= nil, t)
	map:Destroy()
end)

test("yeşil çizgi, Stop ve sınırsız çizelge", function()
	local function shown(prefix)
		for _, d in ipairs(W.gui:GetDescendants()) do
			if d.ClassName == "TextLabel" and d.Text:sub(1, #prefix) == prefix then
				local o, visible = d, true
				while o and o ~= W.gui do
					if o.Visible == false then visible = false end
					o = o.Parent
				end
				if visible then return d end
			end
		end
	end
	local function press(title)
		local label = shown(title)
		local button = label and (label:FindFirstAncestorWhichIsA("TextButton") or label.Parent)
		if button and button.Activated then button.Activated:Fire({}) return true end
	end
	local map = mk("Model", "Zed Rush", workspace)
	mname.Value, roundon.Value, inround.Value = "Zed Rush", true, true
	mock.advance(3)
	check("spy'lanmadan önce çizgi yok, buton Spy now", shown("Spying Zed Rush") == nil and shown("Spy now") ~= nil)
	mock.advance(4)
	check("spy'larken yeşil çizgi: oyun ve süre", shown("Spying Zed Rush  -  0:0") ~= nil)
	check("spy'larken buton Stop", shown("Stop") ~= nil and shown("Spy now") == nil)
	-- names with no numbers in them (numbered ones are grouped)
	local function letters(i) return string.char(65 + i // 26 % 26) .. string.char(65 + i % 26) end
	for i = 1, 260 do mk("Part", "Piece" .. letters(i), map) end
	mock.advance(1)
	check("Stop'a basıldı", press("Stop"))
	mock.advance(1)
	local t = saved()["Zed Rush"] and saved()["Zed Rush"].timeline or ""
	check("Stop: çizelge o ana kadar kaydedildi", t:find("+ Piece" .. letters(260) .. " (Part)", 1, true) ~= nil, #t)
	check("çizelgede satır sınırı yok (260+)", select(2, t:gsub("\n", "")) >= 259, select(2, t:gsub("\n", "")))
	check("Stop'tan sonra çizgi gitti, buton Spy now", shown("Spying Zed Rush") == nil and shown("Spy now") ~= nil)
	mk("Part", "Late", map)
	mock.advance(1)
	inround.Value, roundon.Value = false, false
	mock.advance(1)
	check("Stop'tan sonrası yazılmadı", not saved()["Zed Rush"].timeline:find("Late", 1, true))
	map:Destroy()
end)

test("Console filtresi", function()
	local all = consoleText()
	check("All: hepsi", all:find("classes:", 1, true) ~= nil and all:find("rock (Part)", 1, true) ~= nil)
	W:SetFlag("show", "Missing")
	mock.advance(0.2)
	local missing = consoleText()
	check("Missing: sadece başlıklar ve MISSING", missing:find("classes:", 1, true) == nil and missing:find("== Avalanche", 1, true) ~= nil
		and missing:find("MISSING", 1, true) ~= nil, missing)
	W:SetFlag("show", "Timeline")
	mock.advance(0.2)
	local timeline = consoleText()
	check("Timeline: sadece çizelgeler", timeline:find("rock (Part) (x5)", 1, true) ~= nil and timeline:find("classes:", 1, true) == nil, timeline)
	W:SetFlag("show", "All")
	mock.advance(0.2)
end)

test("yeniden açınca hatırlıyor", function()
	W:Destroy()
	mock.advance(1)
	W = load()
	local before = saved()["Lava Forecast"]
	mk("Model", "Lava Forecast", workspace)
	play("Lava Forecast", 8)
	local after = saved()["Lava Forecast"]
	check("kayıttan hatırladı: round 4, eski rapor duruyor", after.rounds == 4 and after.report:sub(1, #before.report) == before.report, after.rounds)
end)

test("Copy all ve Forget all", function()
	local function press(title)
		for _, d in ipairs(W.gui:GetDescendants()) do
			if d.ClassName == "TextLabel" and d.Text == title then
				local button = d:FindFirstAncestorWhichIsA("TextButton") or d.Parent
				if button.Activated then button.Activated:Fire({}) return true end
			end
		end
	end
	mock.clipboard = nil
	check("Copy all butonu var", press("Copy all"))
	mock.advance(0.2)
	check("Copy all yedi raporu kopyaladı", mock.clipboard and select(2, mock.clipboard:gsub("\n== ", "")) == 6
		and mock.clipboard:find("^== ") ~= nil, mock.clipboard and #mock.clipboard)
	check("Forget all butonu var", press("Forget all"))
	mock.advance(0.2)
	check("Forget all: ilk tıkta silmiyor (Sure?)", next(saved()) ~= nil)
	press("Sure?")
	mock.advance(0.2)
	check("Forget all: ikinci tıkta sildi", next(saved()) == nil)
end)

check("testler boyunca hata yok", #mock.errors == 0, table.concat(mock.errors, "\n"))
finish()
