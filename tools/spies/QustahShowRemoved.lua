-- Qustah show removed (test): opens the menu things the game hid (only on ur screen, nothing is sent by this script):
--   Arena: Rain, war, gladiator, none, and its own T E L E P O R T button (the game hides it in ur copy) · Map:
--   boost1, boost2 (2x EXP, bought with Robux), and slots 21-24 only if they do something (an empty
--   slot's picture and no click handlers: left shut) · Mastery (BossTab): a Gilga entry, made
--   from the Yang one (Gilga Style is in alljutsu but has no entry of its own)
-- For each it prints whether the game still listens to its clicks (how many click handlers it has), so a click
-- that does nothing is expected when that is 0. Run again with show = false to put everything back.
local show = true
local me = game:GetService("Players").LocalPlayer
local pg = me:FindFirstChildOfClass("PlayerGui")
local menu = pg and pg:FindFirstChild("Main") and pg.Main:FindFirstChild("ingame") and pg.Main.ingame:FindFirstChild("Menu")
if not menu then warn("[Qustah] menu not found (open it once, then run this again)") return end

local function handlers(button)
	if not getconnections then return "?" end
	local n = 0
	for _, signal in ipairs({ "Activated", "MouseButton1Click", "MouseButton1Down", "MouseButton1Up" }) do
		local ok, list = pcall(getconnections, button[signal])
		if ok and type(list) == "table" then n = n + #list end
	end
	return tostring(n)
end
local emptyImage = "4855243579"                                -- (the game's empty-slot picture)
local function open(parent, names, label, onlyIfUsed)
	for _, name in ipairs(names) do
		local item = parent and parent:FindFirstChild(name)
		local blank = onlyIfUsed and item and item:IsA("GuiButton") and tostring(item.Image):find(emptyImage, 1, true)
			and (handlers(item) == "0" or handlers(item) == "?")
		if blank then
			print(("[Qustah] %s %s: empty slot, no click handlers: left shut"):format(label, name))
		elseif item and item:IsA("GuiObject") then
			item.Visible = show
			print(("[Qustah] %s %s: visible = %s · click handlers: %s"):format(label, name, tostring(show), item:IsA("GuiButton") and handlers(item) or "-"))
		else
			print(("[Qustah] %s %s: not found"):format(label, name))
		end
	end
end

local arena = menu:FindFirstChild("ArenaTab") and menu.ArenaTab:FindFirstChild("List")
open(arena, { "none", "Rain", "war", "gladiator" }, "Arena")
-- (pick a map on the left, then this sends startevent "rpgteleport" with its place, as the game's own button does)
open(menu:FindFirstChild("ArenaTab") and menu.ArenaTab:FindFirstChild("teleport"), { "teleport" }, "Arena button")
open(menu:FindFirstChild("MapTab"), { "boost1", "boost2" }, "Map")
open(menu:FindFirstChild("MapTab"), { "21", "22", "23", "24" }, "Map", true)

-- Gilga: a copy of the Yang entry, renamed
local boss = menu:FindFirstChild("BossTab")
local gilga = boss and boss:FindFirstChild("QustahGilga")
if not show then
	if gilga then gilga:Destroy() print("[Qustah] Mastery Gilga: removed") end
	return
end
local yang = boss and boss:FindFirstChild("yang")
if gilga then
	print("[Qustah] Mastery Gilga: already there")
elseif yang then
	gilga = yang:Clone()
	gilga.Name = "QustahGilga"
	gilga.Visible = true
	for _, d in ipairs(gilga:GetDescendants()) do
		pcall(function()
			if d:IsA("TextLabel") or d:IsA("TextButton") then d.Text = d.Text:gsub("Yang", "Gilga") end
		end)
	end
	gilga.LayoutOrder = yang.LayoutOrder
	gilga.Parent = boss
	local aj = game:GetService("ReplicatedStorage"):FindFirstChild("alljutsu")
	local move = aj and aj:FindFirstChild("gilga", true)
	print("[Qustah] Mastery Gilga: added next to Yang · alljutsu: " .. (move and move:GetFullName() or "not found")
		.. " (a copy: its own buttons act as Yang's would)")
else
	print("[Qustah] Mastery Gilga: no Yang entry to copy")
end
