-- QustahSpy in the mock Roblox with the real UI lib: a round of a game is spied once, a few seconds in; a game already
-- spied is not spied again; a game the hub does not know gets its map's tree; the reports are kept across runs.
-- Usage: texlua spy_run.lua <QustahSpy.lua converted to Lua 5.3> <qustah-ui-lib.lua converted>
local HERE = arg[0]:match("(.*/)") or "./"
package.path = HERE .. "?.lua;" .. package.path
local SPY, LIB = arg[1], arg[2]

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

test("helper'lı oyun spy'lanmıyor", function()
	mk("Model", "Cake Delivery", workspace)
	play("Cake Delivery", 8)
	check("Cake Delivery spy'lanmadı", saved()["Cake Delivery"] == nil)
	check("son round'larda: Has a helper", guiHas("Has a helper"))
end)

test("Helper games açıkken helper'lı oyun da spy'lanıyor", function()
	W:SetFlag("helpers", true)
	mock.advance(0.2)
	check("tablo: 0 / 21 (5 + 16 helper'lı)", guiHas("0 / 21 spied"))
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
	for i = 1, 3 do mk("Part", "Tile", parts) end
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
	check("rapor: sınıf sayıları", r:find("classes: Part", 1, true) ~= nil, r)
	check("rapor: değerler", r:find("wave = 2", 1, true) ~= nil, r)
	check("rapor: scriptler", r:find("Tiles.LavaScript (Script)", 1, true) ~= nil, r)
	check("rapor: tıklanabilirler", r:find("Button.ClickDetector click", 1, true) ~= nil, r)
	check("rapor: senin değerlerin", r:find("your values: inround = true", 1, true) ~= nil, r)
	inround.Value, roundon.Value = false, false
	mock.advance(1)
	check("tablo: 1 / 5", guiHas("1 / 5 spied"))
	play("Lava Forecast", 8)
	check("aynı oyunu bi daha spy'lamıyor", saved()["Lava Forecast"].report == r)
	check("son round'larda: Spied before", guiHas("Spied before"))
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

test("zaman çizelgesi ve oyun dosyası", function()
	local map = mk("Model", "Avalanche", workspace)
	play("Avalanche", 2, function()
		mk("Part", "emerald", map)
		local flag = mk("BoolValue", "dohighlight", map, { Value = false })
		mock.advance(5)
		flag.Value = true
		for i = 1, 5 do mk("Part", "rock", map) end
		mock.advance(2)
		check("dosya round ortasında yazıldı", mock.files["QustahSpy/Avalanche.txt"] ~= nil)
	end)
	local t = saved()["Avalanche"] and saved()["Avalanche"].timeline or ""
	check("çizelge: emerald saniyesiyle", t:find("s  %+ emerald %(Part%)") ~= nil, t)
	check("çizelge: değer değişimi", t:find("dohighlight = true", 1, true) ~= nil, t)
	check("çizelge: tekrar edenler sayılıyor (x5)", t:find("rock (Part) (x5)", 1, true) ~= nil, t)
	local file = mock.files["QustahSpy/Avalanche.txt"] or ""
	check("oyun dosyasında rapor + çizelge", file:find("== Avalanche", 1, true) ~= nil and file:find("-- timeline --", 1, true) ~= nil)
	check("son round'larda: Spied + timeline", guiHas("Spied + timeline"))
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
	local before = mock.files["QustahSpy/spied.json"]
	play("Lava Forecast", 8)
	check("kayıttan hatırladı, tekrar spy'lamadı", mock.files["QustahSpy/spied.json"] == before)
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
	check("Copy all beş raporu kopyaladı", mock.clipboard and select(2, mock.clipboard:gsub("\n== ", "")) == 4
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
