-- Qustah race decompile: everything about races.
--   1. the race objects: every object whose name starts a word with "race" (race, races, racespec, Race-Spec...)
--      on ur character, ur player (statz...), PlayerGui and ReplicatedStorage, with values; and the statz values
--      that hold a race name
--   2. every client script that mentions race, decompiled, with the lines around each hit (scripts named after
--      races are kept even without a hit, and their full source is saved too)
-- Saves to QustahRaceDecomp/ (report.txt, scripts.txt, hits.txt, one .lua per script) and copies a summary.
-- ("race" only as the start of a word: trace, grace, embrace... are not hits)
local RS = game:GetService("ReplicatedStorage")
local me = game:GetService("Players").LocalPlayer
local folder = "QustahRaceDecomp"
local lines, hitLines, summary = {}, {}, {}
local function add(s) lines[#lines + 1] = tostring(s) end
local function clean(s) return (tostring(s):gsub(me.Name, "<you>"):gsub(me.DisplayName, "<you>")) end
local function save(name, text) if writefile then pcall(writefile, folder .. "/" .. name, clean(text)) end end
pcall(function() if makefolder and not (isfolder and isfolder(folder)) then makefolder(folder) end end)
local function copy()
	local text = clean(table.concat(summary, "\n"))
	print(text)
	local set = setclipboard or toclipboard or set_clipboard or (Clipboard and Clipboard.set)
	if set then pcall(set, text) end
end
local function show(v)
	local t = typeof(v)
	if t == "Instance" then local ok, n = pcall(function() return v:GetFullName() end) return "<" .. (ok and n or v.Name) .. ">" end
	if t == "string" then return string.format("%q", v) end
	if t == "table" then
		local out = {}
		for k, x in pairs(v) do if #out < 8 then out[#out + 1] = tostring(k) .. "=" .. show(x) end end
		return "{" .. table.concat(out, ", ") .. "}"
	end
	return tostring(v)
end
local function describe(inst)
	local parts = { inst.Name .. " [" .. inst.ClassName .. "]" }
	if inst:IsA("ValueBase") then pcall(function() parts[#parts + 1] = "= " .. show(inst.Value) end) end
	if inst:IsA("GuiObject") then parts[#parts + 1] = "visible=" .. tostring(inst.Visible) end
	if inst:IsA("TextLabel") or inst:IsA("TextButton") then pcall(function() parts[#parts + 1] = "text=" .. show(inst.Text) end) end
	if inst:IsA("LayerCollector") then parts[#parts + 1] = "enabled=" .. tostring(inst.Enabled) end
	if inst:IsA("LuaSourceContainer") then parts[#parts + 1] = "(script)" end
	local attrs = {}
	pcall(function() for k, v in pairs(inst:GetAttributes()) do attrs[#attrs + 1] = k .. "=" .. show(v) end end)
	if #attrs > 0 then parts[#parts + 1] = "{" .. table.concat(attrs, ", ") .. "}" end
	return table.concat(parts, " ")
end
local function dump(inst, indent, depth)
	add(indent .. describe(inst))
	if depth <= 0 then return end
	for _, c in ipairs(inst:GetChildren()) do dump(c, indent .. "  ", depth - 1) end
end
local function racy(text) return tostring(text):lower():find("%f[%a]race") ~= nil end

-- 1. the objects
local char = me.Character
local ok, err = pcall(function()
	add("==== anything named race... (character, player, PlayerGui, ReplicatedStorage), 2 levels under each")
	local n = 0
	for _, root in ipairs({ char, me, RS }) do
		for _, d in ipairs(root and root:GetDescendants() or {}) do
			if racy(d.Name) and n < 300 then
				n = n + 1
				add("\n  " .. clean(d:GetFullName()))
				dump(d, "    ", 2)
			end
		end
	end
	if n == 0 then add("  NONE") end
	add("\n==== statz values whose value mentions race")
	local statz = me:FindFirstChild("statz")
	if statz then
		for _, d in ipairs(statz:GetDescendants()) do
			if d:IsA("ValueBase") then
				local okV, value = pcall(function() return d.Value end)
				if okV and racy(value) then add("  " .. clean(d:GetFullName()) .. "  " .. describe(d)) end
			end
		end
	else
		add("  statz MISSING")
	end
	add("\n==== GUI text that mentions race (PlayerGui)")
	local gui = me:FindFirstChildOfClass("PlayerGui")
	for _, d in ipairs(gui and gui:GetDescendants() or {}) do
		if (d:IsA("TextLabel") or d:IsA("TextButton") or d:IsA("TextBox")) and racy(d.Text) and not racy(d.Name) then
			add("  " .. clean(d:GetFullName()) .. "  " .. describe(d))
		end
	end
end)
if not ok then add("ERROR: " .. tostring(err)) end
save("report.txt", table.concat(lines, "\n"))
summary[#summary + 1] = "report: workspace/" .. folder .. "/report.txt (" .. #lines .. " lines)"

copy()

-- 2. client scripts (slow; the summary is copied again when done)
task.spawn(function()
	if not decompile then summary[#summary + 1] = "decompile not available" copy() return end
	local seen, list = {}, {}
	local function take(s)
		if typeof(s) == "Instance" and (s:IsA("LocalScript") or s:IsA("ModuleScript")) and not seen[s] then seen[s] = true list[#list + 1] = s end
	end
	for _, root in ipairs({ char, me:FindFirstChildOfClass("PlayerGui"), me:FindFirstChild("PlayerScripts"), me:FindFirstChild("Backpack"), RS, game:GetService("ReplicatedFirst") }) do
		for _, s in ipairs(root and root:GetDescendants() or {}) do take(s) end
	end
	pcall(function() for _, s in ipairs(getloadedmodules and getloadedmodules() or {}) do take(s) end end)
	pcall(function() for _, s in ipairs(getnilinstances and getnilinstances() or {}) do take(s) end end)
	local index, failed, found = {}, {}, 0
	for i, s in ipairs(list) do
		local okD, src = pcall(decompile, s)
		if i % 5 == 0 then task.wait() end
		local okN, full = pcall(function() return s:GetFullName() end)
		local named = racy(s.Name)
		if not okD or type(src) ~= "string" then
			if named then failed[#failed + 1] = clean(okN and full or s.Name) .. ": " .. tostring(src) end
		else
			local count = select(2, src:lower():gsub("%f[%a]race", ""))
			if count > 0 or named then
				found = found + 1
				local name = clean(okN and full or s.Name):gsub("[^%w%._<>-]", "_")
				save(name .. ".lua", src)
				index[#index + 1] = name .. "  (race x" .. count .. (named and ", named after races" or "") .. ")"
				hitLines[#hitLines + 1] = "\n==== " .. name
				local srcLines, shown = {}, {}
				for line in (src .. "\n"):gmatch("(.-)\n") do srcLines[#srcLines + 1] = line end
				for k, line in ipairs(srcLines) do
					if racy(line) then
						for j = math.max(1, k - 4), math.min(#srcLines, k + 4) do
							if not shown[j] then shown[j] = true hitLines[#hitLines + 1] = string.format("%5d  %s", j, srcLines[j]) end
						end
						hitLines[#hitLines + 1] = "  ..."
					end
				end
			end
		end
	end
	if #failed > 0 then index[#index + 1] = "\ncould not decompile:\n  " .. table.concat(failed, "\n  ") end
	save("scripts.txt", table.concat(index, "\n"))
	save("hits.txt", table.concat(hitLines, "\n"))
	summary[#summary + 1] = ("scripts checked: %d, about races: %d, could not decompile: %d (scripts.txt, hits.txt)"):format(#list, found, #failed)
	copy()
end)
