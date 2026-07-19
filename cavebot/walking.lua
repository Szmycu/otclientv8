-- walking
local expectedDirs = {}
local isWalking = {}
local walkPath = {}
local walkPathIter = 0
local lastWalkRequest = 0
local lastWalkRequestDir = nil
local lastHandledTransition = nil
local lastHandledTransitionAt = 0
local predictiveCallbackWindow = 15

local function posName(pos)
  if not pos then
    return "nil"
  end
  return pos.x .. "," .. pos.y .. "," .. pos.z
end

local function transitionName(oldPos, newPos)
  return posName(oldPos) .. ">" .. posName(newPos)
end

local function requestBotWalk(dir)
  lastWalkRequest = now
  lastWalkRequestDir = dir
  if g_game.botWalk then
    return g_game.botWalk(dir)
  end
  return g_game.walk(dir, false)
end

local function requestBotAutoWalk(path)
  if g_game.botAutoWalk then
    g_game.botAutoWalk(path, player:getPosition())
    return true
  end
  return autoWalk(path)
end

CaveBot.resetWalking = function()
  expectedDirs = {}
  walkPath = {}
  isWalking = false
  lastWalkRequest = 0
  lastWalkRequestDir = nil
  lastHandledTransition = nil
  lastHandledTransitionAt = 0
end

CaveBot.doWalking = function()
  if CaveBot.Config.get("mapClick") then
    return false
  end
  if #expectedDirs == 0 then
    return false
  end
  if #expectedDirs >= 3 then
    CaveBot.resetWalking()
  end
  local dir = walkPath[walkPathIter]
  if dir then
    table.insert(expectedDirs, dir)
    walkPathIter = walkPathIter + 1
    requestBotWalk(dir)
    CaveBot.delay(CaveBot.Config.get("walkDelay") + player:getStepDuration(false, dir))
    return true
  end
  return false
end

-- called when player position has been changed (step has been confirmed by server)
onPlayerPositionChange(function(newPos, oldPos)
  if not oldPos or not newPos then return end

  local dirs = {{NorthWest, North, NorthEast}, {West, 8, East}, {SouthWest, South, SouthEast}}
  local dir = dirs[newPos.y - oldPos.y + 2]
  if dir then
    dir = dir[newPos.x - oldPos.x + 2]
  end
  if not dir then
    dir = 8 -- 8 is invalid dir, it's fine
  end

  local transition = transitionName(oldPos, newPos)
  if lastHandledTransition == transition and now - lastHandledTransitionAt <= predictiveCallbackWindow then
    return
  end

  if lastWalkRequestDir == dir and now - lastWalkRequest <= predictiveCallbackWindow then
    return
  end

  if not isWalking or not expectedDirs[1] then
    -- some other walk action is taking place (for example use on ladder), wait
    walkPath = {}
    CaveBot.delay(CaveBot.Config.get("ping") + player:getStepDuration(false, dir) + 150)
    return
  end

  if expectedDirs[1] ~= dir then
    if CaveBot.Config.get("mapClick") then
      CaveBot.delay(CaveBot.Config.get("walkDelay") + player:getStepDuration(false, dir))
    else
      CaveBot.delay(CaveBot.Config.get("mapClickDelay") + player:getStepDuration(false, dir))
    end
    return
  end

  table.remove(expectedDirs, 1)
  lastHandledTransition = transition
  lastHandledTransitionAt = now
  if CaveBot.Config.get("mapClick") and #expectedDirs > 0 then
    CaveBot.delay(CaveBot.Config.get("mapClickDelay") + player:getStepDuration(false, dir))
  end
end)

CaveBot.walkTo = function(dest, maxDist, params)
  local path = getPath(player:getPosition(), dest, maxDist, params)
  if not path or not path[1] then
    return false
  end
  local dir = path[1]

  if CaveBot.Config.get("mapClick") then
    isWalking = true
    expectedDirs = path
    local ret = requestBotAutoWalk(path)
    if ret then
      CaveBot.delay(CaveBot.Config.get("mapClickDelay") + math.max(CaveBot.Config.get("ping") + player:getStepDuration(false, dir), player:getStepDuration(false, dir) * 2))
    else
      CaveBot.resetWalking()
    end
    return ret
  end

  walkPath = path
  walkPathIter = 2
  isWalking = true
  expectedDirs = { dir }
  requestBotWalk(dir)
  CaveBot.delay(CaveBot.Config.get("walkDelay") + player:getStepDuration(false, dir))
  return true
end
