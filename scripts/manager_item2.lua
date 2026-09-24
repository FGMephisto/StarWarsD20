--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

function onInit()
	ItemManager.isArmor = ItemManager2.isArmor;
	ItemManager.isShield = ItemManager2.isShield;
	ItemManager.isWeapon = ItemManager2.isWeapon;

	ItemManager.registerCleanupTransferHandler(ItemManager2.handleItemCleanupOnTransfer);
end

function isArmor(nodeItem)
	local sTypeLower = StringManager.trim(DB.getValue(nodeItem, "type", "")):lower();
	if StringManager.contains({"armor", "shield", "shields"}, sTypeLower) then
		return true;
	end

	return false;
end

function isShield(nodeItem)
	local sTypeLower = StringManager.trim(DB.getValue(nodeItem, "type", "")):lower();
	if StringManager.contains({"shield", "shields"}, sTypeLower) then
		return true;
	end

	local sSubtypeLower = StringManager.trim(DB.getValue(nodeItem, "subtype", "")):lower();
	if StringManager.contains({"shield", "shields"}, sSubtypeLower) then
		return true;
	end

	return false;
end

function isWeapon(nodeItem)
	local sTypeLower = StringManager.trim(DB.getValue(nodeItem, "type", "")):lower();
	local sSubtypeLower = StringManager.trim(DB.getValue(nodeItem, "subtype", "")):lower();

	if ((sTypeLower == "weapon") and (sSubtypeLower ~= "ammunition")) then
		return true;
	end
	if (sSubtypeLower == "weapon") then
		return true;
	end

	return false;
end

-- handleItemCleanupOnTransfer(rSourceItem, rTempItem, rTargetItem)
function handleItemCleanupOnTransfer(rSourceItem, rTempItem, _)
	if rSourceItem.sClass ~= "item" then
		DB.setValue(rTempItem.node, "isidentified", "number", 1);
	end
end
