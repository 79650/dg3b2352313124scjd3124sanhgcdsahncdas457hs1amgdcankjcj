-- Qustah show hidden: makes the Sub Abilities menu's hidden scroll buttons visible again (only on ur screen, nothing
-- is sent), so u can look at them. Rejoin or run it with show = false to hide them again.
local show = true
local me = game:GetService("Players").LocalPlayer
local codes = { "swordflame", "swordair", "swordshock", "swordliquid", "swordstone" }

local function jutsuTab(root)
	local main = root and root:FindFirstChild("Main")
	local ingame = main and main:FindFirstChild("ingame")
	local menu = ingame and ingame:FindFirstChild("Menu")
	return menu and menu:FindFirstChild("JutsuTab")
end

local tab = jutsuTab(me:FindFirstChildOfClass("PlayerGui"))
if not tab then
	warn("[Qustah] Sub Abilities menu not found (open the menu once, then run this again)")
	return
end
for _, code in ipairs(codes) do
	local button = tab:FindFirstChild(code)
	if button then
		button.Visible = show
		print(("[Qustah] %s: visible = %s (%s)"):format(code, tostring(show), tostring(button.Image)))
	else
		print("[Qustah] " .. code .. ": not in the menu")
	end
end
