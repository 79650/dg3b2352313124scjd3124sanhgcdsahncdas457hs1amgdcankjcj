local mock = ...
local f = loadfile("tests/preps/scroll.lua")
f(mock)
for _, g in ipairs(game:GetService("CoreGui"):GetChildren()) do
	for _, fr in ipairs(g:GetChildren()) do
		if fr:IsA("Frame") and fr.Size.Y.Offset >= 400 then fr.Size = UDim2.new(fr.Size.X.Scale, fr.Size.X.Offset, 0, 1100) end
	end
end
mock.advance(0.5)
