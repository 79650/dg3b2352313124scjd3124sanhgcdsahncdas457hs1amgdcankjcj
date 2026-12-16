-- Qustah menu decompile: how the Sub Abilities menu (Main.ingame.Menu.JutsuTab) lays out its sections, to see if the
-- hidden scrolls' old section ("[...]" header, like [Taijutsu-Arts]) is still there and can come back.
--   1. both copies of the menu (PlayerGui and ReplicatedStorage): every header / label / frame / layout object with
--      its text, visibility, position, size, LayoutOrder, ZIndex; every button with the same (hidden ones marked),
--      sorted top to bottom
--   2. any text anywhere in PlayerGui / ReplicatedStorage that looks like a section header ("[...]"), visible or not
--   3. every client script that mentions the menu, its headers or the hidden codes, decompiled, with the lines around
--      each hit
-- Saves to QustahMenuDecomp/ (report.txt, hits.txt, one .lua per script) and copies a summary.
local RS = game:GetService("ReplicatedStorage")
local me = game:GetService("Players").LocalPlayer
local folder = "QustahMenuDecomp"
local hiddenCodes = { "swordflame", "swordair", "swordshock", "swordliquid", "swordstone" }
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

local function udim2(u) return u and string.format("{%.2f,%d,%.2f,%d}", u.X.Scale, u.X.Offset, u.Y.Scale, u.Y.Offset) or "?" end
local function describe(inst)
	local parts = { inst.Name .. " [" .. inst.ClassName .. "]" }
	pcall(function() if inst.Text ~= nil and inst.Text ~= "" then parts[#parts + 1] = string.format("text=%q", inst.Text) end end)
	if inst:IsA("GuiObject") then
		parts[#parts + 1] = "visible=" .. tostring(inst.Visible)
		parts[#parts + 1] = "pos=" .. udim2(inst.Position)
		parts[#parts + 1] = "size=" .. udim2(inst.Size)
		parts[#parts + 1] = "order=" .. tostring(inst.LayoutOrder)
		parts[#parts + 1] = "z=" .. tostring(inst.ZIndex)
		pcall(function() if inst.Image ~= nil and inst.Image ~= "" then parts[#parts + 1] = "image=" .. inst.Image end end)
	elseif inst:IsA("UIGridStyleLayout") then
		pcall(function() parts[#parts + 1] = "sort=" .. tostring(inst.SortOrder) end)
		pcall(function() parts[#parts + 1] = "cell=" .. udim2(inst.CellSize) .. " pad=" .. udim2(inst.CellPadding) end)
		pcall(function() parts[#parts + 1] = "pad=" .. tostring(inst.Padding) end)
	elseif inst:IsA("ValueBase") then
		pcall(function() parts[#parts + 1] = "= " .. tostring(inst.Value) end)
	end
	local attrs = {}
	pcall(function() for k, v in pairs(inst:GetAttributes()) do attrs[#attrs + 1] = k .. "=" .. tostring(v) end end)
	if #attrs > 0 then parts[#parts + 1] = "{" .. table.concat(attrs, ", ") .. "}" end
	return table.concat(parts, " ")
end
local function jutsuTab(root)
	local main = root and root:FindFirstChild("Main")
	local ingame = main and main:FindFirstChild("ingame")
	local menu = ingame and ingame:FindFirstChild("Menu")
	return menu and menu:FindFirstChild("JutsuTab")
end

-- 1. the menu, both copies
local ok, err = pcall(function()
	for _, pair in ipairs({ { "PlayerGui", jutsuTab(me:FindFirstChildOfClass("PlayerGui")) }, { "ReplicatedStorage", jutsuTab(RS) } }) do
		local where, tab = pair[1], pair[2]
		add("\n==== JutsuTab in " .. where .. ": " .. (tab and describe(tab) or "MISSING"))
		if tab then
			pcall(function() add("  canvas=" .. udim2(tab.CanvasSize)) end)
			local headers, buttons, others = {}, {}, {}
			for _, c in ipairs(tab:GetChildren()) do
				if c:IsA("ImageButton") then buttons[#buttons + 1] = c
				elseif c:IsA("TextLabel") or c:IsA("TextButton") then headers[#headers + 1] = c
				else others[#others + 1] = c end
			end
			local function byY(a, b)
				local ya, yb = a.Position.Y.Offset + a.Position.Y.Scale * 10000, b.Position.Y.Offset + b.Position.Y.Scale * 10000
				if ya ~= yb then return ya < yb end
				if a.LayoutOrder ~= b.LayoutOrder then return a.LayoutOrder < b.LayoutOrder end
				return a.Position.X.Offset < b.Position.X.Offset
			end
			table.sort(headers, byY)
			table.sort(buttons, byY)
			add("  -- headers / labels: " .. #headers)
			for _, h in ipairs(headers) do
				add("    " .. describe(h))
				for _, d in ipairs(h:GetDescendants()) do add("      " .. describe(d)) end
			end
			add("  -- other children (layouts, frames...): " .. #others)
			for _, o in ipairs(others) do
				add("    " .. describe(o))
				for _, d in ipairs(o:GetDescendants()) do add("      " .. describe(d)) end
			end
			add("  -- buttons top to bottom: " .. #buttons)
			for _, b in ipairs(buttons) do
				local mark = table.find(hiddenCodes, b.Name) and "   <<< hidden scroll" or (not b.Visible and "   (hidden)" or "")
				add("    " .. describe(b) .. mark)
			end
		end
	end

	-- 2. section-like texts anywhere
	add("\n==== texts that look like a section header, anywhere")
	local n = 0
	for _, root in ipairs({ me:FindFirstChildOfClass("PlayerGui"), RS }) do
		for _, d in ipairs(root and root:GetDescendants() or {}) do
			local okT, text = pcall(function() return d.Text end)
			if okT and type(text) == "string" and text:match("^%s*%[.+%]%s*$") and n < 200 then
				n = n + 1
				add("  " .. d:GetFullName() .. "  " .. describe(d))
			end
		end
	end
end)
if not ok then add("ERROR: " .. tostring(err)) end
save("report.txt", table.concat(lines, "\n"))
summary[#summary + 1] = "report: workspace/" .. folder .. "/report.txt (" .. #lines .. " lines)"
copy()

-- 3. client scripts
task.spawn(function()
	if not decompile then summary[#summary + 1] = "decompile not available" copy() return end
	local words = { "jutsutab", "race-spec", "racespec", "taijutsu-arts", "amt", "canvassize" }
	for _, c in ipairs(hiddenCodes) do words[#words + 1] = c end
	local seen, list = {}, {}
	local function take(s)
		if typeof(s) == "Instance" and (s:IsA("LocalScript") or s:IsA("ModuleScript")) and not seen[s] then seen[s] = true list[#list + 1] = s end
	end
	for _, root in ipairs({ me:FindFirstChild("PlayerGui"), me:FindFirstChild("PlayerScripts"), me.Character, RS, game:GetService("ReplicatedFirst") }) do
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
				-- ("amt" only as a whole word: it is the headers' name)
				local pattern = w == "amt" and "%f[%w]amt%f[%W]" or w:gsub("%-", "%%-")
				local _, n = low:gsub(pattern, "")
				if n > 0 then hits[#hits + 1] = w .. " x" .. n end
			end
			if #hits > 0 then
				found = found + 1
				local okN, full = pcall(function() return s:GetFullName() end)
				local name = clean(okN and full or s.Name):gsub("[^%w%._<>-]", "_")
				save(name .. ".lua", src)
				index[#index + 1] = name .. "  (" .. table.concat(hits, ", ") .. ")"
				hitLines[#hitLines + 1] = "\n==== " .. name
				local srcLines = {}
				for line in (src .. "\n"):gmatch("(.-)\n") do srcLines[#srcLines + 1] = line end
				local shown = {}
				for n, line in ipairs(srcLines) do
					local l = line:lower()
					for _, w in ipairs(words) do
						if w ~= "amt" and l:find(w, 1, true) or (w == "amt" and l:find("%f[%w]amt%f[%W]")) then
							for k = math.max(1, n - 3), math.min(#srcLines, n + 3) do
								if not shown[k] then shown[k] = true hitLines[#hitLines + 1] = string.format("%5d  %s", k, srcLines[k]) end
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
	summary[#summary + 1] = "scripts checked: " .. #list .. ", with menu words: " .. found
	summary[#summary + 1] = "list: workspace/" .. folder .. "/scripts.txt · lines around hits: hits.txt"
	copy()
end)
