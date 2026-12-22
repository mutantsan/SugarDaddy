-- Enchant.lua: the plain stats of the enchant on an item (+7 Stamina, +3 All Stats, 1% Dodge). GetItemStats leaves
-- enchants out, so they are read from the tooltip: the lines the item has with its enchant and not without it.
-- Procs, weapon damage, health, mana and resistances have no weight and are left out.
local _, SD = ...

local PER_PERCENT = SD.PER_PERCENT
local ENCHANT = "(item:%d+):(%d+)"
local PREFIX = ENCHANTED_TOOLTIP_LINE and ENCHANTED_TOOLTIP_LINE:match("^(.-)%%s")

local STR, AGI, STA = "ITEM_MOD_STRENGTH_SHORT", "ITEM_MOD_AGILITY_SHORT", "ITEM_MOD_STAMINA_SHORT"
local INT, SPI = "ITEM_MOD_INTELLECT_SHORT", "ITEM_MOD_SPIRIT_SHORT"
local HIT, CRIT, DODGE = "ITEM_MOD_HIT_RATING_SHORT", "ITEM_MOD_CRIT_RATING_SHORT", "ITEM_MOD_DODGE_RATING_SHORT"
local BLOCK, HASTE = "ITEM_MOD_BLOCK_RATING_SHORT", "ITEM_MOD_HASTE_RATING_SHORT"
local SPELL, HEAL = "ITEM_MOD_SPELL_POWER_SHORT", "ITEM_MOD_SPELL_HEALING_DONE_SHORT"
local SPELL_HIT, SPELL_CRIT = "ITEM_MOD_HIT_SPELL_RATING_SHORT", "ITEM_MOD_CRIT_SPELL_RATING_SHORT"
local MP5, ARMOR = "ITEM_MOD_MANA_REGENERATION_SHORT", "RESISTANCE0_NAME"

-- Stat name in lower case -> GetItemStats keys: the client's own names first, then what enchants call them.
local KEYS = {}
for key in pairs(SD.GAME_KEYS) do
    if key ~= "ITEM_MOD_DAMAGE_PER_SECOND_SHORT" and type(_G[key]) == "string" then KEYS[_G[key]:lower()] = { key } end
end
for name, keys in pairs({
    ["strength"] = { STR }, ["agility"] = { AGI }, ["stamina"] = { STA }, ["intellect"] = { INT }, ["spirit"] = { SPI },
    ["all stats"] = { STR, AGI, STA, INT, SPI }, ["stats"] = { STR, AGI, STA, INT, SPI },
    ["armor"] = { ARMOR }, ["reinforced armor"] = { ARMOR },
    ["attack power"] = { "ITEM_MOD_ATTACK_POWER_SHORT" },
    ["ranged attack power"] = { "ITEM_MOD_RANGED_ATTACK_POWER_SHORT" },
    ["defense"] = { "ITEM_MOD_DEFENSE_SKILL_RATING_SHORT" },
    ["defense rating"] = { "ITEM_MOD_DEFENSE_SKILL_RATING_SHORT" },
    ["dodge"] = { DODGE }, ["dodge rating"] = { DODGE }, ["block"] = { BLOCK }, ["block rating"] = { BLOCK },
    ["block value"] = { "ITEM_MOD_BLOCK_VALUE_SHORT" },
    ["hit"] = { HIT }, ["hit rating"] = { HIT }, ["spell hit"] = { SPELL_HIT },
    ["crit"] = { CRIT }, ["critical strike"] = { CRIT }, ["critical strike rating"] = { CRIT },
    ["spell crit"] = { SPELL_CRIT }, ["spell critical strike"] = { SPELL_CRIT },
    ["haste"] = { HASTE }, ["haste rating"] = { HASTE }, ["attack speed"] = { HASTE },
    ["spell power"] = { SPELL }, ["spell damage"] = { SPELL }, ["damage and healing spells"] = { SPELL },
    ["spell damage and healing"] = { SPELL }, ["healing and spell damage"] = { SPELL },
    ["healing"] = { HEAL }, ["healing spells"] = { HEAL }, ["healing power"] = { HEAL },
}) do KEYS[name] = keys end
for _, school in ipairs({ "Fire", "Frost", "Shadow", "Nature", "Arcane", "Holy" }) do
    local key = { "ITEM_MOD_" .. school:upper() .. "_DAMAGE_DONE_SHORT" }
    KEYS[school:lower() .. " damage"], KEYS[school:lower() .. " spell damage"] = key, key
end

local function Add(stats, key, value) stats[key] = (stats[key] or 0) + value end

-- One stat ("+7 Stamina", "Agility +1", "Dodge +1%"); true when it was understood.
local function AddStat(stats, text)
    local mana = text:match("mana.-(%d+) .*5 sec") or text:match("(%d+) mana.*5 sec")
    if mana then
        Add(stats, MP5, tonumber(mana))
        return true
    end
    local value, percent, name = text:match("^%+?(%d+)(%%?) (.+)$")
    if not value then name, value, percent = text:match("^(.-) %+?(%d+)(%%?)$") end
    local keys = name and KEYS[name]
    if not keys then return false end
    for _, key in ipairs(keys) do
        local per = PER_PERCENT[key]
        -- A percent only makes sense for a rating: "10% Armor" isn't 10 armor.
        if percent == "" then
            Add(stats, key, tonumber(value))
        elseif per then
            Add(stats, key, tonumber(value) * per)
        end
    end
    return true
end

local function AddText(stats, text)
    if PREFIX and PREFIX ~= "" and text:sub(1, #PREFIX) == PREFIX then text = text:sub(#PREFIX + 1) end
    text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|A.-|a", ""):gsub("|T.-|t", "")
    text = strtrim(text):gsub("%.$", ""):lower()
    text = text:match("%((%+%d.-)%)") or text   -- "Reinforced (+24 Armor)"
    if AddStat(stats, text) then return end
    -- Several in one: "+10 Stamina and +5 Agility", "+8 Strength / +8 Stamina"
    for part in text:gsub(" and ", ","):gsub("[/&]", ","):gmatch("[^,]+") do AddStat(stats, strtrim(part)) end
end

local function Lines(link)
    local data = C_TooltipInfo and C_TooltipInfo.GetHyperlink and C_TooltipInfo.GetHyperlink(link:match("item:[^|]+"))
    local lines = {}
    for _, line in ipairs(data and data.lines or {}) do
        local text = line.leftText
        if text and not (issecretvalue and issecretvalue(text)) then lines[#lines + 1] = text end
    end
    return lines
end

-- Adds the stats of the link's enchant, if it has one, to `stats`.
function SD.AddEnchant(link, stats)
    local _, enchant = link:match(ENCHANT)
    if not enchant or enchant == "0" then return end
    local bare, seen = Lines((link:gsub(ENCHANT, "%1:", 1))), {}
    if #bare == 0 then return end   -- no tooltip to compare with: every line would pass for the enchant
    for _, text in ipairs(bare) do seen[text] = (seen[text] or 0) + 1 end
    for _, text in ipairs(Lines(link)) do
        if (seen[text] or 0) > 0 then seen[text] = seen[text] - 1 else AddText(stats, text) end
    end
end
