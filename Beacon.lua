-- Battleground Queue Pushover: paints two 8x8 pixel blocks in the top-left corner of the screen
-- that encode the battleground queue state. Watcher\QueueWatch.ps1 reads them.
--   queued : [blue  | yellow]
--   popped : [magenta | cyan]   (status "confirm": the Enter / Leave Queue popup)
--   other  : hidden
-- Keep these colours in sync with QueueWatch.ps1. Only pure 0/1 channels are used so
-- the in-game Gamma setting can't shift them.

local BLOCK = 8
local COLORS = {
	queued = { { 0, 0, 1 }, { 1, 1, 0 } },
	popped = { { 1, 0, 1 }, { 0, 1, 1 } },
}

-- No parent: stays visible when the UI is hidden with Alt-Z.
local beacon = CreateFrame("Frame", "BGQueuePushoverBeacon")
beacon:SetFrameStrata("TOOLTIP")
beacon:SetToplevel(true)
beacon:SetSize(BLOCK * 2, BLOCK)
beacon:Hide()

local left = beacon:CreateTexture(nil, "OVERLAY")
left:SetPoint("TOPLEFT")
left:SetSize(BLOCK, BLOCK)
local right = beacon:CreateTexture(nil, "OVERLAY")
right:SetPoint("TOPLEFT", left, "TOPRIGHT")
right:SetSize(BLOCK, BLOCK)

-- Scale so one UI unit is one physical pixel: the blocks are exactly 8 px whatever the UI scale.
local function Place()
	local _, h = 0, 0
	if GetPhysicalScreenSize then _, h = GetPhysicalScreenSize() end
	beacon:SetScale((h and h > 0) and (768 / h) or 1)
	beacon:ClearAllPoints()
	beacon:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 0, 0)
end

local testUntil = 0
local current

local function QueueState()
	local n = (GetMaxBattlefieldID and GetMaxBattlefieldID()) or MAX_BATTLEFIELD_QUEUES or 3
	local state
	for i = 1, n do
		local status = GetBattlefieldStatus(i)
		if status == "confirm" then return "popped" end
		if status == "queued" then state = "queued" end
	end
	return state
end

local function Refresh()
	local state = (GetTime() < testUntil) and "popped" or QueueState()
	current = state
	local c = state and COLORS[state]
	if not c then beacon:Hide() return end
	left:SetColorTexture(c[1][1], c[1][2], c[1][3], 1)
	right:SetColorTexture(c[2][1], c[2][2], c[2][3], 1)
	beacon:Show()
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_ENTERING_WORLD")
ev:RegisterEvent("UPDATE_BATTLEFIELD_STATUS")
ev:RegisterEvent("DISPLAY_SIZE_CHANGED")
ev:RegisterEvent("UI_SCALE_CHANGED")
ev:SetScript("OnEvent", function(_, event)
	if event ~= "UPDATE_BATTLEFIELD_STATUS" then Place() end
	Refresh()
end)

SLASH_BGQUEUEPUSHOVER1 = "/bgqp"
SlashCmdList.BGQUEUEPUSHOVER = function(msg)
	msg = (msg or ""):lower():match("^%s*(.-)%s*$")
	if msg == "test" then
		testUntil = GetTime() + 15
		Refresh()
		C_Timer.After(15.1, Refresh)
		print("|cff33ff99BG Queue Pushover|r: showing the 'popped' code for 15 seconds.")
	else
		print("|cff33ff99BG Queue Pushover|r: state = " .. (current or "idle") .. ". '/bgqp test' fakes a queue pop for 15 s.")
	end
end
