-- Qustah private server test: opens a private server the way the game's Arena menu does
-- (startevent "createprivateserver" with the map's place id, only with the Server Creator pass).
--   1. lists the maps (Main.ingame.Menu.ArenaTab.List: name and place id) and ur private server code (statz.ps.mycode)
--   2. without the "privateservers" pass: enters RELLGIFTsc! (if it isn't in statz.twitter yet) and waits for the pass
--   3. sends createprivateserver for the map below, then watches 20 s for a teleport or a new code
-- Pick the map before running: getgenv().QustahPSMap = "Leaf" (a name from the list it prints). It may teleport u.
local mapName = (getgenv and getgenv().QustahPSMap) or "Leaf"

local Players = game:GetService("Players")
local StarterGui = game:GetService("StarterGui")
local me = Players.LocalPlayer
local lines = {}
local function say(text)
	text = tostring(text)
	lines[#lines + 1] = text
	print("[PS test] " .. text)
	pcall(function() StarterGui:SetCore("SendNotification", { Title = "PS test", Text = text, Duration = 6 }) end)
end
local function copy()
	local set = setclipboard or toclipboard or set_clipboard or (Clipboard and Clipboard.set)
	if set then pcall(set, (table.concat(lines, "\n"):gsub(me.Name, "<you>"))) end
end

local event = me:FindFirstChild("startevent")
local statz = me:FindFirstChild("statz")
local passes = me:FindFirstChild("gamepasses")
if not (event and statz and passes) then
	say("startevent / statz / gamepasses missing: run it in a map, not the menu")
	copy()
	return
end

-- 1. maps and code
local gui = me:FindFirstChildOfClass("PlayerGui")
local list = gui and gui:FindFirstChild("Main") and gui.Main:FindFirstChild("ingame")
list = list and list:FindFirstChild("Menu") and list.Menu:FindFirstChild("ArenaTab")
list = list and list:FindFirstChild("List")
local maps, chosen = {}, nil
for _, item in ipairs(list and list:GetChildren() or {}) do
	local place = item:FindFirstChild("place")
	if place then
		maps[#maps + 1] = item.Name .. " = " .. tostring(place.Value)
		if item.Name:lower() == mapName:lower() then chosen = place.Value end
	end
end
say(#maps .. " maps: " .. table.concat(maps, ", "))
local ps = statz:FindFirstChild("ps")
local codeValue = ps and ps:FindFirstChild("mycode")
local before = codeValue and tostring(codeValue.Value) or "?"
say("ur private server code now: " .. before)
if not chosen then
	say("no map named '" .. mapName .. "' (set getgenv().QustahPSMap to one from the list)")
	copy()
	return
end

-- 2. the pass
if not passes:FindFirstChild("privateservers") then
	local used = statz:FindFirstChild("twitter")
	if used and used:FindFirstChild("RELLGIFTsc!") then
		say("no Server Creator pass, and RELLGIFTsc! is already used: can't open one")
		copy()
		return
	end
	say("no Server Creator pass: entering RELLGIFTsc!")
	event:FireServer("addtwitter", "RELLGIFTsc!")
	local t = os.clock()
	while os.clock() - t < 6 and not passes:FindFirstChild("privateservers") do task.wait(0.2) end
	if not passes:FindFirstChild("privateservers") then
		say("the code didn't give the pass (expired?)")
		copy()
		return
	end
	say("Server Creator pass came after " .. string.format("%.1f", os.clock() - t) .. " s")
else
	say("Server Creator pass: yes")
end

-- 3. create
local teleported = false
local link = me.OnTeleport:Connect(function(state) teleported = true say("teleport: " .. tostring(state)) end)
say("sending createprivateserver for " .. mapName .. " (" .. tostring(chosen) .. ")")
event:FireServer("createprivateserver", chosen)
local t = os.clock()
while os.clock() - t < 20 and not teleported do
	task.wait(0.5)
	if codeValue and tostring(codeValue.Value) ~= before then
		say("new private server code: " .. tostring(codeValue.Value))
		before = tostring(codeValue.Value)
	end
end
link:Disconnect()
if not teleported then say("no teleport in 20 s (the server may have said no; check the chat / notices)") end
copy()
