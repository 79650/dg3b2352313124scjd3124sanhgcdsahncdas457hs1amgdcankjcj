-- QustahLab in the mock Roblox with the real UI lib: it opens, shows the equipped sword's heavy and the nearest
-- player, and its flashstep moves u (and tells the game).
-- Usage: texlua lab_run.lua <QustahLab.lua converted to Lua 5.3> <qustah-ui-lib.lua converted>
local HERE = arg[0]:match("(.*/)") or "./"
package.path = HERE .. "?.lua;" .. package.path
local LAB, LIB = arg[1], arg[2]

local mock = dofile(HERE .. "mock.lua")
local V3 = Vector3.new
local results = { pass = 0, fail = 0, list = {} }
local function check(name, ok, detail)
	if ok then results.pass = results.pass + 1 else results.fail = results.fail + 1 end
	results.list[#results.list + 1] = { name = name, ok = ok, detail = detail }
end

local me = mock.player("Me", V3(0, 5, 0), { silent = true })
mock.folder("PlayerGui", me, "PlayerGui")
mock.PS.__p.LocalPlayer = me
mock.httpRoutes["qustah-ui-lib.lua"] = (function() local f = assert(io.open(LIB)) local s = f:read("a") f:close() return s end)()

-- my stats: a katana on the right hand, 1000 taijutsu, 80 / 100 stamina
local statz = mock.folder("statz", me)
local sword = mock.folder("sword", statz)
mock.value("StringValue", "rightarmsword", "katana", sword)
mock.value("StringValue", "leftarmsword", "", sword)
local mastery = mock.folder("mastery", statz)
mock.value("IntValue", "taijutsu", 1000, mastery)
local combat = mock.folder("combat", me.Character)
local stamina = mock.value("IntConstrainedValue", "stamina2", 80, combat)
stamina.__p.MaxValue = 100
local update = mock.value("RemoteEvent", "update", nil, combat)
local sent = {}
mock.onFire[update] = function(...) sent[#sent + 1] = { ... } end
-- the katana's heavy costs 30
local rs = mock.service("ReplicatedStorage")
local powers = mock.folder("powers", mock.folder("saber", rs))
mock.value("IntValue", "stamina", 30, mock.folder("katana", powers, "ModuleScript"))

-- someone 30 studs away, blocking
local foe = mock.player("Foe", V3(30, 5, 0), { DisplayName = "Enemy" })
local foeCombat = mock.folder("combat", foe.Character)
mock.value("BoolValue", "deflect", true, foeCombat)

local ok, err = pcall(function() assert(loadfile(LAB))() end)
check("yüklenirken hata yok", ok, tostring(err))
mock.advance(1)
check("pencere açıldı", mock.genv.QustahLab ~= nil)

local function guiHas(text)
	for _, d in ipairs(game:GetDescendants()) do
		if (d.ClassName == "TextLabel" or d.ClassName == "TextButton") and d.Text == text then return d end
	end
end
check("sağ kılıç katana", guiHas("katana") ~= nil)
check("heavy maliyeti 30", guiHas("30") ~= nil)
check("stamina 80 / 100", guiHas("80 / 100") ~= nil)
check("çarpan 3× taijutsu", guiHas("3× taijutsu") ~= nil)
check("tahmini hasar ≈ 3009", guiHas("≈ 3009") ~= nil)
check("en yakın oyuncu görünüyor", guiHas("Enemy") ~= nil)
check("blokta: Yes", guiHas("Yes") ~= nil)

-- flashstep towards the nearest player: the Segment to "Nearest", then the key
local nearest = guiHas("Nearest")
local node = nearest
while node and node.ClassName ~= "TextButton" do node = node.Parent end
if node then node.Activated:Fire() end
mock.advance(0.1)
local root = me.Character.HumanoidRootPart
local before = root.Position
mock.keys.Z = true
mock.UIS.InputBegan:Fire({ KeyCode = Enum.KeyCode.Z, UserInputType = Enum.UserInputType.Keyboard }, false)
mock.keys.Z = nil
mock.advance(0.1)
local moved = (root.Position - before).Magnitude
check("flashstep ile ilerledi", moved > 5, tostring(moved))
check("oyuna flashstep gitti", sent[1] and sent[1][1] == "flashstep", tostring(sent[1] and sent[1][1]))

-- heavy assist: asumablade (picks a player near ur aim within 60 studs), the foe 100 studs ahead under the cursor
local function within(root, text) -- a label inside root with this text
	for _, d in ipairs(root:GetDescendants()) do
		if (d.ClassName == "TextLabel" or d.ClassName == "TextButton") and d.Text == text then return d end
	end
end
local function cardOf(title) -- climbs from a card's title to the card that holds its rows
	local node = guiHas(title)
	while node and not within(node, "Enabled") do node = node.Parent end
	return node
end
local function clickIn(root, title)
	local label = within(root, title)
	local row = label and label.Parent
	for _, d in ipairs(row and row:GetDescendants() or {}) do
		if d.ClassName == "TextButton" then d.Activated:Fire() return true end
	end
	return false
end
sword:FindFirstChild("rightarmsword").Value = "asumablade"
mock.advance(0.5)
check("asumablade: hedefi nişana göre seçiyor", guiHas("Player near ur aim (reach 60)") ~= nil)
local assistCard = cardOf("Heavy assist")
check("Heavy assist kartı bulundu", assistCard ~= nil)
check("Heavy assist açıldı", assistCard and clickIn(assistCard, "Enabled"))
mock.advance(0.1)
local me0 = root.Position
foe.Character.HumanoidRootPart.CFrame = CFrame.new(me0 + V3(0, 0, -100))
mock.cam.CFrame = CFrame.new(me0 + V3(0, 3, 15), me0 + V3(0, 0, -100))
local screen = mock.cam:WorldToViewportPoint(foe.Character.HumanoidRootPart.Position)
mock.mouse = Vector2.new(screen.X, screen.Y)
local sentBefore = #sent
mock.keys.V = true
mock.UIS.InputBegan:Fire({ KeyCode = Enum.KeyCode.V, UserInputType = Enum.UserInputType.Keyboard }, false)
mock.keys.V = nil
mock.advance(0.1)
local left = (foe.Character.HumanoidRootPart.Position - root.Position).Magnitude
check("en fazla 40 stud ilerledi (100 -> 60)", math.abs(left - 60) < 1, tostring(left))
check("adım oyuna flashstep olarak gitti", #sent > sentBefore)
local statusSeen = false
for _, d in ipairs(assistCard:GetDescendants()) do
	if d.ClassName == "TextLabel" and tostring(d.Text):find("Enemy: stepped 40, still 60 away (reach 60)", 1, true) then statusSeen = true end
end
check("durum: hâlâ menzil dışında uyarısı", statusSeen)

-- auto step: someone 15 studs away (inside the 20-stud default) and u get stepped next to them, once
local autoLabel = guiHas("Auto step")
local autoRow = autoLabel and autoLabel.Parent
local autoClicked = false
for _, d in ipairs(autoRow and autoRow:GetDescendants() or {}) do
	if d.ClassName == "TextButton" then d.Activated:Fire() autoClicked = true break end
end
check("Auto step açıldı", autoClicked)
mock.advance(1.2)
local sentAuto = #sent
foe.Character.HumanoidRootPart.CFrame = CFrame.new(root.Position + V3(15, 0, 0))
mock.advance(0.2)
local gap = (foe.Character.HumanoidRootPart.Position - root.Position).Magnitude
check("yaklaşınca kendisi adım attı (15 -> 3)", math.abs(gap - 3) < 0.5, tostring(gap))
check("oto adım oyuna gitti", #sent == sentAuto + 1, tostring(#sent - sentAuto))
mock.advance(2)
check("aynı yaklaşmada tekrar atmadı", #sent == sentAuto + 1, tostring(#sent - sentAuto))

io.write(("[lab] %d geçti, %d kaldı\n"):format(results.pass, results.fail))
for _, rr in ipairs(results.list) do
	if not rr.ok then io.write("  FAIL ", rr.name, "\n         ", tostring(rr.detail), "\n") end
end
os.exit(results.fail == 0 and 0 or 1)
