-- Qustah ReplicatedStorage decompile: every script in ReplicatedStorage, decompiled.
--   index.txt      every script: path, class, lines, size (or why it failed)
--   pack_01.txt... all sources joined into files of about 1.5 MB, each one headed by its path (few files to upload)
--   outfit.txt     the path of the outfit module (the one with equipmodeltobod2 / Customize)
-- Saves to QustahRSDecomp/ and copies a summary. Server scripts have no code on the client; they are listed as skipped.
local RS = game:GetService("ReplicatedStorage")
local me = game:GetService("Players").LocalPlayer
local folder = "QustahRSDecomp"
local packLimit = 1.5 * 1024 * 1024
local summary, index, outfit = {}, {}, {}
local function clean(s) return (tostring(s):gsub(me.Name, "<you>"):gsub(me.DisplayName, "<you>"):gsub(tostring(me.UserId), "<id>")) end
local function save(name, text) if writefile then pcall(writefile, folder .. "/" .. name, clean(text)) end end
pcall(function() if makefolder and not (isfolder and isfolder(folder)) then makefolder(folder) end end)
local function copy()
	local text = clean(table.concat(summary, "\n"))
	print(text)
	local set = setclipboard or toclipboard or set_clipboard or (Clipboard and Clipboard.set)
	if set then pcall(set, text) end
end

if not decompile then
	summary[#summary + 1] = "decompile not available in this executor"
	copy()
	return
end

local list = {}
for _, d in ipairs(RS:GetDescendants()) do
	if d:IsA("LuaSourceContainer") then list[#list + 1] = d end
end
summary[#summary + 1] = "scripts in ReplicatedStorage: " .. #list .. " (working, this takes a while)"
copy()

local pack, packSize, packNo, done, failed, skipped = {}, 0, 0, 0, 0, 0
local function flush()
	if #pack == 0 then return end
	packNo = packNo + 1
	save(string.format("pack_%02d.txt", packNo), table.concat(pack, "\n"))
	pack, packSize = {}, 0
end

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
		if src:find("equipmodeltobod2", 1, true) or src:find("\"Customize\"", 1, true) then outfit[#outfit + 1] = path end
		local block = "\n==================== " .. path .. "  [" .. s.ClassName .. "]\n" .. src
		if packSize + #block > packLimit then flush() end
		pack[#pack + 1] = block
		packSize = packSize + #block
	elseif isServer then
		skipped = skipped + 1
		index[#index + 1] = path .. "  [" .. s.ClassName .. "]  skipped (server script, no code on the client)"
	else
		failed = failed + 1
		index[#index + 1] = path .. "  [" .. s.ClassName .. "]  FAILED: " .. tostring(src):sub(1, 120)
	end
	if i % 5 == 0 then task.wait() end
	if i % 100 == 0 then
		summary[#summary + 1] = "  " .. i .. " / " .. #list
		copy()
	end
end
flush()

save("index.txt", table.concat(index, "\n"))
save("outfit.txt", #outfit > 0 and table.concat(outfit, "\n") or "not found")
summary[#summary + 1] = string.format("done: %d decompiled, %d failed, %d server (skipped)", done, failed, skipped)
summary[#summary + 1] = "files: workspace/" .. folder .. "/ (index.txt, outfit.txt, pack_01.." .. string.format("%02d", packNo) .. ".txt)"
summary[#summary + 1] = "outfit module: " .. (#outfit > 0 and table.concat(outfit, ", ") or "not found")
copy()
