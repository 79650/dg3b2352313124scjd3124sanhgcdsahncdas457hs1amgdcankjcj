-- Qustah mark dump: what a TP / kunai mark looks like in the game. Throw ur mark, then run this: it lists everything
-- in workspace.projectileparent (3 levels, with values) and, for 10 s, whatever new appears there.
-- Copies the report (and saves QustahMarkDump.txt).
local me = game:GetService("Players").LocalPlayer
local out = {}
local function add(s) out[#out + 1] = tostring(s) end
local function clean(s) return (tostring(s):gsub(me.Name, "<you>"):gsub(me.DisplayName, "<you>")) end
local function describe(inst)
	local extra = ""
	if inst:IsA("ValueBase") then
		local ok, v = pcall(function() return inst.Value end)
		extra = " = " .. (ok and (typeof(v) == "Instance" and ("<" .. v:GetFullName() .. ">") or tostring(v)) or "?")
	elseif inst:IsA("BasePart") then
		extra = string.format(" pos(%.0f, %.0f, %.0f)", inst.Position.X, inst.Position.Y, inst.Position.Z)
	elseif inst:IsA("ClickDetector") then
		extra = " range " .. tostring(inst.MaxActivationDistance)
	end
	local attrs = {}
	pcall(function() for k, v in pairs(inst:GetAttributes()) do attrs[#attrs + 1] = k .. "=" .. tostring(v) end end)
	if #attrs > 0 then extra = extra .. " {" .. table.concat(attrs, ", ") .. "}" end
	return inst.Name .. " [" .. inst.ClassName .. "]" .. extra
end
local function dump(inst, depth, indent)
	add(indent .. describe(inst))
	if depth <= 0 then return end
	for _, c in ipairs(inst:GetChildren()) do dump(c, depth - 1, indent .. "  ") end
end
local function copy()
	local text = clean(table.concat(out, "\n"))
	print(text)
	local set = setclipboard or toclipboard or set_clipboard or (Clipboard and Clipboard.set)
	if set and pcall(set, text) then print("[Qustah] copied to clipboard") end
	if writefile then pcall(writefile, "QustahMarkDump.txt", text) end
end

local pp = workspace:FindFirstChild("projectileparent")
add("projectileparent: " .. (pp and (#pp:GetChildren() .. " children") or "MISSING"))
local root = me.Character and me.Character:FindFirstChild("HumanoidRootPart")
if root then add(string.format("you at (%.0f, %.0f, %.0f)", root.Position.X, root.Position.Y, root.Position.Z)) end
for _, c in ipairs(pp and pp:GetChildren() or {}) do dump(c, 3, "  ") end
-- anything with a ClickDetector anywhere in workspace (the mark might live elsewhere)
add("\nClickDetectors in workspace (first 30):")
local n = 0
for _, d in ipairs(workspace:GetDescendants()) do
	if d:IsA("ClickDetector") and n < 30 then
		n = n + 1
		add("  " .. d:GetFullName() .. " range " .. tostring(d.MaxActivationDistance))
	end
end
copy()

-- what appears in the next 10 s (throw a mark now)
if pp then
	add("\nnew in projectileparent (10 s):")
	local link = pp.ChildAdded:Connect(function(c)
		task.wait(0.2)
		if c.Parent then dump(c, 3, "  ") end
	end)
	task.delay(10, function()
		link:Disconnect()
		add("done")
		copy()
	end)
end
