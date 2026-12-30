local ADDON, ns = ...
local L = ns.L

-- "Ready to ding": XP waiting in quests you can turn in, and an alert when
-- it is enough to level.
local Q = {}
ns.Quests = Q

local ICON = "Interface\\Icons\\INV_Misc_Book_09"

Q.readyXP, Q.readyCount = 0, 0
local announcedLevel

function Q:Scan()
    local xp, count = 0, 0
    if not (C_QuestLog and C_QuestLog.GetNumQuestLogEntries) then return 0, 0 end
    for i = 1, C_QuestLog.GetNumQuestLogEntries() do
        local info = C_QuestLog.GetInfo(i)
        if info and not info.isHeader and info.questID then
            local ready = C_QuestLog.ReadyForTurnIn and C_QuestLog.ReadyForTurnIn(info.questID)
            if ready == nil then ready = C_QuestLog.IsComplete(info.questID) end
            if not ns.IsSecret(ready) and ready then
                local reward = GetQuestLogRewardXP(info.questID)
                if reward and not ns.IsSecret(reward) and reward > 0 then
                    xp, count = xp + reward, count + 1
                end
            end
        end
    end
    return xp, count
end

function Q:Update()
    if not ns.char then return end
    self.readyXP, self.readyCount = self:Scan()
    local level, cur, max = UnitLevel("player"), UnitXP("player"), UnitXPMax("player")
    if ns.IsSecret(level) or ns.IsSecret(cur) or ns.IsSecret(max) or max <= 0 then return end
    if self.readyXP > 0 and cur + self.readyXP >= max and announcedLevel ~= level then
        announcedLevel = level
        ns.Alerts:Toast({
            icon = ICON, color = ns.UI.C.good,
            title = L["Ready to ding"],
            sub = L["Turn in "] .. self.readyCount .. (self.readyCount == 1 and L[" quest"] or L[" quests"])
                .. L[" for "] .. ns.FormatNumber(self.readyXP) .. L[" XP and reach level "] .. (level + 1),
        })
    end
end
