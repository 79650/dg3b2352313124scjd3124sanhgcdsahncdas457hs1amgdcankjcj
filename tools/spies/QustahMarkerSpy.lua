-- QustahMarkerSpy: read-only. For DURATION seconds it writes down, for you and for the players in WATCH:
--   * everything that appears in or leaves the character (and its combat folder)
--   * which skill sits in which key slot, when it changes, and every cooldown that starts, with the skill's
--     full path in ReplicatedStorage.alljutsu and its REALNAME (so mode C / Z skills show where they live)
--   * what appears in workspace.projectileparent (theirs marked <<)
-- They can swap skills and respawn, it keeps watching. Then send workspace/QustahMarkerSpy.txt.
-- Nothing is sent anywhere and nothing in the game is changed.
local DURATION = 300 -- seconds
local WATCH = { "7773427829358324689O" } -- other players to watch (their Name); you are always watched
local PROJECTILES = true -- also log workspace.projectileparent

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local me = Players.LocalPlayer
local started = os.clock()
local lines = {}
local connections = {}
local watchedPlayers = {}
local IGNORE = { Animation = true, AnimationTrack = true, Sound = true, LocalScript = true, Attachment = true,
	ParticleEmitter = true, Weld = true, Motor6D = true, Motor = true, BodyVelocity = true, BodyGyro = true,
	BodyPosition = true, AlignPosition = true, AlignOrientation = true, Accessory = true, Model = true }

local function log(text)
	local line = ("%6.2f  %s"):format(os.clock() - started, text)
	lines[#lines + 1] = line
	print("[MarkerSpy] " .. line)
end

local function save()
	local text = table.concat(lines, "\n")
	if writefile then pcall(writefile, "QustahMarkerSpy.txt", text) end
	if setclipboard then pcall(setclipboard, text) end
end

local function keep(c) connections[#connections + 1] = c end

-- where a skill lives: alljutsu.<folder>.<skill> (searched once per name), plus its REALNAME and cooldown
local where = {}
local function skillPath(name)
	if not name or name == "" then return "" end
	if where[name] then return where[name] end
	local text = "not in alljutsu"
	local all = ReplicatedStorage:FindFirstChild("alljutsu")
	if all then
		for _, folder in ipairs(all:GetChildren()) do
			local skill = folder:FindFirstChild(name)
			if skill then
				local real = skill:FindFirstChild("REALNAME")
				local main = skill:FindFirstChild("main")
				local cd = skill:FindFirstChild("cooldown") or (main and main:FindFirstChild("cooldown"))
				text = skill:GetFullName()
					.. (real and real:IsA("ValueBase") and ("  \"" .. tostring(real.Value) .. "\"") or "")
					.. (cd and cd:IsA("ValueBase") and ("  cd " .. tostring(cd.Value)) or "")
				break
			end
		end
	end
	where[name] = text
	return text
end

local function watchPlayer(plr)
	if watchedPlayers[plr] then return end
	watchedPlayers[plr] = true
	local who = plr == me and "you" or plr.Name

	local function watch(folder, label)
		if not folder then return end
		keep(folder.ChildAdded:Connect(function(child)
			if IGNORE[child.ClassName] or child:IsA("BasePart") then return end
			local value = child:IsA("ValueBase") and (" = " .. tostring(child.Value)) or ""
			log(("[%s] + %s.%s (%s)%s"):format(who, label, child.Name, child.ClassName, value))
		end))
		keep(folder.ChildRemoved:Connect(function(child)
			if IGNORE[child.ClassName] or child:IsA("BasePart") then return end
			log(("[%s] - %s.%s"):format(who, label, child.Name))
		end))
	end

	local function watchCharacter(char)
		log(("[%s] character: %s"):format(who, char:GetFullName()))
		watch(char, "character")
		local combat = char:FindFirstChild("combat") or char:WaitForChild("combat", 10)
		watch(combat, "combat")
	end

	local seen = setmetatable({}, { __mode = "k" })
	local function watchCooldown(cooldown)
		if seen[cooldown] or not cooldown:IsA("ValueBase") or cooldown.Name ~= "cooldown" then return end
		seen[cooldown] = true
		local last = tonumber(cooldown.Value) or 0
		keep(cooldown.Changed:Connect(function()
			local now = tonumber(cooldown.Value) or 0
			if now > last then
				local slot = cooldown.Parent
				local skill = slot and slot:IsA("StringValue") and slot.Value or "?"
				log(("[%s] cooldown %s (%s) -> %s s   %s"):format(who, slot and slot.Name or "?", tostring(skill), tostring(now), skillPath(skill)))
			end
			last = now
		end))
	end

	local function watchSlot(slot)
		if not slot:IsA("StringValue") then return end
		keep(slot:GetPropertyChangedSignal("Value"):Connect(function()
			log(("[%s] slot %s now holds %s   %s"):format(who, slot.Name, tostring(slot.Value), skillPath(slot.Value)))
		end))
	end

	local statz = plr:FindFirstChild("statz") or plr:WaitForChild("statz", 10)
	local keys = statz and (statz:FindFirstChild("keys") or statz:WaitForChild("keys", 10))
	if keys then
		log(("[%s] keys: %s"):format(who, keys:GetFullName()))
		for _, v in ipairs(keys:GetDescendants()) do watchCooldown(v) end
		keep(keys.DescendantAdded:Connect(watchCooldown))
		for _, slot in ipairs(keys:GetChildren()) do
			watchSlot(slot)
			if slot:IsA("StringValue") and slot.Value ~= "" then
				log(("[%s] slot %s = %s   %s"):format(who, slot.Name, slot.Value, skillPath(slot.Value)))
			end
		end
		keep(keys.ChildAdded:Connect(function(slot)
			watchSlot(slot)
			log(("[%s] new slot %s (%s)"):format(who, slot.Name, slot.ClassName))
		end))
	else
		log(("[%s] no statz.keys"):format(who))
	end

	if plr.Character then task.spawn(watchCharacter, plr.Character) end
	keep(plr.CharacterAdded:Connect(watchCharacter))
end

watchPlayer(me)
for _, name in ipairs(WATCH) do
	local plr = Players:FindFirstChild(name)
	if plr then task.spawn(watchPlayer, plr) else log(name .. " is not in this server (watched if he joins)") end
end
keep(Players.PlayerAdded:Connect(function(plr)
	for _, name in ipairs(WATCH) do
		if plr.Name == name then watchPlayer(plr) end
	end
end))

-- projectiles and effects: name, class and whose they are ("owner"); a watched player's marked with <<
local projectiles = PROJECTILES and workspace:FindFirstChild("projectileparent")
if projectiles then
	local function ownerOf(child)
		local owner = child:FindFirstChild("owner")
		local value = owner and owner:IsA("ValueBase") and owner.Value
		if typeof(value) == "Instance" then return value.Name end
		return value and tostring(value) or nil
	end
	keep(projectiles.ChildAdded:Connect(function(child)
		task.defer(function() -- (the owner value is put in right after)
			local owner = ownerOf(child)
			local ours = false
			for plr in pairs(watchedPlayers) do
				if owner == plr.Name or child.Name:find(plr.Name, 1, true) then ours = true end
			end
			log(("+ projectile %s (%s)%s%s"):format(child.Name, child.ClassName, owner and ("  owner=" .. owner) or "", ours and "  <<" or ""))
		end)
	end))
	keep(projectiles.ChildRemoved:Connect(function(child)
		log(("- projectile %s"):format(child.Name))
	end))
end

log(("watching for %d s: use the counters / modes now"):format(DURATION))
task.delay(DURATION, function()
	for _, c in ipairs(connections) do pcall(function() c:Disconnect() end) end
	log("done")
	save()
	print("[MarkerSpy] saved to workspace/QustahMarkerSpy.txt (also copied to the clipboard if your executor can)")
end)
