local mock = ...
local gt = mock.folder("GLOBALTIME", workspace)
mock.value("StringValue", "globalesttime", "02:40:00", gt)
local ct = mock.folder("clienttell", gt)
local function entry(code, value, loc, rarity, pct)
	local e = mock.value("StringValue", code, value, ct)
	mock.value("StringValue", "location", loc, e)
	mock.value("IntValue", "rarity", rarity, e)
	mock.value("StringValue", "percentage", pct or "", e)
end
entry("whitefang", "02:20", "[RPG] Training Field", 5)
entry("dualraikiri", "02:45", "[RPG] Forest of Embers", 10)
entry("gunbai", "03:10", "[RPG] Dawn Hideout", 10)
entry("lavabomb", "04:00", "[RPG] Village: Ember", 8)
entry("sandcoffin", "06:30", "[RPG] Desert Ruins", 6)
entry("BOSSDROPwaterjet", "", "Giovanni Shizen Boss Drop", 7, "14%")
entry("BOSSDROPpoi1", "", "Ailee Minakami Boss Drop", 3, "33.33%")
for _, g in ipairs(game:GetService("CoreGui"):GetChildren()) do
	for _, f in ipairs(g:GetChildren()) do
		if f:IsA("Frame") and f.Size.Y.Offset >= 400 then f.Size = UDim2.new(f.Size.X.Scale, f.Size.X.Offset, 0, 880) end
	end
end
mock.advance(6)
