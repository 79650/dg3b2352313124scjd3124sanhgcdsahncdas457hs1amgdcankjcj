-- Qustah scroll check: why the Scrolls list is empty. Copies a short report to the clipboard (and prints it).
local RS = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local me = Players.LocalPlayer
local out = {}
local function copy()
	local text = table.concat(out, "\n"):gsub(me.Name, "<you>")
	print(text)
	local set = setclipboard or toclipboard or set_clipboard or (Clipboard and Clipboard.set)
	if set and pcall(set, text) then print("[Qustah] copied to clipboard") else warn("[Qustah] no clipboard: copy it from the console (F9)") end
	if writefile then pcall(writefile, "QustahScrollCheck.txt", text) end
end
local function add(s) out[#out + 1] = tostring(s) end

local ok, err = pcall(function()
	local gt = workspace:FindFirstChild("GLOBALTIME")
	local clock = gt and gt:FindFirstChild("globalesttime")
	local ct = gt and gt:FindFirstChild("clienttell")
	local aj = RS:FindFirstChild("alljutsu")
	local tj = aj and aj:FindFirstChild("taijutsu")
	local un = me:FindFirstChild("statz") and me.statz:FindFirstChild("unlocked")

	add("clock: " .. (clock and (clock.ClassName .. " = '" .. tostring(clock.Value) .. "'") or "MISSING"))
	add("clienttell: " .. (ct and #ct:GetChildren() or "MISSING") .. " entries")
	add("alljutsu.taijutsu: " .. (tj and #tj:GetChildren() or "MISSING") .. " entries")

	-- the sub ability names (first 40)
	if tj then
		local names = {}
		for i, v in ipairs(tj:GetChildren()) do if i <= 40 then names[#names + 1] = v.Name end end
		add("taijutsu names: " .. table.concat(names, ", "))
	end
	-- clienttell entries: name, value, and whether taijutsu has the same name (or a near one)
	if ct then
		for _, c in ipairs(ct:GetChildren()) do
			local base = c.Name:gsub("unlock$", ""):gsub("scroll$", "")
			local match = tj and (tj:FindFirstChild(c.Name) and "same" or (tj:FindFirstChild(base) and ("as " .. base) or "-")) or "?"
			local have = un and (un:FindFirstChild(c.Name) or un:FindFirstChild(c.Name .. "scroll") or un:FindFirstChild(base) or un:FindFirstChild(base .. "scroll")) and " have" or ""
			local pct = c:FindFirstChild("percentage")
			add(string.format("  %-28s %-8s %s%s%s", c.Name, "'" .. tostring(c.Value) .. "'", match, pct and (" drop " .. tostring(pct.Value)) or "", have))
		end
	end
	-- the menu's sub ability buttons
	local menu = me:FindFirstChild("PlayerGui") and me.PlayerGui:FindFirstChild("Main")
	menu = menu and menu:FindFirstChild("ingame") and menu.ingame:FindFirstChild("Menu")
	local jt = menu and menu:FindFirstChild("JutsuTab")
	if jt then
		local names = {}
		for _, v in ipairs(jt:GetChildren()) do if v:IsA("ImageButton") and #names < 40 then names[#names + 1] = v.Name end end
		add("JutsuTab buttons: " .. table.concat(names, ", "))
	end

	-- saber.powers.<code>.SCROLLSPAWN for the sub abilities (the menu checks it before showing a spawn time)
	local powers = RS:FindFirstChild("saber") and RS.saber:FindFirstChild("powers")
	add("saber.powers: " .. (powers and #powers:GetChildren() or "MISSING"))
	if tj and powers then
		local n = 0
		for _, v in ipairs(tj:GetChildren()) do
			local p = powers:FindFirstChild(v.Name)
			local sp = p and p:FindFirstChild("SCROLLSPAWN")
			if sp and n < 30 then
				n = n + 1
				local kids = {}
				for _, k in ipairs(sp:GetChildren()) do kids[#kids + 1] = k.Name .. "=" .. tostring(k:IsA("ValueBase") and k.Value or k.ClassName) end
				add(string.format("  SCROLLSPAWN %s: %s '%s' {%s}", v.Name, sp.ClassName, tostring(sp:IsA("ValueBase") and sp.Value or ""), table.concat(kids, ", ")))
			end
		end
	end

end)
if not ok then add("ERROR: " .. tostring(err)) end
copy()

-- then the decompile (slow): only the player's own scripts, and the report is copied again when it ends
task.spawn(function()
	-- decompile the client scripts that mention the scroll spawns, saved to workspace/QustahScrollCheck/
	local saved = 0
	if decompile and writefile then
		pcall(function() if makefolder and not (isfolder and isfolder("QustahScrollCheck")) then makefolder("QustahScrollCheck") end end)
		local roots = { me:FindFirstChild("PlayerGui"), me:FindFirstChild("PlayerScripts") }
		for _, root in ipairs(roots) do
			for _, s in ipairs(root and root:GetDescendants() or {}) do
				if (s:IsA("LocalScript") or s:IsA("ModuleScript")) and saved < 15 then
					local ok, src = pcall(decompile, s)
					task.wait()
					if ok and type(src) == "string" and (src:find("clienttell", 1, true) or src:find("SCROLLSPAWN", 1, true) or src:find("globalesttime", 1, true)) then
						saved = saved + 1
						local name = s:GetFullName():gsub(me.Name, "_you_"):gsub("[^%w%._-]", "_")
						pcall(writefile, "QustahScrollCheck/" .. name .. ".lua", src)
						add("decompiled: " .. name)
					end
				end
			end
		end
	else
		add("decompile/writefile not available")
	end
	add("saved scripts: " .. saved)

	copy()
end)
