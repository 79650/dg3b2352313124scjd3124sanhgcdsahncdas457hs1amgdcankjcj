-- Qustah jutsu dump: everything about the game's Sub Abilities menu (Main.ingame.Menu.JutsuTab).
--   1. every menu button with its children, values and attributes
--   2. for each, its alljutsu entry, saber.powers entry (SCROLLSPAWN...) and GLOBALTIME.clienttell entry, all values
--   3. every client script that mentions the menu, the spawn list or rarity, decompiled
-- Saves to the workspace folder QustahJutsuDump/ (report.txt + one .lua per script) and copies a short summary.
local RS = game:GetService("ReplicatedStorage")
local me = game:GetService("Players").LocalPlayer
local folder = "QustahJutsuDump"
local lines, scripts = {}, 0
local function add(s) lines[#lines + 1] = tostring(s) end
local function clean(s) return (tostring(s):gsub(me.Name, "<you>")) end

local function save(name, text)
	if writefile then pcall(writefile, folder .. "/" .. name, clean(text)) end
end
pcall(function() if makefolder and not (isfolder and isfolder(folder)) then makefolder(folder) end end)

-- an instance and everything under it: name, class, value, attributes (depth-limited)
local function dump(inst, depth, indent)
	if not inst then return end
	indent = indent or "    "
	local value = ""
	if inst:IsA("ValueBase") then value = " = " .. tostring(inst.Value) end
	local attrs = {}
	pcall(function() for k, v in pairs(inst:GetAttributes()) do attrs[#attrs + 1] = k .. "=" .. tostring(v) end end)
	local extra = #attrs > 0 and (" {" .. table.concat(attrs, ", ") .. "}") or ""
	if inst:IsA("GuiObject") then
		extra = extra .. " visible=" .. tostring(inst.Visible)
		pcall(function() if inst.Image ~= nil then extra = extra .. " image=" .. tostring(inst.Image) end end)
		pcall(function() if inst.Text ~= nil and inst.Text ~= "" then extra = extra .. " text=" .. string.format("%q", inst.Text) end end)
	end
	add(indent .. inst.Name .. " [" .. inst.ClassName .. "]" .. value .. extra)
	if depth > 0 then
		for _, child in ipairs(inst:GetChildren()) do dump(child, depth - 1, indent .. "  ") end
	end
end

local function jutsuTab(root)
	local main = root and root:FindFirstChild("Main")
	local ingame = main and main:FindFirstChild("ingame")
	local menu = ingame and ingame:FindFirstChild("Menu")
	return menu and menu:FindFirstChild("JutsuTab")
end

local summary = {}
local ok, err = pcall(function()
	local tab = jutsuTab(me:FindFirstChildOfClass("PlayerGui")) or jutsuTab(RS)
	local aj = RS:FindFirstChild("alljutsu")
	local powers = RS:FindFirstChild("saber") and RS.saber:FindFirstChild("powers")
	local ct = workspace:FindFirstChild("GLOBALTIME") and workspace.GLOBALTIME:FindFirstChild("clienttell")
	add("menu: " .. (tab and clean(tab:GetFullName()) or "MISSING"))
	-- the menu itself (layout objects, headers...)
	add("\n== JutsuTab children (not buttons)")
	for _, c in ipairs(tab and tab:GetChildren() or {}) do
		if not c:IsA("ImageButton") then dump(c, 2) end
	end
	local buttons = {}
	for _, c in ipairs(tab and tab:GetChildren() or {}) do if c:IsA("ImageButton") then buttons[#buttons + 1] = c end end
	table.sort(buttons, function(a, b) return a.Name < b.Name end)
	add("\n== buttons: " .. #buttons)
	for _, b in ipairs(buttons) do
		add("\n-- " .. b.Name)
		dump(b, 3)
		local base = b.Name:gsub("^BOSSDROP", ""):gsub("unlock$", "")
		local entry = aj and (aj:FindFirstChild(b.Name, true) or aj:FindFirstChild(base, true))
		add("  alljutsu:" .. (entry and (" " .. entry:GetFullName()) or " -"))
		if entry then dump(entry, 3) end
		local power = powers and (powers:FindFirstChild(b.Name) or powers:FindFirstChild(base))
		add("  saber.powers:" .. (power and "" or " -"))
		if power then dump(power, 3) end
		local spawn = ct and (ct:FindFirstChild(b.Name) or ct:FindFirstChild("BOSSDROP" .. b.Name) or ct:FindFirstChild(b.Name .. "unlock"))
		add("  clienttell:" .. (spawn and (" " .. spawn.Name) or " -"))
		if spawn then dump(spawn, 2) end
	end
	summary[#summary + 1] = "buttons: " .. #buttons
end)
if not ok then add("ERROR: " .. tostring(err)) summary[#summary + 1] = "ERROR: " .. tostring(err) end
save("report.txt", table.concat(lines, "\n"))
summary[#summary + 1] = "report: workspace/" .. folder .. "/report.txt (" .. #lines .. " lines)"

local function copy()
	local text = clean(table.concat(summary, "\n"))
	print(text)
	local set = setclipboard or toclipboard or set_clipboard or (Clipboard and Clipboard.set)
	if set and pcall(set, text) then print("[Qustah] summary copied") end
end
copy()

-- the client scripts (slow: after the report; the summary is copied again when done)
task.spawn(function()
	if not decompile then summary[#summary + 1] = "decompile not available" copy() return end
	local words = { "jutsutab", "clienttell", "scrollspawn", "rarity", "percentage", "spawnunlock", "globalesttime" }
	local roots = { me:FindFirstChild("PlayerGui"), me:FindFirstChild("PlayerScripts"), RS }
	local index = {}
	for _, root in ipairs(roots) do
		for _, s in ipairs(root and root:GetDescendants() or {}) do
			if s:IsA("LocalScript") or s:IsA("ModuleScript") then
				local okD, src = pcall(decompile, s)
				task.wait()
				if okD and type(src) == "string" then
					local low, hits = src:lower(), {}
					for _, w in ipairs(words) do
						local _, n = low:gsub(w, "")
						if n > 0 then hits[#hits + 1] = w .. " x" .. n end
					end
					if #hits > 0 then
						scripts = scripts + 1
						local name = clean(s:GetFullName()):gsub("[^%w%._<>-]", "_")
						save(name .. ".lua", src)
						index[#index + 1] = name .. "  (" .. table.concat(hits, ", ") .. ")"
					end
				end
			end
		end
	end
	save("scripts.txt", table.concat(index, "\n"))
	summary[#summary + 1] = "scripts saved: " .. scripts .. " (list: workspace/" .. folder .. "/scripts.txt)"
	copy()
end)
