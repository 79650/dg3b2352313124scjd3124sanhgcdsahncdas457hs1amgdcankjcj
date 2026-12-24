-- QustahFolderDump: decompiles every script under one folder and writes the folder's tree (values, attributes,
-- children) next to them. Read-only: fires no remote, changes nothing.
-- Change TARGET to dump another folder. Output: workspace/QustahFolderDump/<folder name>/
--   tree.txt          every child with class, value and attributes
--   <path>.lua        one file per ModuleScript / LocalScript (Script: only if the executor can read it)
--   summary.txt       what was saved, what failed (also copied to the clipboard)
local TARGET = game:GetService("ReplicatedStorage"):WaitForChild("alljutsu"):WaitForChild("main")

local me = game:GetService("Players").LocalPlayer
local root = "QustahFolderDump/" .. TARGET.Name

local function clean(text)
	return (tostring(text):gsub(me.Name, "<you>"):gsub(me.DisplayName, "<you>"))
end
local function ensure(path)
	if not (makefolder and isfolder) then return end
	local built = ""
	for part in path:gmatch("[^/]+") do
		built = built == "" and part or (built .. "/" .. part)
		if not isfolder(built) then pcall(makefolder, built) end
	end
end
local function save(name, text)
	if writefile then pcall(writefile, root .. "/" .. name, clean(text)) end
end
ensure(root)

-- the path of an instance under TARGET, as a file name (main.hitdetection -> hitdetection)
local function relative(inst)
	local parts = {}
	while inst and inst ~= TARGET do
		table.insert(parts, 1, (inst.Name:gsub("[^%w%._-]", "_")))
		inst = inst.Parent
	end
	return table.concat(parts, ".")
end

local function describe(inst)
	local text = inst.ClassName
	if inst:IsA("ValueBase") then text = text .. " = " .. tostring(inst.Value) end
	local ok, attributes = pcall(function() return inst:GetAttributes() end)
	if ok and next(attributes) then
		local list = {}
		for key, value in pairs(attributes) do list[#list + 1] = key .. "=" .. tostring(value) end
		table.sort(list)
		text = text .. "  {" .. table.concat(list, ", ") .. "}"
	end
	return text
end

local decompiler = decompile or (syn and syn.decompile)
local tree, saved, failed = {}, 0, {}
local function walk(inst, depth)
	for _, child in ipairs(inst:GetChildren()) do
		tree[#tree + 1] = string.rep("  ", depth) .. child.Name .. "  (" .. describe(child) .. ")"
		if child:IsA("LuaSourceContainer") then
			local source, why
			if decompiler then
				for _ = 1, 3 do -- big modules can time out once
					local ok, result = pcall(decompiler, child)
					if ok and type(result) == "string" and #result > 0 and not result:find("^%-%- ?[Ff]ailed") then source = result break end
					why = ok and tostring(result):sub(1, 120) or tostring(result):sub(1, 120)
					task.wait(0.5)
				end
			end
			-- how much bytecode the client really has: 0 / none means the game never sends this script to players
			local size = "?"
			local getter = getscriptbytecode or dumpstring
			if getter then
				local ok, bytecode = pcall(getter, child)
				size = ok and type(bytecode) == "string" and tostring(#bytecode) or "none"
			end
			if source then
				saved += 1
				save(relative(child) .. ".lua", "-- " .. child:GetFullName() .. " (" .. child.ClassName .. ")\n" .. source)
			else
				failed[#failed + 1] = relative(child) .. " (" .. child.ClassName .. ", bytecode " .. size .. " bytes): " .. tostring(why)
			end
			task.wait()
		end
		walk(child, depth + 1)
	end
end

tree[1] = TARGET:GetFullName() .. "  (" .. TARGET.ClassName .. ")"
walk(TARGET, 1)
save("tree.txt", table.concat(tree, "\n"))

local summary = {
	"QustahFolderDump: " .. TARGET:GetFullName(),
	"scripts decompiled: " .. saved,
	"could not decompile: " .. #failed .. (#failed > 0 and ("\n  " .. table.concat(failed, "\n  ")) or ""),
	decompiler and "" or "(this executor has no decompile function)",
	"files: workspace/" .. root .. "/",
}
local text = clean(table.concat(summary, "\n"))
save("summary.txt", text)
print(text)
local set = setclipboard or toclipboard
if set then pcall(set, text) end
