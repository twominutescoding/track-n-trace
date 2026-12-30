local ADDON, ns = ...
local L = ns.L

-- At a merchant: sell grey items and repair, if turned on. Sales and
-- repairs land in the ledger through the normal money tracking.
local M = {}
ns.Merchant = M

local MAX_PER_VISIT = 80 -- the server drops sells sent too fast; stay polite

function M:SellGreys()
    local sold, value = 0, 0
    for bag = 0, (NUM_BAG_SLOTS or 4) do
        for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if info and info.quality == 0 and not info.hasNoValue and not info.isLocked and sold < MAX_PER_VISIT then
                local link = info.hyperlink or C_Container.GetContainerItemLink(bag, slot)
                local price = link and select(11, C_Item.GetItemInfo(link)) or 0
                if price and price > 0 then
                    C_Container.UseContainerItem(bag, slot)
                    sold = sold + 1
                    value = value + price * (info.stackCount or 1)
                end
            end
        end
    end
    if sold > 0 then ns.Print(L["sold "] .. sold .. (sold == 1 and L[" grey item"] or L[" grey items"]) .. L[" for "] .. ns.FormatMoney(value) .. ".") end
end

function M:Repair()
    if not CanMerchantRepair() then return end
    local cost, canRepair = GetRepairAllCost()
    if ns.IsSecret(cost) or not canRepair or not cost or cost <= 0 then return end
    if GetMoney() < cost then
        ns.Print(L["not enough gold to repair ("] .. ns.FormatMoney(cost) .. ").")
        return
    end
    RepairAllItems()
    ns.Print(L["repaired for "] .. ns.FormatMoney(cost) .. ".")
end

function M:OnShow()
    local s = ns.db and ns.db.settings.merchant
    if not s or InCombatLockdown() then return end
    if s.repair then self:Repair() end
    if s.sellGreys then self:SellGreys() end
end
