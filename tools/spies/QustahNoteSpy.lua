-- QustahNoteSpy: run while the scroll sniper sits on "Going to ... (spawned here)". Lists the game's spawn notes
-- (GLOBALTIME.DOSPAWM) and everything clickable near each one, wherever it sits in the map, plus every GLOBALTIME
-- child with a ClickDetector. Written to QustahNoteSpy.txt and copied to the clipboard.
local Players = game:GetService("Players")
local me = Players.LocalPlayer
local root = me.Character and me.Character:FindFirstChild("HumanoidRootPart")
local lines = {}
local function add(text)
	lines[#lines + 1] = text
end
local function v3(v)
	return string.format("%.0f, %.0f, %.0f", v.X, v.Y, v.Z)
end
local function clickOf(part)
	local own = part:FindFirstChildWhichIsA("ClickDetector")
	if own then
		return "own", own
	end
	local up = part.Parent
	while up and up ~= workspace do
		local cd = up:FindFirstChildWhichIsA("ClickDetector")
		if cd then
			return "in " .. up.Name, cd
		end
		up = up.Parent
	end
	return nil
end

add("me: " .. (root and v3(root.Position) or "no character"))
local gt = workspace:FindFirstChild("GLOBALTIME")
local notes = gt and gt:FindFirstChild("DOSPAWM")
local spots = {}
add("")
add("== DOSPAWM notes ==")
for _, note in ipairs(notes and notes:GetChildren() or {}) do
	local pos = note:FindFirstChild("pos")
	local at = pos and typeof(pos.Value) == "CFrame" and pos.Value.Position
	add(string.format("  %s [%s] '%s' pos=%s", note.Name, note.ClassName, tostring(note.Value), at and v3(at) or "-"))
	if at then
		spots[#spots + 1] = at
	end
end

add("")
add("== clickable parts within 60 studs of a note (whole workspace) ==")
local count = 0
for _, d in ipairs(workspace:GetDescendants()) do
	if d:IsA("BasePart") then
		local near
		for _, at in ipairs(spots) do
			local dist = (d.Position - at).Magnitude
			if dist < 60 then
				near = math.min(near or dist, dist)
			end
		end
		if near then
			local where, cd = clickOf(d)
			if cd then
				count = count + 1
				local model = d:FindFirstAncestorWhichIsA("Model")
				add(
					string.format(
						"  %s [%s] at %s, %.0f from note, cd %s (range %s), CanQuery=%s, Transparency=%.2f, humanoid=%s",
						d:GetFullName(),
						d.ClassName,
						v3(d.Position),
						near,
						where,
						tostring(cd.MaxActivationDistance),
						tostring(d.CanQuery),
						d.Transparency,
						tostring(model and model:FindFirstChildWhichIsA("Humanoid") ~= nil)
					)
				)
			end
		end
	end
end
if count == 0 then
	add("  (none)")
end

add("")
add("== spatial query (what the hub uses) within 40 of each note ==")
for _, at in ipairs(spots) do
	local ok, parts = pcall(function()
		return workspace:GetPartBoundsInRadius(at, 40)
	end)
	local clickable = 0
	for _, p in ipairs(ok and parts or {}) do
		if clickOf(p) then
			clickable = clickable + 1
		end
	end
	add(string.format("  %s: %s parts, %d clickable", v3(at), ok and tostring(#parts) or "error", clickable))
end

add("")
add("== GLOBALTIME children with a ClickDetector ==")
for _, v in ipairs(gt and gt:GetChildren() or {}) do
	local cd = v:FindFirstChildWhichIsA("ClickDetector", true)
	if cd then
		local part = cd.Parent
		local sh = v:FindFirstChild("sh")
		add(
			string.format(
				"  %s [%s] sh=%s cd on %s at %s",
				v.Name,
				v.ClassName,
				sh and sh.ClassName or "none",
				part:GetFullName(),
				part:IsA("BasePart") and v3(part.Position) or "-"
			)
		)
	end
end

local report = table.concat(lines, "\n")
pcall(writefile, "QustahNoteSpy.txt", report)
pcall(function()
	if setclipboard then
		setclipboard(report)
	end
end)
print(report)
