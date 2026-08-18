local BagFiller = {}
BagFiller.selectedItemID = nil
BagFiller.rows = {}

local ROW_HEIGHT = 20
local LIST_WIDTH = 210
local MAX_BAG = NUM_BAG_SLOTS or 4

--------------------------------------------------------------------------
-- Frame
--------------------------------------------------------------------------

local frame = CreateFrame("Frame", "BagFillerFrame", UIParent, "BackdropTemplate")
frame:SetSize(260, 376)
frame:SetPoint("CENTER")
frame:SetFrameStrata("DIALOG")
frame:SetBackdrop({
	bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
	edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
	tile = true,
	tileSize = 32,
	edgeSize = 32,
	insets = { left = 11, right = 12, top = 12, bottom = 11 },
})
frame:SetMovable(true)
frame:EnableMouse(true)
frame:SetClampedToScreen(true)
frame:RegisterForDrag("LeftButton")
frame:SetScript("OnDragStart", frame.StartMoving)
frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
frame:Hide()

local closeButton = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
closeButton:SetPoint("TOPRIGHT", -2, -2)

local title = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
title:SetPoint("TOP", 0, -16)
title:SetText("BagFiller")

local hint = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
hint:SetPoint("TOP", title, "BOTTOM", 0, -6)
hint:SetText("Select an item, then Fill Bag.")

local emptyLabel = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
emptyLabel:SetPoint("TOP", hint, "BOTTOM", 0, -4)
emptyLabel:SetText("Empty slots: 0")

--------------------------------------------------------------------------
-- Item list
--------------------------------------------------------------------------

local scrollFrame = CreateFrame("ScrollFrame", nil, frame, "UIPanelScrollFrameTemplate")
scrollFrame:SetPoint("TOPLEFT", 16, -74)
scrollFrame:SetPoint("BOTTOMRIGHT", -34, 56)

local scrollChild = CreateFrame("Frame", nil, scrollFrame)
scrollChild:SetSize(LIST_WIDTH, 1)
scrollFrame:SetScrollChild(scrollChild)

local function CreateRow(index)
	local row = CreateFrame("Button", nil, scrollChild)
	row:SetHeight(ROW_HEIGHT)
	row:SetPoint("TOPLEFT", 0, -(index - 1) * ROW_HEIGHT)
	row:SetPoint("TOPRIGHT", 0, -(index - 1) * ROW_HEIGHT)

	row.highlight = row:CreateTexture(nil, "BACKGROUND")
	row.highlight:SetAllPoints()
	row.highlight:SetColorTexture(1, 1, 1, 0.15)
	row.highlight:Hide()

	row.icon = row:CreateTexture(nil, "ARTWORK")
	row.icon:SetSize(16, 16)
	row.icon:SetPoint("LEFT", 2, 0)

	row.text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	row.text:SetPoint("LEFT", row.icon, "RIGHT", 4, 0)
	row.text:SetPoint("RIGHT", -2, 0)
	row.text:SetJustifyH("LEFT")

	row:SetScript("OnClick", function(self)
		BagFiller.selectedItemID = self.itemID
		for _, r in ipairs(BagFiller.rows) do
			r.highlight:Hide()
		end
		self.highlight:Show()
	end)

	row:SetScript("OnEnter", function(self)
		if self.itemID then
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:SetItemByID(self.itemID)
			GameTooltip:Show()
		end
	end)
	row:SetScript("OnLeave", function()
		GameTooltip:Hide()
	end)

	return row
end

local function CountEmptySlots()
	local count = 0
	for bag = 0, MAX_BAG do
		local numSlots = C_Container.GetContainerNumSlots(bag)
		for slot = 1, numSlots do
			if not C_Container.GetContainerItemInfo(bag, slot) then
				count = count + 1
			end
		end
	end
	return count
end

local function RefreshItemList()
	emptyLabel:SetText("Empty slots: " .. CountEmptySlots())

	local itemsByID = {}
	local order = {}

	for bag = 0, MAX_BAG do
		local numSlots = C_Container.GetContainerNumSlots(bag)
		for slot = 1, numSlots do
			local info = C_Container.GetContainerItemInfo(bag, slot)
			if info and info.itemID then
				local entry = itemsByID[info.itemID]
				if not entry then
					entry = { itemID = info.itemID, count = 0, icon = info.iconFileID }
					itemsByID[info.itemID] = entry
					order[#order + 1] = entry
				end
				entry.count = entry.count + (info.stackCount or 0)
			end
		end
	end

	local list = {}
	for _, entry in ipairs(order) do
		local name, _, _, _, _, _, _, maxStack = C_Item.GetItemInfo(entry.itemID)
		if name and maxStack and maxStack > 1 then
			entry.name = name
			list[#list + 1] = entry
		end
	end

	table.sort(list, function(a, b) return a.name < b.name end)

	local stillValid = false
	for i, entry in ipairs(list) do
		local row = BagFiller.rows[i]
		if not row then
			row = CreateRow(i)
			BagFiller.rows[i] = row
		end
		row.itemID = entry.itemID
		row.icon:SetTexture(entry.icon)
		row.text:SetText(entry.name .. " x" .. entry.count)
		local isSelected = entry.itemID == BagFiller.selectedItemID
		row.highlight:SetShown(isSelected)
		if isSelected then
			stillValid = true
		end
		row:Show()
	end

	for i = #list + 1, #BagFiller.rows do
		BagFiller.rows[i]:Hide()
	end

	scrollChild:SetHeight(math.max(1, #list * ROW_HEIGHT))

	if not stillValid then
		BagFiller.selectedItemID = nil
	end
end

frame:SetScript("OnShow", function()
	RefreshItemList()
	frame:RegisterEvent("BAG_UPDATE_DELAYED")
end)
frame:SetScript("OnHide", function()
	frame:UnregisterEvent("BAG_UPDATE_DELAYED")
end)
frame:SetScript("OnEvent", function(_, event)
	if event == "BAG_UPDATE_DELAYED" then
		RefreshItemList()
	end
end)

--------------------------------------------------------------------------
-- Fill Bag
--------------------------------------------------------------------------

local function ShowError(msg)
	UIErrorsFrame:AddMessage(msg, 1.0, 0.2, 0.2, 1.0)
end

local LOCK_WAIT_STEP = 0.05
local LOCK_WAIT_TIMEOUT = 3.0

local function StepFill(state)
	local info = C_Container.GetContainerItemInfo(state.srcBag, state.srcSlot)

	if info and info.isLocked then
		state.waited = state.waited + LOCK_WAIT_STEP
		if state.waited > LOCK_WAIT_TIMEOUT then
			ShowError("BagFiller: Item stayed locked; stopped early.")
			ClearCursor()
			RefreshItemList()
			return
		end
		C_Timer.After(LOCK_WAIT_STEP, function() StepFill(state) end)
		return
	end
	state.waited = 0

	-- Always keep at least 1 item behind in the source slot so it never
	-- gets fully drained (and so left newly empty) by the last split.
	local remaining = info and info.stackCount or 0
	local usable = remaining - 1
	if usable <= 0 or state.index > state.numDest then
		ClearCursor()
		RefreshItemList()
		return
	end

	local dest = state.destinations[state.index]
	local remainingDest = state.numDest - state.index + 1
	local amount = math.max(1, math.floor(usable / remainingDest))
	state.index = state.index + 1

	C_Container.SplitContainerItem(state.srcBag, state.srcSlot, amount)
	C_Container.PickupContainerItem(dest.bag, dest.slot)

	C_Timer.After(LOCK_WAIT_STEP, function() StepFill(state) end)
end

local function FillBag()
	local itemID = BagFiller.selectedItemID
	if not itemID then
		ShowError("BagFiller: No item selected.")
		return
	end

	-- Find the largest current stack of the selected item.
	local srcBag, srcSlot, srcCount
	for bag = 0, MAX_BAG do
		local numSlots = C_Container.GetContainerNumSlots(bag)
		for slot = 1, numSlots do
			local info = C_Container.GetContainerItemInfo(bag, slot)
			if info and info.itemID == itemID and (not srcCount or info.stackCount > srcCount) then
				srcBag, srcSlot, srcCount = bag, slot, info.stackCount
			end
		end
	end

	if not srcBag then
		ShowError("BagFiller: Item no longer found in your bags.")
		RefreshItemList()
		return
	end

	local emptySlots = {}
	for bag = 0, MAX_BAG do
		local numSlots = C_Container.GetContainerNumSlots(bag)
		for slot = 1, numSlots do
			if not C_Container.GetContainerItemInfo(bag, slot) then
				emptySlots[#emptySlots + 1] = { bag = bag, slot = slot }
			end
		end
	end

	if #emptySlots == 0 then
		ShowError("BagFiller: No empty bag slots available.")
		return
	end

	local maxStack = select(8, C_Item.GetItemInfo(itemID)) or 1
	if maxStack <= 1 then
		ShowError("BagFiller: That item cannot be stacked.")
		return
	end

	-- Spread the stack across as many empty slots as there are items to
	-- spare (1 is always kept behind in the source slot so it isn't
	-- drained to empty), splitting off an even share for each destination
	-- in turn. Each split briefly locks the source slot while the client
	-- confirms it, so steps are driven one at a time (waiting out the
	-- lock) rather than fired in a single loop.
	local distributable = srcCount - 1
	if distributable <= 0 then
		ShowError("BagFiller: Not enough in that stack to split further.")
		return
	end
	local numDest = math.min(#emptySlots, distributable)

	ClearCursor()
	local state = { srcBag = srcBag, srcSlot = srcSlot, destinations = emptySlots, index = 1, numDest = numDest, waited = 0 }
	StepFill(state)
end

local fillButton = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
fillButton:SetSize(120, 24)
fillButton:SetPoint("BOTTOM", 0, 16)
fillButton:SetText("Fill Bag")
fillButton:SetScript("OnClick", FillBag)

--------------------------------------------------------------------------
-- Slash command
--------------------------------------------------------------------------

SLASH_BAGFILLER1 = "/bagfiller"
SLASH_BAGFILLER2 = "/bf"
SlashCmdList["BAGFILLER"] = function()
	frame:SetShown(not frame:IsShown())
end
