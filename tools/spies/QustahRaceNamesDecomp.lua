-- Qustah race names decompile: where shark, snake, celestial, shinobi, puppet (and human) show up.
--   1. objects: every object named exactly one of them (character, player, PlayerGui, ReplicatedStorage), with its
--      full path and 2 levels under it, and every value whose value is exactly one of them
--   2. client scripts: each one is decompiled and searched for the names as whole words (snakewhite, puppetmaster...
--      are not hits); for each name, every script and line it is on, with the lines around it
-- Saves to QustahRaceNames/ (objects.txt, scripts.txt, one hits_<name>.txt per name, one .lua per script with a hit)
-- and copies a summary.
local names = { "shark", "snake", "celestial", "shinobi", "puppet", "human" }

local RS = game:GetService("ReplicatedStorage")
local me = game:GetService("Players").LocalPlayer
local folder = "QustahRaceNames"
local summary = {}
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
	return tostring(v)
end
local function describe(inst)
	local parts = { inst.Name .. " [" .. inst.ClassName .. "]" }
	if inst:IsA("ValueBase") then pcall(function() parts[#parts + 1] = "= " .. show(inst.Value) end) end
	if inst:IsA("GuiObject") then parts[#parts + 1] = "visible=" .. tostring(inst.Visible) end
	if inst:IsA("LuaSourceContainer") then parts[#parts + 1] = "(script)" end
	return table.concat(parts, " ")
end
local function dump(out, inst, indent, depth)
	out[#out + 1] = indent .. describe(inst)
	if depth <= 0 then return end
	for _, c in ipairs(inst:GetChildren()) do dump(out, c, indent .. "  ", depth - 1) end
end
local isName = {}
for _, n in ipairs(names) do isName[n] = true end
-- the race name the text is exactly (any case), or nil
local function exact(text) local l = tostring(text):lower() return isName[l] and l or nil end
-- whole-word pattern of a name in lower-case text
local function word(n) return "%f[%w_]" .. n .. "%f[^%w_]" end

-- 1. the objects
local objects = {}
local ok, err = pcall(function()
	local byName = {}
	for _, n in ipairs(names) do byName[n] = {} end
	local values = {}
	for _, root in ipairs({ me.Character, me, RS }) do
		for _, d in ipairs(root and root:GetDescendants() or {}) do
			local n = exact(d.Name)
			if n and #byName[n] < 60 then byName[n][#byName[n] + 1] = d end
			if d:IsA("StringValue") then
				local okV, value = pcall(function() return d.Value end)
				if okV and exact(value) and #values < 200 then values[#values + 1] = d end
			end
		end
	end
	for _, n in ipairs(names) do
		objects[#objects + 1] = ("\n==== objects named %s (%d)"):format(n, #byName[n])
		for _, d in ipairs(byName[n]) do
			objects[#objects + 1] = "\n  " .. clean(d:GetFullName())
			dump(objects, d, "    ", 2)
		end
	end
	objects[#objects + 1] = ("\n==== values set to a race name (%d)"):format(#values)
	for _, d in ipairs(values) do objects[#objects + 1] = "  " .. clean(d:GetFullName()) .. "  " .. describe(d) end
end)
if not ok then objects[#objects + 1] = "ERROR: " .. tostring(err) end
save("objects.txt", table.concat(objects, "\n"))
summary[#summary + 1] = "objects: workspace/" .. folder .. "/objects.txt (" .. #objects .. " lines)"
copy()

-- 2. client scripts (slow; the summary is copied again when done)
task.spawn(function()
	if not decompile then summary[#summary + 1] = "decompile not available" copy() return end
	local seen, list = {}, {}
	local function take(s)
		if typeof(s) == "Instance" and (s:IsA("LocalScript") or s:IsA("ModuleScript")) and not seen[s] then seen[s] = true list[#list + 1] = s end
	end
	for _, root in ipairs({ me.Character, me:FindFirstChildOfClass("PlayerGui"), me:FindFirstChild("PlayerScripts"), me:FindFirstChild("Backpack"), RS, game:GetService("ReplicatedFirst") }) do
		for _, s in ipairs(root and root:GetDescendants() or {}) do take(s) end
	end
	pcall(function() for _, s in ipairs(getloadedmodules and getloadedmodules() or {}) do take(s) end end)
	pcall(function() for _, s in ipairs(getnilinstances and getnilinstances() or {}) do take(s) end end)
	local hits, perScript, index, failed = {}, {}, {}, 0
	for _, n in ipairs(names) do hits[n] = {} perScript[n] = 0 end
	for i, s in ipairs(list) do
		local okD, src = pcall(decompile, s)
		if i % 5 == 0 then task.wait() end
		if not okD or type(src) ~= "string" then
			failed = failed + 1
		else
			local low = src:lower()
			local counts, any = {}, false
			for _, n in ipairs(names) do
				local c = select(2, low:gsub(word(n), ""))
				if c > 0 then counts[#counts + 1] = n .. " x" .. c any = true end
			end
			if any then
				local okN, full = pcall(function() return s:GetFullName() end)
				local name = clean(okN and full or s.Name):gsub("[^%w%._<>-]", "_")
				save(name .. ".lua", src)
				index[#index + 1] = name .. "  (" .. table.concat(counts, ", ") .. ")"
				local srcLines = {}
				for line in (src .. "\n"):gmatch("(.-)\n") do srcLines[#srcLines + 1] = line end
				for _, n in ipairs(names) do
					local out, shown, found = hits[n], {}, false
					for k, line in ipairs(srcLines) do
						if line:lower():find(word(n)) then
							if not found then found = true perScript[n] = perScript[n] + 1 out[#out + 1] = "\n==== " .. name end
							for j = math.max(1, k - 3), math.min(#srcLines, k + 3) do
								if not shown[j] then shown[j] = true out[#out + 1] = string.format("%5d%s %s", j, j == k and ">" or " ", srcLines[j]) end
							end
							out[#out + 1] = "  ..."
						end
					end
				end
			end
		end
	end
	save("scripts.txt", table.concat(index, "\n"))
	local per = {}
	for _, n in ipairs(names) do
		save("hits_" .. n .. ".txt", table.concat(hits[n], "\n"))
		per[#per + 1] = n .. ": " .. perScript[n]
	end
	summary[#summary + 1] = ("scripts checked: %d, with a race name: %d, could not decompile: %d"):format(#list, #index, failed)
	summary[#summary + 1] = "scripts per name: " .. table.concat(per, ", ") .. " (hits_<name>.txt, the > marks the line)"
	copy()
end)
