-- Qustah · Dump
-- Writes down everything inside one object (by default the mission giver of Shindai Akuma): every child with its
-- class, values, attributes and useful properties (prompts, click detectors, remotes...), and decompiles every script
-- in it. Server scripts are not on your side: they are listed but cannot be read.
-- The whole dump goes to the clipboard and QustahSpy/dump/<name>.txt; each script also to its own .lua file there.

local target = function() return workspace.sensei.missions["Shindai Akuma"].missiongiver end

local StarterGui = game:GetService("StarterGui")
local function notify(text)
    pcall(function() StarterGui:SetCore("SendNotification", { Title = "Dump", Text = text, Duration = 6 }) end)
end
local ok, root = pcall(target)
if not ok or not root then return notify("Not found: " .. tostring(root)) end

local decompiler = decompile or (syn and syn.decompile)
local function fmt(v)
    local t = typeof(v)
    if t == "string" then return string.format("%q", v) end
    if t == "Instance" then return v:GetFullName() end
    if t == "Vector3" then return string.format("(%.2f, %.2f, %.2f)", v.X, v.Y, v.Z) end
    if t == "CFrame" then local p = v.Position return string.format("CFrame(%.2f, %.2f, %.2f)", p.X, p.Y, p.Z) end
    if t == "Color3" then return string.format("rgb(%d, %d, %d)", math.floor(v.R * 255 + 0.5), math.floor(v.G * 255 + 0.5), math.floor(v.B * 255 + 0.5)) end
    if t == "EnumItem" then return v.Name end
    return tostring(v)
end
local wanted = {
    { "BasePart", { "Size", "Position", "Transparency", "Anchored", "CanCollide" } },
    { "Humanoid", { "DisplayName", "Health", "MaxHealth", "WalkSpeed" } },
    { "ProximityPrompt", { "ActionText", "ObjectText", "HoldDuration", "MaxActivationDistance", "KeyboardKeyCode", "Enabled", "RequiresLineOfSight" } },
    { "ClickDetector", { "MaxActivationDistance" } },
    { "BillboardGui", { "Enabled", "AlwaysOnTop", "MaxDistance" } },
    { "TextLabel", { "Text" } },
    { "TextButton", { "Text" } },
    { "Sound", { "SoundId" } },
    { "Animation", { "AnimationId" } },
    { "MeshPart", { "MeshId", "TextureID" } },
    { "Decal", { "Texture" } },
    { "BaseScript", { "Enabled", "RunContext" } },
}
local function propsOf(inst)
    local out = {}
    if inst:IsA("ValueBase") then
        local okValue, v = pcall(function() return inst.Value end)
        out[#out + 1] = "Value = " .. (okValue and fmt(v) or "?")
    end
    for _, entry in ipairs(wanted) do
        if inst:IsA(entry[1]) then
            for _, prop in ipairs(entry[2]) do
                local okProp, v = pcall(function() return inst[prop] end)
                if okProp and v ~= nil then out[#out + 1] = prop .. " = " .. fmt(v) end
            end
        end
    end
    local okAttr, attributes = pcall(function() return inst:GetAttributes() end)
    if okAttr then for name, v in pairs(attributes) do out[#out + 1] = "@" .. name .. " = " .. fmt(v) end end
    return out
end

local lines, scripts = { "Qustah Dump: " .. root:GetFullName(), "PlaceId " .. game.PlaceId .. " - " .. os.date("%Y-%m-%d %H:%M:%S"), "" }, {}
local function walk(inst, depth)
    lines[#lines + 1] = string.rep("  ", depth) .. inst.Name .. " [" .. inst.ClassName .. "]"
    for _, prop in ipairs(propsOf(inst)) do lines[#lines + 1] = string.rep("  ", depth + 2) .. prop end
    if inst:IsA("LuaSourceContainer") then scripts[#scripts + 1] = inst end
    for _, child in ipairs(inst:GetChildren()) do walk(child, depth + 1) end
end
walk(root, 0)

local folder = "QustahSpy/dump"
pcall(function()
    if makefolder and isfolder then
        if not isfolder("QustahSpy") then makefolder("QustahSpy") end
        if not isfolder(folder) then makefolder(folder) end
    end
end)
local function safe(name) return (name:gsub("[^%w%._%-]", "_")):sub(1, 120) end

lines[#lines + 1] = ""
lines[#lines + 1] = string.format("===== Scripts (%d)", #scripts)
for _, s in ipairs(scripts) do
    local path = s:GetFullName():sub(#root:GetFullName() + 2)
    if path == "" then path = s.Name end
    lines[#lines + 1] = ""
    lines[#lines + 1] = "----- " .. path .. " [" .. s.ClassName .. "]"
    local server = s:IsA("Script") and not s:IsA("LocalScript")
    local okRun, context = pcall(function() return s.RunContext end)
    if server and not (okRun and context == Enum.RunContext.Client) then
        lines[#lines + 1] = "(a server script: its code never reaches you)"
    elseif not decompiler then
        lines[#lines + 1] = "(no decompile() on this executor)"
    else
        local okSource, source = pcall(decompiler, s)
        if okSource and type(source) == "string" then
            lines[#lines + 1] = source
            pcall(function() if writefile then writefile(folder .. "/" .. safe(root.Name .. "." .. path) .. ".lua", "-- " .. s:GetFullName() .. "\n" .. source) end end)
        else
            lines[#lines + 1] = "(could not decompile: " .. tostring(source) .. ")"
        end
    end
end

local body = table.concat(lines, "\n")
print(body)
pcall(function() if writefile then writefile(folder .. "/" .. safe(root.Parent and root.Parent.Name .. "." .. root.Name or root.Name) .. ".txt", body) end end)
if setclipboard then pcall(setclipboard, body) end
notify(string.format("%d objects, %d scripts - copied", #lines - 3, #scripts))
