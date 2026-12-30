local Postal = LibStub("AceAddon-3.0"):GetAddon("Postal")
local Postal_Express = Postal:NewModule("Express", "AceEvent-3.0", "AceHook-3.0")
local L = LibStub("AceLocale-3.0"):GetLocale("Postal")
Postal_Express.description = L["Mouse click short cuts for mail."]
Postal_Express.description2 = L[ [[|cFFFFCC00*|r Shift-Click to take item/money from mail.
|cFFFFCC00*|r Alt-Click to move an item from your inventory to the current outgoing mail (same as right click in default UI).]] ]

local _G = getfenv(0)
local selectedRecipient

function Postal_Express:SelectRecipient(name)
	local address = name and strtrim(name)
	selectedRecipient = address and address ~= "" and {name = address} or nil
end

function Postal_Express:RecipientChanged(editBox, userInput)
	self:SelectRecipient(userInput and userInput ~= 0 and editBox:GetText())
end

function Postal_Express:RefreshOptions()
	selectedRecipient = nil
end

function Postal_Express:OnEnable()
	self:SecureHook("InboxFrameItem_OnEnter")
	self:SecureHookScript(GameTooltip, "OnTooltipSetItem")
	self:SecureHook("ContainerFrameItemButton_OnModifiedClick")
	self:SecureHook("SendMailFrame_SendMail")
	self:SecureHookScript(SendMailNameEditBox, "OnTextChanged", "RecipientChanged")
	self:SecureHookScript(SendMailFrame, "OnHide", "RefreshOptions")
	self:RegisterEvent("MAIL_SEND_SUCCESS", "Reset")
	self:RegisterEvent("MAIL_FAILED", "Reset")
	self:RegisterEvent("MAIL_CLOSED", "Reset")
end

function Postal_Express:SendMailFrame_SendMail()
	Postal.sending = true
end

function Postal_Express:Reset()
	Postal.sending, Postal.attaching, selectedRecipient = nil, nil, nil
end

Postal_Express.OnDisable = Postal_Express.Reset

local CreateTextureMarkup = function(file, fileWidth, fileHeight, width, height, left, right, top, bottom, xOffset, yOffset)
	return ("|T%s:%d:%d:%d:%d:%d:%d:%d:%d:%d:%d|t"):format(
		  file
		, height
		, width
		, xOffset or 0
		, yOffset or 0
		, fileWidth
		, fileHeight
		, left * fileWidth
		, right * fileWidth
		, top * fileHeight
		, bottom * fileHeight
	);
end

function Postal_Express:InboxFrameItem_OnEnter(this, motion)
	local tooltip = GameTooltip

	if not this.index or this.index > (GetInboxNumItems() or 0) then return end
	local money, COD, _, hasItem, _, _, _, _, gm = select(5, GetInboxHeaderInfo(this.index))
	if Postal.db.profile.Express.MultiItemTooltip and hasItem and hasItem > 1 then
		for i = 1, ATTACHMENTS_MAX_RECEIVE do
			if C_Mail.HasInboxItem(this.index, i) then
				local name, itemTexture, count = GetInboxItem(this.index, i)
				local itemLink = GetInboxItemLink(this.index, i) or name or UNKNOWN
				local icon = CreateTextureMarkup(itemTexture or "Interface\\Icons\\INV_Misc_QuestionMark", 64, 64, 12, 12, 0, 1, 0, 1)
				if count and count > 1 then
					tooltip:AddLine(("%s %sx%d"):format(icon, itemLink, count))
				else
					tooltip:AddLine(("%s %s"):format(icon, itemLink))
				end
			end
		end
	end
	if not gm and ((money or 0) > 0 or (hasItem or 0) > 0) and COD == 0 then
		tooltip:AddLine(L["|cffeda55fShift-Click|r to take the contents."])
	end
	tooltip:Show()
end

local function FindSlot()
	local first, occupied
	for i = 1, ATTACHMENTS_MAX_SEND do
		if C_Mail.HasSendMailItem(i) then
			occupied = true
		elseif not first then
			first = i
		end
	end
	return first, occupied
end

local function CanAttach(picked)
	return not Postal:MailBusy() and Postal_Express:IsEnabled() and Postal.db.profile.Express.EnableAltClick and SendMailFrame:IsVisible()
		and (picked or not GetCursorInfo()) and not StackSplitFrame:IsShown() and not SendMailFrameLockSendMail:IsShown()
		and not SpellIsTargeting() and not SpellCanTargetItem()
		and not StaticPopup_Visible("SEND_MONEY") and not StaticPopup_Visible("CONFIRM_MAIL_ITEM_UNREFUNDABLE")
end

local function AutoRecipient(attached)
	if not selectedRecipient or not Postal.db.profile.Express.AutoSend or not CanAttach()
		or SendMailFrame.sendMode == "reply" or SendMailCODButton:GetChecked()
		or MoneyInputFrame_GetCopper(SendMailMoney) ~= 0 or SendMailBodyEditBox:GetText() ~= "" then return end
	local subject = SendMailSubjectEditBox:GetText()
	if subject ~= "" and (not attached or subject ~= SendMailFrame.previousItem) then return end
	if strtrim(SendMailNameEditBox:GetText()) == selectedRecipient.name then return selectedRecipient end
end

function Postal_Express:OnTooltipSetItem(tooltip)
	local recipient = AutoRecipient()
	if recipient and not select(2, FindSlot()) then
		tooltip:AddLine(format(L["|cffeda55fAlt-Click|r to send this item to %s."], recipient.name))
	end
end

local function ItemString(link)
	return link and link:match("item:[^|]+")
end

local function AttachItem(this)
	local target, occupied = FindSlot()
	if not target then return end
	local recipient = not occupied and AutoRecipient()
	local address = SendMailNameEditBox:GetText()
	local bag = this.GetBagID and this:GetBagID() or this:GetParent():GetID()
	local slot = this:GetID()
	local texture, count, locked = GetContainerItemInfo(bag, slot)
	local id = GetContainerItemID(bag, slot)
	local item = ItemString(GetContainerItemLink(bag, slot))
	local itemGUID = GetContainerItemGUID(bag, slot)
	if not id or not texture or not count or locked or not itemGUID or IsItemLockedByGUID(itemGUID) then return end
	PickupContainerItem(bag, slot)
	local kind, picked = GetCursorInfo()
	if kind ~= "item" or picked ~= id or not CanAttach(true) or SendMailNameEditBox:GetText() ~= address
		or C_Mail.HasSendMailItem(target) or (recipient and recipient ~= selectedRecipient) then
		if kind == "item" then ClearCursor() end
		return
	end
	ClickSendMailItemButton(target)
	if CursorHasItem() then ClearCursor() return end
	if not recipient or not item or not C_Mail.HasSendMailItem(target) or AutoRecipient(true) ~= recipient then return end
	SendMailFrame_Update()
	if not C_Mail.HasSendMailItem(target) or not SendMailMailButton:IsEnabled() or AutoRecipient(true) ~= recipient then return end
	for i = 1, ATTACHMENTS_MAX_SEND do
		if i ~= target and C_Mail.HasSendMailItem(i) then return end
	end
	local _, _, stack = GetSendMailItem(target)
	if count ~= stack or ItemString(GetSendMailItemLink(target)) ~= item then return end
	Postal.sending = true
	SendMailMailButton_OnClick(SendMailMailButton)
end

function Postal_Express:ContainerFrameItemButton_OnModifiedClick(this, button)
	if Postal.attaching or button ~= "LeftButton" or not IsAltKeyDown() or IsControlKeyDown() or IsShiftKeyDown()
		or IsModifiedClick("CHATLINK") or IsModifiedClick("DRESSUP") or IsModifiedClick("SOCKETITEM")
		or IsModifiedClick("SPLITSTACK") or not CanAttach() then return end
	Postal.attaching = true
	AttachItem(this)
	Postal.attaching = nil
end

function Postal_Express.SetEnableAltClick(dropdownbutton, arg1, arg2, checked)
	Postal.db.profile.Express.EnableAltClick = checked
	local i, j = string.match(dropdownbutton:GetName() or "", "DropDownList(%d+)Button(%d+)")
	if not j then return end
	local name = "DropDownList"..i.."Button"..(tonumber(j) + 1)
	local nextButton, overlay = _G[name], _G[name.."InvisibleButton"]
	if nextButton then nextButton:SetEnabled(checked) end
	if overlay then overlay:SetShown(not checked) end
end

function Postal_Express.SetAutoSend(dropdownbutton, arg1, arg2, checked)
	Postal.db.profile.Express.AutoSend = checked
end

function Postal_Express.ModuleMenu(self, level)
	if not level then return end
	local info = self.info
	wipe(info)
	if level == 1 + self.levelAdjust then
		local db = Postal.db.profile.Express
		info.keepShownOnClick = 1

		info.text = L["Enable Alt-Click to send mail"]
		info.func = Postal_Express.SetEnableAltClick
		info.checked = db.EnableAltClick
		UIDropDownMenu_AddButton(info, level)

		info.text = L["Auto-Send on Alt-Click"]
		info.tooltipTitle = info.text
		info.tooltipOnButton = true
		info.tooltipWhileDisabled = true
		info.tooltipText = L["Auto-send requires a typed recipient or a selection from the address book. For autofilled names, click Send."]
		info.func = Postal_Express.SetAutoSend
		info.checked = db.AutoSend
		info.disabled = not Postal.db.profile.Express.EnableAltClick
		UIDropDownMenu_AddButton(info, level)

		info.tooltipTitle, info.tooltipText = nil, nil
		info.tooltipOnButton, info.tooltipWhileDisabled = nil, nil
		info.text = L["Add multiple item mail tooltips"]
		info.func = Postal.SaveOption
		info.checked = db.MultiItemTooltip
		info.arg1 = "Express"
		info.arg2 = "MultiItemTooltip"
		info.disabled = nil
		UIDropDownMenu_AddButton(info, level)
	end
end
