-- QustahLab in the mock Roblox with the real UI lib: it opens, its flashstep moves u (and tells the game), and the
-- auto step goes to a player who comes close.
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

local combat = mock.folder("combat", me.Character)
local update = mock.value("RemoteEvent", "update", nil, combat)
local sent = {}
mock.onFire[update] = function(...) sent[#sent + 1] = { ... } end

-- someone 30 studs away
local foe = mock.player("Foe", V3(30, 5, 0), { DisplayName = "Enemy" })

local ok, err = pcall(function() assert(loadfile(LAB))() end)
check("yüklenirken hata yok", ok, tostring(err))
mock.advance(1)
check("pencere açıldı", mock.genv.QustahLab ~= nil)

local function guiHas(text)
	for _, d in ipairs(game:GetDescendants()) do
		if (d.ClassName == "TextLabel" or d.ClassName == "TextButton") and d.Text == text then return d end
	end
end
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

-- Move mode: walking along +X with WASD, the step goes that way
local moveLabel = guiHas("Move")
local moveNode = moveLabel
while moveNode and moveNode.ClassName ~= "TextButton" do moveNode = moveNode.Parent end
if moveNode then moveNode.Activated:Fire() end
mock.advance(0.1)
local hum = me.Character:FindFirstChildOfClass("Humanoid")
hum.MoveDirection = V3(1, 0, 0)
local beforeMove = root.Position
mock.keys.Z = true
mock.UIS.InputBegan:Fire({ KeyCode = Enum.KeyCode.Z, UserInputType = Enum.UserInputType.Keyboard }, false)
mock.keys.Z = nil
mock.advance(0.1)
local delta = root.Position - beforeMove
check("Move: yürüdüğü yöne 20 stud", math.abs(delta.X - 20) < 0.5 and math.abs(delta.Z) < 0.5, tostring(delta))
hum.MoveDirection = V3(0, 0, 0)

-- auto step: the foe far away first, then 15 studs away (inside the 20-stud default): u get stepped next to them, once
foe.Character.HumanoidRootPart.CFrame = CFrame.new(root.Position + V3(100, 0, 0))
mock.advance(0.1)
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

local function within(root, text) -- a label inside root with this text
	for _, d in ipairs(root:GetDescendants()) do
		if (d.ClassName == "TextLabel" or d.ClassName == "TextButton") and d.Text == text then return d end
	end
end

-- puppet jump (the hub's, plus Through stuns): puppet race, in the air, moving
local statz = mock.folder("statz", me)
local race = mock.value("StringValue", "race", "puppet", statz)
hum.FloorMaterial = Enum.Material.Air
hum.PlatformStand = false
mock.folder("Animator", hum, "Animator")
local attacked = mock.value("IntValue", "attacked", 0, combat) -- hit: the game makes no puppet jump of its own
local pjLabel = guiHas("Through stuns")
local pjCard = pjLabel
while pjCard and not within(pjCard, "Enabled") do pjCard = pjCard.Parent end
check("Puppet jump kartı bulundu", pjCard ~= nil)
local function clickRow(root, title)
	local label = within(root, title)
	for _, d in ipairs(label and label.Parent:GetDescendants() or {}) do
		if d.ClassName == "TextButton" then d.Activated:Fire() return true end
	end
	return false
end
check("Puppet jump açıldı", pjCard and clickRow(pjCard, "Enabled"))
mock.advance(0.5)
local function jumpRequest()
	mock.UIS.JumpRequest:Fire()
	mock.advance(0.1)
end
hum.MoveDirection = V3(0, 0, -1)
root.AssemblyLinearVelocity = V3(0, 0, 0)
local count = #sent
jumpRequest()
local vel = root.AssemblyLinearVelocity
check("vurulmuşken ilk zıplamadan zıpladı (puppetboost)", #sent > count and sent[count + 1][1] == "puppetboost", tostring(sent[count + 1] and sent[count + 1][1]))
check("hızı 200 (hub'daki gibi)", math.abs(Vector3.new(vel.X, 0, vel.Z).Magnitude - 200) < 1, tostring(vel))
-- not hit: the first two air jumps stay the game's own (as in the hub)
attacked:Destroy()
mock.advance(0.5)
count = #sent
jumpRequest()
check("vurulmamışken ilk iki zıplama oyunun", #sent == count, tostring(#sent - count))
-- Through stuns off: hit again, nothing (as the hub)
check("Through stuns kapandı", clickRow(pjCard, "Through stuns"))
attacked = mock.value("IntValue", "attacked", 0, combat)
mock.advance(0.5)
count = #sent
jumpRequest()
check("Through stuns kapalı: vurulmuşken zıplamıyor", #sent == count, tostring(#sent - count))
-- not puppet: nothing
clickRow(pjCard, "Through stuns")
race.Value = "celestial"
mock.advance(0.5)
count = #sent
jumpRequest()
check("puppet değilken zıplamıyor", #sent == count)
attacked:Destroy()

io.write(("[lab] %d geçti, %d kaldı\n"):format(results.pass, results.fail))
for _, rr in ipairs(results.list) do
	if not rr.ok then io.write("  FAIL ", rr.name, "\n         ", tostring(rr.detail), "\n") end
end
os.exit(results.fail == 0 and 0 or 1)
