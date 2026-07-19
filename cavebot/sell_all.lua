CaveBot.Extensions.SellAll = {}

local sellAllCap = 0

local function SellAll_usesLegacyDialog()
  if g_settings and g_settings.getBoolean then
    return g_settings.getBoolean('legacyNpcDialog', false)
  end
  return false
end

local function SellAll_getNpcTrader()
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

local function SellAll_isNpcTraderOpen()
  local trader = SellAll_getNpcTrader()
  return trader and trader.isTradeOpen == true
end

local function SellAll_openNpcTrade()
  if CaveBot and CaveBot.OpenNpcTrade then
    local ok = pcall(function()
      CaveBot.OpenNpcTrade()
    end)

    if ok then
      return true
    end
  end

  if NPC and NPC.say then
    NPC.say("hi")
    scheduleEvent(function()
      if NPC and NPC.say then
        NPC.say("trade")
      end
    end, storage.extras and storage.extras.talkDelay or 500)
    return true
  end

  if say then
    say("hi")
    scheduleEvent(function() say("trade") end, storage.extras and storage.extras.talkDelay or 500)
    return true
  end

  if g_game and g_game.talk then
    g_game.talk("hi")
    scheduleEvent(function() g_game.talk("trade") end, storage.extras and storage.extras.talkDelay or 500)
    return true
  end

  return false
end

local function SellAll_buildExceptionMap(items)
  local exceptions = {}

  for _, item in ipairs(items or {}) do
    local itemId = tonumber(item)
    if itemId then
      exceptions[itemId] = true
    end
  end

  return exceptions
end

local function SellAll_getNpcTraderSellQuantity(trader, tradeItem)
  if not trader or not tradeItem or not tradeItem.ptr then
    return 0
  end

  if trader.getSellQuantity then
    return trader:getSellQuantity(tradeItem.ptr) or 0
  end

  local itemId = tradeItem.ptr:getId()
  return trader.playerItems and trader.playerItems[itemId] or 0
end

local function SellAll_sellWithNpcTrader(wait, exceptionsList)
  local trader = SellAll_getNpcTrader()
  if not trader or not trader.isTradeOpen then
    return false
  end

  local exceptions = SellAll_buildExceptionMap(exceptionsList)
  local sellItems = trader.sellItems or {}
  local soldSomething = false

  if trader.SELL and trader.setTradeMode and trader.tradeMode ~= trader.SELL then
    trader:setTradeMode(trader.SELL)
  end

  for _, tradeItem in ipairs(sellItems) do
    local ptr = tradeItem.ptr
    local itemId = ptr and ptr:getId()

    if itemId and not exceptions[itemId] then
      local amount = SellAll_getNpcTraderSellQuantity(trader, tradeItem)

      if amount and amount > 0 then
        g_game.sellItem(ptr, amount, trader.ignoreEquipped or false)
        soldSomething = true

        if wait then
          return true
        end
      end
    end
  end

  return soldSomething
end

local function SellAll_mergeStoredExceptions(val)
  storage.cavebotSell = storage.cavebotSell or {}
  for i, item in ipairs(storage.cavebotSell) do
    local data = type(item) == 'number' and item or item.id
    if not table.find(val, data) then
      table.insert(val, data)
    end
  end
  return val
end

local function SellAll_sellAll(wait, val, legacyDialog)
  if legacyDialog then
    if NPC and NPC.sellAll then
      NPC.sellAll(wait, val)
    elseif modules and modules.game_npctrade and modules.game_npctrade.sellAll then
      modules.game_npctrade.sellAll(wait, val)
    end

    if wait then
      print("CaveBot[SellAll]: Sold All with delay")
    else
      print("CaveBot[SellAll]: Sold All without delay")
    end
    return
  end

  if SellAll_isNpcTraderOpen() then
    SellAll_sellWithNpcTrader(wait, val)
  elseif modules and modules.game_npctrade and modules.game_npctrade.sellAll then
    modules.game_npctrade.sellAll(wait, val)
  else
    print("CaveBot[SellAll]: NPC trade window is not available")
  end
end

CaveBot.Extensions.SellAll.setup = function()
  CaveBot.registerAction("SellAll", "#C300FF", function(value, retries)
    local legacyDialog = SellAll_usesLegacyDialog()
    local val = string.split(value, ",")
    local wait

    for i, v in ipairs(val) do
      v = v:trim()
      v = tonumber(v) or v
      val[i] = v
    end

    if table.find(val, "yes", true) then
      wait = true
    end

    local npcName = val[1]
    local npc = getCreatureByName(npcName)
    if not npc then
      print("CaveBot[SellAll]: NPC not found! skipping")
      return false
    end

    if retries > 10 then
      print("CaveBot[SellAll]: can't sell, skipping")
      return false
    end

    if freecap() == sellAllCap then
      sellAllCap = 0
      print("CaveBot[SellAll]: Sold everything, proceeding")
      return true
    end

    delay(800)
    if not CaveBot.ReachNPC(npcName) then
      return "retry"
    end

    if legacyDialog then
      if not NPC.isTrading() then
        CaveBot.OpenNpcTrade()
        delay(storage.extras.talkDelay * 2)
        return "retry"
      end
    elseif not SellAll_isNpcTraderOpen() then
      SellAll_openNpcTrade()
      delay(storage.extras.talkDelay * 2)
      return "retry"
    end

    sellAllCap = freecap()
    val = SellAll_mergeStoredExceptions(val)
    SellAll_sellAll(wait, val, legacyDialog)

    return "retry"
  end)

  CaveBot.Editor.registerAction("sellall", "sell all", {
    value = "NPC",
    title = "Sell All",
    description = "NPC Name, 'yes' if sell with delay, exceptions: id separated by comma",
  })
end
