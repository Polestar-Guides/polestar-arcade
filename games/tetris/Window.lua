-- Tetris by beemerwt, a falling-block game in Polestar's Arcade (Polestar_Arcade/games/tetris).
-- GPL-3.0-only, as Polestar: see LICENSE in this folder and in the Polestar folder.
-- The window and its keys; Maps/Arcade.lua opens it (the flight card, /polestar tetris, the guide
-- menu), puts it away before a landing, and keeps one game open at a time.
local T = PolestarTetris
local L = Polestar.L
local KB = PolestarArcadeKeybinds
local tile = 20
local frame, blocks, ghost, status, score, nextPreview, holdPreview, pauseButton
local held, repeatAt = {}, {}
local clock = 0
local keymap = {}
local activeKeysByAction = {}
local repeating = {}

local TETRIS_ACTIONS = {
 { id = "moveLeft", label = L["Move Left"], group = L["Controls"] },
 { id = "moveRight", label = L["Move Right"], group = L["Controls"] },
 { id = "softDrop", label = L["Soft Drop"], group = L["Controls"] },
 { id = "hardDrop", label = L["Hard Drop"], group = L["Controls"] },
 { id = "rotateCW", label = L["Rotate Clockwise"], group = L["Controls"] },
 { id = "rotateCCW", label = L["Rotate Counter-CW"], group = L["Controls"] },
 { id = "hold", label = L["Hold Piece"], group = L["Controls"] },
 { id = "pause", label = L["Pause"], group = L["Controls"] },
 { id = "newGame", label = L["New Game"], group = L["Controls"] },
 { id = "close", label = L["Close Window"], group = L["Controls"] },
}

local DEFAULT_KEYS = {
 moveLeft = { "LEFT", "PADDLEFT" },
 moveRight = { "RIGHT", "PADDRIGHT" },
 softDrop = { "DOWN", "PADDDOWN" },
 hardDrop = { "SPACE", "PAD3", "PADDUP" },
 rotateCW = { "UP", "X", "PAD1" },
 rotateCCW = { "Z", "PAD2" },
 hold = { "C", "LSHIFT", "PAD4", "PADLSHOULDER" },
 pause = { "P", "PADFORWARD" },
 newGame = { "N" },
 close = { "ESCAPE", "PADRSHOULDER" },
}

local REPEAT_ACTIONS = { moveLeft = true, moveRight = true, softDrop = true }

local function isPadKey(k)
 return type(k) == "string" and k:find("^PAD") ~= nil
end

local function firstKeyboardKey(actionId)
 local keys = activeKeysByAction[actionId]
 if not keys then return nil end
 for _, k in ipairs(keys) do
  if not isPadKey(k) then return k end
 end
 return keys[1]
end

local function keyboardKeysOf(actionId)
 local out = {}
 for _, k in ipairs(activeKeysByAction[actionId] or {}) do
  if not isPadKey(k) then out[#out + 1] = k end
 end
 return out
end

local function updateControlsLegend()
 if not frame or not frame.KeyboardControls then return end
 local custom = T.db and type(T.db.keybinds) == "table" and next(T.db.keybinds) ~= nil
 if not custom then
  frame.KeyboardControls:SetText(L["Arrows move\nX/Z rotate  |  C hold\nSpace hard drop\nP pause  |  N new game"])
  return
 end
 local fmt = KB and KB.FormatKey or function(k) return k or "Unbound" end
 local ml = fmt(firstKeyboardKey("moveLeft"))
 local mr = fmt(firstKeyboardKey("moveRight"))
 local sd = fmt(firstKeyboardKey("softDrop"))
 local cw = fmt(firstKeyboardKey("rotateCW"))
 local ccw = fmt(firstKeyboardKey("rotateCCW"))
 local hd = fmt(firstKeyboardKey("hardDrop"))
 local ho = fmt(firstKeyboardKey("hold"))
 local pa = fmt(firstKeyboardKey("pause"))
 local ng = fmt(firstKeyboardKey("newGame"))
 frame.KeyboardControls:SetText(string.format(
  "%s/%s/%s move\n%s/%s rotate  |  %s hold\n%s hard drop\n%s pause  |  %s new",
  ml, mr, sd, cw, ccw, ho, hd, pa, ng))
end

local function rebuildKeys()
 local map = {}
 local byAction = {}
 local custom = (T.db and type(T.db.keybinds) == "table") and T.db.keybinds or nil

 local function record(actionId, key)
  map[key] = actionId
  byAction[actionId] = byAction[actionId] or {}
  byAction[actionId][#byAction[actionId] + 1] = key
 end

 -- Pass 1: explicit custom overrides always win.
 if custom then
  for _, spec in ipairs(TETRIS_ACTIONS) do
   local v = custom[spec.id]
   if type(v) == "string" and v ~= "" and map[v] == nil then
    record(spec.id, v)
   end
  end
 end

 -- Pass 2: defaults for non-overridden actions (and opposite device defaults when only keyboard or only gamepad was customized).
 for _, spec in ipairs(TETRIS_ACTIONS) do
  local id = spec.id
  local ov = custom and custom[id]
  if ov ~= false then
   local ovIsStr = type(ov) == "string" and ov ~= ""
   local ovIsPad = ovIsStr and isPadKey(ov)
   for _, key in ipairs(DEFAULT_KEYS[id] or {}) do
    if map[key] == nil then
     if not ovIsStr or (isPadKey(key) ~= ovIsPad) then
      record(id, key)
     end
    end
   end
  end
 end

 local rep = {}
 for k, act in pairs(map) do
  if REPEAT_ACTIONS[act] then rep[k] = true end
 end

 keymap = map
 activeKeysByAction = byAction
 repeating = rep
 held, repeatAt = {}, {}
 updateControlsLegend()
end

local function setCustomKey(actionId, key)
 if not T.db then return false end
 T.db.keybinds = T.db.keybinds or {}
 if key == false or key == nil then
  T.db.keybinds[actionId] = false
  rebuildKeys()
  return true, nil
 end
 if type(key) ~= "string" or key == "" then return false end
 local wantPad = isPadKey(key)
 local conflictId = nil
 for _, spec in ipairs(TETRIS_ACTIONS) do
  local otherId = spec.id
  if otherId ~= actionId then
   if T.db.keybinds[otherId] == key then
    T.db.keybinds[otherId] = false
    conflictId = conflictId or otherId
   elseif T.db.keybinds[otherId] == nil then
    local sameClass = {}
    for _, k in ipairs(activeKeysByAction[otherId] or {}) do
     if isPadKey(k) == wantPad then sameClass[#sameClass + 1] = k end
    end
    if #sameClass == 1 and sameClass[1] == key then
     T.db.keybinds[otherId] = false
     conflictId = conflictId or otherId
    end
   end
  end
 end
 T.db.keybinds[actionId] = key
 rebuildKeys()
 return true, conflictId
end

local function resetKeybinds()
 if not T.db then return end
 T.db.keybinds = nil
 rebuildKeys()
end

T.OnDBLoaded = rebuildKeys
rebuildKeys()

local function label(parent, text, x, y)
 local f = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
 f:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
 f:SetText(text)
 -- A FontString centres its lines by default: the score and the key lists would stand ragged against the board.
 f:SetJustifyH("LEFT")
 return f
end

local function paint(texture, kind, alpha)
 if not kind then texture:Hide(); return end
 local c = T.colors[kind]
 texture:SetColorTexture(c[1], c[2], c[3], alpha or 1)
 texture:Show()
end

local function makePreview(parent, title, x)
 label(parent, title, x, -123)
 local slot = CreateFrame("Frame", nil, parent)
 slot:SetSize(56, 56)
 slot:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -142)
 slot.cells = {}
 for y = 1, 4 do
  for col = 1, 4 do
   local bg = slot:CreateTexture(nil, "ARTWORK", nil, 0)
   bg:SetSize(13, 13)
   bg:SetPoint("TOPLEFT", slot, "TOPLEFT", (col-1)*14, -(y-1)*14)
   bg:SetColorTexture(0.12, 0.14, 0.19, 1)
   local block = slot:CreateTexture(nil, "ARTWORK", nil, 1)
   block:SetAllPoints(bg)
   block:Hide()
   slot.cells[(y-1)*4 + col] = block
  end
 end
 return slot
end

local function renderPreview(slot, kind)
 slot.kind = kind
 for _, cell in ipairs(slot.cells) do cell:Hide() end
 if not kind then return end
 for _, pos in ipairs(T.cells({kind=kind, x=1, y=1, rot=0})) do
  paint(slot.cells[(pos[2]-1)*4 + pos[1]], kind)
 end
end

local function render()
 if not frame then return end
 local g = T.Run()
 if not g then return end
 for y = 1, 20 do
  for x = 1, 10 do
   paint(blocks[y][x], g.board[y][x])
   ghost[y][x]:Hide()
  end
 end
 if g.piece and not g.over then
  for _, c in ipairs(T.GhostCells()) do
   if c[2] > 0 and c[2] <= 20 then paint(ghost[c[2]][c[1]], g.piece.kind, 0.3) end
  end
  for _, c in ipairs(T.cells(g.piece)) do
   if c[2] > 0 and c[2] <= 20 then paint(blocks[c[2]][c[1]], g.piece.kind) end
  end
 end
 score:SetText(L["Score %d\nLines %d\nLevel %d\nBest %d"]:format(g.score, g.lines, g.level, T.db.high))
 renderPreview(nextPreview, g.queue[1])
 renderPreview(holdPreview, g.hold)
 local pauseText
 if g.paused then
  local pk = firstKeyboardKey("pause")
  if pk and pk ~= "P" then
   local fmt = KB and KB.FormatKey or function(k) return k end
   pauseText = string.format("Paused — press %s or Start", fmt(pk))
  else
   pauseText = L["Paused — press P or Start"]
  end
 end
 status:SetText(g.over and L["Game over — New game"] or (pauseText or ""))
 pauseButton:SetText(g.over and L["New game"] or (g.paused and L["Resume"] or L["Pause"]))
end

local function action(key)
 local act = keymap[key]
 if act == "pause" then T.Pause()
 elseif act == "newGame" then T.New()
 elseif act == "moveLeft" then T.Move(-1, 0)
 elseif act == "moveRight" then T.Move(1, 0)
 elseif act == "softDrop" then T.SoftDrop()
 elseif act == "rotateCW" then T.Rotate(1)
 elseif act == "rotateCCW" then T.Rotate(-1)
 elseif act == "hardDrop" then T.HardDrop()
 elseif act == "hold" then T.Hold()
 elseif act == "close" or key == "ESCAPE" then PolestarTetrisAPI.Close(true) end
 render()
end

local function makeButton(parent, text, x, y, width, click)
 local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
 b:SetSize(width, 22)
 b:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
 b:SetText(text)
 b:SetScript("OnClick", click)
 return b
end

local function make()
 local f = CreateFrame("Frame", "PolestarTetrisFrame", UIParent, "BackdropTemplate")
 frame = f
 f:SetSize(420, 478)
 f:SetPoint("CENTER")
 f:SetFrameStrata("DIALOG")
 f:SetClampedToScreen(true)
 f:EnableMouse(true)
 f:EnableKeyboard(true)
 if f.EnableGamePadButton then f:EnableGamePadButton(true) end
 f:SetBackdrop({bgFile = "Interface/Buttons/WHITE8X8", edgeFile = "Interface/Tooltips/UI-Tooltip-Border", edgeSize = 14})
 f:SetBackdropColor(0.04, 0.05, 0.09, 0.96)
 label(f, L["Polestar Tetris"], 14, -12)
 score = label(f, "", 222, -45)
 nextPreview = makePreview(f, L["Next"], 222)
 holdPreview = makePreview(f, L["Hold"], 320)
 f.NextPreview, f.HoldPreview = nextPreview, holdPreview
 status = label(f, "", 14, -457)
 f.KeyboardControls = label(f, L["Arrows move\nX/Z rotate  |  C hold\nSpace hard drop\nP pause  |  N new game"], 222, -215)
 f.GamepadControls = label(f, L["D-pad move\nA/B rotate  |  Y hold\nX hard drop  |  Start pause"], 222, -290)
 f.GamepadClose = label(f, L["RB close"], 222, -338)
 pauseButton = makeButton(f, L["Pause"], 220, -360, 185, function()
  if T.Run() and T.Run().over then T.New() else T.Pause() end
  render()
 end)
 makeButton(f, L["New game"], 220, -388, 185, function() T.New(); render() end)
 f.KeysButton = makeButton(f, L["Keys"], 220, -416, 90, function()
  if KB then KB.Open("tetris", f) end
 end)
 makeButton(f, L["Close"], 315, -416, 90, function() PolestarTetrisAPI.Close(true) end)
 blocks, ghost = {}, {}
 for y = 1, 20 do
  blocks[y], ghost[y] = {}, {}
  for x = 1, 10 do
   local bg = f:CreateTexture(nil, "ARTWORK", nil, 0)
   bg:SetSize(tile - 1, tile - 1)
   bg:SetPoint("TOPLEFT", f, "TOPLEFT", 14 + (x-1)*tile, -50 - (y-1)*tile)
   bg:SetColorTexture(0.13, 0.15, 0.2, 1)
   local gh = f:CreateTexture(nil, "ARTWORK", nil, 1)
   gh:SetAllPoints(bg)
   ghost[y][x] = gh
   local b = f:CreateTexture(nil, "OVERLAY", nil, 1)
   b:SetAllPoints(bg)
   blocks[y][x] = b
  end
 end
 f:SetScript("OnKeyDown", function(_, key)
  action(key)
  if repeating[key] then held[key], repeatAt[key] = true, clock + 0.25 end
 end)
 f:SetScript("OnGamePadButtonDown", function(_, key)
  action(key)
  if repeating[key] then held[key], repeatAt[key] = true, clock + 0.25 end
 end)
 f:SetScript("OnKeyUp", function(_, key) held[key] = nil end)
 f:SetScript("OnGamePadButtonUp", function(_, key) held[key] = nil end)
 f:SetScript("OnHide", function()
  held = {}; repeatAt = {}; T.CloseRun()
  if KB then KB.OnOwnerHidden("tetris") end
 end)
 f:SetScript("OnUpdate", function(_, dt)
  clock = clock + dt
  for key in pairs(held) do
   if clock >= (repeatAt[key] or 0) then
    action(key)
    repeatAt[key] = clock + 0.07
   end
  end
  if T.Tick(dt) then render() end
 end)
 f:Hide()
 if Polestar.Gamepad and Polestar.Gamepad.Register then
  Polestar.Gamepad.Register(f, {
   rows = function() return {} end,
   key = function(key) action(key); return true end,
   back = function() PolestarTetrisAPI.Close(true) end,
  })
 end
 return f
end

PolestarTetrisAPI = {
 version = 1,
 Open = function()
  if InCombatLockdown and InCombatLockdown() then return false end
  if not frame then make() end
  rebuildKeys()
  if not T.Run() then T.New() end
  frame:Show()
  render()
  return true
 end,
 Close = function()
  if not frame or not frame:IsShown() then return false end
  local saved = T.CloseRun()
  frame:Hide()
  return saved
 end,
 IsOpen = function() return frame and frame:IsShown() or false end,
}

-- A fight with the window open (on the ground as on a flight): the run is saved and paused and the
-- keys are the character's again.
Polestar.RegisterEvent("PLAYER_REGEN_DISABLED", function()
 if not PolestarTetrisAPI.IsOpen() then return end
 PolestarTetrisAPI.Close(true)
 Polestar.Print(L["Tetris is saved and paused for the fight: type %s to continue."]:format("/polestar tetris"))
end)

local kbSavedPause = nil
if KB then
 KB.Register("tetris", {
  name = L["Tetris"],
  allowGamepad = true,
  actions = TETRIS_ACTIONS,
  getKey = function(actionId) return firstKeyboardKey(actionId) end,
  getDisplayKeys = function(actionId)
   local ov = T.db and type(T.db.keybinds) == "table" and T.db.keybinds[actionId]
   if ov == false then return KB.FormatKey(false) end
   if type(ov) == "string" and ov ~= "" then return KB.FormatKey(ov) end
   local kbKeys = keyboardKeysOf(actionId)
   if #kbKeys > 0 then return KB.FormatKeyList(kbKeys) end
   return KB.FormatKeyList(activeKeysByAction[actionId])
  end,
  setKey = function(actionId, key)
   local ok, conflictId = setCustomKey(actionId, key)
   if frame and frame:IsShown() then render() end
   return ok, conflictId
  end,
  reset = function()
   resetKeybinds()
   if frame and frame:IsShown() then render() end
  end,
  onOpen = function()
   if not frame or not frame:IsShown() then return end
   held, repeatAt = {}, {}
   local g = T.Run()
   kbSavedPause = g and g.paused or false
   if g and not g.over and not g.paused then
    g.paused = true
    render()
   end
   if not (InCombatLockdown and InCombatLockdown()) then
    frame:EnableKeyboard(false)
    if frame.EnableGamePadButton then frame:EnableGamePadButton(false) end
   end
  end,
  onClose = function()
   if frame and not (InCombatLockdown and InCombatLockdown()) then
    frame:EnableKeyboard(true)
    if frame.EnableGamePadButton then frame:EnableGamePadButton(true) end
   end
   local g = T.Run()
   if frame and frame:IsShown() and g and not g.over and kbSavedPause == false then
    g.paused = false
    render()
   end
   kbSavedPause = nil
  end,
 })
end

Polestar.Arcade.Register("tetris", PolestarTetrisAPI)
