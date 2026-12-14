-- Polestar Arcade: per-game keybind manager and click-to-rebind panel.
-- GPL-2.0-or-later / GPL-3.0-only (see LICENSE).
local ADDON = ...
local L = (Polestar and Polestar.L) or setmetatable({}, { __index = function(_, k) return k end })

-- WoW Options > Keybindings labels (open / toggle each game only; gameplay keys stay inside the Arcade panel).
BINDING_HEADER_POLESTAR_ARCADE = L["Polestar Arcade"]
BINDING_NAME_POLESTAR_ARCADE_FREEDOOM = L["Toggle Freedoom Arcade"]
BINDING_NAME_POLESTAR_ARCADE_SKYJEWELS = L["Toggle Sky Jewels"]
BINDING_NAME_POLESTAR_ARCADE_TETRIS = L["Toggle Tetris"]

local KB = {}
PolestarArcadeKeybinds = KB
if Polestar then Polestar.ArcadeKeybinds = KB end

local GAME_ORDER = { "freedoom", "tetris", "skyjewels" }
local games = {}

local frame
local activeGameId
local pausedGameId
local capturingAction
local statusMessage

------------------------------------------------------------------------ key formatting & validation

local KEY_LABELS = {
	UP = "Up",
	DOWN = "Down",
	LEFT = "Left",
	RIGHT = "Right",
	SPACE = "Space",
	TAB = "Tab",
	ENTER = "Enter",
	ESCAPE = "Esc",
	BACKSPACE = "Backspace",
	DELETE = "Del",
	INSERT = "Ins",
	HOME = "Home",
	END = "End",
	PAGEUP = "PgUp",
	PAGEDOWN = "PgDn",
	PAUSE = "Pause",
	LCTRL = "LCtrl",
	RCTRL = "RCtrl",
	LSHIFT = "LShift",
	RSHIFT = "RShift",
	LALT = "LAlt",
	RALT = "RAlt",
	EQUALS = "=",
	MINUS = "-",
	NUMPADPLUS = "Num+",
	NUMPADMINUS = "Num-",
	NUMPADMULTIPLY = "Num*",
	NUMPADDIVIDE = "Num/",
	NUMPADDECIMAL = "Num.",
	PADDLEFT = "D-Left",
	PADDRIGHT = "D-Right",
	PADDUP = "D-Up",
	PADDDOWN = "D-Down",
	PAD1 = "Pad A",
	PAD2 = "Pad B",
	PAD3 = "Pad X",
	PAD4 = "Pad Y",
	PADFORWARD = "Start",
	PADBACK = "Back",
	PADLSHOULDER = "LB",
	PADRSHOULDER = "RB",
	PADLTRIGGER = "LT",
	PADRTRIGGER = "RT",
}

function KB.FormatKey(key)
	if not key or key == "" or key == false then return L["Unbound"] end
	if KEY_LABELS[key] then return KEY_LABELS[key] end
	local num = key:match("^NUMPAD(%d)$")
	if num then return "Num" .. num end
	return tostring(key)
end

function KB.FormatKeyList(keys)
	if type(keys) ~= "table" or #keys == 0 then return L["Unbound"] end
	local out, seen = {}, {}
	for _, k in ipairs(keys) do
		local label = KB.FormatKey(k)
		if not seen[label] then
			seen[label] = true
			out[#out + 1] = label
		end
	end
	if #out == 0 then return L["Unbound"] end
	return table.concat(out, " / ")
end

function KB.IsKeyAllowed(key, allowGamepad)
	if type(key) ~= "string" or key == "" then return false end
	if key == "ESCAPE" then return false end
	if key:find("^BUTTON%d") or key:find("^MOUSEWHEEL") then return false end
	if not allowGamepad and key:find("^PAD") then return false end
	return true
end

------------------------------------------------------------------------ game registry & data operations

function KB.Register(id, spec)
	if type(id) ~= "string" or type(spec) ~= "table" then return end
	spec.id = id
	games[id] = spec
end

function KB.GetGame(id)
	return games[id]
end

local function orderedGames()
	local out, seen = {}, {}
	for _, id in ipairs(GAME_ORDER) do
		if games[id] then
			out[#out + 1] = games[id]
			seen[id] = true
		end
	end
	for id, spec in pairs(games) do
		if not seen[id] then out[#out + 1] = spec end
	end
	return out
end

local function findActionLabel(spec, actionId)
	if not spec or not spec.actions then return tostring(actionId) end
	for _, act in ipairs(spec.actions) do
		if act.id == actionId then return act.label or actionId end
	end
	return tostring(actionId)
end

function KB.SetKey(gameId, actionId, key)
	local spec = games[gameId]
	if not spec or type(spec.setKey) ~= "function" then return false end
	if key ~= false and key ~= nil and not KB.IsKeyAllowed(key, spec.allowGamepad) then
		return false
	end
	local ok, conflictAction = spec.setKey(actionId, key)
	if ok ~= false and frame and frame:IsShown() and activeGameId == gameId then
		KB.Refresh()
	end
	return ok ~= false, conflictAction
end

function KB.ClearKey(gameId, actionId)
	return KB.SetKey(gameId, actionId, false)
end

function KB.Reset(gameId)
	local spec = games[gameId]
	if not spec or type(spec.reset) ~= "function" then return false end
	spec.reset()
	capturingAction = nil
	if frame and frame:IsShown() and activeGameId == gameId then
		statusMessage = string.format(L["Reset %s keybinds to defaults."], spec.name or gameId)
		KB.Refresh()
	end
	return true
end

------------------------------------------------------------------------ themed / standalone widget helpers

local function usePolestarUI()
	return Polestar and Polestar.Theme and Polestar.Widgets
		and type(Polestar.Theme.Skin) == "function"
		and type(Polestar.Widgets.Button) == "function"
		and type(Polestar.Widgets.Text) == "function"
end

local function makeText(parent, role, color, fallbackFont)
	if usePolestarUI() then
		local t = Polestar.Widgets.Text(parent, role or "body", color or "text")
		t:SetJustifyH("LEFT")
		return t
	end
	local t = parent:CreateFontString(nil, "OVERLAY", fallbackFont or "GameFontNormal")
	t:SetJustifyH("LEFT")
	return t
end

local function setBtnText(btn, text)
	if btn._psButton and Polestar and Polestar.Widgets and Polestar.Widgets.SetButtonText then
		Polestar.Widgets.SetButtonText(btn, text)
	else
		btn:SetText(text or "")
	end
end

local function makeButton(parent, text, onClick, opts)
	opts = opts or {}
	if usePolestarUI() then
		local b = Polestar.Widgets.Button(parent, text, onClick, opts)
		b._psButton = true
		return b
	end
	local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
	b:SetSize(opts.width or 96, opts.height or 22)
	b:SetText(text or "")
	if onClick then b:SetScript("OnClick", onClick) end
	return b
end

local function paintButtonHighlight(btn, active)
	if btn._psButton then
		btn.psPrimary = active and true or false
		if Polestar and Polestar.Theme and Polestar.Theme.Repaint then
			pcall(Polestar.Theme.Repaint, btn)
		end
	elseif btn.LockHighlight and btn.UnlockHighlight then
		if active then btn:LockHighlight() else btn:UnlockHighlight() end
	end
end

------------------------------------------------------------------------ capture & pause lifecycle

local function resumePausedGame()
	if not pausedGameId then return end
	local id = pausedGameId
	pausedGameId = nil
	local spec = games[id]
	if spec and type(spec.onClose) == "function" then
		pcall(spec.onClose)
	end
end

local function pauseGameForRebind(gameId)
	if pausedGameId == gameId then return end
	resumePausedGame()
	local spec = games[gameId]
	if spec and type(spec.onOpen) == "function" then
		pausedGameId = gameId
		pcall(spec.onOpen)
	end
end

function KB.Capturing()
	return capturingAction
end

function KB.CancelCapture()
	if not capturingAction then return end
	capturingAction = nil
	statusMessage = L["Click an action to rebind. Right-click to clear."]
	if frame and frame:IsShown() then KB.Refresh() end
end

function KB.BeginCapture(actionId)
	local spec = games[activeGameId]
	if not spec then return end
	if capturingAction == actionId then
		KB.CancelCapture()
		return
	end
	capturingAction = actionId
	local label = findActionLabel(spec, actionId)
	statusMessage = string.format(L["Press a key for %s... (Esc to cancel, Right-click to clear)"], label)
	if frame and frame:IsShown() then KB.Refresh() end
end

local function handleCapturedInput(key)
	if not frame or not frame:IsShown() then return end
	if not capturingAction then
		if key == "ESCAPE" then KB.Close() end
		return
	end
	if key == "ESCAPE" then
		KB.CancelCapture()
		return
	end
	local spec = games[activeGameId]
	if not spec then
		KB.CancelCapture()
		return
	end
	if not KB.IsKeyAllowed(key, spec.allowGamepad) then
		statusMessage = L["That key cannot be bound here. Press another key or Esc to cancel."]
		KB.Refresh()
		return
	end
	local actionId = capturingAction
	capturingAction = nil
	local ok, conflictId = KB.SetKey(activeGameId, actionId, key)
	if ok then
		local label = findActionLabel(spec, actionId)
		local keyText = KB.FormatKey(key)
		if conflictId then
			local conflictLabel = findActionLabel(spec, conflictId)
			statusMessage = string.format(L["Bound %s to %s (cleared %s)."], label, keyText, conflictLabel)
		else
			statusMessage = string.format(L["Bound %s to %s."], label, keyText)
		end
	else
		statusMessage = L["Could not bind that key."]
	end
	KB.Refresh()
end

------------------------------------------------------------------------ panel UI

local PANEL_W, PANEL_H = 440, 476
local ROW_H = 26

local function createPanel()
	local ps = usePolestarUI()
	local parent = (Polestar and Polestar.UIParent) or UIParent
	local f = CreateFrame("Frame", "PolestarArcadeKeybindsFrame", parent, ps and nil or "BackdropTemplate")
	f:SetSize(PANEL_W, PANEL_H)
	f:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
	f:SetFrameStrata("FULLSCREEN_DIALOG")
	f:SetToplevel(true)
	f:SetClampedToScreen(true)
	f:SetMovable(true)
	f:EnableMouse(true)
	f:EnableKeyboard(true)
	if f.EnableGamePadButton then f:EnableGamePadButton(true) end
	f:Hide()

	if ps then
		f.psBgAlpha = 1
		Polestar.Theme.Skin(f, "window")
	else
		if f.SetBackdrop then
			f:SetBackdrop({ bgFile = "Interface/Buttons/WHITE8X8", edgeFile = "Interface/Tooltips/UI-Tooltip-Border", edgeSize = 14 })
			f:SetBackdropColor(0.06, 0.06, 0.08, 0.97)
		else
			local bg = f:CreateTexture(nil, "BACKGROUND")
			bg:SetAllPoints(f)
			bg:SetColorTexture(0.06, 0.06, 0.08, 0.97)
		end
	end

	-- Draggable title bar
	local header = CreateFrame("Frame", nil, f)
	header:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
	header:SetPoint("TOPRIGHT", f, "TOPRIGHT", -34, 0)
	header:SetHeight(34)
	header:EnableMouse(true)
	header:RegisterForDrag("LeftButton")
	header:SetScript("OnDragStart", function() f:StartMoving() end)
	header:SetScript("OnDragStop", function() f:StopMovingOrSizing() end)

	local title = makeText(f, "title", "title", "GameFontNormalLarge")
	title:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -12)
	title:SetText(L["Arcade Keybinds"])
	f.Title = title

	local closeBtn
	if ps and Polestar.Widgets.IconButton then
		closeBtn = Polestar.Widgets.IconButton(f, "close", 22, L["Close"], function() KB.Close() end)
		closeBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -10, -8)
	else
		closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
		closeBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -2, -2)
		closeBtn:SetScript("OnClick", function() KB.Close() end)
	end
	f.CloseButton = closeBtn

	-- Game switcher tabs
	local tabBar = CreateFrame("Frame", nil, f)
	tabBar:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -40)
	tabBar:SetPoint("TOPRIGHT", f, "TOPRIGHT", -14, -40)
	tabBar:SetHeight(26)
	f.TabBar = tabBar
	f.Tabs = {}

	-- Optional preset / note sub-bar
	local subBar = CreateFrame("Frame", nil, f)
	subBar:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -72)
	subBar:SetPoint("TOPRIGHT", f, "TOPRIGHT", -14, -72)
	subBar:SetHeight(28)
	f.SubBar = subBar

	local presetLabel = makeText(subBar, "note", "textDim", "GameFontHighlightSmall")
	presetLabel:SetPoint("LEFT", subBar, "LEFT", 2, 0)
	presetLabel:SetText(L["Preset:"])
	subBar.PresetLabel = presetLabel
	subBar.PresetButtons = {}

	local noteText = makeText(subBar, "note", "textDim", "GameFontHighlightSmall")
	noteText:SetPoint("TOPLEFT", subBar, "TOPLEFT", 2, -2)
	noteText:SetPoint("BOTTOMRIGHT", subBar, "BOTTOMRIGHT", -2, 0)
	noteText:SetWordWrap(true)
	subBar.NoteText = noteText

	-- Scrollable action list
	local listHost = CreateFrame("Frame", nil, f)
	listHost:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -106)
	listHost:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -14, 68)
	f.ListHost = listHost

	local scroll, content
	if ps and Polestar.Widgets.Scroll then
		scroll = Polestar.Widgets.Scroll(listHost)
		scroll:SetAllPoints(listHost)
		content = scroll.Child
		content:SetWidth(PANEL_W - 44)
	else
		scroll = CreateFrame("ScrollFrame", nil, listHost)
		scroll:SetAllPoints(listHost)
		content = CreateFrame("Frame", nil, scroll)
		content:SetSize(PANEL_W - 36, 1)
		scroll:SetScrollChild(content)
		scroll:EnableMouseWheel(true)
		scroll:SetScript("OnMouseWheel", function(self, delta)
			local cur = self:GetVerticalScroll() or 0
			local maxS = (self.GetVerticalScrollRange and self:GetVerticalScrollRange()) or 0
			local nxt = math.max(0, math.min(maxS, cur - delta * 26))
			self:SetVerticalScroll(nxt)
		end)
	end
	f.Scroll = scroll
	f.Content = content
	f.Rows = {}
	f.Headers = {}

	-- Status / capture hint line
	local status = makeText(f, "note", "textDim", "GameFontHighlightSmall")
	status:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 16, 44)
	status:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -16, 44)
	status:SetWordWrap(false)
	f.Status = status

	-- Footer buttons
	local resetBtn = makeButton(f, L["Reset to defaults"], function()
		if activeGameId then KB.Reset(activeGameId) end
	end, { width = 148, height = 24 })
	resetBtn:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 14, 12)
	f.ResetButton = resetBtn

	local doneBtn = makeButton(f, L["Done"], function()
		KB.Close()
	end, { primary = true, width = 90, height = 24 })
	doneBtn:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -14, 12)
	f.DoneButton = doneBtn

	-- Keyboard & gamepad input capture
	f:SetScript("OnKeyDown", function(_, key)
		handleCapturedInput(key)
	end)
	f:SetScript("OnGamePadButtonDown", function(_, key)
		local spec = games[activeGameId]
		if capturingAction and spec and spec.allowGamepad then
			handleCapturedInput(key)
		end
	end)
	f:SetScript("OnHide", function()
		capturingAction = nil
		resumePausedGame()
	end)

	-- Close immediately on entering combat so keyboard control always returns to the player.
	f:RegisterEvent("PLAYER_REGEN_DISABLED")
	f:SetScript("OnEvent", function(_, event)
		if event == "PLAYER_REGEN_DISABLED" and f:IsShown() then
			KB.Close()
		end
	end)

	frame = f
	return f
end

local function ensureHeaderWidget(index)
	local h = frame.Headers[index]
	if h then return h end
	h = makeText(frame.Content, "heading", "accent", "GameFontNormalSmall")
	frame.Headers[index] = h
	return h
end

local function ensureRowWidget(index)
	local r = frame.Rows[index]
	if r then return r end
	r = CreateFrame("Frame", nil, frame.Content)
	r:SetHeight(ROW_H)
	r.Label = makeText(r, "body", "text", "GameFontHighlight")
	r.Label:SetPoint("LEFT", r, "LEFT", 6, 0)
	r.Label:SetWordWrap(false)

	local btn = makeButton(r, "", function(self, mouseButton)
		if not r.actionId then return end
		if mouseButton == "RightButton" then
			capturingAction = nil
			local spec = games[activeGameId]
			KB.ClearKey(activeGameId, r.actionId)
			statusMessage = string.format(L["Cleared %s."], findActionLabel(spec, r.actionId))
			KB.Refresh()
		else
			KB.BeginCapture(r.actionId)
		end
	end, { width = 136, height = 22 })
	btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	btn:SetPoint("RIGHT", r, "RIGHT", -4, 0)
	r.Label:SetPoint("RIGHT", btn, "LEFT", -10, 0)
	r.Button = btn
	frame.Rows[index] = r
	return r
end

local function rebuildTabs()
	local list = orderedGames()
	local x = 0
	for i, spec in ipairs(list) do
		local tab = frame.Tabs[i]
		if not tab then
			tab = makeButton(frame.TabBar, spec.name or spec.id, function(self)
				if self.gameId and self.gameId ~= activeGameId then
					capturingAction = nil
					activeGameId = self.gameId
					statusMessage = L["Click an action to rebind. Right-click to clear."]
					pauseGameForRebind(activeGameId)
					if frame.Scroll and frame.Scroll.SetVerticalScroll then
						frame.Scroll:SetVerticalScroll(0)
					end
					KB.Refresh()
				end
			end, { width = 130, height = 24 })
			frame.Tabs[i] = tab
		end
		tab.gameId = spec.id
		setBtnText(tab, spec.name or spec.id)
		tab:ClearAllPoints()
		tab:SetPoint("LEFT", frame.TabBar, "LEFT", x, 0)
		paintButtonHighlight(tab, spec.id == activeGameId)
		tab:Show()
		x = x + 136
	end
	for i = #list + 1, #frame.Tabs do
		frame.Tabs[i]:Hide()
	end
end

local function refreshSubBar(spec)
	local sub = frame.SubBar
	local hasPresets = spec and spec.presets and #spec.presets > 0
	local hasNote = spec and type(spec.note) == "string" and spec.note ~= ""

	if hasPresets then
		sub.PresetLabel:Show()
		sub.NoteText:Hide()
		local x = 56
		for i, preset in ipairs(spec.presets) do
			local btn = sub.PresetButtons[i]
			if not btn then
				btn = makeButton(sub, preset.label, function(self)
					if self.presetId and spec.setPreset then
						capturingAction = nil
						spec.setPreset(self.presetId)
						statusMessage = string.format(L["Preset set to %s."], self.presetLabel or self.presetId)
						KB.Refresh()
					end
				end, { width = 92, height = 22 })
				sub.PresetButtons[i] = btn
			end
			btn.presetId = preset.id
			btn.presetLabel = preset.label
			setBtnText(btn, preset.label)
			btn:ClearAllPoints()
			btn:SetPoint("LEFT", sub, "LEFT", x, 0)
			local isActive = spec.getPreset and spec.getPreset() == preset.id
			paintButtonHighlight(btn, isActive)
			btn:Show()
			x = x + 98
		end
		for i = #spec.presets + 1, #sub.PresetButtons do
			sub.PresetButtons[i]:Hide()
		end
		sub:Show()
	elseif hasNote then
		sub.PresetLabel:Hide()
		for _, btn in ipairs(sub.PresetButtons) do btn:Hide() end
		sub.NoteText:SetText(spec.note)
		sub.NoteText:Show()
		sub:Show()
	else
		sub.PresetLabel:Hide()
		sub.NoteText:Hide()
		for _, btn in ipairs(sub.PresetButtons) do btn:Hide() end
		sub:Hide()
	end

	-- Position scroll list directly below subBar (or tabBar if hidden)
	frame.ListHost:ClearAllPoints()
	local topOffset = (hasPresets or hasNote) and -106 or -74
	frame.ListHost:SetPoint("TOPLEFT", frame, "TOPLEFT", 14, topOffset)
	frame.ListHost:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -14, 68)
end

function KB.Refresh()
	if not frame then return end
	local spec = games[activeGameId]
	if not spec then
		local list = orderedGames()
		if list[1] then
			activeGameId = list[1].id
			spec = list[1]
		else
			return
		end
	end

	rebuildTabs()
	refreshSubBar(spec)

	local contentW = PANEL_W - 44
	frame.Content:SetWidth(contentW)

	local y = 2
	local headerIdx, rowIdx = 0, 0
	local lastGroup = nil

	for _, act in ipairs(spec.actions or {}) do
		if act.group and act.group ~= lastGroup then
			lastGroup = act.group
			if y > 2 then y = y + 6 end
			headerIdx = headerIdx + 1
			local h = ensureHeaderWidget(headerIdx)
			h:ClearAllPoints()
			h:SetPoint("TOPLEFT", frame.Content, "TOPLEFT", 6, -y)
			h:SetText(act.group)
			h:Show()
			y = y + 18
		end
		rowIdx = rowIdx + 1
		local r = ensureRowWidget(rowIdx)
		r.actionId = act.id
		r:ClearAllPoints()
		r:SetPoint("TOPLEFT", frame.Content, "TOPLEFT", 0, -y)
		r:SetPoint("RIGHT", frame.Content, "RIGHT", 0, 0)
		r.Label:SetText(act.label or act.id)

		local isCap = (capturingAction == act.id)
		local btnText
		if isCap then
			btnText = L["Press a key..."]
		elseif type(spec.getDisplayKeys) == "function" then
			btnText = spec.getDisplayKeys(act.id)
		elseif type(spec.getKey) == "function" then
			btnText = KB.FormatKey(spec.getKey(act.id))
		else
			btnText = L["Unbound"]
		end
		setBtnText(r.Button, btnText)
		paintButtonHighlight(r.Button, isCap)
		r:Show()
		y = y + ROW_H + 2
	end

	for i = headerIdx + 1, #frame.Headers do frame.Headers[i]:Hide() end
	for i = rowIdx + 1, #frame.Rows do frame.Rows[i]:Hide() end

	local totalH = math.max(1, y + 6)
	if usePolestarUI() and Polestar.Widgets.SetScrollContent then
		Polestar.Widgets.SetScrollContent(frame.Scroll, totalH)
	else
		frame.Content:SetHeight(totalH)
	end

	frame.Status:SetText(statusMessage or L["Click an action to rebind. Right-click to clear."])
	if usePolestarUI() and Polestar.Theme.Repaint then
		pcall(Polestar.Theme.Repaint, frame)
	end
end

function KB.Open(gameId, anchorFrame)
	if InCombatLockdown and InCombatLockdown() then return false end
	if not frame then createPanel() end
	capturingAction = nil
	if gameId and games[gameId] then
		activeGameId = gameId
	elseif not (activeGameId and games[activeGameId]) then
		local list = orderedGames()
		activeGameId = list[1] and list[1].id or nil
	end
	if not activeGameId then return false end
	statusMessage = L["Click an action to rebind. Right-click to clear."]
	pauseGameForRebind(activeGameId)
	if frame.Scroll and frame.Scroll.SetVerticalScroll then
		frame.Scroll:SetVerticalScroll(0)
	end
	frame:ClearAllPoints()
	if anchorFrame and anchorFrame.IsShown and anchorFrame:IsShown() then
		frame:SetPoint("CENTER", anchorFrame, "CENTER", 0, 0)
	else
		frame:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
	end
	KB.Refresh()
	frame:Show()
	return true
end

function KB.Close()
	capturingAction = nil
	if frame and frame:IsShown() then
		frame:Hide()
	else
		resumePausedGame()
	end
end

function KB.IsOpen(gameId)
	if not (frame and frame:IsShown()) then return false end
	if gameId then return activeGameId == gameId end
	return true
end

function KB.ActiveGame()
	return activeGameId
end

-- Called when a game window closes (e.g. aggro, landing, close button) so the keybinds panel closes too.
function KB.OnOwnerHidden(gameId)
	if not (frame and frame:IsShown()) then return end
	if activeGameId == gameId or pausedGameId == gameId then
		-- Do not unpause a game whose window just closed.
		if pausedGameId == gameId then pausedGameId = nil end
		capturingAction = nil
		frame:Hide()
	end
end
