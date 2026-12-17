--
-- FGU Mock Environment for Standalone LuaJIT Testing (Star Wars D20)
-- Simulates core Fantasy Grounds Unity APIs for running ruleset unit tests offline.
--

local FGUMock = {
	verbose = false,
}

-- -------------------------------------------------------------
-- Session & User Mocks
-- -------------------------------------------------------------
Session = {
	IsHost = true,
	UserName = "GM",
}

User = {
	isHost = function() return Session.IsHost end,
	getUsername = function() return Session.UserName end,
}

-- -------------------------------------------------------------
-- Debug Mocks
-- -------------------------------------------------------------
Debug = {
	console = function(...)
		if FGUMock.verbose then
			print("[Debug.console]", ...)
		end
	end,
	chat = function(...)
		if FGUMock.verbose then
			print("[Debug.chat]", ...)
		end
	end,
}

-- -------------------------------------------------------------
-- SetManager & StringManager Mocks (matching CoreRPG behavior)
-- -------------------------------------------------------------
SetManager = {}
function SetManager.new(tInitial)
	local set = { _items = {}, _order = {} }
	function set:add(v)
		if v ~= nil and not self._items[v] then
			self._items[v] = true
			table.insert(self._order, v)
		end
	end
	function set:toarray()
		local out = {}
		for _, v in ipairs(self._order) do
			table.insert(out, v)
		end
		return out
	end
	if type(tInitial) == "table" then
		for _, v in ipairs(tInitial) do
			set:add(v)
		end
	end
	return set
end
function SetManager.isSet(v)
	return type(v) == "table" and type(v._items) == "table" and type(v._order) == "table"
end
function SetManager.add(set, v)
	if set and set.add then
		set:add(v)
	end
end
function SetManager.union(setA, vB)
	local out = SetManager.new(setA and setA:toarray() or {})
	if SetManager.isSet(vB) then
		for _, v in ipairs(vB:toarray()) do
			out:add(v)
		end
	elseif type(vB) == "table" then
		for _, v in ipairs(vB) do
			out:add(v)
		end
	elseif vB ~= nil then
		out:add(vB)
	end
	return out
end
function SetManager.concat(set, sSep)
	if not set then return "" end
	return table.concat(set:toarray(), sSep or ",")
end

StringManager = {
	isBlank = function(s)
		return s == nil or tostring(s):match("^%s*$") ~= nil
	end,
	capitalize = function(s)
		if not s or s == "" then return "" end
		return s:sub(1, 1):upper() .. s:sub(2)
	end,
	capitalizeAll = function(s)
		if not s or s == "" then return "" end
		return (s:gsub("(%a)([%w_']*)", function(first, rest) return first:upper() .. rest end))
	end,
	titleCase = function(s)
		if not s or s == "" then return "" end
		return (s:gsub("(%a)([%w_']*)", function(first, rest) return first:upper() .. rest:lower() end))
	end,
	simplify = function(s)
		if not s then return "" end
		return s:gsub("[%(%)%.%+%-%*%?,:''/-]", ""):gsub("%s", ""):lower()
	end,
	trim = function(s)
		if not s then return "" end
		return (s:gsub("^%s*(.-)%s*$", "%1"))
	end,
	strip = function(s, sChars)
		if not s then return "" end
		local pattern = "[" .. (sChars or "%s") .. "]"
		return (s:gsub(pattern, ""))
	end,
	append = function(s, vAppend, sSeparator)
		if not vAppend or vAppend == "" then return s or "" end
		if not s or s == "" then return tostring(vAppend) end
		return s .. (sSeparator or " ") .. tostring(vAppend)
	end,
	appendLine = function(s, vAppend)
		return StringManager.append(s, vAppend, "\r")
	end,
	appendUnique = function(s, vAppend, sSeparator)
		local sep = sSeparator or ","
		if type(vAppend) == "table" then
			return SetManager.concat(SetManager.union(SetManager.new(StringManager.split(s, sep, true)), vAppend), sep)
		end
		if StringManager.isBlank(vAppend) then
			return s or ""
		end
		return SetManager.concat(SetManager.union(SetManager.new(StringManager.split(s, sep, true)), vAppend), sep)
	end,
	split = function(s, sDelimiter, bTrim)
		local t = {}
		if not s or s == "" then return t end
		local delim = sDelimiter or ","
		local pattern = string.format("([^%s]+)", delim)
		for match in s:gmatch(pattern) do
			if bTrim then
				match = StringManager.trim(match)
			end
			if match ~= "" then
				table.insert(t, match)
			end
		end
		return t
	end,
	splitByPattern = function(s, sPattern, bTrim)
		local t = {}
		if not s or s == "" then return t end
		local pattern = string.format("([^%s]+)", sPattern or ",")
		for match in s:gmatch(pattern) do
			if bTrim then
				match = StringManager.trim(match)
			end
			if match ~= "" then
				table.insert(t, match)
			end
		end
		return t
	end,
	parseWords = function(s)
		local t = {}
		if not s then return t end
		for w in s:gmatch("%S+") do
			table.insert(t, w)
		end
		return t
	end,
	isWord = function(sWord, vTarget)
		if not sWord then return false end
		local sLower = sWord:lower()
		if type(vTarget) == "table" then
			return StringManager.contains(vTarget, sLower)
		end
		return sLower == tostring(vTarget):lower()
	end,
	isNumberString = function(s)
		if not s then return false end
		return tonumber(s) ~= nil
	end,
	contains = function(t, val)
		if not t then return false end
		for _, v in pairs(t) do
			if v == val then return true end
		end
		return false
	end,
	evalDiceString = function(s)
		return 1
	end,
	convertDiceToString = function(aDice, nMod, bSign)
		local s = ""
		if aDice and #aDice > 0 then
			s = table.concat(aDice, "+")
		end
		if nMod and nMod ~= 0 then
			if s ~= "" then
				s = s .. (nMod > 0 and ("+" .. nMod) or tostring(nMod))
			elseif bSign then
				s = string.format("%+d", nMod)
			else
				s = tostring(nMod)
			end
		end
		return s
	end,
}

-- -------------------------------------------------------------
-- In-Memory DB Node & DB API Mock (supports FGU relative dots: .., ..., ...name)
-- -------------------------------------------------------------
local Node = {}
Node.__index = Node

function Node.new(name, path, parent)
	local self = setmetatable({}, Node)
	self._name = name or "root"
	self._path = path or ""
	self._parent = parent
	self._value = nil
	self._type = nil
	self._children = {}
	return self
end

function Node:getName() return self._name end
function Node:getNodeName() return self._name end
function Node:getPath() return self._path end
function Node:getParent() return self._parent end
function Node:getValue() return self._value end
function Node:setValue(v) self._value = v end
function Node:getType() return self._type or "node" end

function Node:getChild(sChildName)
	if not sChildName or sChildName == "" then
		return self
	end
	local curr = self
	local sRemaining = sChildName
	-- Leading dots: 1 dot = self, N dots (N >= 2) = walk (N - 1) parents up
	local sDots, sRest = sChildName:match("^(%.+)(.*)$")
	if sDots then
		local nUp = #sDots - 1
		for _ = 1, nUp do
			if not curr._parent then
				return nil
			end
			curr = curr._parent
		end
		sRemaining = sRest
	end
	if not sRemaining or sRemaining == "" then
		return curr
	end
	for part in sRemaining:gmatch("[^%.]+") do
		if not curr._children then
			return nil
		end
		curr = curr._children[part]
		if not curr then
			return nil
		end
	end
	return curr
end

function Node:getChildren()
	return self._children or {}
end

function Node:getChildList(sChildPath)
	local target = self
	if sChildPath and sChildPath ~= "" then
		target = self:getChild(sChildPath)
	end
	if not target or not target._children then
		return {}
	end
	local list = {}
	for _, child in pairs(target._children) do
		table.insert(list, child)
	end
	table.sort(list, function(a, b) return a._name < b._name end)
	return list
end

function Node:getChildCount(sChildPath)
	return #self:getChildList(sChildPath)
end

local _autoIdCounter = 0
function Node:createChild(sChildName, sType)
	if not sChildName or sChildName == "" then
		_autoIdCounter = _autoIdCounter + 1
		sChildName = string.format("id-%05d", _autoIdCounter)
	end
	local curr = self
	local sRemaining = sChildName
	local sDots, sRest = sChildName:match("^(%.+)(.*)$")
	if sDots then
		local nUp = #sDots - 1
		for _ = 1, nUp do
			if not curr._parent then
				return nil
			end
			curr = curr._parent
		end
		sRemaining = sRest
		if not sRemaining or sRemaining == "" then
			return curr
		end
	end
	if sRemaining:find("%.") then
		local parts = {}
		for part in sRemaining:gmatch("[^%.]+") do
			table.insert(parts, part)
		end
		for i, part in ipairs(parts) do
			local childType = (i == #parts) and sType or "node"
			curr = curr:createChild(part, childType)
		end
		return curr
	end
	if not curr._children[sRemaining] then
		local childPath = curr._path == "" and sRemaining or (curr._path .. "." .. sRemaining)
		local child = Node.new(sRemaining, childPath, curr)
		child._type = sType or "node"
		curr._children[sRemaining] = child
	end
	return curr._children[sRemaining]
end

function Node:delete()
	if self._parent then
		self._parent._children[self._name] = nil
	end
end

DB = {
	_root = Node.new("root", ""),

	getRoot = function()
		return DB._root
	end,

	reset = function()
		DB._root = Node.new("root", "")
		_autoIdCounter = 0
	end,

	findNode = function(sPath)
		if type(sPath) == "table" then return sPath end
		if not sPath or sPath == "" then return DB._root end
		return DB._root:getChild(sPath)
	end,

	createNode = function(sPath)
		if not sPath or sPath == "" then return DB._root end
		local curr = DB._root
		for part in sPath:gmatch("[^%.]+") do
			curr = curr:createChild(part)
		end
		return curr
	end,

	createChild = function(node, sChildName, sType)
		if not node then return nil end
		return node:createChild(sChildName, sType)
	end,

	getParent = function(nodeOrPath)
		local node = type(nodeOrPath) == "string" and DB.findNode(nodeOrPath) or nodeOrPath
		if not node then return nil end
		return node._parent
	end,

	getPath = function(node)
		if not node then return "" end
		if type(node) == "string" then return node end
		if type(node) == "table" and node._path then return node._path end
		return ""
	end,

	getName = function(node)
		if not node then return "" end
		if type(node) == "string" then return node:match("([^%.]+)$") or node end
		if type(node) == "table" and node._name then return node._name end
		return ""
	end,

	getChild = function(node, sChildName)
		if not node then return nil end
		if type(node) == "string" then
			node = DB.findNode(node)
			if not node then return nil end
		end
		return node:getChild(sChildName)
	end,

	getChildren = function(node, sChildName)
		if not node then return {} end
		if sChildName then
			local target = DB.getChild(node, sChildName)
			return target and target:getChildren() or {}
		end
		return node:getChildren()
	end,

	getChildList = function(nodeOrPath, sChildPath)
		local target = type(nodeOrPath) == "string" and DB.findNode(nodeOrPath) or nodeOrPath
		if not target then return {} end
		return target:getChildList(sChildPath)
	end,

	getChildCount = function(nodeOrPath, sChildPath)
		return #DB.getChildList(nodeOrPath, sChildPath)
	end,

	getValue = function(nodeOrPath, sChildName, vDefault)
		if not nodeOrPath then
			if type(sChildName) == "string" and vDefault ~= nil then
				return vDefault
			end
			return vDefault
		end
		if type(nodeOrPath) == "string" then
			local node = DB.findNode(nodeOrPath)
			if not node or node:getValue() == nil then
				return sChildName
			end
			return node:getValue()
		end
		local target = nodeOrPath
		if sChildName and sChildName ~= "" then
			target = DB.getChild(nodeOrPath, sChildName)
		end
		if not target or target:getValue() == nil then
			return vDefault
		end
		return target:getValue()
	end,

	setValue = function(nodeOrPath, sChildOrType, sTypeOrVal, vVal)
		if not nodeOrPath then return end
		if type(nodeOrPath) == "string" then
			local node = DB.createNode(nodeOrPath)
			node._type = sChildOrType
			node:setValue(sTypeOrVal)
			return
		end
		local target = nodeOrPath
		if sChildOrType and sChildOrType ~= "" then
			target = DB.getChild(nodeOrPath, sChildOrType)
			if not target then
				target = nodeOrPath:createChild(sChildOrType, sTypeOrVal)
			end
		end
		target._type = sTypeOrVal
		target:setValue(vVal)
	end,

	addHandler = function() end,
	removeHandler = function() end,
	addEventHandler = function() end,
	getRulesetVersion = function() return 0, 0, {}, {} end,
	deleteChildren = function(nodeOrPath)
		local target = type(nodeOrPath) == "string" and DB.findNode(nodeOrPath) or nodeOrPath
		if target and target._children then
			target._children = {}
		end
	end,
	deleteNode = function(nodeOrPath)
		local target = type(nodeOrPath) == "string" and DB.findNode(nodeOrPath) or nodeOrPath
		if target and target.delete then
			target:delete()
		end
	end,
}

-- -------------------------------------------------------------
-- Common FGU & CoreRPG Manager Mocks
-- -------------------------------------------------------------
UtilityManager = {
	getNodeSortedChildren = function(node, sChildPath)
		return DB.getChildList(node, sChildPath)
	end,
	encodeRollToOOB = function(rRoll)
		local copy = {}
		for k, v in pairs(rRoll or {}) do
			copy[k] = v
		end
		return copy
	end,
	decodeRollFromOOB = function(msgOOB)
		return msgOOB
	end,
}

OOBManager = {
	registerOOBMsgHandler = function() end,
	notifyHost = function() end,
}

Interface = {
	_strings = {},
	getString = function(sKey)
		return Interface._strings[sKey] or sKey
	end,
	setString = function(sKey, sVal)
		Interface._strings[sKey] = sVal
	end,
	loadStrings = function(sPath)
		local f = io.open(sPath, "r")
		if not f then return false end
		local s = f:read("*a")
		f:close()
		for k, v in s:gmatch('<string%s+name="([^"]+)">([^<]*)</string>') do
			Interface._strings[k] = v
		end
		return true
	end,
}
Interface.loadStrings("strings/strings_35e.xml")
Interface.loadStrings("strings/strings_sw.xml")

Comm = {
	_lastChat = nil,
	_lastOOB = nil,
	deliverChatMessage = function(msg)
		Comm._lastChat = msg
	end,
	deliverOOBMessage = function(msg)
		Comm._lastOOB = msg
	end,
}

ChatManager = {
	sendMessage = function() end,
	SystemMessage = function() end,
}

GameManager = {
	setOption = function() end,
	isOption = function() return false end,
	hasOption = function() return false end,
	setFunction = function() end,
	setMultiKeyFunction = function() end,
	callFunction = function() end,
	callEventFunctions = function() end,
	getRecordFieldValue = function() return "" end,
	setRecordFieldMap = function() end,
}

OptionsManager = {
	getOption = function() return "off" end,
	isOption = function() return false end,
	registerStandardOption = function() end,
	registerOptionData = function() end,
}

ModifierManager = {
	getKey = function() return false end,
	addModWindowPresets = function() end,
	addKeyExclusionSets = function() end,
}

Input = {
	isShiftPressed = function() return false end,
	isControlPressed = function() return false end,
	isAltPressed = function() return false end,
}

TargetingManager = {
	removeTarget = function() end,
}

ActionsManager = {
	_lastPerformMulti = nil,
	registerTargetingHandler = function() end,
	registerModHandler = function() end,
	registerResultHandler = function() end,
	performAction = function() end,
	performMultiAction = function(draginfo, rActor, sType, rRolls)
		ActionsManager._lastPerformMulti = { rActor = rActor, sType = sType, rRolls = rRolls }
	end,
	actionDirect = function() end,
	roll = function() end,
	total = function(rRoll) return rRoll and rRoll.nTotal or 0 end,
	createActionMessage = function(_, rRoll) return { text = (rRoll and rRoll.sDesc) or "" } end,
	outputResult = function() end,
}

ActorManager = {
	resolveActor = function(v)
		if not v then return nil end
		if type(v) == "table" then
			if v._path then
				local sPath = v._path
				local sType = sPath:match("^charsheet") and "pc" or (sPath:match("^npc") and "npc" or "ct")
				return { sCreatureNode = sPath, sCTNode = sPath, sType = sType, sName = DB.getValue(v, "name", sPath) }
			end
			return v
		end
		if type(v) == "string" and v ~= "" then
			local sType = v:match("^charsheet") and "pc" or (v:match("^npc") and "npc" or "ct")
			return { sCreatureNode = v, sCTNode = v, sType = sType, sName = v }
		end
		return nil
	end,
	getCreatureNode = function(rActor)
		if not rActor then return nil end
		if type(rActor) == "table" and rActor._path then return rActor end
		if rActor.sCreatureNode then return DB.findNode(rActor.sCreatureNode) end
		if rActor.sCTNode then return DB.findNode(rActor.sCTNode) end
		return nil
	end,
	getCreatureNodeName = function(rActor)
		if not rActor then return "" end
		if rActor._path then return rActor._path end
		return rActor.sCreatureNode or rActor.sCTNode or ""
	end,
	getCTNode = function(rActor)
		if not rActor or not rActor.sCTNode then return nil end
		return DB.findNode(rActor.sCTNode)
	end,
	getCTNodeName = function(rActor)
		return rActor and rActor.sCTNode or ""
	end,
	hasCT = function(rActor)
		return rActor ~= nil and (rActor.sCTNode or "") ~= ""
	end,
	getDisplayName = function(rActor)
		return rActor and rActor.sName or ""
	end,
	isRecordType = function(rActor, sRecordType)
		if not rActor then return false end
		if rActor.sRecordType then return rActor.sRecordType == sRecordType end
		if rActor.sType then
			if rActor.sType == sRecordType then return true end
			if rActor.sType == "pc" and sRecordType == "charsheet" then return true end
			if rActor.sType == "charsheet" and sRecordType == "pc" then return true end
		end
		if rActor.sCreatureNode then
			if rActor.sCreatureNode:match("^charsheet") and (sRecordType == "charsheet" or sRecordType == "pc") then return true end
			if rActor.sCreatureNode:match("^npc") and sRecordType == "npc" then return true end
		end
		return false
	end,
	isPC = function(rActor)
		return ActorManager.isRecordType(rActor, "pc") or ActorManager.isRecordType(rActor, "charsheet")
	end,
	getDistanceBetween = function() return nil end,
}

ActorCommonManager = {
	setDefaultSpaceReachFromActorSizeKey = function() end,
	setRecordTypeSpaceReachCallback = function() end,
	getSize = function() return 0, 0 end,
	restDefault = function() return true end,
	addDefaultSizeHandling = function() end,
}

ActorManagerD20 = {
	getAbilityEffectsBonus = function() return 0, 0 end,
	getAbilityScore = function(rActor, sStat)
		local node = ActorManager.getCreatureNode(rActor)
		return node and DB.getValue(node, sStat, 0) or 0
	end,
	getAbilityBonus = function(rActor, sStat)
		local node = ActorManager.getCreatureNode(rActor)
		return node and DB.getValue(node, sStat .. "_mod", 0) or 0
	end,
}

CombatManager = {
	setCustomSort = function() end,
	setCustomRoundStart = function() end,
	setCustomTurnStart = function() end,
	setCustomTurnEnd = function() end,
	setCustomCombatReset = function() end,
}

CombatRecordManager = {
	setRecordTypePostAddCallback = function() end,
	handleCombatAddInitDnD = function() end,
}

ActionInit = {
	applyHRFFOption = function() end,
}

EffectManager = {
	setTagOptions = function() end,
	hasCondition = function() return false end,
	hasText = function() return false end,
	hasTextOrTag = function() return false end,
	getBonusMod = function() return 0, 0 end,
	getBonusDiceMod = function() return {}, 0, 0 end,
	getBonusData = function() return {} end,
	getMinMod = function() return nil end,
	getMaxMod = function() return nil end,
	buildEffectOutput = function(n) return string.format("[EFFECTS %+d]", n or 0) end,
	buildEffectDiceModOutput = function() return "[EFFECTS]" end,
	parseEffect = function(s) return StringManager.split(s, ";", true) end,
	addCondition = function() end,
	removeCondition = function() end,
	addEffectByTable = function(nodeCT, tEffect)
		if not nodeCT or not tEffect then return end
		local nodeEffects = nodeCT:createChild("effects")
		local nodeEff = nodeEffects:createChild("")
		DB.setValue(nodeEff, "label", "string", tEffect.sName or "")
		return nodeEff
	end,
	registerStandardDescriptorGroups = function() end,
}

EffectVarManager = {
	getEffectVarFromNode = function(node, sField, vDefault)
		local sDbField = (sField == "sName") and "label" or sField
		return DB.getValue(node, sDbField, vDefault)
	end,
}

EffectManagerD20 = {
	getStandardEffectDataFromAction = function(nodeAction, tActionData)
		tActionData.sName = DB.getValue(nodeAction, "label", "")
	end,
	registerStandardConditionals = function() end,
}

ActorEffectManager = {
	evalEffectTags = function() end,
}

DiceRollManager = {
	getActorDice = function(aDice) return aDice end,
	addRollEffectDice = function() end,
	addRollEffectDiceMod = function() end,
	registerActorSupportDnD = function() end,
	setDiceSkinDefaults = function() end,
	setActorSystem = function() end,
	registerDamageTypeMode = function() end,
	registerDamageKey = function() end,
	registerDamageTypeKey = function() end,
	registerHealKey = function() end,
	registerHealTypeKey = function() end,
}

ActionCore = {
	onTargeting = function(_, aTargeting) return aTargeting end,
	encodeActionText = function(rAction) return rAction and rAction.label or "" end,
	isActionText = function() return false end,
	buildEffectFilter = function() return {} end,
	isDamageType = function(s)
		return StringManager.contains({ "energy", "slashing", "piercing", "bludgeoning", "fire", "cold", "acid", "electricity", "sonic", "force", "stun" }, s)
	end,
	isCondition = function(s)
		return StringManager.contains({ "prone", "stunned", "blinded", "dazed", "shaken" }, s)
	end,
	getEnergyDamageTypes = function() return { "fire", "cold", "acid", "electricity", "sonic" } end,
	isEnergyDamageType = function(s) return StringManager.contains({ "fire", "cold", "acid", "electricity", "sonic" }, s) end,
	isImmuneType = function() return false end,
	isSpecialDamageType = function() return false end,
	decodeAndOrClauses = function() return {}, {} end,
	applyModRollEffect = function(rRoll, tEffectDice, nEffectMod, nEffectCount)
		if not rRoll or ((nEffectCount or 0) <= 0) then return end
		rRoll.bEffects = true
		rRoll.tEffectDice = rRoll.tEffectDice or {}
		for _, sDie in ipairs(tEffectDice or {}) do
			table.insert(rRoll.tEffectDice, sDie)
		end
		rRoll.nEffectMod = (rRoll.nEffectMod or 0) + (nEffectMod or 0)
	end,
	applyModRollEffectBonusDiceMod = function(rActor, rRoll, sEffectTag, tData)
		if not rRoll then return end
		local tEffectDice, nEffectMod, nEffectCount = EffectManager.getBonusDiceMod(rActor, sEffectTag, tData)
		ActionCore.applyModRollEffect(rRoll, tEffectDice, nEffectMod, nEffectCount)
	end,
	getCombinedClauses = function(clauses) return clauses or {} end,
}

ActionAttackCore = {
	encodeActionText = function(rAction) return rAction and rAction.label or "" end,
	decodeRollData = function() end,
	decodeRangeText = function(s) return (s and s:match("%((R)%)")) and "R" or "M" end,
	setCritState = function() end,
	clearCritState = function() end,
}

EncumbranceManager35E = {
	getDefenseMaxStatBonus = function() return nil end,
}

ActionDamageCore = {
	getDamageTypeArray = function(s) return StringManager.split(s, ",", true) end,
}

ActionDamageD20 = {
	registerStandardDamageHealHandlers = function() end,
	getRoll = function(_, rAction)
		return {
			sType = "damage",
			clauses = rAction.clauses or {},
			bSpell = rAction.bSpell,
			bWeapon = rAction.bWeapon,
			bPower = rAction.bPower,
			tActionTags = rAction.tActionTags,
		}
	end,
}

ActionHealD20 = {
	getRoll = function(_, rAction)
		return { sType = "heal", clauses = rAction.clauses or {}, bSpell = rAction.bSpell }
	end,
}

ActionHealthD20 = {
	_lastApply = nil,
	apply = function(rSource, rTarget, rRoll)
		ActionHealthD20._lastApply = { rSource = rSource, rTarget = rTarget, rRoll = rRoll }
	end,
}

ActionCast = {
	getRoll = function(_, rAction) return { sType = "cast", label = rAction.label } end,
}

ActionSpell = {
	getCLCRoll = function(_, rAction) return { sType = "clc", label = rAction.label } end,
}

ActionEffect = {
	getRoll = function(_, rAction) return { sType = "effect", sName = rAction.sName } end,
}

ActionSkill = {
	getRoll = function(_, sSkill, nMod, sStat) return { sType = "skill", sSkill = sSkill, nMod = nMod, sStat = sStat } end,
}

PowerActionManagerCore = {
	registerActionType = function() end,
	appendActionPowerTags = function(vPowerTags, vAction)
		if not vPowerTags or not vAction then return end
		local sType = DB.getValue(vAction, "type", "")
		if sType == "damage" then
			for _, v in ipairs(UtilityManager.getNodeSortedChildren(vAction, "damagelist")) do
				for _, s in ipairs(StringManager.splitByPattern(DB.getValue(v, "type", ""):lower(), ",", true)) do
					if ActionCore.isDamageType(s) then
						SetManager.add(vPowerTags, s)
					end
				end
			end
		elseif sType == "effect" then
			for _, sComp in ipairs(EffectManager.parseEffect(EffectVarManager.getEffectVarFromNode(vAction, "sName", ""))) do
				local sLower = sComp:lower()
				if ActionCore.isCondition(sLower) then
					SetManager.add(vPowerTags, sLower)
				end
			end
		end
	end,
}

DataCommon = {
	isPFRPG = function() return false end,
	abilities = { "strength", "dexterity", "constitution", "intelligence", "wisdom", "charisma" },
	ability_ltos = {
		strength = "STR", dexterity = "DEX", constitution = "CON",
		intelligence = "INT", wisdom = "WIS", charisma = "CHA",
	},
	ability_stol = {
		STR = "strength", DEX = "dexterity", CON = "constitution",
		INT = "intelligence", WIS = "wisdom", CHA = "charisma",
	},
	save_stol = { FORT = "fortitude", REF = "reflex", WILL = "will" },
	actypes = { armor = "armor", shield = "shield", deflection = "deflection", dodge = "dodge", size = "size" },
	acarmormatch = { "armor" },
	acshieldmatch = { "shield" },
	acdeflectionmatch = { "deflection" },
	spellschools = { "telekinesis", "sense", "alter", "control", "evocation" },
	sizeCombatMod = { [-4] = 8, [-3] = 4, [-2] = 2, [-1] = 1, [0] = 0, [1] = -1, [2] = -2, [3] = -4, [4] = -8 },
}

CampaignSetupManager = {
	addAutoLoadRules = function() end,
	addModuleSetsByMode = function() end,
}

LibraryData = {
	setCustomFilterHandler = function() end,
	setCustomGroupOutputHandler = function() end,
	overrideRecordTypes = function() end,
	setRecordViews = function() end,
	setRecordTypeInfo = function() end,
}

DecalManager = {
	setDefault = function() end,
}

CharEncumbranceManager = {
	addStandardCalc = function() end,
}

CombatListManager = {
	registerStandardInitSupport = function() end,
}

ImageDeathMarkerManager = {
	registerStandardDeathMarkersDnD = function() end,
}

SoundsetManager = {
	registerStandardSettingsCastAndAttack = function() end,
	setRecordTypeDropCallback = function() end,
	handleStandardSpellDrop = function() end,
}

VisionManager = {
	addVisionField = function() end,
	addLightDefaults = function() end,
}

WindowMenuManager = {
	initCharMinisheetSupport = function() end,
}

ItemManager = {
	setCustomCharAdd = function() end,
	setCustomCharRemove = function() end,
	registerCleanupTransferHandler = function() end,
}

CharInventoryManager = {
	enableInventoryUpdates = function() end,
	enableSimpleLocationHandling = function() end,
	registerFieldUpdateCallback = function() end,
}

WindowTabManager = {
	registerTab = function() end,
}

PowerManagerCore = {
	registerPowerHandlers = function() end,
}

TokenManager = {
	addDefaultHealthFeatures = function() end,
	addDefaultEffectFeatures = function() end,
}

Module = {
	addEventHandler = function() end,
}

-- -------------------------------------------------------------
-- Helpers: Load ruleset script module & test assertions
-- -------------------------------------------------------------
function FGUMock.loadScript(sGlobalName, sPath)
	local env = setmetatable({}, { __index = _G })
	local fn, err = loadfile(sPath)
	if not fn then
		error(string.format("Failed to load '%s': %s", sPath, tostring(err)))
	end
	setfenv(fn, env)
	_G[sGlobalName] = env
	fn()
	return env
end

function FGUMock.createSuite(sName)
	local suite = { name = sName, pass = 0, fail = 0 }
	function suite.assertEqual(actual, expected, msg)
		if actual == expected then
			suite.pass = suite.pass + 1
		else
			suite.fail = suite.fail + 1
			print(string.format("  [FAIL] %s: expected '%s', got '%s'", msg or "assertEqual", tostring(expected), tostring(actual)))
		end
	end
	function suite.assertTrue(cond, msg)
		if cond then
			suite.pass = suite.pass + 1
		else
			suite.fail = suite.fail + 1
			print(string.format("  [FAIL] %s: expected truthy, got '%s'", msg or "assertTrue", tostring(cond)))
		end
	end
	function suite.assertFalse(cond, msg)
		if not cond then
			suite.pass = suite.pass + 1
		else
			suite.fail = suite.fail + 1
			print(string.format("  [FAIL] %s: expected falsy, got '%s'", msg or "assertFalse", tostring(cond)))
		end
	end
	function suite.assertContains(tbl, val, msg)
		if StringManager.contains(tbl, val) then
			suite.pass = suite.pass + 1
		else
			suite.fail = suite.fail + 1
			print(string.format("  [FAIL] %s: table missing '%s'", msg or "assertContains", tostring(val)))
		end
	end
	function suite.finish()
		print(string.format("[%s] %d passed, %d failed", suite.name, suite.pass, suite.fail))
		if suite.fail > 0 then
			os.exit(1)
		end
	end
	return suite
end

return FGUMock
