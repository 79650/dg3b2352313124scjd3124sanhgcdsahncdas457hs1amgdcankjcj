-- Qustah code decompile: how the main menu's code box (Edit › YouTube Code) redeems a code, and where the game keeps
-- the codes u already used. Run it in the main menu, then type any wrong code (like "test") in the box and press Enter:
--   1. every TextBox that looks like the code box (name / placeholder / text with "code" or "youtube"), with its path
--   2. every startevent call for 60 s (the code box's remote and its arguments)
--   3. statz and gamepasses: child names (to find a "used codes" folder and the Server Creator pass)
--   4. every client script that mentions the code box or its messages, decompiled, with the lines around each hit
-- Saves to QustahCodeDecomp/ (report.txt, calls.txt, hits.txt, one .lua per script) and copies a summary.
local RS = game:GetService("ReplicatedStorage")
local me = game:GetService("Players").LocalPlayer
local folder = "QustahCodeDecomp"
local lines, calls, hitLines, summary = {}, {}, {}, {}
local function add(s) lines[#lines + 1] = tostring(s) end
local function clean(s) return (tostring(s):gsub(me.Name, "<you>"):gsub(me.DisplayName, "<you>"):gsub(tostring(me.UserId), "<id>")) end
local function save(name, text) if writefile then pcall(writefile, folder .. "/" .. name, clean(text)) end end
pcall(function() if makefolder and not (isfolder and isfolder(folder)) then makefolder(folder) end end)
local function copy()
	local text = clean(table.concat(summary, "\n"))
	print(text)
	local set = setclipboard or toclipboard or set_clipboard or (Clipboard and Clipboard.set)
	if set then pcall(set, text) end
end
local function show(v)
	if typeof(v) == "Instance" then
		local ok, full = pcall(function() return v:GetFullName() end)
		return "<" .. (ok and full or v.Name) .. ">"
	end
	if type(v) == "table" then
		local parts = {}
		for k, x in pairs(v) do parts[#parts + 1] = tostring(k) .. "=" .. tostring(x) end
		return "{" .. table.concat(parts, ", ") .. "}"
	end
	return type(v) == "string" and string.format("%q", v) or tostring(v)
end

-- 1. code boxes
local ok, err = pcall(function()
	add("==== text boxes with code / youtube")
	for _, root in ipairs({ me:FindFirstChildOfClass("PlayerGui"), RS }) do
		for _, d in ipairs(root and root:GetDescendants() or {}) do
			if d:IsA("TextBox") or d:IsA("TextButton") or d:IsA("TextLabel") then
				local text = (d.Name .. " " .. tostring(d.Text) .. " " .. tostring(d:IsA("TextBox") and d.PlaceholderText or "")):lower()
				if text:find("code", 1, true) or text:find("youtube", 1, true) or text:find("redeem", 1, true) then
					add(string.format("  %s [%s] text=%q visible=%s", d:GetFullName(), d.ClassName, d.Text, tostring(d.Visible)))
				end
			end
		end
	end
	-- 3. where used codes and passes could live
	for _, name in ipairs({ "statz", "gamepasses" }) do
		local f = me:FindFirstChild(name)
		add("\n==== " .. name .. ": " .. (f and (#f:GetChildren() .. " children") or "MISSING"))
		for _, c in ipairs(f and f:GetChildren() or {}) do
			local value = ""
			if c:IsA("ValueBase") then pcall(function() value = " = " .. tostring(c.Value) end) end
			add("  " .. c.Name .. " [" .. c.ClassName .. "]" .. value .. (#c:GetChildren() > 0 and ("  (" .. #c:GetChildren() .. " children)") or ""))
			if c.Name:lower():find("code", 1, true) then
				for _, x in ipairs(c:GetChildren()) do add("    " .. x.Name .. " [" .. x.ClassName .. "]") end
			end
		end
	end
end)
if not ok then add("ERROR: " .. tostring(err)) end
save("report.txt", table.concat(lines, "\n"))
summary[#summary + 1] = "report: workspace/" .. folder .. "/report.txt (" .. #lines .. " lines)"
summary[#summary + 1] = "now type a wrong code (like test) in the code box and press Enter (60 s)"
copy()

-- 2. startevent calls for 60 s
task.spawn(function()
	local event = me:FindFirstChild("startevent")
	if not (event and hookmetamethod and getnamecallmethod) then
		summary[#summary + 1] = "remote log: hookmetamethod not available"
		copy()
		return
	end
	local old
	local logging = true
	old = hookmetamethod(game, "__namecall", function(self, ...)
		if logging and self == event and getnamecallmethod() == "FireServer" then
			local args = { ... }
			local parts = {}
			for i = 1, select("#", ...) do parts[i] = show(args[i]) end
			calls[#calls + 1] = string.format("%.1f  FireServer(%s)", os.clock(), table.concat(parts, ", "))
		end
		return old(self, ...)
	end)
	task.wait(60)
	logging = false
	save("calls.txt", table.concat(calls, "\n"))
	summary[#summary + 1] = "startevent calls: " .. #calls .. " (calls.txt)"
	for i = 1, math.min(#calls, 10) do summary[#summary + 1] = "  " .. calls[i] end
	copy()
end)

-- 4. client scripts
task.spawn(function()
	if not decompile then summary[#summary + 1] = "decompile not available" copy() return end
	local words = { "youtube", "code accepted", "already used", "redeem", "ytcode", "codebox", "invalid code", "promo" }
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
				local _, n = low:gsub(w:gsub("%p", "%%%0"), "")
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
						if l:find(w, 1, true) then
							for k = math.max(1, n - 6), math.min(#srcLines, n + 6) do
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
	summary[#summary + 1] = "scripts checked: " .. #list .. ", with code words: " .. found
	summary[#summary + 1] = "list: workspace/" .. folder .. "/scripts.txt · lines around hits: hits.txt"
	copy()
end)
