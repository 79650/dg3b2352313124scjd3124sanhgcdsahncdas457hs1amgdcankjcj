-- Qustah hidden scan: other things the game hides like the Kendo Arts moves (still in the game, Visible = false).
--   1. every list / grid in the game's GUI (a ScrollingFrame, or a frame of many alike children) with hidden items:
--      the item, its image, the move or bloodline it stands for (REALNAME) and whether u have it, PlayerGui and the
--      ReplicatedStorage original side by side
--   2. moves in ReplicatedStorage.alljutsu that have no button anywhere in the game's menu
--   3. spawn entries (GLOBALTIME.clienttell) whose move has no visible button
--   4. client scripts that hide menu things (".Visible = false" next to a menu name), decompiled, with the lines
-- Saves to QustahHiddenScan/ (report.txt, hits.txt, one .lua per script) and copies a summary.
local RS = game:GetService("ReplicatedStorage")
local me = game:GetService("Players").LocalPlayer
local folder = "QustahHiddenScan"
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

local pg = me:FindFirstChildOfClass("PlayerGui")
local aj = RS:FindFirstChild("alljutsu")
local statz = me:FindFirstChild("statz")
local unlocked = statz and statz:FindFirstChild("unlocked")

-- the name a code stands for (alljutsu REALNAME, anywhere in it), indexed once
local names = {}
if aj then
	for _, d in ipairs(aj:GetDescendants()) do
		if d.Name == "REALNAME" and d:IsA("StringValue") and d.Parent and not names[d.Parent.Name] then names[d.Parent.Name] = d.Value end
	end
end
local function baseCode(code) return (code:gsub("^BOSSDROP", ""):gsub("unlock$", "")) end
local function nameOf(code) return names[code] or names[baseCode(code)] end
local function owned(code)
	if not unlocked then return "?" end
	local b = baseCode(code)
	return tostring(unlocked:FindFirstChild(code) ~= nil or unlocked:FindFirstChild(code .. "scroll") ~= nil
		or unlocked:FindFirstChild(b) ~= nil or unlocked:FindFirstChild(b .. "scroll") ~= nil)
end
local function image(o)
	local ok, v = pcall(function() return o.Image end)
	return ok and v and v ~= "" and (" " .. v) or ""
end
local function text(o)
	local ok, v = pcall(function() return o.Text end)
	return ok and v and v ~= "" and string.format(" %q", v) or ""
end

-- 1. lists with hidden items
local hiddenCount, listCount = 0, 0
local function scanList(list, original)
	local items, hidden = 0, {}
	for _, c in ipairs(list:GetChildren()) do
		if c:IsA("GuiButton") or c:IsA("Frame") or c:IsA("ImageLabel") then
			items = items + 1
			if not c.Visible then hidden[#hidden + 1] = c end
		end
	end
	if #hidden == 0 then return end
	listCount = listCount + 1
	add(("\n== %s  (%d items, %d hidden)"):format(clean(list:GetFullName()), items, #hidden))
	for _, c in ipairs(hidden) do
		hiddenCount = hiddenCount + 1
		local name = nameOf(c.Name)
		local twin = original and original:FindFirstChild(c.Name)
		local twinText = original and (twin and (twin:IsA("GuiObject") and (" · original visible=" .. tostring(twin.Visible)) or "") or " · not in the original") or ""
		add(("  %s [%s]%s%s%s · u have it: %s%s"):format(c.Name, c.ClassName, name and (" = " .. name) or "", text(c), image(c), owned(c.Name), twinText))
	end
end
local function walk(root, originalRoot)
	for _, d in ipairs(root:GetDescendants()) do
		local isList = d:IsA("ScrollingFrame")
		if not isList and d:IsA("Frame") then
			local alike, class = 0, nil
			for _, c in ipairs(d:GetChildren()) do
				if c:IsA("GuiButton") then alike = alike + 1 class = class or c.ClassName end
			end
			isList = alike >= 6
		end
		if isList then
			local original
			if originalRoot then
				local rel = d:GetFullName():sub(#root:GetFullName() + 2)
				original = originalRoot
				for part in rel:gmatch("[^%.]+") do original = original and original:FindFirstChild(part) end
			end
			pcall(scanList, d, original)
		end
	end
end
local ok, err = pcall(function()
	add("==== 1. lists with hidden items (PlayerGui; 'original' = the copy in ReplicatedStorage)")
	for _, gui in ipairs(pg and pg:GetChildren() or {}) do
		if gui:IsA("ScreenGui") then walk(gui, RS:FindFirstChild(gui.Name)) end
	end

	-- 2. moves with no menu button at all
	add("\n==== 2. alljutsu moves with no button in the game's menu")
	local menu = pg and pg:FindFirstChild("Main") and pg.Main:FindFirstChild("ingame") and pg.Main.ingame:FindFirstChild("Menu")
	local buttons = {}
	for _, d in ipairs(menu and menu:GetDescendants() or {}) do
		if d:IsA("GuiButton") then buttons[d.Name] = d buttons[baseCode(d.Name)] = buttons[baseCode(d.Name)] or d end
	end
	local missing = {}
	for code, name in pairs(names) do
		if not buttons[code] then missing[#missing + 1] = code .. " = " .. name end
	end
	table.sort(missing)
	add("  " .. #missing .. " (weapons, modes and the like are often kept elsewhere; look for names u know)")
	for _, m in ipairs(missing) do add("  " .. m) end

	-- 3. spawn entries whose move has no visible button
	add("\n==== 3. spawn entries (clienttell) with no visible button")
	local ct = workspace:FindFirstChild("GLOBALTIME") and workspace.GLOBALTIME:FindFirstChild("clienttell")
	for _, e in ipairs(ct and ct:GetChildren() or {}) do
		local b = buttons[e.Name] or buttons[baseCode(e.Name)]
		if not b or (b:IsA("GuiObject") and not b.Visible) then
			local loc = e:FindFirstChild("location")
			add(("  %s%s · %s · %s · button: %s · u have it: %s"):format(e.Name, nameOf(e.Name) and (" = " .. nameOf(e.Name)) or "",
				tostring(e.Value) ~= "" and tostring(e.Value) or "no time", loc and tostring(loc.Value) or "?", b and "hidden" or "none", owned(e.Name)))
		end
	end
end)
if not ok then add("ERROR: " .. tostring(err)) end
save("report.txt", table.concat(lines, "\n"))
summary[#summary + 1] = ("hidden items: %d in %d lists · report: workspace/%s/report.txt"):format(hiddenCount, listCount, folder)
copy()

-- 4. scripts that hide menu things
task.spawn(function()
	if not decompile then summary[#summary + 1] = "decompile not available" copy() return end
	local menuWords = { "jutsutab", "bosstab", "menu", "shop", "ingame" }
	local seen, list = {}, {}
	local function take(s)
		if typeof(s) == "Instance" and (s:IsA("LocalScript") or s:IsA("ModuleScript")) and not seen[s] then seen[s] = true list[#list + 1] = s end
	end
	for _, root in ipairs({ pg, me:FindFirstChild("PlayerScripts"), me.Character, RS, game:GetService("ReplicatedFirst") }) do
		for _, s in ipairs(root and root:GetDescendants() or {}) do take(s) end
	end
	pcall(function() for _, s in ipairs(getloadedmodules and getloadedmodules() or {}) do take(s) end end)
	pcall(function() for _, s in ipairs(getnilinstances and getnilinstances() or {}) do take(s) end end)
	local found, index = 0, {}
	for i, s in ipairs(list) do
		local okD, src = pcall(decompile, s)
		if i % 5 == 0 then task.wait() end
		if okD and type(src) == "string" then
			local srcLines, hits = {}, {}
			for line in (src .. "\n"):gmatch("(.-)\n") do srcLines[#srcLines + 1] = line end
			for n, line in ipairs(srcLines) do
				local l = line:lower()
				if l:find("visible%s*=%s*false") then
					for _, w in ipairs(menuWords) do
						if l:find(w, 1, true) then hits[#hits + 1] = n break end
					end
				end
			end
			if #hits > 0 then
				found = found + 1
				local okN, full = pcall(function() return s:GetFullName() end)
				local name = clean(okN and full or s.Name):gsub("[^%w%._<>-]", "_")
				save(name .. ".lua", src)
				index[#index + 1] = name .. "  (" .. #hits .. " lines)"
				hitLines[#hitLines + 1] = "\n==== " .. name
				local shown = {}
				for _, n in ipairs(hits) do
					for k = math.max(1, n - 2), math.min(#srcLines, n + 2) do
						if not shown[k] then shown[k] = true hitLines[#hitLines + 1] = string.format("%5d  %s", k, srcLines[k]) end
					end
					hitLines[#hitLines + 1] = "  ..."
				end
			end
		end
	end
	save("scripts.txt", table.concat(index, "\n"))
	save("hits.txt", table.concat(hitLines, "\n"))
	summary[#summary + 1] = ("scripts checked: %d, hiding menu things: %d (hits.txt)"):format(#list, found)
	copy()
end)
