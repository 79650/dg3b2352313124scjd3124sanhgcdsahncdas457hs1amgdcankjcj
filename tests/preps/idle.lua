local mock = ...
local gt = mock.folder("GLOBALTIME", workspace)
mock.value("StringValue", "globalesttime", "06:08:00", gt)
local ct = mock.folder("clienttell", gt)
local function entry(code, value, loc, rarity)
	local e = mock.value("StringValue", code, value, ct)
	mock.value("StringValue", "location", loc, e)
	mock.value("IntValue", "rarity", rarity, e)
end
entry("tail9", "06:10", "[RPG] Village: Ember", 10)
entry("karmahaze", "06:20", "[RPG] Haze", 10)
entry("explodingclones", "06:30", "[RPG] Forest of Embers", 10)
entry("santasleighbomb", "06:35", "[RPG] Nimbus", 10)
for _, g in ipairs(game:GetService("CoreGui"):GetChildren()) do
	for _, f in ipairs(g:GetChildren()) do
		if f:IsA("Frame") and f.Size.Y.Offset >= 400 then f.Size = UDim2.new(f.Size.X.Scale, f.Size.X.Offset, 0, 880) end
	end
end
mock.advance(6)
