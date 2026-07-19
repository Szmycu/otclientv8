CaveBot.Extensions.ClearTile = {}

local function ClearTile_getTile(pos)
  local tile = g_map.getTile(pos)
  if tile then
    return tile
  end

  for _, mapTile in ipairs(g_map.getTiles(pos.z)) do
    local tPos = mapTile:getPosition()
    if tPos.x == pos.x and tPos.y == pos.y and tPos.z == pos.z then
      return mapTile
    end
  end

  return nil
end

local function ClearTile_isOnTile(playerPos, pos)
  return playerPos.x == pos.x and playerPos.y == pos.y and playerPos.z == pos.z
end

CaveBot.Extensions.ClearTile.setup = function()
  CaveBot.registerAction("ClearTile", "#00FFFF", function(value, retries)
    local data = string.split(value, ",")
    local pos = { x = tonumber(data[1]), y = tonumber(data[2]), z = tonumber(data[3]) }
    local doors = false
    local stand = false
    local pPos = player:getPosition()

    for i, entry in ipairs(data) do
      entry = entry:lower():trim()
      if entry == "stand" then
        stand = true
      elseif entry == "doors" then
        doors = true
      end
    end

    if not pos.x or not pos.y or pos.z == nil then
      warn("CaveBot[ClearTile]: invalid value. It should be position (x,y,z), is: " .. value)
      return false
    end

    if retries >= 20 then
      print("CaveBot[ClearTile]: too many tries, can't clear it")
      return false
    end

    local tile = ClearTile_getTile(pos)
    if not tile then
      print("CaveBot[ClearTile]: can't find tile or tile is unreachable, skipping")
      return false
    end

    local tPos = tile:getPosition()
    local playerPos = player:getPosition()

    if ClearTile_isOnTile(playerPos, pos) then
      print("CaveBot[ClearTile]: tile reached, proceeding")
      return true
    end

    local topUse = tile:getTopUseThing()
    if tile:isWalkable() and topUse and topUse:isNotMoveable() and not tile:hasCreatures() then
      if stand then
        if not CaveBot.MatchPosition(tPos, 0) then
          CaveBot.GoTo(tPos, 0)
          return "retry"
        end
      end
      print("CaveBot[ClearTile]: tile clear, proceeding")
      return true
    end

    if not CaveBot.MatchPosition(tPos, 3) then
      CaveBot.GoTo(tPos, 3)
      return "retry"
    end

    if retries > 0 then
      delay(1100)
    end

    if tile:hasCreatures() then
      local c = tile:getCreatures()[1]
      if c:isMonster() then
        attack(c)
        return "retry"
      end
    end

    local item = tile:getTopMoveThing()
    if item and item:isItem() and not item:isNotMoveable() then
      print("CaveBot[ClearTile]: moving item... " .. item:getId() .. " from tile")
      g_game.move(item, pPos, item:getCount())
      return "retry"
    end

    if tile:hasCreatures() then
      local c = tile:getCreatures()[1]
      if c and c:isPlayer() then
        local candidates = {}
        for _, mapTile in ipairs(g_map.getTiles(posz())) do
          local candidatePos = mapTile:getPosition()
          if getDistanceBetween(c:getPosition(), candidatePos) == 1 and candidatePos ~= pPos and mapTile:isWalkable() then
            table.insert(candidates, candidatePos)
          end
        end

        if #candidates == 0 then
          print("CaveBot[ClearTile]: can't find tile to push, cannot clear way, skipping")
          return false
        end

        print("CaveBot[ClearTile]: pushing player... " .. c:getName() .. " out of the way")
        local pushPos = candidates[math.random(1, #candidates)]
        local pushTile = g_map.getTile(pushPos)
        if pushTile then
          pushTile:setText("here")
          schedule(500, function() pushTile:setText("") end)
        end
        g_game.move(c, pushPos, 1)
        return "retry"
      end
    end

    if doors then
      if not tile:isWalkable() then
        use(tile:getTopUseThing())
        delay(200)
        return "retry"
      end

      print("CaveBot[ClearTile]: door open, proceeding")
      return true
    end

    return "retry"
  end)

  CaveBot.Editor.registerAction("cleartile", "clear tile", {
    value = function() return posx() .. "," .. posy() .. "," .. posz() end,
    title = "position of tile to clear",
    description = "tile position (x,y,z), doors/stand - optional",
    multiline = false
  })
end
