local mock = ...
for _, g in ipairs(game:GetService("CoreGui"):GetChildren()) do
	for _, f in ipairs(g:GetChildren()) do
		if f:IsA("Frame") and f.Size.Y.Offset >= 400 then f.Size = UDim2.new(f.Size.X.Scale, f.Size.X.Offset, 0, 880) end
	end
end
mock.advance(0.3)
