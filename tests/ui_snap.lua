-- Dumps the real UI lib's instance tree for every tab and page of a loaded hub, as JSON, for tests/ui_render.py.
-- Called from run.lua with SNAP_DIR set (the hub loaded with the real lib, LIB53 set).
local mock, dir = ...
local genv = mock.genv
local window
for _, w in pairs(genv.__QustahUIWindows or {}) do window = w end
assert(window, "no window")

local function rawp(o) return rawget(o, "__p") end
local function color(c)
	return ("[%d,%d,%d]"):format(math.floor(c.R * 255 + 0.5), math.floor(c.G * 255 + 0.5), math.floor(c.B * 255 + 0.5))
end
local function enc(v, depth)
	local mt = type(v) == "table" and getmetatable(v)
	local kind = mt and rawget(mt, "__type")
	if kind == "ColorSequence" then                              -- [[time, [r,g,b]], ...]
		local a = v.args
		local points = {}
		if typeof(a[1]) == "Color3" then
			points = { "[0," .. color(a[1]) .. "]", "[1," .. color(a[2] or a[1]) .. "]" }
		elseif type(a[1]) == "table" then
			for _, k in ipairs(a[1]) do points[#points + 1] = ("[%g,%s]"):format(k.args[1], color(k.args[2])) end
		end
		return "[" .. table.concat(points, ",") .. "]"
	elseif kind == "NumberSequence" then                         -- [[time, value], ...]
		local a = v.args
		local points = {}
		if type(a[1]) == "number" then
			points = { ("[0,%g]"):format(a[1]), ("[1,%g]"):format(a[2] or a[1]) }
		elseif type(a[1]) == "table" then
			for _, k in ipairs(a[1]) do points[#points + 1] = ("[%g,%g]"):format(k.Time, k.Value) end
		end
		return "[" .. table.concat(points, ",") .. "]"
	end
	if kind == "Rect" then return ("[%g,%g,%g,%g]"):format(v.args[1], v.args[2], v.args[3], v.args[4]) end
	local t = typeof(v)
	if t == "UDim2" then return ("[%g,%g,%g,%g]"):format(v.X.Scale, v.X.Offset, v.Y.Scale, v.Y.Offset)
	elseif t == "UDim" then return ("[%g,%g]"):format(v.Scale, v.Offset)
	elseif t == "Vector2" then return ("[%g,%g]"):format(v.X, v.Y)
	elseif t == "Color3" then return ("[%d,%d,%d]"):format(math.floor(v.R * 255 + 0.5), math.floor(v.G * 255 + 0.5), math.floor(v.B * 255 + 0.5))
	elseif t == "EnumItem" then return '"' .. v.Name .. '"'
	elseif t == "Font" then return '"' .. tostring(v.Family or "") .. "|" .. tostring(v.Weight and v.Weight.Name or "") .. '"'
	elseif t == "number" then if v ~= v or v == math.huge or v == -math.huge then return "0" end return ("%g"):format(v)
	elseif t == "boolean" then return tostring(v)
	elseif t == "string" then return '"' .. v:gsub('[%c"\\]', function(c) return ("\\u%04x"):format(c:byte()) end) .. '"'
	end
	return nil
end
local KEEP = { "Name", "ClassName", "Visible", "Size", "Position", "AnchorPoint", "Text", "TextSize", "Font", "FontFace", "TextXAlignment",
	"TextYAlignment", "TextWrapped", "TextTruncate", "RichText", "BackgroundColor3", "BackgroundTransparency", "TextColor3", "TextTransparency",
	"ImageColor3", "ImageTransparency", "Image", "AutomaticSize", "LayoutOrder", "ZIndex", "ClipsDescendants", "FillDirection", "Padding",
	"HorizontalAlignment", "VerticalAlignment", "SortOrder", "PaddingLeft", "PaddingRight", "PaddingTop", "PaddingBottom", "CornerRadius", "TopLeftRadius", "TopRightRadius", "BottomLeftRadius", "BottomRightRadius",
	"Color", "Thickness", "Enabled", "Scale", "CanvasPosition", "CanvasSize", "CellSize", "CellPadding", "FillDirectionMaxCells",
	"MinSize", "MaxSize", "Rotation", "PlaceholderText", "ScaleType", "AspectRatio", "Transparency", "ImageRectOffset", "ImageRectSize",
	"Offset", "ApplyStrokeMode", "LineHeight", "TextStrokeTransparency", "SliceCenter", "SliceScale", "LineJoinMode", "GroupTransparency", "TileSize",
	"AutomaticCanvasSize", "TextScaled", "DominantAxis", "ScrollBarThickness" }
local function dump(o, out)
	local p = rawp(o)
	local parts = {}
	for _, k in ipairs(KEEP) do
		local v = p[k]
		if v ~= nil then
			local e = enc(v)
			if e then parts[#parts + 1] = '"' .. k .. '":' .. e end
		end
	end
	local kids = {}
	for _, c in ipairs(o.__kids) do kids[#kids + 1] = dump(c) end
	parts[#parts + 1] = '"kids":[' .. table.concat(kids, ",") .. "]"
	return "{" .. table.concat(parts, ",") .. "}"
end

local function save(name)
	mock.advance(0.6)
	local f = assert(io.open(dir .. "/" .. name:gsub("[^%w]+", "_") .. ".json", "w"))
	f:write(dump(window.gui))
	f:close()
end

-- the files shown through getcustomasset, for the renderer (rbxasset://custom/<path>)
for path, data in pairs(mock.files) do
	if path:sub(-4) == ".png" then
		local out = dir .. "/files/" .. path
		os.execute(("mkdir -p %q"):format(out:match("^(.*)/")))
		local f = io.open(out, "wb")
		if f then f:write(data) f:close() end
	end
end

local only = os.getenv("SNAP_ONLY")
if only == "" then only = nil end
for _, tab in ipairs(window.Tabs) do
	if not tab.Hidden and (not only or tab.Title == only) then
		tab:Select()
		mock.advance(0.3)
		if #tab.Pages > 1 then
			for _, page in ipairs(tab.Pages) do
				page:Select()
				-- SNAP_WAIT=seconds: lets the page's own updates (that run only while it is on screen) fill it first
				if tonumber(os.getenv("SNAP_WAIT") or "") then mock.advance(tonumber(os.getenv("SNAP_WAIT"))) end
				save(tab.Title .. "-" .. page.Name)
			end
		else
			save(tab.Title)
		end
	end
end
