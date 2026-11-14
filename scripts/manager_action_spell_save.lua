--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

OOB_MSGTYPE_APPLYSAVEVS = "applysavevs";

function onInit()
	OOBManager.registerOOBMsgHandler(ActionSpellSave.OOB_MSGTYPE_APPLYSAVEVS, ActionSpellSave.handleApplySaveVs);

	ActionsManager.registerTargetingHandler("spellsave", ActionCore.onTargeting);

	ActionsManager.registerModHandler("castsave", ActionSpellSave.modSaveVs);
	ActionsManager.registerModHandler("spellsave", ActionSpellSave.modSaveVs);

	ActionsManager.registerResultHandler("castsave", ActionSpellSave.onCastSaveVs);
	ActionsManager.registerResultHandler("spellsave", ActionSpellSave.onSpellSaveVs);
end

function notifyApplySaveVs(rSource, rTarget, rRoll)
	local msgOOB = UtilityManager.encodeRollToOOB(rRoll);
	msgOOB.type = ActionSpellSave.OOB_MSGTYPE_APPLYSAVEVS;
	msgOOB.sSourceNode = ActorManager.getCreatureNodeName(rSource);
	msgOOB.sTargetNode = ActorManager.getCreatureNodeName(rTarget);
	Comm.deliverOOBMessage(msgOOB, "");
end
function handleApplySaveVs(msgOOB)
	local rSource = ActorManager.resolveActor(msgOOB.sSourceNode);
	local rTarget = ActorManager.resolveActor(msgOOB.sTargetNode);
	local rSaveVsRoll = UtilityManager.decodeRollFromOOB(msgOOB);
	ActionSpellSave.performSaveVsRoll(rSource, rTarget, rSaveVsRoll);
end
function performSaveVsRoll(rSource, rTarget, rSaveVsRoll)
	if not rSaveVsRoll then
		return;
	end
	local sSaveShort,_ = (rSaveVsRoll.sDesc or ""):match("%[(%w+) DC (%d+)%]");
	if not sSaveShort then
		return;
	end
	local sSave = DataCommon.save_stol[sSaveShort];
	if not sSave then
		return;
	end

	local rRoll = ActionSave.getRoll(rTarget, sSave);
	rRoll.bVsSave = true;
	rRoll.sSaveDesc = rSaveVsRoll.sDesc;
	rRoll.bSecret = rSaveVsRoll.bSecret;
	rRoll.nTarget = rSaveVsRoll.nMod;
	rRoll.bRemoveOnMiss = rSaveVsRoll.bRemoveOnMiss;
	rRoll.tActionTags = rSaveVsRoll.tActionTags;

	-- Legacy (2026-08)
	rRoll.sSource = ActorManager.getCTNodeName(rSource);

	ActionsManager.performAction(nil, rTarget, rRoll);
end

function getSaveVsRoll(rActor, rAction)
	local rRoll = {
		sType = "spellsave",
		sDesc = ActionCore.encodeActionText(rAction, "action_savevs_tag"),
		aDice = {},
		nMod = (rAction.savemod or 0),
		tActionTags = rAction.tActionTags,
	};

	if rAction.save == "fortitude" then
		rRoll.sDesc = StringManager.appendLine(rRoll.sDesc, string.format("[FORT DC %d]", rAction.savemod));
	elseif rAction.save == "reflex" then
		rRoll.sDesc = StringManager.appendLine(rRoll.sDesc, string.format("[REF DC %d]", rAction.savemod));
	elseif rAction.save == "will" then
		rRoll.sDesc = StringManager.appendLine(rRoll.sDesc, string.format("[WILL DC %d]", rAction.savemod));
	end

	if rAction.dcstat then
		local sAbilityEffect = DataCommon.ability_ltos[rAction.dcstat];
		if sAbilityEffect then
			rRoll.sDesc = StringManager.appendLine(rRoll.sDesc, string.format("[MOD:%s]", sAbilityEffect));
		end
	end
	if rAction.onmissdamage == "half" then
		rRoll.sDesc = StringManager.appendLine(rRoll.sDesc, "[HALF ON SAVE]");
	end

	return rRoll;
end

function modSaveVs(rSource, rTarget, rRoll)
	if rSource then
		local sActionStat = DataCommon.ability_stol[rRoll.sDesc:match("%[MOD:(%w+)%]") or ""];
		local nEffectMod, nEffectCount = ActorManagerD20.getAbilityEffectsBonus(rSource, sActionStat);
		ActionCore.applyModRollEffect(rRoll, nil, nEffectMod, nEffectCount);

		ActionCore.applyModRollEffectBonusDiceMod(rSource, rRoll, "DC", { rTarget = rTarget, tActionTags = rRoll.tActionTags, });
	end
end

function onCastSaveVs(rSource, rTarget, rRoll)
	if rTarget then
		local sSave = DataCommon.save_stol[rRoll.sDesc:match("%[(%w+) DC %d+%]") or ""];
		if sSave then
			ActionSpellSave.notifyApplySaveVs(rSource, rTarget, rRoll);
			return true;
		end
	end

	return false;
end
function onSpellSaveVs(rSource, rTarget, rRoll)
	if ActionSpellSave.onCastSaveVs(rSource, rTarget, rRoll) then
		return;
	end

	local rMessage = ActionsManager.createActionMessage(rSource, rRoll);
	Comm.deliverChatMessage(rMessage);
end
