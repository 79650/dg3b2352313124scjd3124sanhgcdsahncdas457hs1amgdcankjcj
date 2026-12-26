-- Example state for tests/photo.sh: a few features on, and the window's opening animation over.
local mock = ...
local window
for _, w in pairs(mock.genv.__QustahUIWindows or {}) do window = w end
for _, flag in ipairs({ "sa_enabled", "sa_vischeck", "esp_enabled", "mv_run", "sh_blockregen", "mc_perfectblock" }) do
	pcall(window.SetFlag, window, flag, true)
end
mock.advance(8)
