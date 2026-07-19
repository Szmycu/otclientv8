setDefaultTab("Cave")

g_ui.loadUIFromString([[
CaveBotControlButton < BotButton
  margin-top: 0
  text-align: center

CaveBotControlPanel < Panel
  margin-top: 5
  layout:
    type: verticalBox
    fit-children: true

  HorizontalSeparator

  Label
    text-align: center
    text: CaveBot Control Panel
    font: verdana-11px-rounded
    margin-top: 3

  HorizontalSeparator

  Panel
    id: buttons
    margin-top: 2
    height: 35
    layout:
      type: grid
      num-columns: 2
      cell-size: 78 17
      cell-spacing: 1

  HorizontalSeparator
    margin-top: 3
]])

local panel = UI.createWidget("CaveBotControlPanel")

local function controlButton(text, callback)
  local widget = UI.createWidget("CaveBotControlButton", panel.buttons)
  widget:setText(text)
  widget.onClick = callback
  return widget
end

local function syncControlPanelGrid()
  local buttonsPanel = panel.buttons
  local layout = buttonsPanel:getLayout()
  if not layout or not layout.setCellSize then
    return
  end

  local paddingRect = buttonsPanel:getPaddingRect()
  local w = paddingRect and paddingRect.width or buttonsPanel:getWidth()
  if w <= 1 and modules.game_interface and modules.game_interface.getSidePanelWidth then
    w = modules.game_interface.getSidePanelWidth() - 20
  end

  local columns = 2
  local spacing = 1
  local cellW = math.max(68, math.floor((w - spacing * (columns - 1)) / columns))
  layout:setCellSize({ width = cellW, height = 17 })
end

panel.buttons.onGeometryChange = syncControlPanelGrid
syncControlPanelGrid()
schedule(0, syncControlPanelGrid)
schedule(50, syncControlPanelGrid)

storage.caveBot = {
  forceRefill = false,
  backStop = false,
  backTrainers = false,
  backOffline = false
}

-- [[ B U T T O N S ]] --

controlButton("Force Refill", function(widget)
    storage.caveBot.forceRefill = true
    print("[CaveBot] Going back on refill on next supply check.")
end)

controlButton("Back & Stop", function(widget)
    storage.caveBot.backStop = true
    print("[CaveBot] Going back to city on next supply check and turning off CaveBot on depositer action.")
end)

controlButton("To Trainers", function(widget)
    storage.caveBot.backTrainers = true
    print("[CaveBot] Going back to city on next supply check and going to label 'toTrainers' on depositer action.")
end)

controlButton("Offline", function(widget)
    storage.caveBot.backOffline = true
    print("[CaveBot] Going back to city on next supply check and going to label 'toOfflineTraining' on depositer action.")
end)
