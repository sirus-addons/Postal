local Postal = LibStub("AceAddon-3.0"):GetAddon("Postal")
local Postal_TradeBlock = Postal:NewModule("TradeBlock", "AceEvent-3.0")
local L = LibStub("AceLocale-3.0"):GetLocale("Postal")
Postal_TradeBlock.description = L["Block incoming trade requests while in a mail session."]

function Postal_TradeBlock:OnEnable()
	self:RegisterEvent("MAIL_SHOW")
end

local tradesBlocked, petitionRegistered

function Postal_TradeBlock:OnDisable()
	self:Reset()
end

function Postal_TradeBlock:MAIL_SHOW()
	if tradesBlocked or petitionRegistered or IsAddOnLoaded("Lexan") then return end
	if PetitionFrame and PetitionFrame:IsEventRegistered("PETITION_SHOW") then
		PetitionFrame:UnregisterEvent("PETITION_SHOW")
		petitionRegistered = true
	end
	if GetCVar("BlockTrades") == "0" then
		SetCVar("BlockTrades", 1)
		tradesBlocked = true
	end
	if tradesBlocked or petitionRegistered then
		self:RegisterEvent("MAIL_CLOSED", "Reset")
		self:RegisterEvent("PLAYER_LEAVING_WORLD", "Reset")
	end
end

function Postal_TradeBlock:Reset()
	self:UnregisterEvent("MAIL_CLOSED")
	self:UnregisterEvent("PLAYER_LEAVING_WORLD")
	if tradesBlocked and GetCVar("BlockTrades") == "1" then SetCVar("BlockTrades", 0) end
	if petitionRegistered then
		ClosePetition()
		PetitionFrame:RegisterEvent("PETITION_SHOW")
	end
	tradesBlocked, petitionRegistered = nil, nil
end
