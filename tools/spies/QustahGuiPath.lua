-- Qustah · GUI Path
-- Point at anything in the game's GUI: a line at the top shows what is under the mouse (the top one first). Keys:
--   F  copy the path of the top one under the mouse
--   G  copy every one under the mouse, top to bottom (with its class, text and image)
--   H  stop and remove the line
-- Paths are written as code (game:GetService("Players").LocalPlayer.PlayerGui...), with no player name in them.

local copyKey, listKey, quitKey = Enum.KeyCode.F, Enum.KeyCode.G, Enum.KeyCode.H

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
if not game:IsLoaded() then game.Loaded:Wait() end
local player = Players.LocalPlayer
while not player do
    Players:GetPropertyChangedSignal("LocalPlayer"):Wait()
    player = Players.LocalPlayer
end
local playerGui = player:WaitForChild("PlayerGui")

-- a path as code that works for anyone: from the local player, or from a service
local function pathOf(inst)
    local parts = {}
    local node = inst
    while node and node ~= game do
        if node == player then
            table.insert(parts, 1, 'game:GetService("Players").LocalPlayer')
            return table.concat(parts, "")
        end
        if node.Parent == game then
            table.insert(parts, 1, 'game:GetService("' .. node.ClassName .. '")')
            return table.concat(parts, "")
        end
        local name = node.Name
        table.insert(parts, 1, name:match("^[%a_][%w_]*$") and ("." .. name) or ('["' .. name:gsub('"', '\\"') .. '"]'))
        node = node.Parent
    end
    return table.concat(parts, "")
end
local function detailsOf(o)
    local bits = { o.ClassName }
    pcall(function() if o.Text and o.Text ~= "" then bits[#bits + 1] = 'text "' .. o.Text:gsub("\n", " "):sub(1, 60) .. '"' end end)
    pcall(function() if o.Image and o.Image ~= "" then bits[#bits + 1] = "image " .. o.Image end end)
    return table.concat(bits, ", ")
end

local function notify(text)
    pcall(function() StarterGui:SetCore("SendNotification", { Title = "GUI Path", Text = text, Duration = 4 }) end)
end

-- the line at the top of the screen
local holder = Instance.new("ScreenGui")
holder.Name = "QustahGuiPath"
holder.ResetOnSpawn = false
holder.DisplayOrder = 1000
holder.IgnoreGuiInset = true
local label = Instance.new("TextLabel")
label.AnchorPoint = Vector2.new(0.5, 0)
label.Position = UDim2.new(0.5, 0, 0, 8)
label.AutomaticSize = Enum.AutomaticSize.XY
label.Size = UDim2.new(0, 0, 0, 0)
label.BackgroundColor3 = Color3.fromRGB(18, 18, 20)
label.BackgroundTransparency = 0.1
label.BorderSizePixel = 0
label.Font = Enum.Font.Code
label.TextSize = 13
label.TextColor3 = Color3.fromRGB(235, 235, 240)
label.TextXAlignment = Enum.TextXAlignment.Left
label.Active = false
label.Text = "GUI Path"
local padding = Instance.new("UIPadding")
padding.PaddingLeft, padding.PaddingRight = UDim.new(0, 10), UDim.new(0, 10)
padding.PaddingTop, padding.PaddingBottom = UDim.new(0, 6), UDim.new(0, 6)
padding.Parent = label
local corner = Instance.new("UICorner")
corner.CornerRadius = UDim.new(0, 6)
corner.Parent = label
label.Parent = holder
local parent = (gethui and gethui()) or game:GetService("CoreGui")
local old = parent:FindFirstChild("QustahGuiPath") or playerGui:FindFirstChild("QustahGuiPath")
if old then old:Destroy() end
if not pcall(function() holder.Parent = parent end) then holder.Parent = playerGui end

-- what is under the mouse, top first, without this tool's own line
local function under()
    local m = UserInputService:GetMouseLocation()
    local inset = game:GetService("GuiService"):GetGuiInset()
    local list = {}
    for _, o in ipairs(playerGui:GetGuiObjectsAtPosition(m.X - inset.X, m.Y - inset.Y)) do
        if not o:IsDescendantOf(holder) then list[#list + 1] = o end
    end
    return list
end

local running = true
local connections = {}
connections[#connections + 1] = RunService.RenderStepped:Connect(function()
    if not running then return end
    local list = under()
    if #list == 0 then
        label.Text = "GUI Path · point at something   [F] copy path  [G] copy all under the mouse  [H] stop"
        return
    end
    local lines = { "[F] copy  [G] copy all  [H] stop" }
    for i = 1, math.min(#list, 6) do
        lines[#lines + 1] = (i == 1 and "> " or "  ") .. pathOf(list[i]) .. "   (" .. detailsOf(list[i]) .. ")"
    end
    if #list > 6 then lines[#lines + 1] = "  ... " .. (#list - 6) .. " more" end
    label.Text = table.concat(lines, "\n")
end)
connections[#connections + 1] = UserInputService.InputBegan:Connect(function(input, typing)
    if typing or not running then return end
    if input.KeyCode == copyKey then
        local top = under()[1]
        if top then
            pcall(setclipboard, pathOf(top))
            notify("Copied: " .. top.Name)
        end
    elseif input.KeyCode == listKey then
        local out = {}
        for _, o in ipairs(under()) do out[#out + 1] = pathOf(o) .. "   -- " .. detailsOf(o) end
        if #out > 0 then
            pcall(setclipboard, table.concat(out, "\n"))
            notify("Copied " .. #out .. " paths")
        end
    elseif input.KeyCode == quitKey then
        running = false
        for _, c in ipairs(connections) do c:Disconnect() end
        holder:Destroy()
        notify("Stopped")
    end
end)
notify("Point at the GUI · F copy · G copy all · H stop")
