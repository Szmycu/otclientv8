CaveBot.Extensions.BuySupplies = {}

local MAX_NPC_BUY_LEGACY = 100
local MAX_NPC_BUY_STACKABLE = 10000
local CLIENT_VERSION_BULK_BUY = 1522

local function BuySupplies_usesLegacyDialog()
  if g_settings and g_settings.getBoolean then
    return g_settings.getBoolean('legacyNpcDialog', false)
  end
  return false
end

local function BuySupplies_getBuyAmount(itemId, toBuy)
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

local function BuySupplies_openNpcTrade()
  if CaveBot and CaveBot.OpenNpcTrade then
    local ok = pcall(function()
      CaveBot.OpenNpcTrade()
    end)

    if ok then
      return true
    end
  end

  BuySupplies_say("hi")
  scheduleEvent(function()
    BuySupplies_say("trade")
  end, storage.extras and storage.extras.talkDelay or 500)

  return true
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
    pcall(function()
      trader:onConsoleTextClicked(nil, "bye")
    end)
    return true
  end

  if BuySupplies_say then
    BuySupplies_say("bye")
  end

  if NPC and NPC.close then
    pcall(function()
      NPC.close()
    end)
  elseif g_game and g_game.closeNpcTrade then
    pcall(function()
      g_game.closeNpcTrade()
    end)
  end

  return true
end

CaveBot.Extensions.BuySupplies.setup = function()
  CaveBot.registerAction("BuySupplies", "#C300FF", function(value, retries)
    local possibleItems = {}
    local tradeItemsById = {}
    local legacyDialog = BuySupplies_usesLegacyDialog()

    local val = string.split(value, ",")
    local waitVal
    if #val == 0 or #val > 2 then
      warn("CaveBot[BuySupplies]: incorrect BuySupplies value")
      return false
    elseif #val == 2 then
      waitVal = tonumber(val[2]:trim())
    end

    local npcName = val[1]:trim()
    local npc = getCreatureByName(npcName)
    if not npc then
      print("CaveBot[BuySupplies]: NPC not found")
      return false
    end

    if not waitVal and #val == 2 then
      warn("CaveBot[BuySupplies]: incorrect delay values!")
    elseif waitVal and #val == 2 then
      delay(waitVal)
    end

    if retries > 50 then
      print("CaveBot[BuySupplies]: Too many tries, can't buy")
      return false
    end

    if not CaveBot.ReachNPC(npcName) then
      return "retry"
    end

    if legacyDialog then
      if not NPC.isTrading() then
        CaveBot.OpenNpcTrade()
        CaveBot.delay(storage.extras.talkDelay * 2)
        return "retry"
      end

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
          local toBuy = BuySupplies_getBuyAmount(id, max - current)

          if toBuy > 0 then
            NPC.buy(id, toBuy)
            print("CaveBot[BuySupplies]: bought " .. toBuy .. "x " .. id)
            anyBought = true
          end
        end
      end

      if anyBought then
        return "retry"
      end

      print("CaveBot[BuySupplies]: bought everything, proceeding")
      return true
    end

    if not BuySupplies_isNpcTraderOpen() then
      BuySupplies_openNpcTrade()
      CaveBot.delay(storage.extras.talkDelay * 2)
      return "retry"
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
        local toBuy = BuySupplies_getBuyAmount(id, max - current)

        if toBuy > 0 then
          BuySupplies_buyItem(tradeItemsById[id], toBuy)
          print("CaveBot[BuySupplies]: bought " .. toBuy .. "x " .. id)
          anyBought = true
        end
      end
    end

    if anyBought then
      return "retry"
    end

    BuySupplies_closeTrade()
    delay(storage.extras.talkDelay or 500)

    return true
  end)

  CaveBot.Editor.registerAction("buysupplies", "buy supplies", {
    value = "NPC name",
    title = "Buy Supplies",
    description = "NPC Name, delay(in ms, optional)",
  })
end
