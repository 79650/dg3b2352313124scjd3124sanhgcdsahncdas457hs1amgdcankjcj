-- Qustah twitter decompile: everything about the game's codes (the code box sends startevent "addtwitter", used codes
-- sit in statz.twitter). Run it anywhere, then type a wrong code (like test) in the code box and press Enter:
--   1. statz.twitter: every used code with its value and attributes
--   2. the code box (Main.Customization.Codes) and everything around it, in PlayerGui and ReplicatedStorage
--   3. anything named like twitter / code / promo anywhere in ReplicatedStorage, Workspace, PlayerGui and the player
--      (a list of live codes, if the game keeps one on the client)
--   4. for 60 s: every startevent call and everything the server sends back on any RemoteEvent (the answer to a code)
--   5. every client script that mentions the code box or twitter, decompiled whole, with the lines around each hit
-- Saves to QustahTwitterDecomp/ (report.txt, calls.txt, hits.txt, one .lua per script) and copies a summary.
local RS = game:GetService("ReplicatedStorage")
local me = game:GetService("Players").LocalPlayer
local folder = "QustahTwitterDecomp"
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
		for k, x in pairs(v) do parts[#parts + 1] = tostring(k) .. "=" .. show(x) end
		return "{" .. table.concat(parts, ", ") .. "}"
	end
	return type(v) == "string" and string.format("%q", v) or tostring(v)
end
local function describe(inst)
	local parts = { inst.Name .. " [" .. inst.ClassName .. "]" }
	if inst:IsA("ValueBase") then pcall(function() parts[#parts + 1] = "= " .. show(inst.Value) end) end
	pcall(function() if inst.Text ~= nil and inst.Text ~= "" then parts[#parts + 1] = string.format("text=%q", inst.Text) end end)
	pcall(function() if inst:IsA("TextBox") and inst.PlaceholderText ~= "" then parts[#parts + 1] = string.format("placeholder=%q", inst.PlaceholderText) end end)
	if inst:IsA("GuiObject") then parts[#parts + 1] = "visible=" .. tostring(inst.Visible) end
	local attrs = {}
	pcall(function() for k, v in pairs(inst:GetAttributes()) do attrs[#attrs + 1] = k .. "=" .. tostring(v) end end)
	if #attrs > 0 then parts[#parts + 1] = "{" .. table.concat(attrs, ", ") .. "}" end
	return table.concat(parts, " ")
end
local function dump(inst, depth, indent)
	add(indent .. describe(inst))
	if depth <= 0 then return end
	for _, c in ipairs(inst:GetChildren()) do dump(c, depth - 1, indent .. "  ") end
end

local ok, err = pcall(function()
	-- 1. used codes
	local st = me:FindFirstChild("statz")
	local used = st and st:FindFirstChild("twitter")
	add("==== statz.twitter: " .. (used and (#used:GetChildren() .. " codes") or "MISSING"))
	if used then
		add("  " .. describe(used))
		local kids = used:GetChildren()
		table.sort(kids, function(a, b) return a.Name:lower() < b.Name:lower() end)
		for _, c in ipairs(kids) do dump(c, 2, "    ") end
	end

	-- 2. the code box and its parent
	for _, root in ipairs({ me:FindFirstChildOfClass("PlayerGui"), RS }) do
		local main = root and root:FindFirstChild("Main")
		local custo = main and main:FindFirstChild("Customization")
		local box = custo and custo:FindFirstChild("Codes")
		add("\n==== code box in " .. (root and root.Name or "?") .. ": " .. (box and box:GetFullName() or "MISSING"))
		if box then dump(box, 3, "  ") end
		if custo then
			add("  -- Customization children:")
			for _, c in ipairs(custo:GetChildren()) do add("    " .. describe(c)) end
		end
	end

	-- 3. names like twitter / code / promo
	add("\n==== names with twitter / code / promo (first 300)")
	local n = 0
	for _, root in ipairs({ RS, workspace, me:FindFirstChildOfClass("PlayerGui"), me }) do
		for _, d in ipairs(root and root:GetDescendants() or {}) do
			local low = d.Name:lower()
			if (low:find("twitter", 1, true) or low:find("promo", 1, true) or low == "codes" or low == "code" or low:find("redeem", 1, true))
				and n < 300 and not (used and d:IsDescendantOf(used)) then
				n = n + 1
				add("  " .. d:GetFullName() .. "  " .. describe(d) .. "  (" .. #d:GetChildren() .. " children)")
			end
		end
	end
end)
if not ok then add("ERROR: " .. tostring(err)) end
save("report.txt", table.concat(lines, "\n"))
summary[#summary + 1] = "report: workspace/" .. folder .. "/report.txt (" .. #lines .. " lines)"
summary[#summary + 1] = "now type a wrong code (like test) in the code box and press Enter (60 s)"
copy()

-- 4. remotes for 60 s
task.spawn(function()
	local links = {}
	local function onClient(remote)
		if not remote:IsA("RemoteEvent") then return end
		local okC, link = pcall(function()
			return remote.OnClientEvent:Connect(function(...)
				local args, parts = { ... }, {}
				for i = 1, select("#", ...) do parts[i] = show(args[i]) end
				calls[#calls + 1] = string.format("%.1f  IN  %s(%s)", os.clock(), remote:GetFullName(), table.concat(parts, ", "))
			end)
		end)
		if okC then links[#links + 1] = link end
	end
	for _, root in ipairs({ RS, me, workspace }) do
		for _, d in ipairs(root:GetDescendants()) do onClient(d) end
	end
	local event = me:FindFirstChild("startevent")
	local old
	local logging = true
	if event and hookmetamethod and getnamecallmethod then
		old = hookmetamethod(game, "__namecall", function(self, ...)
			if logging and self == event and getnamecallmethod() == "FireServer" then
				local args, parts = { ... }, {}
				for i = 1, select("#", ...) do parts[i] = show(args[i]) end
				calls[#calls + 1] = string.format("%.1f  OUT startevent(%s)", os.clock(), table.concat(parts, ", "))
			end
			return old(self, ...)
		end)
	else
		summary[#summary + 1] = "outgoing log: hookmetamethod not available"
	end
	task.wait(60)
	logging = false
	for _, link in ipairs(links) do pcall(function() link:Disconnect() end) end
	save("calls.txt", table.concat(calls, "\n"))
	summary[#summary + 1] = "remote calls: " .. #calls .. " (calls.txt)"
	copy()
end)

-- 5. client scripts
task.spawn(function()
	if not decompile then summary[#summary + 1] = "decompile not available" copy() return end
	local words = { "twitter", "customization.codes", "enter-code", "code accepted", "already used", "invalid code", "promo", "redeem" }
	local seen, list = {}, {}
	local function take(s)
		if typeof(s) == "Instance" and (s:IsA("LocalScript") or s:IsA("ModuleScript")) and not seen[s] then seen[s] = true list[#list + 1] = s end
	end
	for _, root in ipairs({ me:FindFirstChild("PlayerGui"), me:FindFirstChild("PlayerScripts"), me.Character, RS, game:GetService("ReplicatedFirst"), workspace }) do
		for _, s in ipairs(root and root:GetDescendants() or {}) do take(s) end
	end
	pcall(function() for _, s in ipairs(getloadedmodules and getloadedmodules() or {}) do take(s) end end)
	pcall(function() for _, s in ipairs(getnilinstances and getnilinstances() or {}) do take(s) end end)
	pcall(function() for _, s in ipairs(getscripts and getscripts() or {}) do take(s) end end)
	local index, found = {}, 0
	for i, s in ipairs(list) do
		local okD, src = pcall(decompile, s)
		if i % 5 == 0 then task.wait() end
		if okD and type(src) == "string" then
			local low, hits = src:lower(), {}
			for _, w in ipairs(words) do
				local _, count = low:gsub(w:gsub("%p", "%%%0"), "")
				if count > 0 then hits[#hits + 1] = w .. " x" .. count end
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
							for k = math.max(1, n - 8), math.min(#srcLines, n + 8) do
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
	summary[#summary + 1] = "scripts checked: " .. #list .. ", with twitter / code words: " .. found
	summary[#summary + 1] = "list: workspace/" .. folder .. "/scripts.txt · lines around hits: hits.txt"
	copy()
end)
