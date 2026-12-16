-- Qustah rarity check: what the game does with a scroll's rarity. Lists the rarities in GLOBALTIME.clienttell, then
-- decompiles the client scripts and shows every line that reads "rarity" (to see if it is only shown or also used).
-- Copies the report (and saves QustahRarityCheck.txt; the decompiled scripts go to QustahRarityCheck/).
local me = game:GetService("Players").LocalPlayer
local out = {}
local function add(s) out[#out + 1] = tostring(s) end
local function copy()
	local text = table.concat(out, "\n"):gsub(me.Name, "<you>")
	print(text)
	local set = setclipboard or toclipboard or set_clipboard or (Clipboard and Clipboard.set)
	if set and pcall(set, text) then print("[Qustah] copied to clipboard") else warn("[Qustah] no clipboard: copy it from the console (F9)") end
	if writefile then pcall(writefile, "QustahRarityCheck.txt", text) end
end

local ok, err = pcall(function()
	local ct = workspace:FindFirstChild("GLOBALTIME") and workspace.GLOBALTIME:FindFirstChild("clienttell")
	local counts, kinds = {}, {}
	for _, c in ipairs(ct and ct:GetChildren() or {}) do
		local r = c:FindFirstChild("rarity")
		if r then
			local key = r.ClassName .. " " .. tostring(r.Value)
			counts[key] = (counts[key] or 0) + 1
			kinds[r.ClassName] = true
		end
	end
	add("clienttell rarity values (class value: how many):")
	local keys = {}
	for k in pairs(counts) do keys[#keys + 1] = k end
	table.sort(keys)
	for _, k in ipairs(keys) do add("  " .. k .. ": " .. counts[k]) end
end)
if not ok then add("ERROR: " .. tostring(err)) end
copy()

-- the client scripts that read "rarity" (slow: runs after the first copy, copies again when done)
task.spawn(function()
	if not (decompile and writefile) then add("\ndecompile/writefile not available") copy() return end
	pcall(function() if makefolder and not (isfolder and isfolder("QustahRarityCheck")) then makefolder("QustahRarityCheck") end end)
	local found = 0
	for _, root in ipairs({ me:FindFirstChild("PlayerGui"), me:FindFirstChild("PlayerScripts"), game:GetService("ReplicatedStorage") }) do
		for _, s in ipairs(root and root:GetDescendants() or {}) do
			if s:IsA("LocalScript") or (s:IsA("ModuleScript") and root ~= game:GetService("ReplicatedStorage")) then
				local okD, src = pcall(decompile, s)
				task.wait()
				if okD and type(src) == "string" and src:lower():find("rarity", 1, true) then
					found = found + 1
					local name = s:GetFullName():gsub(me.Name, "_you_"):gsub("[^%w%._-]", "_")
					pcall(writefile, "QustahRarityCheck/" .. name .. ".lua", src)
					add("\n== " .. name)
					local n = 0
					for line in src:gmatch("[^\n]+") do
						n = n + 1
						if line:lower():find("rarity", 1, true) then add(string.format("  %5d: %s", n, line:gsub("^%s+", ""):sub(1, 200))) end
					end
				end
			end
		end
	end
	add("\nscripts that mention rarity: " .. found)
	copy()
end)
