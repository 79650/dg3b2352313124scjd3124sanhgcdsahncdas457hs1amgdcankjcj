-- Qustah arena / map decompile: everything about the menu's Arena and Map tabs, to see what the hidden ones
-- (Arena: Rain, war, gladiator, none · Map: boost1, boost2, 21-24) did and whether they can still work.
--   1. both tabs in full (PlayerGui and the ReplicatedStorage original): every object with its text, image,
--      visibility, position, values and attributes; the hidden ones marked
--   2. each button's click handlers: which script and function listens, and its constants / upvalues when the
--      executor can read them
--   3. anything else in the game named like the hidden ones (ReplicatedStorage, workspace, Lighting...)
--   4. every client script that mentions the tabs or the hidden names, decompiled, with the lines around each hit
-- Saves to QustahArenaMapDecomp/ (report.txt, hits.txt, one .lua per script) and copies a summary.
local RS = game:GetService("ReplicatedStorage")
local me = game:GetService("Players").LocalPlayer
local folder = "QustahArenaMapDecomp"
local hiddenNames = { arena = { "none", "Rain", "war", "gladiator" }, map = { "boost1", "boost2", "21", "22", "23", "24" } }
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

local function udim2(u) return string.format("{%.3f,%d,%.3f,%d}", u.X.Scale, u.X.Offset, u.Y.Scale, u.Y.Offset) end
local function show(v)
	local t = typeof(v)
	if t == "Instance" then local ok, n = pcall(function() return v:GetFullName() end) return "<" .. (ok and n or v.Name) .. ">" end
	if t == "string" then return string.format("%q", v) end
	return tostring(v)
end
local function describe(inst)
	local parts = { inst.Name .. " [" .. inst.ClassName .. "]" }
	pcall(function() if inst.Text ~= nil and inst.Text ~= "" then parts[#parts + 1] = "text=" .. string.format("%q", inst.Text) end end)
	if inst:IsA("GuiObject") then
		parts[#parts + 1] = "visible=" .. tostring(inst.Visible)
		parts[#parts + 1] = "pos=" .. udim2(inst.Position) .. " size=" .. udim2(inst.Size)
		pcall(function() if inst.Image ~= nil and inst.Image ~= "" then parts[#parts + 1] = "image=" .. inst.Image end end)
		parts[#parts + 1] = "order=" .. inst.LayoutOrder
	elseif inst:IsA("ValueBase") then
		pcall(function() parts[#parts + 1] = "= " .. show(inst.Value) end)
	elseif inst:IsA("LuaSourceContainer") then
		pcall(function() parts[#parts + 1] = "(script" .. (inst:IsA("BaseScript") and (" disabled=" .. tostring(inst.Disabled)) or "") .. ")" end)
	end
	local attrs = {}
	pcall(function() for k, v in pairs(inst:GetAttributes()) do attrs[#attrs + 1] = k .. "=" .. show(v) end end)
	if #attrs > 0 then parts[#parts + 1] = "{" .. table.concat(attrs, ", ") .. "}" end
	return table.concat(parts, " ")
end
local function isHidden(name)
	for _, list in pairs(hiddenNames) do if table.find(list, name) then return true end end
	return false
end
local function dump(inst, indent, depth)
	add(indent .. describe(inst) .. (isHidden(inst.Name) and "   <<< hidden one" or ""))
	if depth <= 0 then return end
	for _, c in ipairs(inst:GetChildren()) do dump(c, indent .. "  ", depth - 1) end
end
local function menuOf(root)
	local main = root and root:FindFirstChild("Main")
	local ingame = main and main:FindFirstChild("ingame")
	return ingame and ingame:FindFirstChild("Menu")
end

-- 2. click handlers of a button
local function handlers(button, indent)
	if not getconnections then add(indent .. "(no getconnections)") return end
	for _, signal in ipairs({ "Activated", "MouseButton1Click", "MouseButton1Down", "MouseButton1Up", "MouseEnter" }) do
		local ok, list = pcall(getconnections, button[signal])
		for _, c in ipairs(ok and type(list) == "table" and list or {}) do
			local fn = c.Function
			local where = "?"
			pcall(function()
				local info = debug.getinfo and debug.getinfo(fn)
				if info then where = tostring(info.source or info.short_src) .. ":" .. tostring(info.currentline or info.linedefined) end
			end)
			pcall(function()
				local env = getfenv and getfenv(fn)
				if env and typeof(env.script) == "Instance" then where = env.script:GetFullName() .. " @ " .. where end
			end)
			add(("%s%s -> %s"):format(indent, signal, clean(where)))
			pcall(function()
				local consts = debug.getconstants and debug.getconstants(fn)
				if consts then
					local out = {}
					for _, k in ipairs(consts) do if type(k) == "string" or type(k) == "number" then out[#out + 1] = show(k) end end
					add(indent .. "  constants: " .. table.concat(out, ", "):sub(1, 600))
				end
			end)
			pcall(function()
				local ups = debug.getupvalues and debug.getupvalues(fn)
				if ups then
					local out = {}
					for k, v in pairs(ups) do out[#out + 1] = tostring(k) .. "=" .. show(v) end
					add(indent .. "  upvalues: " .. table.concat(out, ", "):sub(1, 600))
				end
			end)
		end
	end
end

local ok, err = pcall(function()
	-- 1. both tabs, both copies
	local playerMenu, originalMenu = menuOf(me:FindFirstChildOfClass("PlayerGui")), menuOf(RS)
	for _, tabName in ipairs({ "ArenaTab", "MapTab" }) do
		for _, pair in ipairs({ { "PlayerGui", playerMenu }, { "ReplicatedStorage", originalMenu } }) do
			local tab = pair[2] and pair[2]:FindFirstChild(tabName)
			add(("\n==== %s in %s: %s"):format(tabName, pair[1], tab and "" or "MISSING"))
			if tab then dump(tab, "  ", 6) end
		end
		-- 2. handlers (the player's copy is the one the game wired up)
		local tab = playerMenu and playerMenu:FindFirstChild(tabName)
		add(("\n==== %s click handlers"):format(tabName))
		for _, d in ipairs(tab and tab:GetDescendants() or {}) do
			if d:IsA("GuiButton") then
				add("  " .. d.Name .. (isHidden(d.Name) and "   <<< hidden one" or "") .. "  (" .. clean(d:GetFullName()) .. ")")
				handlers(d, "    ")
			end
		end
	end
	-- the tab buttons that open them
	add("\n==== menu children (the tab buttons)")
	for _, c in ipairs(playerMenu and playerMenu:GetChildren() or {}) do add("  " .. describe(c)) end

	-- 3. the same names elsewhere
	add("\n==== things named like the hidden ones, anywhere")
	local wanted = {}
	for _, list in pairs(hiddenNames) do for _, n in ipairs(list) do if not tonumber(n) and n ~= "none" then wanted[n:lower()] = true end end end
	local n = 0
	for _, root in ipairs({ RS, workspace, game:GetService("Lighting"), game:GetService("ReplicatedFirst"), game:GetService("StarterGui") }) do
		for _, d in ipairs(root:GetDescendants()) do
			if wanted[d.Name:lower()] and n < 200 and not (playerMenu and d:IsDescendantOf(playerMenu)) and not (originalMenu and d:IsDescendantOf(originalMenu)) then
				n = n + 1
				add("  " .. clean(d:GetFullName()) .. "  " .. describe(d))
			end
		end
	end
	if n == 0 then add("  none") end
end)
if not ok then add("ERROR: " .. tostring(err)) end
save("report.txt", table.concat(lines, "\n"))
summary[#summary + 1] = "report: workspace/" .. folder .. "/report.txt (" .. #lines .. " lines)"
copy()

-- 4. client scripts
task.spawn(function()
	if not decompile then summary[#summary + 1] = "decompile not available" copy() return end
	local words = { "arenatab", "maptab", "boost1", "boost2", "gladiator", '"rain"', '"war"', "arena", "boost" }
	local seen, list = {}, {}
	local function take(s)
		if typeof(s) == "Instance" and (s:IsA("LocalScript") or s:IsA("ModuleScript")) and not seen[s] then seen[s] = true list[#list + 1] = s end
	end
	for _, root in ipairs({ me:FindFirstChildOfClass("PlayerGui"), me:FindFirstChild("PlayerScripts"), me.Character, RS, game:GetService("ReplicatedFirst") }) do
		for _, s in ipairs(root and root:GetDescendants() or {}) do take(s) end
	end
	pcall(function() for _, s in ipairs(getloadedmodules and getloadedmodules() or {}) do take(s) end end)
	pcall(function() for _, s in ipairs(getnilinstances and getnilinstances() or {}) do take(s) end end)
	local index, found = {}, 0
	for i, s in ipairs(list) do
		local okD, src = pcall(decompile, s)
		if i % 5 == 0 then task.wait() end
		if okD and type(src) == "string" then
			local low, hits = src:lower(), {}
			for _, w in ipairs(words) do
				local count = select(2, low:gsub(w:gsub("%p", "%%%0"), ""))
				if count > 0 then hits[#hits + 1] = w .. " x" .. count end
			end
			if #hits > 0 then
				found = found + 1
				local okN, full = pcall(function() return s:GetFullName() end)
				local name = clean(okN and full or s.Name):gsub("[^%w%._<>-]", "_")
				save(name .. ".lua", src)
				index[#index + 1] = name .. "  (" .. table.concat(hits, ", ") .. ")"
				hitLines[#hitLines + 1] = "\n==== " .. name
				local srcLines, shown = {}, {}
				for line in (src .. "\n"):gmatch("(.-)\n") do srcLines[#srcLines + 1] = line end
				for k, line in ipairs(srcLines) do
					local l = line:lower()
					for _, w in ipairs(words) do
						if l:find(w, 1, true) then
							for j = math.max(1, k - 4), math.min(#srcLines, k + 4) do
								if not shown[j] then shown[j] = true hitLines[#hitLines + 1] = string.format("%5d  %s", j, srcLines[j]) end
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
	summary[#summary + 1] = ("scripts checked: %d, mentioning arena / map: %d (scripts.txt, hits.txt)"):format(#list, found)
	copy()
end)
