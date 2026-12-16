-- Qustah hidden check: are the menu's hidden scrolls (swordflame, swordair, swordshock, swordliquid, swordstone) still
-- in the game, and do they still spawn?
--   1. what the client has for each: spawn entry (GLOBALTIME.clienttell: time, place, rarity), the move itself
--      (ReplicatedStorage.alljutsu), anything else named after it in ReplicatedStorage / workspace, and whether u own it
--   2. every client script that names one of them, decompiled (QustahHiddenCheck/ folder)
--   3. then it keeps watching: every scroll that spawns (a model with an "sh" part in workspace or GLOBALTIME) is
--      logged with the game time, hidden ones marked. Stand on a hidden one's map at its spawn time to see it.
--      A spawn time is only a chance (rarity 1/N), so one miss proves nothing; a hit proves it still spawns.
-- Report: copied to the clipboard and saved as QustahHiddenCheck/report.txt (updated on every spawn).
-- Stop the watch: getgenv().QustahHiddenCheckStop = true (or rejoin).
local RS = game:GetService("ReplicatedStorage")
local me = game:GetService("Players").LocalPlayer
local env = (getgenv and getgenv()) or _G
env.QustahHiddenCheckStop = false
local codes = { "swordflame", "swordair", "swordshock", "swordliquid", "swordstone" }
local isHidden = {}
for _, c in ipairs(codes) do isHidden[c] = true end
local folder = "QustahHiddenCheck"
pcall(function() if makefolder and not (isfolder and isfolder(folder)) then makefolder(folder) end end)

local lines, spawns = {}, {}
local function add(s) lines[#lines + 1] = tostring(s) end
local function clean(s) return (tostring(s):gsub(me.Name, "<you>"):gsub(me.DisplayName, "<you>")) end
local function save()
	local text = clean(table.concat(lines, "\n") .. "\n\n== spawns seen (game time · scroll · where)\n"
		.. (#spawns == 0 and "  none yet" or table.concat(spawns, "\n")))
	if writefile then pcall(writefile, folder .. "/report.txt", text) end
	return text
end
local function copy()
	local text = save()
	local set = setclipboard or toclipboard or set_clipboard or (Clipboard and Clipboard.set)
	if set then pcall(set, text) end
	print(text)
end
local function gameTime()
	local g = workspace:FindFirstChild("GLOBALTIME")
	local v = g and g:FindFirstChild("globalesttime")
	return v and tostring(v.Value) or "?"
end

-- 1. what the client has
local ok, err = pcall(function()
	local ct = workspace:FindFirstChild("GLOBALTIME") and workspace.GLOBALTIME:FindFirstChild("clienttell")
	local aj = RS:FindFirstChild("alljutsu")
	local statz = me:FindFirstChild("statz")
	local unlocked = statz and statz:FindFirstChild("unlocked")
	add("game time now: " .. gameTime())
	for _, code in ipairs(codes) do
		add("\n== " .. code)
		local e = ct and ct:FindFirstChild(code)
		if e then
			local loc, rar = e:FindFirstChild("location"), e:FindFirstChild("rarity")
			add(("  spawn entry: %s (AM/PM) · %s · rarity 1/%s"):format(tostring(e.Value), loc and tostring(loc.Value) or "?", rar and tostring(rar.Value) or "?"))
		else
			add("  spawn entry: NONE")
		end
		local move = aj and aj:FindFirstChild(code, true)
		add("  move: " .. (move and move:GetFullName() or "NONE"))
		if move then
			local real = move:FindFirstChild("REALNAME")
			add("    name: " .. (real and tostring(real.Value) or "?") .. " · " .. #move:GetDescendants() .. " things inside")
			for _, d in ipairs(move:GetDescendants()) do
				if d:IsA("LuaSourceContainer") then add("    script: " .. d:GetFullName() .. " [" .. d.ClassName .. "]") end
			end
		end
		local others = {}
		for _, root in ipairs({ RS, workspace }) do
			for _, d in ipairs(root:GetDescendants()) do
				if d.Name:lower():find(code, 1, true) and d ~= move and d ~= e and not (move and d:IsDescendantOf(move)) and not (e and d:IsDescendantOf(e)) then
					if #others < 15 then others[#others + 1] = d:GetFullName() .. " [" .. d.ClassName .. "]" end
				end
			end
		end
		add("  other things named after it: " .. (#others == 0 and "none" or ""))
		for _, o in ipairs(others) do add("    " .. o) end
		add("  u own it: " .. tostring(unlocked and (unlocked:FindFirstChild(code) or unlocked:FindFirstChild(code .. "scroll")) ~= nil))
	end
end)
if not ok then add("ERROR: " .. tostring(err)) end
copy()

-- 2. client scripts that name them (slow; the report is copied again when done)
task.spawn(function()
	if not decompile then add("\ndecompile not available") copy() return end
	local seen, list = {}, {}
	local function take(s)
		if typeof(s) == "Instance" and (s:IsA("LocalScript") or s:IsA("ModuleScript")) and not seen[s] then seen[s] = true list[#list + 1] = s end
	end
	for _, root in ipairs({ me:FindFirstChild("PlayerGui"), me:FindFirstChild("PlayerScripts"), me.Character, RS, game:GetService("ReplicatedFirst"), workspace }) do
		for _, s in ipairs(root and root:GetDescendants() or {}) do take(s) end
	end
	pcall(function() for _, s in ipairs(getloadedmodules and getloadedmodules() or {}) do take(s) end end)
	pcall(function() for _, s in ipairs(getnilinstances and getnilinstances() or {}) do take(s) end end)
	local found = 0
	add("\n== client scripts naming them (" .. #list .. " checked)")
	for i, s in ipairs(list) do
		local okD, src = pcall(decompile, s)
		if i % 5 == 0 then task.wait() end
		if okD and type(src) == "string" then
			local low, hits = src:lower(), {}
			for _, code in ipairs(codes) do
				local _, n = low:gsub(code, "")
				if n > 0 then hits[#hits + 1] = code .. " x" .. n end
			end
			if #hits > 0 then
				found = found + 1
				local okN, full = pcall(function() return s:GetFullName() end)
				local name = clean(okN and full or s.Name):gsub("[^%w%._<>-]", "_")
				if writefile then pcall(writefile, folder .. "/" .. name .. ".lua", clean(src)) end
				add("  " .. name .. "  (" .. table.concat(hits, ", ") .. ")")
			end
		end
	end
	if found == 0 then add("  none") end
	copy()
end)

-- 3. the watch
local seenModels = setmetatable({}, { __mode = "k" })
local function check(model)
	if seenModels[model] or not model:IsA("Model") then return end
	local sh = model:FindFirstChild("sh") or model:WaitForChild("sh", 2)
	if not (sh and sh:IsA("BasePart")) then return end
	seenModels[model] = true
	local mark = isHidden[model.Name] and "  <<< HIDDEN ONE" or ""
	spawns[#spawns + 1] = (("  %s · %s · (%.0f, %.0f, %.0f)%s"):format(gameTime(), model.Name, sh.Position.X, sh.Position.Y, sh.Position.Z, mark))
	save()
	if mark ~= "" then copy() print("[Qustah] hidden scroll spawned: " .. model.Name) end
end
for _, root in ipairs({ workspace, workspace:FindFirstChild("GLOBALTIME") }) do
	if root then
		for _, c in ipairs(root:GetChildren()) do task.spawn(check, c) end
		local link
		link = root.ChildAdded:Connect(function(c)
			if env.QustahHiddenCheckStop then link:Disconnect() return end
			task.spawn(check, c)
		end)
	end
end
print("[Qustah] hidden check: watching scroll spawns (stop: getgenv().QustahHiddenCheckStop = true)")
