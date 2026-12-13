-- QustahProjectileSpy in the mock Roblox: what appears in workspace.projectileparent is written down with everything
-- inside it, the same kind twice is only counted, how long it stays is kept, F8 copies, F7 stops.
-- Usage: texlua projspy_run.lua <QustahProjectileSpy.lua converted to Lua 5.3>
local HERE = arg[0]:match("(.*/)") or "./"
package.path = HERE .. "?.lua;" .. package.path
local SPY = arg[1]

local mock = dofile(HERE .. "mock.lua")
local V3 = Vector3.new

local results = { pass = 0, fail = 0, list = {} }
local function check(name, ok, detail)
	if ok then results.pass = results.pass + 1 else results.fail = results.fail + 1 end
	results.list[#results.list + 1] = { name = name, ok = ok, detail = detail }
end

mock.game.__p.PlaceId = 4616652839
mock.game.__p.JobId = "11111111-2222-3333-4444-555555555555"
local me = mock.player("Me", V3(0, 5, 0), { silent = true })
mock.PS.__p.LocalPlayer = me
local folder = mock.folder("projectileparent", mock.WS)
local enemy = mock.player("Enemy", V3(40, 5, 0), { silent = true })

local ok, err = pcall(function() assert(loadfile(SPY))() end)
check("yüklenirken hata yok", ok, tostring(err))
mock.advance(0.5)

local function shoot(x)
	local ball = mock.part("Fireball", V3(x, 5, 0), folder)
	mock.value("StringValue", "owner", "Me", ball)
	mock.value("NumberValue", "damage", 25, ball)
	local bv = mock.newInstance("BodyVelocity") bv.__p.Name = "BodyVelocity" bv.Parent = ball
	return ball
end
local b1 = shoot(3)
mock.advance(0.3)
local b2 = shoot(6)
mock.advance(0.3)
local fx = mock.newInstance("ParticleEmitter") fx.__p.Name = "Sparks" fx.Parent = b1
mock.value("IntValue", "slowdown", 0, b2)
mock.advance(0.3)
b2.slowdown.Value = 1
b2.damage.Value = 40
b2.Position = V3(30, 5, 0)
-- elsewhere, while the projectile is out: a slowdown put on the enemy, its speed dropping
mock.value("IntValue", "slowdown", 1, enemy.Character)
enemy.Character.Humanoid.WalkSpeed = 4
mock.advance(0.2)
b1:Destroy()
mock.advance(1.5)

check("F8'e basmadan panoya kendisi koydu", (mock.clipboard or ""):find("Fireball [Part]", 1, true) ~= nil, tostring(mock.clipboard))
local UIS = game:GetService("UserInputService")
UIS.InputBegan:Fire({ KeyCode = Enum.KeyCode.F8, UserInputType = Enum.UserInputType.Keyboard }, false)
local text = mock.clipboard or ""
check("F8 kopyaladı", #text > 0)
check("isim ve sınıf yazıldı", text:find("Fireball [Part]", 1, true) ~= nil, text)
check("value'lar yazıldı", text:find('Value = "Me"', 1, true) ~= nil and text:find("Value = 25", 1, true) ~= nil, text)
check("aynı tür bir kez, sayıldı", select(2, text:gsub("===== #", "")) == 1 and text:find("x2", 1, true) ~= nil, text)
check("en yakın oyuncu", text:find("near Me", 1, true) ~= nil, text)
check("sonradan eklenen yazıldı", text:find("Sparks [ParticleEmitter]", 1, true) ~= nil, text)
check("ne kadar kaldığı", text:find("stays", 1, true) ~= nil, text)
check("hayatı: value değişimi", text:find("value damage: 25 -> 40", 1, true) ~= nil, text)
check("hayatı: sonradan eklenen slowdown ve değişimi", text:find("added slowdown [IntValue]", 1, true) ~= nil and text:find("value slowdown: 0 -> 1", 1, true) ~= nil, text)
check("hayatı: hareket", text:find("moved to (30.00, 5.00, 0.00)", 1, true) ~= nil, text)
check("hayatı: gitti", text:find("gone (lived", 1, true) ~= nil, text)
check("başka yerde: düşmana eklenen slowdown", text:find("added [Enemy] slowdown [IntValue]  Value = 1", 1, true) ~= nil, text)
check("başka yerde: hız düştü", text:find("[Enemy] Humanoid.WalkSpeed: 16 -> 4", 1, true) ~= nil, text)
check("dosyaya kaydedildi", (mock.files["QustahSpy/projectiles.txt"] or ""):find("Fireball", 1, true) ~= nil)

UIS.InputBegan:Fire({ KeyCode = Enum.KeyCode.F7, UserInputType = Enum.UserInputType.Keyboard }, false)
shoot(9)
mock.advance(0.5)
UIS.InputBegan:Fire({ KeyCode = Enum.KeyCode.F8, UserInputType = Enum.UserInputType.Keyboard }, false)
check("F7 sonrası durdu", (mock.clipboard or "") == text)
b2:Destroy()

io.write(("[projspy] %d geçti, %d kaldı\n"):format(results.pass, results.fail))
for _, r in ipairs(results.list) do
	if not r.ok then io.write("  FAIL ", r.name, "\n         ", tostring(r.detail), "\n") end
end
os.exit(results.fail == 0 and 0 or 1)
