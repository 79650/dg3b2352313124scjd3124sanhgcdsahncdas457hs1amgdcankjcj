-- Qustah sub ability count: the game's Sub Abilities menu (Main.ingame.Menu.JutsuTab), how many moves it has and
-- which of them have a timed spawn, a boss drop or no spawn at all. Copies the report (and saves QustahSubCount.txt).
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
local function buttons(tab)
	local list = {}
	for _, v in ipairs(tab and tab:GetDescendants() or {}) do
		if v:IsA("ImageButton") then list[#list + 1] = v.Name end
	end
	table.sort(list)
	return list
end

local ok, err = pcall(function()
	local pgTab, rsTab = jutsuTab(me:FindFirstChildOfClass("PlayerGui")), jutsuTab(RS)
	local pg, rs = buttons(pgTab), buttons(rsTab)
	add("PlayerGui JutsuTab: " .. (pgTab and (#pg .. " buttons") or "MISSING"))
	add("ReplicatedStorage JutsuTab: " .. (rsTab and (#rs .. " buttons") or "MISSING"))

	-- the sub abilities: the player's copy, else the original
	local list = #pg > 0 and pg or rs
	local gt = workspace:FindFirstChild("GLOBALTIME")
	local ct = gt and gt:FindFirstChild("clienttell")
	local un = me:FindFirstChild("statz") and me.statz:FindFirstChild("unlocked")
	-- clienttell entries by the move they stand for (BOSSDROPx -> x, xunlock -> x)
	local spawnOf = {}
	for _, c in ipairs(ct and ct:GetChildren() or {}) do
		local base = c.Name:gsub("^BOSSDROP", ""):gsub("unlock$", "")
		spawnOf[c.Name] = spawnOf[c.Name] or c
		spawnOf[base] = spawnOf[base] or c
	end
	local timed, drops, none, have = {}, {}, {}, 0
	for _, name in ipairs(list) do
		local c = spawnOf[name]
		local owned = un and (un:FindFirstChild(name) or un:FindFirstChild(name .. "scroll"))
		if owned then have = have + 1 end
		local mark = owned and " (have)" or ""
		if not c then none[#none + 1] = name .. mark
		elseif tostring(c.Value):match("^%d+:%d+$") then timed[#timed + 1] = name .. " " .. c.Value .. mark
		else drops[#drops + 1] = name .. " " .. tostring(c:FindFirstChild("percentage") and c.percentage.Value or "?") .. mark end
	end
	add("")
	add(string.format("TOTAL %d sub abilities · timed %d · boss drop %d · no spawn %d · u have %d", #list, #timed, #drops, #none, have))
	add("")
	add("timed (" .. #timed .. "): " .. table.concat(timed, ", "))
	add("")
	add("boss drop (" .. #drops .. "): " .. table.concat(drops, ", "))
	add("")
	add("no spawn (" .. #none .. "): " .. table.concat(none, ", "))
	-- names only in one of the two menus
	local inPg, onlyRs, onlyPg = {}, {}, {}
	for _, n in ipairs(pg) do inPg[n] = true end
	local inRs = {}
	for _, n in ipairs(rs) do inRs[n] = true if not inPg[n] and #pg > 0 then onlyRs[#onlyRs + 1] = n end end
	for _, n in ipairs(pg) do if not inRs[n] and #rs > 0 then onlyPg[#onlyPg + 1] = n end end
	if #onlyRs > 0 then add("\nonly in ReplicatedStorage: " .. table.concat(onlyRs, ", ")) end
	if #onlyPg > 0 then add("\nonly in PlayerGui: " .. table.concat(onlyPg, ", ")) end
end)
if not ok then add("ERROR: " .. tostring(err)) end

local text = table.concat(out, "\n"):gsub(me.Name, "<you>")
print(text)
local set = setclipboard or toclipboard or set_clipboard or (Clipboard and Clipboard.set)
if set and pcall(set, text) then print("[Qustah] copied to clipboard") else warn("[Qustah] no clipboard: copy it from the console (F9)") end
if writefile then pcall(writefile, "QustahSubCount.txt", text) end
