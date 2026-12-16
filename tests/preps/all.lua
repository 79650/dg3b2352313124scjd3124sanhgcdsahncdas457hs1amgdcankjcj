local mock, me, statz = ...
local f = loadfile("tests/preps/scroll.lua")
f(mock)
local RS = game:GetService("ReplicatedStorage")
local aj = RS:FindFirstChild("alljutsu")
-- what two scrolls need
local function needs(code, real, lvl, nin, ryo, rank)
	local e = aj:FindFirstChild(code) or mock.folder(code, aj)
	mock.value("StringValue", "REALNAME", real, e)
	local st = mock.folder("stats", e)
	mock.value("IntValue", "lvl", lvl, st) mock.value("IntValue", "nin", nin, st) mock.value("IntValue", "ryo", ryo, st)
	if rank then
		local s = mock.folder("Story", e)
		mock.value("StringValue", "team", "All", s) mock.value("IntValue", "rank", rank, s)
	end
end
needs("dualraikiri", "Shock Style: Dual Electro", 400, 2500, 1200000, 10)
needs("gunbai", "Heavenly Wall", 888, 6000, 3000000)
-- the Mastery menu's percentages (Spin)
local gui = me.PlayerGui.Main
local menu = gui.ingame:FindFirstChild("Menu") or mock.folder("Menu", gui.ingame, "Frame")
local boss = mock.folder("BossTab", menu, "Frame")
for code, text in pairs({ fire = "Fire 12.50%", wind = "Wind 9.00%", senko = "Senko 0.75%", sengoku = "Sengoku 1.20%", flame = "Flame 4.00%" }) do
	local b = mock.folder(code, boss, "Frame")
	local r = mock.folder("rarity", b, "TextLabel")
	r.Text = text
end
-- the bag
local st = me.statz
local levels = st:FindFirstChild("genkailevel") or mock.folder("genkailevel", st)
for _, code in ipairs({ "fire", "wind", "lightning", "sengoku", "tengoku", "flame", "sun" }) do mock.folder(code, levels) end
mock.advance(6)
