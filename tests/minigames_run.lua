-- QustahMinigames in the mock Roblox with the real UI lib: builds each game's map around the player, switches its helper
-- on and checks what it draws, then that switching off and unloading leave nothing behind.
-- Usage: texlua minigames_run.lua <QustahMinigames.lua converted to Lua 5.3> <qustah-ui-lib.lua converted> <QustahMinigames.lua source>
local HERE = arg[0]:match("(.*/)") or "./"
package.path = HERE .. "?.lua;" .. package.path
local HUB, LIB, SOURCE = arg[1], arg[2], arg[3]

local mock = dofile(HERE .. "mock.lua")
local V3 = Vector3.new

----- Minimal test framework -----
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
	io.write(("[minigames] %d geçti, %d kaldı\n"):format(results.pass, results.fail))
	for _, r in ipairs(results.list) do
		if not r.ok then io.write("  FAIL ", r.name, "\n         ", tostring(r.detail), "\n") end
	end
	os.exit(results.fail == 0 and 0 or 1)
end

----- Static: the main chunk's locals -----
-- Luau allows 200 locals in a function and the main chunk counts; past that the script does not load at all.
test("ana gövdede 200 local sınırı", function()
	local f = assert(io.open(SOURCE)) local src = f:read("a") f:close()
	local n, inTA, prev = 0, false, ""
	for line in (src .. "\n"):gmatch("(.-)\n") do
		-- (Target Assist's block runs alone, in its own place: its locals are gone before da minigames' start)
		if line:match("^if game%.PlaceId == 12946369250 then") then inTA = true end
		if inTA and line == "end" and prev == "    return" then inTA = false end
		prev = line
		local names = not inTA and (line:match("^local function (%w+)") or line:match("^local ([%w_, ]+)"))
		if names then
			for name in names:gmatch("[%w_]+") do n = n + 1 end
		end
	end
	check("ana gövde 150 local altında (" .. n .. ")", n < 150, n)
end)

----- World -----
mock.game.__p.PlaceId = 277751860
local me = mock.player("Me", V3(0, 5, 0), { silent = true })
mock.folder("PlayerGui", me, "PlayerGui")
mock.PS.__p.LocalPlayer = me
for i, name in ipairs({ "Kaan", "Mert", "Zeynep", "Arda" }) do
	local p = mock.player(name, V3(i * 10, 5, 0))
	if not p.Character:FindFirstChild("Head") then mock.part("Head", V3(i * 10, 7, 0), p.Character) end
end
local root = me.Character.HumanoidRootPart
local Players = game:GetService("Players")

mock.httpRoutes["qustah-ui-lib.lua"] = (function() local f = assert(io.open(LIB)) local s = f:read("a") f:close() return s end)()
test("hub yükleniyor", function() assert(loadfile(HUB))() end)
mock.advance(3)
local W = mock.genv.QustahMinigames
check("pencere açıldı", W ~= nil)
if not W then finish() end
check("yüklenirken hata yok", #mock.errors == 0, table.concat(mock.errors, "\n"))
do -- the hitbox starts off (the switch's default) and draws nothing until it is turned on
	local boxes = 0
	for _, d in ipairs(game:GetDescendants()) do if d.Name == "QustahHitbox" then boxes = boxes + 1 end end
	check("Hitbox: açılışta kapalı, kutu yok", Players.Kaan.Character.HumanoidRootPart.Size.X < 5 and boxes == 0, boxes)
end
W:SetFlag("enabled", false) -- (the hitbox boxes would count as marks below)
mock.advance(1)

----- Helpers -----
local function mk(class, name, parent, props)
	local o = Instance.new(class)
	o.Name = name
	for k, v in pairs(props or {}) do o[k] = v end
	o.Parent = parent
	return o
end
-- a game's map with a floor big enough to have you inside it; parented by the caller once filled
local function map(name)
	local m = mk("Model", name, nil)
	mk("Part", "Floor", m, { Size = V3(300, 60, 300), Position = root.Position })
	return m
end
-- what is drawn on a target: "box", "highlight", "label" (a BillboardGui), "line" (a Beam to it)
local function drawn(target)
	local on = {}
	for _, d in ipairs(game:GetDescendants()) do
		if d.ClassName == "BoxHandleAdornment" and d.Adornee == target then on.box = d end
		if d.ClassName == "Highlight" and d.Adornee == target then on.highlight = d end
		if d.ClassName == "BillboardGui" and d.Adornee == target then on.label = d end
		if d.ClassName == "Beam" and d.Attachment1 and d.Attachment1.Parent == target then on.line = d end
	end
	return on
end
local function labelText(target)
	local tag = drawn(target).label
	local text = tag and tag:FindFirstChildWhichIsA("TextLabel")
	return text and text.Text
end
local function marksLeft()
	local n = 0
	for _, d in ipairs(game:GetDescendants()) do
		if d.ClassName == "BoxHandleAdornment" or d.ClassName == "Highlight" or d.ClassName == "Beam"
			or (d.ClassName == "BillboardGui" and d.Adornee) then
			n = n + 1
		end
	end
	return n
end
-- runs a game's test with its switch on, then switches it off, takes the map away and checks nothing is left
local function game_(key, title, fn)
	test(title, function()
		local made = {}
		local ok, err = pcall(fn, function(m) made[#made + 1] = m return m end)
		W:SetFlag(key, false)
		mock.advance(1)
		check(title .. ": kapatınca iz kalmıyor", marksLeft() == 0, marksLeft())
		for _, m in ipairs(made) do m:Destroy() end
		mock.advance(1)
		if not ok then error(err, 0) end
	end)
end

----- Games -----

game_("blocks", "Block Hunt", function(keep)
	local team = mk("StringValue", "team", me, { Value = "red" })
	local bh = keep(map("Block Hunt"))
	local blueFolder, redFolder = mk("Folder", "DroppedBlueBlocks", bh), mk("Folder", "DroppedRedBlocks", bh)
	local blue, red = mk("Part", "B", blueFolder), mk("Part", "R", redFolder)
	bh.Parent = workspace
	W:SetFlag("blocks", true)
	mock.advance(2)
	check("Block Hunt: rakip takımın bloğu kutulu", drawn(blue).box ~= nil)
	check("Block Hunt: kendi takımının bloğu kutusuz", drawn(red).box == nil)
	local late = mk("Part", "B2", blueFolder)
	mock.advance(1)
	check("Block Hunt: sonradan düşen blok da kutulu", drawn(late).box ~= nil)
	blue:Destroy()
	mock.advance(1)
	check("Block Hunt: alınan bloğun kutusu gidiyor", drawn(blue).box == nil and marksLeft() == 1, marksLeft())
	team:Destroy()
end)

local function find(root, pred)
	for _, d in ipairs(root:GetDescendants()) do if pred(d) then return d end end
end
test("Settings › Interface: bildirim Behaviour'da, Reset look + Unload basılı tutmalı", function()
	local toasts = W.flags.startToasts
	local section = toasts and toasts.Row and toasts.Row.Parent
	local function button(word)
		local text = section and find(section, function(d) return d:IsA("TextLabel") and d.Text == word end)
		return text and text:FindFirstAncestorWhichIsA("TextButton"), text
	end
	local reset, resetText = button("Reset look")
	local unload = button("Unload")
	local actionsRow
	for _, child in ipairs(section and section:GetChildren() or {}) do
		if resetText and resetText:IsDescendantOf(child) then actionsRow = child end
	end
	check("Reset look ve Unload aynı satırda, bildirim satırı onlardan önce", actionsRow ~= nil and unload and unload:IsDescendantOf(actionsRow)
		and toasts.Row.LayoutOrder < actionsRow.LayoutOrder)
	check("Reset layout yok", button("Reset layout") == nil)
	check("ayrı Notifications kartı ve Style'da ikinci reset yok", find(W.gui, function(d) return d:IsA("TextLabel") and d.Text == "Notifications" end) == nil
		and find(W.gui, function(d) return d:IsA("TextLabel") and d.Text == "Reset look" and d:FindFirstAncestor("Section_Style") ~= nil end) == nil)
	unload.Activated:Fire()
	mock.advance(0.5)
	check("Unload tek tıkla kapatmıyor, onay penceresi de yok", W.gui.Parent ~= nil and W._dialog == nil)
	-- Reset look: a tap does nothing, half a second held puts the look back (no dialog)
	W:SetFlag("__ui_corners", "Sharp")
	reset.Activated:Fire()
	mock.advance(0.3)
	check("Reset look tek tıkla bir şey yapmıyor", W.Flags.__ui_corners == "Sharp" and W._dialog == nil, tostring(W.Flags.__ui_corners))
	local press = { UserInputType = Enum.UserInputType.MouseButton1, UserInputState = Enum.UserInputState.Begin, Position = Vector3.new(0, 0, 0) }
	reset.InputBegan:Fire(press)
	mock.advance(0.7)
	check("0.5 sn basılı tutunca görünüm sıfırlanıyor", W.Flags.__ui_corners ~= "Sharp" and W._dialog == nil, tostring(W.Flags.__ui_corners))
	reset.InputEnded:Fire(press)
	mock.advance(0.3)
end)

test("Settings › Notifications: oyun başlama bildirimi kapatılabiliyor", function()
	local started = 0
	local original = W.Notify
	W.Notify = function(self, opts)
		if type(opts) == "table" and opts.Content == "Started" then started = started + 1 end
		return original(self, opts)
	end
	local function play()
		local bh = map("Block Hunt")
		bh.Parent = workspace
		W:SetFlag("blocks", true)
		mock.advance(2)
		W:SetFlag("blocks", false)
		bh:Destroy()
		mock.advance(1)
	end
	play()
	check("açıkken 'Started' geliyor", started == 1, started)
	W:SetFlag("startToasts", false)
	play()
	check("kapalıyken gelmiyor", started == 1, started)
	W:SetFlag("startToasts", true)
	W.Notify = nil -- (back to the window's own method)
end)

game_("mines", "Minefield March", function(keep)
	local mm = keep(map("Minefield March"))
	local mine = mk("Part", "Mine", mk("Folder", "mines", mk("Model", "map", mm)), { Transparency = 1, LocalTransparencyModifier = 0 })
	mm.Parent = workspace
	W:SetFlag("mines", true)
	mock.advance(2)
	check("Minefield: mayın görünür", mine.Transparency == 0, mine.Transparency)
	check("Minefield: üstüne kutu çizilmiyor", drawn(mine).box == nil)
	W:SetFlag("mines", false)
	mock.advance(1)
	check("Minefield: kapatınca eski şeffaflık", mine.Transparency == 1, mine.Transparency)
end)

game_("balloon", "Balloon Platoon", function(keep)
	local room = mk("IntValue", "RoomNumber", me.Character, { Value = 1 })
	local bp = keep(map("Balloon Platoon"))
	local function area(name, color)
		local e = mk("Model", name, bp)
		local colour = mk("StringValue", "colour", e, { Value = color })
		local bloons = mk("Folder", "Bloons", e)
		for _, c in ipairs({ "Green", "Teal", "Magenta", "Yellow", "Blue", "Red" }) do
			mk("Part", c, bloons, { Position = root.Position + V3(0, 10, -20) })
		end
		return colour
	end
	local colour = area("E1", "Yellow")
	area("E2", "")
	bp.Parent = workspace
	local function panel(text)
		for _, d in ipairs(game:GetDescendants()) do if d.ClassName == "TextLabel" and d.Text == text and d.TextSize == 22 then return true end end
		return false
	end
	W:SetFlag("balloon", true)
	mock.advance(1)
	check("Balloon: kendi alanının rengi (E1, Yellow)", panel("Yellow"))
	colour.Value = "Red"
	mock.advance(0.1)
	check("Balloon: renk değişince hemen güncelleniyor", panel("Red"))
	local bloons = bp.E1.Bloons
	local secondRed = mk("Part", "Red", bloons, { Position = root.Position + V3(5, 10, -20) })
	mock.advance(1)
	check("Balloon: çağrılan renkteki bütün balonlar parlıyor", drawn(bloons.Red).highlight ~= nil and drawn(secondRed).highlight ~= nil
		and drawn(bloons.Blue).highlight == nil)
	colour.Value = ""
	mock.advance(1)
	check("Balloon: renk boşken bekliyor", panel("Waiting for color"))
	check("Balloon: renk yokken parlayan yok", drawn(secondRed).highlight == nil)
	room:Destroy()
end)

game_("ring", "Ring Diver", function(keep)
	local rd = keep(map("Ring Diver"))
	local rings = mk("Folder", "Rings", rd)
	local gold = mk("Part", "RingGold", rings, { Transparency = 1 })
	local plain = mk("Part", "Ring", rings, { Transparency = 1 })
	rd.Parent = workspace
	W:SetFlag("ring", true)
	mock.advance(2)
	check("Ring Diver: altın halka görünür (kutu yok)", gold.Transparency == 0 and drawn(gold).box == nil)
	check("Ring Diver: normal halkaya dokunmuyor", plain.Transparency == 1)
	local late = mk("Model", "RingGold", rings)
	local edge = mk("Part", "Edge", late, { Transparency = 0.8 })
	mock.advance(1)
	check("Ring Diver: sonradan gelen halkanın parçaları da görünür", edge.Transparency == 0)
	W:SetFlag("ring", false)
	mock.advance(1)
	check("Ring Diver: kapatınca eski şeffaflık", gold.Transparency == 1 and edge.Transparency == 0.8)
end)

game_("hide", "Hide Hunt", function(keep)
	local hh = keep(map("Hide Hunt"))
	mk("StringValue", "Me", mk("Folder", "Seekers", hh), { Value = me.Name })
	local listed = mk("ObjectValue", "Hider", mk("Folder", "Hiders", hh), { Value = Players:FindFirstChild("Kaan") })
	hh.Parent = workspace
	W:SetFlag("hide", true)
	mock.advance(2)
	local kaan = Players:FindFirstChild("Kaan").Character
	check("Hide Hunt: listedeki saklanan parlıyor", drawn(kaan).highlight ~= nil)
	check("Hide Hunt: diğerleri parlamıyor", drawn(Players:FindFirstChild("Mert").Character).highlight == nil)
	check("Hide Hunt: başında mesafe", labelText(kaan.Head) == "10 st", labelText(kaan.Head))
	check("Hide Hunt: en yakın saklanana çizgi", drawn(kaan.Head).line ~= nil)
	listed:Destroy()
	mock.advance(1)
	check("Hide Hunt: liste boşsa seeker olmayan herkes", drawn(Players:FindFirstChild("Mert").Character).highlight ~= nil)
end)

game_("timestamp", "Timestamp Trace", function(keep)
	local tt = keep(map("Timestamp Trace"))
	local stands = mk("Folder", "stands", mk("Model", "Map1", tt))
	local function stand(name, offset, text)
		local m = mk("Model", name, stands)
		m.PrimaryPart = mk("Part", "Base", m, { Position = root.Position + offset })
		local timer = mk("Part", "timer", mk("Model", "Timer", m))
		return mk("TextLabel", "TextLabel", mk("SurfaceGui", "SurfaceGui", timer), { Text = text })
	end
	local mine = stand("Stand1", V3(100, 0, 0), "11.1")
	local theirs = stand("Stand2", V3(30, 0, 0), "22.2")
	tt.Parent = workspace
	-- the panel shows a stand's timer when a second label has its text
	local function shown(text)
		local n = 0
		for _, d in ipairs(game:GetDescendants()) do if d.ClassName == "TextLabel" and d.Text == text then n = n + 1 end end
		return n == 2
	end
	W:SetFlag("timestamp", true)
	mock.advance(1)
	check("Timestamp: başta en yakın stand", shown("22.2"))
	root.Position = root.Position + V3(98, 0, 0) -- you reach your own stand after the map came
	mock.advance(1)
	check("Timestamp: kendi standına gelince onu takip ediyor", shown("11.1") and not shown("22.2"))
	theirs.Text = "05.0" -- another player stops their timer
	mine.Text = "12.3"
	mock.advance(0.1)
	check("Timestamp: başkasının durdurması seninkini değiştirmiyor", shown("12.3") and not shown("05.0"))
	root.Position = root.Position - V3(98, 0, 0)
end)

game_("cake", "Cake Delivery", function(keep)
	local gui = mk("ScreenGui", "cakecount", me.PlayerGui)
	mk("TextLabel", "TextLabel", gui, { Text = "3" })
	local cd = keep(map("Cake Delivery"))
	local door3 = mk("Part", "Door3", cd)
	mk("TextLabel", "TextLabel", mk("SurfaceGui", "SurfaceGui", door3), { Text = "3" })
	local door4 = mk("Part", "Door4", cd)
	mk("TextLabel", "TextLabel", mk("SurfaceGui", "SurfaceGui", door4), { Text = "4" })
	cd.Parent = workspace
	W:SetFlag("cake", true)
	mock.advance(2)
	check("Cake: pastanın kapısı parlıyor + çizgi", drawn(door3).highlight ~= nil and drawn(door3).line ~= nil)
	check("Cake: diğer kapı parlamıyor", drawn(door4).highlight == nil)
	check("Cake: kapıda numara ve mesafe", (labelText(door3) or ""):match("^Door 3 · %d+ st$") ~= nil, labelText(door3))
	-- the cake in hand is a Tool named after its door: it wins over the counter
	local tool = mk("Tool", "4", me.Character)
	mock.advance(1)
	check("Cake: elindeki pastanın adından kapı (4)", drawn(door4).highlight ~= nil and drawn(door3).highlight == nil)
	gui:Destroy()
	tool:Destroy()
	mock.advance(1)
	check("Cake: pasta yokken kapı yok", drawn(door4).highlight == nil)
end)

game_("sprint", "Expedition Sprint", function(keep)
	local es = keep(map("Expedition Sprint"))
	local boosts = mk("Folder", "Sprint boosts", mk("Folder", "Important parts", mk("Model", "map", es)))
	local boost = mk("Part", "SpeedBoost", mk("Model", "Model", boosts), { Position = root.Position + V3(20, 0, 0) })
	local far = mk("Part", "SpeedBoost", mk("Model", "Model", boosts), { Position = root.Position + V3(40, 0, 0) })
	local deadly = mk("Part", "Part", mk("Folder", "Deadly parts", boosts.Parent))
	es.Parent = workspace
	W:SetFlag("sprint", true)
	mock.advance(2)
	check("Sprint: boost'lar parlıyor", drawn(boost).highlight ~= nil and drawn(far).highlight ~= nil)
	check("Sprint: en yakına çizgi + mesafe", drawn(boost).line ~= nil and drawn(far).line == nil and labelText(boost) == "Boost · 20 st", labelText(boost))
	check("Sprint: ölümcül parça işaretlenmiyor", drawn(deadly).highlight == nil)
	boost.Touched:Fire(root)
	mock.advance(0.2)
	check("Sprint: alınca hemen sonrakine geçiyor", drawn(far).line ~= nil and drawn(boost).line == nil and drawn(boost).highlight == nil)
	W:SetFlag("sprint", false)
	mock.advance(1)
	W:SetFlag("sprint", true)
	mock.advance(1)
	check("Sprint: yeniden açınca alınanlar sıfırlanıyor", drawn(boost).line ~= nil)
	-- with a finish: a boost you ran past (further from it than you) is left behind, the line goes ahead
	local goal = mk("Part", "Goal", mk("Model", "Goal", es), { Position = root.Position + V3(100, 0, 0) })
	local passed = mk("Part", "SpeedBoost", mk("Model", "Model", boosts), { Position = root.Position - V3(10, 0, 0) })
	mock.advance(1)
	check("Sprint: geçilen boost'a çizgi yok, öndekine var", drawn(passed).line == nil and drawn(passed).highlight == nil
		and drawn(boost).line ~= nil)
	boost.Touched:Fire(root)
	far.Touched:Fire(root)
	mock.advance(0.5)
	check("Sprint: boost kalmayınca çizgi bitişe", drawn(goal).line ~= nil and (labelText(goal) or ""):match("^Finish · ") ~= nil,
		labelText(goal))
end)

game_("forest", "Deforestation Dash", function(keep)
	local dd = keep(map("Deforestation Dash"))
	local function tree(name, hits)
		local t = mk("Model", name, dd)
		local trunk = mk("Part", "trunk", t)
		local value = mk("IntValue", "hitsleft", t, { Value = hits })
		return trunk, value
	end
	local red, redHits = tree("rtree", 8)
	local blue = tree("btree", 1)
	local gone = tree("btree", 0)
	dd.Parent = workspace
	W:SetFlag("forest", true)
	mock.advance(2)
	check("Forest: kırmızı ağaçta kalan vuruş", labelText(red) == "8 hits", labelText(red))
	check("Forest: mavi ağaç tekil", labelText(blue) == "1 hit", labelText(blue))
	check("Forest: devrilen ağaçta yazı yok", labelText(gone) == nil)
	redHits.Value = 5
	mock.advance(1)
	check("Forest: vurdukça sayı düşüyor", labelText(red) == "5 hits", labelText(red))
	-- Double hit: a swing of your axe touches your team's nearest tree once more
	local touched = {}
	firetouchinterest = function(a, b, state) touched[#touched + 1] = { a, b, state } end
	local team = mk("StringValue", "team", me, { Value = "red" })
	red.Position, blue.Position = root.Position + V3(3, 0, 0), root.Position + V3(2, 0, 0)
	local axe = mk("Tool", "Axe", me.Character)
	local handle = mk("Part", "Handle", axe, { Position = root.Position + V3(1, 0, 0) })
	W:SetFlag("forestDouble", true)
	mock.advance(1)
	axe.Activated:Fire()
	mock.advance(0.5)
	check("Forest: Double hit kendi takımının ağacına bir dokunuş daha", #touched == 2 and touched[1][1] == handle
		and touched[1][2] == red and touched[1][3] == 0 and touched[2][3] == 1, #touched)
	W:SetFlag("forestDouble", false)
	mock.advance(1)
	axe.Activated:Fire()
	mock.advance(0.5)
	check("Forest: kapalıyken ekstra dokunuş yok", #touched == 2, #touched)
	axe:Destroy() team:Destroy()
	firetouchinterest = nil
end)

game_("bomber", "Bomberblox", function(keep)
	local bb = keep(map("Bomberblox"))
	local tiles = mk("Model", "Tiles", bb)
	local bombs = {}
	for x = 1, 5 do
		for y = 1, 5 do
			local tile = mk("Model", x .. "," .. y, tiles)
			local model = mk("Model", "Bomb", tile)
			bombs[x .. "," .. y] = mk("Part", "Bomb", model, { Transparency = 1, Position = V3(x * 4, 1, y * 4) })
			mk("IntValue", "range", model, { Value = 2 })
		end
	end
	mk("Part", "Brick", tiles["3,4"])
	bb.Parent = workspace
	W:SetFlag("bomber", true)
	mock.advance(2)
	check("Bomber: bomba yokken işaret yok", drawn(bombs["3,3"]).box == nil)
	bombs["3,3"].Transparency = 0
	mock.advance(1)
	check("Bomber: bombanın karesi", drawn(bombs["3,3"]).box ~= nil)
	check("Bomber: menzil kadar (2) her yöne", drawn(bombs["1,3"]).box ~= nil and drawn(bombs["5,3"]).box ~= nil and drawn(bombs["3,1"]).box ~= nil)
	check("Bomber: tuğla patlamayı durduruyor", drawn(bombs["3,4"]).box ~= nil and drawn(bombs["3,5"]).box == nil)
	check("Bomber: çapraz güvenli", drawn(bombs["4,4"]).box == nil)
	bombs["3,3"].Transparency = 1
	mock.advance(1)
	check("Bomber: patlayınca işaret gidiyor", drawn(bombs["3,3"]).box == nil)
end)

game_("mine", "Blast Mining", function(keep)
	local clicks = 0
	mousemoveabs = function() return true end
	mouse1click = function() clicks = clicks + 1 return true end
	local bm = keep(map("Blast Mining"))
	local spots = mk("Folder", "Spots", bm)
	local spot = mk("Model", "Spot3", spots)
	mk("Part", "Area", spot, { Position = root.Position + V3(200, 0, 0) })
	local near = mk("Model", "Spot4", spots)
	mk("Part", "Area", near, { Position = root.Position })
	bm.Parent = workspace
	local ref = mk("ObjectValue", "SpotRef", me.Character, { Value = spot })
	W:SetFlag("mine", true)
	mock.advance(1)
	check("Mine: kaya yokken tıklamıyor", clicks == 0, clicks)
	mk("Part", "Rock", mk("Model", "Rock", near), { Position = root.Position + V3(0, 10, -20) })
	mock.advance(1)
	check("Mine: başkasının spot'undaki kayaya tıklamıyor (SpotRef)", clicks == 0, clicks)
	local rock = mk("Model", "Rock", spot)
	mk("Part", "Rock", rock, { Position = root.Position + V3(0, 10, -20) })
	mock.advance(3)
	check("Mine: kendi kayana en fazla 5 tık", clicks == 5, clicks)
	rock:Destroy()
	local bomb = mk("Model", "Bomb", spot)
	mk("Part", "Handle", bomb)
	local before = clicks
	mock.advance(1)
	check("Mine: bomba varken bekliyor", clicks == before, clicks - before)
	bomb:Destroy()
	local nextRock = mk("Model", "Rock", spot)
	local nextPart = mk("Part", "Rock", nextRock, { Position = root.Position + V3(0, 10, -20) })
	mock.advance(0.1)
	check("Mine: yeni kaya gelince hemen tıklıyor", clicks == before + 1, clicks - before)
	nextPart.Transparency = 1
	mock.advance(1)
	check("Mine: kırılan kayaya bi daha tıklamıyor", clicks == before + 1, clicks - before)
	W:SetFlag("mine", false)
	mock.advance(1)
	before = clicks
	mock.advance(1)
	check("Mine: kapatınca tıklamıyor", clicks == before)
	mousemoveabs, mouse1click = nil, nil
	ref:Destroy()
end)

game_("karts", "Kooky Karts", function(keep)
	local kk = keep(map("Kooky Karts"))
	local traps = mk("Folder", "traps", mk("Folder", "walls", mk("Model", "track", kk)))
	local banana = mk("Part", "banana11", traps, { CanTouch = true, CanCollide = true })
	local fake = mk("Model", "fakeitembox4", traps)
	local fakePart = mk("Part", "box", fake, { CanTouch = true, CanCollide = true })
	kk.Parent = workspace
	W:SetFlag("karts", true)
	mock.advance(1)
	check("Karts: tuzaklar parlıyor", drawn(banana).highlight ~= nil and drawn(fake).highlight ~= nil)
	check("Karts: muz ve sahte kutu etkisiz", banana.CanTouch == false and banana.CanCollide == false and fakePart.CanTouch == false)
	W:SetFlag("karts_banana", false)
	mock.advance(1)
	check("Karts: muz kapatılınca geri geliyor, kutu etkisiz kalıyor", banana.CanTouch == true and banana.CanCollide == true
		and fakePart.CanTouch == false)
	W:SetFlag("karts_banana", true)
	W:SetFlag("karts", false)
	mock.advance(1)
	check("Karts: kapatınca hepsi eski haline", fakePart.CanTouch == true and fakePart.CanCollide == true)
end)

game_("gear", "Gear Battle", function(keep)
	local gb = keep(map("Gear Battle"))
	local ignore = mk("Folder", "ignore", mk("Model", "map", gb))
	local coil = mk("Part", "SpeedCoil", ignore)
	mk("TouchTransmitter", "TouchInterest", coil) mk("SpecialMesh", "Mesh", coil)
	-- the map's own folders in map.ignore (gearspawns, parts) and what shots leave there
	local rock = mk("Part", "Rock", mk("Model", "parts", ignore))
	local shot = mk("Part", "Projectile", ignore)
	mk("TouchTransmitter", "TouchInterest", shot)
	local effect = mk("Part", "effect", ignore)
	local strike = mk("Part", "Tactical Airstrike", ignore, { Position = root.Position + V3(80, 0, 0) })
	gb.Parent = workspace
	W:SetFlag("gear", true)
	mock.advance(2)
	check("Gear: eşyanın adı ve uzaklığı yazıyor", (labelText(coil) or ""):match("^Speed Coil · %d+ st$") ~= nil, labelText(coil))
	check("Gear: meshsiz, dokunmasız eşya da (adı boşluklu)", (labelText(strike) or ""):match("^Tactical Airstrike · ") ~= nil, labelText(strike))
	check("Gear: dekor, mermi, efekt işaretlenmiyor", drawn(rock).label == nil and drawn(shot).label == nil and drawn(effect).label == nil)
	check("Gear: en yakına çizgi", drawn(coil).line ~= nil and drawn(strike).line == nil)
end)

-- the overlay's ring (a CylinderHandleAdornment) and the text of the billboard on its anchor
local function tennisRing()
	for _, d in ipairs(game:GetDescendants()) do
		if d.ClassName == "CylinderHandleAdornment" then return d end
	end
end
local function tennisText()
	for _, d in ipairs(game:GetDescendants()) do
		if d.ClassName == "BillboardGui" and d.Adornee and d.Adornee.Name == "QustahTennis" then
			return d.Enabled and d:FindFirstChildWhichIsA("TextLabel").Text or nil
		end
	end
end

game_("tennis", "Tennis Turnover", function(keep)
	local tt = keep(map("Tennis Turnover"))
	local gameplay = mk("Model", "gameplay", mk("Model", "map", tt))
	local other = mk("Model", "court1", gameplay)
	mk("StringValue", "player", mk("Model", "p1", other), { Value = "Kaan" })
	local court = mk("Model", "court3", gameplay)
	mk("StringValue", "player", mk("Model", "p1", court), { Value = "Mert" })
	mk("StringValue", "player", mk("Model", "p2", court), { Value = "Me" })
	local target = mk("Vector3Value", "targetpos", court, { Value = V3(0, 0, 0) })
	local flight = mk("NumberValue", "timetotarget", court, { Value = 0 })
	local last = mk("StringValue", "lastphit", court, { Value = "" })
	tt.Parent = workspace
	W:SetFlag("tennis", true)
	mock.advance(1)
	check("Tennis: atış yokken halka yok", tennisRing() ~= nil and tennisRing().Visible == false)
	flight.Value, last.Value = 1.2, "Mert"
	target.Value = V3(20, 1, -40)
	mock.advance(0.2)
	local ring = tennisRing()
	check("Tennis: rakip vurunca düşeceği yerde halka", ring.Visible == true and (ring.CFrame.p - V3(20, 1, -40)).Magnitude < 0.01)
	local text = tennisText()
	check("Tennis: kalan saniye yazıyor (~1.0 s)", text == "1.0 s" or text == "0.9 s", text)
	mock.advance(0.6)
	check("Tennis: geri sayıyor", tennisText() == "0.4 s" or tennisText() == "0.3 s", tennisText())
	last.Value = "Me"
	target.Value = V3(-20, 1, 40)
	mock.advance(0.1)
	check("Tennis: kendi vuruşunda halka yok", ring.Visible == false and tennisText() == nil)
end)

game_("treach", "Treacherous Tiles", function(keep)
	local tr = keep(map("Treacherous Tiles"))
	local tiles = mk("Model", "Tiles", tr)
	local calm, sinking = mk("Model", "1", tiles), mk("Model", "2", tiles)
	mk("Part", "circlepart", calm, { Color = Color3.fromRGB(27, 42, 53) })
	local circle = mk("Part", "circlepart", sinking, { Color = Color3.fromRGB(27, 42, 53) })
	tr.Parent = workspace
	W:SetFlag("treach", true)
	mock.advance(1)
	check("Treacherous: uyarı yokken işaret yok", drawn(sinking).highlight == nil)
	circle.Color = Color3.fromRGB(170, 85, 0)
	mock.advance(1)
	check("Treacherous: batacak karo kırmızı", drawn(sinking).highlight ~= nil and drawn(calm).highlight == nil)
	circle.Color = Color3.fromRGB(27, 42, 53)
	mock.advance(1)
	check("Treacherous: uyarı bitince gidiyor", drawn(sinking).highlight == nil)
end)

game_("pressure", "High Pressure", function(keep)
	local hp = keep(map("High Pressure"))
	local wshks = mk("Model", "wshks", hp)
	local hole2, hole3 = mk("Model", "sh2", hp), mk("Model", "sh3", hp)
	mk("Part", "steamhole1", hole2) mk("Part", "steamhole1", hole3)
	hp.Parent = workspace
	W:SetFlag("pressure", true)
	mock.advance(1)
	check("High Pressure: buhar yokken işaret yok", drawn(hole2).highlight == nil)
	local zone = mk("Model", "sh2k", wshks)
	mk("Part", "Part", zone)
	mock.advance(1)
	check("High Pressure: buhar çıkan delik ve buhar kırmızı", drawn(hole2).highlight ~= nil and drawn(zone).highlight ~= nil
		and drawn(hole3).highlight == nil)
	zone:Destroy()
	mock.advance(1)
	check("High Pressure: buhar bitince gidiyor", drawn(hole2).highlight == nil)
end)

game_("pressed", "Hard-Pressed", function(keep)
	local hp = keep(map("Hard-Pressed"))
	local presses = mk("Model", "presses", mk("Model", "map", hp))
	local one, two, three = mk("Model", "press1", presses), mk("Model", "press2", presses), mk("Model", "press3", presses)
	for _, press in ipairs({ one, two, three }) do
		mk("Part", "Part", press)
		mk("BoolValue", "ready", press, { Value = true })
		mk("BoolValue", "kills", press, { Value = false })
	end
	one.kills.Value, one.ready.Value = true, false
	two.ready.Value = false
	hp.Parent = workspace
	W:SetFlag("pressed", true)
	mock.advance(1)
	local down, up = drawn(one).highlight, drawn(two).highlight
	check("Hard-Pressed: inen pres kırmızı", down ~= nil and down.FillColor.G < 0.5 and down.FillColor.R > 0.9)
	check("Hard-Pressed: kalkan pres işaretsiz (sadece inen)", up == nil)
	check("Hard-Pressed: hazır pres işaretsiz", drawn(three).highlight == nil)
end)

game_("crystal", "Crystal Clear", function(keep)
	local cc = keep(map("Crystal Clear"))
	local ogems, igems = mk("Model", "ogems", cc), mk("Model", "igems", cc)
	local hidden = mk("Part", "gem", ogems, { Transparency = 1 })
	mk("BoolValue", "isup", hidden, { Value = false })
	cc.Parent = workspace
	W:SetFlag("crystal", true)
	mock.advance(1)
	check("Crystal: kristal yokken işaret yok", drawn(hidden).highlight == nil)
	local near = mk("Part", "gem", igems, { Position = root.Position + V3(10, 0, 0) })
	mk("BoolValue", "isup", near, { Value = true })
	local far = mk("Part", "gem", igems, { Position = root.Position + V3(90, 0, 0) })
	mk("BoolValue", "isup", far, { Value = true })
	mock.advance(1)
	check("Crystal: çıkan kristaller parlıyor", drawn(near).highlight ~= nil and drawn(far).highlight ~= nil)
	check("Crystal: en yakına çizgi ve uzaklık", drawn(near).line ~= nil and labelText(near) == "Crystal · 10 st", labelText(near))
	near.isup.Value = false
	far.isup.Value = false
	mock.advance(1)
	check("Crystal: biri alınınca (isup false) gidiyor", drawn(near).highlight == nil and drawn(far).line == nil)
end)

game_("cola", "Desert Dehydration", function(keep)
	local dd = keep(map("Desert Dehydration"))
	local folder = mk("Model", "bloxycolas", dd)
	local keepPart = mk("Part", "mkeep", folder, { Transparency = 1 })
	local can = mk("Tool", "BloxyCola", folder)
	local handle = mk("Part", "Handle", can, { Position = root.Position + V3(0, 0, 30) })
	dd.Parent = workspace
	W:SetFlag("cola", true)
	mock.advance(1)
	check("Desert: kola parlıyor + çizgi", drawn(handle).highlight ~= nil and drawn(handle).line ~= nil)
	check("Desert: haritanın mkeep parçası kola sayılmıyor", drawn(keepPart).highlight == nil)
	local backpack = me:FindFirstChildOfClass("Backpack") or mk("Backpack", "Backpack", me)
	local mine = mk("Tool", "BloxyCola", backpack)
	mock.advance(1)
	check("Desert: kola alınca işaret gidiyor", drawn(handle).highlight == nil and drawn(handle).line == nil)
	mine:Destroy()
	-- one dropped in the workspace is on the ground too; one in another player's hands is not
	can.Parent = nil
	local thief = mock.player("Thief", V3(0, 5, 60), { silent = true })
	local held = mk("Tool", "BloxyCola", thief.Character)
	local heldHandle = mk("Part", "Handle", held, { Position = V3(0, 5, 60) })
	local dropped = mk("Tool", "BloxyCola", workspace)
	local droppedHandle = mk("Part", "Handle", dropped, { Position = root.Position + V3(0, 0, 40) })
	mock.advance(1)
	check("Desert: yere düşen kola parlıyor + çizgi", drawn(droppedHandle).highlight ~= nil and drawn(droppedHandle).line ~= nil)
	check("Desert: başkasının elindeki kola gösterilmiyor", drawn(heldHandle).highlight == nil)
	held:Destroy()
	dropped:Destroy()
end)

-- the path line of a bullet: the Beam whose first attachment sits on it
local function pathOf(bullet)
	for _, d in ipairs(game:GetDescendants()) do
		if d.ClassName == "Beam" and d.Attachment0 and d.Attachment0.Parent == bullet then return d end
	end
end

game_("bullets", "Bullet Evasion", function(keep)
	local be = keep(map("Bullet Evasion"))
	local ring = mk("Model", "bulletring1", mk("Model", "bulletrings", be))
	mk("Part", "middle", ring, { Position = root.Position })
	local folder = mk("Model", "bullets", be)
	local bullet = mk("Part", "bullet", folder, { Position = root.Position + V3(0, 0, 10) })
	be.Parent = workspace
	W:SetFlag("bullets", true)
	mock.advance(1)
	local path = pathOf(bullet)
	check("Bullet: mermiye çizgi", path ~= nil)
	local ahead = path and path.Attachment1.Position - bullet.Position
	check("Bullet: durağanken halkadan dışarı doğru", ahead and ahead.Unit.Z > 0.99, ahead)
	for _ = 1, 5 do
		bullet.Position = bullet.Position + V3(1, 0, 0)
		mock.advance(1 / 30)
	end
	ahead = path and path.Attachment1.Position - bullet.Position
	check("Bullet: hareket edince gittiği yöne", ahead and ahead.Unit.X > 0.99, ahead)
	bullet:Destroy()
	mock.advance(0.1)
	check("Bullet: giden merminin çizgisi gidiyor", marksLeft() == 0, marksLeft())
end)

game_("dryer", "Blow Dryer Battle", function(keep)
	local bd = keep(map("Blow Dryer Battle"))
	bd.Parent = workspace
	W:SetFlag("dryer", true)
	mock.advance(1)
	local push = mk("BodyVelocity", "Push", root)
	root.AssemblyLinearVelocity = V3(100, 30, 0)
	mock.advance(1 / 30)
	local v = root.AssemblyLinearVelocity
	check("Dryer: itme objesi siliniyor", push.Parent == nil)
	check("Dryer: yan hız %20'ye iniyor, düşey kalıyor", math.abs(v.X - 37.6) < 0.01 and v.Y == 30, v)
	root.AssemblyLinearVelocity = V3(10, 0, 0)
	mock.advance(1 / 30)
	check("Dryer: yürüme hızına dokunmuyor", root.AssemblyLinearVelocity.X == 10)
	W:SetFlag("dryerKeep", 100)
	root.AssemblyLinearVelocity = V3(100, 0, 0)
	mock.advance(1 / 30)
	check("Dryer: %100'de hiçbir şey kesilmiyor", root.AssemblyLinearVelocity.X == 100)
	W:SetFlag("dryerKeep", 20)
	root.AssemblyLinearVelocity = V3(0, 0, 0)
end)

game_("rhythm", "Rampant Rhythms", function(keep)
	local rr = keep(map("Rampant Rhythms"))
	mk("RemoteEvent", "SubmitResult", rr)
	local hadInround = me:FindFirstChild("inround")
	local inround = hadInround or mk("BoolValue", "inround", me, { Value = false })
	rr.Parent = workspace
	W:SetFlag("rhythmScore", 1000)
	W:SetFlag("rhythm", true)
	mock.advance(1)
	check("Rhythm: round dışında göndermiyor", #mock.remotesSince(0, "SubmitResult") == 0)
	local t0 = mock.now
	inround.Value = true
	mock.advance(2.1)
	local sent = mock.remotesSince(t0, "SubmitResult")
	local score = sent[1] and sent[1].args[1]
	check("Rhythm: round'dayken skoru yarım saniyede bir gönderiyor", #sent >= 4 and #sent <= 5, #sent)
	check("Rhythm: skor seçilenin ±25'i, hep aynı", type(score) == "number" and math.abs(score - 1000) <= 25
		and sent[#sent].args[1] == score, score)
	inround.Value = false
	local t1 = mock.now
	mock.advance(1.5)
	check("Rhythm: round bitince duruyor", #mock.remotesSince(t1 + 0.01, "SubmitResult") == 0)
	-- the best score ever is the ceiling, the random few points included
	W:SetFlag("rhythmScore", 1395)
	W:SetFlag("rhythm", false)
	mock.advance(1)
	W:SetFlag("rhythm", true)
	mock.advance(1)
	local highest = 0
	for _ = 1, 20 do
		local t2 = mock.now
		inround.Value = true
		mock.advance(0.6)
		local fired = mock.remotesSince(t2, "SubmitResult")
		if fired[1] then highest = math.max(highest, fired[1].args[1]) end
		inround.Value = false
		W:SetFlag("rhythm", false)
		mock.advance(0.6)
		W:SetFlag("rhythm", true)
		mock.advance(0.6)
	end
	check("Rhythm: skor hiçbir zaman 1395'i geçmiyor", highest > 1300 and highest <= 1395, highest)
	W:SetFlag("rhythmScore", 950)
	if not hadInround then inround:Destroy() end
end)

game_("eagle", "Eagle Observation", function(keep)
	local function shows(text)
		for _, d in ipairs(game:GetDescendants()) do if d.ClassName == "TextLabel" and d.Text == text then return true end end
		return false
	end
	local pressed = 0
	keypress = function(code) if code == 0x20 then pressed = pressed + 1 end return true end
	keyrelease = function() return true end
	local eo = keep(map("Eagle Observation"))
	local running = mk("BoolValue", "running", eo, { Value = false })
	local count = mk("TextLabel", "Count", mk("SurfaceGui", "SGUI", mk("Part", "Counter", eo)), { Text = "0" })
	eo.Parent = workspace
	W:SetFlag("eagle", true)
	mock.advance(1)
	running.Value = true
	local function fly(wings)
		local animal = Instance.new("Model")
		animal.Name = "Clone"
		local body = mk("Part", "Body", animal)
		if wings then mk("Part", "RightWing", body) end
		animal.Parent = eo
		mock.advance(0.2)
		animal:Destroy()
	end
	fly(true) fly(true) fly(false) fly(true)
	count.Text = "3"
	mock.advance(1)
	check("Eagle: kartalları sayıyor, kurtları değil (3)", shows("Eagles: 3 · ur count 3"))
	check("Eagle: kartal başına bir Space, kurtta yok", pressed == 3, pressed)
	W:SetFlag("eagle", false)
	mock.advance(0.5)
	fly(true)
	check("Eagle: kapalıyken basmıyor", pressed == 3, pressed)
	keypress, keyrelease = nil, nil
end)

game_("castle", "Castle Clash", function(keep)
	local cc = keep(map("Castle Clash"))
	local red, blue = mk("BoolValue", "teamred", cc), mk("BoolValue", "teamblue", cc)
	for _, name in ipairs({ "Me", "Kaan" }) do mk("BoolValue", name, red, { Value = true }) end
	for _, name in ipairs({ "Mert", "Zeynep" }) do mk("BoolValue", name, blue, { Value = true }) end
	cc.Parent = workspace
	W:SetFlag("castle", true)
	mock.advance(1)
	local kaan, mert = Players.Kaan.Character, Players.Mert.Character
	local mate, enemy = drawn(kaan).highlight, drawn(mert).highlight
	check("Team ESP: rakip kırmızı", enemy ~= nil and enemy.FillColor.R > 0.9 and enemy.FillColor.B < 0.5)
	check("Team ESP: takım arkadaşı mavi", mate ~= nil and mate.FillColor.B > 0.9 and mate.FillColor.R < 0.5)
	check("Team ESP: kendine işaret yok, takımsız oyuncu işaretsiz", drawn(me.Character).highlight == nil
		and drawn(Players.Arda.Character).highlight == nil)
	blue.Mert.Value = false
	mock.advance(1)
	check("Team ESP: elenen rakip gidiyor", drawn(mert).highlight == nil)
	W:SetFlag("castle", false)
	mock.advance(1)
	check("Team ESP: kapatınca hepsi gidiyor", drawn(kaan).highlight == nil and drawn(Players.Zeynep.Character).highlight == nil)
end)

game_("jugg", "Juggernaut", function(keep)
	local jg = keep(map("Juggernaut"))
	local frame = mk("Frame", "Frame", mk("ScreenGui", "JugHealthGUI", me.PlayerGui))
	local label = mk("TextLabel", "Label", frame, { Text = "TheSteelEagle" })
	mk("TextLabel", "Health", frame, { Text = "2078" })
	jg.Parent = workspace
	W:SetFlag("jugg", true)
	mock.advance(1)
	check("Juggernaut: seçilmeden kimse işaretsiz", drawn(Players.Mert.Character).highlight == nil)
	label.Text = "Mert"
	mock.advance(1)
	local mert = Players.Mert.Character
	check("Juggernaut: can barındaki oyuncu kırmızı", drawn(mert).highlight ~= nil and drawn(Players.Kaan.Character).highlight == nil)
	check("Juggernaut: canı ve mesafesi yazıyor", (labelText(mert.Head) or ""):match("^Juggernaut · 2078 HP · %d+ st$") ~= nil,
		labelText(mert.Head))
	label.Text = "Me"
	mock.advance(1)
	check("Juggernaut: sen seçilince kimse işaretlenmiyor", drawn(mert).highlight == nil)
	W:SetFlag("jugg", false)
	frame.Parent:Destroy()
end)

game_("freeze", "Freeze Affray", function(keep)
	local fa = keep(map("Freeze Affray"))
	local red, blue = mk("BoolValue", "teamred", fa), mk("BoolValue", "teamblue", fa)
	for _, name in ipairs({ "Me", "Kaan" }) do mk("BoolValue", name, red, { Value = true }) end
	mk("BoolValue", "Mert", blue, { Value = true })
	red.Kaan.Value = false
	fa.Parent = workspace
	W:SetFlag("freeze", true)
	mock.advance(1)
	local iced = drawn(Players.Kaan.Character).highlight
	check("Freeze: donmuş takım arkadaşı turuncu + Frozen", iced ~= nil and iced.FillColor.G > 0.4 and iced.FillColor.B < 0.3
		and (labelText(Players.Kaan.Character.Head) or ""):find("^Frozen") ~= nil, labelText(Players.Kaan.Character.Head))
	check("Freeze: rakip kırmızı", drawn(Players.Mert.Character).highlight ~= nil)
	W:SetFlag("freeze", false)
end)

game_("lanes", "Lane Jumping", function(keep)
	local lj = keep(map("Lane Jumping"))
	local cars = mk("Model", "carspawns", lj)
	local spawner = mk("Part", "carspawn", cars, { CanTouch = true, CanCollide = true })
	local old = mk("Part", "car3", cars, { CanTouch = true, CanCollide = true })
	local goal = mk("Part", "Goal", mk("Model", "Goal", lj), { Position = root.Position + V3(0, 0, 200) })
	lj.Parent = workspace
	W:SetFlag("lanes", true)
	mock.advance(1)
	check("Lane: var olan araba geçirgen", old.CanTouch == false and old.CanCollide == false)
	check("Lane: araba çıkarıcıya dokunmuyor", spawner.CanTouch == true)
	check("Lane: bitişe çizgi", drawn(goal).line ~= nil)
	local fresh = mk("Part", "car5", cars, { CanTouch = true, CanCollide = true })
	mock.advance(0.05)
	check("Lane: yeni gelen araba anında geçirgen", fresh.CanTouch == false and fresh.CanCollide == false)
	W:SetFlag("lanes", false)
	mock.advance(1)
	check("Lane: kapatınca arabalar eski haline", old.CanTouch == true and fresh.CanCollide == true and drawn(goal).line == nil)
end)

game_("train", "Train Trouble", function(keep)
	local function shows(text)
		for _, d in ipairs(game:GetDescendants()) do if d.ClassName == "TextLabel" and d.Text == text then return true end end
		return false
	end
	local lighting = game:GetService("Lighting")
	lighting.FogEnd, lighting.FogStart = 120, 10
	local tt = keep(map("Train Trouble"))
	tt.Parent = workspace
	W:SetFlag("train", true)
	mock.advance(1)
	check("Train: direk yokken", shows("No posts"))
	mock.advance(0.3) -- (between two passes)
	local post = Instance.new("Model")
	post.Name = "leftpost"
	mk("Part", "Pole", post, { Position = root.Position + V3(0, 0, -60) })
	post.Parent = tt
	mock.advance(0.05)
	check("Train: direk eklendiği an parlıyor (bir sonraki turu beklemeden)", drawn(post).highlight ~= nil)
	check("Train: hangi taraf ve mesafe yazıyor", labelText(post.Pole) == "Left post · 60 st", labelText(post.Pole))
	check("Train: sola gelen direk = sağa kaç", shows("Post on da left, go right!"))
	check("Train: sis kapalıyken dokunmuyor", lighting.FogEnd == 120)
	W:SetFlag("trainFog", true)
	mock.advance(1)
	check("Train: No fog sisi kaldırıyor", lighting.FogEnd >= 100000)
	post:Destroy()
	mock.advance(1)
	check("Train: geçen direğin işareti gidiyor", shows("No posts"))
	W:SetFlag("trainFog", false)
	mock.advance(1)
	check("Train: No fog kapatınca sis geri", lighting.FogEnd == 120 and lighting.FogStart == 10)
	W:SetFlag("trainFog", true)
	mock.advance(1)
	tt.Parent = nil
	mock.advance(1)
	check("Train: harita gidince sis geri", lighting.FogEnd == 120)
	W:SetFlag("trainFog", false)
end)

game_("undead", "Undead Aboard", function(keep)
	local ua = keep(map("Undead Aboard"))
	local function zombie(at)
		local model = mk("Model", "Hostile", ua)
		local humanoid = mk("Humanoid", "Humanoid", model, { Health = 100 })
		local root = mk("Part", "HumanoidRootPart", model, { Position = at, Size = V3(2, 2, 1), Transparency = 1, CanCollide = true })
		mk("Motor6D", "Root", mk("Part", "LowerTorso", model))
		return model, root, humanoid
	end
	local one, root1, humanoid1 = zombie(V3(0, 5, 20))
	local two, root2 = zombie(V3(0, 5, 40))
	local spider = mk("Model", "spider", ua)
	mk("Humanoid", "NPC", spider)
	local spiderRoot = mk("Part", "HumanoidRootPart", spider, { Size = V3(2, 2, 1) })
	ua.Parent = workspace
	W:SetFlag("undeadSize", 12)
	W:SetFlag("undead", true)
	mock.advance(1)
	check("Undead: zombilerin root'u büyüyor (12)", root1.Size == V3(12, 12, 12) and root2.Size == V3(12, 12, 12))
	check("Undead: içinden geçiliyor, görünür", root1.CanCollide == false and root1.Transparency < 1)
	check("Undead: zombi olmayan NPC'ye dokunmuyor", spiderRoot.Size == V3(2, 2, 1))
	check("Undead: zombiler parlıyor, NPC parlamıyor", drawn(one).highlight ~= nil and drawn(two).highlight ~= nil
		and drawn(spider).highlight == nil)
	humanoid1.Health = 0
	mock.advance(1)
	check("Undead: ölen zombi eski haline", root1.Size == V3(2, 2, 1) and root1.CanCollide == true and root1.Transparency == 1)
	check("Undead: ölen zombi parlamıyor", drawn(one).highlight == nil)
	two.LowerTorso.Root:Destroy()
	mock.advance(1)
	check("Undead: dağılan zombi eski haline", root2.Size == V3(2, 2, 1))
	local three, root3 = zombie(V3(0, 5, 30))
	mock.advance(1)
	W:SetFlag("undead", false)
	mock.advance(1)
	check("Undead: kapatınca hepsi eski haline", root3.Size == V3(2, 2, 1) and root3.CanCollide == true)
end)

game_("pivot", "Pivot Paintings", function(keep)
	local pp = keep(map("Pivot Paintings"))
	local areas = mk("Model", "Areas", pp)
	local function area(name, offset)
		local tiles = mk("Model", "Tiles", mk("Model", "D2", mk("Model", name, areas)))
		local list = {}
		for i = 1, 4 do
			local tile = mk("Part", tostring(i), tiles, { Position = root.Position + offset + V3(i * 4, 0, 0) })
			mk("ClickDetector", "ClickDetector", tile)
			list[i] = mk("IntValue", "rotations", tile, { Value = ({ 1, 4, 2, 3 })[i] })
		end
		return list
	end
	local mine, far = area("1", V3(0, 0, 10)), area("2", V3(0, 0, 300))
	local clicks = 0
	local original = fireclickdetector
	fireclickdetector = function(detector)
		clicks = clicks + 1
		local turns = detector.Parent.rotations
		task.delay(0.05, function() turns.Value = turns.Value + 1 end) -- (the server turns it a moment later)
	end
	pp.Parent = workspace
	W:SetFlag("pivot", true)
	mock.advance(8)
	local solved = true
	for _, turns in ipairs(mine) do if turns.Value % 4 ~= 0 then solved = false end end
	check("Pivot: kendi alanındaki her karo düzeldi", solved, mine[1].Value .. " " .. mine[3].Value .. " " .. mine[4].Value)
	check("Pivot: gerektiği kadar tıkladı (3 + 2 + 1)", clicks == 6, clicks)
	check("Pivot: başka alana dokunmadı", far[1].Value == 1 and far[3].Value == 2)
	fireclickdetector = original
end)

game_("nudge", "Nudge and Budge", function(keep)
	local nb = keep(map("Nudge and Budge"))
	local running = mk("BoolValue", "running", nb, { Value = false })
	local bar = mk("ScreenGui", "BarGui", me.PlayerGui)
	local left = mk("TextButton", "Left", bar)
	local right = mk("TextButton", "Right", bar)
	local fired = {}
	getconnections = function(signal) return { { Fire = function() fired[#fired + 1] = signal end } } end
	nb.Parent = workspace
	W:SetFlag("nudgeRate", 10)
	W:SetFlag("nudge", true)
	mock.advance(1)
	check("Nudge: round başlamadan basmıyor", #fired == 0)
	running.Value = true
	mock.advance(2)
	local lefts, rights, order = 0, 0, {}
	for _, signal in ipairs(fired) do
		if signal == left.MouseButton1Down then lefts = lefts + 1 order[#order + 1] = "L" end
		if signal == right.MouseButton1Down then rights = rights + 1 order[#order + 1] = "R" end
	end
	check("Nudge: saniyede ~10 basış", lefts + rights >= 16 and lefts + rights <= 26, lefts + rights)
	check("Nudge: sırayla sol / sağ", table.concat(order):sub(1, 6) == "LRLRLR", table.concat(order):sub(1, 10))
	running.Value = false
	getconnections = nil
	bar:Destroy()
end)

game_("shark", "Sharkbait", function(keep)
	local sb = keep(map("Sharkbait"))
	local shark = mk("Part", "shark", sb, { Position = root.Position + V3(24, 0, 0) })
	sb.Parent = workspace
	W:SetFlag("shark", true)
	mock.advance(2)
	check("Sharkbait: köpekbalığı parlıyor", drawn(shark).highlight ~= nil)
	check("Sharkbait: mesafe yazısı", labelText(shark) == "Shark · 24 st", labelText(shark))
	local script = mk("LocalScript", "SharkScript", me.Character)
	mock.advance(1)
	check("Sharkbait: köpekbalığı sensen hiçbir şey yok", drawn(shark).highlight == nil and drawn(shark).label == nil)
	script:Destroy()
	-- your boat goes the picked share faster while you sit in it and it moves
	local boat = mk("Model", "boat_Me", mk("Model", "boats", sb))
	local seat = mk("Part", "Seat", boat, { Position = V3(0, 0, 0) })
	boat.PrimaryPart = seat
	local humanoid = me.Character:FindFirstChildOfClass("Humanoid")
	W:SetFlag("sharkBoost", 20)
	mock.advance(0.5)
	local before = seat.Position
	seat.AssemblyLinearVelocity = V3(30, 0, 0)
	mock.advance(1)
	check("Sharkbait: oturmuyorken tekneye dokunmuyor", seat.Position == before)
	humanoid.SeatPart = seat
	mock.advance(1)
	local moved = seat.Position - before
	check("Sharkbait: hız ayarı olmayan tekne %20 fazla itiliyor (1 sn: +6 st)", math.abs(moved.X - 6) < 0.5 and math.abs(moved.Z) < 0.01, moved)
	seat.AssemblyLinearVelocity = V3(0, 0, 0)
	humanoid.SeatPart = false
	mock.advance(0.5)
	-- a boat with a VehicleSeat and a mover: their own speed is raised, also when the game writes it again
	local fast = mk("Model", "boat_Me", sb.boats)
	boat:Destroy()
	local driver = mk("VehicleSeat", "Seat", fast, { MaxSpeed = 40 })
	local motor = mk("BodyVelocity", "Drive", mk("Part", "MainMotor1", fast), { Velocity = V3(10, 0, 0) })
	humanoid.SeatPart = driver
	mock.advance(0.5)
	check("Sharkbait: VehicleSeat hızı %20 artıyor (40 → 48)", math.abs(driver.MaxSpeed - 48) < 0.01, driver.MaxSpeed)
	check("Sharkbait: motorun hızı da %20 (10 → 12)", math.abs(motor.Velocity.X - 12) < 0.01, motor.Velocity)
	motor.Velocity = V3(0, 0, 20) -- (the game steers)
	mock.advance(0.1)
	check("Sharkbait: oyun yeni hız yazınca o da %20 artıyor (20 → 24)", math.abs(motor.Velocity.Z - 24) < 0.01, motor.Velocity)
	W:SetFlag("sharkBoost", 50)
	mock.advance(0.1)
	check("Sharkbait: slider değişince hemen (40 → 60)", math.abs(driver.MaxSpeed - 60) < 0.01, driver.MaxSpeed)
	humanoid.SeatPart = false
	mock.advance(0.1)
	check("Sharkbait: tekneden inince eski hızlar", driver.MaxSpeed == 40 and motor.Velocity == V3(0, 0, 20), driver.MaxSpeed)
	W:SetFlag("sharkBoost", 15)
end)

game_("emerald", "Manic Mining", function(keep)
	local mm = keep(map("Manic Mining"))
	mm.Parent = workspace
	W:SetFlag("emerald", true)
	mock.advance(1)
	local emerald = mk("Part", "emerald", mm) -- placed later, like the game's emplace script
	mock.advance(1)
	check("Manic Mining: zümrüt kutulu + çizgi", drawn(emerald).box ~= nil and drawn(emerald).line ~= nil)
	check("Manic Mining: mesafe yazısı", (labelText(emerald) or ""):match("^Emerald · %d+ st$") ~= nil, labelText(emerald))
end)

game_("fishing", "Fishing Frenzy", function(keep)
	local ff = keep(map("Fishing Frenzy"))
	local live = mk("Folder", "LiveFish", mk("Model", "Spot1", mk("Folder", "Spots", ff)))
	local fish, shark = mk("MeshPart", "Fish", live), mk("MeshPart", "Shark", live)
	ff.Parent = workspace
	W:SetFlag("fishing", true)
	mock.advance(2)
	check("Fishing: köpekbalığı silindi", shark.Parent == nil)
	check("Fishing: balık duruyor", fish.Parent == live)
end)

game_("dizzy", "Dizzying Decisions", function(keep)
	local dz = keep(map("Dizzying Decisions"))
	local plats = mk("Folder", "plats", mk("Model", "map", dz))
	local p1 = mk("Model", "P1", plats)
	local safe = mk("Part", "Part", p1)
	local p2 = mk("Model", "P2", plats)
	mk("Part", "Part", p2) mk("Part", "killCharacter", p2)
	dz.Parent = workspace
	W:SetFlag("dizzy", true)
	mock.advance(2)
	check("Dizzying: güvenli platform parlıyor + çizgi", drawn(p1).highlight ~= nil and drawn(safe).line ~= nil)
	check("Dizzying: tuzak platform parlamıyor", drawn(p2).highlight == nil)
	-- the real map: plat1-4 with a dohighlight value and a "middle" without one; the game shows the safe one (true), then
	-- spins the platforms and turns it off again
	p1:Destroy() p2:Destroy()
	local function plat(name, value)
		local m = mk("Model", name, plats)
		mk("Part", "Part", m)
		local flag = value ~= nil and mk("BoolValue", "dohighlight", m, { Value = value }) or nil
		return m, flag
	end
	local plat1, flag1 = plat("plat1", false)
	local plat2, flag2 = plat("plat2", false)
	local middle = plat("middle", nil)
	mock.advance(1)
	check("Dizzying: gösterilmeden hiçbiri parlamıyor", drawn(plat1).highlight == nil and drawn(plat2).highlight == nil
		and drawn(middle).highlight == nil)
	flag2.Value = true
	mock.advance(0.1)
	check("Dizzying: true olan hemen parlıyor", drawn(plat2).highlight ~= nil)
	flag2.Value = false
	mock.advance(1)
	check("Dizzying: false'a dönünce de takip ediyor", drawn(plat2).highlight ~= nil and drawn(plat2.Part).line ~= nil)
	check("Dizzying: middle parlamıyor", drawn(middle).highlight == nil)
	flag1.Value = true
	mock.advance(1)
	check("Dizzying: yeni gösterilene geçiyor", drawn(plat1).highlight ~= nil and drawn(plat2).highlight == nil)
end)

game_("path", "Only One Path", function(keep)
	local op = keep(map("Only One Path"))
	local tiles = mk("Folder", "tiles", mk("Model", "map", op))
	local good, bad = mk("Part", "T1", tiles), mk("Part", "T2", tiles)
	mk("Script", "Script", bad)
	op.Parent = workspace
	W:SetFlag("path", true)
	mock.advance(2)
	check("Only One Path: gerçek taş kutulu", drawn(good).box ~= nil)
	check("Only One Path: sahte taş kutusuz", drawn(bad).box == nil)
	-- an L-shaped path, laid out of order: the line goes along it tile by tile from the end nearest you
	good:Destroy()
	local spots = { V3(0, 0, 8), V3(0, 0, 16), V3(0, 0, 24), V3(8, 0, 24), V3(16, 0, 24) }
	local made = {}
	for i, at in ipairs({ spots[3], spots[5], spots[1], spots[4], spots[2] }) do
		made[i] = mk("Part", "P" .. i, tiles, { Position = root.Position + at, Size = V3(6, 1, 6) })
	end
	local decoy = mk("Part", "D", tiles, { Position = root.Position + V3(8, 0, 8), Size = V3(6, 1, 6) })
	mk("Script", "Script", decoy)
	mock.advance(1)
	local function tileAt(at) for _, t in ipairs(made) do if t.Position == root.Position + at then return t end end end
	local joins = {}
	for _, d in ipairs(game:GetDescendants()) do
		if d.ClassName == "Beam" and d.Name == "QustahPath" then
			joins[#joins + 1] = { d.Attachment0.Parent, d.Attachment1.Parent }
		end
	end
	local walked = #joins == 4
	for i = 1, 4 do
		local a, b = tileAt(spots[i]), tileAt(spots[i + 1])
		local found = false
		for _, j in ipairs(joins) do if j[1] == a and j[2] == b then found = true end end
		walked = walked and found
	end
	check("Only One Path: çizgi karoları yol sırasıyla, köşede kırılarak bağlıyor", walked, #joins)
	W:SetFlag("path", false)
	mock.advance(1)
	local left = 0
	for _, d in ipairs(game:GetDescendants()) do if d.Name == "QustahPath" then left = left + 1 end end
	check("Only One Path: kapatınca çizgi gidiyor", left == 0, left)
end)

game_("haunted", "Haunted Hallways", function(keep)
	local hh = keep(map("Haunted Hallways"))
	local d1 = mk("Model", "D1", hh)
	local right = mk("Part", "Part", d1) mk("IntValue", "chosen", d1, { Value = 3 })
	local d2 = mk("Model", "D2", hh)
	local wrong = mk("Part", "Part", d2) mk("IntValue", "chosen", d2, { Value = 1 })
	hh.Parent = workspace
	W:SetFlag("haunted", true)
	mock.advance(2)
	check("Haunted: doğru kapıda \"Door\"", labelText(right) == "Door", labelText(right))
	check("Haunted: kutu / parlama / çizgi yok", not drawn(right).box and not drawn(right).highlight and not drawn(right).line)
	check("Haunted: yanlış kapı boş", drawn(wrong).label == nil)
	local d3 = mk("Model", "D3", hh)
	local late = mk("Part", "Part", d3) mk("IntValue", "chosen", d3, { Value = 3 })
	mock.advance(1)
	check("Haunted: sonradan gelen kapı da", labelText(late) == "Door", labelText(late))
	d1:Destroy()
	mock.advance(1)
	check("Haunted: silinen kapının yazısı gidiyor", drawn(right).label == nil)
end)

game_("outbreak", "Outbreak", function(keep)
	keep(map("Outbreak")).Parent = workspace
	local kaan = Players:FindFirstChild("Kaan").Character
	local color = mk("Color3Value", "myzcolor", kaan)
	W:SetFlag("outbreak", true)
	mock.advance(2)
	local zombie, survivor = drawn(kaan).highlight, drawn(Players:FindFirstChild("Mert").Character).highlight
	check("Outbreak: zombi ve hayatta kalan farklı renk", zombie and survivor and zombie.FillColor ~= survivor.FillColor)
	check("Outbreak: zombide mesafe", labelText(kaan.Head) == "Zombie · 10 st", labelText(kaan.Head))
	color:Destroy()
end)

game_("sword", "Solo Swordsman", function(keep)
	keep(map("Solo Swordsman")).Parent = workspace
	W:SetFlag("sword", true)
	mock.advance(2)
	local n = 0
	for _, name in ipairs({ "Kaan", "Mert", "Zeynep", "Arda" }) do
		if drawn(Players:FindFirstChild(name).Character).highlight then n = n + 1 end
	end
	check("Solo Swordsman: 4 oyuncu parlıyor", n == 4, n)
end)

----- Markers page -----
game_("shark", "Markers", function(keep)
	local sb = keep(map("Sharkbait"))
	local shark = mk("Part", "shark", sb, { Position = root.Position + V3(24, 0, 0) })
	sb.Parent = workspace
	local mm = keep(map("Manic Mining"))
	local emerald = mk("Part", "emerald", mm)
	mm.Parent = workspace
	W:SetFlag("shark", true) W:SetFlag("emerald", true)
	mock.advance(2)
	local function rgb(c) return c and math.floor(c.R * 255 + 0.5) .. "," .. math.floor(c.G * 255 + 0.5) .. "," .. math.floor(c.B * 255 + 0.5) end
	check("Markers: başta çizgi + mesafe var", drawn(emerald).line ~= nil and drawn(shark).label ~= nil)
	W:SetFlag("markerLines", false)
	mock.advance(0.1)
	check("Markers: Lines kapalı → çizgi gidiyor", drawn(emerald).line == nil and drawn(emerald).box ~= nil)
	W:SetFlag("markerTags", false)
	mock.advance(0.1)
	check("Markers: Distance tags kapalı → yazı gidiyor", drawn(shark).label == nil and drawn(shark).highlight ~= nil)
	W:SetFlag("markerDanger", Color3.fromRGB(10, 20, 30))
	W:SetFlag("markerGlow", 80)
	mock.advance(0.1)
	local glow = drawn(shark).highlight
	check("Markers: Danger rengi anında", glow and rgb(glow.FillColor) == "10,20,30", glow and rgb(glow.FillColor))
	check("Markers: Glow %80 → dolgu 0.2", glow and math.abs(glow.FillTransparency - 0.2) < 0.01, glow and glow.FillTransparency)
	W:SetFlag("markerItems", Color3.fromRGB(1, 2, 3))
	mock.advance(0.1)
	check("Markers: Items rengi kutuda", rgb(drawn(emerald).box.Color3) == "1,2,3", rgb(drawn(emerald).box.Color3))
	W:SetFlag("markerLines", true)
	W:SetFlag("markerWidth", 8)
	mock.advance(0.1)
	local beam = drawn(emerald).line
	check("Markers: Lines açık → çizgi geri, kalınlık 1", beam and beam.Width0 == 1, beam and beam.Width0)
	W:SetFlag("emerald", false)
	W:SetFlag("markerTags", true) W:SetFlag("markerGlow", 50)
	W:SetFlag("markerDanger", Color3.fromRGB(255, 70, 85)) W:SetFlag("markerItems", Color3.fromRGB(170, 120, 255))
	W:SetFlag("markerWidth", 2)
end)

game_("sword", "Highlight extras", function(keep)
	keep(map("Solo Swordsman")).Parent = workspace
	W:SetFlag("sword", true)
	mock.advance(2)
	local mark = drawn(Players:FindFirstChild("Kaan").Character).highlight
	check("Extras: başta kapalı (dolgu 0.5, duvar arkasından)", mark and math.abs(mark.FillTransparency - 0.5) < 0.01
		and mark.DepthMode == Enum.HighlightDepthMode.AlwaysOnTop)
	W:SetFlag("markerVisible", true)
	mock.advance(0.1)
	check("Extras: Visible only → Occluded", mark.DepthMode == Enum.HighlightDepthMode.Occluded, tostring(mark.DepthMode))
	W:SetFlag("markerVisible", false)
	W:SetFlag("markerRainbow", true) W:SetFlag("markerPulse", true)
	mock.advance(0.1)
	local c1, f1 = mark.FillColor, mark.FillTransparency
	mock.advance(0.7)
	check("Extras: Rainbow → renk değişiyor", mark.FillColor ~= c1)
	check("Extras: Pulse → dolgu değişiyor", mark.FillTransparency ~= f1)
	W:SetFlag("markerRainbow", false) W:SetFlag("markerPulse", false)
	mock.advance(0.7)
	check("Extras: kapatınca düz görünüm geri", math.abs(mark.FillTransparency - 0.5) < 0.01
		and math.floor(mark.FillColor.R * 255 + 0.5) == 255 and mark.DepthMode == Enum.HighlightDepthMode.AlwaysOnTop,
		mark.FillTransparency)
end)

----- Hitbox: teammates -----
test("Hitbox: sunucuda kimse yokken sayaç ve nokta gri", function()
	local header = function()
		for _, d in ipairs(W.gui:GetDescendants()) do if d.Name == "HeaderText" and (d.Text:find("range") or d.Text:find("here")) then return d end end
	end
	W:SetFlag("enabled", true)
	mock.advance(1)
	local others = {}
	for _, p in ipairs(Players:GetPlayers()) do if p ~= me then others[#others + 1] = p end end
	for _, p in ipairs(others) do p.Parent = nil end
	Players.PlayerRemoving:Fire(others[1])
	mock.advance(0.5)
	local text = header()
	-- (grey: the same colour as the "0 players" line under it, which is always muted)
	local muted
	for _, d in ipairs(W.gui:GetDescendants()) do if d:IsA("TextLabel") and d.Text == "Right click to set a key" then muted = d.TextColor3 end end
	check("tek başına: 'No one here', gri", text and text.Text == "No one here" and muted and text.TextColor3 == muted, text and text.Text)
	local tab
	for _, t in ipairs(W.Tabs) do if t.Title == "Hitbox" then tab = t end end
	check("tek başına: sidebar noktası yanmıyor", tab and tab._qState == nil, tab and tostring(tab._qState))
	for _, p in ipairs(others) do p.Parent = Players end
	Players.PlayerAdded:Fire(others[1])
	mock.advance(1)
	check("biri gelince yine sayıyor", header() and header().Text:find("in range") ~= nil, header() and header().Text)
	W:SetFlag("enabled", false)
	mock.advance(0.5)
end)

test("Hitbox: sidebar noktasının açıklaması ve sayfa düzeni", function()
	local tab
	for _, t in ipairs(W.Tabs) do if t.Title == "Hitbox" then tab = t end end
	W:SetFlag("mode", "Picked") -- (no one picked: on, but no one gets a hitbox)
	W:SetFlag("enabled", true)
	mock.advance(1)
	check("menzilde kimse yok: turuncu + açıklama", tab.ActiveTip and tab.ActiveTip:find("no one in range", 1, true) ~= nil, tostring(tab.ActiveTip))
	W:SetFlag("mode", "Everyone")
	W:SetFlag("range", 1000)
	mock.advance(1)
	check("menzilde biri var: kaç kişi", tab.ActiveTip and tab.ActiveTip:find("in range", 1, true) ~= nil and tab.ActiveTip:find("On · %d") ~= nil, tostring(tab.ActiveTip))
	local rangeBox
	for _, d in ipairs(W.gui:GetDescendants()) do if d.Name == "Value" and d:IsA("TextBox") and d.Text == "No limit" then rangeBox = d end end
	check("Range 1000 → 'No limit'", rangeBox ~= nil)
	W:SetFlag("range", 500)
	W:SetFlag("enabled", false)
	mock.advance(1)
	check("kapalıyken açıklama yok", tab.ActiveTip == nil)
	local function side(title)
		for _, d in ipairs(W.gui:GetDescendants()) do
			if d:IsA("TextLabel") and d.Text == title and d.Parent and d.Parent.Parent then
				local column = d:FindFirstAncestor("Left") or d:FindFirstAncestor("Right")
				if column then return column.Name end
			end
		end
	end
	check("Parts solda, Hitbox'ın altında", side("Parts") == "Left" and side("Targets") == "Right", tostring(side("Parts")) .. "/" .. tostring(side("Targets")))
end)

test("Hitbox: Everyone'dayken listeden oyuncuya tıklayınca Picked'a geçiyor", function()
	W:SetFlag("mode", "Everyone")
	W:SetFlag("picked", {})
	mock.advance(0.5)
	local row
	for _, d in ipairs(W.gui:GetDescendants()) do if d:IsA("TextButton") and d.Name == "Kaan" and d:FindFirstChild("Check") then row = d end end
	row.Activated:Fire()
	mock.advance(0.5)
	local picked = W.Flags.picked or {}
	check("mod Picked oldu", W.Flags.mode == "Picked", tostring(W.Flags.mode))
	check("sadece Kaan seçili", #picked == 1 and picked[1] == Players.Kaan.UserId, #picked)
	row.Activated:Fire()
	mock.advance(0.5)
	check("Picked'dayken tıklama normal seç / bırak", #(W.Flags.picked or {}) == 0 and W.Flags.mode == "Picked")
	W:SetFlag("mode", "Everyone")
	mock.advance(0.5)
end)

test("Hitbox teammates", function()
	local vals = mk("Folder", "WorkspaceVals", workspace)
	local teamGame = mk("BoolValue", "teamGame", vals, { Value = true })
	local function join(p, team)
		mk("BoolValue", "inround", p, { Value = true })
		mk("StringValue", "team", p, { Value = team })
	end
	join(me, "red")
	local kaan, mert = Players:FindFirstChild("Kaan"), Players:FindFirstChild("Mert")
	join(kaan, "red")
	join(mert, "blue")
	W:SetFlag("parts", { "Root" })
	W:SetFlag("ignore", { "Teammates" })
	W:SetFlag("size", 20)
	W:SetFlag("enabled", true)
	mock.advance(1)
	local function big(p) return p.Character.HumanoidRootPart.Size.X >= 19 end
	check("Hitbox: aynı takım (red) büyümüyor", not big(kaan), kaan.Character.HumanoidRootPart.Size.X)
	check("Hitbox: rakip (blue) büyüyor", big(mert), mert.Character.HumanoidRootPart.Size.X)
	teamGame.Value = false
	mock.advance(1)
	check("Hitbox: takımsız oyunda herkes büyüyor", big(kaan) and big(mert))
	teamGame.Value = true
	kaan.inround.Value = false
	mock.advance(1)
	check("Hitbox: round dışındaki oyuncu (aynı takım da olsa) büyümüyor", not big(kaan))
	W:SetFlag("enabled", false)
	W:SetFlag("ignore", { "Dead", "Force field" })
	mock.advance(1)
	vals:Destroy()
	for _, p in ipairs({ me, kaan, mert }) do p.inround:Destroy() p.team:Destroy() end
end)

----- Hitbox: a team fight's own hitbox -----
test("Takım oyunu hitbox'ı", function()
	local vals = mk("Folder", "WorkspaceVals", workspace)
	mk("StringValue", "mname", vals, { Value = "Castle Clash" })
	local inround = mk("BoolValue", "inround", me, { Value = true })
	local cc = mk("Model", "Castle Clash", workspace)
	local red, blue = mk("BoolValue", "teamred", cc), mk("BoolValue", "teamblue", cc)
	mk("BoolValue", "Me", red, { Value = true })
	mk("BoolValue", "Kaan", red, { Value = true })
	mk("BoolValue", "Mert", blue, { Value = true })
	mk("BoolValue", "Zeynep", blue, { Value = true })
	local kaan, mert, zeynep, arda = Players.Kaan, Players.Mert, Players.Zeynep, Players.Arda
	local function head(p) return p.Character.Head.Size.X end
	local function rootSize(p) return p.Character.HumanoidRootPart.Size.X end
	W:SetFlag("enabled", false)
	W:SetFlag("method", "Resize")
	W:SetFlag("CastleClashHitbox", true)
	mock.advance(1)
	check("Takım hitbox: Hitbox sekmesi kapalıyken de rakiplerin kafası 5 (varsayılan)", head(mert) == 5 and head(zeynep) == 5,
		head(mert))
	check("Takım hitbox: takım arkadaşı ve takımsız oyuncu büyümüyor", head(kaan) < 5 and head(arda) < 5)
	W:SetFlag("CastleClashHitboxSize", 14)
	W:SetFlag("CastleClashHitboxPart", "Root")
	mock.advance(1)
	check("Takım hitbox: parça ve boyut seçilebiliyor (Root 14), kafa eski haline",
		rootSize(mert) == 14 and head(mert) < 5, rootSize(mert) .. " / " .. head(mert))
	blue.Zeynep.Value = false
	mock.advance(1)
	check("Takım hitbox: elenen rakip eski haline", rootSize(zeynep) < 5)
	-- the Hitbox tab on at the same time (Everyone, size 20): the fight's settings win while you are in its map
	W:SetFlag("parts", { "Root" })
	W:SetFlag("size", 20)
	W:SetFlag("enabled", true)
	mock.advance(1)
	check("Takım hitbox: Hitbox sekmesi açıkken oyunun ayarı geçerli (14, arkadaşa yok)", rootSize(mert) == 14 and rootSize(kaan) < 5,
		rootSize(mert) .. " / " .. rootSize(kaan))
	cc.Parent = nil
	vals.mname.Value, inround.Value = "", false
	mock.advance(1)
	check("Takım hitbox: oyundan çıkınca Hitbox sekmesinin ayarı geri (20, herkese)", rootSize(mert) == 20 and rootSize(kaan) == 20,
		rootSize(mert) .. " / " .. rootSize(kaan))
	W:SetFlag("enabled", false)
	W:SetFlag("CastleClashHitbox", false)
	W:SetFlag("CastleClashHitboxPart", "Head")
	W:SetFlag("CastleClashHitboxSize", 5)
	mock.advance(1)
	cc:Destroy()
	vals:Destroy()
	inround:Destroy()
	check("Takım hitbox: kapatınca herkes eski haline", rootSize(mert) < 5 and head(mert) < 5 and rootSize(kaan) < 5)
end)

test("Juggernaut hitbox'ı", function()
	local vals = mk("Folder", "WorkspaceVals", workspace)
	mk("StringValue", "mname", vals, { Value = "Juggernaut" })
	local joined = {}
	for _, p in ipairs({ me, Players.Kaan, Players.Mert }) do joined[#joined + 1] = mk("BoolValue", "inround", p, { Value = true }) end
	local jg = mk("Model", "Juggernaut", workspace)
	local frame = mk("Frame", "Frame", mk("ScreenGui", "JugHealthGUI", me.PlayerGui))
	local label = mk("TextLabel", "Label", frame, { Text = "Mert" })
	local kaan, mert = Players.Kaan, Players.Mert
	local function head(p) return p.Character.Head.Size.X end
	W:SetFlag("enabled", false)
	W:SetFlag("JuggernautHitboxSize", 12)
	W:SetFlag("JuggernautHitbox", true)
	mock.advance(1)
	check("Juggernaut hitbox: sadece Juggernaut'un kafası büyüyor (12)", head(mert) == 12 and head(kaan) < 5, head(mert) .. " / " .. head(kaan))
	label.Text = "Me"
	mock.advance(1)
	check("Juggernaut hitbox: sen Juggernaut'sun → round'daki herkes büyüyor", head(mert) == 12 and head(kaan) == 12
		and head(Players.Arda) < 5, head(kaan) .. " / " .. head(Players.Arda))
	W:SetFlag("JuggernautHitbox", false)
	W:SetFlag("JuggernautHitboxSize", 5)
	mock.advance(1)
	check("Juggernaut hitbox: kapatınca eski haline", head(mert) < 5 and head(kaan) < 5)
	jg:Destroy() vals:Destroy() frame.Parent:Destroy()
	for _, value in ipairs(joined) do value:Destroy() end
end)

----- Hitbox: proxy in the middle, root while spawning -----
test("Hitbox proxy ortada", function()
	local mert = Players:FindFirstChild("Mert")
	local character = mert.Character
	if not character:FindFirstChild("Left Leg") then mk("Part", "Left Leg", character, { Position = character.HumanoidRootPart.Position - V3(0, 3, 0) }) end
	W:SetFlag("method", "Proxy")
	W:SetFlag("parts", { "Head", "Legs" })
	W:SetFlag("size", 10)
	W:SetFlag("enabled", true)
	mock.advance(1)
	local root = character.HumanoidRootPart
	local head, leg = character:FindFirstChild("HeadHitbox"), character:FindFirstChild("Left LegHitbox")
	check("Proxy: kafa ve bacak kutusu var", head ~= nil and leg ~= nil)
	check("Proxy: kafa kutusu gövdenin ortasında", head and (head.Position - root.Position).Magnitude < 0.01,
		head and tostring(head.Position - root.Position))
	check("Proxy: bacak kutusu da ortada", leg and (leg.Position - root.Position).Magnitude < 0.01)
	local shape
	for _, d in ipairs(game:GetDescendants()) do
		if d.ClassName == "BoxHandleAdornment" and d.Name == "QustahHitbox" and d.Adornee and d.Adornee.Parent
			and d.Adornee.CFrame and (d.Adornee.Position - root.Position).Magnitude < 0.01 then shape = d end
	end
	check("Proxy: çizilen kutu tam Size (10)", shape and math.abs(shape.Size.X - 10) < 0.01 and math.abs(shape.Size.Y - 10) < 0.01,
		shape and tostring(shape.Size))
	W:SetFlag("enabled", false)
	W:SetFlag("method", "Resize")
	mock.advance(1)
end)

test("Hitbox root doğarken torso'ya geçmiyor", function()
	local arda = Players:FindFirstChild("Arda")
	local character = arda.Character
	local torso = character:FindFirstChild("Torso") or mk("Part", "Torso", character, { Position = character.HumanoidRootPart.Position })
	local root = character.HumanoidRootPart
	W:SetFlag("parts", { "Root" })
	W:SetFlag("size", 20)
	W:SetFlag("enabled", true)
	mock.advance(0.1)
	-- Roblox / the server setting the size while the character is built
	for _ = 1, 4 do
		root.Size = V3(2, 2, 1)
		mock.advance(0.2)
	end
	mock.advance(0.5)
	check("Root: doğarken boyut ayarlanması sayılmıyor, root büyük kalıyor", root.Size.X >= 19 and torso.Size.X < 19,
		root.Size.X .. " / " .. torso.Size.X)
	mock.advance(3)
	-- the game itself putting the root back again and again, later on
	for _ = 1, 4 do
		root.Size = V3(2, 2, 1)
		mock.advance(0.2)
	end
	mock.advance(0.5)
	check("Root: sonradan oyun geri alırsa yine torso'ya geçiyor", torso.Size.X >= 19, torso.Size.X)
	W:SetFlag("enabled", false)
	mock.advance(1)
end)

test("Hitbox team colour ve round", function()
	local vals = mk("Folder", "WorkspaceVals", workspace)
	local teamGame = mk("BoolValue", "teamGame", vals, { Value = true })
	local kaan, mert, zeynep = Players:FindFirstChild("Kaan"), Players:FindFirstChild("Mert"), Players:FindFirstChild("Zeynep")
	local made = {}
	local function value(class, name, parent, v) made[#made + 1] = mk(class, name, parent, { Value = v }) end
	value("BoolValue", "inround", me, true) value("StringValue", "team", me, "red")
	value("BoolValue", "inround", kaan, true) value("StringValue", "team", kaan, "red")
	value("BoolValue", "inround", mert, true) value("StringValue", "team", mert, "blue")
	value("BoolValue", "inround", zeynep, false) -- waiting in the lobby
	W:SetFlag("parts", { "Root" })
	W:SetFlag("size", 20)
	W:SetFlag("teamColor", true)
	W:SetFlag("enabled", true)
	mock.advance(1)
	local function big(p) return p.Character.HumanoidRootPart.Size.X >= 19 end
	check("Round: lobideki oyuncu büyümüyor", not big(zeynep), zeynep.Character.HumanoidRootPart.Size.X)
	check("Round: round'dakiler büyüyor", big(kaan) and big(mert))
	local function boxColor(p)
		local root = p.Character.HumanoidRootPart
		for _, d in ipairs(game:GetDescendants()) do
			if d.ClassName == "BoxHandleAdornment" and d.Name == "QustahHitbox" and d.Adornee
				and (d.Adornee.Position - root.Position).Magnitude < 0.01 then
				return math.floor(d.Color3.R * 255 + 0.5) .. "," .. math.floor(d.Color3.G * 255 + 0.5) .. "," .. math.floor(d.Color3.B * 255 + 0.5)
			end
		end
	end
	check("Team colour: red takım kırmızı", boxColor(kaan) == "255,65,80", boxColor(kaan))
	check("Team colour: blue takım mavi", boxColor(mert) == "64,160,255", boxColor(mert))
	teamGame.Value = false
	mock.advance(1)
	check("Team colour: takımsız round'da normal renk", boxColor(mert) == "255,221,175", boxColor(mert))
	me.inround.Value = false
	mock.advance(1)
	check("Round: sen lobideyken herkes büyüyor", big(zeynep))
	W:SetFlag("enabled", false)
	W:SetFlag("teamColor", false)
	mock.advance(1)
	vals:Destroy()
	for _, v in ipairs(made) do v:Destroy() end
end)

----- Unload -----
test("kapatınca her şey gidiyor", function()
	local sb = map("Sharkbait")
	mk("Part", "shark", sb)
	sb.Parent = workspace
	W:SetFlag("shark", true)
	mock.advance(2)
	check("kapatmadan önce bir iz var", marksLeft() > 0, marksLeft())
	W:Destroy()
	mock.advance(1)
	check("kapatınca iz kalmıyor", marksLeft() == 0, marksLeft())
	check("genv temizlendi", mock.genv.QustahMinigames == nil)
end)

check("testler boyunca hata yok", #mock.errors == 0, table.concat(mock.errors, "\n"))
finish()
