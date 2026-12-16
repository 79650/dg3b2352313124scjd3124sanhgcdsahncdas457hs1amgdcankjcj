-- Qustah block decompile: everything about blocking and block break.
--   1. the block objects on ur character: combat (deflect, damagecounter, block values...), the BLOCKBAR gui on the
--      HumanoidRootPart, and every object whose name has block / deflect / guard in it, with values
--   2. every client script that mentions block break, the block bar or blocking, decompiled, with the lines around
--      each hit (the block bar module itself included: its full source is saved too)
--   3. for 30 s: what u send while blocking (combat.update calls, "fixmouse" left out) and what the block values do,
--      so block, get hit, let go: the order of events shows up
-- Saves to QustahBlockDecomp/ (report.txt, hits.txt, live.txt, one .lua per script) and copies a summary.
local RS = game:GetService("ReplicatedStorage")
local me = game:GetService("Players").LocalPlayer
local folder = "QustahBlockDecomp"
local lines, hitLines, live, summary = {}, {}, {}, {}
local started = os.clock()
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
local function blocky(name)
	local l = name:lower()
	return l:find("block", 1, true) or l:find("deflect", 1, true) or l:find("guard", 1, true) or l:find("parry", 1, true)
end

-- 1. the objects
local char = me.Character
local ok, err = pcall(function()
	local combat = char and char:FindFirstChild("combat")
	add("==== combat (on ur character), 2 levels")
	if combat then dump(combat, "  ", 2) else add("  MISSING") end
	local root = char and char:FindFirstChild("HumanoidRootPart")
	local bar = root and root:FindFirstChild("BLOCKBAR")
	add("\n==== HumanoidRootPart.BLOCKBAR")
	if bar then dump(bar, "  ", 4) else add("  MISSING") end
	add("\n==== anything named block / deflect / guard / parry (character, player, ReplicatedStorage)")
	local n = 0
	for _, root2 in ipairs({ char, me, RS }) do
		for _, d in ipairs(root2 and root2:GetDescendants() or {}) do
			if blocky(d.Name) and n < 300 then
				n = n + 1
				add("  " .. clean(d:GetFullName()) .. "  " .. describe(d))
			end
		end
	end
end)
if not ok then add("ERROR: " .. tostring(err)) end
save("report.txt", table.concat(lines, "\n"))
summary[#summary + 1] = "report: workspace/" .. folder .. "/report.txt (" .. #lines .. " lines)"

-- 3. live: what is sent, what the block values do (30 s)
local running = true
local function note(s)
	if running and #live < 2000 then live[#live + 1] = string.format("%6.2f  %s", os.clock() - started, tostring(s)) end
end
local old
if hookmetamethod and getnamecallmethod then
	old = hookmetamethod(game, "__namecall", (newcclosure or function(f) return f end)(function(self, ...)
		if running and not (checkcaller and checkcaller()) then
			local method = getnamecallmethod()
			if method == "FireServer" or method == "InvokeServer" then
				local args = { ... }
				if args[1] ~= "fixmouse" then
					task.spawn(note, method .. " " .. show(self) .. "  " .. show(args))
				end
			end
		end
		return old(self, ...)
	end))
end
local links = {}
for _, d in ipairs(char and char:GetDescendants() or {}) do
	if d:IsA("ValueBase") and blocky(d.Name) or (d:IsA("ValueBase") and (d.Name == "damagecounter")) then
		links[#links + 1] = d.Changed:Connect(function(v) note("value " .. clean(d:GetFullName()) .. " = " .. show(v)) end)
	end
end
local bar = char and char:FindFirstChild("HumanoidRootPart") and char.HumanoidRootPart:FindFirstChild("BLOCKBAR")
if bar and bar:IsA("LayerCollector") then
	links[#links + 1] = bar:GetPropertyChangedSignal("Enabled"):Connect(function() note("BLOCKBAR enabled = " .. tostring(bar.Enabled)) end)
end
local hum = char and char:FindFirstChildOfClass("Humanoid")
if hum then
	links[#links + 1] = hum.HealthChanged:Connect(function(h) note(("health %.0f"):format(h)) end)
end
print("[Qustah] block decompile: recording 30 s, block now (get hit, let go)")
task.delay(30, function()
	running = false
	for _, l in ipairs(links) do l:Disconnect() end
	save("live.txt", table.concat(live, "\n"))
	summary[#summary + 1] = ("live: %d events (live.txt)"):format(#live)
	copy()
end)

-- 2. client scripts (slow; runs alongside the recording)
task.spawn(function()
	if not decompile then summary[#summary + 1] = "decompile not available" copy() return end
	local words = { "blockbreak", "blockbar", "increasecooldown", "returncooldown", "overheat", "deflect", "isblocking", "blocking",
		'"block"', "'block'", "damagecounter", "perfectblock", "parry" }
	local seen, list = {}, {}
	local function take(s)
		if typeof(s) == "Instance" and (s:IsA("LocalScript") or s:IsA("ModuleScript")) and not seen[s] then seen[s] = true list[#list + 1] = s end
	end
	for _, root in ipairs({ char, me:FindFirstChildOfClass("PlayerGui"), me:FindFirstChild("PlayerScripts"), me:FindFirstChild("Backpack"), RS, game:GetService("ReplicatedFirst") }) do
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
	summary[#summary + 1] = ("scripts checked: %d, about blocking: %d (scripts.txt, hits.txt)"):format(#list, found)
	copy()
end)
