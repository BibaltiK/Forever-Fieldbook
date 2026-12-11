local _,ns=...

-- Native Bestiary tooltips: confirmed ability names, defenses, behaviours and
-- kill counts, plus the Ctrl-expanded details. The bootstrap attaches getters so
-- each tooltip reads the current journal and settings.
local O={}
ns.BestiaryTooltips=O
local Tr=ns.Tr
local function translatedList(values)
    local result={}
    for i,value in ipairs(values) do result[i]=Tr(value) end
    return table.concat(result,", ")
end
local S=ns.Secrets
local public, publicString, positiveID = S.Public, S.String, S.PositiveID
local readTrue, valueState = S.ReadTrue, S.ValueState
local npcID=ns.BestiaryTargets.NpcID
local diagnostics=ns.BestiaryObserver.diagnostics
local tooltipCreatureID, refreshingTooltip
local tooltipStatus = "No tooltip callback yet."
local env

function O.Attach(getters)
    env=getters
end

function O.Status() return tooltipStatus end

-- Display metadata is requested only for saved, visible, confirmed abilities.
-- Never persist descriptions or inspect restricted spell values.
local function spellDisplay(ability)
    if not ability or not positiveID(ability.spellID) then return end
    local icon, description
    local iconAPI = C_Spell and C_Spell.GetSpellTexture or GetSpellTexture
    if type(iconAPI) == "function" then
        local ok, value = pcall(iconAPI, ability.spellID)
        if ok and (positiveID(value) or publicString(value)) then icon = value end
    end
    local descriptionAPI = C_Spell and C_Spell.GetSpellDescription or GetSpellDescription
    if type(descriptionAPI) == "function" then
        local ok, value = pcall(descriptionAPI, ability.spellID)
        if ok and publicString(value) then description = value end
    end
    return icon, description
end

function O.RefreshAbility()
    local tooltip = GameTooltip
    if refreshingTooltip or not tooltipCreatureID or not tooltip
        or not readTrue(tooltip.IsShown, tooltip) or type(tooltip.SetUnit) ~= "function" then return end
    local ok, _, unit = pcall(tooltip.GetUnit, tooltip)
    if not ok or not publicString(unit) or npcID(unit) ~= tooltipCreatureID then return end
    -- Rebuild the native unit tooltip so Ctrl changes cannot append duplicate lines.
    refreshingTooltip = true
    pcall(tooltip.SetUnit, tooltip, unit)
    refreshingTooltip = false
end

local BOAR_FAMILY_ID = 5

function O.AddTooltip(tooltip)
    local db, trackingDB, journal = env.db(), env.trackingDB(), env.journal()
    if env.paused() then return end
    if not db or tooltip ~= GameTooltip then return end
    tooltipCreatureID = nil
    if db.showTooltips == false then tooltipStatus = "Fieldbook tooltips disabled."; return end
    diagnostics.tooltips = diagnostics.tooltips + 1
    local ok, name, unit = pcall(tooltip.GetUnit, tooltip)
    if not ok then tooltipStatus = "GetUnit: API ERROR."; return end
    if not publicString(unit) then tooltipStatus = "GetUnit token: " .. valueState(unit) .. "."; return end
    if publicString(name) and name == "Buck" and readTrue(UnitIsUnit, unit, "pet") then
        local _, class = UnitClass("player")
        local _, familyID = UnitCreatureFamily("pet")
        if publicString(class) and class == "HUNTER" and public(familyID) and familyID == BOAR_FAMILY_ID then
            tooltip:AddLine(Tr("Diet: Books"), 128/255, 208/255, 1)
            tooltipStatus = "Added Buck's diet."
            return
        end
    end
    local id, reason = npcID(unit)
    if not id then tooltipStatus = reason; return end
    local creature = id and trackingDB.bestiary.creatures[id]
    if journal then

        journal:ObserveTameability(unit)
        local names = journal:ConfirmedNames(id)
        local resistances, immunities = journal:TooltipDefenses(id)
        local behaviours = journal:GetBehaviourTooltips() and journal:TooltipBehaviours(id) or {}
        local _,_,kills=journal:GetKillReward(id)
        local showKills=journal:GetKillCountTooltips() and journal.entries[id]~=nil and kills>0
        if #names == 0 and #resistances == 0 and #immunities == 0 and #behaviours == 0 and not showKills then tooltipStatus = "No selected tooltip facts: review this entry in /fieldbook."; return end
        local expanded = readTrue(IsControlKeyDown)
        local hasDetails = false
        for _, name in ipairs(names) do
            local icon, description = spellDisplay(journal.entries[id].abilities[name])
            local label = icon and ("|T" .. icon .. ":16:16:0:0|t " .. name) or name
            tooltip:AddLine(label, 1, 1, 1, true)
            if description then
                hasDetails = true
                if expanded then tooltip:AddLine(description, 1, 0.82, 0.14, true) end
            end
        end
        if #names > 0 then tooltipCreatureID = id end
        if hasDetails and not expanded then
            tooltip:AddLine(Tr("(Ctrl for details)"), 0.6, 0.6, 0.6, true)
        end
        if #resistances > 0 then
            tooltip:AddLine(string.format(Tr("Resists: %s"), translatedList(resistances)), 0.65, 0.8, 1, true)
        end
        if #immunities > 0 then
            tooltip:AddLine(string.format(Tr("Immune: %s"), translatedList(immunities)), 1, 0.65, 0.5, true)
        end
        if #behaviours>0 then
            tooltip:AddLine(translatedList(behaviours),0.72,0.80,0.72,true)
        end
        if showKills then
            tooltip:AddLine(string.format(Tr("Kills: %s"), kills),1,0.82,0.14)
        end
        tooltipStatus = "Added " .. #names .. " confirmed ability names, " .. (#resistances + #immunities) .. " known defenses and " .. #behaviours .. " behaviour traits" .. (showKills and " and kill count." or ".")
        return
    end
    if not creature then tooltipStatus = "Eligible NPC, but no saved observations for this creature ID."; return end
    local names, seen = {}, {}
    local function include(name)
        if publicString(name) and not seen[name] then
            seen[name] = true
            names[#names + 1] = name
        end
    end
    for spellID, record in pairs(creature.spells) do
        if positiveID(spellID) and type(record) == "table" and publicString(record.name) then
            include(record.name)
        end
    end
    for name in pairs(creature.names or {}) do include(name) end
    if #names == 0 then tooltipStatus = "NPC record contains no displayable observed names."; return end
    tooltipStatus = "Added " .. #names .. " observed ability names."
    table.sort(names)
    tooltip:AddLine(Tr("Experienced abilities"), 0.5, 0.82, 1)
    for _, name in ipairs(names) do
        tooltip:AddLine(name, 1, 1, 1, true)
    end
end

function O.AddSpellIDTooltip(tooltip, tooltipData)
    local db = env.db()
    if env.paused() then return end
    -- Forever's native aura-tooltip CVar provides the correct ID for aura
    -- tooltips. Retain this callback only as a fallback for clients without it.
    if type(GetCVarBool) == "function" then return end
    if not db or db.showTooltips == false or db.showSpellIDs ~= true or type(tooltipData) ~= "table" then return end
    local spellID = tooltipData.id
    if not positiveID(spellID) or not tooltip or type(tooltip.AddLine) ~= "function" then return end
    tooltip:AddLine(string.format(Tr("Spell ID: %s"), spellID), 1.00, 0.82, 0.20)
end
