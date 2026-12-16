-- Qustah · Sensei dump
-- Finds every object whose name has one of the words below, lists its path, and decompiles the scripts inside it
-- (and the object itself when it is a script). Server scripts are listed, their code never reaches you.
-- The report goes to the console, the clipboard and QustahSpy/sensei/report.txt.

local words = { "sensei", "shindai akuma" }

local StarterGui = game:GetService("StarterGui")
local function notify(text)
    pcall(function() StarterGui:SetCore("SendNotification", { Title = "Sensei dump", Text = text, Duration = 6 }) end)
end
local decompiler = decompile or (syn and syn.decompile)

local function matches(name)
    name = name:lower()
    for _, word in ipairs(words) do if name:find(word, 1, true) then return true end end
    return false
end
local function readScript(s)
    if s:IsA("Script") and not s:IsA("LocalScript") then
        local ok, context = pcall(function() return s.RunContext end)
        if not (ok and context == Enum.RunContext.Client) then return "(server script: its code never reaches you)" end
    end
    if not decompiler then return "(no decompile() on this executor)" end
    local ok, source = pcall(decompiler, s)
    return ok and source or ("(could not decompile: " .. tostring(source) .. ")")
end

-- the objects with the words in their name (one inside another counts once: the outer one)
local found = {}
for _, d in ipairs(game:GetDescendants()) do
    if matches(d.Name) then
        local inner = false
        for _, f in ipairs(found) do if d:IsDescendantOf(f) then inner = true break end end
        if not inner then found[#found + 1] = d end
    end
end

local lines = { "Qustah Sensei dump - words: " .. table.concat(words, ", "), "PlaceId " .. game.PlaceId, "" }
lines[#lines + 1] = ("===== Found (%d)"):format(#found)
for _, f in ipairs(found) do lines[#lines + 1] = "  " .. f:GetFullName() .. " [" .. f.ClassName .. "]" end

local count = 0
for _, f in ipairs(found) do
    local scripts = {}
    if f:IsA("LuaSourceContainer") then scripts[#scripts + 1] = f end
    for _, d in ipairs(f:GetDescendants()) do
        if d:IsA("LuaSourceContainer") then scripts[#scripts + 1] = d end
    end
    lines[#lines + 1] = ""
    lines[#lines + 1] = ("===== %s (%d scripts)"):format(f:GetFullName(), #scripts)
    for _, s in ipairs(scripts) do
        count += 1
        lines[#lines + 1] = ""
        lines[#lines + 1] = "----- " .. s:GetFullName() .. " [" .. s.ClassName .. "]"
        lines[#lines + 1] = readScript(s)
    end
end

local body = table.concat(lines, "\n")
print(body)
pcall(function()
    if not writefile then return end
    if makefolder and isfolder then
        if not isfolder("QustahSpy") then makefolder("QustahSpy") end
        if not isfolder("QustahSpy/sensei") then makefolder("QustahSpy/sensei") end
    end
    writefile("QustahSpy/sensei/report.txt", body)
end)
if setclipboard then pcall(setclipboard, body) end
notify(("%d found, %d scripts - copied"):format(#found, count))
