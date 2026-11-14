--
-- Smoke Tests for FGU Mock Environment (Star Wars D20)
-- Validates DB tree & relative parent dot navigation, StringManager, SetManager, and XML string loading.
--

local FGUMock = dofile("tests/fgu_mock.lua")
local t = FGUMock.createSuite("fgu_mock")

DB.reset()
local nodeAction = DB.createNode("charsheet.id-00001.spellset.id-00001.spells.id-00001.actions.id-00001")
DB.setValue(nodeAction, "...name", "string", "Force Lightning")
DB.setValue(nodeAction, ".....castertype", "string", "points")

t.assertEqual(DB.getValue(nodeAction, "...name", ""), "Force Lightning", "3-dot grandparent child read")
t.assertEqual(DB.getName(DB.getChild(nodeAction, "..")), "actions", "2-dot parent read")
t.assertEqual(DB.getName(DB.getChild(nodeAction, ".....")), "id-00001", "5-dot spellclass read")
t.assertEqual(DB.getValue(DB.getChild(nodeAction, "....."), "castertype", ""), "points", "castertype read from ancestor")

t.assertEqual(StringManager.appendUnique("fire", "spell"), "fire,spell", "appendUnique appends new tag")
t.assertEqual(StringManager.appendUnique("fire,spell", "spell"), "fire,spell", "appendUnique deduplicates tag")

t.assertEqual(Interface.getString("power_label_spelldmg"), "Bypass DR?", "SW strings XML loaded")

t.finish()
