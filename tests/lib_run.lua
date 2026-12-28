-- Real UI lib in the mock Roblox: builds a window with the components the hub uses and checks what they draw.
-- Usage: texlua lib_run.lua <qustah-ui-lib.lua converted to Lua 5.3> [esp module converted to Lua 5.3]
local HERE = arg[0]:match("(.*/)") or "./"
package.path = HERE .. "?.lua;" .. package.path
local LIB, ESP = arg[1], arg[2]

local mock = dofile(HERE .. "mock.lua")
local V3 = Vector3.new

----- Minimal test framework -----
local results = { pass = 0, fail = 0, list = {} }
local function check(name, ok, detail)
	if ok then results.pass = results.pass + 1 else results.fail = results.fail + 1 end
	results.list[#results.list + 1] = { name = name, ok = ok, detail = detail }
end
local function test(name, fn)
	local ok, err = pcall(fn)
	if not ok then check(name .. " (hata)", false, tostring(err)) end
end
local function find(root, pred)
	for _, d in ipairs(root:GetDescendants()) do if pred(d) then return d end end
end
local function count(root, pred)
	local n = 0
	for _, d in ipairs(root:GetDescendants()) do if pred(d) then n = n + 1 end end
	return n
end
local function rgb(c) return c and math.floor(c.R * 255 + 0.5) .. "," .. math.floor(c.G * 255 + 0.5) .. "," .. math.floor(c.B * 255 + 0.5) end

----- World -----
local me = mock.player("Me", V3(0, 5, 20), { silent = true })
mock.PS.__p.LocalPlayer = me

local Lib
test("lib yükleniyor", function()
	Lib = assert(loadfile(LIB))()
	check("lib yüklendi", type(Lib) == "table" and Lib.Version ~= nil, Lib and Lib.Version)
end)
if not Lib then
	io.write(("[lib] %d geçti, %d kaldı\n"):format(results.pass, results.fail))
	for _, r in ipairs(results.list) do if not r.ok then io.write("  FAIL ", r.name, "\n         ", tostring(r.detail), "\n") end end
	os.exit(1)
end

local W = Lib:CreateWindow({ Title = "Test", Folder = "QustahLibTest" })
local Tab = W:Tab({ Title = "Main", Icon = "home" })
local Page = Tab:Page("One")
mock.advance(0.5)

test("Window:Value: menüde satırı yok, flag gibi kaydediliyor", function()
	local seen
	local value = W:Value({ Flag = "t_style", Default = "Smooth", Callback = function(v) seen = v end })
	mock.advance(0.1)
	check("Value: varsayılan Lib.Flags'te", Lib.Flags.t_style == "Smooth", tostring(Lib.Flags.t_style))
	check("Value: oluşurken Callback çalışmıyor", seen == nil)
	W:SetFlag("t_style", "Stripes")
	check("SetFlag → Callback", seen == "Stripes", tostring(seen))
	check("SetFlag → Value / Lib.Flags", value.Value == "Stripes" and Lib.Flags.t_style == "Stripes")
	check("config varsayılanı kaydedildi", W.Config.Defaults.t_style == "Smooth", tostring(W.Config.Defaults.t_style))
	local snapshot = {}
	for k, v in pairs(W.Flags) do snapshot[k] = v end
	check("profil anlık görüntüsünde var", snapshot.t_style == "Stripes")
	W:SetFlag("t_style", "Smooth")
end)

test("ColorChoice: noktalar ve seçici aynı rengi tutuyor", function()
	local card = Page:Card({ Title = "Colors", Icon = "palette" })
	local got
	local red, white = Color3.fromRGB(224, 70, 70), Color3.fromRGB(255, 255, 255)
	local choice = card:ColorChoice({
		Swatches = { Title = "Color", Style = "Dots", Default = "White", Items = { { "White", white }, { "Red", red } } },
		Picker = { Title = "Custom color", Flag = "t_color", Default = white },
		Callback = function(c) got = c end,
	})
	mock.advance(0.1)
	choice.Swatches:Set("Red")
	check("noktadan Red → seçici kırmızı", rgb(choice.Picker:Get()) == rgb(red), rgb(choice.Picker:Get()))
	check("Callback kırmızıyla çağrıldı", got and rgb(got) == rgb(red), rgb(got))
	W:SetFlag("t_color", white)
	check("seçiciden beyaz → nokta White", choice.Swatches.Value == "White", tostring(choice.Swatches.Value))
end)

test("Toggle Slider: değer etiketi uzun değerde kesilmiyor", function()
	local toggle = Page:Card({ Title = "Inline" }):Toggle({ Title = "Unlock zoom", Flag = "t_inl", Default = true,
		Slider = { Flag = "t_inlv", Min = 128, Max = 10000, Default = 10000, Suffix = " studs" } })
	local knob = find(game, function(d) return d.Name == "Value" and d.Text == "10000 studs" end)
	check("etiket var", knob ~= nil)
	check("kesme kapalı", knob and knob.TextTruncate == Enum.TextTruncate.None)
	check("yazı genişliğe sığıyor", knob and knob.Size.X.Offset >= #knob.Text * 6)
	toggle.Slider:Set(4160)
	check("4160 studs", knob and knob.Text == "4160 studs", knob and knob.Text)
end)

test("ChoiceList: seçim, buton, SetItem", function()
	local picked, pressed = {}, {}
	local list = Page:Card({ Title = "Saves" }):ChoiceList({ Items = { { Key = "Now", Note = "live", Color = "success" }, { Key = "1", Note = "4 different", Button = "Load" }, { Key = "2", Note = "empty", Dim = true } },
		Callback = function(k) picked[#picked + 1] = k end, OnButton = function(k) pressed[#pressed + 1] = k end })
	local holder = list.Row
	check("ilk satır seçili", list:Get() == "Now")
	holder["1"].Activated:Fire()
	check("tıklayınca seçiliyor", list:Get() == "1" and table.concat(picked, ",") == "1", table.concat(picked, ","))
	holder["1"].Action.Activated:Fire()
	check("buton ayrı çalışıyor", table.concat(pressed, ",") == "1" and holder["1"].Action.Visible == true)
	list:SetItem("1", { Note = "same as now", Button = false })
	check("SetItem: not ve buton", holder["1"].Note.Text == "same as now" and holder["1"].Action.Visible == false)
	check("butonsuz satırda buton yok", holder["2"].Action.Visible == false)
end)

test("SetCards: satırlar, buton, boş kart, gizli kart yer bırakıyor", function()
	local pressed = {}
	local sets = Page:Card({ Title = "Sets", Wide = true }):SetCards({ OnButton = function(k) pressed[#pressed + 1] = k end, Items = {
		{ Key = "1", Title = "Save 1", Note = "4 different", Button = "Load", Lines = { { "R", "Bomb", Color = "success" }, "-", { "1", "Acid" } } },
		{ Key = "2", Title = "Save 2", Empty = "not shared" }, { Key = "3", Title = "Save 3", Hidden = true } } })
	local row = sets.Row
	check("satır yazıları", row["1"].Line1.Value.Text == "Bomb" and row["1"].Line2.Rule.Visible == true and row["1"].Line3.Tag.Text == "1")
	check("boş kart", row["2"].Empty.Visible == true and row["2"].Empty.Text == "not shared" and row["2"].Action.Visible == false)
	check("2 kart yarı yarıya", row["1"].Size.X.Scale == 0.5 and row["3"].Visible == false)
	row["1"].Action.Activated:Fire()
	check("Load", table.concat(pressed, ",") == "1")
	sets:SetItem("1", { Lines = { { "R", "Bomb", Dim = true }, "-", { "1", "Acid" } } })
	check("Dim satır soluk", row["1"].Line1.Value.TextTransparency > 0.5 and row["1"].Line3.Value.TextTransparency == 0)
	sets:SetItem("1", { HeadTip = "1: Acid\nStyle: basic" })
	check("ipucu alanı sadece not yazısı", row["1"].Head.Size.X.Scale == 0 and row["1"].Head.Size.X.Offset < 90 and row["2"].Head.Visible == false, row["1"].Head.Size.X.Offset)
	row["1"].Head.MouseEnter:Fire()
	check("başlıkta ipucu, satır satır", sets.Card.window.tip.Visible == true and sets.Card.window.tipText.Text:find("Style: basic", 1, true) ~= nil and sets.Card.window.tipText.TextWrapped == true)
	row["1"].Head.MouseLeave:Fire()
	check("fare çıkınca ipucu kapanıyor", sets.Card.window.tip.Visible == false, sets.Card.window.tipText.Text)
	sets:SetItem("1", { Lines = { { "R", "Bomb", Tip = "Fire: Bomb" } } })
	row["1"].Line1.MouseEnter:Fire()
	check("satır ipucu", sets.Card.window.tip.Visible == true)
	row["1"].Line1.MouseLeave:Fire()
	local quiet = Page:Card({ Wide = true }):SetCards({ LineTips = false, Items = { { Key = "1", Title = "A", Lines = { { "R", "Bomb", Tip = "Fire: Bomb" } } } } })
	quiet.Row["1"].Line1.MouseEnter:Fire()
	check("LineTips = false: satırda balon yok", sets.Card.window.tip.Visible == false)
	sets:SetItem("1", { Lines = { { "R", "Bomb", Dim = true }, "-", { "1", "Acid" } } })
	local tall = row.Size.Y.Offset
	sets:SetItem("1", { Lines = { { "R", "Wall" } }, Button = false, Mark = true })
	check("SetItem: fazla satırlar gizli, buton yok", row["1"].Line1.Value.Text == "Wall" and row["1"].Line3.Visible == false and row["1"].Action.Visible == false)
	sets:SetItem("3", { Hidden = false })
	check("üçüncü açılınca üçe bölündü", math.abs(row["1"].Size.X.Scale - 1 / 3) < 1e-6 and row["3"].Visible == true and row.Size.Y.Offset <= tall)
end)

test("SetCards: Columns alt satıra geçiyor, LineColumns iki sütun, HeadButton başlıkta", function()
	local items = {}
	for i = 1, 4 do items[i] = { Key = tostring(i), Title = "S" .. i, Note = "n", Button = "Load", Lines = { { "R", "a" }, { "T", "b" }, { "Y", "c" } } } end
	items[4] = { Key = "4", Title = "", Empty = "ready", Color = "success" }
	local row = Page:Card({ Title = "Grid", Wide = true }):SetCards({ Items = items, Columns = 3, LineColumns = 2, HeadButton = true, Soft = true }).Row
	check("Soft: çerçeve yok", row["1"]:FindFirstChildOfClass("UIStroke").Transparency == 1 and row["1"].Mark.Visible == false)
	check("dördüncü kart alt satırda, solda", row["4"].Position.X.Scale == 0 and row["4"].Position.Y.Offset > 0 and row["1"].Position.Y.Offset == 0)
	check("üçüncü satır ikinci sütunda", row["1"].Line3.Position.X.Scale == 0.5 and row["1"].Line3.Position.Y.Offset == row["1"].Line1.Position.Y.Offset)
	check("buton başlıkta", row["1"].Action.Position.Y.Offset < 10 and row["1"].Action.Position.Y.Scale == 0)
	local wide = Page:Card({ Title = "Fill", Wide = true }):SetCards({ Items = { { Key = "a" }, { Key = "b" }, { Key = "c" }, { Key = "d" }, { Key = "e" } }, Columns = 3, Fill = true }).Row
	local prog = Page:Card({ Title = "Prog", Wide = true }):SetCards({ Soft = true, HeadButton = true, Items = { { Key = "1", Lines = { { "R", "a" } }, Foot = "Senko · Dokei", Progress = 0.5 }, { Key = "2", Title = "Save 2", Lines = { { "R", "b" } }, Mark = true, Faded = true } } })
	local pr = prog.Row
	check("ilerleme yarısı, köşeyi takip eden şekil kart kadar geniş", pr["1"].Progress.Visible == true and pr["1"].Progress.Size.X.Scale == 0.5 and pr["1"].Progress.Shape.Size.X.Scale == 2 and pr["1"].Progress.Shape.Size.Y.Offset == pr["1"].Size.Y.Offset)
	check("alt satır, soluk kart, işaret", pr["1"].Foot.Text == "Senko · Dokei" and pr["2"].Foot.Visible == false and pr["2"].Veil.Visible == true and pr["2"].Mark.Visible == true)
	check("işaret ismin altında, isim kadar", pr["2"].Mark.Size.X.Scale == 0 and pr["2"].Mark.Size.X.Offset > 20 and pr["2"].Mark.Size.X.Offset < 60 and pr["2"].Mark.Size.Y.Offset == 2, pr["2"].Mark.Size.X.Offset)
	prog:SetItem("1", { Progress = false })
	check("ilerleme kalkıyor", pr["1"].Progress.Visible == false)
	check("Fill: son sıradaki 2 kart yarı yarıya", wide.d.Size.X.Scale == 0.5 and wide.e.Position.X.Scale == 0.5 and math.abs(wide.a.Size.X.Scale - 1 / 3) < 1e-6)
	check("sade kart: sadece yazı", row["4"].HeadRule.Visible == false and row["4"].Empty.Text == "ready")
end)

test("PlayerPick: baştaki sensin, Change listeyi açıyor, seçince kapanıyor", function()
	local got
	local pick = Page:Card({ Title = "Player" }):PlayerPick({ Callback = function(id) got = id end })
	local row = pick.Row
	check("kendin + You", pick:Get() == me.UserId and row.You.Visible == true and row.PlayerName.Text == me.DisplayName)
	check("liste kapalı", pick.List.Row.Visible == false)
	row.Change.Activated:Fire()
	check("Change açtı", pick.List.Row.Visible == true and row.Change.Text == "Close")
	local other = mock.player("Pickme", V3(5, 5, 5), { silent = true })
	pick:Set(other.UserId)
	check("başkası: You yok, callback", got == other.UserId and row.You.Visible == false and row.PlayerName.Text == other.DisplayName)
	pick:SetNote("@x", "warning")
	check("not", row.Note.Text == "@x")
	local flat = Page:Card({ Wide = true }):PlayerPick({ Plain = true })
	flat:SetNote("not on u", nil, "green:", "success")
	check("Plain: kutusuz, notun başında renkli kelime", flat.Row.BackgroundTransparency == 1 and flat.Row.Lead.Text == "green:" and flat.Row.Lead.Visible == true and flat.Row.You.Visible == false)
	local big = Page:Card({ Wide = true }):PlayerPick({ Profile = true })
	check("Profile: @isim, altında çizgi", big.Row.Note.Text == "@" .. me.Name and big.Row:FindFirstChild("Rule") ~= nil and big.Row.You.Visible == false)
	big:SetStats({ { "Saves", "5 / 5" }, { "On u", "Save 1", "success" } })
	check("Profile: değerler yan yana", big.Row.Stat1.Text == "5 / 5" and big.Row.Stat2.Text == "Save 1" and big.Row.Stat1.Position.X.Offset < big.Row.Stat2.Position.X.Offset)
	big:SetStats({ { "Saves", "2 / 5" } })
	check("Profile: fazlası gizli", big.Row.Stat2.Visible == false and big.Row.Stat1.Text == "2 / 5")
	big:SetNote("Left the server", "warning")
	check("Profile: not @isim yerine", big.Row.Note.Text == "Left the server")
	big:SetNote("")
	check("Profile: not gidince @isim", big.Row.Note.Text == "@" .. me.Name)
	local chose
	big.Callback = nil big:OnChanged(function(id) chose = id end)
	big.Row.Change.Activated:Fire()
	local pop = big.Popup
	check("Profile: Change küçük pencere açıyor", pop ~= nil and pop.Parent ~= nil and big.List == nil and pop.Rows:FindFirstChild(other.Name) ~= nil)
	check("pencere: en üstte sensin", pop.Rows[me.Name].LayoutOrder == 1 and pop.Rows[me.Name]:FindFirstChild("You") ~= nil)
	pop.Search.Text = "pickm" mock.advance(0.1)
	check("pencere: arama süzüyor", pop.Rows[other.Name].Visible == true and pop.Rows[me.Name].Visible == false)
	local late = mock.player("Latecomer", V3(5, 5, 5)) mock.advance(0.1)
	check("pencere: yeni giren listede", pop.Rows:FindFirstChild("Latecomer") ~= nil and pop.Rows[me.Name].Visible == false)
	mock.removePlayer(late) mock.advance(0.1)
	check("pencere: çıkan listeden gidiyor", pop.Rows:FindFirstChild("Latecomer") == nil)
	pop.Rows[other.Name].Activated:Fire()
	check("pencere: seçince kapanıyor", big:Get() == other.UserId and chose == other.UserId and pop.Parent == nil)
	big.Row.Change.Activated:Fire()
	local cover, spot = big.Popup, game:GetService("UserInputService"):GetMouseLocation()
	W:_hideTip()
	rawget(cover, "__p").AbsoluteSize = Vector2.new(4000, 4000) rawget(cover, "__p").AbsolutePosition = Vector2.new(-100, -100)
	W:_tip("under it")
	check("pencere: alttaki kartın balonu çıkmıyor", W.tip.Visible == false, tostring(spot.X))
	rawget(cover, "__p").AbsoluteSize = Vector2.new(1, 1) rawget(cover, "__p").AbsolutePosition = Vector2.new(-900, -900)
	W:_tip("beside it")
	check("pencere dışında balon çalışıyor", W.tip.Visible == true)
	W:_hideTip() big.Row.Change.Activated:Fire()
	big.Row.Change.Activated:Fire() local again = big.Popup big.Row.Change.Activated:Fire()
	check("pencere: tekrar basınca kapanıyor", again ~= pop and again.Parent == nil)
	other:Destroy()
end)

test("Dropdown Wide / SetMark · Table Tint / CellColor / SetColumnTitle · başlık butonları üst üste binmiyor", function()
	local card = Page:Card({ Title = "Wide" })
	local dd = card:Dropdown({ Title = "1", Wide = true, Items = { "A", "B" }, Default = "A" })
	check("kutu satırı dolduruyor", dd.Row.Select.Size.X.Scale == 1 and dd.Row.Select:FindFirstChildOfClass("UISizeConstraint") == nil)
	dd:SetMark("success") dd:SetMark()
	local seen = {}
	local tbl = card:Table({ Columns = { "Key", "Now", "Save" }, Items = { { "R", "a", "b", Tint = "success" }, { "T", "c", "c" } }, Sortable = false,
		CellColor = function(row, column) seen[#seen + 1] = row[1] .. column return row.Tint and column == 3 and "success" or nil end })
	check("CellColor her hücreye", #seen >= 6, #seen)
	tbl:SetColumnTitle(3, "Save 4")
	local title = find(tbl.Row, function(d) return d:IsA("TextLabel") and d.Text == "Save 4" end)
	check("sütun adı değişti", title ~= nil)
	local a, b = card:HeaderButton({ Title = "Refresh" }), card:HeaderButton({ Title = "Codes" })
	card:HeaderSwitch({ Title = "Show in game" })
	local list = card._headItems
	check("aralarında 6 px", #list == 3 and list[2].right == list[1].right + list[1].width() + 6 and list[3].right == list[2].right + list[2].width() + 6)
end)

test("ThemeGallery: Show'dan fazlası katlı, Show N more / Show less", function()
	local card = Page:Card({ Title = "Gallery", Icon = "palette" })
	local g = card:ThemeGallery({ Flag = "t_gallery", Default = "Ash", Show = 4 })
	local holder = g.Row or card.body:FindFirstChild("ThemeGallery")
	local grid, more = holder.Grid, holder.More
	local function visible()
		local list = {}
		for _, c in ipairs(grid:GetChildren()) do if c.ClassName == "TextButton" and c.Visible then list[#list + 1] = c.Name end end
		table.sort(list)
		return #list
	end
	check("ilk 4 tema görünüyor, kalan 5 gizli", visible() == 4 and grid.Onyx.Visible and not grid.Forest.Visible, visible())
	check("buton \"Show 5 more\"", more.Visible and more.Label.Text == "Show 5 more", more.Label.Text)
	local folded = holder.Size.Y.Offset
	more.Activated:Fire()
	check("basınca hepsi görünüyor, buton \"Show less\"", visible() == 9 and more.Label.Text == "Show less" and g.Expanded == true)
	check("açılınca galeri uzuyor", holder.Size.Y.Offset > folded, holder.Size.Y.Offset .. " / " .. folded)
	more.Activated:Fire()
	check("Show less ile geri katlanıyor", visible() == 4 and holder.Size.Y.Offset == folded)
	g:Set("ScriptBlox")
	check("gizli tema seçilince liste kendiliğinden açılıyor", g.Expanded == true and grid.ScriptBlox.Visible)
	holder:Destroy() -- (the Settings gallery is looked up by name further down)
end)

test("Swatches Dots: çok renkli öğe geçişle dolu", function()
	local card = Page:Card({ Title = "Dots", Icon = "palette" })
	local sw = card:Swatches({ Title = "Bars", Style = "Dots", Default = "Ice", Items = {
		{ "Ice", Color3.fromRGB(79, 91, 213), Color3.fromRGB(63, 169, 245), Color3.fromRGB(159, 243, 255) },
		{ "Plain", Color3.fromRGB(200, 0, 0) } } })
	mock.advance(0.1)
	local ice = find(sw.Row, function(d) return d.Name == "Ice" and d.ClassName == "TextButton" end)
	local plain = find(sw.Row, function(d) return d.Name == "Plain" and d.ClassName == "TextButton" end)
	check("Ice noktasında UIGradient", ice and find(ice, function(d) return d.ClassName == "UIGradient" end) ~= nil)
	check("tek renkli noktada gradyan yok", plain and find(plain, function(d) return d.ClassName == "UIGradient" end) == nil)
end)

test("ServerList: satırlar, kendi sunucun, Join", function()
	local card = Page:Card({ Title = "Servers", Icon = "server" })
	local joined
	local list = card:ServerList({
		Fetch = function() return {
			{ id = "aaaaaaaa-1", playing = 3, maxPlayers = 20, ping = 120 },
			{ id = "aaaaaaaa-2", playing = 11, maxPlayers = 20, ping = 30 },
		} end,
		Current = function() return { id = "cccccccc-0", playing = 5, maxPlayers = 20, ping = 60 } end,
		OnJoin = function(server, current) joined = { server = server, current = current } end,
		OnHop = function() end,
	})
	mock.advance(1.5)
	local frame = list.Frame
	check("kaydırılan liste", frame and frame.ClassName == "ScrollingFrame", frame and frame.ClassName)
	local rows = frame and count(frame, function(d) return d.Name == "Server" end) or 0
	check("kendi satırın + 2 sunucu", rows == 3, tostring(rows))
	local join = frame and find(frame, function(d) return d.ClassName == "TextButton" and d.Text == "Join" end)
	if join then join.Activated:Fire() end
	check("Join → OnJoin(sunucu)", joined and joined.server and joined.current == false, joined and tostring(joined.current))
end)

test("ServerList Order: sıralama ve hop tek seçimde", function()
	local card = Page:Card({ Title = "Servers order", Icon = "server" })
	local hopped, saved
	local list = card:ServerList({
		Fetch = function() return {
			{ id = "bbbbbbbb-1", playing = 11, maxPlayers = 20, ping = 30 },
			{ id = "aaaaaaaa-2", playing = 3, maxPlayers = 20, ping = 120 },
		} end,
		Current = function() return { id = "cccccccc-0", playing = 5, maxPlayers = 20, ping = 60 } end,
		OnHop = function(order) hopped = order end,
		Order = { Flag = "srv_order", Default = "Random", Callback = function(v) saved = v end },
	})
	list.Refresh()
	mock.advance(1.5)
	local function button(text) return find(card.frame, function(d) return d.ClassName == "TextButton" and (d.Text == text or find(d, function(c) return c.ClassName == "TextLabel" and c.Text == text end) ~= nil) end) end
	local function first()
		local best
		for _, d in ipairs(list.Frame:GetDescendants()) do if d.Name == "Server" and d.LayoutOrder == 11 then best = d end end
		return best and find(best, function(c) return c.ClassName == "TextLabel" and c.Text:sub(1, 1) == "#" end).Text
	end
	check("Emptiest sıralama butonu yok, Hop ne yapacağını yazıyor", button("Hop to a random one") ~= nil)
	check("Random: gelen sıra", first() == "#bbbbbb", first())
	list.Order:Set("Emptiest")
	mock.advance(0.1)
	check("Emptiest: liste sıralandı, buton değişti", first() == "#aaaaaa" and button("Hop to the emptiest") ~= nil and saved == "Emptiest", first())
	list.Order:Set("Lowest ping")
	mock.advance(0.1)
	check("Lowest ping", first() == "#bbbbbb" and button("Hop to the lowest ping") ~= nil)
end)

test("SkyPreview ve LocationList çiziliyor", function()
	local card = Page:Card({ Title = "Sky", Icon = "sun" })
	local sky = card:SkyPreview({ Height = 74, Read = function() return { Hour = 13, Ambient = Color3.new(0.5, 0.5, 0.5), FromGame = true } end })
	sky:Update()
	mock.advance(0.1)
	local label = find(card.body, function(d) return d.ClassName == "TextLabel" and tostring(d.Text):find("13:00") end)
	check("gökyüzü saati yazıyor (13:00)", label ~= nil)
	local places = Page:Card({ Title = "Locations", Icon = "map-pin" })
	local went
	places:LocationList({ Items = { { Title = "Kage Office", Position = V3(10, 0, 0) }, { Title = "Shop", Position = V3(0, 0, 3000) } },
		Origin = function() return V3(0, 0, 0) end, Callback = function(item) went = item.Title end })
	mock.advance(2.5)
	local far = find(places.body, function(d) return d.ClassName == "TextLabel" and tostring(d.Text):find("3.0k studs") end)
	check("uzak yerin mesafesi (3.0k studs)", far ~= nil)
	local go = find(places.body, function(d) return d.ClassName == "TextButton" and d.Text == "Go" end)
	if go then go.Activated:Fire() end
	check("Go → Callback", went ~= nil, tostring(went))
end)

test("WhileVisible ve dependencyIcons", function()
	local card = Page:Card({ Title = "Loop", Icon = "clock" })
	local runs = 0
	local stop = card:WhileVisible(0.5, function() runs = runs + 1 end)
	check("WhileVisible durdurma fonksiyonu döndürüyor", type(stop) == "function")
	mock.advance(1.2)
	stop()
	local after = runs
	mock.advance(1.2)
	check("durdurunca çalışmıyor", runs == after, runs .. " / " .. after)
	local cleanup = Lib.Util.dependencyIcons(W)
	check("dependencyIcons temizleme fonksiyonu", type(cleanup) == "function")
end)

----- The ESP module with the real lib -----
if ESP then
	test("ESP modülü: önizleme kapsülleri kendi renklerinde", function()
		local EspKit = assert(loadfile(ESP))()(Lib)
		local settings = { HealthSegments = 5, ModeSegments = 1, TextSize = 14, Name = true, User = true, Distance = true,
			HealthBar = true, HealthText = true, ModeBar = true, ModeText = false, HealthPreset = "Ice", ModePreset = "Aurora",
			HealthBarStyle = "Smooth", ModeBarStyle = "Stripes", HealthBarOpacity = 1, ModeBarOpacity = 1 }
		local esp = EspKit.Create({ State = {}, Settings = settings, HealthColor = function(p) return EspKit.Palettes.ColorAt(EspKit.Palettes.Health.Ice, p) end,
			ModeColor = function(p) return EspKit.Palettes.ColorAt(EspKit.Palettes.Mode.Aurora, p) end })
		local keys = { colors = "t_hp", style = "t_hpstyle", opacity = "t_hpop", presetSetting = "HealthPreset", styleSetting = "HealthBarStyle",
			opacitySetting = "HealthBarOpacity", barSetting = "HealthBar" }
		W:Value({ Flag = "t_hp", Default = "Ice", Callback = function(v) settings.HealthPreset = v end })
		W:Value({ Flag = "t_hpstyle", Default = "Smooth", Callback = function(v) settings.HealthBarStyle = v end })
		W:Value({ Flag = "t_hpop", Default = 100, Callback = function(v) settings.HealthBarOpacity = v / 100 end })
		local card = Page:Card({ Title = "Preview", Icon = "scan-eye" })
		EspKit.Preview(card, { Settings = settings, Renderer = esp, Read = function()
			return { display = "Me", user = "Me", health = 1500, maxHealth = 2000, mode = 60, modeCap = 100, distance = 42 }
		end, Controls = { { Label = "HP", Presets = EspKit.Palettes.Health, Keys = keys } } })
		mock.advance(0.5)
		local hp = find(card.body, function(d) return d.Name == "HP" and d.ClassName == "Frame" end)
		check("HP kapsülü var", hp ~= nil)
		if not hp then return end
		local smooth = find(hp, function(d) return d.Name == "Smooth" and d.ClassName == "TextButton" end)
		local icon = smooth and smooth:FindFirstChildWhichIsA("Frame")
		check("Smooth ikonu açık gri (temaya bağlanmamış)", icon and rgb(icon.BackgroundColor3) == "207,211,220", icon and rgb(icon.BackgroundColor3))
		check("seçili düğme koyu gri (42,44,52)", rgb(smooth.BackgroundColor3) == "42,44,52", rgb(smooth.BackgroundColor3))
		local ice = find(hp, function(d) return d.Name == "Ice" and d.ClassName == "TextButton" end)
		local ring = ice and find(ice, function(d) return d.ClassName == "UIStroke" end)
		check("seçili renk halkası beyaz ve görünür", ring and rgb(ring.Color) == "238,240,244" and ring.Transparency == 0, ring and (rgb(ring.Color) .. " / " .. ring.Transparency))
		local mint = find(hp, function(d) return d.Name == "Mint" and d.ClassName == "TextButton" end)
		mint.Activated:Fire()
		check("noktaya basınca flag değişti", Lib.Flags.t_hp == "Mint", tostring(Lib.Flags.t_hp))
		local panel = find(card.body, function(d) return d.Name == "Panel" end)
		check("önizlemede panel çizildi", panel and panel:FindFirstChild("HealthBar") ~= nil)
		esp:Destroy()
	end)
end

if ESP then
	-- Stripes: one tiled picture when the executor has getcustomasset, frames otherwise (same look, ~40 objects less a bar)
	test("ESP modülü: Stripes tek resim (getcustomasset) ya da frame", function()
		local written = {}
		local oldWrite, oldAsset = writefile, getcustomasset
		local function panelWith(kit)
			local settings = { HealthSegments = 5, ModeSegments = 1, TextSize = 14, Name = true, User = true, Distance = true,
				HealthBar = true, HealthText = true, ModeBar = true, ModeText = false, HealthPreset = "Ice", ModePreset = "Aurora",
				HealthBarStyle = "Stripes", ModeBarStyle = "Stripes", HealthBarOpacity = 0.5, ModeBarOpacity = 1 }
			local plain = function() return Color3.new(1, 1, 1) end
			local renderer = kit.PanelRenderer(settings, { HealthColor = plain, ModeColor = plain, Colors = { back = Color3.new(), split = Color3.new() },
				Format = function(n) return tostring(n) end })
			local holder = Instance.new("Frame")
			local panel = renderer.BuildPanel(holder)
			renderer.UpdatePanel(panel, { display = "A", user = "a", health = 50, maxHealth = 100, mode = 60, modeCap = 100, distance = 10 })
			-- escapes: their icons are made when one is first shown, hidden again after
			local function icon(n) return holder:FindFirstChild("Escape" .. n, true) end
			check("ESP panel: kaçış ikonu gerekmeden yaratılmıyor", icon(1) == nil)
			renderer.UpdatePanel(panel, { display = "A", user = "a", health = 50, maxHealth = 100, mode = 60, modeCap = 100, distance = 10,
				escapes = { { left = 0, active = false }, { left = 7, active = false } } })
			check("ESP panel: iki kaçış, iki ikon", icon(1) and icon(1).Visible and icon(2) and icon(2).Visible and icon(3) == nil)
			renderer.UpdatePanel(panel, { display = "A", user = "a", health = 50, maxHealth = 100, mode = 60, modeCap = 100, distance = 10, escapes = {} })
			check("ESP panel: kaçış bitince ikonlar gizli", icon(1) and not icon(1).Visible and not icon(2).Visible)
			return holder, panel
		end
		writefile = function(path, data) written[path] = data end
		getcustomasset = function(path) return "rbxasset://custom/" .. path end
		local kit = assert(loadfile(ESP))()(Lib)
		local holder, panel = panelWith(kit)
		local tile = panel.healthFill.Stripes:FindFirstChild("Tile")
		check("resim yolu: Tile ImageLabel", tile ~= nil and tile.ClassName == "ImageLabel")
		check("resim: getcustomasset adresi", tile and tile.Image == "rbxasset://custom/QustahShindo/esp_stripes.png", tile and tile.Image)
		local png = written["QustahShindo/esp_stripes.png"]
		check("yazılan dosya PNG (89 bayt)", png and png:sub(2, 4) == "PNG" and #png == 89, png and #png)
		check("opaklık resme uygulandı (%50 → 0.85)", tile and math.abs(tile.ImageTransparency - 0.85) < 1e-6, tile and tile.ImageTransparency)
		local withImage = #holder:GetDescendants()
		writefile, getcustomasset = oldWrite, nil
		local kit2 = assert(loadfile(ESP))()(Lib)
		local holder2, panel2 = panelWith(kit2)
		check("getcustomasset yoksa frame çizgiler", panel2.healthFill.Stripes:FindFirstChild("Tile") == nil and #panel2.healthFill.Stripes:GetChildren() == 20,
			#panel2.healthFill.Stripes:GetChildren())
		local withFrames = #holder2:GetDescendants()
		check("resimle nesne sayısı çok daha az", withImage + 70 <= withFrames, withImage .. " / " .. withFrames)
		getcustomasset = oldAsset
	end)
end

test("Settings: tema kutuları, Text / Behaviour / Window, oyun başına profil yok", function()
	local tab = W:SettingsTab({ Compact = true })
	mock.advance(0.5)
	local root = W.main or W.gui
	local function titled(text) return root and find(root, function(d) return d.ClassName == "TextLabel" and d.Text == text end) end
	check("Theme / Text / Style / Behaviour / Window kartları", titled("Theme") ~= nil and titled("Text") ~= nil and titled("Style") ~= nil and titled("Behaviour") ~= nil and titled("Window") ~= nil)
	check("eski kartlar yok (Appearance, Layout, Theme editor)", titled("Appearance") == nil and titled("Layout") == nil and titled("Theme editor") == nil)
	local gallery = root and find(root, function(d) return d.Name == "ThemeGallery" end)
	check("tema galerisi var", gallery ~= nil)
	if gallery then
		local names = {}
		for _, c in ipairs(gallery.Grid:GetChildren()) do if c.ClassName == "TextButton" then names[#names + 1] = c.Name end end
		local want = "Ash,Charcoal,Midnight,Onyx,Forest,Wine,Amethyst,Peach,ScriptBlox,New"
		check("9 hazır tema + New (Ash ilk)", table.concat(names, ",") == want, table.concat(names, ","))
		check("9 temada Show more butonu yok", gallery.More.Visible == false)
		-- Plain selection: the selected sidebar row grey instead of the accent's tint, with any theme
		local T = Lib.Theme
		check("Plain selection kapalı: seçili satır vurgu tonunda", T.colors.dockSelected == T.colors.accentDeep)
		W:SetFlag("__ui_plain_selection", true)
		check("Plain selection açık: seçili satır gri", T.plainSelection == true and T.colors.dockSelected == T.colors.selected
			and T.colors.dockSelected ~= T.colors.accentDeep)
		W:SetFlag("__ui_plain_selection", false)
		check("Plain selection kapanınca vurgu tonu geri", T.colors.dockSelected == T.colors.accentDeep)
		local midnight = Lib.Theme.packs.Midnight
		check("Midnight Charcoal'ın durum renklerini alıyor", midnight and midnight.success == Lib.Theme.packs.Charcoal.success and midnight.accent ~= nil)
		check("Forest yeni zümrüt görünüşünde", Lib.Theme.packs.Forest.accent == Color3.fromRGB(52, 224, 161))
		check("varsayılan theme Ash", Lib.Theme.defaultPack == "Ash")
		local forest = gallery.Grid:FindFirstChild("Forest")
		forest.Activated:Fire()
		mock.advance(0.1)
		check("Forest kutusuna basınca tema Forest", Lib.Flags.__ui_theme == "Forest" and Lib.Theme.pack == "Forest", tostring(Lib.Flags.__ui_theme))
		local shot = forest:FindFirstChild("Shot")
		check("kutu temanın kendi rengiyle çizili (Forest zümrüt)", shot and rgb(shot.BackgroundColor3) == "13,31,26", shot and rgb(shot.BackgroundColor3))
		W:SetFlag("__ui_theme", "Charcoal")
	end
	local mouse = titled("Free mouse")
	check("Free mouse satırında ikon yok", mouse and mouse.Parent and mouse.Parent:FindFirstChildWhichIsA("ImageLabel") == nil)
	check("oyun başına profil seçeneği yok", titled("Separate profiles per game") == nil and W.Config.SetPerGame == nil)
end)

test("Profiles: tablo, sağ tık menüsü, yeniden adlandırma, auto, silme", function()
	local root = W.gui
	local tableFrame = find(root, function(d) return d.Name == "ProfileTable" end)
	check("profil tablosu var", tableFrame ~= nil)
	if not tableFrame then return end
	local head = tableFrame:FindFirstChild("Head")
	local cols = {}
	for _, c in ipairs(head:GetChildren()) do if c.ClassName == "TextButton" or c.ClassName == "TextLabel" then cols[#cols + 1] = { c.Position.X.Scale * 100 + c.Position.X.Offset / 1000, c.Name } end end
	table.sort(cols, function(a, b) return a[1] < b[1] end)
	local names = {}
	for _, c in ipairs(cols) do names[#names + 1] = c[2] end
	check("sütunlar Name, Note, Saved, Settings, Differs, Auto", table.concat(names, ",") == "Name,Note,Saved,Settings,Differs,Auto", table.concat(names, ","))
	local rows = tableFrame:FindFirstChild("Rows")
	local function row(name) return rows:FindFirstChild("Profile_" .. name) end
	-- (ClipsDescendants does not follow a UICorner: the head and the last row round their own outer corners)
	local headCorner = head:FindFirstChildWhichIsA("UICorner")
	check("başlık şeridinin sadece üst köşeleri yuvarlak, yama yok (tek renk)", headCorner ~= nil and head:FindFirstChild("EdgeFill") == nil
		and headCorner.TopLeftRadius.Offset > 0 and headCorner.BottomLeftRadius.Offset == 0)
	local function tags(r)
		local out = {}
		local t = r and find(r, function(d) return d.Name == "Tags" end)
		for _, chip in ipairs(t and t:GetChildren() or {}) do
			local text = chip:FindFirstChild("Text")
			if text then out[#out + 1] = text.Text end
		end
		return table.concat(out, ",")
	end
	check("Default satırı ACTIVE + LOCKED", tags(row("Default")) == "ACTIVE,LOCKED", tags(row("Default")))
	local shareTitle = find(root, function(d) return d.Name == "Title" and d:IsA("TextLabel") and d.Text:find("^Share code") ~= nil end)
	check("paylaşım kodunun başlığı profili söylüyor", shareTitle and shareTitle.Text == "Share code · Default", shareTitle and shareTitle.Text)
	check("paylaşım kodunda <> ikonu yok", shareTitle and #shareTitle.Parent:GetChildren() > 0 and find(shareTitle.Parent, function(d) return d:IsA("ImageLabel") and d.Position.X.Offset == 10 end) == nil and shareTitle.Position.X.Offset == 10)
	check("eski kartlar yok (Saved, New profile)", find(root, function(d) return d.Name == "ProfileList" end) == nil)

	local emptyLine = rows:FindFirstChild("Empty")
	check("profil yokken boş satırı tablonun içinde, ortada", emptyLine and emptyLine.Visible and emptyLine.Text:find("No saved profiles") ~= nil
		and emptyLine.TextXAlignment == Enum.TextXAlignment.Center)
	check("boş satır varken Default tabloyu kapatmıyor (çizgisi var)", row("Default"):FindFirstChild("EdgeFill") == nil and row("Default"):FindFirstChild("Line").Visible)

	-- Create
	local holder = find(root, function(d) return d.Name == "CreateProfile" end)
	local box = holder and find(holder, function(d) return d.ClassName == "TextBox" end)
	local action = holder and find(holder, function(d) return d.Name == "Action" end)
	-- one bar: a New / Import switch, then the chosen field (the other hidden)
	local createHolder = find(root, function(d) return d.Name == "CreateProfile" end)
	local importHolder = find(root, function(d) return d.Name == "ImportProfile" end)
	local mode = createHolder and createHolder.Parent:FindFirstChild("Mode")
	check("New / Import tek çubuk: anahtar + seçilen alan", mode ~= nil and createHolder.Visible and not importHolder.Visible
		and mode.New.BackgroundTransparency == 0 and mode.Import.BackgroundTransparency == 1)
	if mode then
		mode.Import.Activated:Fire()
		check("Import seçilince alanı değişiyor", importHolder.Visible and not createHolder.Visible and mode.Import.BackgroundTransparency == 0)
		mode.New.Activated:Fire()
	end
	local bottomPad = createHolder and createHolder.Parent:FindFirstChildOfClass("UIPadding")
	check("tablo ile New / Import arasında boşluk", bottomPad and bottomPad.PaddingTop.Offset == 6 and bottomPad.PaddingBottom.Offset == 0)
	check("Create kutusu tablonun altında, Import yanında", holder and holder.Parent and holder.Parent.Name == "Bottom" and holder.Parent:FindFirstChild("ImportProfile") ~= nil)
	box.Text = "Farm"
	action.Activated:Fire()
	mock.advance(0.2)
	check("Farm oluştu ve satırı var", W.Config:Exists("Farm") and row("Farm") ~= nil)
	local settingsCell = row("Farm") and row("Farm"):FindFirstChild("Settings")
	check("Settings sütununda ayar sayısı", settingsCell and tonumber(settingsCell.Text) and tonumber(settingsCell.Text) > 0, settingsCell and settingsCell.Text)
	check("profil varken boş satır gizli", not emptyLine.Visible)
	local last
	for _, r in ipairs(rows:GetChildren()) do if r:IsA("GuiObject") and r.Name ~= "Empty" and (not last or r.LayoutOrder > last.LayoutOrder) then last = r end end
	local lastCorner = last and last:FindFirstChildWhichIsA("UICorner")
	check("son satırın sadece alt köşeleri yuvarlak, yama ve çizgi yok", lastCorner ~= nil and last:FindFirstChild("EdgeFill") == nil
		and lastCorner.BottomLeftRadius.Offset > 0 and lastCorner.TopLeftRadius.Offset == 0 and not last:FindFirstChild("Line").Visible)

	-- hovering "· N unsaved" lists the changes (saved -> now)
	local toggleFlag, before
	for flag, value in pairs(W.Config:Snapshot()) do
		if type(value) == "boolean" and W.flags[flag] and (W.Config.ActiveFlags or {})[flag] ~= nil then toggleFlag, before = flag, value break end
	end
	check("değiştirilecek bir toggle bulundu", toggleFlag ~= nil)
	W:SetFlag(toggleFlag, not before)
	mock.advance(1.2)
	local changesButton = find(root, function(d) return d.Name == "Changes" end)
	changesButton.MouseEnter:Fire()
	mock.advance(0.05)
	local panel = find(W.gui, function(d) return d.Name == "ChangesTip" end)
	local change = panel and panel:FindFirstChild("Change")
	local was = before and "on" or "off"
	check("unsaved üstüne gelince değişiklik listesi", panel and panel.Visible and change ~= nil, toggleFlag)
	check("eski → yeni değer", change and change:FindFirstChild("Saved").Text == was .. "  →" and change:FindFirstChild("Now").Text == (was == "on" and "off" or "on"),
		change and (change:FindFirstChild("Saved").Text .. " | " .. change:FindFirstChild("Now").Text))
	changesButton.MouseLeave:Fire()
	check("çıkınca liste kapanıyor", not panel.Visible)
	W:SetFlag(toggleFlag, before)
	mock.advance(1.2)

	-- right click menu
	local function menuItems()
		local menu = find(W.gui, function(d) return d.Name == "ContextMenu" end)
		local list = {}
		for _, c in ipairs(menu and menu:GetChildren() or {}) do if c.ClassName == "TextButton" then list[#list + 1] = c end end
		table.sort(list, function(a, b) return a.LayoutOrder < b.LayoutOrder end)
		local out = {}
		for _, c in ipairs(list) do out[#out + 1] = c.Name end
		return table.concat(out, ","), menu
	end
	row("Default").MouseButton2Click:Fire()
	mock.advance(0.05)
	check("Default menüsü: Duplicate, Share code", (menuItems()) == "Duplicate,Share code", (menuItems()))
	row("Farm").MouseButton2Click:Fire()
	mock.advance(0.05)
	local items, menu = menuItems()
	check("tek menü açık", count(W.gui, function(d) return d.Name == "ContextMenu" end) == 1)
	check("Farm menüsü: Overwrite, Rename, Edit note, Duplicate, Share code, Delete", items == "Overwrite,Rename,Edit note,Duplicate,Share code,Delete", items)
	menu:FindFirstChild("Rename").Activated:Fire()
	mock.advance(0.05)
	check("menü kapandı", find(W.gui, function(d) return d.Name == "ContextMenu" end) == nil)
	local dialog = find(W.main, function(d) return d.Name == "Dialog" end)
	local input = dialog and find(dialog, function(d) return d.Name == "Input" end)
	check("Rename penceresinde isim kutusu (dolu)", input and input.Text == "Farm", input and input.Text)
	input.Text = "PvP"
	find(dialog, function(d) return d.ClassName == "TextButton" and d.Name == "Rename" end).Activated:Fire()
	mock.advance(0.1)
	check("Farm → PvP", W.Config:Exists("PvP") and not W.Config:Exists("Farm") and row("PvP") ~= nil and row("Farm") == nil)

	-- sort
	head:FindFirstChild("Name").Activated:Fire()
	mock.advance(0.05)
	local nameHead = head:FindFirstChild("Name")
	check("sıralama oku yok", nameHead:FindFirstChild("Arrow") == nil)
	check("Name'e basınca başlığı accent renginde", nameHead:FindFirstChild("Text").TextColor3 == Lib.Theme.get("accent"))

	-- auto
	local switch = find(row("PvP"), function(d) return d.Name == "Auto" end)
	switch.Activated:Fire()
	mock.advance(0.05)
	check("Auto anahtarı: PvP başlangıçta yüklenir", W.Config:GetAutoLoad() == "PvP", tostring(W.Config:GetAutoLoad()))
	check("Default'ta silme ikonu yok", find(row("Default"), function(d) return d.Name == "Delete" end) == nil)

	-- colour: auto from the name, a pick from the row's menu, Auto back
	local function dotColor(name) local dot = find(row(name), function(d) return d.Name == "Dot" end) return dot and dot.BackgroundColor3 end
	local autoColor = dotColor("PvP")
	row("PvP").MouseButton2Click:Fire()
	mock.advance(0.05)
	local menuFrame = find(W.gui, function(d) return d.Name == "ContextMenu" end)
	local colorRow = menuFrame and menuFrame:FindFirstChild("Color")
	check("menüde Color satırı (8 renk + Auto)", colorRow and colorRow:FindFirstChild("Color8") and colorRow:FindFirstChild("Reset") and colorRow.Reset.Text == "Auto")
	local pickIndex = autoColor == Color3.fromRGB(160, 125, 232) and 7 or 6
	colorRow:FindFirstChild("Color" .. pickIndex).Activated:Fire()
	mock.advance(0.1)
	check("seçilen renk noktaya geçiyor ve kaydediliyor", dotColor("PvP") ~= autoColor and W.Config:ReadMeta().PvP.color == pickIndex)
	row("PvP").MouseButton2Click:Fire()
	mock.advance(0.05)
	menuFrame = find(W.gui, function(d) return d.Name == "ContextMenu" end)
	check("menüde seçili renk halkalı", menuFrame.Color:FindFirstChild("Color" .. pickIndex):FindFirstChildWhichIsA("UIStroke").Transparency == 0)
	menuFrame.Color.Reset.Activated:Fire()
	mock.advance(0.1)
	check("Auto: renk yine isimden", dotColor("PvP") == autoColor and W.Config:ReadMeta().PvP.color == nil)

	-- Differs: hovering the number lists the settings the profile has otherwise
	local someFlag, before
	for flag, value in pairs(W.Config:Snapshot()) do
		if type(value) == "boolean" and W.flags[flag] and (W.Config.ActiveFlags or {})[flag] ~= nil then someFlag, before = flag, value break end
	end
	W:SetFlag(someFlag, not before)
	mock.advance(1.2)
	-- (the table is redrawn when its page is shown)
	local pageFrame = tableFrame:FindFirstAncestorWhichIsA("ScrollingFrame")
	pageFrame.Visible = false pageFrame.Visible = true
	mock.advance(0.1)
	local differsCell = row("PvP"):FindFirstChild("Differs")
	differsCell.MouseEnter:Fire()
	mock.advance(0.05)
	local panel = find(W.gui, function(d) return d.Name == "ChangesTip" end)
	check("Differs üstüne gelince profil -> şimdi listesi", panel and panel.Visible and panel:FindFirstChild("Title").Text == "PvP vs now" and panel:FindFirstChild("Change") ~= nil,
		panel and panel:FindFirstChild("Title") and panel.Title.Text)
	differsCell.MouseLeave:Fire()
	check("çıkınca kapanıyor", not panel.Visible)
	W:SetFlag(someFlag, before)
	mock.advance(1.2)

	-- delete icon
	find(row("PvP"), function(d) return d.Name == "Delete" end).Activated:Fire()
	mock.advance(0.05)
	dialog = find(W.main, function(d) return d.Name == "Dialog" end)
	find(dialog, function(d) return d.ClassName == "TextButton" and d.Name == "Delete" end).Activated:Fire()
	mock.advance(0.1)
	check("PvP silindi, autoload temizlendi", not W.Config:Exists("PvP") and row("PvP") == nil and W.Config:GetAutoLoad() == nil)
end)

test("Info: Status yok; Errors kartında kodun başlığında copy + çöp kutusu", function()
	local root = W.gui
	local function titled(text) return find(root, function(d) return d.ClassName == "TextLabel" and d.Text == text end) end
	check("Status, About, Disconnects kartları yok", titled("Status") == nil and titled("About") == nil and titled("Disconnects") == nil
		and find(root, function(d) return d.Name == "Banner" end) == nil)
	local card = titled("Errors")
	while card and not card:FindFirstChild("Clear", true) do card = card.Parent end
	check("Errors kartında Clear (çöp kutusu)", card ~= nil)
	if not card then return end
	check("eski Copy debug info butonu yok", card:FindFirstChild("Copy debug info", true) == nil)
	local clear = card:FindFirstChild("Clear", true)
	local head = clear.Parent
	local copy = head:FindFirstChild("Copy")
	check("çöp kutusu copy iconunun yanında (aynı başlıkta, solunda)", copy ~= nil and copy.ClassName == "ImageButton" and clear.Position.X.Offset < copy.Position.X.Offset,
		tostring(copy and copy.Position) .. " / " .. tostring(clear.Position))
	-- (the debug info reads these; the mock's game has none)
	local gameProps = rawget(game, "__p")
	gameProps.GameId, gameProps.PlaceId, gameProps.JobId = gameProps.GameId or 1234, gameProps.PlaceId or 5678, gameProps.JobId or ""
	mock.clipboard = nil
	W:ReportError("Test", "boom")
	mock.advance(0.1)
	copy.Activated:Fire()
	local copied = mock.clipboard
	check("copy iconu debug bilgisini kopyalıyor (hatalar dahil)", copied ~= nil and copied:find("executor", 1, true) ~= nil and copied:find("boom", 1, true) ~= nil, tostring(copied))
	clear.Activated:Fire()
	mock.advance(0.1)
	check("çöp kutusu hataları temizliyor", #W:GetErrors() == 0)
	check("hata yokken No errors yazıyor", titled("No errors in this session") ~= nil)
end)

test("Fontlar ve ikonlar: repodan indirilip getcustomasset ile", function()
	local root = os.getenv("LIB_ROOT")
	check("LIB_ROOT var", root ~= nil)
	if not root then return end
	local function serve(prefix, dir)
		mock.httpRoutes[prefix] = function(url)
			local f = assert(io.open(dir .. url:match("([^/]+)$"), "rb"))
			local body = f:read("a") f:close()
			return body
		end
	end
	serve("/qustah-loader/refs/heads/main/icons/sheet/", root .. "/qustah/icons/")   -- (the sheet is built here and copied to the public qustah-loader repo)
	local oldAsset = getcustomasset
	getcustomasset = function(path) return "rbxasset://custom/" .. path end

	-- fonts
	local Fonts = Lib.Fonts
	check("font listesi: Ubuntu, Jura, Roboto, Michroma, Josefin Sans", table.concat(Fonts.available(), ",") == "Ubuntu,Jura,Roboto,Michroma,Josefin Sans", table.concat(Fonts.available(), ","))
	check("varsayılan font Ubuntu, yazı boyutu Normal", Fonts.current == "Ubuntu" and W.Lib.Flags.__ui_font == "Ubuntu" and W.Lib.Flags.__ui_textsize == "Normal", tostring(Fonts.current) .. " " .. tostring(W.Lib.Flags.__ui_textsize))
	mock.advance(0.5)
	local written = false
	for path in pairs(mock.files) do if path:find("QustahUI/fonts", 1, true) then written = true end end
	check("font indirilmiyor (Roblox'un kendi aileleri)", not written)
	check("Jura: Roblox'un kendi ailesi", Fonts.family("Jura") == "rbxasset://fonts/families/Jura.json", tostring(Fonts.family("Jura")))
	Fonts.set("Ubuntu")
	mock.advance(0.1)
	local text = find(W.gui, function(d) return d.ClassName == "TextLabel" and not d:GetAttribute("QCode") and not d:GetAttribute("QFixedFont") end)
	local family = text and text.FontFace and text.FontFace.args and text.FontFace.args[1]
	check("yazılar Ubuntu'da", family ~= nil and family == Fonts.family("Ubuntu"), tostring(family))
	check("Code font seçeneği yok", find(W.gui, function(d) return d.ClassName == "TextLabel" and d.Text == "Code font" end) == nil)

	-- icons: the lib's own sheet (qustah/icons, filled, 14 - 30 px) for its icons, asset ids for the rest
	local Icons = Lib.Icons
	check("ikon boyutlari 14,16,20,24,28,30", table.concat(Icons.Sizes, ",") == "14,16,20,24,28,30")
	check("fitSize: 10->14, 12->14, 15->16, 18->20, 22->24, 40->30", Icons.fitSize(10) == 14 and Icons.fitSize(12) == 14 and Icons.fitSize(15) == 16
		and Icons.fitSize(18) == 20 and Icons.fitSize(22) == 24 and Icons.fitSize(40) == 30)
	Icons._resetSheets()
	-- (the mock's boxes are 100 x 20 on screen: these say how big they are)
	local house = Icons.Image("house", { Size = UDim2.fromOffset(16, 16) })
	house.AbsoluteSize = Vector2.new(16, 16)
	house.Parent = W.gui
	mock.advance(0.5)
	Icons.Apply(house, "house")
	local page = mock.files["QustahUI/icons/qustah-v42-qustah-v42-1.png"]
	check("qustah sayfasi indirildi (v42)", page ~= nil)
	check("house: qustah sayfasindan", tostring(house.Image):find("qustah%-v42") ~= nil, house.Image)
	check("house 16 px hucre", house.ImageRectSize == Vector2.new(16, 16), tostring(house.ImageRectSize))
	check("sayfa ikonu Pixelated", house.ResampleMode == Enum.ResamplerMode.Pixelated, tostring(house.ResampleMode))
	-- smooth (the dock): the same cell from the smooth page, with the smooth filter
	local soft = Icons.Image("house", { Size = UDim2.fromOffset(20, 20) })
	soft.AbsoluteSize = Vector2.new(20, 20)
	soft.Parent = W.gui
	Icons.Apply(soft, "house", true)
	mock.advance(0.2)
	check("yumuşak sayfa da indirildi", mock.files["QustahUI/icons/qustah-v42-qustah-v42-s1.png"] ~= nil)
	check("smooth: yumuşak sayfadan, Default filtre", tostring(soft.Image):find("qustah%-v42%-s1") ~= nil
		and soft.ResampleMode == Enum.ResamplerMode.Default, tostring(soft.Image) .. " " .. tostring(soft.ResampleMode))
	check("normal ikon pikselli sayfada kaldı", tostring(house.Image):find("%-s1") == nil)
	local dockIcons, smoothIcons = 0, 0
	for _, d in ipairs(W.dock:GetDescendants()) do
		if d.Name == "Icon" and d.ClassName == "ImageLabel" and d.Parent and d.Parent.Name:sub(-3) == "Tab" then
			dockIcons = dockIcons + 1
			if d:GetAttribute("QSmooth") == true then smoothIcons = smoothIcons + 1 end
		end
	end
	check("dock'taki sekme ikonları yumuşak", dockIcons > 0 and smoothIcons == dockIcons, smoothIcons .. "/" .. dockIcons)
	local crown = Instance.new("ImageLabel")
	crown.Size = UDim2.fromOffset(16, 16)
	crown.AbsoluteSize = Vector2.new(16, 16)
	crown.Parent = W.gui
	Icons.Apply(crown, "crown")
	mock.advance(0.2)
	check("sadece sayfada olan ikon (frog) bulunuyor", Icons.Get("frog") ~= nil and Icons.Get("record") ~= nil)
	check("hub ikonu crown da sayfada", tostring(crown.Image):find("qustah%-v42") ~= nil, crown.Image)
	local anchor = Instance.new("ImageLabel")
	anchor.Size = UDim2.fromOffset(16, 16)
	anchor.AbsoluteSize = Vector2.new(16, 16)
	anchor.Parent = W.gui
	Icons.Apply(anchor, "anchor")
	mock.advance(0.2)
	check("sayfada olmayan ikon: lucide asset id (indirme yok)", tostring(anchor.Image):find("^rbxassetid://") ~= nil, anchor.Image)
	local fetched = false
	for path in pairs(mock.files) do if path:find("lucide", 1, true) then fetched = true end end
	check("lucide sayfası indirilmiyor", not fetched)
	local own = Instance.new("ImageLabel")
	own.Parent = W.gui
	Icons.Apply(own, "rbxassetid://1234567")
	check("rbxassetid ile kendi ikonu", own.Image == "rbxassetid://1234567", own.Image)
	-- a size asked for goes to the nearest allowed one, centre kept
	local holder = Instance.new("Frame")
	holder.Parent = W.gui
	local small = Icons.themed(holder, "x", 12, "muted", { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 10, 0.5, 0) })
	check("12 px istenen ikon 14 px, ortasi ayni", small.Size == UDim2.fromOffset(14, 14) and small.Position == UDim2.new(0, 9, 0.5, 0), small.Size.X.Offset .. " " .. small.Position.X.Offset)
	-- UI scale 125 %: a 14 px icon would be 17.5 px on screen -> 16 px (16 / 1.25 = 12.8 in the menu)
	local scaled = Icons.Image("house", { Size = UDim2.fromOffset(14, 14) })
	rawset(scaled, "__uiScale", 1.25)
	scaled.Parent = holder
	Icons.Apply(scaled, "house")
	mock.advance(0.1)
	check("%125 olcekte 14 px ikon ekranda 16 px", math.abs(scaled.Size.X.Offset - 12.8) < 0.01, scaled.Size.X.Offset)
	holder:Destroy() crown:Destroy() anchor:Destroy()
	getcustomasset = oldAsset
	house:Destroy()
end)

test("İkon modülü: filtre, geç gelen resim, bağlantılar, iki ton, bozuk dosya, dönen ikon", function()
	local Icons, U = Lib.Icons, Lib.Util
	local function icon()
		local image = Instance.new("ImageLabel")
		image.Size = UDim2.fromOffset(16, 16)
		image.AbsoluteSize = Vector2.new(16, 16)
		image.Parent = W.gui
		return image
	end
	-- 1. a sheet icon, then an asset id one: the smooth filter comes back
	local a = icon()
	Icons.Apply(a, "house")
	local wasSharp = a.ResampleMode == Enum.ResamplerMode.Pixelated
	Icons.Apply(a, "anchor")
	check("sayfa ikonundan normale geçince filtre Default", wasSharp and a.ResampleMode == Enum.ResamplerMode.Default, tostring(a.ResampleMode))
	-- 2. two web images, the first one arriving last: the newer stays
	local pending = {}
	local real = U.cacheFiles
	U.cacheFiles = function(files, done) pending[#pending + 1] = { files = files, done = done } end
	local web = icon()
	Icons.Apply(web, "https://example.com/a.png")
	Icons.Apply(web, "https://example.com/b.png")
	U.cacheFiles = real
	pending[2].done({ [pending[2].files[1].path] = "asset-b" })
	pending[1].done({ [pending[1].files[1].path] = "asset-a" })
	check("geç gelen eski resim yenisini ezmiyor", web.Image == "asset-b", tostring(web.Image))
	Icons._urls["https://example.com/a.png"], Icons._urls["https://example.com/b.png"] = nil, nil
	-- 3. sheet icon -> unknown name -> sheet icon: still one size watch
	local c = icon()
	Icons.Apply(c, "house")
	local watches = c:GetPropertyChangedSignal("AbsoluteSize"):Count()
	Icons.Apply(c, "no-such-icon-anywhere")
	Icons.Apply(c, "house")
	check("bilinmeyen isimden sonra boyut bağlantısı çoğalmıyor", c:GetPropertyChangedSignal("AbsoluteSize"):Count() == watches,
		watches .. " → " .. c:GetPropertyChangedSignal("AbsoluteSize"):Count())
	-- 4. a two-tone icon put on again and again: one colour link
	Icons.Add("duotest", { Spritesheets = { ["1"] = 101 }, Icons = {
		pair = { Image = 1, ImageRectPosition = Vector2.new(0, 0), ImageRectSize = Vector2.new(16, 16), Parts = { "pair-tone" } },
		["pair-tone"] = { Image = 1, ImageRectPosition = Vector2.new(16, 0), ImageRectSize = Vector2.new(16, 16) },
	} })
	local d = icon()
	d.ImageColor3 = Color3.new(1, 1, 1) -- (the mock has no default for it)
	local before = d:GetPropertyChangedSignal("ImageColor3"):Count()
	for _ = 1, 4 do Icons.Apply(d, "duotest:pair") end
	check("iki tonlu ikon: renk bağlantısı birikmiyor", d:GetPropertyChangedSignal("ImageColor3"):Count() == before + 1,
		before .. " → " .. d:GetPropertyChangedSignal("ImageColor3"):Count())
	d.ImageColor3 = Color3.new(1, 0, 0)
	check("ikinci ton rengi izliyor", d.IconPart.ImageColor3 == Color3.new(1, 0, 0))
	Icons.Apply(d, "house")
	check("başka ikona geçince bağlantı kopuyor", d:GetPropertyChangedSignal("ImageColor3"):Count() == before)
	-- 5. a broken file already on disk is fetched again
	mock.files["QustahUI/test/broken.png"] = "not a png"
	local asked = false
	local oldRequest, oldAsset = request, getcustomasset
	getcustomasset = function(path) return "rbxasset://custom/" .. path end
	request = function() asked = true return { StatusCode = 200, Body = "\137PNG fine" } end
	http_request = request
	local got
	U.cacheFiles({ { path = "QustahUI/test/broken.png", url = "https://example.com/broken.png", check = function(body) return body:sub(2, 4) == "PNG" end } },
		function(ids) got = ids end)
	mock.advance(0.5)
	request, http_request, getcustomasset = oldRequest, oldRequest, oldAsset
	check("diskteki bozuk dosya yeniden indiriliyor", asked and got ~= nil and mock.files["QustahUI/test/broken.png"]:sub(2, 4) == "PNG")
	-- 6. a turning spinner uses the smooth filter
	local card = Page:Card({ Title = "Spin" })
	local button = card:Button({ Title = "Load" })
	button:SetLoading(true)
	mock.advance(0.2)
	local spinner = find(card.frame, function(x) return x.Name == "Spinner" end)
	check("dönen yükleme ikonu Default filtrede", spinner and spinner.ResampleMode == Enum.ResamplerMode.Default, spinner and tostring(spinner.ResampleMode))
	button:SetLoading(false)
	for _, x in ipairs({ a, web, c, d }) do x:Destroy() end
end)

test("Dock: sağ / alt / kenar çubuğu (Side)", function()
	local tab = W.Tabs[1]
	local width = W.width
	W:SetDockSide("Side")
	mock.advance(0.1)
	check("Side: dock pencerenin içinde", W.dock.Parent == W.main, tostring(W.dock.Parent))
	check("Side: pencere kenar çubuğu kadar genişledi", W.main.Size.X.Offset == width + 132, W.main.Size.X.Offset)
	check("Side: sayfalar kenar çubuğunun sağında", W.body.Position.X.Offset == 132 and W.body.Size.X.Offset == -132, tostring(W.body.Position))
	check("Side: sekme adı görünüyor", tab.nameLabel.Visible == true)
	check("Side: sekme satırı tam genişlik", tab.button.Size.X.Offset == 116, tab.button.Size.X.Offset)
	check("Side: tutamaç gizli", W.dockGrip.Visible == false)
	local plain = W:Tab({ Title = "Plain" })
	mock.advance(0.1)
	check("Side: ikonsuz sekmede harf yok, ad solda", plain.icon.Visible == false and plain.nameLabel.Position.X.Offset == 12, plain.nameLabel.Position.X.Offset)
	W:SetDockSide("Right")
	mock.advance(0.1)
	check("Right: ikonsuz sekmede harf geri geldi", plain.icon.Visible == true and plain.icon.Text == "P")
	plain:SetHidden(true)
	W:SetDockSide("Side")
	mock.advance(0.1)
	local card = W._profileCard
	check("Side: profil kartı altta, yuvarlak avatar gizli", card and card.Visible and card.AnchorPoint.Y == 1 and not W._profile.Visible and not W._profileLine.Visible)
	check("Side: kartta oyuncunun adı", card and card.Name and card:FindFirstChild("Name").Text == me.DisplayName, card and card:FindFirstChild("Name").Text)
	mock.advance(1.2)
	check("Side: oturum süresi yazıyor", card and card:FindFirstChild("Session").Text:match("^%d%d:%d%d:%d%d$") ~= nil, card and card:FindFirstChild("Session").Text)
	W:SetAnonymous(true)
	check("Side: anonimken \"xxx\", avatar boş", card:FindFirstChild("Name").Text == "xxx" and card:FindFirstChild("Avatar").Image == "")
	W:SetAnonymous(false)
	check("Side: anonim kapanınca ad geri", card:FindFirstChild("Name").Text == me.DisplayName)
	-- the glasses' tip sits right next to them, level with them (not up in the sidebar)
	local glasses = card:FindFirstChild("Anonymous")
	glasses.MouseEnter:Fire()
	local at = Lib.Util.screenPos(glasses)
	check("Side: gözlük ipucu gözlüğün yanında, aynı hizada", W.tip.Visible and W.tip.AnchorPoint.Y == 0.5
		and math.abs(W.tip.Position.Y.Offset - (at.Y + glasses.AbsoluteSize.Y / 2)) < 1
		and W.tipText.Text:find("click to hide", 1, true) ~= nil, tostring(W.tip.Position))
	glasses.MouseLeave:Fire()
	check("Side: gözlükten çıkınca ipucu kapanıyor", not W.tip.Visible)
	W:SetDockSide("Bottom")
	mock.advance(0.1)
	check("Bottom: dock dışarıda", W.dock.Parent == W.dockParent)
	check("Bottom: sekme adı gizli, yuvarlak buton", tab.nameLabel.Visible == false and tab.button.Size.X.Offset == 30)
	check("Bottom: profil kartı gizli, yuvarlak avatar görünüyor", not W._profileCard.Visible and W._profile.Visible)
	-- SidebarIcons = false: an icon tab shows only its name in the sidebar, its icon in the dock
	local iconTab = W:Tab({ Title = "Iconed", Icon = "swords" })
	W.sidebarIcons = false
	W:SetDockSide("Side")
	mock.advance(0.1)
	check("SidebarIcons false: kenar çubuğunda ikon yok, ad solda", iconTab.icon.Visible == false and iconTab.nameLabel.Position.X.Offset == 12, tostring(iconTab.icon.Visible))
	W:SetDockSide("Right")
	mock.advance(0.1)
	check("SidebarIcons false: dock'ta ikon görünüyor, ortada", iconTab.icon.Visible == true and iconTab.icon.Position == UDim2.fromScale(0.5, 0.5))
	W.sidebarIcons = true
	W:SetDockSide("Side")
	mock.advance(0.1)
	check("SidebarIcons (varsayılan): kenar çubuğunda ikon solda", iconTab.icon.Visible == true and iconTab.nameLabel.Position.X.Offset == 34)
	iconTab:SetHidden(true)
	W:SetDockSide("Right")
	mock.advance(0.1)
	check("Right: pencere eski genişlikte, sayfalar solda", W.main.Size.X.Offset == width and W.body.Position.X.Offset == 0)
	check("Right: tutamaç görünüyor", W.dockGrip.Visible == true)
end)

test("Yazı genişliği fontun kendi harf ölçüleriyle", function()
	local Fonts, Util = Lib.Fonts, Lib.Util
	Fonts.set("Ubuntu")
	mock.advance(0.5)
	local measured = Fonts.textWidth("Saved", 9, Enum.Font.GothamMedium)
	check("Ubuntu harfleri ölçüldü", measured ~= nil)
	-- drawn at 10 px (9 -> 10): S = 0.68, a v e d = 0.55 each, per px
	local want = (0.68 + 4 * 0.55) * 10
	check("Saved: gerçek font genişliği (büyük harf daha geniş)", measured and math.abs(measured - want) < 0.01, tostring(measured) .. " / " .. want)
	-- (rounded up, plus two pixels to spare: Roblox draws text on whole pixels, a little wider than the sum)
	check("Util.textWidth onu kullanıyor (+2 px pay)", Util.textWidth("Saved", 9, Enum.Font.GothamMedium) == math.ceil(measured or 0) + 2)
	check("boş yazı 0 genişlik", Util.textWidth("", 9, Enum.Font.GothamMedium) == 0)
	check("boşluk da sayılıyor", Fonts.textWidth("a a", 12, Enum.Font.Gotham) > Fonts.textWidth("aa", 12, Enum.Font.Gotham))
end)

test("Transparency bütün pencereye uygulanıyor (en fazla %25)", function()
	local Theme = Lib.Theme
	local card, stroke_
	for object, entry in pairs(Theme._bound()) do
		if object.Parent and entry.BackgroundColor3 == "card" and object.BackgroundTransparency == 0 and object:IsDescendantOf(W.main) then card = card or object end
		if object.Parent and object.ClassName == "UIStroke" and entry.Color == "edge" and object:IsDescendantOf(W.main) and object.Transparency == 0 then stroke_ = stroke_ or object end
	end
	check("kart ve çerçeve bulundu", card ~= nil and stroke_ ~= nil)
	W:SetBackgroundTransparency(0.25)
	check("pencere %25", math.abs(W.main.BackgroundTransparency - 0.25) < 0.001, W.main.BackgroundTransparency)
	-- (a card lies on the window's back: its fill fades further, so the game shows through it about as much)
	check("kart pencerenin üstünde daha da şeffaf (çift katman koyu durmasın)", card and math.abs(card.BackgroundTransparency - (1 - 0.75 ^ 6)) < 0.001, card and card.BackgroundTransparency)
	check("çerçeve de %25", stroke_ and math.abs(stroke_.Transparency - 0.25) < 0.001, stroke_ and stroke_.Transparency)
	W:SetBackgroundTransparency(0)
	check("0'da hepsi eski haline", card and card.BackgroundTransparency == 0 and W.main.BackgroundTransparency == 0 and stroke_.Transparency == 0)
	W:SetFlag("__ui_transparency", 60)
	mock.advance(0.1)
	check("slider en fazla 15", (W:GetFlag("__ui_transparency") or 0) == 15, tostring(W:GetFlag("__ui_transparency")))
	W:SetFlag("__ui_transparency", 0)
	mock.advance(0.1)
end)

test("Slider: iki adım arasındaki varsayılan", function()
	local got
	local s = Page:Card({ Title = "Between steps" }):Slider({ Title = "Between", Flag = "between_steps", Min = 0, Max = 15, Default = 2.5, Suffix = "%", Callback = function(v) got = v end })
	local box
	for _, d in ipairs(s.Row:GetDescendants()) do if d.Name == "Value" and d.ClassName == "TextBox" then box = d end end
	check("2.5 ile başlıyor, 2.5 yazıyor", s.Value == 2.5 and box.Text == "2.5 %", tostring(s.Value) .. " " .. box.Text)
	s:Set(3)
	check("oynatınca tam sayı", s.Value == 3 and got == 3)
	s:Set(2.5)
	check("bir daha 2.5 olmuyor", s.Value == 3 or s.Value == 2, s.Value)
	s:_load(2.5)
	check("sıfırlayınca varsayılan geri", s.Value == 2.5 and got == 2.5, s.Value)
	s:_load(4.5)
	check("başka ara değer yuvarlanıyor", s.Value % 1 == 0, s.Value)
end)

test("Yazı genişliği seçili fonta göre ölçülüyor", function()
	local Util = Lib.Util
	local base = Util.textWidth("Hello world", 12, Enum.Font.Gotham)
	check("eski Gotham oran kodu yok", Util._fontFactor == nil and Lib.Fonts.widthFactor == nil and Lib.Fonts.Width == nil and Lib.Fonts.measure == nil)
	local laid = 0
	local frame = Instance.new("Frame")
	frame.Parent = W.gui
	Util.onTextMetrics(frame, function() laid = laid + 1 end)
	W:SetFlag("__ui_font", "Michroma")
	mock.advance(0.2)
	local wide = Util.textWidth("Hello world", 12, Enum.Font.Gotham)
	-- (the mock's fonts all measure alike: what changes is Michroma's smaller drawn size, its wide-font fit)
	check("Michroma: kendi ölçüsüyle", math.abs(wide - base) > 1, base .. " -> " .. wide)
	check("font değişince düzen yenilendi", laid > 0, laid)
	-- each font picks its text size; one changed by hand stays until the next font
	W:SetFlag("__ui_font", "Jura")
	mock.advance(0.1)
	check("Jura seçince yazı boyutu Large", W.Lib.Flags.__ui_textsize == "Large", tostring(W.Lib.Flags.__ui_textsize))
	W:SetFlag("__ui_textsize", "Small")
	mock.advance(0.1)
	check("elle değiştirilen boyut kalıyor", W.Lib.Flags.__ui_textsize == "Small")
	W:SetFlag("__ui_font", "Josefin Sans")
	mock.advance(0.1)
	check("Josefin Sans seçince Small", W.Lib.Flags.__ui_textsize == "Small")
	-- a profile that loads a font keeps its own text size
	W.Config:Apply({ __ui_font = "Jura", __ui_textsize = "Normal" })
	W.Config:Apply({ __ui_textsize = "Normal", __ui_font = "Roboto" })
	mock.advance(0.1)
	check("profil yüklenirken boyut ezilmiyor", W.Lib.Flags.__ui_textsize == "Normal" and Lib.Fonts.current == "Roboto", tostring(W.Lib.Flags.__ui_textsize))
	W:SetFlag("__ui_font", "Ubuntu")
	W:SetFlag("__ui_textsize", "Normal")
	mock.advance(0.2)
	frame:Destroy()
end)

test("CreateWindow Defaults ve okunaklı profil dosyası", function()
	local D = Lib:CreateWindow({ Title = "DefTest", Folder = "QustahDefTest", Defaults = { d_on = true, d_mode = "B" } })
	local tab = D:Tab({ Title = "T", Icon = "home" })
	local card = tab:Page("P"):Card({ Title = "C" })
	local toggle = card:Toggle({ Title = "On", Flag = "d_on", Default = false })
	local seg = card:Segment({ Title = "Mode", Flag = "d_mode", Items = { "A", "B" }, Default = "A" })
	mock.advance(0.2)
	check("Defaults: toggle açık başladı", toggle.Value == true, tostring(toggle.Value))
	check("Defaults: segment B başladı", seg.Value == "B", tostring(seg.Value))
	check("Defaults: reset varsayılanı da bu", D.Config.Defaults.d_on == true and D.Config.Defaults.d_mode == "B")
	local text = Lib.Util.prettyJSON({ version = 1, flags = { b = 2, a = { "x", "y" } } })
	check("prettyJSON: sıralı ve girintili", text:find('"a": %["x", "y"%]') ~= nil and text:find("\n  \"flags\"") ~= nil and text:find('"a"') < text:find('"b"'), text)
	D:Destroy()
	-- profile files name settings in words; they load back into the same flags
	W:SetFlag("t_style", "Stripes")
	local saved = W.Config:Save("words")
	local file
	for path, body in pairs(mock.files) do if path:find("words.json", 1, true) then file = body end end
	check("profil kaydedildi", saved == true and file ~= nil)
	check("dosyada 't style' (alt çizgisiz)", file and file:find('"t style"', 1, true) ~= nil and not file:find('"t_style"', 1, true), file and file:sub(1, 200))
	W:SetFlag("t_style", "Smooth")
	W.Config:Load("words")
	check("yükleyince aynı flag", W.Flags.t_style == "Stripes", tostring(W.Flags.t_style))
	W:SetFlag("t_style", "Smooth")
	check("eski ad da okunuyor", W.Config.flagKey("t_style") == "t_style" and W.Config.flagKey("ui accent") == "__ui_accent")
	-- only what differs from the defaults is written; loading puts everything else back to its default
	W:SetFlag("t_style", "Smooth")
	W.Config:Save("plain")
	local plain
	for path, body in pairs(mock.files) do if path:find("plain.json", 1, true) then plain = body end end
	check("varsayılanda olan ayar dosyaya yazılmıyor", plain and not plain:find('"t style"', 1, true), plain and plain:sub(1, 200))
	W:SetFlag("t_style", "Stripes")
	W.Config:Load("plain")
	check("yazılmayan ayar yüklenince varsayılana dönüyor", W.Flags.t_style == "Smooth", tostring(W.Flags.t_style))
end)

test("Küçük yazılar okunaklı boyutta çiziliyor", function()
	local small = Instance.new("TextLabel")
	small.TextSize = 9
	small.Parent = W.gui
	local body = Instance.new("TextLabel")
	body.TextSize = 11
	body.Parent = W.gui
	mock.advance(0.2)
	check("9 px -> 10 px", small.TextSize == 10, small.TextSize)
	check("11 px -> 12 px", body.TextSize == 12, body.TextSize)
	check("genişlik hesabı çizilen boyutla (9 -> 10)", math.abs(Lib.Fonts.drawnScale(9) / Lib.Fonts.drawnScale(10) - (10 / 9) / (11 / 10)) < 0.01)
	small:Destroy() body:Destroy()
end)

test("lib hata kaydı boş", function()
	local errors = W:GetErrors()
	local text = {}
	for _, e in ipairs(errors) do text[#text + 1] = tostring(e.source) .. ": " .. tostring(e.message) end
	check("hata yok", #errors == 0, table.concat(text, " | "))
	local co = {}
	for _, e in ipairs(mock.errors) do co[#co + 1] = e:sub(1, 300) end
	check("thread hatası yok", #mock.errors == 0, table.concat(co, "\n"))
end)

test("menü tuşu: oyun tuşu işlemiş olsa da (Shift Lock) menüyü açıp kapatıyor", function()
	local UIS = game:GetService("UserInputService")
	local before = W.visible
	UIS.InputBegan:Fire({ KeyCode = Enum.KeyCode.RightShift, UserInputType = Enum.UserInputType.Keyboard }, true)
	mock.advance(0.5)
	check("processed RightShift → Toggle", W.visible ~= before, tostring(W.visible))
	UIS.InputBegan:Fire({ KeyCode = Enum.KeyCode.RightShift, UserInputType = Enum.UserInputType.Keyboard }, false)
	mock.advance(0.5)
	check("ikinci basış geri açıyor", W.visible == before, tostring(W.visible))
end)

test("Sayfa adları başlığın ortasında; kenar çubuğunda Settings sayfaları da başlıkta", function()
	local settings = W.settingsTab
	W:SetPageTabs("Header")
	W:SetDockSide("Side")
	W:SelectTab(settings)
	mock.advance(0.3)
	check("Side: başlıkta Dashboard / Settings düğmesi yok", W.headerTabs.Visible == false)
	check("Side: Settings sayfaları başlıkta", W.pagesInHeader == true and W.stripHolder.Parent == W.main)
	check("ortaya hizalı (AnchorPoint 0.5)", W.stripHolder.AnchorPoint.X == 0.5, tostring(W.stripHolder.AnchorPoint.X))
	W:SetDockSide("Right")
	mock.advance(0.3)
	check("Right: Settings sayfaları yine satırda", W.pagesInHeader == false)
	W:SelectTab(W.Tabs[1])
	mock.advance(0.1)
end)

test("PageTabs Sidebar: sayfalar açık sekmenin altında, dallarla", function()
	local multi = W:Tab({ Title = "Multi" })
	local one = multi:Page("One")
	local two = multi:Page("Two")
	W:SetDockSide("Side")
	W:SetPageTabs("Sidebar")
	W:SelectTab(multi)
	mock.advance(0.3)
	local a, b = one._side, two._side
	check("Sidebar: sayfa satırları var ve görünüyor", a and b and a.button.Visible and b.button.Visible)
	check("Sidebar: üstteki şerit gizli, sayfalar en üstten", multi.strip.Visible == false and W.pages.Position.Y.Offset == 6,
		tostring(W.pages.Position.Y.Offset))
	check("Sidebar: satırlar sekmenin altında", a and a.button.Position.Y.Offset == multi.y + 34, a and tostring(a.button.Position.Y.Offset))
	check("Sidebar: çizgi + her sayfaya kol", multi._trunk and multi._trunk.Visible and a.arm.Visible and b.arm.Visible)
	check("Sidebar: açık sayfa kutulu, diğeri değil", a.button.BackgroundTransparency == 0 and b.button.BackgroundTransparency == 1)
	local below
	for i, t in ipairs(W.Tabs) do if t == multi then below = W.Tabs[i + 1] end end
	check("Sidebar: alttaki sekme aşağı kaydı", below == nil or below.Hidden or below.y >= multi.y + 34 + 2 * 28,
		below and tostring(below.y))
	b.button.Activated:Fire({})
	mock.advance(0.2)
	check("Sidebar: tıklanan sayfa açılıyor", multi.current == two and b.button.BackgroundTransparency == 0
		and a.button.BackgroundTransparency == 1)
	W:SelectTab(W.Tabs[1])
	mock.advance(0.2)
	check("Sidebar: başka sekme açılınca katlanıyor", not a.button.Visible and not multi._trunk.Visible)
	W:SelectTab(multi)
	W:SetPageTabs("Header")
	mock.advance(0.2)
	check("Header'a dönünce sidebar satırları gidiyor", not a.button.Visible and W.pagesInSidebar == false)
	W:SetPageTabs("Sidebar")
	W:SetDockSide("Right")
	mock.advance(0.2)
	check("Dock sağdayken Sidebar başlık gibi çalışıyor", W.pagesInSidebar == false and not a.button.Visible)
	W:SetPageTabs("Header")
	W:SelectTab(W.Tabs[1])
	multi:SetHidden(true)
	mock.advance(0.1)
end)

test("SetActive: kenar çubuğunda nokta satırın sağ ucunda, dock'ta butonun köşesinde", function()
	local tab = W.Tabs[1]
	W:SetDockSide("Side")
	tab:SetActive(true)
	mock.advance(0.2)
	local dot = tab._activeDot
	check("Side: nokta sağ uçta, ortalı", dot and dot.Visible and dot.AnchorPoint.Y == 0.5 and dot.Position.X.Offset == -12)
	W:SetDockSide("Right")
	mock.advance(0.2)
	check("Right: nokta köşede", dot.AnchorPoint.Y == 1 and dot.Position.X.Offset == -1)
	tab:SetActive(false)
	check("SetActive(false) gizliyor", dot.Visible == false)
end)

test("Animasyonlar: kayan pill, tik çizimi, ripple, gradient kenar; Settings'ten kapanıyor", function()
	local card = Page:Card({ Title = "Motion" })
	local seg = card:Segment({ Title = "Method", Items = { "Resize", "Proxy" }, Style = "Pills" })
	local slide
	for _, d in ipairs(card.frame:GetDescendants()) do if d.Name == "Slide" then slide = d end end
	check("Pills: tek bir kayan pill var", slide ~= nil)
	seg:Set("Proxy")
	mock.advance(0.5)
	check("pill Proxy'nin yerine kaydı", slide and slide.Position.X.Scale == 0.5, slide and tostring(slide.Position.X.Scale))
	local box = card:Toggle({ Title = "Box", Style = "Check" })
	box:Set(true)
	mock.advance(0.5)
	local tickFrame
	for _, d in ipairs(card.frame:GetDescendants()) do if d.Name == "Tick" then tickFrame = d end end
	local full = true
	for _, part in ipairs(tickFrame:GetChildren()) do if part:IsA("Frame") and part.Size.X.Offset < 4 then full = false end end
	check("tik çizildi (iki çizgi tam boy)", tickFrame.Visible and full)
	check("gradient kenar varsayılan açık", W.edgeGradient == true and W.mainStroke:FindFirstChild("EdgeGradient") ~= nil)
	W:SetEdgeGradient(false)
	check("gradient kenar kapanıyor", W.mainStroke:FindFirstChild("EdgeGradient") == nil)
	W:SetEdgeGradient(true)
	check("Settings: Animations ve Gradient border var", W.flags.__ui_motion ~= nil and W.flags.__ui_edge_gradient ~= nil)
	W.flags.__ui_motion:Set(false)
	seg:Set("Resize")
	check("animasyon kapalı: pill anında yerinde", slide.Position.X.Scale == 0, tostring(slide.Position.X.Scale))
	W.flags.__ui_motion:Set(true)
end)

test("İndirme: ilk adres koparsa sıradaki adresten iner (jsDelivr → raw)", function()
	local Util = Lib.Util
	local saved = { writefile, isfile, getcustomasset, makefolder, isfolder, request, http_request }
	local written, tried = {}, {}
	request, http_request = nil, nil -- (HttpGet: what the mock routes answer)
	writefile = function(path, data) written[path] = data end
	isfile = function(path) return written[path] ~= nil end
	isfolder = function() return true end
	makefolder = function() end
	getcustomasset = function(path) return "rbxasset://custom/" .. path end
	mock.httpRoutes["https://first.test/"] = function(url) tried[#tried + 1] = url error("Curl error: Recv failure: Connection was reset") end
	mock.httpRoutes["https://second.test/"] = function(url) tried[#tried + 1] = url return "\137PNG fake" end
	local ids, failed
	Util.cacheFiles({ { path = "QustahUI/test/sheet.png", urls = { "https://first.test/sheet.png", "https://second.test/sheet.png" },
		check = function(body) return body:sub(2, 4) == "PNG" end } }, function(got) ids = got end, function(reason) failed = reason end)
	mock.advance(1)
	check("iki adres sırayla denendi", #tried == 2 and tried[1]:find("first", 1, true) and tried[2]:find("second", 1, true), table.concat(tried, ", "))
	check("ikinci adresten indi ve yazıldı", ids and ids["QustahUI/test/sheet.png"] ~= nil and failed == nil, tostring(failed))
	check("icon sheet önce jsDelivr'den", type(Lib.Icons.SheetSource) == "table" and Lib.Icons.SheetSource[1]:find("cdn.jsdelivr.net", 1, true) ~= nil
		and Lib.Icons.SheetSource[2]:find("raw.githubusercontent.com", 1, true) ~= nil)
	mock.httpRoutes["https://first.test/"], mock.httpRoutes["https://second.test/"] = nil, nil
	writefile, isfile, getcustomasset, makefolder, isfolder, request, http_request = table.unpack(saved, 1, 7)
end)

test("ColorPicker: HEX kutusu r, g, b alıyor; OnOpen; RainbowButton = false; Action", function()
	local card = Page:Card({ Title = "Pick" })
	local opened, acted = {}, nil
	local picker = card:ColorPicker({ Title = "Tint", Default = Color3.new(1, 1, 1), RainbowButton = false,
		OnOpen = function(open) opened[#opened + 1] = open end, Action = { Title = "Apply", Callback = function(c) acted = c end } })
	local hex, rainbowButton, done
	for _, d in ipairs(card.body:GetDescendants()) do
		if d.Name == "Hex" then hex = d elseif d.Name == "Rainbow" then rainbowButton = d elseif d.Name == "Done" then done = d end
	end
	check("Rainbow butonu yok", rainbowButton == nil)
	check("Done yerine Action başlığı", done and done.Text == "Apply", done and done.Text)
	hex.Text = "1, 0, 0" hex.FocusLost:Fire(true)
	check("r, g, b (0-1)", math.abs(picker.Value.R - 1) < 0.01 and picker.Value.G < 0.01, tostring(picker.Value))
	hex.Text = "0,0,255" hex.FocusLost:Fire(true)
	check("r, g, b (0-255)", math.abs(picker.Value.B - 1) < 0.01 and picker.Value.R < 0.01, tostring(picker.Value))
	picker:SetOpen(true)
	picker:SetOpen(false)
	check("OnOpen açılış ve kapanışta", opened[1] == true and opened[2] == false, tostring(opened[1]) .. "/" .. tostring(opened[2]))
	picker:ShowAction(true)
	done.Activated:Fire()
	check("panel Apply Action'ı çalıştırıyor", acted ~= nil)
end)

test("Page:SetHidden: sayfa sekmeden çıkıyor, geri gelince yerine dönüyor", function()
	local tab = W:Tab({ Title = "Pages", Icon = "home" })
	local a, b, c = tab:Page("A"), tab:Page("B"), tab:Page("C")
	tab:Select()
	b:Select()
	b:SetHidden(true)
	local names = {}
	for _, p in ipairs(tab.Pages) do names[#names + 1] = p.Name end
	check("gizli sayfa listede yok", table.concat(names, ",") == "A,C", table.concat(names, ","))
	check("butonu ve içeriği görünmüyor", b.button.Visible == false and b.frame.Visible == false)
	check("açık sayfa ilk görünene geçti", tab.current == a and a.frame.Visible == true)
	local d = tab:Page("D")
	b:SetHidden(false)
	names = {}
	for _, p in ipairs(tab.Pages) do names[#names + 1] = p.Name end
	check("geri gelince eski yerinde", table.concat(names, ",") == "A,B,C,D", table.concat(names, ","))
	check("butonu yine görünüyor", b.button.Visible == true)
	Tab:Select()
end)

test("Slider: değere tıklayıp yazma - sadece sayı, seçili; yazınca uygulanıyor", function()
	local card = Page:Card({ Title = "Type" })
	local slider = card:Slider({ Title = "Size", Min = 2, Max = 50, Default = 5, Suffix = "st" })
	local box
	for _, d in ipairs(card.frame:GetDescendants()) do if d.Name == "Value" and d.ClassName == "TextBox" then box = d end end
	check("değer kutusu son ekli gösteriyor", box and box.Text == "5 st", box and box.Text)
	box.Focused:Fire()
	check("odaklanınca sadece sayı, tamamı seçili", box.Text == "5" and box.SelectionStart == 1 and box.CursorPosition == 2, box.Text)
	box.Text = "120"
	box.FocusLost:Fire(true)
	check("yazılan değer uygulandı (en fazla 50)", slider.Value == 50 and box.Text == "50 st", tostring(slider.Value) .. " / " .. box.Text)
	slider:Lock("test")
	box.Focused:Fire()
	check("kilitliyken yazılamıyor", box.Text == "50 st", box.Text)
end)

test("Köşeler, kart stili ve ikon kutuları (Settings › Window)", function()
	local card = Page:Card({ Title = "Styled", Icon = "settings" })
	local corner = card.frame:FindFirstChildOfClass("UICorner")
	local own = corner.CornerRadius.Offset
	W.flags.__ui_corners:Set("Sharp")
	check("Sharp: en fazla 3 px", corner.CornerRadius.Offset == math.min(own, 3), corner.CornerRadius.Offset)
	W.flags.__ui_corners:Set("Round")
	check("Round: daha yuvarlak", corner.CornerRadius.Offset > own and corner.CornerRadius.Offset <= 16, corner.CornerRadius.Offset)
	W.flags.__ui_corners:Set("Normal")
	check("Normal: kendi yarıçapı", corner.CornerRadius.Offset == own, corner.CornerRadius.Offset)
	W.flags.__ui_cards:Set("Outlined")
	check("Outlined: dolgu yok, kenar duruyor", card.frame.BackgroundTransparency == 1 and card.frame:FindFirstChildOfClass("UIStroke").Transparency < 1)
	W:SetBackgroundTransparency(0.2)
	check("Outlined: pencere şeffaflığı dolguyu geri getirmiyor", card.frame.BackgroundTransparency == 1, card.frame.BackgroundTransparency)
	W:SetBackgroundTransparency(0)
	W.flags.__ui_cards:Set("Normal")
	check("Normal: dolgu geri geldi", card.frame.BackgroundTransparency == 0, card.frame.BackgroundTransparency)
	local later = Page:Card({ Title = "Later", Icon = "box" })
	W.flags.__ui_iconboxes:Set(true)
	local box = card.frame:FindFirstChild("IconBox", true)
	check("ikon kutusu var ve başlık kaydı", box and box.Visible and card.titleLabel.Position.X.Offset == 24)
	local fresh = Page:Card({ Title = "Fresh", Icon = "box" })
	check("sonradan açılan kart da kutulu", fresh.frame:FindFirstChild("IconBox", true) ~= nil)
	W.flags.__ui_iconboxes:Set(false)
	check("kapatınca kutu gizli, başlık geri", not box.Visible and card.titleLabel.Position.X.Offset == 18)
end)

test("Doku: Dots / Lines / Grid kartların arkasında, dosyası bir kere yazılıyor", function()
	local saved = { writefile, isfile, getcustomasset, makefolder, isfolder }
	local written = {}
	writefile = function(path, data) written[path] = data end
	isfile = function(path) return written[path] ~= nil end
	isfolder = function() return true end
	makefolder = function() end
	getcustomasset = function(path) return "rbxasset://custom/" .. path end
	local function layers()
		local list = {}
		for _, child in ipairs(W.body:GetChildren()) do if child.Name == "Texture" then list[#list + 1] = child end end
		return list
	end
	check("Dots: bir katman, döşenmiş", W:SetTexture("Dots") and #layers() == 1 and layers()[1].ScaleType == Enum.ScaleType.Tile)
	check("dosya yazıldı (PNG)", written["QustahUI/textures/dots-v1.png"] and written["QustahUI/textures/dots-v1.png"]:sub(2, 4) == "PNG")
	check("Grid: sadece ızgara (kararma yok)", W:SetTexture("Grid") and #layers() == 1)
	check("kartların arkasında (ZIndex 0)", layers()[1].ZIndex == 0)
	check("üst barın çizgisinin hemen altından başlıyor (body'de)", layers()[1].Parent == W.body and layers()[1].Position.Y.Offset == 0)
	local all, broken = 0, {}
	for _, name in ipairs({ "Checker", "Zigzag", "Topo", "Dunes", "Marble", "Ripples" }) do
		all = all + 1
		local ok = W:SetTexture(name) and #layers() == 1
		local file = written["QustahUI/textures/" .. name:lower() .. "-v1.png"]
		if not ok or not file or file:sub(2, 4) ~= "PNG" then broken[#broken + 1] = name end
	end
	check("Checker, Zigzag, Topo, Dunes, Marble, Ripples: birer katman, dosyası PNG", #broken == 0, table.concat(broken, ","))
	-- the newer tiles: every one has a style and a PNG
	local missing = {}
	for _, name in ipairs({ "Seigaiha", "Petals" }) do
		if not (W:SetTexture(name) and #layers() == 1 and W.texture == name) then missing[#missing + 1] = name end
	end
	check("Seigaiha, Petals: tek katman, gösteriliyor", #missing == 0, table.concat(missing, ","))
	W:SetTexture("Topo")
	check("Topo büyük karede döşeniyor (160)", layers()[1].TileSize.X.Offset == 160)
	W:SetTexture("Zigzag")
	check("kare olmayan desen kendi boyunda döşeniyor (Zigzag 12 x 8)", layers()[1].TileSize.X.Offset == 12 and layers()[1].TileSize.Y.Offset == 8)
	W:SetTexture("None")
	check("None: doku yok", #layers() == 0 and W.texture == "None")
	W:SetBackdrop(true, "3D render is off")
	local bd = W._backdrop
	local fill = bd and bd:FindFirstChild("Backdrop")
	local tex = fill and fill:FindFirstChild("Texture")
	check("backdrop: ayrı ScreenGui, menünün bir altında", bd and bd.DisplayOrder == W.gui.DisplayOrder - 1)
	check("backdrop: tam ekran, doku yokken Topo", fill and fill.Size == UDim2.fromScale(1, 1) and tex and tex.TileSize.X.Offset == 160)
	check("backdrop: yazı ortada", fill and fill:FindFirstChild("Caption") and fill.Caption.Text == "3D render is off")
	W:SetBackdrop(false)
	check("backdrop kapanınca gitti", W._backdrop == nil and bd.Parent == nil)
	writefile, isfile, getcustomasset, makefolder, isfolder = table.unpack(saved, 1, 5)
end)

test("Key memory: Default'tayken tuşlar keys.json'a, profil yüklüyken dokunmuyor", function()
	local card = Page:Card({ Title = "Keys test" })
	local bind = card:Keybind({ Title = "Panic", Flag = "km_bind" })
	local tog = card:Toggle({ Title = "Fly", Flag = "km_tog", Default = false, Bind = true })
	local savedActive, savedFlags = W.Config.Active, W.Config.ActiveFlags
	W.Config:_setActive(nil, nil)
	W.Config._keysReady = true
	local file = "QustahLibTest/keys.json"
	mock.files[file] = nil
	bind:Set(Enum.KeyCode.J)
	tog:SetBind(Enum.KeyCode.F)
	mock.advance(0.1)
	local data = mock.files[file] and mock.json.decode(mock.files[file])
	check("keys.json yazıldı (J ve F)", data and data["km bind"] == "J" and data["km tog"] == "F", tostring(mock.files[file]))
	-- a fresh start: keys.json brings them back
	bind:Set(nil) tog:SetBind(nil)
	mock.advance(0.1)
	mock.files[file] = mock.json.encode({ ["km bind"] = "J", ["km tog"] = "F" })
	W.Config:LoadKeys()
	check("LoadKeys geri getirdi", bind.Value == Enum.KeyCode.J and tog.BindKey == Enum.KeyCode.F)
	-- with a profile loaded, a key change stays with that profile
	W.Config:_setActive("PvPkeys", {})
	bind:Set(Enum.KeyCode.K)
	mock.advance(0.1)
	data = mock.json.decode(mock.files[file])
	check("profil yüklüyken keys.json değişmedi", data["km bind"] == "J")
	W.Config:_setActive(savedActive, savedFlags)
	pcall(function() card.frame:Destroy() end)
end)

test("Kilitli satır: sebep düz bir kutuda, kontrolün yazısı arkadan görünmüyor", function()
	local card = Page:Card({ Title = "Locked" })
	local dropdown = card:Dropdown({ Title = "Texture", Items = { "None", "Dots" }, Default = "None" })
	dropdown:Lock("Needs getcustomasset")
	local pill = card.frame:FindFirstChild("Reason", true)
	check("sebep kutusu görünür ve dolu", pill and pill.Visible and pill.BackgroundTransparency == 0)
	check("kontrol sütununu kaplıyor (sağdaki %45)", pill and pill.Size.X.Scale == 0.45)
end)

test("Açıklamalar üstüne gelince: satırda açıklama yok, başlığın yanında ? var", function()
	W.descTips = true
	local card = Page:Card({ Title = "Tips" })
	local toggle = card:Toggle({ Title = "Visible only", Desc = "On screen and not behind a wall" })
	local row = toggle.Row or card.frame:FindFirstChild("Visible only")
	check("açıklama satırı yok", row and row:FindFirstChild("Desc") == nil)
	local mark = row and row:FindFirstChild("Help")
	check("başlığın yanında ?", mark and mark.Text == "?" and mark.Position.X.Offset > 0, mark and tostring(mark.Position.X.Offset))
	check("satırın üstünde değilken ? gizli", mark.TextTransparency == 1 and mark.BackgroundTransparency == 1)
	row.MouseEnter:Fire()
	mock.advance(0.3)
	check("satırın üstüne gelince ? beliriyor", mark.TextTransparency == 0 and math.abs(mark.BackgroundTransparency - 0.8) < 0.01, mark.BackgroundTransparency)
	check("baloncuk daha açılmadı", not W.tip.Visible)
	local hit = row:FindFirstChild("HelpHit")
	check("başlık yazısının alanı ?'e kadar", hit and hit.ClassName == "Frame" and hit.Size.X.Offset == mark.Position.X.Offset - hit.Position.X.Offset, hit and tostring(hit.Size))
	hit.MouseEnter:Fire()
	mock.advance(1 / 30)
	check("başlığın üstüne gelince de baloncuk açılıyor", W.tip.Visible and W.tipText.Text == "On screen and not behind a wall")
	hit.MouseLeave:Fire()
	mark.MouseEnter:Fire()
	mock.advance(1 / 30)
	check("başlıktan ?'e geçince baloncuk açık kalıyor", W.tip.Visible)
	check("üstüne gelince açıklama baloncukta", W.tip.Visible and W.tipText.Text == "On screen and not behind a wall")
	check("baloncuk kendi ?'inin yanında, aynı hizada", W.tip.AnchorPoint.Y == 0.5
		and math.abs(W.tip.Position.Y.Offset - (Lib.Util.screenPos(mark).Y + mark.AbsoluteSize.Y / 2)) < 1, tostring(W.tip.Position))
	mock.advance(0.3)
	check("üstüne gelinen ? accent ile doluyor", mark.BackgroundTransparency < 0.1, mark.BackgroundTransparency)
	mark.MouseLeave:Fire()
	row.MouseLeave:Fire()
	mock.advance(0.3)
	check("satırdan çıkınca baloncuk kapanıyor, ? gizleniyor", not W.tip.Visible and mark.TextTransparency == 1)
	W:_tip("Only players who are on your screen and not hidden behind a wall or another object get a hitbox. Checked every 0.3 seconds.", mark)
	check("uzun açıklama 220 px'te alt satıra geçiyor", W.tip.Size.X.Offset == 220 and W.tipText.TextWrapped == true)
	W:_tip("Short one", mark)
	check("kısa açıklama tek satır", W.tipText.TextWrapped == false and W.tip.AutomaticSize == Enum.AutomaticSize.X)
	W:_hideTip()
	local notice = card:Notice({ Kind = "info", Title = "No game live", Desc = "Switch a game on below" })
	local noticeHelp = false
	for _, d in ipairs(card.frame:GetDescendants()) do if d.Name == "Help" and d:IsDescendantOf(card.frame) and d.Text == "?" and d.Parent.Name ~= "Visible only" then noticeHelp = true end end
	check("notice açıklamasını koruyor (? olmuyor)", not noticeHelp)
	W.descTips = false
	local plain = card:Toggle({ Title = "Plain", Desc = "Shown under the title" })
	check("kapalıyken açıklama satırın altında", card.frame:FindFirstChild("Plain"):FindFirstChild("Desc") ~= nil)
end)

test("Kullanılan tuş seçilemiyor, bildirim veriliyor", function()
	local notes = {}
	local notify = W.Notify
	W.Notify = function(self, cfg) notes[#notes + 1] = cfg return notify(self, cfg) end
	local card = Page:Card({ Title = "Keys" })
	local hitbox = card:Toggle({ Title = "Enabled", Flag = "kr_enabled", Bind = Enum.KeyCode.KeypadFive })
	local other = card:Keybind({ Title = "Other", Flag = "kr_other", Default = Enum.KeyCode.G })
	mock.advance(0.1)
	other.Row:FindFirstChild("Key", true).Activated:Fire()
	W._capture(Enum.KeyCode.KeypadFive)
	mock.advance(0.1)
	check("başka bir ayarın tuşu seçilemiyor (eski tuş kalıyor)", other.Value == Enum.KeyCode.G, tostring(other.Value))
	local last = notes[#notes]
	check("bildirim: kimin kullandığı yazıyor", last and last.Title == "Key in use" and tostring(last.Content):find("Enabled") ~= nil, last and last.Content)
	local menu = W.flags.__ui_menu_key
	local menuBefore = W.key
	if menu then
		menu.Row:FindFirstChild("Key", true).Activated:Fire()
		W._capture(Enum.KeyCode.KeypadFive)
		mock.advance(0.1)
		check("menü tuşu da kullanılan tuşa alınamıyor", W.key == menuBefore and menu.Value == menuBefore, tostring(W.key))
	end
	other.Row:FindFirstChild("Key", true).Activated:Fire()
	W._capture(Enum.KeyCode.H)
	mock.advance(0.1)
	check("boş tuş seçilebiliyor", other.Value == Enum.KeyCode.H)
	local count = #notes
	other.Row:FindFirstChild("Key", true).Activated:Fire()
	W._capture(menuBefore)
	mock.advance(0.1)
	check("menü tuşu başka ayara verilemiyor, bildirim var", other.Value == Enum.KeyCode.H and #notes > count and tostring(notes[#notes].Content):find("Menu") ~= nil)
	W.Notify = notify
	hitbox:SetBind(nil)
	other:Set(nil)
end)

test("PlayerList OnClick: true dönerse seçim yapılmıyor", function()
	local other = mock.player("Clicky", Vector3.new(0, 5, 0))
	local card = Page:Card({ Title = "Click" })
	local clicked, handle = nil, true
	local list = card:PlayerList({ Title = "P", Multi = true, OnClick = function(p) clicked = p return handle end })
	mock.advance(0.1)
	local row = find(card.frame, function(d) return d:IsA("TextButton") and d.Name == "Clicky" end)
	row.Activated:Fire()
	check("OnClick oyuncuyla çağrıldı, seçilmedi", clicked == other and #list.Value == 0)
	handle = false
	row.Activated:Fire()
	check("false: normal seçim", #list.Value == 1)
	mock.removePlayer(other)
end)

test("Slider Labels: bir değerin yerine yazı", function()
	local card = Page:Card({ Title = "Labels" })
	local slider = card:Slider({ Title = "Range", Min = 25, Max = 1000, Default = 500, Suffix = "st", Labels = { [1000] = "No limit" } })
	local box = find(card.frame, function(d) return d.Name == "Value" and d:IsA("TextBox") end)
	check("normal değer sayı", box.Text == "500 st", box.Text)
	slider:Set(1000)
	check("1000 → No limit", box.Text == "No limit" and slider.Value == 1000, box.Text)
	slider:Set(999.6)
	check("yuvarlanınca da", box.Text == "No limit", box.Text)
end)

test("Tab noktası: üstüne gelince ne demek olduğu", function()
	local T = W:Tab({ Title = "Dotted", Icon = "home" })
	T:Page("P")
	mock.advance(0.1)
	T:SetActive(true, "warning", "On · no one in range")
	T.button.MouseEnter:Fire()
	check("tip görünüyor", W.tip.Visible and W.tipText.Text:find("On · no one in range", 1, true) ~= nil, W.tipText.Text)
	T:SetActive(true, "live", "On · 2 in range")
	check("üzerindeyken değişince tip de değişiyor", W.tipText.Text:find("2 in range", 1, true) ~= nil, W.tipText.Text)
	T.button.MouseLeave:Fire()
	T:SetActive(false)
	check("nokta sönünce tip de gidiyor", T.ActiveTip == nil)
	T:SetHidden(true)
end)

test("Her tuşun kısa adı var (en fazla 8 harf)", function()
	local U = Lib.Util
	local want = { One = "1", KeypadMultiply = "NUM *", KeypadEnter = "NUM ENT", RightBracket = "]", BackSlash = "\\",
		PageDown = "PG DN", LeftSuper = "WIN", ButtonX = "X", ButtonSelect = "SELECT", DPadRight = "D-RIGHT", F12 = "F12", KeypadFive = "NUM 5" }
	for name, label in pairs(want) do
		check("keyName " .. name, U.keyName(Enum.KeyCode[name]) == label, U.keyName(Enum.KeyCode[name]))
	end
	local longest, which = 0, ""
	-- (the mock has no item list: Roblox's keyboard and gamepad KeyCodes by name)
	local all = { "Backspace", "Tab", "Clear", "Return", "Pause", "Escape", "Space", "QuotedDouble", "Hash", "Dollar", "Percent",
		"Ampersand", "Quote", "LeftParenthesis", "RightParenthesis", "Asterisk", "Plus", "Comma", "Minus", "Period", "Slash",
		"Zero", "One", "Two", "Three", "Four", "Five", "Six", "Seven", "Eight", "Nine", "Colon", "Semicolon", "LessThan", "Equals",
		"GreaterThan", "Question", "At", "LeftBracket", "BackSlash", "RightBracket", "Caret", "Underscore", "Backquote",
		"LeftCurly", "Pipe", "RightCurly", "Tilde", "Delete", "KeypadZero", "KeypadNine", "KeypadPeriod", "KeypadDivide",
		"KeypadMultiply", "KeypadMinus", "KeypadPlus", "KeypadEnter", "KeypadEquals", "Up", "Down", "Right", "Left", "Insert",
		"Home", "End", "PageUp", "PageDown", "LeftShift", "RightShift", "LeftMeta", "RightMeta", "LeftAlt", "RightAlt",
		"LeftControl", "RightControl", "CapsLock", "NumLock", "ScrollLock", "LeftSuper", "RightSuper", "Mode", "Compose", "Help",
		"Print", "SysReq", "Break", "Menu", "Power", "Euro", "Undo", "F1", "F15", "ButtonX", "ButtonY", "ButtonA", "ButtonB",
		"ButtonR1", "ButtonL1", "ButtonR2", "ButtonL2", "ButtonR3", "ButtonL3", "ButtonStart", "ButtonSelect", "DPadLeft",
		"DPadRight", "DPadUp", "DPadDown" }
	for _, name in ipairs(all) do
		local text = U.keyName(name)
		if #text > longest then longest, which = #text, name .. " → " .. text end
	end
	check("en uzun etiket 8 harfi geçmiyor", longest <= 8, which)
end)

test("Toggle tuş etiketi kesilmiyor, başlık ona yer açıyor", function()
	local card = Page:Card({ Title = "Bind room" })
	local toggle = card:Toggle({ Title = string.rep("Long title ", 6), Bind = Enum.KeyCode.KeypadEnter })
	local tag = toggle.Row:FindFirstChild("Bind")
	local title = toggle.Row:FindFirstChild("Title")
	check("yazı kesilmez", tag.TextTruncate == Enum.TextTruncate.None)
	local short = -title.Size.X.Offset
	toggle:SetBind(Enum.KeyCode.F)
	check("uzun tuşta başlık daha çok yer bırakıyor", short > -title.Size.X.Offset, short .. " / " .. -title.Size.X.Offset)
	toggle:SetBind(nil)
end)

test("Toggle tuş etiketi baştan tam boy (yazı kesilmiyor)", function()
	local card = Page:Card({ Title = "Bind tag" })
	local toggle = card:Toggle({ Title = "Tag", Bind = Enum.KeyCode.KeypadFive })
	local tag = toggle.Row:FindFirstChild("Bind")
	local need = Lib.Util.textWidth("NUM 5", 9, Enum.Font.GothamMedium) + 10
	check("ilk açılışta yazı sığıyor", tag.Text == "NUM 5" and tag.Size.X.Offset >= need, tag.Size.X.Offset .. " / " .. need)
	toggle:SetBind(Enum.KeyCode.F)
	check("kısa tuşta daralıyor", tag.Size.X.Offset < need)
	toggle:SetBind(nil)
end)

test("Açık liste, butonu kayınca kapanıyor (sayfa kaydırma, satırlar oynayınca)", function()
	local card = Page:Card({ Title = "Popup move" })
	card:Dropdown({ Title = "Pick", Options = { "A", "B", "C" } })
	mock.advance(0.1)
	local select = card.frame:FindFirstChild("Select", true)
	select.Activated:Fire()
	check("liste açıldı", W.gui:FindFirstChild("DropdownList") ~= nil and W._popup ~= nil)
	select.AbsolutePosition = select.AbsolutePosition + Vector2.new(0, 0.5)
	check("yarım piksel oynama kapatmıyor", W.gui:FindFirstChild("DropdownList") ~= nil)
	select.AbsolutePosition = select.AbsolutePosition + Vector2.new(0, -40)
	check("buton kayınca liste kapandı", W.gui:FindFirstChild("DropdownList") == nil and W._popup == nil)
	select.Activated:Fire()
	W:_closePopup()
	select.AbsolutePosition = select.AbsolutePosition + Vector2.new(0, 40)
	check("kapalıyken izleme kalmıyor", W._popup == nil)
end)

test("Segment seçeneklerinde dalga yok; köşesiz buton dalgası üstündekinin köşesini alıyor", function()
	local card = Page:Card({ Title = "Seg ripple" })
	for _, style in ipairs({ "Track", "Tab", "Pills" }) do
		card:Segment({ Title = style, Items = { "Shown", "On hover" }, Default = "Shown", Style = style })
	end
	mock.advance(0.6)
	local before = 0
	for _, d in ipairs(W.gui:GetChildren()) do if d.Name == "Ripple" then before = before + 1 end end
	for _, d in ipairs(card.frame:GetDescendants()) do if d:IsA("TextButton") and d.Name == "On hover" then d.Activated:Fire() end end
	local after = 0
	for _, d in ipairs(W.gui:GetChildren()) do if d.Name == "Ripple" then after = after + 1 end end
	check("segmentte dalga çıkmıyor", after == before, before .. " → " .. after)
	-- the corner fallback (a strip tab, say): a button with no corner in a rounded frame
	local strip = Instance.new("Frame")
	strip.Size = UDim2.fromOffset(120, 24)
	strip.Parent = card.frame
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = strip
	local plain = Instance.new("TextButton")
	plain.Size = UDim2.fromOffset(60, 24)
	plain.Parent = strip
	Lib.Util.ripple(plain)
	local layer
	for _, d in ipairs(W.gui:GetChildren()) do if d.Name == "Ripple" then layer = d end end
	local round = layer and layer:FindFirstChildOfClass("UICorner")
	check("köşesiz butonun dalgası üstündekinin köşesini alıyor", round ~= nil and round.CornerRadius == corner.CornerRadius)
	mock.advance(0.6)
	strip:Destroy()
end)

test("Keybind tuş kutusu yazı boyutu büyüyünce genişliyor", function()
	local card = Page:Card({ Title = "Key scale" })
	card:Keybind({ Title = "Key", Default = Enum.KeyCode.KeypadFive })
	mock.advance(0.1)
	local badge = find(card.frame, function(d) return d.Name == "Key" and d:IsA("TextButton") end)
	local before = badge.Size.X.Offset
	Lib.Fonts.setTextScale(1.4)
	mock.advance(0.1)
	local after = badge.Size.X.Offset
	Lib.Fonts.setTextScale(1)
	mock.advance(0.1)
	check("genişledi, geri daraldı", after > before and badge.Size.X.Offset == before, before .. " → " .. after .. " → " .. badge.Size.X.Offset)
end)

test("Ripple butonun içinde değil, ekran katmanında (sayfa boyunu etkilemiyor)", function()
	local card = Page:Card({ Title = "Ripple" })
	local button = card:Button({ Title = "Reset layout" })
	mock.advance(0.1)
	local target = button.Row:FindFirstChild("Button", true)
	target.Activated:Fire()
	local layer
	for _, d in ipairs(W.gui:GetChildren()) do if d.Name == "Ripple" then layer = d end end
	check("dalga ScreenGui'de, butonun kutusu kadar", layer and layer.Size.X.Offset == target.AbsoluteSize.X)
	check("dalga katmanı butonun köşesine göre kırpılıyor", layer:IsA("CanvasGroup")
		and layer:FindFirstChildOfClass("UICorner") ~= nil and target:FindFirstChildOfClass("UICorner") ~= nil
		and layer:FindFirstChildOfClass("UICorner").CornerRadius == target:FindFirstChildOfClass("UICorner").CornerRadius)
	check("butonun içinde dalga yok", target:FindFirstChild("Ripple", true) == nil and target:FindFirstChild("RippleClip") == nil)
	-- the button moves while the wave plays (a sidebar row going up as the open tab's pages fold): the wave goes along
	local before = layer.Position.Y.Offset
	target.AbsolutePosition = Vector2.new(target.AbsolutePosition.X, target.AbsolutePosition.Y - 56)
	check("buton kayınca dalga da kayıyor", layer.Position.Y.Offset == before - 56, layer.Position.Y.Offset .. " / " .. before)
	target.Visible = false
	check("buton gizlenince dalga da gizleniyor", layer.Visible == false)
	target.Visible = true
	mock.advance(0.6)
	check("bitince siliniyor", layer.Parent == nil)
end)

test("Tıklama animasyonları kartın dışına taşmıyor (sayfa zıplamasın)", function()
	-- (Roblox counts every descendant in automatic sizes and the scroll area: something that grows past its row,
	-- even clipped, makes the page jump while it plays - the old ripple did)
	local card = Page:Card({ Title = "Animations" })
	local button = card:Button({ Title = "Press" })
	local segment = card:Segment({ Title = "Mode", Items = { "One", "Two" }, Default = "One", Style = "Pills" })
	local toggle = card:Toggle({ Title = "Switch" })
	local box = card:Checkbox({ Title = "Box" })
	mock.advance(0.1)
	local function oversize()
		local found = {}
		for _, d in ipairs(card.frame:GetDescendants()) do
			if d:IsA("GuiObject") and (d.Size.X.Scale > 1 or d.Size.Y.Scale > 1) then found[#found + 1] = d:GetFullName() end
			if d:IsA("UIScale") and d.Scale > 1.2 then found[#found + 1] = d:GetFullName() end
		end
		return found
	end
	button.Row:FindFirstChild("Button", true).Activated:Fire()
	for _, d in ipairs(segment.Row:GetDescendants()) do if d:IsA("TextButton") and d.Text == "Two" then d.Activated:Fire() end end
	toggle:Set(true)
	box:Set(true)
	local worst = {}
	for _ = 1, 6 do
		mock.advance(0.05)
		for _, name in ipairs(oversize()) do worst[#worst + 1] = name end
	end
	check("animasyon sırasında kartın içinde taşan bir şey yok", #worst == 0, table.concat(worst, ", "))
end)

test("Menü kapalıyken tuşla açılan toggle pill gösteriyor", function()
	local card = Page:Card({ Title = "Pill" })
	local hitbox = card:Toggle({ Title = "Hitbox", Flag = "kp_hitbox", Bind = Enum.KeyCode.KeypadSix })
	mock.advance(0.1)
	hitbox:_onBind()
	mock.advance(0.1)
	check("menü açıkken de pill var", W._keyPillFrame and W._keyPillFrame.Visible and W._keyPillFrame.Badge.State.Text == "ON")
	local named = card:Toggle({ Title = "Enabled", PillTitle = "Hitbox", Flag = "kp_named", Bind = Enum.KeyCode.KeypadSeven })
	named:_onBind()
	mock.advance(0.1)
	check("PillTitle pill'de görünüyor", W._keyPillFrame.Title.Text == "Hitbox")
	named:_onBind()
	W:SetVisible(false)
	hitbox:_onBind()
	mock.advance(0.2)
	local pill = W._keyPillFrame
	check("menü kapalıyken pill: isim, kapalıyken rozet yok (OFF yazmıyor)", pill and pill.Visible and pill.Title.Text == "Hitbox" and pill.Badge.Visible == false)
	hitbox:_onBind()
	mock.advance(0.2)
	check("tekrar basınca ON, nokta live renginde", pill.Badge.Visible and pill.Badge.State.Text == "ON" and pill.Dot.BackgroundColor3 == Lib.Theme.get("live"))
	local round = pill:FindFirstChildWhichIsA("UICorner")
	Lib.Util.setRoundness("Sharp")
	local sharp = round.CornerRadius.Offset
	Lib.Util.setRoundness("Round")
	local rounder = round.CornerRadius.Offset
	Lib.Util.setRoundness("Normal")
	check("köşeleri Corners ayarıyla değişiyor", sharp < round.CornerRadius.Offset and round.CornerRadius.Offset < rounder)
	mock.advance(2.5)
	check("biraz sonra kayboluyor", not pill.Visible)
	W:SetVisible(true)
	hitbox:Set(false)
	hitbox:SetBind(nil)
end)

test("MasterSwitch: sayaç, oyun noktaları, All on / All off, köşeler", function()
	local card = Page:Card({ Title = "Games" })
	card:Toggle({ Title = "A", Flag = "ms_a" })
	card:Toggle({ Title = "B", Flag = "ms_b" })
	local all = card:MasterSwitch({ Items = { { Flag = "ms_a", Title = "Game A" }, { Flag = "ms_b", Title = "Game B" } } })
	local row = all.Row
	local count, pill = row:FindFirstChild("Count"), row:FindFirstChild("Pill")
	check("sayaç 0 / 2 on", count.Text == "0 / 2 on", count.Text)
	check("hepsi kapalıyken All off accent tonunda", pill:FindFirstChild("All off").BackgroundTransparency < 1 and pill:FindFirstChild("All on").BackgroundTransparency == 1)
	pill:FindFirstChild("All on").Activated:Fire()
	mock.advance(0.3)
	check("All on ikisini de açıyor", W.flags.ms_a.Value and W.flags.ms_b.Value and count.Text == "2 / 2 on", count.Text)
	check("hepsi açıkken All on accent tonunda", pill:FindFirstChild("All on").BackgroundTransparency < 1 and pill:FindFirstChild("All off").BackgroundTransparency == 1)
	W.flags.ms_b:Set(false)
	mock.advance(0.3)
	check("biri kapanınca sayaç güncelleniyor, ikisi de tonsuz", count.Text == "1 / 2 on" and pill:FindFirstChild("All on").BackgroundTransparency == 1 and pill:FindFirstChild("All off").BackgroundTransparency == 1, count.Text)
	local hitA, hitB = pill:FindFirstChild("Dot_ms_a"), pill:FindFirstChild("Dot_ms_b")
	local dotA, dotB = hitA:FindFirstChild("Dot"), hitB:FindFirstChild("Dot")
	check("açık toggle'ın noktası temanın live renginde, kapalı gri", dotA.BackgroundColor3 == Lib.Theme.get("live") and dotB.BackgroundColor3 == Lib.Theme.get("buttonEdge"))
	hitB.Activated:Fire()
	mock.advance(0.3)
	check("noktaya tıklayınca o toggle açılıyor", W.flags.ms_b.Value == true and dotB.BackgroundColor3 == Lib.Theme.get("live") and count.Text == "2 / 2 on", count.Text)
	hitB.Activated:Fire()
	mock.advance(0.3)
	check("tekrar tıklayınca kapanıyor", W.flags.ms_b.Value == false and count.Text == "1 / 2 on", count.Text)
	check("tıklama alanı noktadan geniş", hitA.Size.X.Offset > dotA.Size.X.Offset and hitA.Size.Y.Offset > dotA.Size.Y.Offset)
	all:SetColor("ms_a", "warning")
	mock.advance(0.3)
	check("SetColor: açık noktası turuncu (warning)", dotA.BackgroundColor3 == Lib.Theme.get("warning"))
	W.flags.ms_a:Set(false)
	mock.advance(0.3)
	check("kapanınca yine gri", dotA.BackgroundColor3 == Lib.Theme.get("buttonEdge"))
	W.flags.ms_a:Set(true)
	all:SetColor("ms_a", nil)
	mock.advance(0.3)
	check("SetColor nil: live'a dönüyor", dotA.BackgroundColor3 == Lib.Theme.get("live"))
	local round = pill:FindFirstChildWhichIsA("UICorner")
	Lib.Util.setRoundness("Sharp")
	local sharp = round.CornerRadius.Offset
	Lib.Util.setRoundness("Round")
	local rounder = round.CornerRadius.Offset
	Lib.Util.setRoundness("Normal")
	check("köşeler Sharp / Normal / Round ile değişiyor", sharp < round.CornerRadius.Offset and round.CornerRadius.Offset < rounder, sharp .. " " .. round.CornerRadius.Offset .. " " .. rounder)
	W.flags.ms_a:Set(false)
end)

test("Kart başlığında durum yazısı (HeaderText)", function()
	local card = Page:Card({ Title = "Hide Hunt", Collapsible = true })
	card:Toggle({ Title = "Show hiders" })
	local status = card:HeaderText({ Text = "Off" })
	local text = status and status.Label
	check("başlık satırında, sağda", text and text.Parent == card.titleLabel.Parent and text.AnchorPoint.X == 1 and text.TextXAlignment == Enum.TextXAlignment.Right)
	check("başlık yarıya kadar, durum öbür yarıda", card.titleLabel.Size.X.Scale == 0.5 and text.Size.X.Scale == 0.5)
	check("uzun durum kesiliyor (taşmıyor)", text.TextTruncate == Enum.TextTruncate.AtEnd)
	status:Set("Waiting for map")
	status:SetColor("text")
	check("Set yazıyı değiştiriyor", status:Get() == "Waiting for map" and text.Text == "Waiting for map")
	check("ayrı bir Status satırı yok", card.frame:FindFirstChild("Status") == nil)
	card:_style()
	check("kart stili değişince başlık yine yarım", card.titleLabel.Size.X.Scale == 0.5)
end)

test("Footer: SetStatusNote Connected'in yanına not ekliyor", function()
	W:SetStatusNote("Block Hunt")
	check("Connected · Block Hunt", W.statusLabel.Text == "Connected  ·  Block Hunt")
	W:SetStatus("Manual", "warning")
	check("elle verilen yazıda not yok", W.statusLabel.Text == "Manual")
	W:SetStatus(nil)
	W:SetStatusNote(nil)
	check("nil: sadece Connected", W.statusLabel.Text == "Connected")
end)

test("PlayerList: Mark ile avatarda nokta ve @isim yanında not", function()
	local card = Page:Card({ Title = "Targets" })
	local list = card:PlayerList({ Title = "Players", IncludeSelf = true })
	local me = game:GetService("Players").LocalPlayer
	local row
	for _, d in ipairs(card.body:GetDescendants()) do if d.Name == me.Name and d.ClassName == "TextButton" then row = d end end
	local dot = row and row:FindFirstChild("Mark")
	local user
	for _, c in ipairs(row:GetChildren()) do if c.ClassName == "TextLabel" and c.Text:sub(1, 1) == "@" then user = c end end
	check("başta nokta yok, not yok", dot and not dot.Visible and user.Text == "@" .. me.Name)
	list:Mark(me, true)
	check("hitbox var: nokta yeşil (live)", dot.Visible and dot.BackgroundColor3 == Lib.Theme.get("live") and user.Text == "@" .. me.Name)
	list:Mark(me, false, "teammate")
	check("yok: gri nokta + neden", dot.Visible and dot.BackgroundColor3 ~= Lib.Theme.get("live") and user.Text == "@" .. me.Name .. " · teammate")
	list:Mark(me, nil)
	check("nil: nokta ve not gidiyor", not dot.Visible and user.Text == "@" .. me.Name)
	card.frame:Destroy()
end)

test("Descriptions seçimi hemen diske yazılıyor (hemen yeniden çalıştırınca kaybolmasın)", function()
	local written
	local original = W.Config.WriteMemory
	W.Config.WriteMemory = function(_, data) written = data and data.descriptions return true end
	local segment
	for _, d in ipairs(W.gui:GetDescendants()) do
		if d.Name == "Descriptions" then segment = d end
	end
	check("Style'da Descriptions satırı var", segment ~= nil)
	W.memory.descriptions = nil
	for _, d in ipairs(segment and segment:GetDescendants() or {}) do
		if d:IsA("TextButton") and d.Text == "On hover" then d.Activated:Fire() end
	end
	check("seçince beklemeden yazıldı: Hover", written == "Hover", tostring(written))
	W.Config.WriteMemory = original
	W.memory.descriptions = nil
end)

test("Dropdown NoneText: hiçbir şey seçili değilken o yazı çıkıyor", function()
	local card = Page:Card({ Title = "NoneText" })
	local games = card:Dropdown({ Title = "Games", Items = { "Block Hunt", "Gear Battle" }, Multi = true, NoneText = "All" })
	local shown = false
	for _, d in ipairs(card.frame:GetDescendants()) do if d:IsA("TextLabel") and d.Text == "All" then shown = true end end
	check("boşken \"All\" yazıyor", shown)
	games:Set({ "Gear Battle" })
	local picked = false
	for _, d in ipairs(card.frame:GetDescendants()) do if d:IsA("TextLabel") and d.Text == "Gear Battle" then picked = true end end
	check("seçince seçilen yazıyor", picked)
end)

test("Blur game: oyunun GUI'si için arkada karartma, kapanınca gidiyor", function()
	W:SetBlur(true, 20)
	mock.advance(0.5)
	local veil = W.gui:FindFirstChild("BlurVeil")
	check("karartma var, %40 koyu", veil ~= nil and math.abs(veil.BackgroundTransparency - 0.6) < 0.01, veil and tostring(veil.BackgroundTransparency))
	check("blur 20", W._blurEffect and W._blurEffect.Size == 20, W._blurEffect and tostring(W._blurEffect.Size))
	W:SetBlur(false)
	mock.advance(0.5)
	check("kapanınca karartma silindi", W.gui:FindFirstChild("BlurVeil") == nil)
	W:SetBlur(true)
	mock.advance(0.5)
	check("tekrar açınca boyut yine 20", W._blurEffect and W._blurEffect.Size == 20, W._blurEffect and tostring(W._blurEffect.Size))
	W:SetBlur(false)
	mock.advance(0.5)
end)

test("Card Rule / SetRule: başlık altı çizgi, Menu kartında yok", function()
	local plain = Page:Card({ Title = "R plain" })
	local ruled = Page:Card({ Title = "R ruled", Rule = true })
	local compact = Page:Card({ Title = "R compact", Compact = true })
	local bare = Page:Card({ Title = "R bare", Compact = true, Rule = false })
	local function rule(card) return card.frame:FindFirstChild("Heading") and card.frame.Heading:FindFirstChild("Rule") end
	check("normal kartta çizgi yok", rule(plain) == nil)
	check("Rule = true → çizgi, açık ton, başlık 25 px", rule(ruled) ~= nil and math.abs(rule(ruled).BackgroundTransparency - 0.45) < 0.01
		and ruled.frame.Heading.Size.Y.Offset == 25, ruled.frame.Heading.Size.Y.Offset)
	check("compact kartta çizgi var (eskisi gibi)", rule(compact) ~= nil and rule(compact).BackgroundTransparency == 0)
	check("Compact + Rule = false → çizgi yok", rule(bare) == nil)
	ruled:SetRule(false)
	check("SetRule(false) → çizgi gitti, başlık 20 px", rule(ruled) == nil and ruled.frame.Heading.Size.Y.Offset == 20)
	plain:SetRule(true)
	check("SetRule(true) → çizgi geldi", rule(plain) ~= nil)
	local W2 = Lib:CreateWindow({ Title = "T2", Folder = "QustahLibTest2", CardRules = true })
	local c2 = W2:Tab({ Title = "X" }):Page("A"):Card({ Title = "C" })
	check("CardRules = true → her kartta çizgi", rule(c2) ~= nil)
	local s = W2:SettingsTab({ Simple = true })
	mock.advance(0.3)
	local menu
	for card in pairs(W2._cards or {}) do if card.title == "Menu" then menu = card end end
	check("Settings › Menu kartında çizgi yok", menu ~= nil and rule(menu) == nil)
	local function hasText(root, text)
		for _, d in ipairs(root:GetDescendants()) do
			if (d.ClassName == "TextLabel" or d.ClassName == "TextButton") and d.Text == text then return true end
		end
		return false
	end
	check("Simple: Dock satırı yok", menu ~= nil and not hasText(menu.frame, "Dock"))
	W2:Destroy()
	-- Simple + Dock = true: the Dock row is there
	local W4 = Lib:CreateWindow({ Title = "T4", Folder = "QustahLibTest4" })
	W4:Tab({ Title = "X" })
	W4:SettingsTab({ Simple = true, Dock = true })
	mock.advance(0.3)
	local menu4
	for card in pairs(W4._cards or {}) do if card.title == "Menu" then menu4 = card end end
	check("Simple + Dock = true: Dock satırı var", menu4 ~= nil and hasText(menu4.frame, "Dock") and hasText(menu4.frame, "Sidebar"))
	W4:Destroy()
end)

-- Smooth outlines: with getcustomasset the window's and the floating dock's UIStroke is drawn from an antialiased
-- 9-slice image (shape.lua); the fill stays the frame's own; without it the plain UIStroke shows
test("Yumuşak kenar çizgisi: pencere ve dock resimle", function()
	local oldAsset = getcustomasset
	-- (before any image is loaded: a loaded one stays in use)
	getcustomasset = nil
	local W6 = Lib:CreateWindow({ Title = "T6", Folder = "QustahLibTest6" })
	check("getcustomasset yokken: düz UIStroke (eski hal)", W6.mainShape.active == false and W6.main.SmoothEdge.Visible == false and W6.mainStroke.SmoothHide.Enabled == false)
	W6:Destroy()
	getcustomasset = function(path) return "rbxasset://custom/" .. path end
	local W5 = Lib:CreateWindow({ Title = "T5", Folder = "QustahLibTest5", DockSide = "Right" })
	W5:Tab({ Title = "X", Icon = "eye" })
	mock.advance(0.3)
	local main, dock = W5.main, W5.dock
	local edge = main:FindFirstChild("SmoothEdge")
	check("pencere: kenar resmi var", edge ~= nil and edge.Visible)
	check("pencere: Normal köşe 12 px halka", edge and edge.Image:find("ring%-12%-") ~= nil, edge and edge.Image)
	check("pencere: dolgu Roblox'un (resim yok, arka plan gizli değil)", main:FindFirstChild("SmoothBack") == nil and main:FindFirstChild("SmoothHide") == nil)
	check("pencere: UIStroke gizli", W5.mainStroke.SmoothHide.Enabled == true)
	check("pencere: kenar rengi stroke'tan", edge and edge.ImageColor3 == W5.mainStroke.Color and edge.ImageTransparency == W5.mainStroke.Transparency)
	check("footer: resim yok", W5.main.Footer:FindFirstChild("SmoothEdge") == nil)
	local footerCorner = W5.main.Footer:FindFirstChildOfClass("UICorner")
	local function footerRadii() return footerCorner.TopLeftRadius.Offset, footerCorner.TopRightRadius.Offset, footerCorner.BottomLeftRadius.Offset, footerCorner.BottomRightRadius.Offset end
	local tl, tr, bl, br = footerRadii()
	check("footer: sadece alt köşeler yuvarlak (TopFill yok)", tl == 0 and tr == 0 and bl == 12 and br == 12 and W5.main.Footer:FindFirstChild("TopFill") == nil, ("%s %s %s %s"):format(tl, tr, bl, br))
	check("dock: kenar resimle", W5.dockShape and W5.dockShape.active == true and dock:FindFirstChild("SmoothEdge") ~= nil)
	W5:SetCorners("Round")
	check("Round → 16 px halka", edge and edge.Image:find("ring%-16") ~= nil and dock.SmoothEdge.Image:find("ring%-16") ~= nil, edge and edge.Image)
	W5:SetCorners("Sharp")
	check("Sharp → 3 px halka", edge and edge.Image:find("ring%-3%-") ~= nil, edge and edge.Image)
	tl, tr, bl, br = footerRadii()
	check("footer Sharp: üst düz, alt 3", tl == 0 and tr == 0 and bl == 3 and br == 3, ("%s %s %s %s"):format(tl, tr, bl, br))
	W5:SetCorners("Normal")
	W5:SetEdgeGradient(true)
	mock.advance(0.1)
	check("Edge gradient kenar resmine taşındı", edge and edge:FindFirstChild("EdgeGradient") ~= nil)
	check("kalın kenar (1.5) → kalın halka", edge and edge.Image:find("ring%-12%-15") ~= nil, edge and edge.Image)
	W5:SetEdgeGradient(false)
	check("Edge gradient kapanınca ince halka", edge and edge.Image:find("ring%-12%-10") ~= nil, edge and edge.Image)
	W5:SetDockSide("Side")
	mock.advance(0.1)
	check("sidebar dock: düz panel, resim yok", W5.dockShape.active == false and dock.SmoothEdge.Visible == false)
	W5:SetDockSide("Right")
	mock.advance(0.1)
	check("tekrar Right: resimle", W5.dockShape.active == true)
	check("bildirim, HUD, tooltip: resim yok (AutomaticSize büyüyebilsin)", W5.gui:FindFirstChild("Tooltip") == nil or W5.gui.Tooltip:FindFirstChild("SmoothEdge") == nil)
	W5:Destroy()
	getcustomasset = oldAsset
end)

-- the page row over the cards (PageTabs = "Row", or a header tab's pages): the names in the middle, the open one
-- underlined like the header tabs; in the title row (PageTabs = "Header") the same look from the left
test("Sayfa sekmeleri: ortada, altı çizili", function()
	local W7 = Lib:CreateWindow({ Title = "T7", Folder = "QustahLibTest7", DockSide = "Right", PageTabs = "Row" })
	local tab = W7:Tab({ Title = "Pages", Icon = "eye" })
	local one, two = tab:Page("Interface"), tab:Page("Profiles")
	local three = tab:Page("Keys")
	tab:Select()
	mock.advance(0.2)
	check("kutu yok", tab.strip:FindFirstChild("Segment") == nil)
	check("butonlar şeritte, ortaya göre yerleşik", one.button.Parent == tab.strip and one.button.Position.X.Scale == 0.5)
	local left = one.button.Position.X.Offset
	local right = three.button.Position.X.Offset + three.button.Size.X.Offset
	check("ortada: sol ve sağ uç eşit (en fazla 1 px fark)", math.abs(left + right) <= 1, ("%d .. %d"):format(left, right))
	check("tam piksel", left == math.floor(left) and one.button.Size.X.Offset == math.floor(one.button.Size.X.Offset))
	check("yan yana sıra", two.button.Position.X.Offset == left + one.button.Size.X.Offset)
	check("açık sayfanın altı çizili, diğerinin değil", one.underline.Visible and not two.underline.Visible)
	two:Select()
	check("seçim değişince çizgi geçiyor", two.underline.Visible and not one.underline.Visible)
	W7:SetPageTabs("Header")
	mock.advance(0.2)
	if W7.pagesInHeader then
		check("başlık satırında: soldan, yine altı çizili", two.button.Position.X.Scale == 0 and two.underline.Visible)
	end
	W7:Destroy()
	-- from the sidebar (pages listed there) to a dock: the row comes back and the cards move down for it at once
	local W8 = Lib:CreateWindow({ Title = "T8", Folder = "QustahLibTest8", DockSide = "Side", PageTabs = "Sidebar" })
	local tab8 = W8:Tab({ Title = "Settings", Icon = "eye", Header = true })
	tab8:Page("Interface")
	tab8:Page("Profiles")
	tab8:Select()
	mock.advance(0.2)
	check("sidebar'da: kartlar en üstte (satır yok)", W8.pages.Position.Y.Offset == 6, W8.pages.Position.Y.Offset)
	W8:SetDockSide("Right")
	mock.advance(0.1)
	check("dock'a geçince ilk seferde: satır için yer açılıyor (header tab)", W8.pagesInHeader == false and W8.pages.Position.Y.Offset == 38, W8.pages.Position.Y.Offset)
	W8:Destroy()
end)

-- Settings › Info: the numbers at a glance over both columns, a strip only for modules that were on, the others on
-- one "Off:" line, the executor's checks in two columns
test("Settings › Info: özet kutuları, açık modüller, kapalılar tek satırda", function()
	local W9 = Lib:CreateWindow({ Title = "T9", Folder = "QustahLibTest9" })
	W9:SetModule("ESP", "On")
	W9:SetModule("Aim", "Off")
	W9:SetModule("Farm", "Off")
	local settings = W9:SettingsTab({ Compact = true })
	mock.advance(0.5)
	local info
	for _, page in ipairs(settings.Pages) do if page.Name == "Info" then info = page end end
	local frame = info and info.frame
	local function labelled(text) return frame and find(frame, function(d) return d.ClassName == "TextLabel" and d.Text == text end) end
	check("özet: 4 kutu", labelled("RUNNING FOR") and labelled("LUA MEMORY") and labelled("MODULES ON") and labelled("ERRORS"))
	local modulesOn = frame and find(frame, function(d) return d.Name == "Modules on" end)
	check("Modules on: 1 / 3", modulesOn and modulesOn.Value.Text == "1 / 3", modulesOn and modulesOn.Value.Text)
	local bars = frame and find(frame, function(d) return d.Name == "StatusBars" end)
	check("şerit sadece açık olan için", bars and bars.ESP.Visible and not bars.Aim.Visible and not bars.Farm.Visible)
	check("kapalılar tek satırda", labelled("Off: Aim · Farm") ~= nil)
	W9:SetModule("Aim", "On")
	mock.advance(0.1)
	check("açılınca şeridi çıkıyor, Off satırından düşüyor", bars and bars.Aim.Visible and labelled("Off: Farm") ~= nil)
	W9:SetModule("Aim", "Off")
	mock.advance(0.1)
	check("bir kez açılan kapanınca şeridi kalıyor (geçmişi var)", bars and bars.Aim.Visible)
	local checklist = frame and find(frame, function(d) return d.Name == "Checklist" end)
	check("executor iki sütun", checklist and checklist:FindFirstChildOfClass("UIGridLayout") ~= nil)
	local function shown(object)
		while object and object ~= frame do
			if object.Visible == false then return false end
			object = object.Parent
		end
		return object ~= nil
	end
	local counters = labelled("Counters")
	check("This session kartı yok, sayaç yokken Counters gizli", labelled("This session") == nil and counters ~= nil and not shown(counters))
	settings:Select()
	info:Select()
	W9:Count("Kills", 3)
	mock.advance(1.2)
	check("sayaç gelince Counters görünüyor", shown(counters) and labelled("Kills") ~= nil)
	W9:Destroy()
end)

-- Dashboard: each number in one place (the tiles), the ids in a card of their own, no menu size row
test("Dashboard: tekrar yok, ID kartı ayrı", function()
	local W10 = Lib:CreateWindow({ Title = "T10", Folder = "QustahLibTest10" })
	local dash = W10:DashboardTab()
	mock.advance(0.5)
	local frame = dash.Pages[1].frame
	local function labelled(text) return find(frame, function(d) return d.ClassName == "TextLabel" and d.Text == text end) end
	local chips = find(frame, function(d) return d.Name == "Chips" end)
	check("profilde FPS / ms / players kapsülü yok (kutucuklarda var)", chips ~= nil and #chips:GetChildren() <= 1)
	check("IDs kartı var, User ID içinde", labelled("IDs") ~= nil and labelled("User ID") ~= nil)
	check("Menu size satırı yok", labelled("Menu size") == nil)
	check("Server kartında Players / Ping satırı yok, Uptime var", labelled("Uptime") ~= nil and labelled("Ping") == nil)
	W10:Destroy()
	local W11 = Lib:CreateWindow({ Title = "T11", Folder = "QustahLibTest11" })
	local dash2 = W11:DashboardTab({ Stats = false })
	mock.advance(0.5)
	local frame2 = dash2.Pages[1].frame
	local chips2 = find(frame2, function(d) return d.Name == "Chips" end)
	check("Stats = false: kapsüller ve Server'da Ping geri", chips2 and #chips2:GetChildren() > 1 and find(frame2, function(d) return d.ClassName == "TextLabel" and d.Text == "Ping" end) ~= nil)
	W11:Destroy()
end)

-- ListItem rows: a line between them, none under the card's last shown element
test("ListItem: son satırın altında çizgi yok", function()
	local card = Page:Card({ Title = "Rows" })
	local a = card:ListItem({ Title = "A", Toggle = true, Flag = "li_a" })
	local b = card:ListItem({ Title = "B", Toggle = true, Flag = "li_b" })
	mock.advance(0.1)
	local rowA = card.body:FindFirstChild("A")
	local rowB = card.body:FindFirstChild("B")
	check("aradaki satırda çizgi var", rowA and rowA.Line.Visible)
	check("son satırda çizgi yok", rowB and rowB.Line.Visible == false)
	card:ListItem({ Title = "C", Toggle = true, Flag = "li_c" })
	mock.advance(0.1)
	check("altına satır eklenince çizgisi geliyor", rowB and rowB.Line.Visible)
	local _ = a and b
end)

-- the UI scale goes in 5 % steps (an odd one puts everything on fractions of a pixel)
test("UI scale %5 adımlarla", function()
	W:SetUIScale(0.87)
	check("0.87 → 0.85", math.abs(W:GetUIScale() - 0.85) < 1e-6, W:GetUIScale())
	check("pencerenin ölçeği de 0.85", math.abs(W.scale.Scale - 0.85) < 1e-6, W.scale.Scale)
	local camera = workspace.CurrentCamera
	local old = camera.ViewportSize
	camera.ViewportSize = Vector2.new(437, 333)
	W:SetUIScale(1)
	mock.advance(0.1)
	local s = W.scale.Scale
	check("ekrana sığdırılan ölçek de %5 adımında", math.abs(s * 20 - math.floor(s * 20 + 0.5)) < 1e-6 and s < 1, s)
	camera.ViewportSize = old
	W:SetUIScale(1)
	mock.advance(0.1)
end)

test("Spacer: istenen boşluk (kartın aralığı düşülmüş)", function()
	local card = Page:Card({ Title = "Sp" })
	local gap = card:Spacer(10)
	local frame = card.frame:FindFirstChild("Spacer")
	check("Spacer çerçevesi 6 px (10 - 4)", frame and frame.Size.Y.Offset == 6, frame and frame.Size.Y.Offset)
	gap:SetHeight(2)
	check("SetHeight(2) → 0 px", frame.Size.Y.Offset == 0)
	local compact = Page:Card({ Title = "Sp2", Compact = true })
	compact:Spacer({ Height = 8 })
	check("compact kartta 6 px (8 - 2)", compact.frame:FindFirstChild("Spacer").Size.Y.Offset == 6)
end)

test("Table: satırın Dot'u ilk hücrenin önünde nokta, metin kayıyor", function()
	local card = Page:Card({ Title = "Td" })
	card:Table({ Title = "Dots", Columns = { "Item", "Place" }, Items = { { "A", "x", Dot = "success" }, { "B", "y" } } })
	local holder = card.frame:FindFirstChild("Dots")
	local rows = holder and holder.Box.Rows
	local first, second = rows and rows:FindFirstChild("Row1"), rows and rows:FindFirstChild("Row2")
	check("Dot'lu satırda nokta var, yeşil", first and first:FindFirstChild("Dot") ~= nil and first.Dot.BackgroundColor3 == Lib.Theme.colors.success)
	check("ilk hücre 12 px sağda, ikinci hücre yerinde", first and first.Cell1.Position.X.Offset == 20 and first.Cell2.Position.X.Offset == 8)
	check("Dot'suz satırda nokta yok", second and second:FindFirstChild("Dot") == nil and second.Cell1.Position.X.Offset == 8)
end)

test("Table: satırın Info'su ismin hemen yanında yuvarlak '?'", function()
	local card = Page:Card({ Title = "Ti" })
	card:Table({ Title = "Infos", Columns = { "Item", "Place" }, Items = { { "Abcdef", "x", Info = "Lvl 300" }, { "B", "y" } } })
	local rows = card.frame:FindFirstChild("Infos").Box.Rows
	local badge = rows.Row1:FindFirstChild("Info")
	local width = Lib.Util.textWidth("Abcdef", 10, Enum.Font.GothamMedium)
	check("'?' ismin hemen sağında", badge ~= nil and badge.Text == "?" and badge.AnchorPoint.X == 0
		and badge.Position.X.Scale == 0 and badge.Position.X.Offset == 8 + width + 4, badge and tostring(badge.Position))
	local round = badge and badge:FindFirstChildOfClass("UICorner")
	check("yuvarlak, accent renginde", round and round.CornerRadius.Offset == 6 and badge.BackgroundColor3 == Lib.Theme.colors.accent
		and badge.TextColor3 == Lib.Theme.colors.accent)
	check("Info'suz satırda yok", rows.Row2:FindFirstChild("Info") == nil)
end)

test("Table: Actions satırın sağında küçük butonlar, Show false yerini boş bırakıyor", function()
	local card = Page:Card({ Title = "Ta" })
	local got
	card:Table({
		Title = "Acts",
		Columns = { "Item", "Place" },
		Items = { { "A", "x" }, { "B", "" } },
		Actions = {
			{ Title = "Join", Callback = function(row, index) got = row[1] .. index end },
			{ Title = "Private", Callback = function() end, Show = function(row) return row[2] ~= "" end },
		},
	})
	local rows = card.frame:FindFirstChild("Acts").Box.Rows
	local join1, priv1 = rows.Row1:FindFirstChild("Join"), rows.Row1:FindFirstChild("Private")
	check("ilk satırda iki buton, Private en sağda", join1 ~= nil and priv1 ~= nil and priv1.Position.X.Offset == -12
		and join1.Position.X.Offset < priv1.Position.X.Offset)
	local join2 = rows.Row2:FindFirstChild("Join")
	check("Show false: Private yok, Join yerinde", rows.Row2:FindFirstChild("Private") == nil and join2 ~= nil
		and join2.Position.X.Offset == join1.Position.X.Offset)
	join2.Activated:Fire()
	check("Callback(row, index)", got == "B2", got)
end)

test("Card: başlıksız kartta üst boşluk alttakiyle aynı", function()
	local card = Page:Card({})
	local pad = card.frame:FindFirstChildOfClass("UIPadding")
	check("üst = alt = 10", pad and pad.PaddingTop.Offset == 10 and pad.PaddingBottom.Offset == 10)
end)

test("Metrics: kutulu sayılar, Set / SetColor / Get", function()
	local card = Page:Card({ Title = "Me" })
	local m = card:Metrics({ Items = { "Current", { Title = "Best", Value = 3, Color = "accent" }, "Total" } })
	local holder = card.frame:FindFirstChild("Metrics")
	check("3 kutu yan yana, tek satır 46 px", holder and #holder:GetChildren() == 3 and holder.Size.Y.Offset == 46, holder and holder.Size.Y.Offset)
	local best = holder:FindFirstChild("Best")
	check("başlık büyük harf, değer ortalı", best.Title.Text == "BEST" and best.Value.Text == "3"
		and best.Value.TextXAlignment == Enum.TextXAlignment.Center)
	check("boş değer —", holder.Current.Value.Text == "—")
	m:Set("Current", 7)
	m:Set(3, 12, "success")
	check("Set(başlık) ve Set(sıra, değer, renk)", m:Get("Current") == "7" and m:Get(3) == "12"
		and rgb(holder.Total.Value.TextColor3) == rgb(Lib.Theme.get("success")), rgb(holder.Total.Value.TextColor3))
	local five = card:Metrics({ Title = "Five", Items = { "a", "b", "c", "d", "e" } })
	check("5 öğe → 4 sütun, 2 satır", card.frame.Five.Size.Y.Offset == 46 * 2 + 6, card.frame.Five.Size.Y.Offset)
end)

test("Label: Dot, AutoHide, aynı değer tekrar yazılmıyor", function()
	local card = Page:Card({ Title = "La" })
	local l = card:Label({ Text = "", AutoHide = true })
	check("AutoHide: boşken gizli", l.Row.Visible == false)
	l:Set("Connected")
	check("AutoHide: yazınca görünüyor", l.Row.Visible == true and l:Get() == "Connected")
	l:SetDot("success")
	local hex = Lib.Theme.toHex("success")
	check("Theme.toHex rengi veriyor", type(hex) == "string" and hex:match("^#%x%x%x%x%x%x$") ~= nil, tostring(hex))
	check("Dot: renkli nokta metnin başında", l.Row.Text:find(hex, 1, true) ~= nil and l.Row.Text:find("Connected", 1, true) ~= nil, l.Row.Text)
	l:SetDot(nil)
	check("SetDot(nil) → düz metin", l.Row.Text == "Connected", l.Row.Text)
	local writes = 0
	l.Row:GetPropertyChangedSignal("Text"):Connect(function() writes = writes + 1 end)
	l:Set("Connected")
	check("aynı metin tekrar yazılmıyor", writes == 0, writes)
	l:Set("")
	check("boşalınca yine gizli", l.Row.Visible == false)
end)

test("Info: Dot / SetDot, aynı değer tekrar yazılmıyor", function()
	local card = Page:Card({ Title = "In" })
	local i = card:Info({ Title = "Metallic Targets", Value = "Lv. 3", Dot = "danger" })
	local dot = i.Row:FindFirstChild("Dot")
	check("Dot: 5 px nokta, rolün renginde", dot and dot.Size.X.Offset == 5 and rgb(dot.BackgroundColor3) == rgb(Lib.Theme.get("danger")))
	check("başlık noktanın sağında", i.Row.Title.Position.X.Offset == 10, i.Row.Title.Position.X.Offset)
	i:SetDot("success")
	check("SetDot(rol) rengi değiştiriyor", rgb(dot.BackgroundColor3) == rgb(Lib.Theme.get("success")))
	i:SetDot(nil)
	check("SetDot(nil) → nokta gizli, başlık başa", not dot.Visible and i.Row.Title.Position.X.Offset == 0)
	local writes = 0
	i.Row.Value:GetPropertyChangedSignal("Text"):Connect(function() writes = writes + 1 end)
	i:Set("Lv. 3")
	check("aynı değer tekrar yazılmıyor", writes == 0, writes)
	i:Set("Lv. 4")
	check("yeni değer yazılıyor", i.Row.Value.Text == "Lv. 4")
end)

test("Progress / HeaderText: aynı değer tekrar işlenmiyor", function()
	local card = Page:Card({ Title = "Pr" })
	local bar = card:Progress({ Title = "P", Value = 3, Max = 10 })
	local head = card:HeaderText({ Text = "Off" })
	bar:Set(3)
	bar:SetMax(10)
	check("Progress: değer ve max aynı kaldı", bar:Get() == 3 and select(2, bar:Get()) == 10)
	bar:Set(5)
	check("Progress: yeni değer", bar:Get() == 5)
	head:Set("Off")
	head:Set("On")
	check("HeaderText: yeni metin", head:Get() == "On")
end)

test("Dropdown: büyük/küçük harf ve virgüllü metin (eski config)", function()
	local card = Page:Card({ Title = "Dd" })
	local single = card:Dropdown({ Title = "S", Items = { "Dragon", "Lion" } })
	single:Set("dragon")
	check("tekli: \"dragon\" → Dragon", single.Value == "Dragon", tostring(single.Value))
	local multi = card:Dropdown({ Title = "M", Items = { "Dragon", "Lion", "Imp" }, Multi = true })
	multi:Set("dragon, Lion; imp")
	check("çoklu: \"dragon, Lion; imp\" → 3 seçim", #multi.Value == 3 and table.concat(multi.Value, ",") == "Dragon,Lion,Imp", table.concat(multi.Value, ","))
	multi:Set("Dragon")
	check("çoklu: tek isim", #multi.Value == 1 and multi.Value[1] == "Dragon")
end)

test("Kenar çubuğu: sekmeler profil kartının üstünde biter, sığmazsa kayar; Dashboard ikonsuz", function()
	local W3 = Lib:CreateWindow({ Title = "Side", Folder = "QustahSideTest", DockSide = "Side", PageTabs = "Sidebar", Size = Vector2.new(520, 300) })
	local dash = W3:DashboardTab({ Icon = false })
	for i = 1, 6 do W3:Tab({ Title = "Tab" .. i }) end
	local settings = W3:SettingsTab({ Simple = true, Icon = false })
	mock.advance(0.3)
	local list = W3.sideList
	check("Dashboard Icon = false: ikon yok", dash.icon.Visible == false or dash.icon.ClassName ~= "ImageLabel", dash.icon.ClassName)
	check("sekmeler kaydırılabilir listede", dash.button.Parent == list and settings.button.Parent == list)
	check("liste profil kartının üstünde bitiyor (56 px boşluk)", list.Size.Y.Scale == 1 and list.Size.Y.Offset == -56, tostring(list.Size))
	settings:Select()
	mock.advance(0.3)
	local visible = W3.height - 44 - 1 - 30 - 56
	local last = settings.Pages[#settings.Pages]._side.button
	local bottom = last.Position.Y.Offset + last.Size.Y.Offset - list.CanvasPosition.Y
	check("Settings sayfaları açılınca liste uzadı", list.CanvasSize.Y.Offset > visible, list.CanvasSize.Y.Offset .. " / " .. visible)
	check("açık sekmenin son sayfası görünür alanda (kartın altında kalmıyor)", bottom <= visible and list.CanvasPosition.Y > 0,
		("alt %d, görünür %d, kaydırma %d"):format(bottom, visible, list.CanvasPosition.Y))
	dash:Select()
	mock.advance(0.3)
	check("üstteki sekmeye dönünce liste başa kaydı", list.CanvasPosition.Y <= dash.button.Position.Y.Offset, list.CanvasPosition.Y)
	W3:SetDockSide("Right")
	mock.advance(0.1)
	check("Right: sekmeler yine dock'ta, liste gizli", dash.button.Parent == W3.dock and list.Visible == false)
	W3:Destroy()
end)

test("Kart sekmeleri: başlıkta ok işaretine değmiyor, durum yazısı sekmelerin solunda", function()
	local card = Page:Card({ Title = "TabsCard" })
	card:Tabs({ "Auto", "Tasks" })
	local holder = card.titleLabel.Parent:FindFirstChild("Tabs")
	check("başlıkta, okun solunda 4 px boşlukla", holder ~= nil and holder.Position.X.Offset == -(22 + 4), holder and holder.Position.X.Offset)
	card:HeaderText({ Text = "Off" })
	local status = card.titleLabel.Parent:FindFirstChild("HeaderText")
	-- (in the title row the names sit in one segment box: its width is what the status keeps clear of)
	local box = holder:FindFirstChild("Segment")
	local width = box and box.Size.X.Offset or 0
	check("sekmeler başlıkta kaldı, tek kutuda", holder.Parent == card.titleLabel.Parent and box ~= nil and box.Visible)
	check("seçilen dolu, diğeri boş", box and box.Auto.BackgroundTransparency == 0 and box.Tasks.BackgroundTransparency == 1)
	check("durum yazısı kutunun 8 px solunda", status.Position.X.Offset == -(22 + 4 + width + 8), status.Position.X.Offset)
	local plain = Page:Card({ Title = "TabsBody" })
	plain:Tabs({ "A", "B", "C" }, { Header = false })
	check("Header = false: kartın içinde, üç eşit parça", plain.body:FindFirstChild("Tabs") ~= nil and math.abs(plain.body.Tabs.A.Size.X.Scale - 1 / 3) < 1e-6)
end)

test("Divider başlığı: genişlik yazıya göre, çizgi yazının sağında", function()
	local card = Page:Card({ Title = "Div" })
	card:Divider({ Title = "Accent" })
	local holder = card.body:FindFirstChild("Section")
	local width = holder.Title.Size.X.Offset
	check("başlık genişliği ölçülen yazı kadar", width == Lib.Util.textWidth("ACCENT", 8, Enum.Font.GothamBold) + 2, width)
	check("çizgi başlığın 6 px sağında", holder.Line.Position.X.Offset == width + 6)
end)

test("HeaderButton yazısı kesilmiyor: oyunda çizilen genişliğe (TextBounds) göre büyüyor", function()
	local card = Page:Card({ Title = "Hdr" })
	local button = card:HeaderButton({ Title = "Refresh" })
	local row = button.Row
	local caption = row:FindFirstChild("Title")
	check("yazı kısaltılmıyor", caption.TextTruncate == Enum.TextTruncate.None)
	check("buton taşanı kırpıyor", row.ClipsDescendants == true)
	local drawn = math.ceil(caption.TextBounds.X) + 2
	check("buton çizilen yazı + 16 px", row.Size.X.Offset >= drawn + 16, row.Size.X.Offset .. " / " .. drawn)
	button:SetTitle("Refresh servers")
	caption:GetPropertyChangedSignal("TextBounds"):Fire()
	check("yeni başlıkla yine sığıyor", row.Size.X.Offset >= math.ceil(caption.TextBounds.X) + 18, row.Size.X.Offset)
end)

test("HeaderButton Cooldown: bekleme bitene kadar tıklama yok", function()
	local card = Page:Card({ Title = "Cd" })
	local runs = 0
	local button = card:HeaderButton({ Title = "Refresh", Cooldown = 1.5, Callback = function() runs = runs + 1 end })
	button.Row.Activated:Fire()
	button.Row.Activated:Fire()
	check("ikinci hızlı tık sayılmadı", runs == 1, runs)
	mock.advance(1.6)
	button.Row.Activated:Fire()
	check("bekleme bitince yine çalışıyor", runs == 2, runs)
end)

test("HeaderButton Hold: basılı tutunca çalışıyor, erken bırakınca iptal", function()
	local card = Page:Card({ Title = "Hold" })
	local runs = 0
	local row = card:HeaderButton({ Title = "Refresh", Hold = 1, Callback = function() runs = runs + 1 end }).Row
	local press = { UserInputType = Enum.UserInputType.MouseButton1 }
	row.Activated:Fire()
	check("tek tık çalıştırmıyor", runs == 0, runs)
	row.InputBegan:Fire(press)
	mock.advance(0.5)
	row.InputEnded:Fire(press)
	mock.advance(1)
	check("erken bırakınca çalışmadı", runs == 0, runs)
	row.InputBegan:Fire(press)
	mock.advance(1.1)
	check("1 sn tutunca çalıştı", runs == 1, runs)
end)

test("Slots: kutular şu anki değeri gösteriyor, tık Callback + yeniden okuma", function()
	local card = Page:Card({ Title = "Slt" })
	local store, clicked = { "Fire", "" }, nil
	local slots = card:Slots({ Count = 2, Get = function(i) return store[i] end, Callback = function(i) clicked = i store[i] = "Wind" end })
	local holder = card.body:FindFirstChild("Slots")
	check("2 kutu", holder:FindFirstChild("Slot1") ~= nil and holder:FindFirstChild("Slot2") ~= nil)
	check("dolu slot adı", holder.Slot1.Value.Text == "Fire")
	check("boş slot Empty", holder.Slot2.Value.Text == "Empty" and slots:Get(2) == nil)
	holder.Slot2.Activated:Fire()
	check("tık o slotun numarasıyla", clicked == 2, clicked)
	check("tıktan sonra yeniden okundu", holder.Slot2.Value.Text == "Wind")
	local named = card:Slots({ Count = 1, Titles = { "Equipped" }, Values = { "flame" } })
	check("Titles başlığı", named and card.body:GetChildren()[#card.body:GetChildren()].Slot1.Title.Text == "EQUIPPED")
end)

test("ItemList Icon = false: ikon kutusu yok", function()
	local card = Page:Card({ Title = "Il" })
	card:ItemList({ Items = { { Title = "Fire", Desc = "fire" } }, Icon = false, Search = false })
	local found = false
	for _, d in ipairs(card.body:GetDescendants()) do if d.Name == "IconBox" then found = true end end
	check("IconBox yok", not found)
end)

test("LocationList: Position fonksiyon olabilir, SetItems listeyi değiştirir", function()
	local card = Page:Card({ Title = "Loc" })
	local pos, picked = Vector3.new(0, 0, 100), nil
	local list = card:LocationList({ Items = { { Title = "A", Position = function() return pos end } }, Icon = false,
		Origin = function() return Vector3.new(0, 0, 0) end, Callback = function(item) picked = item end })
	local function descOf(title)
		for _, d in ipairs(card.body:GetDescendants()) do
			if d.Name == title and d:FindFirstChild("Desc") then return d.Desc.Text end
		end
	end
	check("fonksiyonlu konumdan mesafe", descOf("A") == "100 studs", descOf("A"))
	list:SetItems({ { Title = "B", Position = Vector3.new(0, 0, 5) } })
	check("SetItems sonrası yeni satır", descOf("B") == "5 studs" and descOf("A") == nil, tostring(descOf("B")))
end)

io.write(("[lib] %d geçti, %d kaldı\n"):format(results.pass, results.fail))
for _, r in ipairs(results.list) do
	if not r.ok then io.write("  FAIL ", r.name, "\n         ", tostring(r.detail), "\n") end
end
os.exit(results.fail == 0 and 0 or 1)
