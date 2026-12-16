-- Qustah mark decompile: everything the client has about TP / kunai marks (weewoo).
--   1. every "weewoo" instance in the game (templates in ReplicatedStorage, live marks) with children and values
--   2. every client script that mentions the mark (weewoo, clickpart, projectileparent, ftg, kunai, tpmark...),
--      decompiled, plus the lines around each hit
-- Saves to the workspace folder QustahMarkDecomp/ (report.txt, hits.txt + one .lua per script) and copies a summary.
-- Throw a mark before running it, so the live one is in the report too.
local RS = game:GetService("ReplicatedStorage")
local me = game:GetService("Players").LocalPlayer
local folder = "QustahMarkDecomp"
local lines, hitLines, summary = {}, {}, {}
local function add(s) lines[#lines + 1] = tostring(s) end
local function clean(s) return (tostring(s):gsub(me.Name, "<you>"):gsub(me.DisplayName, "<you>")) end
local function save(name, text)
	if writefile then pcall(writefile, folder .. "/" .. name, clean(text)) end
end
pcall(function() if makefolder and not (isfolder and isfolder(folder)) then makefolder(folder) end end)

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
	local text = clean(table.concat(summary, "\n"))
	print(text)
	local set = setclipboard or toclipboard or set_clipboard or (Clipboard and Clipboard.set)
	if set and pcall(set, text) then print("[Qustah] summary copied") end
end

-- 1. the mark instances
local marks = 0
local ok, err = pcall(function()
	for _, root in ipairs({ workspace, RS, game:GetService("ReplicatedFirst"), game:GetService("Lighting") }) do
		for _, d in ipairs(root:GetDescendants()) do
			if d.Name == "weewoo" then
				marks = marks + 1
				add("\n== " .. d:GetFullName())
				dump(d, 4, "  ")
			end
		end
	end
end)
if not ok then add("ERROR: " .. tostring(err)) end
summary[#summary + 1] = "weewoo instances: " .. marks
save("report.txt", table.concat(lines, "\n"))
summary[#summary + 1] = "report: workspace/" .. folder .. "/report.txt"
copy()

-- 2. the client scripts (slow; the summary is copied again when done)
task.spawn(function()
	if not decompile then summary[#summary + 1] = "decompile not available" copy() return end
	local words = { "weewoo", "clickpart", "projectileparent", "ftg", "kunai", "tpmark", "mouseclick", "clickdetector" }
	local seen, list = {}, {}
	local function take(s)
		if typeof(s) == "Instance" and (s:IsA("LocalScript") or s:IsA("ModuleScript")) and not seen[s] then
			seen[s] = true
			list[#list + 1] = s
		end
	end
	for _, root in ipairs({ me:FindFirstChild("PlayerGui"), me:FindFirstChild("PlayerScripts"), me.Character, me:FindFirstChild("Backpack"),
		RS, game:GetService("ReplicatedFirst"), workspace }) do
		for _, s in ipairs(root and root:GetDescendants() or {}) do take(s) end
	end
	pcall(function() for _, s in ipairs(getscripts and getscripts() or {}) do take(s) end end)
	pcall(function() for _, s in ipairs(getloadedmodules and getloadedmodules() or {}) do take(s) end end)
	pcall(function() for _, s in ipairs(getnilinstances and getnilinstances() or {}) do take(s) end end)
	summary[#summary + 1] = "scripts to check: " .. #list

	local index, found = {}, 0
	for i, s in ipairs(list) do
		local okD, src = pcall(decompile, s)
		if i % 5 == 0 then task.wait() end
		if okD and type(src) == "string" then
			local low, hits = src:lower(), {}
			for _, w in ipairs(words) do
				local _, n = low:gsub(w, "")
				if n > 0 then hits[#hits + 1] = w .. " x" .. n end
			end
			if #hits > 0 then
				found = found + 1
				local okN, full = pcall(function() return s:GetFullName() end)
				local name = clean(okN and full or s.Name):gsub("[^%w%._<>-]", "_")
				save(name .. ".lua", src)
				index[#index + 1] = name .. "  (" .. table.concat(hits, ", ") .. ")"
				-- the lines around each hit, so the gist is readable without opening every file
				hitLines[#hitLines + 1] = "\n==== " .. name
				local srcLines = {}
				for line in (src .. "\n"):gmatch("(.-)\n") do srcLines[#srcLines + 1] = line end
				local shown = {}
				for n, line in ipairs(srcLines) do
					local l = line:lower()
					for _, w in ipairs(words) do
						if l:find(w, 1, true) then
							for k = math.max(1, n - 3), math.min(#srcLines, n + 3) do
								if not shown[k] then
									shown[k] = true
									hitLines[#hitLines + 1] = string.format("%5d  %s", k, srcLines[k])
								end
							end
							hitLines[#hitLines + 1] = "  ..."
							break
						end
					end
				end
			end
		end
	end
	save("scripts.txt", table.concat(index, "\n"))
	save("hits.txt", table.concat(hitLines, "\n"))
	summary[#summary + 1] = "scripts with mark words: " .. found
	summary[#summary + 1] = "list: workspace/" .. folder .. "/scripts.txt · lines around hits: hits.txt"
	copy()
end)
