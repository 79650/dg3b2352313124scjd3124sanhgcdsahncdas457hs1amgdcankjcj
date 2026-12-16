-- Qustāh · colour picker test: designs 5 (vertical bars), 7 (presets + recent) and 2 (thin bars + value boxes)
-- side by side, all working (wheel, bars, hex, Rainbow, Done). Drag the top bar to move, X to close.
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")

local palette = {
    window = Color3.fromRGB(20, 20, 22), card = Color3.fromRGB(27, 27, 29), input = Color3.fromRGB(37, 37, 40),
    edge = Color3.fromRGB(51, 51, 56), text = Color3.fromRGB(232, 232, 234), muted = Color3.fromRGB(154, 154, 162),
    accent = Color3.fromRGB(143, 184, 255), accentDeep = Color3.fromRGB(30, 42, 58),
}

local function create(class, props)
    local object = Instance.new(class)
    for k, v in pairs(props) do if k ~= "Parent" then object[k] = v end end
    if props.Parent then object.Parent = props.Parent end
    return object
end
local function corner(object, radius) return create("UICorner", { CornerRadius = radius or UDim.new(0, 6), Parent = object }) end
local function round(object) return corner(object, UDim.new(0.5, 0)) end
local function stroke(object, color, thickness, transparency)
    return create("UIStroke", { Color = color or palette.edge, Thickness = thickness or 1, Transparency = transparency or 0,
        ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = object })
end
local function label(parent, text, size, props)
    local l = create("TextLabel", { BackgroundTransparency = 1, Text = text, TextSize = size or 11, Font = Enum.Font.Gotham,
        TextColor3 = palette.muted, TextXAlignment = Enum.TextXAlignment.Left, Parent = parent })
    for k, v in pairs(props or {}) do l[k] = v end
    return l
end
local function toHex(c)
    return string.format("%02X%02X%02X", math.floor(c.R * 255 + 0.5), math.floor(c.G * 255 + 0.5), math.floor(c.B * 255 + 0.5))
end
local function fromHex(text)
    local hex = tostring(text):gsub("[^%x]", "")
    if #hex ~= 6 then return nil end
    return Color3.fromRGB(tonumber(hex:sub(1, 2), 16), tonumber(hex:sub(3, 4), 16), tonumber(hex:sub(5, 6), 16))
end

-- one shared drag: a press on a target starts it, mouse / touch moves feed it until release
local activeDrag
local function isPress(input)
    return input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch
end
local function dragOn(target, apply)
    target.InputBegan:Connect(function(input)
        if not isPress(input) then return end
        local function move(point)
            local p, size = target.AbsolutePosition, target.AbsoluteSize
            if size.X <= 0 or size.Y <= 0 then return end
            apply(math.clamp((point.X - p.X) / size.X, 0, 1), math.clamp((point.Y - p.Y) / size.Y, 0, 1))
        end
        activeDrag = move
        move(input.Position)
    end)
end

local parentGui = (gethui and gethui()) or game:GetService("CoreGui")
local old = parentGui:FindFirstChild("QustahPickerTest")
if old then old:Destroy() end
local gui = create("ScreenGui", { Name = "QustahPickerTest", ResetOnSpawn = false, ZIndexBehavior = Enum.ZIndexBehavior.Sibling, Parent = parentGui })
local connections = {}
local function connect(signal, fn) local c = signal:Connect(fn) table.insert(connections, c) return c end
connect(UserInputService.InputChanged, function(input)
    if activeDrag and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
        activeDrag(input.Position)
    end
end)
connect(UserInputService.InputEnded, function(input) if isPress(input) then activeDrag = nil end end)

-- window: a title bar (drag to move, X to close) over three panels
local panelWidth, gap = 250, 12
local window = create("Frame", {
    AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(panelWidth * 3 + gap * 4, 300),
    BackgroundColor3 = palette.window, BorderSizePixel = 0, Parent = gui,
})
corner(window, UDim.new(0, 10))
stroke(window, palette.edge)
local titleBar = create("TextButton", { Text = "", AutoButtonColor = false, BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 32), Parent = window })
label(titleBar, "Qustāh · color picker test (5 · 7 · 2)", 13, { Position = UDim2.fromOffset(gap, 0), Size = UDim2.new(1, -60, 1, 0), TextColor3 = palette.text, Font = Enum.Font.GothamMedium })
local close = create("TextButton", { Text = "X", TextSize = 12, Font = Enum.Font.GothamMedium, TextColor3 = palette.muted, BackgroundTransparency = 1,
    AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -6, 0, 0), Size = UDim2.fromOffset(28, 32), Parent = titleBar })
do
    local start, origin
    titleBar.InputBegan:Connect(function(input)
        if not isPress(input) then return end
        start, origin = input.Position, window.Position
        activeDrag = function(point)
            local d = point - start
            window.Position = UDim2.new(origin.X.Scale, origin.X.Offset + d.X, origin.Y.Scale, origin.Y.Offset + d.Y)
        end
    end)
end

local function makePanel(index, title)
    local panel = create("Frame", {
        Position = UDim2.fromOffset(gap + (index - 1) * (panelWidth + gap), 36), Size = UDim2.fromOffset(panelWidth, 250),
        BackgroundColor3 = palette.card, BorderSizePixel = 0, Parent = window,
    })
    corner(panel, UDim.new(0, 8))
    stroke(panel, palette.edge)
    create("UIPadding", { PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10), PaddingTop = UDim.new(0, 8), Parent = panel })
    label(panel, title, 12, { Size = UDim2.new(1, -40, 0, 16), TextColor3 = palette.text, Font = Enum.Font.GothamMedium })
    local swatch = create("Frame", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 0), Size = UDim2.fromOffset(30, 16), BorderSizePixel = 0, Parent = panel })
    corner(swatch, UDim.new(0, 4))
    stroke(swatch, palette.edge)
    return panel, swatch
end

-- the hue wheel: segments clipped by a round CanvasGroup, a card-coloured hole, the colour in the middle, a knob
local function makeWheel(parent, position, size, ringWidth)
    local wheel = create("TextButton", { Text = "", AutoButtonColor = false, BackgroundTransparency = 1, Position = position, Size = UDim2.fromOffset(size, size), Parent = parent })
    local clip = create("CanvasGroup", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = wheel })
    round(clip)
    local segments, radius = 120, size / 2 - ringWidth / 2
    local arc = 2 * math.pi * radius / segments + 1.5
    for i = 0, segments - 1 do
        local t = i / segments
        local angle = t * 2 * math.pi
        create("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), BorderSizePixel = 0, BackgroundColor3 = Color3.fromHSV(t, 1, 1),
            Position = UDim2.new(0.5, radius * math.sin(angle), 0.5, -radius * math.cos(angle)), Size = UDim2.fromOffset(arc, ringWidth + 8),
            Rotation = math.deg(angle), Parent = clip })
    end
    local hole = create("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(size - ringWidth * 2, size - ringWidth * 2),
        BackgroundColor3 = palette.card, BorderSizePixel = 0, ZIndex = 2, Parent = clip })
    round(hole)
    local inner = size - ringWidth * 2 - 14
    local backing = create("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(inner, inner),
        BackgroundColor3 = palette.input, BorderSizePixel = 0, ZIndex = 2, Parent = wheel })
    round(backing)
    stroke(backing, palette.edge)
    local preview = create("Frame", { Size = UDim2.fromScale(1, 1), BorderSizePixel = 0, ZIndex = 2, Parent = backing })
    round(preview)
    local knob = create("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(ringWidth + 2, ringWidth + 2), BorderSizePixel = 0, ZIndex = 3, Parent = wheel })
    round(knob)
    stroke(knob, Color3.new(1, 1, 1), 2)
    return {
        button = wheel, size = size, ringWidth = ringWidth,
        render = function(h, s, v, a)
            preview.BackgroundColor3 = Color3.fromHSV(h, s, v)
            preview.BackgroundTransparency = a
            local angle = h * 2 * math.pi
            knob.Position = UDim2.new(0.5, radius * math.sin(angle), 0.5, -radius * math.cos(angle))
            knob.BackgroundColor3 = Color3.fromHSV(h, 1, 1)
        end,
    }
end

-- a pill bar (horizontal or vertical) with a gradient and a round knob; returns the hit button and a render function
local function makeBar(parent, position, size, vertical, thickness)
    local backing = create("Frame", { Position = position, Size = size, BackgroundColor3 = palette.input, BorderSizePixel = 0, Parent = parent })
    round(backing)
    local light = create("Frame", { Size = vertical and UDim2.fromScale(0.5, 1) or UDim2.fromScale(1, 0.5), BackgroundColor3 = Color3.fromRGB(205, 205, 210),
        BackgroundTransparency = 0.6, BorderSizePixel = 0, Parent = backing })
    round(light)
    local fill = create("TextButton", { Text = "", AutoButtonColor = false, Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, ZIndex = 2, Parent = backing })
    round(fill)
    local gradient = create("UIGradient", { Rotation = vertical and 90 or 0, Parent = fill })
    local k = (thickness or 8) + 6
    local knob = create("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(k, k), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, ZIndex = 3, Parent = backing })
    round(knob)
    stroke(knob, palette.card, 2)
    return fill, function(fromColor, toColor, value, fade)
        if fade then
            fill.BackgroundColor3 = toColor
            gradient.Color = ColorSequence.new(Color3.new(1, 1, 1))
            gradient.Transparency = vertical and NumberSequence.new(0, 1) or NumberSequence.new(1, 0)
        else
            fill.BackgroundColor3 = Color3.new(1, 1, 1)
            gradient.Transparency = NumberSequence.new(0)
            -- vertical bars run bottom (0) to top (1)
            gradient.Color = vertical and ColorSequence.new(toColor, fromColor) or ColorSequence.new(fromColor, toColor)
        end
        knob.Position = vertical and UDim2.new(0.5, 0, 1 - value, 0) or UDim2.new(value, 0, 0.5, 0)
    end
end

local function makeButton(parent, text, position, size, primary, pill)
    local b = create("TextButton", { Text = text, TextSize = 11, Font = primary and Enum.Font.GothamMedium or Enum.Font.Gotham, AutoButtonColor = false,
        Position = position, Size = size, BackgroundColor3 = primary and palette.accentDeep or palette.input, TextColor3 = primary and palette.accent or palette.text,
        BorderSizePixel = 0, Parent = parent })
    if pill then round(b) else corner(b) end
    local edge = stroke(b, primary and palette.accent or palette.edge, 1, primary and 0.45 or 0)
    return b, edge
end
local function makeHex(parent, position, size, pill)
    local box = create("TextBox", { Text = "", TextSize = 11, Font = Enum.Font.GothamMedium, ClearTextOnFocus = false, TextColor3 = palette.text,
        TextXAlignment = Enum.TextXAlignment.Left, BackgroundColor3 = palette.input, BorderSizePixel = 0, Position = position, Size = size, Parent = parent })
    if pill then round(box) else corner(box) end
    stroke(box, palette.edge)
    create("UIPadding", { PaddingLeft = UDim.new(0, 26), Parent = box })
    local dot = create("Frame", { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, -18, 0.5, 0), Size = UDim2.fromOffset(12, 12), BorderSizePixel = 0, Parent = box })
    if pill then round(dot) else corner(dot, UDim.new(0, 3)) end
    return box, dot
end

-- shared picker state + wiring: each design gives its own render, this keeps hex, Rainbow, Done and the swatch
local function makeState(swatch, hexBox, hexDot, rainbowButton, rainbowEdge, doneButton, render, onDone, showAlphaInHex)
    local state = { h = 0.58, s = 0.65, v = 1, a = 0 }
    function state.update()
        local color = Color3.fromHSV(state.h, state.s, state.v)
        swatch.BackgroundColor3, swatch.BackgroundTransparency = color, state.a
        hexDot.BackgroundColor3, hexDot.BackgroundTransparency = color, state.a
        if not hexBox:IsFocused() then
            hexBox.Text = "#" .. toHex(color) .. (showAlphaInHex and (" · " .. math.floor((1 - state.a) * 100 + 0.5) .. "%") or "")
        end
        render(state)
    end
    hexBox.FocusLost:Connect(function()
        local color = fromHex(hexBox.Text:match("^%s*#?(%x+)") or "")
        if color then state.h, state.s, state.v = color:ToHSV() end
        state.update()
    end)
    local rainbowOn, rainbowConnection = false, nil
    rainbowButton.Activated:Connect(function()
        rainbowOn = not rainbowOn
        rainbowButton.BackgroundColor3 = rainbowOn and palette.accentDeep or palette.input
        rainbowButton.TextColor3 = rainbowOn and palette.accent or palette.text
        rainbowEdge.Color = rainbowOn and palette.accent or palette.edge
        if rainbowConnection then rainbowConnection:Disconnect() rainbowConnection = nil end
        if rainbowOn then
            rainbowConnection = connect(RunService.Heartbeat, function()
                state.h = (os.clock() / 5) % 1
                if state.s < 0.05 then state.s = 0.75 end
                state.update()
            end)
        end
    end)
    doneButton.Activated:Connect(function()
        if onDone then onDone(Color3.fromHSV(state.h, state.s, state.v)) end
        doneButton.Text = "Saved"
        task.delay(0.8, function() if doneButton.Parent then doneButton.Text = "Done" end end)
    end)
    return state
end

----- 5 · vertical bars beside the wheel -----
do
    local panel, swatch = makePanel(1, "5 · Vertical bars")
    local wheel = makeWheel(panel, UDim2.fromOffset(14, 30), 110, 13)
    local bars, renders = {}, {}
    for i, name in ipairs({ "S", "B", "A" }) do
        local x = 150 + (i - 1) * 28
        bars[i], renders[i] = makeBar(panel, UDim2.fromOffset(x, 34), UDim2.fromOffset(8, 86), true, 8)
        label(panel, name, 11, { Position = UDim2.fromOffset(x - 6, 124), Size = UDim2.fromOffset(20, 14), TextXAlignment = Enum.TextXAlignment.Center })
    end
    local hexBox, hexDot = makeHex(panel, UDim2.fromOffset(0, 150), UDim2.new(1, -124, 0, 24), true)
    local rainbow, rainbowEdge = makeButton(panel, "Rainbow", UDim2.new(1, -118, 0, 150), UDim2.fromOffset(62, 24), false, true)
    local done = makeButton(panel, "Done", UDim2.new(1, -52, 0, 150), UDim2.fromOffset(52, 24), true, true)
    panel.Size = UDim2.fromOffset(panelWidth, 190)
    local state
    state = makeState(swatch, hexBox, hexDot, rainbow, rainbowEdge, done, function(st)
        wheel.render(st.h, st.s, st.v, st.a)
        renders[1](Color3.fromHSV(st.h, 0, math.max(st.v, 0.15)), Color3.fromHSV(st.h, 1, math.max(st.v, 0.15)), st.s)
        renders[2](Color3.new(0, 0, 0), Color3.fromHSV(st.h, st.s, 1), st.v)
        renders[3](nil, Color3.fromHSV(st.h, st.s, st.v), 1 - st.a, true)
    end, nil, true)
    dragOn(wheel.button, function(x, y)
        local dx, dy = x - 0.5, y - 0.5
        if dx * dx + dy * dy < 1e-4 then return end
        state.h = (math.atan2(dx, -dy) / (2 * math.pi)) % 1
        state.update()
    end)
    dragOn(bars[1], function(_, y) state.s = 1 - y state.update() end)
    dragOn(bars[2], function(_, y) state.v = 1 - y state.update() end)
    dragOn(bars[3], function(_, y) state.a = math.floor(y * 100 + 0.5) / 100 state.update() end)
    state.update()
end

----- 7 · presets + recent; the wheel's inside sets saturation (centre = grey, edge = full colour) -----
do
    local panel, swatch = makePanel(2, "7 · Presets + recent")
    local wheel = makeWheel(panel, UDim2.fromOffset(0, 28), 100, 12)
    local labels, bars, renders = {}, {}, {}
    for i, name in ipairs({ "Brightness", "Opacity" }) do
        local y = 40 + (i - 1) * 36
        label(panel, name, 11, { Position = UDim2.fromOffset(112, y), Size = UDim2.new(1, -112, 0, 13) })
        labels[i] = label(panel, "", 11, { Position = UDim2.fromOffset(112, y), Size = UDim2.new(1, -112, 0, 13), TextXAlignment = Enum.TextXAlignment.Right })
        bars[i], renders[i] = makeBar(panel, UDim2.fromOffset(116, y + 17), UDim2.new(1, -120, 0, 8), false, 8)
    end
    -- presets, a divider, then up to four recent colours (added on Done)
    local row = create("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 138), Size = UDim2.new(1, 0, 0, 18), Parent = panel })
    create("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 7), VerticalAlignment = Enum.VerticalAlignment.Center, SortOrder = Enum.SortOrder.LayoutOrder, Parent = row })
    local state
    local function dot(color, size, order)
        local d = create("TextButton", { Text = "", AutoButtonColor = false, Size = UDim2.fromOffset(size, size), BackgroundColor3 = color, BorderSizePixel = 0, LayoutOrder = order, Parent = row })
        round(d)
        stroke(d, palette.edge)
        d.Activated:Connect(function() state.h, state.s, state.v = d.BackgroundColor3:ToHSV() state.update() end)
        return d
    end
    local presets = { Color3.fromRGB(255, 255, 255), Color3.fromRGB(224, 70, 70), Color3.fromRGB(90, 160, 255),
        Color3.fromRGB(91, 210, 122), Color3.fromRGB(242, 184, 75), Color3.fromRGB(180, 139, 232) }
    for i, c in ipairs(presets) do dot(c, 16, i) end
    create("Frame", { Size = UDim2.fromOffset(1, 14), BackgroundColor3 = palette.edge, BorderSizePixel = 0, LayoutOrder = 10, Parent = row })
    local recent = {}
    local function addRecent(color)
        for i = #recent, 1, -1 do if toHex(recent[i].BackgroundColor3) == toHex(color) then recent[i]:Destroy() table.remove(recent, i) end end
        table.insert(recent, 1, dot(color, 12, 0))
        if #recent > 4 then recent[#recent]:Destroy() table.remove(recent) end
        for i, d in ipairs(recent) do d.LayoutOrder = 10 + i end
    end
    local hexBox, hexDot = makeHex(panel, UDim2.fromOffset(0, 166), UDim2.new(1, -124, 0, 24))
    local rainbow, rainbowEdge = makeButton(panel, "Rainbow", UDim2.new(1, -118, 0, 166), UDim2.fromOffset(62, 24))
    local done = makeButton(panel, "Done", UDim2.new(1, -52, 0, 166), UDim2.fromOffset(52, 24), true)
    panel.Size = UDim2.fromOffset(panelWidth, 206)
    state = makeState(swatch, hexBox, hexDot, rainbow, rainbowEdge, done, function(st)
        wheel.render(st.h, st.s, st.v, st.a)
        renders[1](Color3.new(0, 0, 0), Color3.fromHSV(st.h, st.s, 1), st.v)
        renders[2](nil, Color3.fromHSV(st.h, st.s, st.v), 1 - st.a, true)
        labels[1].Text = tostring(math.floor(st.v * 100 + 0.5))
        labels[2].Text = math.floor((1 - st.a) * 100 + 0.5) .. "%"
    end, addRecent)
    local innerRadius = (wheel.size / 2 - wheel.ringWidth) / wheel.size
    dragOn(wheel.button, function(x, y)
        local dx, dy = x - 0.5, y - 0.5
        local distance = math.sqrt(dx * dx + dy * dy)
        if distance < 1e-3 then state.s = 0 state.update() return end
        if distance < innerRadius then
            state.s = math.clamp(distance / innerRadius, 0, 1)
        end
        state.h = (math.atan2(dx, -dy) / (2 * math.pi)) % 1
        state.update()
    end)
    dragOn(bars[1], function(x) state.v = x state.update() end)
    dragOn(bars[2], function(x) state.a = 1 - math.floor(x * 100 + 0.5) / 100 state.update() end)
    state.update()
end

----- 2 · thin bars with a value box on the right (type 0-100) -----
do
    local panel, swatch = makePanel(3, "2 · Thin bars + values")
    local wheel = makeWheel(panel, UDim2.fromOffset(0, 28), 100, 12)
    local bars, renders, boxes = {}, {}, {}
    for i, name in ipairs({ "Sat", "Bright", "Opacity" }) do
        local y = 30 + (i - 1) * 34
        label(panel, name, 11, { Position = UDim2.fromOffset(112, y), Size = UDim2.new(1, -150, 0, 13) })
        bars[i], renders[i] = makeBar(panel, UDim2.fromOffset(116, y + 18), UDim2.new(1, -160, 0, 4), false, 4)
        local box = create("TextBox", { Text = "", TextSize = 11, Font = Enum.Font.GothamMedium, ClearTextOnFocus = false, TextColor3 = palette.text,
            BackgroundColor3 = palette.input, BorderSizePixel = 0, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, y + 9),
            Size = UDim2.fromOffset(34, 20), Parent = panel })
        corner(box, UDim.new(0, 5))
        stroke(box, palette.edge)
        boxes[i] = box
    end
    local hexBox, hexDot = makeHex(panel, UDim2.fromOffset(0, 140), UDim2.new(1, -124, 0, 24))
    local rainbow, rainbowEdge = makeButton(panel, "Rainbow", UDim2.new(1, -118, 0, 140), UDim2.fromOffset(62, 24))
    local done = makeButton(panel, "Done", UDim2.new(1, -52, 0, 140), UDim2.fromOffset(52, 24), true)
    panel.Size = UDim2.fromOffset(panelWidth, 180)
    local state
    state = makeState(swatch, hexBox, hexDot, rainbow, rainbowEdge, done, function(st)
        wheel.render(st.h, st.s, st.v, st.a)
        renders[1](Color3.fromHSV(st.h, 0, math.max(st.v, 0.15)), Color3.fromHSV(st.h, 1, math.max(st.v, 0.15)), st.s)
        renders[2](Color3.new(0, 0, 0), Color3.fromHSV(st.h, st.s, 1), st.v)
        renders[3](nil, Color3.fromHSV(st.h, st.s, st.v), 1 - st.a, true)
        local values = { st.s, st.v, 1 - st.a }
        for i, box in ipairs(boxes) do
            if not box:IsFocused() then box.Text = tostring(math.floor(values[i] * 100 + 0.5)) end
        end
    end)
    for i, box in ipairs(boxes) do
        box.FocusLost:Connect(function()
            local n = tonumber(box.Text)
            if n then
                n = math.clamp(n, 0, 100) / 100
                if i == 1 then state.s = n elseif i == 2 then state.v = n else state.a = 1 - n end
            end
            state.update()
        end)
    end
    dragOn(wheel.button, function(x, y)
        local dx, dy = x - 0.5, y - 0.5
        if dx * dx + dy * dy < 1e-4 then return end
        state.h = (math.atan2(dx, -dy) / (2 * math.pi)) % 1
        state.update()
    end)
    dragOn(bars[1], function(x) state.s = x state.update() end)
    dragOn(bars[2], function(x) state.v = x state.update() end)
    dragOn(bars[3], function(x) state.a = 1 - math.floor(x * 100 + 0.5) / 100 state.update() end)
    state.update()
end

close.Activated:Connect(function()
    for _, c in ipairs(connections) do c:Disconnect() end
    gui:Destroy()
end)
window.Size = UDim2.fromOffset(panelWidth * 3 + gap * 4, 36 + 206 + gap)
