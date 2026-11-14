--
-- Unit Tests & Syntax Checks for Imported 3.5E Upstream Fixes
--

local FGUMock = dofile("tests/fgu_mock.lua")
local t = FGUMock.createSuite("upstream_imports")

-- -------------------------------------------------------------
-- 1. Syntax check all ruleset Lua files via loadfile
-- -------------------------------------------------------------
local luaDirs = { "scripts", "campaign/scripts", "ct/scripts", "ps/scripts", "common/scripts", "custom/scripts" }
local nChecked = 0
for _, dir in ipairs(luaDirs) do
	local pipe = io.popen('dir /b "' .. dir .. '\\*.lua" 2>nul')
	if pipe then
		for fname in pipe:lines() do
			local path = dir .. "/" .. fname
			local fn, err = loadfile(path)
			t.assertTrue(fn ~= nil, "Lua syntax valid: " .. path .. (err and (" (" .. err .. ")") or ""))
			nChecked = nChecked + 1
		end
		pipe:close()
	end
end
t.assertTrue(nChecked > 0, "Verified at least one ruleset Lua file")

-- Load modules under test
FGUMock.loadScript("ActionDamage", "scripts/manager_action_damage.lua")
FGUMock.loadScript("CombatManager2", "scripts/manager_combat2.lua")
FGUMock.loadScript("ActionSpellSave", "scripts/manager_action_spell_save.lua")
FGUMock.loadScript("ActorManager35E", "scripts/manager_actor_35E.lua")
FGUMock.loadScript("ActionAttack", "scripts/manager_action_attack_sw.lua")
FGUMock.loadScript("SpellManager", "scripts/manager_spell_sw.lua")

-- -------------------------------------------------------------
-- 2. ActionDamage: stabilization loss ignores effects
-- -------------------------------------------------------------
ActionHealthD20._lastApply = nil
ActionDamage.applyFailedStabilization({ sName = "Luke" }, true)
t.assertTrue(ActionHealthD20._lastApply ~= nil, "applyFailedStabilization called ActionHealthD20.apply")
t.assertEqual(ActionHealthD20._lastApply.rRoll.bIgnoreEffects, true, "stabilization sets bIgnoreEffects = true")
t.assertEqual(ActionHealthD20._lastApply.rRoll.nTotal, 1, "stabilization deals 1 damage")

-- -------------------------------------------------------------
-- 3. CombatManager2: Combat Reflexes AoO & non-PF precision immunity
-- -------------------------------------------------------------
DB.reset()
local nodeCT = DB.createNode("combattracker.list.id-00001")
local rActorCR = { sCreatureNode = "charsheet.id-00001", sCTNode = "combattracker.list.id-00001", sType = "pc" }
local origHasRollFeat = ActorManager35E.hasRollFeat
local origGetAbilityBonus = ActorManager35E.getAbilityBonus
ActorManager35E.hasRollFeat = function(_, s) return s == "Combat Reflexes" end
ActorManager35E.getAbilityBonus = function() return 2 end
CombatManager2.resetAoO(rActorCR)
t.assertEqual(DB.getValue(nodeCT, "aoomax", 0), 3, "Combat Reflexes grants 1 + Dex mod (3)")

ActorManager35E.getAbilityBonus = function() return -2 end
CombatManager2.resetAoO(rActorCR)
t.assertEqual(DB.getValue(nodeCT, "aoomax", 0), 1, "Combat Reflexes minimum aoomax is 1")
ActorManager35E.hasRollFeat = origHasRollFeat
ActorManager35E.getAbilityBonus = origGetAbilityBonus

DB.reset()
local nodeNPC = DB.createNode("npc.id-00001")
DB.setValue(nodeNPC, "type", "string", "Medium Construct")
local nodeNPCCT = DB.createNode("combattracker.list.id-00002")
CombatManager2.onNPCPostAdd({ nodeRecord = nodeNPC, nodeCT = nodeNPCCT })
local bFoundCritImmune = false
local bFoundPrecImmune = false
for _, eff in ipairs(DB.getChildList(nodeNPCCT, "effects")) do
	local sLabel = DB.getValue(eff, "label", "")
	if sLabel:find("IMMUNE: critical", 1, true) then bFoundCritImmune = true end
	if sLabel:find("IMMUNE: precision", 1, true) then bFoundPrecImmune = true end
end
t.assertTrue(bFoundCritImmune, "Construct NPC gains IMMUNE: critical")
t.assertTrue(bFoundPrecImmune, "Construct NPC gains IMMUNE: precision in 3.5E mode")

-- -------------------------------------------------------------
-- 4. ActionSpellSave: DC effects applied in modSaveVs, not getSaveVsRoll
-- -------------------------------------------------------------
local origGetBonusDiceMod = EffectManager.getBonusDiceMod
local origAbilityEff = ActorManagerD20.getAbilityEffectsBonus
EffectManager.getBonusDiceMod = function(_, sTag)
	if sTag == "DC" then return { "d4" }, 2, 1 end
	return {}, 0, 0
end
ActorManagerD20.getAbilityEffectsBonus = function() return 1, 1 end

local rSaveRoll = ActionSpellSave.getSaveVsRoll({ sName = "Caster" }, {
	label = "Force Push",
	save = "fortitude",
	savemod = 15,
	dcstat = "wisdom",
})
t.assertEqual(rSaveRoll.nMod, 15, "getSaveVsRoll does not pre-add DC effect modifier")

ActionSpellSave.modSaveVs({ sName = "Caster" }, { sName = "Target" }, rSaveRoll)
t.assertEqual(rSaveRoll.bEffects, true, "modSaveVs marks bEffects = true")
t.assertEqual(rSaveRoll.nEffectMod, 3, "modSaveVs combines ability (1) and DC (2) effect modifiers")
t.assertEqual(rSaveRoll.tEffectDice[1], "d4", "modSaveVs collects DC bonus dice")

Comm._lastOOB = nil
t.assertTrue(ActionSpellSave.onCastSaveVs({ sName = "Caster" }, { sName = "Target" }, rSaveRoll), "onCastSaveVs dispatches valid [FORT DC N]")
t.assertTrue(Comm._lastOOB ~= nil and Comm._lastOOB.type == ActionSpellSave.OOB_MSGTYPE_APPLYSAVEVS, "onCastSaveVs sends applysavevs OOB")

EffectManager.getBonusDiceMod = origGetBonusDiceMod
ActorManagerD20.getAbilityEffectsBonus = origAbilityEff

-- -------------------------------------------------------------
-- 5. ActorManager35E: NOINVISIBLE concealment & prefix hasFeat
-- -------------------------------------------------------------
DB.reset()
local nodePC = DB.createNode("charsheet.id-00001")
local nodeFeatList = DB.createChild(nodePC, "featlist")
local nodeFeat = DB.createChild(nodeFeatList, "id-00001")
DB.setValue(nodeFeat, "name", "string", "Weapon Focus (lightsaber)")
local nodeEnemy = DB.createNode("npc.id-00001")
DB.setValue(nodeEnemy, "feats", "string", "Power Attack, Weapon Focus (blaster pistol)")

t.assertTrue(ActorManager35E.hasPCFeat(nodePC, "Weapon Focus"), "hasPCFeat matches parenthetical feat prefix")
t.assertTrue(ActorManager35E.hasNPCFeat(nodeEnemy, "Weapon Focus"), "hasNPCFeat matches parenthetical feat prefix")

local origHasCond = EffectManager.hasCondition
EffectManager.hasCondition = function(rActor, sCond)
	if rActor and rActor.sName == "InvisibleTarget" then
		return sCond == "Invisible"
	elseif rActor and rActor.sName == "NegatedTarget" then
		return sCond == "Invisible" or sCond == "NOINVISIBLE"
	end
	return false
end
local rAttacker = { sName = "Attacker", sType = "pc", sCreatureNode = "charsheet.id-00001", sCTNode = "combattracker.list.id-00001" }
local rInvisDef = { sName = "InvisibleTarget", sType = "npc", sCreatureNode = "npc.id-00001", sCTNode = "combattracker.list.id-00002" }
local rNegDef = { sName = "NegatedTarget", sType = "npc", sCreatureNode = "npc.id-00001", sCTNode = "combattracker.list.id-00003" }
local rDefRoll1 = { sType = "attack", sDesc = "[ATTACK (M)]" }
ActorManager35E.getDefenseValue(rAttacker, rInvisDef, rDefRoll1)
t.assertEqual(rDefRoll1.nMissChance, 50, "Invisible defender grants 50% miss chance")
local rDefRoll2 = { sType = "attack", sDesc = "[ATTACK (M)]" }
ActorManager35E.getDefenseValue(rAttacker, rNegDef, rDefRoll2)
t.assertEqual(rDefRoll2.nMissChance, 0, "NOINVISIBLE suppresses Invisible defender concealment")

-- -------------------------------------------------------------
-- 6. ActionAttack: NOINVISIBLE on attacker & 3.5E grapple nat 20/1
-- -------------------------------------------------------------
EffectManager.hasCondition = function(rActor, sCond)
	if rActor and rActor.sName == "InvisAttacker" then
		return sCond == "Invisible"
	elseif rActor and rActor.sName == "NegInvisAttacker" then
		return sCond == "Invisible" or sCond == "NOINVISIBLE"
	end
	return false
end
local rAtkRoll1 = { sType = "attack", sDesc = "[ATTACK (M)]", sRange = "M", aDice = { "d20" }, nMod = 0 }
ActionAttack.modAttack({ sName = "InvisAttacker", sType = "pc" }, rAttacker, rAtkRoll1)
t.assertTrue(rAtkRoll1.sDesc:find("%[CA%]") ~= nil, "Invisible attacker gets [CA]")

local rAtkRoll2 = { sType = "attack", sDesc = "[ATTACK (M)]", sRange = "M", aDice = { "d20" }, nMod = 0 }
ActionAttack.modAttack({ sName = "NegInvisAttacker", sType = "pc" }, rAttacker, rAtkRoll2)
t.assertTrue(rAtkRoll2.sDesc:find("%[CA%]") == nil, "NOINVISIBLE suppresses Invisible attacker [CA]")
EffectManager.hasCondition = origHasCond

-- Grapple nat 20 in 3.5E should compare against defense rather than auto-hit
local origGetDef = ActorManager35E.getDefenseValue
ActorManager35E.getDefenseValue = function() return 30, 0, 0, 0 end
local rGrappleNat20 = {
	sType = "grapple",
	sDesc = "[CM]",
	aDice = { { result = 20 } },
	nTotal = 25,
}
ActionAttack.onAttack(rAttacker, rInvisDef, rGrappleNat20)
t.assertEqual(rGrappleNat20.sResult, "miss", "3.5E grapple nat 20 still misses if total < defense")

local rGrappleNat1 = {
	sType = "grapple",
	sDesc = "[CM]",
	aDice = { { result = 1 } },
	nTotal = 35,
}
ActionAttack.onAttack(rAttacker, rInvisDef, rGrappleNat1)
t.assertEqual(rGrappleNat1.sResult, "hit", "3.5E grapple nat 1 still hits if total >= defense")
ActorManager35E.getDefenseValue = origGetDef

-- -------------------------------------------------------------
-- 7. SpellManager: getActionSaveDC on effect node, SW hierarchy, upstream bSpell
-- -------------------------------------------------------------
DB.reset()
local nodeChar = DB.createNode("charsheet.id-00001")
DB.setValue(nodeChar, "level", "number", 8)
local nodeSpellClass = DB.createNode("charsheet.id-00001.spellset.id-00001")
DB.setValue(nodeSpellClass, "castertype", "string", "points")
DB.setValue(nodeSpellClass, "dc.ability", "string", "wisdom")
DB.setValue(nodeSpellClass, "dc.misc", "number", 1)

local nodePower = DB.createNode("charsheet.id-00001.spellset.id-00001.spells.id-00001")
DB.setValue(nodePower, "name", "string", "Force Strike")
DB.setValue(nodePower, "school", "string", "Alter (Force, Telekinesis)")

local nodeCast = DB.createNode("charsheet.id-00001.spellset.id-00001.spells.id-00001.actions.id-00001")
DB.setValue(nodeCast, "type", "string", "cast")
DB.setValue(nodeCast, "savedctype", "string", "halflevel")
DB.setValue(nodeCast, "savedcmod", "number", 2)

local nodeEffect = DB.createNode("charsheet.id-00001.spellset.id-00001.spells.id-00001.actions.id-00002")
DB.setValue(nodeEffect, "type", "string", "effect")
DB.setValue(nodeEffect, "label", "string", "Prone")

local nodeDamageNoDR = DB.createNode("charsheet.id-00001.spellset.id-00001.spells.id-00001.actions.id-00003")
DB.setValue(nodeDamageNoDR, "type", "string", "damage")
DB.setValue(nodeDamageNoDR, "dmgnotspell", "number", 1)
local nodeDmgList = DB.createNode("charsheet.id-00001.spellset.id-00001.spells.id-00001.actions.id-00003.damagelist.id-00001")
DB.setValue(nodeDmgList, "dice", "dice", { "d6" })
DB.setValue(nodeDmgList, "type", "string", "bludgeoning")

ActorManager35E.getAbilityBonus = function() return 3 end
-- Expected DC = 10 + 3 (ability) + 1 (dc.misc) + 4 (half of level 8) + 2 (savedcmod) = 20
t.assertEqual(SpellManager.getActionSaveDC(nodeEffect), 20, "getActionSaveDC resolves sibling cast action from effect node (SW halflevel)")
t.assertEqual(SpellManager.isActorSpellAction(nodeEffect), true, "isActorSpellAction detects spells list")

ActionsManager._lastPerformMulti = nil
SpellManager.onSpellAction(nil, nodeDamageNoDR)
t.assertTrue(ActionsManager._lastPerformMulti ~= nil, "onSpellAction dispatches damage roll")
local rDispatchedRoll = ActionsManager._lastPerformMulti.rRolls[1]
t.assertEqual(rDispatchedRoll.bSpell, true, "upstream bSpell stays true for points castertype even when dmgnotspell=1")
t.assertEqual(rDispatchedRoll.clauses[1].dmgtype, "bludgeoning", "dmgnotspell=1 omits 'spell' dmgtype so DR applies")
t.assertContains(rDispatchedRoll.tActionTags, "spell", "tActionTags includes 'spell'")
t.assertContains(rDispatchedRoll.tActionTags, "alter", "tActionTags includes parsed school")
t.assertContains(rDispatchedRoll.tActionTags, "telekinesis", "tActionTags includes comma-separated school trait")
t.assertContains(rDispatchedRoll.tActionTags, "bludgeoning", "tActionTags includes damage type")
t.assertContains(rDispatchedRoll.tActionTags, "prone", "tActionTags includes effect condition")

t.finish()
