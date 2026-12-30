local Postal = LibStub("AceAddon-3.0"):GetAddon("Postal")
local Postal_Select = Postal:NewModule("Select", "AceEvent-3.0", "AceHook-3.0")
local L = LibStub("AceLocale-3.0"):GetLocale("Postal")
Postal_Select.description = L["Add check boxes to the inbox for multiple mail operations."]
Postal_Select.description2 = L[ [[|cFFFFCC00*|r Selected mail will be batch opened or returned to sender by clicking Open or Return.
|cFFFFCC00*|r You can Shift-Click 2 checkboxes to mass select every mail between the 2 checkboxes.
|cFFFFCC00*|r You can Ctrl-Click a checkbox to mass select or unselect every mail from that sender.
|cFFFFCC00*|r Select will never delete any mail (mail without text is auto-deleted by the game when all attached items and gold are taken).
|cFFFFCC00*|r Select will skip CoD mails and mails from Blizzard.
|cFFFFCC00*|r Disable the Verbose option to stop the chat spam while opening mail.]] ]

local _G = getfenv(0)
local selectedMail = {}
local selectedCount, lastCheck
local openButton, returnButton
local checkboxFunc = function(self) Postal_Select:ToggleMail(self) end
local tooMuchMailPrinted
local subjectWidth

local function hideTooMuchMail()
	InboxTooMuchMail:Hide()
	local current, total = GetInboxNumItems()
	if total and current and total > current and not tooMuchMailPrinted then
		Postal:Print(format(L["There are %i more messages not currently shown."], total - current))
		tooMuchMailPrinted = true
	end
end

function Postal_Select:OnEnable()
	--create the open button
	if not openButton then
		openButton = CreateFrame("Button", "PostalSelectOpenButton", InboxFrame, "UIPanelButtonTemplate")
		openButton:SetWidth(120)
		openButton:SetHeight(25)
		openButton:SetPoint("BOTTOM", InboxFrame.LeftContainer, "TOP", -40, 3)
		openButton:SetText(L["Open"])
		openButton:SetScript("OnClick", function() Postal_Select:HandleSelect(1) end)
		openButton:SetFrameLevel(openButton:GetFrameLevel() + 1)
	end

	--create the return button
	if not returnButton then
		returnButton = CreateFrame("Button", "PostalSelectReturnButton", InboxFrame, "UIPanelButtonTemplate")
		returnButton:SetWidth(120)
		returnButton:SetHeight(25)
		returnButton:SetPoint("LEFT", openButton, "RIGHT", 4, 0)
		returnButton:SetText(L["Return"])
		returnButton:SetScript("OnClick", function()
			if next(selectedMail) and Postal:CanUseInbox() then
				Postal:ConfirmMailAction("POSTAL_RETURN_MAIL", function() Postal_Select:HandleSelect() end)
			end
		end)
		returnButton:SetFrameLevel(returnButton:GetFrameLevel() + 1)
	end

	--indent to make room for the checkboxes
	subjectWidth = subjectWidth or MailItem1Subject:GetWidth()
	for i = 1, INBOXITEMS_TO_DISPLAY do
		_G["MailItem"..i.."Subject"]:SetWidth(subjectWidth - 32)
	end

	--now create the checkboxes
	for i = 1, INBOXITEMS_TO_DISPLAY do
		if not _G["PostalInboxCB"..i] then
			local CB = CreateFrame("CheckButton", "PostalInboxCB"..i, _G["MailItem"..i], "OptionsCheckButtonTemplate")
			CB:SetID(i)
			CB:SetPoint("BOTTOMRIGHT", -26, 0)
			CB:SetWidth(20)
			CB:SetHeight(20)
			CB:SetHitRectInsets(0, 0, 0, 0)
			CB:SetScript("OnClick", checkboxFunc)
		end
	end

	self:SecureHook("InboxFrame_Update")
	if OpenAllMailButton and OpenAllMailButton.StopOpening then
		self:SecureHook(OpenAllMailButton, "StopOpening", "InboxFrame_Update")
	end
	self:SecureHookScript(InboxFrame, "OnShow", "InboxFrame_Update")
	self:RegisterEvent("MAIL_SHOW")

	-- Don't show that silly "Not all of your mail could be delivered. Please delete some
	-- mail to make room." message under our Open and Return buttons. Print it to chat instead.
	self:SecureHook(InboxTooMuchMail, "Show", hideTooMuchMail)
	tooMuchMailPrinted = nil
	InboxTooMuchMail:Hide()

	-- For enabling after a disable
	openButton:Show()
	returnButton:Show()
	self:InboxFrame_Update()
end

function Postal_Select:OnDisable()
	self:Reset()
	if self:IsHooked("InboxFrame_Update") then
		self:Unhook("InboxFrame_Update")
	end
	openButton:Hide()
	returnButton:Hide()
	for i = 1, INBOXITEMS_TO_DISPLAY do
		_G["PostalInboxCB"..i]:Hide()
		_G["MailItem"..i.."Subject"]:SetWidth(subjectWidth)
	end
end

function Postal_Select:MAIL_SHOW()
	self:Reset()
	self:InboxFrame_Update()
end

function Postal_Select:ClearSelection()
	wipe(selectedMail)
	selectedCount, lastCheck = nil, nil
	tooMuchMailPrinted = nil
	if openButton then
		openButton:Disable()
		returnButton:Disable()
		for i = 1, INBOXITEMS_TO_DISPLAY do
			_G["PostalInboxCB"..i]:SetChecked(false)
		end
	end
end

function Postal_Select:ValidateSelection()
	if not next(selectedMail) or Postal:SelectionValid(selectedMail, selectedCount) then return true end
	Postal:CancelMailDialogs()
	self:ClearSelection()
	Postal:Print(L["The inbox changed. Select the messages again."])
	return false
end

function Postal_Select:ToggleMail(frame)
	local index = frame:GetID() + ((InboxFrame.pageNum or 1) - 1) * INBOXITEMS_TO_DISPLAY
	local count = GetInboxNumItems() or 0
	if not Postal:CanUseInbox() or index > count or not self:ValidateSelection() then
		self:InboxFrame_Update()
		return
	end
	Postal:CancelMailDialogs()
	local clicked = Postal:ReadMail(index)
	if not clicked then
		frame:SetChecked(false)
		return
	end
	selectedCount = count
	if lastCheck and IsShiftKeyDown() then
		for i = lastCheck, index, lastCheck <= index and 1 or -1 do
			selectedMail[i] = Postal:ReadMail(i)
		end
	elseif IsControlKeyDown() and clicked.sender and clicked.sender ~= "" then
		local check = frame:GetChecked()
		for i = 1, count do
			if select(3, GetInboxHeaderInfo(i)) == clicked.sender then
				selectedMail[i] = check and Postal:ReadMail(i) or nil
			end
		end
		lastCheck = check and index or nil
	else
		selectedMail[index] = frame:GetChecked() and clicked or nil
		lastCheck = selectedMail[index] and index or nil
	end
	self:InboxFrame_Update()
end

function Postal_Select:HandleSelect(mode)
	if not Postal:CanUseInbox() or not self:ValidateSelection() then return end
	Postal:StartBatch(self, selectedMail, selectedCount, not mode, mode and L["Open"] or L["Return"])
end

function Postal_Select:SetRunning(running, returning)
	openButton:SetText(running and not returning and L["In Progress"] or L["Open"])
	returnButton:SetText(running and returning and L["In Progress"] or L["Return"])
	openButton:SetShown(not running or not returning)
	returnButton:SetShown(not running or returning)
	if not running then self:ClearSelection() end
	self:InboxFrame_Update()
end

function Postal_Select:InboxFrame_Update()
	local busy = Postal.batch or OpenAllMailButton and OpenAllMailButton.workState
	if not busy then self:ValidateSelection() end
	local selected = not busy and next(selectedMail) ~= nil
	openButton:SetEnabled(selected)
	returnButton:SetEnabled(selected)
	local offset = ((InboxFrame.pageNum or 1) - 1) * INBOXITEMS_TO_DISPLAY
	local count = GetInboxNumItems() or 0
	for i = 1, INBOXITEMS_TO_DISPLAY do
		local index = i + offset
		local box = _G["PostalInboxCB"..i]
		box:SetShown(not busy and index <= count)
		box:SetChecked(selectedMail[index] ~= nil)
	end
end

function Postal_Select:Reset()
	if Postal.batch and Postal.batch.owner == self then Postal:EndBatch() end
	Postal:CancelMailDialogs()
	self:ClearSelection()
end

function Postal_Select.SetKeepFreeSpace(dropdownbutton, arg1, arg2, checked)
	Postal.db.profile.Select.KeepFreeSpace = arg1
end

function Postal_Select.ModuleMenu(self, level)
	if not level then return end
	local info = self.info
	wipe(info)
	if level == 1 + self.levelAdjust then
		info.keepShownOnClick = 1

		info.text = L["Keep free space"]
		info.hasArrow = 1
		info.value = "KeepFreeSpace"
		info.func = self.UncheckHack
		UIDropDownMenu_AddButton(info, level)

		info.text = L["Verbose mode"]
		info.hasArrow = nil
		info.value = nil
		info.func = Postal.SaveOption
		info.arg1 = "Select"
		info.arg2 = "SpamChat"
		info.checked = Postal.db.profile.Select.SpamChat
		UIDropDownMenu_AddButton(info, level)

	elseif level == 2 + self.levelAdjust then
		if UIDROPDOWNMENU_MENU_VALUE == "KeepFreeSpace" then
			local keepFree = Postal.db.profile.Select.KeepFreeSpace
			info.func = Postal_Select.SetKeepFreeSpace
			for _, v in ipairs(Postal.keepFreeOptions) do
				info.text = v
				info.checked = v == keepFree
				info.arg1 = v
				UIDropDownMenu_AddButton(info, level)
			end
		end
	end
end

