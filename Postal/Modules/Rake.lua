local Postal = LibStub("AceAddon-3.0"):GetAddon("Postal")
local Postal_Rake = Postal:NewModule("Rake", "AceEvent-3.0")
local L = LibStub("AceLocale-3.0"):GetLocale("Postal")
Postal_Rake.description = L["Prints the amount of money collected during a mail session."]

local money

function Postal_Rake:OnEnable()
	self:RegisterEvent("MAIL_SHOW")
end

function Postal_Rake:OnDisable()
	money = nil
end

function Postal_Rake:MAIL_SHOW()
	money = money or GetMoney()
	self:RegisterEvent("MAIL_CLOSED")
end

function Postal_Rake:MAIL_CLOSED()
	self:UnregisterEvent("MAIL_CLOSED")
	local collected = GetMoney() - (money or GetMoney())
	money = nil
	if collected > 0 then
		Postal:Print(L["Collected"].." "..Postal:GetMoneyString(collected))
	end
end
