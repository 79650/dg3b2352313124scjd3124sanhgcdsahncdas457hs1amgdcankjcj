-- SNAP_PREP for tests/snap.sh: the dock on the right (DockSide "Right"), the layout the visual test checks besides
-- the default sidebar one (page names in the title row or in the row over the cards, the floating dock)
local mock = ...
for _, window in pairs(mock.genv.__QustahUIWindows or {}) do
	window:SetDockSide("Right")
end
