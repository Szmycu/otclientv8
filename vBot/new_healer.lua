setDefaultTab("Main")
local panelName = "newHealer"
local ui = setupUI([[
Panel
  height: 19

  BotSwitch
    id: title
    anchors.top: parent.top
    anchors.left: parent.left
    text-align: center
    width: 110
    !text: tr('Friend Healer')

  Button
    id: edit
    anchors.top: prev.top
    anchors.left: prev.right
    anchors.right: parent.right
    margin-left: 3
    height: 17
    text: Setup
    width: 30      
]])
ui:setId(panelName)

-- validate current settings
if not storage[panelName] or not storage[panelName].priorities then
    storage[panelName] = nil
end

if not storage[panelName] then
    storage[panelName] = {
        enabled = false,
        customPlayers = {},
        vocations = {},
        groups = {},
        priorities = {

            {name="Custom Spell",           enabled=false, custom=true},
            {name="Exura Gran Sio",         enabled=true, strong = true},
            {name="Exura Gran Mas Res",     enabled=true, area = true},
            {name="Exura Sio",              enabled=true, normal = true},
            {name="Health Item",            enabled=true, health=true},
            {name="Mana Item",              enabled=true, mana=true}

        },
        settings = {

            {type="HealItem",       text="Mana Item ",                   value=268},
            {type="HealScroll",     text="Item Range: ",                 value=6},
            {type="HealItem",       text="Health Item ",                 value=3160},
            {type="HealScroll",     text="Mas Res Players: ",            value=2},
            {type="HealScroll",     text="Heal Friend at: ",             value=80},
            {type="HealScroll",     text="Use Gran Sio at: ",            value=30},
            {type="HealScroll",     text="Min Player HP%: ",             value=80},
            {type="HealScroll",     text="Min Player MP%: ",             value=50},
            {type="HealScroll",     text="Harmony: ",                   value=1},

        },
        conditions = {
            knights = true,
            paladins = true,
            monks = true,
            druids = false,
            sorcerers = false,
            party = true,
            guild = false,
            botserver = false,
            friends = false
        }
    }
end

local config = storage[panelName]
if config.conditions.monks == nil then
    config.conditions.monks = true
end

local function findSetting(pattern)
    for _, setting in ipairs(config.settings) do
        if setting.text:find(pattern) then
            return setting
        end
    end
end

local function findMasAreaSetting()
    return findSetting("Mas Nia") or findSetting("Mas Res")
end

local function migrateConfig()
    for _, action in ipairs(config.priorities) do
        if action.name == "Exura Tio Sio" then
            action.name = "Exura Gran Sio"
            action.strong = true
            action.normal = nil
        end
    end

    local granSioSetting = findSetting("Gran Sio") or findSetting("Tio Sio")
    if granSioSetting then
        granSioSetting.text = "Use Gran Sio at: "
    end

    if not findSetting("Harmony") then
        table.insert(config.settings, {type="HealScroll", text="Harmony: ", value=1})
    end

    local harmonySetting = findSetting("Harmony")
    if harmonySetting then
        harmonySetting.text = "Harmony: "
    end

    if not config.vocationPriority then
        config.vocationPriority = {
            { key = "druids",     label = "Druids" },
            { key = "sorcerers",  label = "Sorcerers" },
            { key = "paladins",   label = "Paladins" },
            { key = "knights",    label = "Knights" },
            { key = "monks",      label = "Monks" },
        }
    end

    if not config.vocationThresholds then
        config.vocationThresholds = {}
    end
end

migrateConfig()

local function getDefaultHealThreshold()
    local healFriendSetting = findSetting("Heal Friend")
    return healFriendSetting and healFriendSetting.value or 80
end

local function getVocDisplayLabel(entry)
    local label = entry.label or entry.key
    local threshold = config.vocationThresholds[entry.key]
    if threshold then
        return label .. " (" .. threshold .. "%)"
    end
    return label
end

local function isMonkHealer()
    local v = voc and voc() or (player and player:getVocation())
    return v == 5 or v == 15
end

local function getMasAreaLabel()
    return isMonkHealer() and "Mas Nia Players: " or "Mas Res Players: "
end

local function getHarmony()
    if player and player.getHarmony then
        local ok, harmony = pcall(function() return player:getHarmony() end)
        if ok and harmony then
            return harmony
        end
    end
    return storage.base_harmony_level or 0
end

local function getPriorityDisplayName(action)
    if action.custom then
        return action.name
    end
    if action.strong then
        return "Exura Gran Sio"
    end
    if action.normal then
        return isMonkHealer() and "Exura Tio Sio" or "Exura Sio"
    end
    if action.area then
        return isMonkHealer() and "Exura Mas Nia" or "Exura Gran Mas Res"
    end
    return action.name
end

local function getHealSpell(kind)
    if kind == "strong" then
        return isMonkHealer() and "exura tio sio" or "exura gran sio"
    elseif kind == "normal" then
        return isMonkHealer() and "exura tio sio" or "exura sio"
    elseif kind == "area" then
        return isMonkHealer() and "exura mas nia" or "exura gran mas res"
    end
end

local function getSpellCooldown(words)
    local data = getSpellData and getSpellData(words)
    if data and data.exhaustion and data.exhaustion > 0 then
        return data.exhaustion
    end
    local defaults = {
        ["exura gran sio"] = 60000,
        ["exura tio sio"] = 2000,
        ["exura sio"] = 1000,
        ["exura gran mas res"] = 2000,
        ["exura mas nia"] = 8000,
    }
    return defaults[words] or 1000
end

local function canCastHealSpell(words)
    words = words:lower()
    if not canCast(words) then
        return false
    end
    local formulaEntry = SpellCastTable and SpellCastTable[words]
    if formulaEntry and (now - formulaEntry.t) < formulaEntry.d then
        return false
    end
    return true
end

local function castFriendHeal(words, targetName)
    words = words:lower()
    local formula = words .. ' "' .. targetName
    if not canCastHealSpell(words) then
        return false
    end
    if SpellCastTable and SpellCastTable[formula] and (now - SpellCastTable[formula].t) < SpellCastTable[formula].d then
        return false
    end
    local delay = getSpellCooldown(words)
    local result = cast(formula, delay)
    if result and SpellCastTable then
        SpellCastTable[formula] = { t = now, d = delay }
        SpellCastTable[words] = { t = now, d = delay }
    end
    return result
end

local function castAreaHeal(words)
    words = words:lower()
    if not canCastHealSpell(words) then
        return false
    end
    return cast(words, getSpellCooldown(words))
end

local function shouldTryNormalFriendHeal(health, normalHeal, strongHeal, strongWords, normalWords, strongEnabled)
    if health > normalHeal then
        return false
    end
    if strongWords ~= normalWords then
        return true
    end
    if not strongEnabled then
        return true
    end
    return health > strongHeal
end

local function refreshPriorityLabels()
    if not priority or not priority.list then return end
    local i = 0
    for _, action in ipairs(config.priorities) do
        i = i + 1
        local widget = priority.list:getChildByIndex(i)
        if widget and not action.custom then
            widget:setText(getPriorityDisplayName(action))
        end
    end
end

local healerWindow = UI.createWindow('FriendHealer')
healerWindow:hide()
healerWindow:setId(panelName)

ui.title:setOn(config.enabled)
ui.title.onClick = function(widget)
    config.enabled = not config.enabled
    widget:setOn(config.enabled)
end

local conditions = healerWindow.conditions
local targetSettings = healerWindow.targetSettings
local customList = healerWindow.customList
local priority = healerWindow.priority

-- customList
-- create entries on the list
for name, health in pairs(config.customPlayers) do
    local widget = UI.createWidget("HealerPlayerEntry", customList.playerList.list)
    widget.remove.onClick = function()
        config.customPlayers[name] = nil
        widget:destroy()
    end
    widget:setText("["..health.."%]  "..name)
end

customList.playerList.onDoubleClick = function()
    customList.playerList:hide()
end

local function clearFields()
    customList.addPanel.name:setText("friend name")
    customList.addPanel.health:setText("1")
    customList.playerList:show()
end

local function capitalFistLetter(str)
    return (string.gsub(str, "^%l", string.upper))
  end

customList.addPanel.add.onClick = function()
    local name = ""
    local words = string.split(customList.addPanel.name:getText(), " ")
    local health = tonumber(customList.addPanel.health:getText())
    for i, word in ipairs(words) do
      name = name .. " " .. capitalFistLetter(word)
    end

    if not health then    
        clearFields()
        return warn("[Friend Healer] Please enter health percent value!")
    end

    if name:len() == 0 or name:lower() == "friend name" then   
        clearFields()
        return warn("[Friend Healer] Please enter friend name to be added!")
    end

    if config.customPlayers[name] or config.customPlayers[name:lower()] then 
        clearFields()
        return warn("[Friend Healer] Player already added to custom list.")
    else
        config.customPlayers[name] = health
        local widget = UI.createWidget("HealerPlayerEntry", customList.playerList.list)
        widget.remove.onClick = function()
            config.customPlayers[name] = nil
            widget:destroy()
        end
        widget:setText("["..health.."%]  "..name)
    end

    clearFields()
end

local function validate(widget, category)
    local list = widget:getParent()
    local label = list:getParent().title
    category = category or 0

    local checked = false
    for i, child in ipairs(list:getChildren()) do
        if category == 1 or category == 2 then
            if child.enabled and child.enabled:isChecked() then
                checked = true
            end
        elseif child:isChecked() then
            checked = true
        end
    end

    if not checked then
        label:setColor("#d9321f")
        label:setTooltip("! WARNING ! \nNo category selected!")
    else
        label:setColor("#dfdfdf")
        label:setTooltip(category == 2 and "Top = heal first. Use +/- to reorder." or "")
    end
end

local vocationList = targetSettings.vocations.list
local thresholdWindow = nil

local function showVocationThresholdDialog(entry, widget)
    if thresholdWindow then
        thresholdWindow:destroy()
        thresholdWindow = nil
    end

    local win = UI.createWindow('VocationThresholdWindow')
    thresholdWindow = win
    win:setText((entry.label or entry.key) .. " - Heal At")
    win.threshold:setValue(config.vocationThresholds[entry.key] or getDefaultHealThreshold())

    local pos = healerWindow:getPosition()
    win:setPosition({
        x = pos.x + math.floor((healerWindow:getWidth() - win:getWidth()) / 2),
        y = pos.y + math.floor((healerWindow:getHeight() - win:getHeight()) / 2)
    })

    win.ok.onClick = function()
        config.vocationThresholds[entry.key] = win.threshold:getValue()
        widget:setText(getVocDisplayLabel(entry))
        win:destroy()
        thresholdWindow = nil
    end

    win.clear.onClick = function()
        config.vocationThresholds[entry.key] = nil
        widget:setText(getVocDisplayLabel(entry))
        win:destroy()
        thresholdWindow = nil
    end

    win.cancel.onClick = function()
        win:destroy()
        thresholdWindow = nil
    end

    schedule(50, function()
        if thresholdWindow and not thresholdWindow:isDestroyed() then
            thresholdWindow:raise()
            thresholdWindow:focus()
            if thresholdWindow.threshold then
                thresholdWindow.threshold:focus()
            end
        end
    end)
end

local function setVocationOrderButtons()
    local children = vocationList:getChildren()
    for i, child in ipairs(children) do
        if i == 1 then
            child.increment:disable()
        elseif i == #children then
            child.decrement:disable()
        else
            child.increment:enable()
            child.decrement:enable()
        end
    end
end

for i, entry in ipairs(config.vocationPriority) do
    local widget = UI.createWidget("VocationPriorityEntry", vocationList)
    widget:setText(getVocDisplayLabel(entry))
    widget:setTooltip("Double click to set heal % for this vocation.")

    local function refreshVocWidget(w)
        local enabled = config.conditions[entry.key] and true or false
        w.enabled:setChecked(enabled)
        w:setColor(enabled and "#98BF64" or "#dfdfdf")
    end

    refreshVocWidget(widget)
    widget.enabled.onClick = function()
        config.conditions[entry.key] = not config.conditions[entry.key]
        refreshVocWidget(widget)
        validate(widget, 2)
    end

    widget.increment.onClick = function()
        local index = vocationList:getChildIndex(widget)
        if index <= 1 then return end
        vocationList:moveChildToIndex(widget, index - 1)
        config.vocationPriority[index], config.vocationPriority[index - 1] =
            config.vocationPriority[index - 1], config.vocationPriority[index]
        setVocationOrderButtons()
    end

    widget.decrement.onClick = function()
        local index = vocationList:getChildIndex(widget)
        if index >= #config.vocationPriority then return end
        vocationList:moveChildToIndex(widget, index + 1)
        config.vocationPriority[index], config.vocationPriority[index + 1] =
            config.vocationPriority[index + 1], config.vocationPriority[index]
        setVocationOrderButtons()
    end

    widget.onDoubleClick = function()
        showVocationThresholdDialog(entry, widget)
    end

    if i == #config.vocationPriority then
        validate(widget, 2)
        setVocationOrderButtons()
    end
end

targetSettings.groups.box.friends:setChecked(config.conditions.friends)
targetSettings.groups.box.friends.onClick = function(widget)
    config.conditions.friends = not config.conditions.friends
    widget:setChecked(config.conditions.friends)
    validate(widget)
end

targetSettings.groups.box.party:setChecked(config.conditions.party)
targetSettings.groups.box.party.onClick = function(widget)
    config.conditions.party = not config.conditions.party
    widget:setChecked(config.conditions.party)
    validate(widget)
end

targetSettings.groups.box.guild:setChecked(config.conditions.guild)
targetSettings.groups.box.guild.onClick = function(widget)
    config.conditions.guild = not config.conditions.guild
    widget:setChecked(config.conditions.guild)
    validate(widget)
end

targetSettings.groups.box.botserver:setChecked(config.conditions.botserver)
targetSettings.groups.box.botserver.onClick = function(widget)
    config.conditions.botserver = not config.conditions.botserver
    widget:setChecked(config.conditions.botserver)
    validate(widget)
end

validate(targetSettings.groups.box.friends)

local harmonyWidget = nil
local masAreaWidget = nil
local CONDITION_HEIGHT_NORMAL = 175
local CONDITION_HEIGHT_MONK = 198
local WINDOW_HEIGHT_NORMAL = 400
local WINDOW_HEIGHT_MONK = 425

local function setupHealScrollWidget(widget, setting)
    local text = setting.text
    local val = setting.value

    if text:find("Range") or text:find("Mas Res") or text:find("Mas Nia") then
        widget.scroll:setRange(0, 10)
        widget.scroll:setStep(1)
    elseif text:find("Harmony") then
        val = math.max(0, math.min(5, val or 1))
        setting.value = val
        widget.scroll:setRange(0, 5)
        widget.scroll:setStep(1)
    else
        widget.scroll:setRange(0, 100)
        widget.scroll:setStep(1)
    end

    widget.scroll:setValue(val)
    widget.scroll.onValueChange = function(scroll, value)
        setting.value = value
        widget.text:setText(text .. value)
        if not (text:find("Range") or text:find("Mas Res") or text:find("Mas Nia") or text:find("Harmony")) then
            widget.text:setText(widget.text:getText() .. "%")
        end
    end
    widget.scroll.onValueChange(widget.scroll, widget.scroll:getValue())
end

local function ensureHarmonyWidget()
    if harmonyWidget or not isMonkHealer() then return end
    local setting = findSetting("Harmony")
    if not setting then return end
    harmonyWidget = UI.createWidget("HealScroll", conditions.box)
    setupHealScrollWidget(harmonyWidget, setting)
end

local function removeHarmonyWidget()
    if harmonyWidget then
        harmonyWidget:destroy()
        harmonyWidget = nil
    end
end

local function refreshMasAreaLabel()
    local setting = findMasAreaSetting()
    if not setting then return end
    setting.text = getMasAreaLabel()
    if masAreaWidget and masAreaWidget.text then
        masAreaWidget.text:setText(setting.text .. setting.value)
    end
end

local function updateMonkUILayout()
    if isMonkHealer() then
        ensureHarmonyWidget()
        conditions:setHeight(CONDITION_HEIGHT_MONK)
        healerWindow:setHeight(WINDOW_HEIGHT_MONK)
    else
        removeHarmonyWidget()
        conditions:setHeight(CONDITION_HEIGHT_NORMAL)
        healerWindow:setHeight(WINDOW_HEIGHT_NORMAL)
    end
    refreshMasAreaLabel()
    refreshPriorityLabels()
end

ui.edit.onClick = function()
    updateMonkUILayout()
    healerWindow:show()
    healerWindow:raise()
    healerWindow:focus()
end

-- conditions
for i, setting in ipairs(config.settings) do
    if not setting.text:find("Harmony") then
        local widget = UI.createWidget(setting.type, conditions.box)
        local text = setting.text
        local val = setting.value
        widget.text:setText(text)

        if setting.type == "HealScroll" then
            setupHealScrollWidget(widget, setting)
            if setting.text:find("Mas Res") or setting.text:find("Mas Nia") then
                masAreaWidget = widget
            end
        else
            widget.item:setItemId(val)
            widget.item:setShowCount(false)
            widget.item.onItemChange = function(widget)
                setting.value = widget:getItemId()
            end
        end
    end
end



-- priority and toggles
local function setCrementalButtons()
    for i, child in ipairs(priority.list:getChildren()) do
        if i == 1 then
            child.increment:disable()
        elseif i == 6 then
            child.decrement:disable()
        else
            child.increment:enable()
            child.decrement:enable()
        end
    end
end

for i, action in ipairs(config.priorities) do
    local widget = UI.createWidget("PriorityEntry", priority.list)

    widget:setText(getPriorityDisplayName(action))
    widget.increment.onClick = function()
        local index = priority.list:getChildIndex(widget)
        local table = config.priorities

        priority.list:moveChildToIndex(widget, index-1)
        table[index], table[index-1] = table[index-1], table[index]
        setCrementalButtons()
    end
    widget.decrement.onClick = function()
        local index = priority.list:getChildIndex(widget)
        local table = config.priorities

        priority.list:moveChildToIndex(widget, index+1)
        table[index], table[index+1] = table[index+1], table[index]
        setCrementalButtons()
    end
    widget.enabled:setChecked(action.enabled)
    widget:setColor(action.enabled and "#98BF64" or "#dfdfdf")
    widget.enabled.onClick = function()
        action.enabled = not action.enabled
        widget:setColor(action.enabled and "#98BF64" or "#dfdfdf")
        widget.enabled:setChecked(action.enabled)
        validate(widget, 1)  
    end
    if action.custom then
        widget.onDoubleClick = function()
            local window = modules.client_textedit.show(widget, {title = "Custom Spell", description = "Enter below formula for a custom healing spell"})
            schedule(50, function() 
              window:raise()
              window:focus() 
            end)
        end
        widget.onTextChange = function(widget,text)
            action.name = text
        end
        widget:setTooltip("Double click to set spell formula.")
    end

    if i == #config.priorities then
        validate(widget, 1)
        setCrementalButtons()
    end
end

local lastItemUse = now

local VALID_CLIENT_VOC_IDS = {
    [1] = true, [2] = true, [3] = true, [4] = true, [5] = true,
    [11] = true, [12] = true, [13] = true, [14] = true, [15] = true,
}

local CLIENT_VOC_TO_KEY = {
    [1] = "knights", [11] = "knights",
    [2] = "paladins", [12] = "paladins",
    [3] = "sorcerers", [13] = "sorcerers",
    [4] = "druids", [14] = "druids",
    [5] = "monks", [15] = "monks",
}

local function isValidClientVocationId(vocId)
    vocId = tonumber(vocId)
    return vocId ~= nil and VALID_CLIENT_VOC_IDS[vocId] or false
end

local function clientVocationIdToKey(vocId)
    vocId = tonumber(vocId)
    if not isValidClientVocationId(vocId) then
        return nil
    end
    return CLIENT_VOC_TO_KEY[vocId]
end

-- BotServer may still send legacy server-side vocation ids (1=MS, 2=ED, ...)
local function serverVocationIdToKey(vocId)
    vocId = tonumber(vocId)
    if not vocId then return nil end
    if vocId >= 11 and vocId <= 15 then
        vocId = vocId - 10
    end
    if vocId == 1 then return "sorcerers"
    elseif vocId == 2 then return "druids"
    elseif vocId == 3 then return "paladins"
    elseif vocId == 4 then return "knights"
    elseif vocId == 5 then return "monks"
    end
    return nil
end

local function getVocationKeyFromText(text)
    if not text or text == "" then
        return nil
    end
    text = text:upper():gsub("%s+", "")
    if text:find("EM") or text:find("MK") then return "monks" end
    if text:find("EK") then return "knights" end
    if text:find("RP") then return "paladins" end
    if text:find("ED") then return "druids" end
    if text:find("MS") then return "sorcerers" end
    return nil
end

local function getSpecVocationKey(spec)
    local name = spec:getName()

    if name and vBot.BotServerMembers and vBot.BotServerMembers[name] ~= nil then
        local botVoc = vBot.BotServerMembers[name]
        local key = clientVocationIdToKey(botVoc) or serverVocationIdToKey(botVoc)
        if key then return key end
    end

    if spec.getVocation then
        local vocId = spec:getVocation()
        local key = clientVocationIdToKey(vocId)
        if key then return key end

        if isValidClientVocationId(vocId) then
            if spec.isKnight and spec:isKnight() then return "knights" end
            if spec.isPaladin and spec:isPaladin() then return "paladins" end
            if spec.isMonk and spec:isMonk() then return "monks" end
            if spec.isDruid and spec:isDruid() then return "druids" end
            if spec.isSorcerer and spec:isSorcerer() then return "sorcerers" end
        end
    end

    return getVocationKeyFromText(spec:getText())
end

local function getSpecVocationSource(spec)
    local name = spec:getName()

    if name and vBot.BotServerMembers and vBot.BotServerMembers[name] ~= nil then
        local botVoc = vBot.BotServerMembers[name]
        if clientVocationIdToKey(botVoc) or serverVocationIdToKey(botVoc) then
            return "botserver"
        end
    end

    if spec.getVocation then
        local vocId = spec:getVocation()
        if isValidClientVocationId(vocId) then
            return "protocol"
        end
    end

    if getVocationKeyFromText(spec:getText()) then
        return "text"
    end

    return "none"
end

local function getVocationThreshold(key)
    if not key then
        return getDefaultHealThreshold()
    end
    local threshold = config.vocationThresholds[key]
    if threshold then
        return threshold
    end
    return getDefaultHealThreshold()
end

local function getSpecHealThreshold(spec)
    local name = spec:getName()
    if config.customPlayers[name] then
        return config.customPlayers[name]
    end
    return getVocationThreshold(getSpecVocationKey(spec))
end

local function isVocationHealingAllowed(spec)
    local key = getSpecVocationKey(spec)
    if not key then
        return false
    end
    return config.conditions[key] and true or false
end

local function hasDisallowedHealTargetInArea()
    for _, spec in ipairs(getSpectators(player, largeRuneArea)) do
        if spec:isPlayer() and not spec:isLocalPlayer() then
            local name = spec:getName()
            local curHp = spec:getHealthPercent()
            if curHp < 100 and curHp <= getSpecHealThreshold(spec) then
                if not isVocationHealingAllowed(spec) and not config.customPlayers[name] then
                    return true
                end
            end
        end
    end
    return false
end

local function friendHealerAction(spec, targetsInRange)
    local name = spec:getName()
    local health = spec:getHealthPercent()
    local mana = spec:getManaPercent()
    local dist = distanceFromPlayer(spec:getPosition())
    targetsInRange = targetsInRange or 0

    local masResSetting = findMasAreaSetting()
    local rangeSetting = findSetting("Range")
    local granSioSetting = findSetting("Gran Sio")
    local harmonySetting = findSetting("Harmony")
    local manaItemSetting = findSetting("Mana Item")
    local healthItemSetting = findSetting("Health Item")

    local masResAmount = masResSetting and masResSetting.value or 2
    local itemRange = rangeSetting and rangeSetting.value or 6
    local healItem = healthItemSetting and healthItemSetting.value or 3160
    local manaItem = manaItemSetting and manaItemSetting.value or 268
    local normalHeal = getSpecHealThreshold(spec)
    local strongHeal = config.customPlayers[name] and normalHeal / 2 or (granSioSetting and granSioSetting.value or 30)
    local minHarmony = harmonySetting and harmonySetting.value or 1
    local strongWords = getHealSpell("strong")
    local normalWords = getHealSpell("normal")
    local strongEnabled = false
    for _, action in ipairs(config.priorities) do
        if action.enabled and action.strong then strongEnabled = true end
    end

    for i, action in ipairs(config.priorities) do
        if action.enabled then
            if action.area and masResAmount <= targetsInRange and not hasDisallowedHealTargetInArea() then
                local areaSpell = getHealSpell("area")
                if (not isMonkHealer() or getHarmony() >= minHarmony) and castAreaHeal(areaSpell) then
                    return true
                end
            end
            if action.mana and findItem(manaItem) and mana <= normalHeal and dist <= itemRange and now - lastItemUse > 1000 then
                lastItemUse = now
                return useWith(manaItem, spec)
            end
            if action.health and findItem(healItem) and health <= normalHeal and dist <= itemRange and now - lastItemUse > 1000 then
                lastItemUse = now
                return useWith(healItem, spec)
            end
            if action.strong and health <= strongHeal then
                if castFriendHeal(strongWords, name) then
                    return true
                end
            end
            if action.normal and shouldTryNormalFriendHeal(health, normalHeal, strongHeal, strongWords, normalWords, strongEnabled) then
                if castFriendHeal(normalWords, name) then
                    return true
                end
            end
            if action.custom and health <= normalHeal then
                if canCast(action.name) and cast(action.name .. ' "' .. name, getSpellCooldown(action.name:lower())) then
                    return true
                end
            end
        end
    end
end

local function isCandidate(spec)
    if spec:isLocalPlayer() or not spec:isPlayer() then 
        return nil 
    end
    if not spec:canShoot() then
        return false
    end
    
    local name = spec:getName()
    local curHp = spec:getHealthPercent()
    local threshold = getSpecHealThreshold(spec)
    if curHp == 100 or curHp > threshold then
        return false
    end

    if not isVocationHealingAllowed(spec) and not config.customPlayers[name] then
        return nil
    end

    local okParty = config.conditions.party and spec:isPartyMember()
    local okFriend = config.conditions.friends and isFriend(spec)
    local okGuild = config.conditions.guild and spec:getEmblem() == 1
    local okBotServer = config.conditions.botserver and vBot.BotServerMembers[spec:getName()]

    if not (okParty or okFriend or okGuild or okBotServer) then
        return nil
    end

    local health = config.customPlayers[name] and curHp / 2 or curHp
    local dist = distanceFromPlayer(spec:getPosition())

    return health, dist
end

local function getVocationPriorityRank(key)
    if not key then return 999 end
    for i, entry in ipairs(config.vocationPriority) do
        if entry.key == key then
            return i
        end
    end
    return 999
end

local function getVocationHealRank(spec)
    local name = spec:getName()
    if config.customPlayers[name] then
        return 0
    end
    local key = getSpecVocationKey(spec)
    return getVocationPriorityRank(key)
end

local function findBestHealTarget()
    local best = nil
    for _, spec in ipairs(getSpectators()) do
        local health, dist = isCandidate(spec)
        if dist then
            local rank = getVocationHealRank(spec)
            if not best
                or rank < best.rank
                or (rank == best.rank and health < best.hp) then
                best = { creature = spec, hp = health, rank = rank }
            end
        end
    end
    return best
end

macro(100, function()
    if not config.enabled then return end
    if modules.game_cooldown.isGroupCooldownIconActive(2) then return end

    local minHpSetting = findSetting("Min Player HP")
    local minMpSetting = findSetting("Min Player MP")
    local minHp = minHpSetting and minHpSetting.value or 80
    local minMp = minMpSetting and minMpSetting.value or 50

    local inMasResRange = 0

    if hppercent() <= minHp or manapercent() <= minMp then return end

    for i, spec in ipairs(getSpectators(player, largeRuneArea)) do
        local health = isCandidate(spec)
        if health then
            inMasResRange = inMasResRange + 1
        end
    end

    local healTarget = findBestHealTarget()

    if healTarget and healTarget.creature then
        return friendHealerAction(healTarget.creature, inMasResRange)
    end
end)

updateMonkUILayout()