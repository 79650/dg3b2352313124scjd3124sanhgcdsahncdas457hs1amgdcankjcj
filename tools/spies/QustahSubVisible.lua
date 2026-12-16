-- Qustah sub ability check: of the scrolls the Scrolls page lists, which have a visible button in the game's
-- Sub Abilities menu and which are hidden (not in the game right now). Copies the report (and saves QustahSubVisible.txt).
local RS = game:GetService("ReplicatedStorage")
local me = game:GetService("Players").LocalPlayer
local out = {}
local function add(s) out[#out + 1] = tostring(s) end

local function jutsuTab(root)
	local main = root and root:FindFirstChild("Main")
	local ingame = main and main:FindFirstChild("ingame")
	local menu = ingame and ingame:FindFirstChild("Menu")
	return menu and menu:FindFirstChild("JutsuTab")
end

local ok, err = pcall(function()
	local tab = jutsuTab(me:FindFirstChildOfClass("PlayerGui")) or jutsuTab(RS)
	add("menu: " .. (tab and tab:GetFullName():gsub(me.Name, "<you>") or "MISSING"))
	local ct = workspace:FindFirstChild("GLOBALTIME") and workspace.GLOBALTIME:FindFirstChild("clienttell")
	local un = me:FindFirstChild("statz") and me.statz:FindFirstChild("unlocked")
	local shown, hidden = {}, {}
	for _, c in ipairs(ct and ct:GetChildren() or {}) do
		local base = c.Name:gsub("^BOSSDROP", ""):gsub("unlock$", "")
		local button = tab and (tab:FindFirstChild(c.Name) or tab:FindFirstChild(base))
		if button and button:IsA("GuiObject") then
			local owned = un and (un:FindFirstChild(c.Name) or un:FindFirstChild(c.Name .. "scroll") or un:FindFirstChild(base) or un:FindFirstChild(base .. "scroll"))
			local kids = {}
			for _, k in ipairs(button:GetChildren()) do kids[#kids + 1] = k.Name end
			local line = string.format("%s -> %s%s | visible %s | size %s | order %s | kids: %s", c.Name, button.Name, owned and " (have)" or "",
				tostring(button.Visible), tostring(button.AbsoluteSize), tostring(button.LayoutOrder), table.concat(kids, ","))
			if button.Visible and button.AbsoluteSize.X > 0 then shown[#shown + 1] = line else hidden[#hidden + 1] = line end
		end
	end
	add(string.format("listed by Qustah: %d · visible buttons %d · hidden %d", #shown + #hidden, #shown, #hidden))
	add("\nHIDDEN (" .. #hidden .. "):")
	for _, l in ipairs(hidden) do add("  " .. l) end
	add("\nVISIBLE (" .. #shown .. "):")
	for _, l in ipairs(shown) do add("  " .. l) end
end)
if not ok then add("ERROR: " .. tostring(err)) end

local text = table.concat(out, "\n"):gsub(me.Name, "<you>")
print(text)
local set = setclipboard or toclipboard or set_clipboard or (Clipboard and Clipboard.set)
if set and pcall(set, text) then print("[Qustah] copied to clipboard") else warn("[Qustah] no clipboard: copy it from the console (F9)") end
if writefile then pcall(writefile, "QustahSubVisible.txt", text) end
