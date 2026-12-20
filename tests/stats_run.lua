-- The usage stats module (tools/stats.lua) in the mock Roblox: what it sends, what it leaves out, and that it never throws.
-- Usage: texlua stats_run.lua <stats.lua converted to Lua 5.3, with a test address and token filled in> <the same, without them>
local HERE = arg[0]:match("(.*/)") or "./"
package.path = HERE .. "?.lua;" .. package.path
local MODULE, EMPTY = arg[1], arg[2]

local mock = dofile(HERE .. "mock.lua")
local results = { pass = 0, fail = 0, list = {} }
local function check(name, ok, detail)
	if ok then results.pass = results.pass + 1 else results.fail = results.fail + 1 end
	results.list[#results.list + 1] = { name = name, ok = ok, detail = detail }
end
local function load(path) return assert(loadfile(path))() end
local TOKEN = "test-token-0123456789"

local me = mock.player("Me", nil, { silent = true, UserId = 4242 })
mock.PS.__p.LocalPlayer = me
local sent = {}
local failing = false
http_request = function(options)
	if failing then error("network down") end
	sent[#sent + 1] = options
	return { StatusCode = 200 }
end
local function field(body, key) return body:match('"' .. key .. '":"?([^",}]*)') end
local function lastBody() return sent[#sent] and sent[#sent].Body or "" end
local function newWindow(flags, defaults)
	local w = { Flags = flags, Config = { Defaults = defaults or {} }, alive = true, reported = {} }
	function w:ReportError(tag, message) self.reported[#self.reported + 1] = tag .. ": " .. tostring(message) end
	return w
end

-- without an address and token it does nothing at all
do
	local started = load(EMPTY)(newWindow({ a = true }), { Game = "shindo", Version = "v1.00", Started = os.clock() })
	mock.advance(1)
	check("no config: nothing sent", #sent == 0 and started == nil)
end

local Window = newWindow({ a = true, b = false, c = true, ["ui accent"] = true, d = 5, e = "x" }, { c = true })
local ok, result = pcall(load(MODULE), Window, { Game = "shindo", Version = "v1.00", Started = os.clock() - 2.5 })
mock.advance(1)
check("loads without error", ok, tostring(result))
check("one start sent", #sent == 1, #sent)
local body = lastBody()
check("start: address, method and json header", sent[1].Url == "https://stats.test/api/log" and sent[1].Method == "POST"
	and sent[1].Headers["Content-Type"] == "application/json")
check("start: token, UserId and name", body:find(TOKEN, 1, true) and field(body, "uid") == "4242" and field(body, "name") == "Me", body)
check("start: game, version and platform", field(body, "game") == "shindo" and field(body, "ver") == "v1.00" and field(body, "plat") == "pc", body)
check("start: load time measured", tonumber(field(body, "load")) and tonumber(field(body, "load")) >= 2.4, body)
check("start: only the switched-on features", body:find('"feats":%["a"%]') ~= nil, body)
check("start: never sends ip, location or chat", not body:lower():find("ip\"") and not body:find("country") and not body:find("chat"))

mock.advance(301)
check("ping after five minutes", #sent == 2 and field(lastBody(), "t") == "ping", #sent)
Window.Flags.f = true
mock.advance(300)
check("ping carries newly enabled features", lastBody():find('"feats":%["a","f"%]') ~= nil, lastBody())
check("ping uses the same session", field(lastBody(), "sid") == field(body, "sid"))

local before = #sent
Window:ReportError("ESP", "attempt to index nil")
mock.advance(0.1)
check("error is reported", #sent == before + 1 and field(lastBody(), "t") == "error" and lastBody():find("attempt to index nil", 1, true) ~= nil, lastBody())
check("original ReportError still runs", Window.reported[1] == "ESP: attempt to index nil")
for i = 1, 30 do Window:ReportError("Loop", "boom " .. i) end
mock.advance(0.1)
local errorsSent = 0
for _, s in ipairs(sent) do if s.Body:find('"t":"error"', 1, true) then errorsSent = errorsSent + 1 end end
check("at most 20 errors per session", errorsSent == 20, errorsSent)
check("all errors still reach the original handler", #Window.reported == 31, #Window.reported)

failing = true
local ok2, err2 = pcall(function()
	Window:ReportError("X", "while the network is down")
	mock.advance(301)
end)
check("a failing network never throws", ok2, tostring(err2))
failing = false

local count = #sent
Window.alive = false
mock.advance(700)
check("no pings after the window is closed", #sent == count, #sent - count)

-- a phone, an executor without request
mock.UIS.__p.TouchEnabled = true mock.UIS.__p.KeyboardEnabled = false
sent = {}
load(MODULE)(newWindow({}), { Game = "minigames", Version = "v1.00" })
mock.advance(1)
check("touch without keyboard is mobile", field(lastBody(), "plat") == "mobile", lastBody())
http_request = nil request = nil
local none = load(MODULE)(newWindow({}), { Game = "minigames", Version = "v1.00" })
check("no request function: quietly off", none == nil)

io.write(("[stats] %d geçti, %d kaldı\n"):format(results.pass, results.fail))
for _, r in ipairs(results.list) do
	if not r.ok then io.write("  FAIL ", r.name, "\n         ", tostring(r.detail), "\n") end
end
os.exit(results.fail == 0 and 0 or 1)
