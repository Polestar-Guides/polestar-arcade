-- Freedoom Arcade by petllama (https://github.com/petllama/FreedoomArcade), in Polestar as Polestar_Arcade.
-- Copyright (C) 2026 petllama. GPL-2.0-or-later, with petllama's permission: see LICENSE and CREDITS.md in this folder.
-- WoW integration: window, keyboard/mouse input, 35Hz game loop, slash commands.
local D = FreedoomArcade
local G, R, Draw = D.G, D.R, D.Draw
local floor = math.floor

local UI = {}
D.UI = UI

local defaults = { width = 800, detail = "high", alwaysRun = true, mouseSens = 1.0, sound = true, showFPS = false, aggroPause = true, keys = "qwerty" }
local db

local frame, view, title, fpsText
local accumulator = 0
local running = false
local looking = false
local lastCursorX

------------------------------------------------------------------------ quick save / load
UI.NUM_SLOTS = 5

-- slot is "quick" or 1..NUM_SLOTS
local function slotTable(slot)
	if slot == "quick" then return db.quicksave end
	db.saves = db.saves or {}
	return db.saves[slot]
end

local function slotName(slot)
	return slot == "quick" and "quicksave" or ("slot " .. slot)
end

function UI.SaveInfo(slot)
	local s = db and slotTable(slot)
	if not s then return nil end
	return string.format("E%dM%d  %s", s.episode, s.map, s.time or "")
end

function UI.CanSave()
	return G.state == "level" and G.player.mo ~= nil and G.player.playerstate == "live"
end

function UI.SaveSlot(slot, silent)
	local save, err = G.SaveGame()
	if not save then
		if not silent then
			if G.state == "level" then G.player.message = err end
			D.Print("can't save: " .. err)
		end
		return false
	end
	if slot == "quick" then
		db.quicksave = save
	else
		db.saves = db.saves or {}
		db.saves[slot] = save
	end
	if not silent then
		G.player.message = slot == "quick" and "Game saved." or ("Game saved to slot " .. slot .. ".")
		if not (frame and frame:IsShown()) then D.Print("saved to " .. slotName(slot)) end
	end
	return true
end

function UI.LoadSlot(slot)
	local s = slotTable(slot)
	if not s then
		D.Print(slot == "quick" and "no quicksave yet (F6 saves)" or ("save slot " .. slot .. " is empty"))
		return false
	end
	UI.Open()
	local ok, err = G.LoadGame(s)
	if not ok then
		D.Print("can't load: " .. tostring(err))
		return false
	end
	G.paused = false
	G.keepPaused = false
	G.player.message = slot == "quick" and "Game loaded." or ("Loaded slot " .. slot .. ".")
	return true
end

function UI.QuickSave(silent) return UI.SaveSlot("quick", silent) end
function UI.QuickLoad() return UI.LoadSlot("quick") end

------------------------------------------------------------------------ input
local inp = G.input
local held = {}
local KB = PolestarArcadeKeybinds
local L = (Polestar and Polestar.L) or setmetatable({}, { __index = function(_, k) return k end })

-- The arrows, Ctrl, Space, Shift and Alt are the default fixed bindings, and
-- the letters and weapon keys come from db.keys ("qwerty", "azerty", or "wow").
-- Per-action custom overrides in db.keybinds layer cleanly on top of any preset:
--   db.keybinds[actionId] = "KEY"  -> replaces that action's default key(s)
--   db.keybinds[actionId] = false  -> explicitly unbound
local ACTIONS = { "forward", "back", "left", "right", "strafeleft", "straferight", "strafe", "run", "fire", "use" }
local HOLD_ACTIONS = {}
for _, a in ipairs(ACTIONS) do HOLD_ACTIONS[a] = true end

local WEAPON_SLOT_BY_ID = {
	weapon1 = 0, weapon2 = 1, weapon3 = 2, weapon4 = 3,
	weapon5 = 4, weapon6 = 5, weapon7 = 6,
}
local WEAPON_ID_BY_SLOT = {
	[0] = "weapon1", [1] = "weapon2", [2] = "weapon3", [3] = "weapon4",
	[4] = "weapon5", [5] = "weapon6", [6] = "weapon7",
}

local FREEDOOM_ACTIONS = {
	{ id = "forward", label = L["Move Forward"], group = L["Movement"] },
	{ id = "back", label = L["Move Backward"], group = L["Movement"] },
	{ id = "strafeleft", label = L["Strafe Left"], group = L["Movement"] },
	{ id = "straferight", label = L["Strafe Right"], group = L["Movement"] },
	{ id = "left", label = L["Turn Left"], group = L["Movement"] },
	{ id = "right", label = L["Turn Right"], group = L["Movement"] },
	{ id = "run", label = L["Run / Walk"], group = L["Movement"] },
	{ id = "strafe", label = L["Strafe Modifier"], group = L["Movement"] },
	{ id = "fire", label = L["Fire"], group = L["Combat & Actions"] },
	{ id = "use", label = L["Use / Open"], group = L["Combat & Actions"] },
	{ id = "automap", label = L["Automap"], group = L["Combat & Actions"] },
	{ id = "pause", label = L["Pause"], group = L["Combat & Actions"] },
	{ id = "menu", label = L["Menu"], group = L["Combat & Actions"] },
	{ id = "quicksave", label = L["Quick Save"], group = L["Combat & Actions"] },
	{ id = "quickload", label = L["Quick Load"], group = L["Combat & Actions"] },
	{ id = "weapon1", label = L["Weapon 1 (Fist / Chainsaw)"], group = L["Weapons"] },
	{ id = "weapon2", label = L["Weapon 2 (Pistol)"], group = L["Weapons"] },
	{ id = "weapon3", label = L["Weapon 3 (Shotgun)"], group = L["Weapons"] },
	{ id = "weapon4", label = L["Weapon 4 (Chaingun)"], group = L["Weapons"] },
	{ id = "weapon5", label = L["Weapon 5 (Rocket Launcher)"], group = L["Weapons"] },
	{ id = "weapon6", label = L["Weapon 6 (Plasma Rifle)"], group = L["Weapons"] },
	{ id = "weapon7", label = L["Weapon 7 (BFG)"], group = L["Weapons"] },
}

local FIXED = {
	UP = "forward", DOWN = "back", LEFT = "left", RIGHT = "right",
	LCTRL = "fire", RCTRL = "fire", SPACE = "use",
	LSHIFT = "run", RSHIFT = "run", LALT = "strafe", RALT = "strafe",
}
local FIXED_BY_ACTION = {
	forward = { "UP" },
	back = { "DOWN" },
	left = { "LEFT" },
	right = { "RIGHT" },
	fire = { "LCTRL", "RCTRL" },
	use = { "SPACE" },
	run = { "LSHIFT", "RSHIFT" },
	strafe = { "LALT", "RALT" },
}
local COMMANDS = { ESCAPE = true, ENTER = true, TAB = true, P = true, PAUSE = true, F6 = true, F9 = true }
local COMMAND_DEFAULTS = {
	automap = { "TAB", "M" },
	pause = { "P", "PAUSE" },
	menu = { "ESCAPE" },
	quicksave = { "F6" },
	quickload = { "F9" },
}
local NOT_WEAPONS = { M = true, F = true }
local LETTERS = {
	qwerty = { forward = { "W" }, back = { "S" }, strafeleft = { "A" }, straferight = { "D" }, left = { "Q" }, right = { "E" }, use = { "F" } },
	azerty = { forward = { "Z" }, back = { "S" }, strafeleft = { "Q" }, straferight = { "D" }, left = { "A" }, right = { "E" }, use = { "F" } },
}
-- Weapon slots 0-6: the number row, and on AZERTY also its unshifted characters.
local WEAPONS = {
	qwerty = { { "1" }, { "2" }, { "3" }, { "4" }, { "5" }, { "6" }, { "7" } },
	azerty = { { "1", "&" }, { "2", "\195\169" }, { "3", '"' }, { "4", "'" }, { "5", "(" }, { "6", "-" }, { "7", "\195\168" } },
}
local WOW = { forward = "MOVEFORWARD", back = "MOVEBACKWARD", strafeleft = "STRAFELEFT", straferight = "STRAFERIGHT", left = "TURNLEFT", right = "TURNRIGHT" }
local MODIFIERS = { ALT = true, CTRL = true, SHIFT = true, META = true }
-- Mouse buttons, the wheel and gamepad buttons never reach the window's OnKeyDown.
local function unreachable(key)
	return key:find("^BUTTON%d") or key:find("^MOUSEWHEEL") or key:find("^PAD")
end
UI.KEYS_HELP = "/doom keys [wow|qwerty|azerty|reset] - open keybinds or pick a preset"
UI.KEYS = { wow = "the keys your character moves with", qwerty = "WASD, Q/E turn", azerty = "ZQSD, A/E turn" }

-- key -> an action string (hold or command), or a weapon slot 0-6
local keymap = {}
-- actionId -> ordered list of active keys bound to it
local activeKeysByAction = {}

-- The unmodified keyboard keys bound to a WoW binding (a key held with Shift
-- is the game's run, so SHIFT-2 is never weapon 2).
local function wowKeys(binding)
	local out = {}
	if not GetBindingKey then return out end
	for _, key in ipairs({ GetBindingKey(binding) }) do
		local mod = type(key) == "string" and key:match("^(%u+)%-.")
		if type(key) == "string" and not (mod and MODIFIERS[mod]) and not unreachable(key) then out[#out + 1] = key end
	end
	return out
end

-- The mode in effect: a saved mode this version doesn't know (a later
-- version's) plays as the default and stays saved.
local function keysMode()
	return db and UI.KEYS[db.keys] and db.keys or defaults.keys
end

local function mappedValue(actionId)
	if WEAPON_SLOT_BY_ID[actionId] ~= nil then return WEAPON_SLOT_BY_ID[actionId] end
	return actionId
end

local function buildKeys()
	local map = {}
	local byAction = {}
	local custom = (db and type(db.keybinds) == "table") and db.keybinds or nil

	local function record(actionId, key)
		map[key] = mappedValue(actionId)
		byAction[actionId] = byAction[actionId] or {}
		byAction[actionId][#byAction[actionId] + 1] = key
	end

	-- Pass 1: explicit custom overrides always win over every default.
	if custom then
		for _, spec in ipairs(FREEDOOM_ACTIONS) do
			local v = custom[spec.id]
			if type(v) == "string" and v ~= "" and map[v] == nil then
				record(spec.id, v)
			end
		end
	end

	local function isOverridden(actionId)
		return custom ~= nil and custom[actionId] ~= nil
	end

	local function freeDefault(key)
		return map[key] == nil and not FIXED[key] and not COMMANDS[key]
	end

	local mode = keysMode()
	local fromWow = {}
	if mode == "wow" then
		for action, binding in pairs(WOW) do
			if not isOverridden(action) then
				for _, key in ipairs(wowKeys(binding)) do
					if freeDefault(key) then record(action, key); fromWow[action] = true end
				end
			end
		end
		for slot = 0, 6 do
			local wid = WEAPON_ID_BY_SLOT[slot]
			if not isOverridden(wid) then
				for _, key in ipairs(wowKeys("ACTIONBUTTON" .. (slot + 1))) do
					if freeDefault(key) and not NOT_WEAPONS[key] then record(wid, key); fromWow[slot] = true end
				end
			end
		end
	end

	-- Pass 2: preset letter and weapon defaults (primary keys first).
	for action, keys in pairs(LETTERS[mode] or LETTERS.qwerty) do
		if not isOverridden(action) and not fromWow[action] then
			for _, key in ipairs(keys) do
				if freeDefault(key) then record(action, key) end
			end
		end
	end
	for slot, keys in ipairs(WEAPONS[mode] or WEAPONS.qwerty) do
		local wid = WEAPON_ID_BY_SLOT[slot - 1]
		if not isOverridden(wid) and not fromWow[slot - 1] then
			for _, key in ipairs(keys) do
				if freeDefault(key) then record(wid, key) end
			end
		end
	end

	-- Pass 3: fixed defaults (arrows, Ctrl, Space, Shift, Alt) and command defaults (Tab/M, P/Pause, Esc, F6, F9).
	for action, keys in pairs(FIXED_BY_ACTION) do
		if not isOverridden(action) then
			for _, key in ipairs(keys) do
				if map[key] == nil then record(action, key) end
			end
		end
	end
	for action, keys in pairs(COMMAND_DEFAULTS) do
		if not isOverridden(action) then
			for _, key in ipairs(keys) do
				if map[key] == nil then record(action, key) end
			end
		end
	end

	return map, byAction
end

local function actionOf(key)
	return keymap[key]
end

local function setAction(action, down)
	inp[action] = down
end

local function OnKeyDown(self, key)
	if held[key] then return end
	held[key] = true
	local action = actionOf(key)
	if G.state == "level" and not G.paused then
		if HOLD_ACTIONS[action] then
			setAction(action, true)
			return
		end
		if D.AM.active and (key == "=" or key == "+" or key == "EQUALS" or key == "NUMPADPLUS") then
			D.AM.Zoom(1)
		elseif D.AM.active and (key == "-" or key == "MINUS" or key == "NUMPADMINUS") then
			D.AM.Zoom(-1)
		elseif type(action) == "number" then
			inp.weapon = action
		elseif action == "quicksave" then
			UI.QuickSave()
		elseif action == "quickload" then
			UI.QuickLoad()
		elseif action == "automap" then
			D.AM.Toggle()
		elseif action == "menu" then
			G.OpenMenu()
		elseif action == "pause" then
			G.paused = not G.paused
		elseif key == "ESCAPE" then
			G.OpenMenu()
		end
		return
	end
	if G.state == "level" and G.paused then
		if action == "pause" or action == "menu" or key == "ESCAPE" then
			G.paused = false
			G.keepPaused = false
		elseif action == "quickload" then
			UI.QuickLoad()
		end
		return
	end
	if action == "quickload" and (G.state == "menu" or G.state == "title") then
		if UI.QuickLoad() then return end
	end
	if G.state == "menu" then
		if action == "forward" or key == "UP" then G.MenuKey("up")
		elseif action == "back" or key == "DOWN" then G.MenuKey("down")
		elseif key == "ENTER" or key == "SPACE" or key == "LCTRL" or action == "use" or action == "fire" then G.MenuKey("enter")
		elseif key == "ESCAPE" or key == "BACKSPACE" or action == "menu" then
			if G.menu.page == "main" and G.menuReturn ~= "level" then
				UI.Close()
			else
				G.MenuKey("back")
			end
		end
		return
	end
	if G.state == "title" then
		if key == "ESCAPE" or action == "menu" then UI.Close() else G.Continue() end
		return
	end
	-- intermission / finale
	if (key == "ESCAPE" or action == "menu") and G.state == "finale" then
		G.state = "title"
	elseif action == "use" or action == "fire" or key == "ENTER" then
		G.Continue()
	end
end

-- An action lets go when its last held key does (W and Up both move forward).
local function OnKeyUp(self, key)
	held[key] = nil
	local action = actionOf(key)
	if not HOLD_ACTIONS[action] then return end
	for k in pairs(held) do
		if actionOf(k) == action then return end
	end
	setAction(action, false)
end

local function clearInput()
	for k in pairs(held) do held[k] = nil end
	for _, action in ipairs(ACTIONS) do inp[action] = false end
	inp.mousex = 0
	looking = false
end

-- The keys again (on opening, a new /doom keys, custom keybind change, or
-- UPDATE_BINDINGS, which other addons' override bindings fire too): when any
-- key's job changed, nothing stays held; otherwise held keys and a mouse turn go on.
local function sameKeys(a, b)
	for k, v in pairs(a) do
		if b[k] ~= v then return false end
	end
	for k, v in pairs(b) do
		if a[k] ~= v then return false end
	end
	return true
end

function UI.GetActionKeys(actionId)
	return activeKeysByAction[actionId] or {}
end

function UI.GetActionKey(actionId)
	local keys = activeKeysByAction[actionId]
	return keys and keys[1] or nil
end

local function updateChromeHints()
	local fmt = KB and KB.FormatKey or function(k) return k or "Unbound" end
	local menuK = fmt(UI.GetActionKey("menu"))
	local mapK = fmt(UI.GetActionKey("automap"))
	local saveK = fmt(UI.GetActionKey("quicksave"))
	local loadK = fmt(UI.GetActionKey("quickload"))
	local pauseK = fmt(UI.GetActionKey("pause"))
	if title then
		title:SetText(string.format(
			"Freedoom Arcade by petllama  |cff999999(%s: menu, %s: map, %s/%s: quick save/load, %s: pause)|r",
			menuK, mapK, saveK, loadK, pauseK))
	end
	local dressed = Polestar and Polestar.Arcade and Polestar.Arcade.window
	if frame and frame.psDressed and dressed and dressed.Note then
		dressed.Note:SetText(string.format(
			"3 levels of Freedoom Phase 1. %s: menu, %s: map, %s: pause, %s/%s: save/load.",
			menuK, mapK, pauseK, saveK, loadK))
	end
end

function UI.ApplyKeys()
	local new, byAction = buildKeys()
	activeKeysByAction = byAction
	if not sameKeys(new, keymap) then
		clearInput()
		keymap = new
	end
	updateChromeHints()
end

function UI.SetCustomKey(actionId, key)
	if not db then return false end
	db.keybinds = db.keybinds or {}
	if key == false or key == nil then
		db.keybinds[actionId] = false
		UI.ApplyKeys()
		return true, nil
	end
	if type(key) ~= "string" or key == "" then return false end
	-- Deduplicate conflicts cleanly within Freedoom Arcade.
	local conflictId = nil
	for _, spec in ipairs(FREEDOOM_ACTIONS) do
		local otherId = spec.id
		if otherId ~= actionId then
			if db.keybinds[otherId] == key then
				db.keybinds[otherId] = false
				conflictId = conflictId or otherId
			elseif db.keybinds[otherId] == nil then
				local keys = activeKeysByAction[otherId]
				if keys and #keys == 1 and keys[1] == key then
					db.keybinds[otherId] = false
					conflictId = conflictId or otherId
				end
			end
		end
	end
	db.keybinds[actionId] = key
	UI.ApplyKeys()
	return true, conflictId
end

function UI.ResetKeybinds()
	if not db then return end
	db.keybinds = nil
	UI.ApplyKeys()
end

local kbSavedPause = nil
local function onKeybindsOpen()
	if not frame or not frame:IsShown() then return end
	clearInput()
	kbSavedPause = G.paused
	if G.state == "level" then G.paused = true end
	if not (InCombatLockdown and InCombatLockdown()) then
		frame:EnableKeyboard(false)
	end
end

local function onKeybindsClose()
	if frame and not (InCombatLockdown and InCombatLockdown()) then
		frame:EnableKeyboard(true)
	end
	if frame and frame:IsShown() and G.state == "level" and kbSavedPause ~= nil then
		G.paused = kbSavedPause
	end
	kbSavedPause = nil
end

if KB then
	KB.Register("freedoom", {
		name = L["Freedoom Arcade"],
		allowGamepad = false,
		actions = FREEDOOM_ACTIONS,
		presets = {
			{ id = "qwerty", label = "QWERTY" },
			{ id = "azerty", label = "AZERTY" },
			{ id = "wow", label = L["WoW Keys"] },
		},
		getPreset = function() return keysMode() end,
		setPreset = function(mode)
			if db and UI.KEYS[mode] then
				db.keys = mode
				UI.ApplyKeys()
			end
		end,
		getKey = function(actionId) return UI.GetActionKey(actionId) end,
		getDisplayKeys = function(actionId) return KB.FormatKeyList(UI.GetActionKeys(actionId)) end,
		setKey = function(actionId, key) return UI.SetCustomKey(actionId, key) end,
		reset = function() UI.ResetKeybinds() end,
		onOpen = onKeybindsOpen,
		onClose = onKeybindsClose,
	})
end

-- Once, in the default QWERTY mode, when the character moves forward in WoW
-- with a letter other than W (ZQSD on AZERTY): which commands fit.
function UI.KeysHint()
	if not db or db.keysHint or keysMode() ~= "qwerty" then return end
	local key
	for _, k in ipairs(wowKeys("MOVEFORWARD")) do
		if k == "W" then return end
		if not FIXED[k] and not COMMANDS[k] then key = key or k end
	end
	if not key then return end
	db.keysHint = true
	D.Print("you move forward with " .. key .. " in WoW: type /doom keys wow to play with your WoW keys" .. (key == "Z" and ", or /doom keys azerty for ZQSD." or "."))
end

------------------------------------------------------------------------ loop
local fpsFrames, fpsTime = 0, 0

local function OnUpdate(self, elapsed)
	if not running then return end
	if elapsed > 0.25 then elapsed = 0.25 end
	accumulator = accumulator + elapsed
	if looking then
		local x = GetCursorPosition()
		if lastCursorX then
			inp.mousex = inp.mousex + (x - lastCursorX) * db.mouseSens
		end
		lastCursorX = x
	end
	local tics = floor(accumulator * 35)
	if tics > 0 then
		if tics > 4 then tics = 4; accumulator = 0 else accumulator = accumulator - tics / 35 end
		for _ = 1, tics do G.Ticker() end
		local ok, err = pcall(G.Display)
		if not ok then
			running = false
			D.Print("render error: " .. tostring(err))
		end
	end
	if db.showFPS then
		fpsFrames = fpsFrames + 1
		fpsTime = fpsTime + elapsed
		if fpsTime >= 1 then
			fpsText:SetText(string.format("%d fps  %d quads", fpsFrames / fpsTime, Draw.stats.quads))
			fpsFrames, fpsTime = 0, 0
		end
	end
end

------------------------------------------------------------------------ window
local function applySize()
	local w = db.width
	local h = floor(w * 0.75 + 0.5)
	frame:SetSize(w + 8, h + 28)
	view:SetSize(w, h)
	Draw.SetScale(w, h)
end

local function applyDetail()
	R.SetViewSize(db.detail == "low" and 160 or 320, 168)
end

local function createFrame()
	frame = CreateFrame("Frame", D.STANDALONE and "FreedoomArcadeFrame" or D.ADDON .. "Frame", UIParent)
	frame:SetFrameStrata("DIALOG")
	frame:SetToplevel(true)
	frame:SetPoint("CENTER")
	frame:SetMovable(true)
	frame:SetClampedToScreen(true)
	frame:EnableMouse(true)
	frame:Hide()

	local bg = frame:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints(frame)
	bg:SetColorTexture(0.12, 0.02, 0.02, 0.95)

	local bar = CreateFrame("Frame", nil, frame)
	bar:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
	bar:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, 0)
	bar:SetHeight(22)
	bar:EnableMouse(true)
	bar:RegisterForDrag("LeftButton")
	bar:SetScript("OnDragStart", function() frame:StartMoving() end)
	bar:SetScript("OnDragStop", function() frame:StopMovingOrSizing() end)

	title = bar:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	title:SetPoint("LEFT", bar, "LEFT", 8, 0)
	title:SetText("Freedoom Arcade by petllama  |cff999999(Esc: menu, Tab: map, F6/F9: quick save/load, P: pause)|r")

	fpsText = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	fpsText:SetPoint("RIGHT", bar, "RIGHT", -28, 0)

	local close = CreateFrame("Button", nil, bar, "UIPanelCloseButton")
	close:SetPoint("RIGHT", bar, "RIGHT", 2, 0)
	close:SetScript("OnClick", function() UI.Close() end)

	local keysBtn = CreateFrame("Button", nil, bar, "UIPanelButtonTemplate")
	keysBtn:SetSize(46, 18)
	keysBtn:SetText(L["Keys"])
	keysBtn:SetPoint("RIGHT", close, "LEFT", -4, 0)
	keysBtn:SetScript("OnClick", function()
		if KB then KB.Open("freedoom", frame) end
	end)

	fpsText:ClearAllPoints()
	fpsText:SetPoint("RIGHT", keysBtn, "LEFT", -8, 0)

	view = CreateFrame("Frame", nil, frame)
	view:SetPoint("TOPLEFT", frame, "TOPLEFT", 4, -24)
	if view.SetClipsChildren then view:SetClipsChildren(true) end
	local vbg = view:CreateTexture(nil, "BACKGROUND")
	vbg:SetAllPoints(view)
	vbg:SetColorTexture(0, 0, 0, 1)
	view:EnableMouse(true)
	view:SetScript("OnMouseDown", function(_, button)
		if button == "LeftButton" then
			if G.state == "level" then inp.fire = true else G.Continue() end
		elseif button == "RightButton" then
			looking = true
			lastCursorX = GetCursorPosition()
		end
	end)
	view:EnableMouseWheel(true)
	view:SetScript("OnMouseWheel", function(_, delta)
		if G.state == "level" and D.AM.active then D.AM.Zoom(delta) end
	end)
	view:SetScript("OnMouseUp", function(_, button)
		if button == "LeftButton" then
			inp.fire = false
		elseif button == "RightButton" then
			looking = false
		end
	end)

	frame:EnableKeyboard(true)
	frame:SetScript("OnKeyDown", OnKeyDown)
	frame:SetScript("OnKeyUp", OnKeyUp)
	frame:SetScript("OnUpdate", OnUpdate)
	frame:SetScript("OnHide", function()
		running = false
		clearInput()
		if G.state == "level" then G.paused = true end
		if KB then KB.OnOwnerHidden("freedoom") end
	end)

	Draw.Init(view)
	applySize()
	applyDetail()
	R.Init()
	frame.bg, frame.bar, frame.title, frame.fps, frame.close, frame.keysBtn, frame.view = bg, bar, title, fpsText, close, keysBtn, view
	for _, fn in ipairs(UI.windowHooks) do pcall(fn, frame) end
	UI.LayoutBar()
end

function UI.LayoutBar()
	if not frame then return end
	local bar = frame.bar
	local dressed = Polestar and Polestar.Arcade and Polestar.Arcade.window
	if frame.psDressed and dressed and dressed.Close then
		local activeBtn = frame.psKeysBtn
		if not activeBtn and Polestar.Widgets and type(Polestar.Widgets.Button) == "function" then
			activeBtn = Polestar.Widgets.Button(bar, L["Keys"], function()
				if KB then KB.Open("freedoom", frame) end
			end, { width = 52, height = 18 })
			frame.psKeysBtn = activeBtn
		end
		if activeBtn then
			if frame.keysBtn then frame.keysBtn:Hide() end
			activeBtn:ClearAllPoints()
			activeBtn:SetPoint("RIGHT", dressed.Close, "LEFT", -6, 0)
			activeBtn:Show()
		elseif frame.keysBtn then
			frame.keysBtn:ClearAllPoints()
			frame.keysBtn:SetPoint("RIGHT", dressed.Close, "LEFT", -6, 0)
			frame.keysBtn:Show()
			activeBtn = frame.keysBtn
		end
		if frame.fps and frame.fps.ClearAllPoints and activeBtn then
			frame.fps:ClearAllPoints()
			frame.fps:SetPoint("RIGHT", activeBtn, "LEFT", -8, 0)
		end
		if dressed.Note and dressed.Note.SetPoint then
			dressed.Note:SetPoint("RIGHT", frame.fps or activeBtn or dressed.Close, "LEFT", -8, 0)
		end
	elseif frame.keysBtn then
		if frame.psKeysBtn then frame.psKeysBtn:Hide() end
		frame.keysBtn:ClearAllPoints()
		frame.keysBtn:SetPoint("RIGHT", frame.close, "LEFT", -4, 0)
		frame.keysBtn:Show()
		if frame.fps and frame.fps.ClearAllPoints then
			frame.fps:ClearAllPoints()
			frame.fps:SetPoint("RIGHT", frame.keysBtn, "LEFT", -8, 0)
		end
	end
	updateChromeHints()
end

-- Called with the window once it is made (FreedoomArcadeAPI.OnWindow).
UI.windowHooks = {}
function UI.Window() return frame end
function UI.IsOpen() return frame ~= nil and frame:IsShown() end

function UI.Open()
	if not frame then createFrame() end
	UI.ApplyKeys()
	UI.KeysHint()
	frame:Show()
	running = true
	accumulator = 0
	if G.state == "level" and not G.keepPaused then G.paused = false end
end

function UI.Close()
	if frame then frame:Hide() end
end

-- Quick-save (in a level), pause until P and close: the keyboard goes back to the character.
-- Returns whether it saved.
function UI.SuspendAndClose()
	local saved = false
	if G.state == "level" then
		saved = UI.QuickSave(true) and true or false
		G.paused = true
		G.keepPaused = true
	end
	UI.Close()
	return saved
end

function UI.Toggle()
	if frame and frame:IsShown() then UI.Close() else UI.Open() end
end

------------------------------------------------------------------------ slash commands
local function help()
	D.Print("/doom - open or close the game window")
	D.Print("/doom size <400-1600> - window width")
	D.Print("/doom detail high|low - 320 or 160 render columns")
	D.Print("/doom run - toggle always-run")
	D.Print("/doom sens <0.1-5> - mouse turn sensitivity")
	D.Print("/doom sound - toggle sound effects")
	D.Print("/doom fps - toggle fps counter")
	D.Print("/doom warp <E1M1> [skill 1-5] - jump to a map")
	D.Print("/doom save | load - quick save / load (F6 / F9 in game)")
	D.Print("/doom save <1-5> | load <1-5> - save slots (also on the minimap button's right-click menu)")
	D.Print("/doom aggro - toggle auto save + pause when you enter combat")
	D.Print("/doom minimap - show or hide the minimap button")
	D.Print(UI.KEYS_HELP)
end

-- A copy inside another addon leaves the commands to the standalone addon when that one has them. Inside Polestar
-- with the game's gamepad interface on (Tetris is played there), none: a slash command typed in the chat taints
-- it and blocks the gamepad's actions (Polestar's Core/Init.lua, ns.GamepadUI). Freedoom Arcade is not offered there.
if not SlashCmdList.FREEDOOMARCADE and not (Polestar and Polestar.GamepadUI and Polestar.GamepadUI()) then
SLASH_FREEDOOMARCADE1 = "/arcade"
SLASH_FREEDOOMARCADE2 = "/freedoom"
SLASH_FREEDOOMARCADE3 = "/doom"
SlashCmdList.FREEDOOMARCADE = function(msg)
	msg = (msg or ""):lower()
	local cmd, arg = msg:match("^(%S*)%s*(.-)$")
	if cmd == "" then
		UI.Toggle()
	elseif cmd == "size" then
		local w = tonumber(arg)
		if w then
			db.width = math.max(400, math.min(1600, floor(w)))
			if frame then applySize() end
		end
	elseif cmd == "detail" then
		db.detail = arg == "low" and "low" or "high"
		if frame then applyDetail() end
		D.Print("detail: " .. db.detail)
	elseif cmd == "run" then
		db.alwaysRun = not db.alwaysRun
		G.alwaysRun = db.alwaysRun
		D.Print("always run: " .. tostring(db.alwaysRun))
	elseif cmd == "sens" then
		db.mouseSens = tonumber(arg) or db.mouseSens
	elseif cmd == "sound" then
		db.sound = not db.sound
		D.Sound.enabled = db.sound
		D.Print("sound: " .. tostring(db.sound))
	elseif cmd == "fps" then
		db.showFPS = not db.showFPS
		if fpsText then fpsText:SetText("") end
	elseif cmd == "save" or cmd == "load" then
		local n = tonumber(arg)
		local slot = (n and n >= 1 and n <= UI.NUM_SLOTS) and floor(n) or "quick"
		if cmd == "save" then UI.SaveSlot(slot) else UI.LoadSlot(slot) end
	elseif cmd == "minimap" then
		D.Minimap.Toggle()
	elseif cmd == "keys" or cmd == "keybinds" or cmd == "controls" then
		if arg == "reset" then
			UI.ResetKeybinds()
			D.Print("keybinds reset to " .. keysMode() .. " defaults.")
		elseif UI.KEYS[arg] then
			db.keys = arg
			UI.ApplyKeys()
			if KB and KB.IsOpen("freedoom") then KB.Refresh() end
			D.Print("keys: " .. keysMode() .. " (" .. UI.KEYS[keysMode()] .. ")")
		elseif arg == "" then
			if KB and KB.Open("freedoom", frame) then
				D.Print("keys: " .. keysMode() .. " (" .. UI.KEYS[keysMode()] .. ")")
			else
				D.Print("keys: " .. keysMode() .. " (" .. UI.KEYS[keysMode()] .. ")")
			end
		else
			D.Print(UI.KEYS_HELP)
		end
	elseif cmd == "aggro" then
		db.aggroPause = not db.aggroPause
		D.Print("pause on aggro: " .. (db.aggroPause and "on" or "off"))
	elseif cmd == "warp" then
		local e, m = arg:match("e(%d)m(%d)")
		local skill = tonumber(arg:match("%s(%d)$") or "3")
		if e and m then
			UI.Open()
			G.InitNew(math.max(0, math.min(4, skill - 1)), tonumber(e), tonumber(m))
		end
	else
		help()
	end
end
end

------------------------------------------------------------------------ init
-- entering combat: save, pause and hand the keyboard back to the character
-- (remindAfterFight: the fight's end says how to come back, once: #2899)
local remindAfterFight = false
function UI.OnAggro()
	if not db or not db.aggroPause then return end
	if not frame or not frame:IsShown() then return end
	local saved = UI.SuspendAndClose()
	remindAfterFight = true
	if PlaySound and SOUNDKIT and SOUNDKIT.RAID_WARNING then PlaySound(SOUNDKIT.RAID_WARNING, "Master") end
	if RaidNotice_AddMessage and RaidWarningFrame then
		RaidNotice_AddMessage(RaidWarningFrame, "Freedoom Arcade paused - you have aggro!", ChatTypeInfo and ChatTypeInfo["RAID_WARNING"] or { r = 1, g = 0.2, b = 0.2 })
	end
	D.Print("you're in combat! Game " .. (saved and "saved and " or "") .. "paused. Type /doom to come back, P to resume.")
end

-- Only the fight that paused the game ends with the reminder; later fights,
-- with the game still put away, say nothing.
function UI.OnCombatEnd()
	if not remindAfterFight then return end
	remindAfterFight = false
	if db and db.aggroPause and G.keepPaused and frame and not frame:IsShown() then
		D.Print("combat over. Type /doom to get back to Doom.")
	end
end

local loader = CreateFrame("Frame")
loader:RegisterEvent("ADDON_LOADED")
loader:RegisterEvent("PLAYER_REGEN_DISABLED")
loader:RegisterEvent("PLAYER_REGEN_ENABLED")
loader:RegisterEvent("UPDATE_BINDINGS")
loader:SetScript("OnEvent", function(self, event, name)
	if event == "UPDATE_BINDINGS" then return UI.ApplyKeys() end
	if event == "PLAYER_REGEN_DISABLED" then return UI.OnAggro() end
	if event == "PLAYER_REGEN_ENABLED" then return UI.OnCombatEnd() end
	if name ~= D.ADDON then return end
	-- Saved per folder: FreedoomArcadeDB, or <folder>DB for a copy inside another addon.
	local dbName = D.STANDALONE and "FreedoomArcadeDB" or D.ADDON .. "DB"
	_G[dbName] = _G[dbName] or {}
	db = _G[dbName]
	for k, v in pairs(defaults) do
		if db[k] == nil then db[k] = v end
	end
	-- A copy inside another addon is opened from that addon: its minimap button starts hidden.
	if db.minimapHidden == nil and not D.STANDALONE then db.minimapHidden = true end
	G.alwaysRun = db.alwaysRun
	D.Sound.enabled = db.sound
	UI.ApplyKeys()
	if D.Minimap then D.Minimap.Init(db) end
	self:UnregisterEvent("ADDON_LOADED")
end)

-- expose for testing
UI._OnKeyDown, UI._OnKeyUp, UI._OnUpdate = OnKeyDown, OnKeyUp, OnUpdate
function UI._SetDB(t) db = t end
