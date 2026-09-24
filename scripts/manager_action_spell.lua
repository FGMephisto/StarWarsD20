--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

function onInit()
	ActionsManager.registerTargetingHandler("clc", ActionCore.onTargeting);

	ActionsManager.registerModHandler("clc", ActionSpell.modCLC);
	ActionsManager.registerModHandler("concentration", ActionSpell.modConcentration);

	ActionsManager.registerResultHandler("castclc", ActionSpell.onCastCLC);
	ActionsManager.registerResultHandler("clc", ActionSpell.onCLC);
end

function getCLCRoll(rActor, rAction)
	local rRoll = {
		sType = "clc",
		aDice = DiceRollManager.getActorDice({ "d20" }, rActor),
		nMod = rAction.clc or 0,
	};

	rRoll.sDesc = "[CL CHECK";
	if rAction.order and rAction.order > 1 then
		rRoll.sDesc = rRoll.sDesc .. " #" .. rAction.order;
	end
	rRoll.sDesc = rRoll.sDesc .. "] " .. StringManager.capitalizeAll(rAction.label);
	if rAction.sr == "no" then
		rRoll.sDesc = rRoll.sDesc .. " [SR NOT ALLOWED]";
	end
	rRoll.tActionTags = rAction.tActionTags;

	return rRoll;
end

function modCLC(rSource, rTarget, rRoll)
	if rSource then
		local bEffects = false;
		local aAddDice = {};
		local nAddMod = 0;

		-- Get CLC modifier effects
		local tCLCDice, nCLCMod, nCLCCount = EffectManager.getBonusDiceMod(rSource, "CLC", { rTarget = rTarget, tActionTags = rRoll.tActionTags, });
		if nCLCCount > 0 then
			bEffects = true;
			for _,v in ipairs(tCLCDice) do
				table.insert(aAddDice, v);
			end
			nAddMod = nAddMod + nCLCMod;
		end

		-- Get negative levels
		local nNegLevelMod, nNegLevelCount = EffectManager.getBonusMod(rSource, "NLVL");
		if nNegLevelCount > 0 then
			bEffects = true;
			nAddMod = nAddMod - nNegLevelMod;
		end

		if bEffects then
			rRoll.sDesc = StringManager.appendLine(rRoll.sDesc, EffectManager.buildEffectDiceModOutput(aAddDice, nAddMod));
			DiceRollManager.addRollEffectDiceMod(rSource, rRoll, aAddDice, nAddMod);
		end
	end
end
-- modConcentration(rSource, rTarget, rRoll)
function modConcentration(rSource, _, rRoll)
	if rSource then
		local sActionStat = nil;
		local sModStat = string.match(rRoll.sDesc, "%[MOD:(%w+)%]");
		if sModStat then
			sActionStat = DataCommon.ability_stol[sModStat];
		end

		local nBonusStat, nBonusEffects = ActorManagerD20.getAbilityEffectsBonus(rSource, sActionStat);
		if nBonusEffects > 0 then
			rRoll.sDesc = StringManager.appendLine(rRoll.sDesc, EffectManager.buildEffectOutput(nBonusStat));
			rRoll.nMod = rRoll.nMod + nBonusStat;
		end
	end
end

function onCastCLC(rSource, rTarget, rRoll)
	if rTarget then
		local nSR = ActorManager35E.getSpellDefense(rSource, rTarget);
		nSR = nSR + EffectManager.getBonusMod(rTarget, "SR", { rTarget = rSource, tActionTags = rRoll.tActionTags, });

		if nSR > 0 then
			if not string.match(rRoll.sDesc, "%[SR NOT ALLOWED%]") then
				local rRoll = {
					sType = "clc",
					sDesc = rRoll.sDesc,
					aDice = DiceRollManager.getActorDice({ "d20" }, rSource),
					nMod = rRoll.nMod,
					bRemoveOnMiss = rRoll.bRemoveOnMiss,
					tActionTags = rRoll.tActionTags,
				};
				ActionsManager.actionDirect(rSource, "clc", { rRoll }, { { rTarget } });
				return true;
			end
		end
	end
end
function onCLC(rSource, rTarget, rRoll)
	local rMessage = ActionsManager.createActionMessage(rSource, rRoll, { rTarget = rTarget, });

	local nTotal = ActionsManager.total(rRoll);
	local bSRAllowed = not string.match(rRoll.sDesc, "%[SR NOT ALLOWED%]");

	if rTarget then
		if bSRAllowed then
			local nSR = ActorManager35E.getSpellDefense(rSource, rTarget) + EffectManager.getBonusMod(rTarget, "SR", { rTarget = rSource, tActionTags = rRoll.tActionTags, });
			if nSR > 0 then
				if nTotal >= nSR then
					rMessage.text = StringManager.appendLine(rMessage.text, "[SUCCESS]");
				else
					rMessage.text = StringManager.appendLine(rMessage.text, "[FAILURE]");
					if rSource then
						local bRemoveTarget = false;
						if OptionsManager.isOption("RMMT", "on") then
							bRemoveTarget = true;
						elseif rRoll.bRemoveOnMiss then
							bRemoveTarget = true;
						end

						if bRemoveTarget then
							TargetingManager.removeTarget(ActorManager.getCTNodeName(rSource), ActorManager.getCTNodeName(rTarget));
						end
					end
				end
			else
				rMessage.text = StringManager.appendLine(rMessage.text, "[TARGET HAS NO SR]");
			end
		end
	end

	Comm.deliverChatMessage(rMessage);
end

--
--	LEGACY (2026-10)
--

function getSpellCastRoll(rActor, rAction)
	return ActionCast.getRoll(rActor, rAction);
end
