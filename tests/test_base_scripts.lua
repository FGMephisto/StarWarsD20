--
-- Smoke Tests for all global scripts declared in base.xml (Star Wars D20)
-- Verifies every active <script> loads without top-level errors and completes onInit() cleanly.
--

local FGUMock = dofile("tests/fgu_mock.lua")
local t = FGUMock.createSuite("base_scripts")

local f = assert(io.open("base.xml", "rb"), "Could not open base.xml")
local sXml = f:read("*a")
f:close()

-- Strip XML comments so commented-out scripts are not loaded
local sStripped = sXml:gsub("<!%-%-.-%-%->", "")

local tScripts = {}
for sTag in sStripped:gmatch("<script%s+([^>]-)/?>") do
	local sName = sTag:match('name="([^"]+)"')
	local sFile = sTag:match('file="([^"]+)"')
	if sName and sFile then
		table.insert(tScripts, { name = sName, file = sFile })
	end
end

t.assertEqual(#tScripts, 27, "base.xml global script count")

for _, rScript in ipairs(tScripts) do
	local ok, err = pcall(FGUMock.loadScript, rScript.name, rScript.file)
	t.assertTrue(ok, string.format("load %s (%s): %s", rScript.name, rScript.file, tostring(err)))
end

for _, rScript in ipairs(tScripts) do
	local env = _G[rScript.name]
	if type(env) == "table" and type(env.onInit) == "function" then
		local ok, err = pcall(env.onInit)
		t.assertTrue(ok, string.format("onInit %s: %s", rScript.name, tostring(err)))
	end
end

t.finish()
