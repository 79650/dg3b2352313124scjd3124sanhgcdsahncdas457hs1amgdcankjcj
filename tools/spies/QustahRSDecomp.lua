-- Qustah ReplicatedStorage decompile: every script in ReplicatedStorage, decompiled, nothing left out.
--   index.txt      every script: path, class, lines, size (or why it failed)
--   all.txt        all sources in one file, each one headed by its path
--   outfit.txt     the path of the outfit module (equipmodeltobod2 + returncolor3: custocharacter)
-- Saves to QustahRSDecomp/menu or QustahRSDecomp/map_<PlaceId> (so a run in the main menu and one on a map stay
-- apart) and copies a summary. A line at the top of the screen shows how far it is. Server scripts have no code on
-- the client; they are listed as skipped.
local RS = game:GetService("ReplicatedStorage")
local HttpService = game:GetService("HttpService")
local me = game:GetService("Players").LocalPlayer
local place = game.PlaceId == 4616652839 and "menu" or ("map_" .. game.PlaceId)
local folder = "QustahRSDecomp/" .. place
local summary, index, outfit = {}, {}, {}
local function clean(s) return (tostring(s):gsub(me.Name, "<you>"):gsub(me.DisplayName, "<you>"):gsub(tostring(me.UserId), "<id>")) end
local function save(name, text) if writefile then pcall(writefile, folder .. "/" .. name, clean(text)) end end
pcall(function()
	if not makefolder then return end
	if not (isfolder and isfolder("QustahRSDecomp")) then makefolder("QustahRSDecomp") end
	if not (isfolder and isfolder(folder)) then makefolder(folder) end
end)

-- a status line at the top of the screen, as wide as its text
local status
pcall(function()
	local gui = Instance.new("ScreenGui")
	gui.Name = HttpService:GenerateGUID(false)
	gui.ResetOnSpawn = false
	status = Instance.new("TextLabel")
	status.AutomaticSize = Enum.AutomaticSize.X
	status.Size = UDim2.fromOffset(0, 30)
	status.AnchorPoint = Vector2.new(0.5, 0)
	status.Position = UDim2.new(0.5, 0, 0, 12)
	status.BackgroundColor3 = Color3.fromRGB(18, 18, 22)
	status.TextColor3 = Color3.fromRGB(235, 235, 240)
	status.Font = Enum.Font.GothamMedium
	status.TextSize = 14
	status.Parent = gui
	local padding = Instance.new("UIPadding")
	padding.PaddingLeft = UDim.new(0, 12)
	padding.PaddingRight = UDim.new(0, 12)
	padding.Parent = status
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = status
	gui.Parent = (gethui and gethui()) or game:GetService("CoreGui")
end)
local function say(text)
	if status then status.Text = "[RS decomp · " .. place .. "] " .. text end
end
local function copy()
	local text = clean(table.concat(summary, "\n"))
	print(text)
	local set = setclipboard or toclipboard or set_clipboard or (Clipboard and Clipboard.set)
	if set then pcall(set, text) end
end

if not decompile then
	summary[#summary + 1] = "decompile not available in this executor"
	say("decompile not available in this executor")
	copy()
	task.delay(8, function() if status then status.Parent:Destroy() end end)
	return
end

local list = {}
for _, d in ipairs(RS:GetDescendants()) do
	if d:IsA("LuaSourceContainer") then list[#list + 1] = d end
end
summary[#summary + 1] = "scripts in ReplicatedStorage: " .. #list .. " (working, this takes a while)"
say("0 / " .. #list .. "  ·  starting")
copy()

local all, done, failed, skipped = {}, 0, 0, 0
local began = os.clock()

for i, s in ipairs(list) do
	local okN, path = pcall(function() return s:GetFullName() end)
	path = okN and path or s.Name
	local okC, client = pcall(function() return s.RunContext == Enum.RunContext.Client end)
	local isServer = s:IsA("Script") and not s:IsA("LocalScript") and not (okC and client)
	local ok, src = pcall(decompile, s)
	if ok and type(src) == "string" and #src > 0 then
		done = done + 1
		local _, lines = src:gsub("\n", "")
		index[#index + 1] = string.format("%s  [%s]  %d lines  %.1f KB", path, s.ClassName, lines + 1, #src / 1024)
		if src:find("equipmodeltobod2", 1, true) and src:find("returncolor3", 1, true) then outfit[#outfit + 1] = path end
		all[#all + 1] = "\n==================== " .. path .. "  [" .. s.ClassName .. "]\n" .. src
	elseif isServer then
		skipped = skipped + 1
		index[#index + 1] = path .. "  [" .. s.ClassName .. "]  skipped (server script, no code on the client)"
	else
		failed = failed + 1
		index[#index + 1] = path .. "  [" .. s.ClassName .. "]  FAILED: " .. tostring(src):sub(1, 120)
	end
	if i % 5 == 0 then
		local spent = os.clock() - began
		local left = spent / i * (#list - i)
		say(string.format("%d / %d  (%d%%)  ·  %d failed  ·  ~%ds left", i, #list, math.floor(i / #list * 100), failed, math.ceil(left)))
		task.wait()
	end
end
say("saving all.txt...")
task.wait()
save("all.txt", table.concat(all, "\n"))

save("index.txt", table.concat(index, "\n"))
save("outfit.txt", #outfit > 0 and table.concat(outfit, "\n") or "not found")
summary[#summary + 1] = string.format("done: %d decompiled, %d failed, %d server (skipped)", done, failed, skipped)
summary[#summary + 1] = "files: workspace/" .. folder .. "/ (index.txt, outfit.txt, all.txt)"
summary[#summary + 1] = "outfit module: " .. (#outfit > 0 and table.concat(outfit, ", ") or "not found")
copy()
say(string.format("done: %d decompiled, %d failed  ·  saved to workspace/%s", done, failed, folder))
task.delay(10, function() if status then status.Parent:Destroy() end end)
