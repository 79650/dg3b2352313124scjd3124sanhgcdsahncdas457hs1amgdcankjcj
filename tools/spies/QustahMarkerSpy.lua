-- QustahMarkerSpy: read-only. For 60 seconds it writes down everything that appears in or leaves your character
-- (and its combat folder), and every cooldown that starts on your keys. Use a counter / warp / dodge while it runs,
-- then send workspace/QustahMarkerSpy.txt. Nothing is sent anywhere and nothing in the game is changed.
local Players = game:GetService("Players")
local me = Players.LocalPlayer
local started = os.clock()
local lines = {}
local IGNORE = { Animation = true, AnimationTrack = true, Sound = true, Attachment = true, ParticleEmitter = true,
	Weld = true, Motor6D = true, Motor = true, BodyVelocity = true, BodyGyro = true, BodyPosition = true }

local function log(text)
	local line = ("%6.2f  %s"):format(os.clock() - started, text)
	lines[#lines + 1] = line
	print("[MarkerSpy] " .. line)
end

local function save()
	local text = table.concat(lines, "\n")
	if writefile then
		pcall(writefile, "QustahMarkerSpy.txt", text)
	end
	if setclipboard then pcall(setclipboard, text) end
end

local connections = {}
local function watch(folder, label)
	if not folder then return end
	connections[#connections + 1] = folder.ChildAdded:Connect(function(child)
		if IGNORE[child.ClassName] or child:IsA("BasePart") then return end
		local value = child:IsA("ValueBase") and (" = " .. tostring(child.Value)) or ""
		log(("+ %s.%s (%s)%s"):format(label, child.Name, child.ClassName, value))
	end)
	connections[#connections + 1] = folder.ChildRemoved:Connect(function(child)
		if IGNORE[child.ClassName] or child:IsA("BasePart") then return end
		log(("- %s.%s"):format(label, child.Name))
	end)
end

local char = me.Character or me.CharacterAdded:Wait()
watch(char, "character")
watch(char:FindFirstChild("combat"), "combat")

-- cooldowns starting on your keys (which skill went on cooldown, and for how long)
local keys = me:FindFirstChild("statz") and me.statz:FindFirstChild("keys")
if keys then
	for _, slot in ipairs(keys:GetChildren()) do
		local cooldown = slot:FindFirstChild("cooldown", true)
		if cooldown and cooldown:IsA("ValueBase") then
			local last = tonumber(cooldown.Value) or 0
			connections[#connections + 1] = cooldown.Changed:Connect(function()
				local now = tonumber(cooldown.Value) or 0
				if now > last then
					log(("cooldown %s (%s) -> %s s"):format(slot.Name, tostring(slot:IsA("StringValue") and slot.Value or "?"), tostring(now)))
				end
				last = now
			end)
		end
	end
end

log("watching for 60 s: use your counter / warp / dodge now")
task.delay(60, function()
	for _, c in ipairs(connections) do c:Disconnect() end
	log("done")
	save()
	print("[MarkerSpy] saved to workspace/QustahMarkerSpy.txt (also copied to clipboard if your executor can)")
end)
