--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

function onInit()
	ActionsManager.registerTargetingHandler("cast", ActionCore.onTargeting);

	ActionsManager.registerResultHandler("cast", ActionCast.onCast);
	ActionsManager.registerResultHandler("spellfailure", ActionCast.onSpellFailure);
end

-- getRoll(rActor, rAction)
function getRoll(_, rAction)
	local rRoll = {
		sType = "cast",
		sDesc = ActionCore.encodeActionText(rAction, "action_cast_tag"),
		aDice = {},
		nMod = 0,
		sActionPath = DB.getPath(rAction.nodeAction),
		tActionTags = rAction.tActionTags,
	};
	return rRoll;
end

function onCast(rSource, rTarget, rRoll)
	local rMessage = ActionsManager.createActionMessage(rSource, rRoll, { sIcon = "action_cast", rTarget = rTarget, });
	Comm.deliverChatMessage(rMessage);

	ActionCast.handleSpellFailure(rSource, rTarget, rRoll);
end

-- handleSpellFailure(rSource, rTarget, rRoll)
function handleSpellFailure(_, _, rRoll)
	if (rRoll.sActionPath or "") == "" then
		return;
	end

	local nodeAction = DB.findNode(rRoll.sActionPath);
	local nodeSpell = DB.getChild(nodeAction, "...");
	local rActor = ActorManager.resolveActor(DB.getChild(nodeSpell, "......."));
	ActionCast.handleSpellFailureConditions(rActor, nodeSpell);
	ActionCast.handleSpellFailureComponents(rActor, nodeSpell);
end
function handleSpellFailureConditions(rActor, nodeSpell)
	if not rActor or not nodeSpell then
		return;
	end

	local tComponents = StringManager.splitByPattern( DB.getValue(nodeSpell, "components", ""):lower(), ",", true);

	if EffectManager.hasCondition(rActor, "Silenced") and StringManager.contains(tComponents, "v") then
		ChatManager.sendMessage(Interface.getString("cast_message_verbalwhilesilenced"), { sIcon = "action_error", rActor = rActor, });
		return;
	end

	local sConcCond;
	if EffectManager.hasCondition(rActor, "Pinned") then
		if StringManager.contains(tComponents, "s") then
			ChatManager.sendMessage(Interface.getString("cast_message_somaticwhilepinned"), { sIcon = "action_error", rActor = rActor, });
			return;
		end
		sConcCond = "Pinned";
	end
	if not sConcCond and EffectManager.hasCondition(rActor, "Entangled") then
		sConcCond = "Entangled";
	end
	if not sConcCond and EffectManager.hasCondition(rActor, "Grappled") then
		sConcCond = "Grappled";
	end
	if sConcCond then
		local sMsg = string.format(Interface.getString("cast_message_needconcentrationcheck"), sConcCond);
		ChatManager.sendMessage(sMsg, { sIcon = "action_warning", rActor = rActor, });
	end
end
function handleSpellFailureComponents(rActor, nodeSpell)
	if not rActor or not nodeSpell then
		return;
	end

	local sComponents = DB.getValue(nodeSpell, "components", "");
	local tComponents = StringManager.splitByPattern(sComponents:lower(), ",", true);

	if StringManager.contains(tComponents, "v") then
		ActionCast.handleSpellFailureVerbal(rActor, nodeSpell);
	end
	if StringManager.contains(tComponents, "s") then
		ActionCast.handleSpellFailureSomatic(rActor, nodeSpell);
	end
end
-- handleSpellFailureVerbal(rActor, nodeSpell)
function handleSpellFailureVerbal(rActor, _)
	local nVerbalSpellFailureChance = 0;
	if EffectManager.hasCondition(rActor, "Deafened") then
		nVerbalSpellFailureChance = 20;
		ChatManager.Message(Interface.getString("cast_message_verbalwhiledeafened"), true, rActor);
	end

	if nVerbalSpellFailureChance > 0 then
		if OptionsManager.isOption("AUTO_SPELL_FAILURE", "auto") then
			ActionCast.performSpellFailureRoll(rActor, nVerbalSpellFailureChance);
		elseif OptionsManager.isOption("AUTO_SPELL_FAILURE", "prompt") then
			local sMsg = string.format(Interface.getString("cast_message_verbal_prompt"), nVerbalSpellFailureChance);
			ChatManager.sendMessage(sMsg, { sIcon = "action_warning", rActor = rActor, });
		end
	end
end
function handleSpellFailureSomatic(rActor, nodeSpell)
	if EffectManager.hasCondition(rActor, "NSF") then
		return;
	end

	local nSomaticSpellFailureChance = 0;
	if ActorManager.isPC(rActor) then
		local nodeSpellClass = DB.getChild(nodeSpell, ".....");
		if nodeSpellClass and (DB.getValue(nodeSpellClass, "powersource", "") == "arcane") then
			local nodeActor = ActorManager.getCreatureNode(rActor);
			nSomaticSpellFailureChance = DB.getValue(nodeActor, "encumbrance.spellfailure", 0);
		end
	end
	nSomaticSpellFailureChance = nSomaticSpellFailureChance + EffectManager.getBonusMod(rActor, "SF");

	if nSomaticSpellFailureChance > 0 then
		if OptionsManager.isOption("AUTO_SPELL_FAILURE", "auto") then
			ActionCast.performSpellFailureRoll(rActor, nSomaticSpellFailureChance);
		elseif OptionsManager.isOption("AUTO_SPELL_FAILURE", "prompt") then
			local sMsg = string.format(Interface.getString("cast_message_somatic_prompt"), nSomaticSpellFailureChance);
			ChatManager.sendMessage(sMsg, { sIcon = "action_warning", rActor = rActor, });
		end
	end
end

function performSpellFailureRoll(rActor, nTarget)
	local rRoll = {
		sType = "spellfailure",
		sDesc = "[SPELL FAILURE CHECK]",
		aDice = { "d100" },
		nTarget = nTarget,
	};
	ActionsManager.actionDirect(rActor, rRoll.sType, { rRoll });
end

function onSpellFailure(rSource, _, rRoll)
	local rMessage = ActionsManager.createActionMessage(rSource, rRoll);
	if rRoll.nTarget then
		rMessage.text = StringManager.append(rMessage.text, string.format("[%d%%]", rRoll.nTarget), " ");
		if rRoll.nTotal > rRoll.nTarget then
			rMessage.icon = "action_save_success";
			rMessage.text = StringManager.appendLine(rMessage.text, "[SUCCESS]");
		else
			rMessage.icon = "action_save_failure";
			rMessage.text = StringManager.appendLine(rMessage.text, "[FAILURE]");
		end
	end
	Comm.deliverChatMessage(rMessage);
end

