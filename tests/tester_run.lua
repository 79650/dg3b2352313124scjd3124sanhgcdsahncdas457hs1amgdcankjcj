-- QustahTester in the mock Roblox with the real UI lib: it opens, lists your cooldowns and values, and its locks hold.
-- Usage: texlua tester_run.lua <QustahTester.lua converted to Lua 5.3> <qustah-ui-lib.lua converted>
local HERE = arg[0]:match("(.*/)") or "./"
package.path = HERE .. "?.lua;" .. package.path
local TESTER, LIB = arg[1], arg[2]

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
local statz = mock.folder("statz", me)
local keys = mock.folder("keys", statz)
local r = mock.folder("r", keys)
local cd = mock.value("IntValue", "cooldown", 25, r)
local combat = mock.folder("combat", me.Character)
local lockv = mock.value("BoolValue", "disablekeys", true, combat)

local ok, err = pcall(function() assert(loadfile(TESTER))() end)
check("yüklenirken hata yok", ok, tostring(err))
mock.advance(1)
local W = mock.genv.QustahTester
check("pencere açıldı", W ~= nil)
local function guiHas(text)
	for _, d in ipairs(game:GetDescendants()) do if (d.ClassName == "TextLabel" or d.ClassName == "TextButton") and d.Text == text then return d end end
end
check("R tuşunun cooldown'u görünüyor", guiHas("R") ~= nil and guiHas("25") ~= nil)
-- the switches: found by their title, clicked
local function click(title)
	local label = guiHas(title)
	local node = label
	while node and node.ClassName ~= "TextButton" do node = node.Parent end
	if node then node.Activated:Fire() return true end
	-- a toggle row: its switch is a button somewhere in the row
	local row = label and label.Parent
	for _, d in ipairs(row and row:GetDescendants() or {}) do if d.ClassName == "TextButton" then d.Activated:Fire() return true end end
	return false
end
check("No key lock tıklandı", click("No key lock"))
mock.advance(0.3)
check("disablekeys false'a çekildi", lockv.Value == false, tostring(lockv.Value))
lockv.Value = true
mock.advance(0.3)
check("oyun true yapınca yine false", lockv.Value == false)
check("No cooldowns tıklandı", click("No cooldowns"))
mock.advance(0.3)
check("cooldown 0", cd.Value == 0, tostring(cd.Value))

io.write(("[tester] %d geçti, %d kaldı\n"):format(results.pass, results.fail))
for _, rr in ipairs(results.list) do
	if not rr.ok then io.write("  FAIL ", rr.name, "\n         ", tostring(rr.detail), "\n") end
end
os.exit(results.fail == 0 and 0 or 1)
