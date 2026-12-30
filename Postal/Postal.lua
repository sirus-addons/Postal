local Postal = LibStub("AceAddon-3.0"):NewAddon("Postal", "AceEvent-3.0", "AceHook-3.0")
local L = LibStub("AceLocale-3.0"):GetLocale("Postal")
_G["Postal"] = Postal

-- defaults for storage
local defaults = {
	profile = {
		ModuleEnabledState = {
			["*"] = true
		},
		OpenSpeed = 0.50,
		Select = {
			SpamChat = true,
			KeepFreeSpace = 1,
		},
		OpenAll = {
			AHCancelled = true,
			AHExpired = true,
			AHOutbid = true,
			AHSuccess = true,
			AHWon = true,
			NeutralAHCancelled = true,
			NeutralAHExpired = true,
			NeutralAHOutbid = true,
			NeutralAHSuccess = true,
			NeutralAHWon = true,
			Attachments = true,
			SpamChat = true,
			KeepFreeSpace = 1,
		},
		Express = {
			EnableAltClick = true,
			AutoSend = false,
			MultiItemTooltip = true,
		},
		BlackBook = {
			AutoFill = true,
			contacts = {},
			recent = {},
			AutoCompleteAlts = true,
			AutoCompleteRecent = true,
			AutoCompleteContacts = true,
			AutoCompleteFriends = true,
			AutoCompleteGuild = true,
			ExcludeRandoms = true,
			DisableBlizzardAutoComplete = false,
			UseAutoComplete = true,
		},
	},
	global = {
		BlackBook = {
			alts = {},
		},
	},
}
local _G = getfenv(0)
local t = {}
local aboutFrame
Postal.keepFreeOptions = {0, 1, 2, 3, 5, 10, 15, 20, 25, 30}

-- Use a common frame and setup some common functions for the Postal dropdown menus
local Postal_DropDownMenu = CreateFrame("Frame", "Postal_DropDownMenu")
Postal_DropDownMenu.displayMode = "MENU"
Postal_DropDownMenu.info = {}
Postal_DropDownMenu.levelAdjust = 0
Postal_DropDownMenu.UncheckHack = function(dropdownbutton)
	_G[dropdownbutton:GetName().."Check"]:Hide()
end
Postal_DropDownMenu.HideMenu = function()
	if UIDROPDOWNMENU_OPEN_MENU == Postal_DropDownMenu then
		CloseDropDownMenus()
	end
end

-- Functions for long subject mouseover
local function subjectHoverIn(self)
	local s = _G[self:GetName().."Subject"]
	if s and s:GetText() and s:GetStringWidth() + 25 > s:GetWidth() then
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText(s:GetText())
		GameTooltip:Show()
	end
end
local function subjectHoverOut(self)
	if GameTooltip:IsOwned(self) then
		GameTooltip:Hide()
	end
end


---------------------------
-- Postal Core Functions --
---------------------------

function Postal:OnInitialize()
	-- Version number
	if not self.version then self.version = GetAddOnMetadata("Postal", "Version") end

	-- Initialize database
	self.db = LibStub("AceDB-3.0"):New("Postal3DB", defaults)
	self.db.RegisterCallback(self, "OnProfileChanged", "OnProfileChanged")
	self.db.RegisterCallback(self, "OnProfileCopied", "OnProfileChanged")
	self.db.RegisterCallback(self, "OnProfileReset", "OnProfileChanged")

	-- Enable/disable modules based on saved settings
	for name, module in self:IterateModules() do
		module:SetEnabledState(self.db.profile.ModuleEnabledState[name] or false)
		if module.OnEnable then
			hooksecurefunc(module, "OnEnable", self.OnModuleEnable_Common) -- Posthook
		end
	end

	-- Register events
	self:RegisterEvent("MAIL_CLOSED")
	self:RegisterEvent("PLAYER_LEAVING_WORLD", "StopMailActions")
	InboxFrame:HookScript("OnHide", function() Postal:StopMailActions() end)

	-- Create the Menu Button
	local Postal_ModuleMenuButton = CreateFrame("Button", "Postal_ModuleMenuButton", MailFrame)
	Postal_ModuleMenuButton:SetWidth(25)
	Postal_ModuleMenuButton:SetHeight(25)
	Postal_ModuleMenuButton:SetPoint("TOPRIGHT", -23, 0)
	Postal_ModuleMenuButton:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIcon-ScrollDown-Up")
	Postal_ModuleMenuButton:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Round")
	Postal_ModuleMenuButton:SetDisabledTexture("Interface\\ChatFrame\\UI-ChatIcon-ScrollDown-Disabled")
	Postal_ModuleMenuButton:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIcon-ScrollDown-Down")
	Postal_ModuleMenuButton:SetScript("OnClick", function(self, button, down)
		if Postal_DropDownMenu.initialize ~= Postal.Menu then
			CloseDropDownMenus()
			Postal_DropDownMenu.initialize = Postal.Menu
		end
		ToggleDropDownMenu(1, nil, Postal_DropDownMenu, self:GetName(), 0, 0)
	end)
	Postal_ModuleMenuButton:SetScript("OnHide", Postal_DropDownMenu.HideMenu)

	for i = 1, INBOXITEMS_TO_DISPLAY do
		local mail = _G["MailItem"..i]
		mail:HookScript("OnEnter", subjectHoverIn)
		mail:HookScript("OnLeave", subjectHoverOut)
	end

	-- To fix Blizzard's bug caused by the new "self:SetFrameLevel(2);"
	hooksecurefunc("UIDropDownMenu_CreateFrames", Postal.FixMenuFrameLevels)

	self.OnInitialize = nil
end

function Postal:OnProfileChanged(event, database, newProfileKey)
	self:StopMailActions()
	for name, module in self:IterateModules() do
		if self.db.profile.ModuleEnabledState[name] then
			module:Enable()
			if module.RefreshOptions then module:RefreshOptions() end
		else
			module:Disable()
		end
	end
end

function Postal:OnModuleEnable_Common()
	-- If the module is enabled with the MailFrame open (at mailbox)
	-- run the MAIL_SHOW() event function
	if self.MAIL_SHOW and MailFrame:IsVisible() then
		self:MAIL_SHOW()
	end
end

-- Hides the minimap unread mail button if there are no unread mail on closing the mailbox.
-- Does not scan past the first 50 items since only the first 50 are viewable.
function Postal:MAIL_CLOSED()
	self:StopMailActions()
	local shown, total = GetInboxNumItems()
	if not MiniMapMailFrame or not shown or (total and total > shown) or (shown == 0 and HasNewMail()) then return end
	for i = 1, GetInboxNumItems() do
		if not select(9, GetInboxHeaderInfo(i)) then return end
	end
	MiniMapMailFrame:Hide()
	local parent = MiniMapMailFrame:GetParent()
	if parent and parent.Layout then parent:Layout() end
end

function Postal:Print(...)
	local text = "|cff33ff99Postal|r:"
	for i = 1, select("#", ...) do
		text = text.." "..tostring(select(i, ...))
	end
	print(text)
end

function Postal.SaveOption(dropdownbutton, arg1, arg2, checked)
	Postal.db.profile[arg1][arg2] = checked
end

function Postal.ToggleModule(dropdownbutton, arg1, arg2, checked)
	Postal:StopMailActions()
	Postal.db.profile.ModuleEnabledState[arg1] = checked
	if checked then arg2:Enable() else arg2:Disable() end
end

function Postal.SetOpenSpeed(dropdownbutton, arg1, arg2, checked)
	Postal.db.profile.OpenSpeed = arg1
end

function Postal.ProfileFunc(dropdownbutton, arg1, arg2, checked)
	if arg1 == "NewProfile" then
		StaticPopup_Show("POSTAL_NEW_PROFILE")
	else
		Postal.db[arg1](Postal.db, arg2)
	end
	CloseDropDownMenus()
end

local function SetNewProfile(editBox)
	local name = strtrim(editBox:GetText())
	if name == "" then return end
	Postal.db:SetProfile(name)
	return true
end

StaticPopupDialogs["POSTAL_NEW_PROFILE"] = {
	text = L["New Profile Name:"],
	button1 = ACCEPT,
	button2 = CANCEL,
	hasEditBox = 1,
	maxLetters = 128,
	editBoxWidth = 250,
	OnAccept = function(self)
		return not SetNewProfile(self.editBox)
	end,
	OnShow = function(self)
		self.editBox:SetText(Postal.db:GetCurrentProfile())
		self.editBox:HighlightText()
		self.editBox:SetFocus()
	end,
	OnHide = function(self) self.editBox:ClearFocus() end,
	EditBoxOnEnterPressed = function(self)
		if SetNewProfile(self) then self:GetParent():Hide() end
	end,
	EditBoxOnEscapePressed = function(self) self:GetParent():Hide() end,
	timeout = 0,
	exclusive = 1,
	whileDead = 1,
	hideOnEscape = 1
}

local confirmation

function Postal:CancelMailDialogs()
	confirmation = nil
	StaticPopup_Hide("POSTAL_RETURN_MAIL")
	StaticPopup_Hide("POSTAL_DELETE_MAIL")
	StaticPopup_Hide("POSTAL_DELETE_MONEY")
	StaticPopup_Hide("POSTAL_DELETE_EMPTY")
end

function Postal:ConfirmMailAction(which, action, label, money)
	self:CancelMailDialogs()
	confirmation = { action = action, money = money }
	if not StaticPopup_Show(which, label, nil, confirmation) then confirmation = nil end
end

function Postal.AcceptMailAction(self, data)
	self.timeLeft = nil
	if not data or data ~= confirmation then return end
	confirmation = nil
	if Postal:CanUseInbox() then data.action() end
end

function Postal.CancelMailAction(self, data)
	self.timeLeft = nil
	if confirmation == data then confirmation = nil end
end

StaticPopupDialogs["POSTAL_RETURN_MAIL"] = {
	text = CONFIRM_RETURN_INBOX_ITEM_TEXT,
	button1 = YES,
	button2 = NO,
	OnAccept = Postal.AcceptMailAction,
	OnShow = StaticPopupDialogs["CONFIRM_RETURN_INBOX_ITEM"].OnShow,
	OnUpdate = StaticPopupDialogs["CONFIRM_RETURN_INBOX_ITEM"].OnUpdate,
	OnCancel = Postal.CancelMailAction,
	timeout = 0,
	hideOnEscape = 1
}

function Postal.Menu(self, level)
	if not level then return end
	local info = self.info
	wipe(info)
	if level == 1 then
		info.isTitle = 1
		info.text = "Postal"
		info.notCheckable = 1
		UIDropDownMenu_AddButton(info, level)

		info.disabled = nil
		info.isTitle = nil
		info.notCheckable = nil

		info.keepShownOnClick = 1
		for name, module in Postal:IterateModules() do
			info.text = L[name]
			info.func = Postal.ToggleModule
			info.arg1 = name
			info.arg2 = module
			info.checked = module:IsEnabled()
			info.hasArrow = module.ModuleMenu ~= nil
			info.value = module
			UIDropDownMenu_AddButton(info, level)
		end

		wipe(info)
		info.disabled = 1
		UIDropDownMenu_AddButton(info, level)
		info.disabled = nil

		info.text = L["Opening Speed"]
		info.func = self.UncheckHack
		info.notCheckable = 1
		info.keepShownOnClick = 1
		info.hasArrow = 1
		info.value = "OpenSpeed"
		UIDropDownMenu_AddButton(info, level)

		info.text = L["Profile"]
		info.func = self.UncheckHack
		info.value = "Profile"
		UIDropDownMenu_AddButton(info, level)

		wipe(info)
		info.notCheckable = 1
		info.text = L["Help"]
		info.func = Postal.About
		UIDropDownMenu_AddButton(info, level)

		info.disabled = 1
		info.text = nil
		info.func = nil
		UIDropDownMenu_AddButton(info, level)

		info.disabled = nil
		info.text = CLOSE
		info.func = self.HideMenu
		info.tooltipTitle = CLOSE
		UIDropDownMenu_AddButton(info, level)

	elseif level == 2 then
		if UIDROPDOWNMENU_MENU_VALUE == "OpenSpeed" then
			local speed = Postal.db.profile.OpenSpeed
			for i = 0, 13 do
				local s = 0.3 + i*0.05
				info.text = format("%0.2f", s)
				info.func = Postal.SetOpenSpeed
				info.checked = s == speed
				info.arg1 = s
				UIDropDownMenu_AddButton(info, level)
			end
			for i = 0, 8 do
				local s = 1 + i*0.5
				info.text = format("%0.2f", s)
				info.func = Postal.SetOpenSpeed
				info.checked = s == speed
				info.arg1 = s
				UIDropDownMenu_AddButton(info, level)
			end

		elseif UIDROPDOWNMENU_MENU_VALUE == "Profile" then
			-- Profile stuff
			info.hasArrow = 1
			info.keepShownOnClick = 1
			info.func = self.UncheckHack
			info.notCheckable = 1

			info.text = L["Choose"]
			info.value = "SetProfile"
			UIDropDownMenu_AddButton(info, level)

			info.text = L["Copy From"]
			info.value = "CopyProfile"
			UIDropDownMenu_AddButton(info, level)

			info.text = L["Delete"]
			info.value = "DeleteProfile"
			UIDropDownMenu_AddButton(info, level)

			info.hasArrow = nil
			info.keepShownOnClick = nil
			info.func = Postal.ProfileFunc
			info.arg1 = "NewProfile"
			info.text = L["New Profile"]
			UIDropDownMenu_AddButton(info, level)

			info.text = L["Reset Profile"]
			info.func = Postal.ProfileFunc
			info.arg1 = "ResetProfile"
			info.arg2 = nil
			UIDropDownMenu_AddButton(info, level)

		elseif type(UIDROPDOWNMENU_MENU_VALUE) == "table" and UIDROPDOWNMENU_MENU_VALUE.ModuleMenu then
			-- Submenus for modules
			self.levelAdjust = 1
			UIDROPDOWNMENU_MENU_VALUE.ModuleMenu(self, level)
			self.levelAdjust = 0
			self.module = UIDROPDOWNMENU_MENU_VALUE
		end

	elseif level == 3 then
		if UIDROPDOWNMENU_MENU_VALUE == "SetProfile" then
			local cur = Postal.db:GetCurrentProfile()
			Postal.db:GetProfiles(t)
			table.sort(t)
			info.func = Postal.ProfileFunc
			info.arg1 = "SetProfile"
			for i = 1, #t do
				local s = t[i]
				info.text = s
				info.arg2 = s
				info.checked = cur == s
				UIDropDownMenu_AddButton(info, level)
			end

		elseif UIDROPDOWNMENU_MENU_VALUE == "CopyProfile" or UIDROPDOWNMENU_MENU_VALUE == "DeleteProfile" then
			local cur = Postal.db:GetCurrentProfile()
			Postal.db:GetProfiles(t)
			table.sort(t)
			info.func = Postal.ProfileFunc
			info.arg1 = UIDROPDOWNMENU_MENU_VALUE
			info.notCheckable = 1
			for i = 1, #t do
				local s = t[i]
				if s ~= cur then
					info.text = s
					info.arg2 = s
					UIDropDownMenu_AddButton(info, level)
				end
			end

		elseif self.module and self.module.ModuleMenu then
			self.levelAdjust = 1
			self.module.ModuleMenu(self, level)
			self.levelAdjust = 0
		end

	elseif level > 3 then
		if self.module and self.module.ModuleMenu then
			self.levelAdjust = 1
			self.module.ModuleMenu(self, level)
			self.levelAdjust = 0
		end

	end
end

function Postal:CreateAboutFrame()
	if not aboutFrame and Chatter and ChatterCopyFrame then
		aboutFrame = ChatterCopyFrame
		aboutFrame.editBox = Chatter:GetModule("Chat Copy").editBox
	end
	if not aboutFrame or not aboutFrame.editBox then
		aboutFrame = CreateFrame("Frame", "PostalAboutFrame", UIParent)
		tinsert(UISpecialFrames, "PostalAboutFrame")
		aboutFrame:SetBackdrop({
			bgFile = [[Interface\DialogFrame\UI-DialogBox-Background]],
			edgeFile = [[Interface\DialogFrame\UI-DialogBox-Border]],
			tile = true, tileSize = 16, edgeSize = 16,
			insets = { left = 3, right = 3, top = 5, bottom = 3 }
		})
		aboutFrame:SetBackdropColor(0,0,0,1)
		aboutFrame:SetWidth(500)
		aboutFrame:SetHeight(400)
		aboutFrame:SetPoint("CENTER", UIParent, "CENTER")
		aboutFrame:Hide()
		aboutFrame:SetFrameStrata("DIALOG")

		local scrollArea = CreateFrame("ScrollFrame", "PostalAboutScroll", aboutFrame, "UIPanelScrollFrameTemplate")
		scrollArea:SetPoint("TOPLEFT", aboutFrame, "TOPLEFT", 8, -30)
		scrollArea:SetPoint("BOTTOMRIGHT", aboutFrame, "BOTTOMRIGHT", -30, 8)

		local editBox = CreateFrame("EditBox", nil, aboutFrame)
		editBox:SetMultiLine(true)
		editBox:SetMaxLetters(99999)
		editBox:EnableMouse(true)
		editBox:SetAutoFocus(false)
		editBox:SetFontObject(ChatFontNormal)
		editBox:SetWidth(400)
		editBox:SetHeight(270)
		editBox:SetScript("OnEscapePressed", function() aboutFrame:Hide() end)
		aboutFrame.editBox = editBox

		scrollArea:SetScrollChild(editBox)

		local close = CreateFrame("Button", nil, aboutFrame, "UIPanelCloseButton")
		close:SetPoint("TOPRIGHT", aboutFrame, "TOPRIGHT")
	end
	Postal.CreateAboutFrame = nil -- Kill ourselves
end

function Postal.About()
	if Postal.CreateAboutFrame then Postal:CreateAboutFrame() end
	local version = GetAddOnMetadata("Postal", "Version")
	wipe(t)
	tinsert(t, "|cFFFFCC00"..GetAddOnMetadata("Postal", "Title").." v"..version.."|r")
	tinsert(t, "-----")
	tinsert(t, "")
	for name, module in Postal:IterateModules() do
		tinsert(t, "|cffffcc00"..name.."|r")
		if module.description then
			tinsert(t, module.description)
		end
		if module.description2 then
			tinsert(t, "")
			tinsert(t, module.description2)
		end
		tinsert(t, "")
	end
	tinsert(t, "-----")
	tinsert(t, L["Please post bugs or suggestions at the wowace forums thread at |cFF00FFFFhttp://forums.wowace.com/showthread.php?t=3909|r. When posting bugs, indicate your locale and Postal's version number v%s."]:format(version))
	tinsert(t, "")
	tinsert(t, "- Xinhuan (Blackrock US Alliance)")
	tinsert(t, "")
	aboutFrame.editBox:SetText(table.concat(t, "\n"))
	aboutFrame:Show()
	wipe(t) -- For garbage collection
end

-- To fix Blizzard's bug caused by the new "self:SetFrameLevel(2);"
local function FixFrameLevel(level, ...)
	for i = 1, select("#", ...) do
		local button = select(i, ...)
		button:SetFrameLevel(level)
	end
end
function Postal.FixMenuFrameLevels()
	if UIDROPDOWNMENU_OPEN_MENU ~= Postal_DropDownMenu and UIDROPDOWNMENU_INIT_MENU ~= Postal_DropDownMenu then return end
	for i = 1, 3 do
		local f = _G["DropDownList"..i]
		if f then
			FixFrameLevel(f:GetFrameLevel() + 2, f:GetChildren())
		end
	end
end

---------------------------
-- Common Mail Functions --
---------------------------

local function Flag(value)
	return value and value ~= 0 or false
end

function Postal:ReadMail(index)
	local _, paper, sender, subject, money, cod, days, count, _, returned, _, reply, gm = GetInboxHeaderInfo(index)
	if type(money) ~= "number" or type(cod) ~= "number" or type(days) ~= "number" or not subject then return end
	local mail = {
		paper = paper, sender = sender, subject = subject, money = money, cod = cod, days = days, readAt = GetTime(),
		returned = Flag(returned), reply = Flag(reply), gm = Flag(gm), items = {}, count = 0,
	}
	if count and count ~= 0 then
		for slot = 1, ATTACHMENTS_MAX_RECEIVE do
			if C_Mail.HasInboxItem(index, slot) then
				local present, id, prop, unique, enchant, a, b, c = GetInboxItemEx(index, slot)
				local _, _, amount = GetInboxItem(index, slot)
				local item = present and id and id ~= 0 and id or GetInboxItemLink(index, slot)
				if not item then return end
				mail.items[slot] = table.concat({item, prop or 0, unique or 0, enchant or 0, a or 0, b or 0, c or 0, amount or 0}, ":")
				mail.count = mail.count + 1
			end
		end
		if mail.count == 0 or (type(count) == "number" and mail.count ~= count) then return end
	end
	return mail
end

function Postal:SameMail(before, after, taken)
	if not before or not after or before.sender ~= after.sender or before.subject ~= after.subject
		or before.cod ~= after.cod or before.returned ~= after.returned or before.gm ~= after.gm
		or before.reply ~= after.reply or before.paper ~= after.paper
		or after.days > before.days or (before.days - after.days) * 86400 > after.readAt - before.readAt + 65
		or after.money ~= (taken == "money" and 0 or before.money)
		or after.count ~= before.count - (type(taken) == "number" and 1 or 0) then return false end
	for slot, item in pairs(before.items) do
		if slot ~= taken and after.items[slot] ~= item then return false end
	end
	return true
end

function Postal:SelectionValid(selection, count)
	if GetInboxNumItems() ~= count then return false end
	for index, mail in pairs(selection) do
		if not self:SameMail(mail, self:ReadMail(index)) then return false end
	end
	return true
end

local function NativeBusy()
	return OpenAllMailButton and OpenAllMailButton.workState
end

function Postal:MailBusy()
	return self.sending or self.batch or NativeBusy() or C_Mail.IsCommandPending()
end

function Postal:CanUseInbox()
	return not self.attaching and not self:MailBusy() and InboxFrame:IsVisible() and not InboxFrame.WaitFrame:IsShown()
end

local timer = CreateFrame("Frame")
timer:Hide()
timer:SetScript("OnUpdate", function(self, elapsed)
	self.delay = self.delay - elapsed
	if self.delay <= 0 then
		self:Hide()
		Postal:ProcessNext()
	end
end)

local function Schedule(delay)
	timer.delay = delay
	timer:Show()
end

function Postal:DisableInbox(disable)
	if disable then
		InboxFrame.WaitFrame:Show()
	elseif not NativeBusy() then
		InboxFrame.WaitFrame:Hide()
	end
	for i = 1, INBOXITEMS_TO_DISPLAY do
		local row = _G["MailItem"..i]
		row:EnableMouse(not disable)
		row.Button:EnableMouse(not disable)
	end
end

function Postal:EndBatch(reason)
	local batch = self.batch
	if not batch then return end
	self.batch = nil
	timer:Hide()
	self:UnregisterEvent("UI_ERROR_MESSAGE")
	self:UnregisterEvent("MAIL_FAILED")
	self:DisableInbox(false)
	batch.owner:SetRunning(false)
	if InboxFrame:IsVisible() then
		local lastPage = math.max(1, math.ceil((GetInboxNumItems() or 0) / INBOXITEMS_TO_DISPLAY))
		InboxFrame.pageNum = math.min(InboxFrame.pageNum or 1, lastPage)
		InboxFrame_Update()
	end
	if reason then
		self:Print(reason)
	elseif batch.skipped then
		self:Print(L["Some Messages May Have Been Skipped."])
	end
	if not reason and not batch.returning and batch.collected and IsAddOnLoaded("MrPlow") and MrPlow then
		if MrPlow.DoStuff then MrPlow:DoStuff("stack")
		elseif MrPlow.ParseInventory then MrPlow:ParseInventory() end
	end
end

function Postal:StopMailActions()
	self:CancelMailDialogs()
	if self.batch then self:EndBatch(L["Some Messages May Have Been Skipped."]) end
	local selection = self:GetModule("Select", true)
	if selection and selection:IsEnabled() then selection:ClearSelection() end
end

function Postal:MAIL_FAILED()
	if self.batch and self.batch.pending then self.batch.failed = true end
end

function Postal:UI_ERROR_MESSAGE(event, code, message)
	local batch = self.batch
	if not batch or type(batch.pending) ~= "number" then return end
	local errorText = message or code
	if errorText == ERR_INV_FULL then
		batch.full = true
		batch.failed = true
	elseif errorText == ERR_ITEM_MAX_COUNT then
		batch.failed = true
	end
end

local function HasSpace(keep)
	if keep <= 0 then return true end
	local free = 0
	for bag = 0, NUM_BAG_SLOTS do
		local slots, family = GetContainerNumFreeSlots(bag)
		if family == 0 then free = free + (slots or 0) end
	end
	if free > keep then return true end
	Postal:Print(format(L["Not taking more items as there are now only %d regular bagslots free."], free))
	return false
end

local function NextMessage(batch)
	batch.messages[batch.index] = nil
	batch.index = batch.index - 1
	batch.slot = ATTACHMENTS_MAX_RECEIVE
	batch.logged = false
end

local function CheckResult(batch)
	local index, pending = batch.index, batch.pending
	local old = batch.messages[index]
	local count = GetInboxNumItems()
	if count == batch.count - 1 and (pending == "return" or pending == "money" and old.count == 0
		or type(pending) == "number" and old.count == 1 and old.money == 0) then
		batch.count = count
		NextMessage(batch)
	elseif count ~= batch.count then
		return false
	else
		local now = Postal:ReadMail(index)
		if Postal:SameMail(old, now) then
			if not batch.failed then return nil end
			batch.skipped = true
			if type(pending) == "number" then batch.slot = pending - 1 else NextMessage(batch) end
		elseif pending ~= "return" and Postal:SameMail(old, now, pending) then
			batch.messages[index] = now
			if pending == "money" then NextMessage(batch) else batch.slot = pending - 1 end
		else
			return false
		end
	end
	if not batch.failed then batch.collected = true end
	batch.pending, batch.failed = nil, nil
	return true
end

local function Issue(batch, command)
	batch.pending = command
	batch.timeout = GetTime() + 12
	Schedule(batch.speed)
	if command == "return" then
		ReturnInboxItem(batch.index)
	elseif command == "money" then
		TakeInboxMoney(batch.index)
	else
		TakeInboxItem(batch.index, command)
	end
end

function Postal:ProcessNext()
	local batch = self.batch
	if not batch then return end
	if not InboxFrame:IsVisible() or NativeBusy() or not batch.owner:IsEnabled() then
		return self:EndBatch(L["Some Messages May Have Been Skipped."])
	end
	if batch.timeout and GetTime() >= batch.timeout then
		return self:EndBatch(L["No mail response. Processing stopped."])
	end
	if C_Mail.IsCommandPending() then return Schedule(0.15) end
	if batch.pending then
		local finished = CheckResult(batch)
		if finished == nil then return Schedule(0.15) end
		if not finished then return self:EndBatch(L["The inbox changed. Select the messages again."]) end
	end
	while batch.index > 0 do
		local index = batch.index
		local mail = batch.messages[index]
		if mail then
			if GetInboxNumItems() ~= batch.count or not self:SameMail(mail, self:ReadMail(index)) then
				return self:EndBatch(L["The inbox changed. Select the messages again."])
			end
			if mail.gm or mail.cod > 0 or batch.returning and (mail.returned or not mail.reply or InboxItemCanDelete(index)) then
				batch.skipped = true
			else
				if batch.verbose and not batch.logged then
					local money = mail.money > 0 and " ["..self:GetMoneyString(mail.money).."]" or ""
					self:Print(format("%s %d: %s%s", batch.label, index, mail.subject, money))
					batch.logged = true
				end
				if batch.returning then return Issue(batch, "return") end
				while batch.slot > 0 and not mail.items[batch.slot] do batch.slot = batch.slot - 1 end
				if batch.slot > 0 then
					if not batch.full and HasSpace(batch.keep) then return Issue(batch, batch.slot) end
					batch.full, batch.skipped = true, true
				end
				if mail.money > 0 and C_Mail.HasInboxMoney(index) then return Issue(batch, "money") end
			end
		end
		NextMessage(batch)
	end
	self:EndBatch()
end

function Postal:StartBatch(owner, selection, count, returning, label)
	if not owner:IsEnabled() or not next(selection) or not self:CanUseInbox() then return end
	if OpenMailFrame:IsShown() then CloseOpenMailFrame() end
	if not self:SelectionValid(selection, count) then
		self:StopMailActions()
		self:Print(L["The inbox changed. Select the messages again."])
		return
	end
	self:CancelMailDialogs()
	local options = self.db.profile[owner:GetName()]
	local messages = {}
	for index, mail in pairs(selection) do messages[index] = mail end
	self.batch = {
		owner = owner, messages = messages, index = count, count = count, slot = ATTACHMENTS_MAX_RECEIVE,
		returning = returning, label = label, verbose = options.SpamChat,
		keep = tonumber(options.KeepFreeSpace) or 1,
		speed = math.max(0.15, tonumber(self.db.profile.OpenSpeed) or 0.5),
	}
	owner:SetRunning(true, returning)
	self:DisableInbox(true)
	self:RegisterEvent("UI_ERROR_MESSAGE")
	self:RegisterEvent("MAIL_FAILED")
	self:ProcessNext()
end

-- Return the type of mail a message subject is
local function SubjectPattern(subject)
	return "^"..gsub(gsub(subject, "[%(%)%.%[%]%*%+%-%?%^%$]", "%%%0"), "%%s", ".*").."$"
end
local SubjectPatterns = {
	AHCancelled = SubjectPattern(AUCTION_REMOVED_MAIL_SUBJECT),
	AHExpired = SubjectPattern(AUCTION_EXPIRED_MAIL_SUBJECT),
	AHOutbid = SubjectPattern(AUCTION_OUTBID_MAIL_SUBJECT),
	AHSuccess = SubjectPattern(AUCTION_SOLD_MAIL_SUBJECT),
	AHWon = SubjectPattern(AUCTION_WON_MAIL_SUBJECT),
}
function Postal:GetMailType(msgSubject)
	if msgSubject then
		for k, v in pairs(SubjectPatterns) do
			if msgSubject:find(v) then return k end
		end
	end
	return "NonAHMail"
end

function Postal:GetMoneyString(money)
	local gold = floor(money / 10000)
	local silver = floor((money - gold * 10000) / 100)
	local copper = money % 100
	if gold > 0 then
		return format(GOLD_AMOUNT_TEXTURE.." "..SILVER_AMOUNT_TEXTURE.." "..COPPER_AMOUNT_TEXTURE, gold, 0, 0, silver, 0, 0, copper, 0, 0)
	elseif silver > 0 then
		return format(SILVER_AMOUNT_TEXTURE.." "..COPPER_AMOUNT_TEXTURE, silver, 0, 0, copper, 0, 0)
	else
		return format(COPPER_AMOUNT_TEXTURE, copper, 0, 0)
	end
end

function Postal:CountItemsAndMoney()
	local numAttach = 0
	local numGold = 0
	for i = 1, GetInboxNumItems() do
		local msgMoney, _, _, msgItem = select(5, GetInboxHeaderInfo(i))
		numAttach = numAttach + (msgItem or 0)
		numGold = numGold + (msgMoney or 0)
	end
	return numAttach, numGold
end
