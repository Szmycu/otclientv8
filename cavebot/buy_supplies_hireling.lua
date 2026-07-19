CaveBot.Extensions.Hireling = {}

local MAX_NPC_BUY_LEGACY = 100
local MAX_NPC_BUY_STACKABLE = 10000
local CLIENT_VERSION_BULK_BUY = 1522

local function Hireling_usesLegacyDialog()
  if g_settings and g_settings.getBoolean then
    return g_settings.getBoolean('legacyNpcDialog', false)
  end
  return false
end

local function Hireling_getBuyAmount(itemId, toBuy)
  toBuy = math.floor(tonumber(toBuy) or 0)
  if toBuy <= 0 then
    return 0
  end

  if g_game.getClientVersion() >= CLIENT_VERSION_BULK_BUY then
    local item = Item.create(itemId)
    if item and item:isStackable() then
      return math.min(toBuy, MAX_NPC_BUY_STACKABLE)
    end
    return math.min(toBuy, MAX_NPC_BUY_LEGACY)
  end

  return math.min(toBuy, MAX_NPC_BUY_LEGACY)
end

local function BuySupplies_getNpcTrader()
  if controllerNpcTrader then
    return controllerNpcTrader
  end

  if modules then
    if modules.game_npctrader_html and modules.game_npctrader_html.controllerNpcTrader then
      return modules.game_npctrader_html.controllerNpcTrader
    end

    if modules.game_npctrader and modules.game_npctrader.controllerNpcTrader then
      return modules.game_npctrader.controllerNpcTrader
    end
  end

  return nil
end

local function BuySupplies_isNpcTraderOpen()
  local trader = BuySupplies_getNpcTrader()
  return trader and trader.isTradeOpen == true
end

local function BuySupplies_say(text)
  if NPC and NPC.say then
    NPC.say(text)
    return true
  end

  if say then
    say(text)
    return true
  end

  if g_game and g_game.talk then
    g_game.talk(text)
    return true
  end

  return false
end

local function BuySupplies_getBuyItemId(tradeItem)
  if not tradeItem then
    return nil
  end

  if tradeItem.id then
    return tonumber(tradeItem.id)
  end

  if tradeItem.ptr and tradeItem.ptr.getId then
    return tradeItem.ptr:getId()
  end

  return nil
end

local function BuySupplies_getNpcBuyItems()
  local trader = BuySupplies_getNpcTrader()
  if trader and trader.isTradeOpen then
    return trader.buyItems or {}
  end

  if modules and modules.game_npctrade and NPC and NPC.getBuyItems then
    local ok, items = pcall(function()
      return NPC.getBuyItems()
    end)

    if ok then
      return items or {}
    end
  end

  return {}
end

local function BuySupplies_buyItem(tradeItem, amount)
  amount = tonumber(amount) or 0
  if amount <= 0 then
    return false
  end

  local trader = BuySupplies_getNpcTrader()
  if trader and trader.isTradeOpen and tradeItem and tradeItem.ptr then
    if trader.BUY and trader.setTradeMode and trader.tradeMode ~= trader.BUY then
      trader:setTradeMode(trader.BUY)
    end

    g_game.buyItem(tradeItem.ptr, amount, trader.ignoreCapacity or false, trader.buyWithBackpack or false)
    return true
  end

  local itemId = BuySupplies_getBuyItemId(tradeItem)
  if itemId and modules and modules.game_npctrade and NPC and NPC.buy then
    local ok = pcall(function()
      NPC.buy(itemId, amount)
    end)

    return ok
  end

  return false
end

local function BuySupplies_closeTrade()
  local trader = BuySupplies_getNpcTrader()

  if trader and trader.onConsoleTextClicked then
    local ok = pcall(function()
      trader:onConsoleTextClicked(nil, "bye")
    end)

    if ok then
      return true
    end
  end

  BuySupplies_say("bye")

  if trader and trader.onCloseNpcTrade then
    pcall(function() trader:onCloseNpcTrade() end)
  end

  if NPC and NPC.close then
    pcall(function() NPC.close() end)
  end

  if g_game and g_game.closeNpcTrade then
    pcall(function() g_game.closeNpcTrade() end)
  end

  return true
end

local function Hireling_openTradeMenu(menuText)
  if not storage.extras.npcStep then
    storage.extras.npcStep = 0
  end

  if storage.extras.npcStep == 0 then
    BuySupplies_say("hi")
    storage.extras.npcStep = 1
    CaveBot.delay(1000)
    return "retry"
  elseif storage.extras.npcStep == 1 then
    BuySupplies_say("goods")
    storage.extras.npcStep = 2
    CaveBot.delay(1000)
    return "retry"
  elseif storage.extras.npcStep == 2 then
    if not menuText or menuText == "" then
      warn("CaveBot[Hireling]: menu is empty")
      return false
    end

    BuySupplies_say(menuText)
    storage.extras.npcStep = 0
    CaveBot.delay(storage.extras.talkDelay * 2)
    return "retry"
  end

  storage.extras.npcStep = 0
  return "retry"
end

local function Hireling_isTradeOpen(legacyDialog)
  if legacyDialog then
    return NPC.isTrading()
  end
  return BuySupplies_isNpcTraderOpen()
end

CaveBot.Extensions.Hireling.setup = function()
  CaveBot.registerAction("Hireling", "#e9abff", function(value, retries)
    local possibleItems = {}
    local tradeItemsById = {}
    local legacyDialog = Hireling_usesLegacyDialog()

    local val = string.split(value, ",")
    local waitVal

    if #val == 0 or #val > 3 then
      warn("CaveBot[Hireling]: incorrect Hireling value")
      return false
    end

    local npcName = val[1] and val[1]:trim() or ""
    local menuText = val[2] and val[2]:trim() or nil

    if #val == 3 then
      waitVal = tonumber(val[3]:trim())
      if not waitVal then
        warn("CaveBot[Hireling]: incorrect delay value!")
      end
    end

    local npc = getCreatureByName(npcName)
    if not npc then
      print("CaveBot[Hireling]: NPC not found")
      return false
    end

    if waitVal then
      delay(waitVal)
    end

    if retries > 50 then
      print("CaveBot[Hireling]: Too many tries, can't buy")
      storage.extras.npcStep = 0
      return false
    end

    if not CaveBot.ReachNPC(npcName) then
      return "retry"
    end

    if not Hireling_isTradeOpen(legacyDialog) then
      return Hireling_openTradeMenu(menuText)
    end

    storage.extras.npcStep = 0

    if legacyDialog then
      local npcItems = NPC.getBuyItems()
      for i, v in pairs(npcItems) do
        table.insert(possibleItems, v.id)
      end

      local anyBought = false
      for id, values in pairs(Supplies.getItemsData()) do
        id = tonumber(id)
        if table.find(possibleItems, id) then
          local max = values.max
          local current = player:getItemsCount(id)
          local toBuy = Hireling_getBuyAmount(id, max - current)

          if toBuy > 0 then
            NPC.buy(id, toBuy)
            print("CaveBot[Hireling]: bought " .. toBuy .. "x " .. id)
            anyBought = true
          end
        end
      end

      if anyBought then
        return "retry"
      end

      print("CaveBot[Hireling]: bought everything, proceeding")
      if NPC and NPC.close then
        pcall(function() NPC.close() end)
      end
      return true
    end

    local npcItems = BuySupplies_getNpcBuyItems()
    for _, tradeItem in pairs(npcItems) do
      local id = BuySupplies_getBuyItemId(tradeItem)
      if id then
        table.insert(possibleItems, id)
        tradeItemsById[id] = tradeItem
      end
    end

    local anyBought = false
    for id, values in pairs(Supplies.getItemsData()) do
      id = tonumber(id)
      if table.find(possibleItems, id) then
        local max = values.max
        local current = player:getItemsCount(id)
        local toBuy = Hireling_getBuyAmount(id, max - current)

        if toBuy > 0 then
          BuySupplies_buyItem(tradeItemsById[id], toBuy)
          print("CaveBot[Hireling]: bought " .. toBuy .. "x " .. id)
          anyBought = true
        end
      end
    end

    if anyBought then
      return "retry"
    end

    print("CaveBot[Hireling]: bought everything, proceeding")
    BuySupplies_closeTrade()
    CaveBot.delay(500)
    return true
  end)

  CaveBot.Editor.registerAction("hireling", "Buy Hireling", {
    value = "NPC name, menu",
    title = "Buy Supplies Hireling",
    description = "NPC Name, menu, delay(in ms, optional)",
  })
end
