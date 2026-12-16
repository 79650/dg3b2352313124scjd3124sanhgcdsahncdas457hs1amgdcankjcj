-- Qustah mark skill spy: what the game sends when a skill uses ur TP / kunai mark. Runs 40 s.
-- On every key or mouse press it writes where ur cursor is, what the mouse points at (Mouse.Target / Mouse.Hit) and,
-- for each mark (projectileparent.weewoo), how far it is from the cursor on screen and from u. Every FireServer /
-- InvokeServer in that time is logged with its arguments, so the press and what the game sent sit side by side.
-- Use it: run, then use the skill once with the cursor far from the mark and once with it right on the mark.
-- Copies the report (and saves QustahMarkSkillSpy.txt).
local UIS = game:GetService("UserInputService")
local me = game:GetService("Players").LocalPlayer
local mouse = me:GetMouse()
local camera = workspace.CurrentCamera
local started = os.clock()
local out, running = {}, true
local function stamp() return string.format("%6.2f", os.clock() - started) end
local function add(s) if #out < 1500 then out[#out + 1] = tostring(s) end end
local function clean(s) return (tostring(s):gsub(me.Name, "<you>"):gsub(me.DisplayName, "<you>")) end

local function show(v, depth)
	local t = typeof(v)
	if t == "Instance" then
		local ok, n = pcall(function() return v:GetFullName() end)
		return "<" .. (ok and n or v.Name) .. ">"
	elseif t == "Vector3" then return string.format("V3(%.1f, %.1f, %.1f)", v.X, v.Y, v.Z)
	elseif t == "CFrame" then return string.format("CF(%.1f, %.1f, %.1f)", v.X, v.Y, v.Z)
	elseif t == "string" then return string.format("%q", v)
	elseif t == "table" then
		if (depth or 0) >= 2 then return "{...}" end
		local parts, n = {}, 0
		for k, x in pairs(v) do
			n = n + 1
			if n > 12 then parts[#parts + 1] = "..." break end
			parts[#parts + 1] = "[" .. show(k, 3) .. "]=" .. show(x, (depth or 0) + 1)
		end
		return "{" .. table.concat(parts, ", ") .. "}"
	end
	return tostring(v)
end

-- the state at a press: cursor, Mouse.Target / Hit, and every mark
local function snapshot(what)
	add("\n" .. stamp() .. "  PRESS " .. what)
	local cursor = UIS:GetMouseLocation()
	add(string.format("        cursor (%.0f, %.0f)  Mouse.Target %s  Mouse.Hit %s", cursor.X, cursor.Y,
		mouse.Target and show(mouse.Target) or "nil", show(mouse.Hit)))
	local root = me.Character and me.Character:FindFirstChild("HumanoidRootPart")
	local pp = workspace:FindFirstChild("projectileparent")
	local n = 0
	for _, mark in ipairs(pp and pp:GetChildren() or {}) do
		if mark.Name == "weewoo" then
			n = n + 1
			local holder = mark:FindFirstChild("clickpart")
			local part = holder and holder:FindFirstChild("CLICKPART") or mark
			local sp, on = camera:WorldToViewportPoint(part.Position)
			local owner = mark:FindFirstChild("owner")
			add(string.format("        mark %d  owner %s  on screen %s  %.0f px from cursor  %.0f studs from u  hit=%s miss=%s",
				n, owner and show(owner.Value) or "?", tostring(on),
				(Vector2.new(sp.X, sp.Y) - cursor).Magnitude, root and (part.Position - root.Position).Magnitude or -1,
				tostring(mark:FindFirstChild("kunaihit") and mark.kunaihit.Value), tostring(mark:FindFirstChild("kunaimiss") and mark.kunaimiss.Value)))
		end
	end
	if n == 0 then add("        no mark out") end
end

UIS.InputBegan:Connect(function(input, processed)
	if not running then return end
	local t = input.UserInputType
	if t == Enum.UserInputType.Keyboard then snapshot(input.KeyCode.Name .. (processed and " (typed in a box)" or ""))
	elseif t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.MouseButton2 or t == Enum.UserInputType.Touch then
		snapshot(t.Name)
	end
end)

-- what the game sends (identical calls in a row are counted, not repeated)
local last, repeats = nil, 0
local function logCall(remote, method, args)
	local line = method .. " " .. show(remote) .. "  " .. show(args)
	if line == last then repeats = repeats + 1 return end
	if repeats > 0 then add("        (x" .. (repeats + 1) .. ")") end
	last, repeats = line, 0
	add(stamp() .. "  " .. line)
end
local old
if hookmetamethod and getnamecallmethod then
	old = hookmetamethod(game, "__namecall", (newcclosure or function(f) return f end)(function(self, ...)
		if running and not (checkcaller and checkcaller()) then
			local method = getnamecallmethod()
			if method == "FireServer" or method == "InvokeServer" then
				local args = { ... }
				task.spawn(logCall, self, method, args)
			end
		end
		return old(self, ...)
	end))
else
	add("no hookmetamethod: only the presses are logged")
end

print("[Qustah] mark skill spy: 40 s, go")
task.delay(40, function()
	running = false
	if repeats > 0 then add("        (x" .. (repeats + 1) .. ")") end
	add("\ndone")
	local text = clean(table.concat(out, "\n"))
	print(text)
	local set = setclipboard or toclipboard or set_clipboard or (Clipboard and Clipboard.set)
	if set and pcall(set, text) then print("[Qustah] copied to clipboard") end
	if writefile then pcall(writefile, "QustahMarkSkillSpy.txt", text) end
end)
