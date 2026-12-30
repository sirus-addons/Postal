local Postal = LibStub("AceAddon-3.0"):GetAddon("Postal")
local Postal_DoNotWant = Postal:NewModule("DoNotWant", "AceHook-3.0")
local L = LibStub("AceLocale-3.0"):GetLocale("Postal")
Postal_DoNotWant.description = L["Shows a clickable visual icon as to whether a mail will be returned or deleted on expiry."]

local _G = getfenv(0)
local icons = {}

StaticPopupDialogs["POSTAL_DELETE_MAIL"] = {
	text = DELETE_MAIL_CONFIRMATION,
	button1 = ACCEPT,
	button2 = CANCEL,
	OnAccept = Postal.AcceptMailAction,
	OnCancel = Postal.CancelMailAction,
	showAlert = 1,
	timeout = 0,
	hideOnEscape = 1
}

StaticPopupDialogs["POSTAL_DELETE_MONEY"] = {
	text = DELETE_MONEY_CONFIRMATION,
	button1 = ACCEPT,
	button2 = CANCEL,
	OnAccept = Postal.AcceptMailAction,
	OnCancel = Postal.CancelMailAction,
	OnShow = function(self)
		MoneyFrame_Update(self.moneyFrame, self.data.money)
	end,
	hasMoneyFrame = 1,
	showAlert = 1,
	timeout = 0,
	hideOnEscape = 1
}

StaticPopupDialogs["POSTAL_DELETE_EMPTY"] = {
	text = MAIL_FAST_DELETE_CONFIRMATION,
	button1 = YES,
	button2 = CANCEL,
	OnAccept = Postal.AcceptMailAction,
	OnCancel = Postal.CancelMailAction,
	showAlert = 1,
	timeout = 0,
	hideOnEscape = 1
}

function Postal_DoNotWant.Click(self)
	if not Postal:CanUseInbox() then return end
	local index = self.id + ((InboxFrame.pageNum or 1) - 1) * INBOXITEMS_TO_DISPLAY
	local count, page = GetInboxNumItems(), InboxFrame.pageNum
	if not count or index > count then return end
	local mail = Postal:ReadMail(index)
	if not mail or mail.gm then return end
	local deleting = not not InboxItemCanDelete(index)
	local function Accept()
		if not Postal_DoNotWant:IsEnabled() then return end
		if page ~= InboxFrame.pageNum or not Postal:SelectionValid({[index] = mail}, count) or deleting ~= (not not InboxItemCanDelete(index)) then
			Postal:Print(L["The inbox changed. Select the messages again."])
			return
		end
		if OpenMailFrame:IsShown() then CloseOpenMailFrame() end
		if deleting then DeleteInboxItem(index) else ReturnInboxItem(index) end
	end
	StaticPopup_Hide("COD_CONFIRMATION")
	if not deleting then
		if not mail.returned then Postal:ConfirmMailAction("POSTAL_RETURN_MAIL", Accept) end
	elseif mail.count > 0 then
		local item = mail.count == 1 and GetInboxItem(index, (next(mail.items)))
		local label = item or format(L["Items to delete: %d"], mail.count)
		if mail.money > 0 then label = label.." + "..Postal:GetMoneyString(mail.money) end
		Postal:ConfirmMailAction("POSTAL_DELETE_MAIL", Accept, label)
	elseif mail.money > 0 then
		Postal:ConfirmMailAction("POSTAL_DELETE_MONEY", Accept, nil, mail.money)
	else
		Postal:ConfirmMailAction("POSTAL_DELETE_EMPTY", Accept)
	end
end

function Postal_DoNotWant:OnEnable()
	-- Create the icons
	for i = 1, INBOXITEMS_TO_DISPLAY do
		local b = _G["MailItem"..i.."ExpireTime"]
		local icon = icons[i]
		if not icon then
			icon = CreateFrame("BUTTON", nil, b)
			icons[i] = icon
			icon:SetPoint("TOPRIGHT", b, "BOTTOMRIGHT", -5, -1)
			icon:SetWidth(16)
			icon:SetHeight(16)
			icon.texture = icon:CreateTexture(nil, "BACKGROUND")
			icon.texture:SetAllPoints()
			icon.texture:SetTexCoord(1, 0, 0, 1) -- flips image left/right
			icon.id = i
			icon:SetScript("OnClick", Postal_DoNotWant.Click)
			icon:SetScript("OnEnter", b:GetScript("OnEnter"))
			icon:SetScript("OnLeave", b:GetScript("OnLeave"))
		end
		-- For enabling after a disable
		icon:Show()
	end

	self:SecureHook("InboxFrame_Update")
	self:InboxFrame_Update()
end

function Postal_DoNotWant:OnDisable()
	Postal:CancelMailDialogs()
	if self:IsHooked("InboxFrame_Update") then
		self:Unhook("InboxFrame_Update")
	end
	for i = 1, INBOXITEMS_TO_DISPLAY do
		icons[i]:Hide()
	end
end

function Postal_DoNotWant:InboxFrame_Update()
	for i = 1, INBOXITEMS_TO_DISPLAY do
		local index = i + ((InboxFrame.pageNum or 1) - 1) * INBOXITEMS_TO_DISPLAY
		local b = icons[i]
		if Postal.batch or index > (GetInboxNumItems() or 0) or select(13, GetInboxHeaderInfo(index)) then
			b:Hide()
		else
			local f = InboxItemCanDelete(index)
			b.texture:SetTexture(f and "Interface\\RaidFrame\\ReadyCheck-NotReady" or "Interface\\ChatFrame\\ChatFrameExpandArrow")
			b.tooltip = f and DELETE or MAIL_RETURN
			b:Show()
		end
	end
end
