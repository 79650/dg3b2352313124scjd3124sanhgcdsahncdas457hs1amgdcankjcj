-- Qustah skill dump: every skill in the game, which ones are escapes (dodge / substitution / counter), and what
-- the players' key slots really hold, so the ESP dodge counter can cover more than Taijutsu Body Dodge.
--   1. ReplicatedStorage.alljutsu: every folder and skill, with REALNAME, type, VBN, cooldown (direct or main.cooldown),
--      stamina, chakra, REQ, stats and flags (flyjutsu, effect script...)          -> skills.txt + skills.json
--   2. escape candidates (dodge, replacement, vanishing image, warp, intangible, counter, combo breaker, reflex...),
--      as a ready Lua list for esp.IsDodgeName                                     -> escapes.txt
--   3. statz.keys of you and every other player: slot -> skill -> cooldown, marking escapes; tells whether other
--      players' slots reach the client at all                                       -> keys.txt
--   4. 30 s watch: every cooldown change on an escape slot, any player               -> watch.txt
--   5. client scripts that mention dodges / substitutions / slot cooldowns, decompiled (slow, last)
-- Saves to the workspace folder QustahSkillDump/ and copies a short summary. Read-only: fires no remote, changes nothing.
local RS = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local Http = game:GetService("HttpService")
local me = Players.LocalPlayer
local folder = "QustahSkillDump"
local WATCH_SECONDS = 30

local function clean(s)
	return (tostring(s):gsub(me.Name, "<you>"):gsub(me.DisplayName, "<you>"))
end
local function save(name, text)
	if writefile then pcall(writefile, folder .. "/" .. name, clean(text)) end
end
pcall(function()
	if makefolder and not (isfolder and isfolder(folder)) then makefolder(folder) end
end)

local summary = {}
local function copy()
	local text = clean(table.concat(summary, "\n"))
	print(text)
	local set = setclipboard or toclipboard or set_clipboard or (Clipboard and Clipboard.set)
	if set and pcall(set, text) then print("[Qustah] summary copied") end
end

local function val(inst, name)
	local v = inst and inst:FindFirstChild(name)
	if v and v:IsA("ValueBase") then return v.Value end
	local a = inst and inst:GetAttribute(name)
	return a
end

-- the skill's icon: its "img" Decal (what the Equip menu shows), else the first image found under it
local function iconOf(skill)
	local img = skill:FindFirstChild("img")
	local ok, tex = pcall(function()
		if img and img:IsA("Decal") then return img.Texture end
		if img and (img:IsA("ImageLabel") or img:IsA("ImageButton")) then return img.Image end
	end)
	if ok and tex and tex ~= "" then return tex end
	for _, d in ipairs(skill:GetDescendants()) do
		local okD, t = pcall(function()
			if d:IsA("Decal") then return d.Texture end
			if d:IsA("ImageLabel") or d:IsA("ImageButton") then return d.Image end
		end)
		if okD and t and t ~= "" and not t:find("id=0") then return t end
	end
	return nil
end

-- escape detection: internal name or REALNAME
local ESCAPE_WORDS = {
	"dodge", "replacement", "vanishing image", "substitut", "intangible", "warp", "flicker",
	"counter", "combo breaker", "combobreaker", "reflex", "logsub", "clonesub", "evade", "blink",
	"hawk illusion", "blaze illusion", "flash step",
}
local NOT_ESCAPE = { "spirit bomb", "barrage", "launch", "fireball" } -- "Vanishing Clone: Barrage" etc. are attacks
local function isEscape(internal, real, folderName)
	local text = (tostring(internal) .. " " .. tostring(real or "")):lower()
	for _, w in ipairs(NOT_ESCAPE) do
		if text:find(w, 1, true) then return false end
	end
	for _, w in ipairs(ESCAPE_WORDS) do
		if text:find(w, 1, true) then return true, w end
	end
	return false
end

----- 1 + 2: the catalogue -----
local skills, byName = {}, {}
local lines, escLines = {}, {}
local ok1, err1 = pcall(function()
	local aj = RS:FindFirstChild("alljutsu")
	if not aj then error("ReplicatedStorage.alljutsu missing") end
	local folders = aj:GetChildren()
	table.sort(folders, function(a, b) return a.Name < b.Name end)
	for _, f in ipairs(folders) do
		local list = f:GetChildren()
		table.sort(list, function(a, b) return a.Name < b.Name end)
		lines[#lines + 1] = "\n== " .. f.Name .. " [" .. f.ClassName .. "] (" .. #list .. ")"
		for _, s in ipairs(list) do
			local real = val(s, "REALNAME")
			if real ~= nil or s:IsA("ModuleScript") then
				local main = s:FindFirstChild("main")
				local statsF = s:FindFirstChild("stats")
				local stats = {}
				if statsF then
					for _, c in ipairs(statsF:GetChildren()) do
						if c:IsA("ValueBase") then stats[c.Name] = c.Value end
					end
				end
				local flags = {}
				for _, c in ipairs(s:GetChildren()) do
					if c:IsA("LocalScript") or c:IsA("Script") then flags[#flags + 1] = c.Name end
				end
				local entry = {
					folder = f.Name,
					name = s.Name,
					real = real,
					type = val(s, "type"),
					vbn = val(s, "VBN"),
					req = val(s, "REQ"),
					cooldown = val(s, "cooldown") or val(main, "cooldown"),
					stamina = val(s, "stamina"),
					chakra = val(main, "chakra") or val(s, "chakra"),
					stats = stats,
					scripts = flags,
					icon = iconOf(s),
				}
				local esc, word = isEscape(s.Name, real, f.Name)
				entry.escape = esc or nil
				skills[#skills + 1] = entry
				byName[s.Name:lower()] = entry
				lines[#lines + 1] = string.format(
					"  %-28s %-40s icon=%s cd=%s sta=%s chk=%s type=%s vbn=%s req=%s scripts=%s%s",
					s.Name, tostring(real), tostring(entry.icon), tostring(entry.cooldown), tostring(entry.stamina),
					tostring(entry.chakra), tostring(entry.type), tostring(entry.vbn), tostring(entry.req),
					table.concat(flags, ","), esc and ("  <ESCAPE:" .. word .. ">") or ""
				)
				if esc then
					escLines[#escLines + 1] = string.format(
						"    [%q] = { real = %q, folder = %q, cd = %s, icon = %q },",
						s.Name:lower(), tostring(real), f.Name, tostring(entry.cooldown or "nil"), tostring(entry.icon or "")
					)
				end
			end
		end
	end
end)
if not ok1 then summary[#summary + 1] = "catalogue ERROR: " .. tostring(err1) end
save("skills.txt", table.concat(lines, "\n"))
pcall(function() save("skills.json", Http:JSONEncode(skills)) end)
table.sort(escLines)
save("escapes.txt", "-- escape skills found: internal name (what a key slot holds) -> REALNAME, folder, cooldown, icon.\n"
	.. "-- Check the list (counters that are attacks can be dropped), then the ESP can show each one's own icon.\n"
	.. "local ESCAPES = {\n" .. table.concat(escLines, "\n") .. "\n}\n")
summary[#summary + 1] = "skills: " .. #skills .. ", escapes: " .. #escLines

----- 3: what the key slots hold -----
local keyLines, others, othersWithKeys = {}, 0, 0
local escapeSlots = {} -- { plr, slot, value, cooldownValue }
local function slotInfo(slot)
	local skill = slot:IsA("StringValue") and slot.Value or nil
	local cd = slot:FindFirstChild("cooldown", true)
	return skill, cd
end
local function dumpKeys(plr)
	local statz = plr:FindFirstChild("statz")
	local keys = statz and statz:FindFirstChild("keys")
	keyLines[#keyLines + 1] = "\n== " .. (plr == me and "<you>" or plr.Name) .. (keys and "" or "  (statz.keys NOT on this client)")
	if not keys then return false end
	local slots = keys:GetChildren()
	table.sort(slots, function(a, b) return a.Name < b.Name end)
	for _, slot in ipairs(slots) do
		local skill, cd = slotInfo(slot)
		local entry = skill and byName[tostring(skill):lower()]
		local esc = entry and entry.escape
		local kids = {}
		for _, c in ipairs(slot:GetChildren()) do
			kids[#kids + 1] = c.Name .. (c:IsA("ValueBase") and ("=" .. tostring(c.Value)) or "")
		end
		keyLines[#keyLines + 1] = string.format(
			"  %-6s [%s] = %-26s real=%-34s icon=%-32s cd=%-6s %s%s",
			slot.Name, slot.ClassName, tostring(skill), tostring(entry and entry.real), tostring(entry and entry.icon),
			cd and tostring(cd.Value) or "-", table.concat(kids, " "), esc and "  <ESCAPE>" or ""
		)
		if esc and cd then escapeSlots[#escapeSlots + 1] = { plr = plr, slot = slot.Name, skill = skill, cd = cd } end
	end
	return true
end
pcall(dumpKeys, me)
for _, plr in ipairs(Players:GetPlayers()) do
	if plr ~= me then
		others = others + 1
		local okK, has = pcall(dumpKeys, plr)
		if okK and has then othersWithKeys = othersWithKeys + 1 end
	end
end
save("keys.txt", table.concat(keyLines, "\n"))
summary[#summary + 1] = string.format("keys: other players %d, with statz.keys on client %d, escape slots seen %d", others, othersWithKeys, #escapeSlots)
summary[#summary + 1] = "files: workspace/" .. folder .. "/ (skills.txt, skills.json, escapes.txt, keys.txt)"
copy()

----- 4: watch the escape slots -----
task.spawn(function()
	local watch, conns = {}, {}
	local function stamp() return string.format("%6.2f", os.clock() - (watch.t0 or os.clock())) end
	watch.t0 = os.clock()
	for _, e in ipairs(escapeSlots) do
		local last = e.cd.Value
		conns[#conns + 1] = e.cd:GetPropertyChangedSignal("Value"):Connect(function()
			local v = e.cd.Value
			if (tonumber(v) or 0) > (tonumber(last) or 0) or v == 0 then -- start of a cooldown / ready again
				watch[#watch + 1] = string.format("%s  %-20s %-4s %-22s %s -> %s", stamp(), e.plr == me and "<you>" or e.plr.Name, e.slot, tostring(e.skill), tostring(last), tostring(v))
			end
			last = v
		end)
	end
	task.wait(WATCH_SECONDS)
	for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
	save("watch.txt", #watch > 0 and table.concat(watch, "\n") or ("no escape used in " .. WATCH_SECONDS .. " s (" .. #escapeSlots .. " slots watched)"))
	summary[#summary + 1] = "watch: " .. #watch .. " cooldown changes in " .. WATCH_SECONDS .. " s (watch.txt)"
	copy()
end)

----- 5: client scripts (slow: last) -----
task.spawn(function()
	if not decompile then
		summary[#summary + 1] = "decompile not available"
		copy()
		return
	end
	local words = { "dodge", "replacement", "subjutsu", "logsub", "combobreaker", "flicker", "intangible", "iframe", "keys.c", "keys.z", "cooldown" }
	local roots = { me:FindFirstChild("PlayerGui"), me:FindFirstChild("PlayerScripts"), me.Character, RS }
	local index, count = {}, 0
	pcall(function() if makefolder and not (isfolder and isfolder(folder .. "/scripts")) then makefolder(folder .. "/scripts") end end)
	for _, root in ipairs(roots) do
		for _, s in ipairs(root and root:GetDescendants() or {}) do
			if s:IsA("LocalScript") or s:IsA("ModuleScript") then
				local okD, src = pcall(decompile, s)
				task.wait()
				if okD and type(src) == "string" then
					local low, hits, strong = src:lower(), {}, false
					for _, w in ipairs(words) do
						local _, n = low:gsub(w:gsub("%.", "%%."), "")
						if n > 0 then
							hits[#hits + 1] = w .. " x" .. n
							if w ~= "cooldown" then strong = true end
						end
					end
					if strong then -- "cooldown" alone is everywhere
						count = count + 1
						local name = clean(s:GetFullName()):gsub("[^%w%._<>-]", "_")
						save("scripts/" .. name .. ".lua", src)
						index[#index + 1] = name .. "  (" .. table.concat(hits, ", ") .. ")"
					end
				end
			end
		end
	end
	save("scripts.txt", table.concat(index, "\n"))
	summary[#summary + 1] = "scripts saved: " .. count .. " (list: workspace/" .. folder .. "/scripts.txt)"
	copy()
end)
