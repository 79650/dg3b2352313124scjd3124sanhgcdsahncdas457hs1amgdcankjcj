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
	local n = 0
	for line in (src .. "\n"):gmatch("(.-)\n") do
		local names = line:match("^local function (%w+)") or line:match("^local ([%w_, ]+)")
		if names then
			for name in names:gmatch("[%w_]+") do n = n + 1 end
		end
	end
	check("ana gövde 150 local altında (" .. n .. ")", n < 150, n)
end)

----- World -----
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
	colour.Value = ""
	mock.advance(0.1)
	check("Balloon: renk boşken bekliyor", panel("Waiting for color"))
	room:Destroy()
end)

game_("ring", "Ring Diver", function(keep)
	local rd = keep(map("Ring Diver"))
	local rings = mk("Folder", "Rings", rd)
	local near = mk("Part", "RingGold", rings, { Position = root.Position + V3(5, 0, 0) })
	local far = mk("Part", "RingGold", rings, { Position = root.Position + V3(80, 0, 0) })
	local plain = mk("Part", "Ring", rings)
	rd.Parent = workspace
	W:SetFlag("ring", true)
	mock.advance(2)
	local a, b = drawn(near).box, drawn(far).box
	check("Ring Diver: altın halkalar kutulu", a ~= nil and b ~= nil)
	check("Ring Diver: en yakını ayrı renkte", a and b and a.Color3 ~= b.Color3)
	check("Ring Diver: normal halka kutusuz", drawn(plain).box == nil)
	local late = mk("Model", "RingGold", rings)
	local latePart = mk("Part", "Edge", late, { Position = root.Position + V3(40, 0, 0) })
	mock.advance(1)
	check("Ring Diver: sonradan gelen halka da kutulu", drawn(latePart).box ~= nil)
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
	mock.advance(1)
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
	local rock = mk("Part", "Rock", ignore)
	gb.Parent = workspace
	W:SetFlag("gear", true)
	mock.advance(2)
	check("Gear: eşyanın adı yazıyor", labelText(coil) == "Speed Coil", labelText(coil))
	check("Gear: dekor işaretlenmiyor", drawn(rock).box == nil and drawn(rock).label == nil)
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
end)

game_("emerald", "Manic Mining", function(keep)
	local mm = keep(map("Manic Mining"))
	mm.Parent = workspace
	W:SetFlag("emerald", true)
	mock.advance(1)
	local emerald = mk("Part", "emerald", mm) -- placed later, like the game's emplace script
	mock.advance(1)
	check("Manic Mining: zümrüt kutulu + çizgi", drawn(emerald).box ~= nil and drawn(emerald).line ~= nil)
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
