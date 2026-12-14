-- Keybinds tests for Polestar Arcade (Freedoom Arcade, Tetris, Sky Jewels, Bindings.xml).
-- Runs under lua5.1 or luajit from the repository root:
--   lua5.1 tools/test_keybinds.lua
--   luajit tools/test_keybinds.lua

-- Pure-Lua bit shim for stock lua5.1 (WoW and LuaJIT provide global `bit`).
if not bit and not bit32 then
	bit = {}
	function bit.band(a, b)
		local r, m = 0, 1
		a, b = math.floor(a) % 4294967296, math.floor(b) % 4294967296
		while a > 0 and b > 0 do
			if a % 2 == 1 and b % 2 == 1 then r = r + m end
			a, b, m = math.floor(a / 2), math.floor(b / 2), m * 2
		end
		return r
	end
	function bit.bor(a, b)
		local r, m = 0, 1
		a, b = math.floor(a) % 4294967296, math.floor(b) % 4294967296
		while a > 0 or b > 0 do
			if a % 2 == 1 or b % 2 == 1 then r = r + m end
			a, b, m = math.floor(a / 2), math.floor(b / 2), m * 2
		end
		return r
	end
	function bit.bxor(a, b)
		local r, m = 0, 1
		a, b = math.floor(a) % 4294967296, math.floor(b) % 4294967296
		while a > 0 or b > 0 do
			if (a % 2) ~= (b % 2) then r = r + m end
			a, b, m = math.floor(a / 2), math.floor(b / 2), m * 2
		end
		return r
	end
	function bit.bnot(a)
		return 4294967295 - (math.floor(a) % 4294967296)
	end
end

local fails = 0
local checks = 0
local function check(cond, msg)
	checks = checks + 1
	if cond then
		print("PASS " .. msg)
	else
		fails = fails + 1
		print("FAIL " .. msg)
	end
end

-- Minimal WoW + Polestar mock environment.
local allFrames = {}
local registeredEvents = {}
local now = 0
local inCombat = false

local Region = {}
Region.__index = Region
function Region:SetPoint(...) self._points = self._points or {}; self._points[#self._points + 1] = { ... } end
function Region:ClearAllPoints() self._points = {} end
function Region:SetAllPoints() self._allPoints = true end
function Region:SetSize(w, h) self.w, self.h = w, h end
function Region:SetWidth(w) self.w = w end
function Region:SetHeight(h) self.h = h end
function Region:GetWidth() return self.w or 0 end
function Region:GetHeight() return self.h or 0 end
function Region:Show()
	local was = self.visible
	self.visible = true
	if not was and self.scripts and self.scripts.OnShow then self.scripts.OnShow(self) end
end
function Region:Hide()
	local was = self.visible
	self.visible = false
	if was and self.scripts and self.scripts.OnHide then self.scripts.OnHide(self) end
end
function Region:SetShown(v) if v then self:Show() else self:Hide() end end
function Region:IsShown() return self.visible and true or false end
function Region:SetAlpha(a) self.alpha = a end
function Region:GetAlpha() return self.alpha or 1 end
function Region:SetText(t) self._text = t end
function Region:GetText() return self._text or "" end
function Region:SetTextColor(...) self._textColor = { ... } end
function Region:SetJustifyH() end
function Region:SetWordWrap() end
function Region:SetFontObject() end
function Region:GetStringWidth() return #(self._text or "") * 7 end

local Texture = setmetatable({}, { __index = Region })
Texture.__index = Texture
function Texture:SetTexture(p) self.path = p end
function Texture:SetColorTexture(r, g, b, a) self.color = { r, g, b, a or 1 } end
function Texture:SetTexCoord() end
function Texture:SetVertexColor() end
function Texture:SetSnapToPixelGrid() end
function Texture:SetTexelSnappingBias() end
function Texture:SetDrawLayer() end
function Texture:SetBlendMode() end

local Frame = setmetatable({}, { __index = Region })
Frame.__index = Frame
function Frame:CreateTexture()
	return setmetatable({ visible = true }, Texture)
end
function Frame:CreateLine()
	return setmetatable({ visible = true }, { __index = function() return function() end end })
end
function Frame:CreateFontString()
	return setmetatable({ visible = true, _text = "" }, Region)
end
function Frame:SetFrameLevel(l) self.level = l end
function Frame:GetFrameLevel() return self.level or 0 end
function Frame:SetFrameStrata(s) self.strata = s end
function Frame:GetFrameStrata() return self.strata or "DIALOG" end
function Frame:SetToplevel() end
function Frame:SetMovable() end
function Frame:SetClampedToScreen() end
function Frame:SetClipsChildren() end
function Frame:EnableMouse(v) self.mouseEnabled = v and true or false end
function Frame:EnableMouseWheel(v) self.wheelEnabled = v and true or false end
function Frame:EnableKeyboard(v) self.keyboardEnabled = v and true or false end
function Frame:EnableGamePadButton(v) self.gamepadEnabled = v and true or false end
function Frame:SetPropagateKeyboardInput(v) self.propagateKeyboard = v and true or false end
function Frame:RegisterForClicks(...) self.clicks = { ... } end
function Frame:RegisterForDrag() end
function Frame:StartMoving() end
function Frame:StopMovingOrSizing() end
function Frame:SetBackdrop() end
function Frame:SetBackdropColor() end
function Frame:SetBackdropBorderColor() end
function Frame:SetScrollChild(c) self.scrollChild = c end
function Frame:SetVerticalScroll(v) self._scroll = v end
function Frame:GetVerticalScroll() return self._scroll or 0 end
function Frame:GetVerticalScrollRange() return 200 end
function Frame:UpdateScrollChildRect() end
function Frame:SetHighlightTexture() end
function Frame:LockHighlight() end
function Frame:UnlockHighlight() end
function Frame:IsEnabled() return self._enabled ~= false end
function Frame:SetEnabled(v) self._enabled = v and true or false end
function Frame:Disable() self._enabled = false end
function Frame:Enable() self._enabled = true end
function Frame:IsMouseOver() return false end
function Frame:GetCenter() return 960, 540 end
function Frame:GetEffectiveScale() return 1 end
function Frame:SetScript(ev, fn) self.scripts[ev] = fn end
function Frame:GetScript(ev) return self.scripts[ev] end
function Frame:HookScript(ev, fn)
	local prev = self.scripts[ev]
	self.scripts[ev] = function(...)
		if prev then prev(...) end
		return fn(...)
	end
end
function Frame:RegisterEvent(ev)
	self.events[ev] = true
	registeredEvents[ev] = registeredEvents[ev] or {}
	registeredEvents[ev][self] = true
end
function Frame:UnregisterEvent(ev)
	self.events[ev] = nil
	if registeredEvents[ev] then registeredEvents[ev][self] = nil end
end

local function fireEvent(ev, ...)
	if registeredEvents[ev] then
		local list = {}
		for f in pairs(registeredEvents[ev]) do list[#list + 1] = f end
		for _, f in ipairs(list) do
			if f.scripts.OnEvent then f.scripts.OnEvent(f, ev, ...) end
		end
	end
	if Polestar and Polestar._events and Polestar._events[ev] then
		for _, fn in ipairs(Polestar._events[ev]) do fn(...) end
	end
end

function CreateFrame(kind, name, parent, template)
	local f = setmetatable({
		kind = kind,
		name = name,
		parent = parent,
		template = template,
		visible = true,
		scripts = {},
		events = {},
		level = parent and (parent.level or 0) + 1 or 0,
	}, Frame)
	allFrames[#allFrames + 1] = f
	if name then _G[name] = f end
	return f
end

UIParent = CreateFrame("Frame", "UIParent")
UIParent.w, UIParent.h = 1920, 1080
Minimap = CreateFrame("Frame", "Minimap")
Minimap.w, Minimap.h = 140, 140
GameTooltip = setmetatable({}, { __index = function() return function() end end })
UISpecialFrames = {}
SlashCmdList = {}
DEFAULT_CHAT_FRAME = { AddMessage = function() end }
function GetTime() return now end
function PlaySoundFile() return true, 1 end
function StopSound() end
function IsShiftKeyDown() return false end
function GetCursorPosition() return 0, 0 end
function InCombatLockdown() return inCombat end
function GetBindingKey() return nil end

-- Minimal Polestar stub (standalone-like with L, Arcade, CharState, Widgets/Theme absent to also test fallback).
local charState = {}
local arcadeGames = {}
Polestar = {
	UIParent = UIParent,
	L = setmetatable({}, { __index = function(_, k) return k end }),
	_events = {},
	Print = function() end,
	PlaySoundFile = function() return true, 1 end,
	CloseOnEscape = function(name) UISpecialFrames[#UISpecialFrames + 1] = name end,
	DragWindow = function() end,
	CharState = function() return charState end,
	Compat = { InCombat = function() return inCombat end },
	RegisterEvent = function(ev, fn)
		Polestar._events[ev] = Polestar._events[ev] or {}
		table.insert(Polestar._events[ev], fn)
	end,
	UnregisterEvent = function(ev, fn)
		local list = Polestar._events[ev]
		if not list then return end
		for i = #list, 1, -1 do
			if list[i] == fn then table.remove(list, i) end
		end
	end,
	Arcade = {
		Register = function(id, api) arcadeGames[id] = api end,
		IsOpen = function(id) return arcadeGames[id] and arcadeGames[id].IsOpen() or false end,
		Open = function(id) return arcadeGames[id] and arcadeGames[id].Open() or false end,
		PutAway = function()
			for _, api in pairs(arcadeGames) do
				if api.IsOpen and api.IsOpen() then api.Close(true); return true end
			end
			return false
		end,
	},
	Theme = {
		Skin = function() end,
		Color = function() return 1, 0.8, 0.2, 1 end,
		Repaint = function() end,
	},
	Widgets = {
		Text = function(p) return p:CreateFontString() end,
		Tex = function(p) return p:CreateTexture() end,
		Fill = function(p) return p:CreateTexture() end,
		Color = function() end,
		Painter = function() end,
		IconButton = function(p, _, size, _, onClick)
			local b = CreateFrame("Button", nil, p)
			b:SetSize(size or 24, size or 24)
			b:SetScript("OnClick", onClick)
			return b
		end,
		SetIconState = function() end,
		Button = function(p, text, onClick, opts)
			local b = CreateFrame("Button", nil, p)
			b.Label = b:CreateFontString()
			b.Label:SetText(text or "")
			b:SetText(text or "")
			b:SetHeight((opts and opts.height) or 24)
			b:SetWidth((opts and opts.width) or 80)
			if onClick then b:SetScript("OnClick", onClick) end
			return b
		end,
		SetButtonText = function(b, text)
			if b.Label then b.Label:SetText(text or "") end
			b:SetText(text or "")
		end,
		Scroll = function(p)
			local sf = CreateFrame("ScrollFrame", nil, p)
			local child = CreateFrame("Frame", nil, sf)
			sf:SetScrollChild(child)
			sf.Child = child
			return sf
		end,
		SetScrollContent = function(sf, h)
			if sf.Child then sf.Child:SetHeight(h) end
		end,
	},
}

-- Load Polestar_Arcade via Polestar_Arcade.toc with addon name "Polestar_Arcade" and shared addon table.
local addonTable = {}
local function loadAddonFromTOC(tocPath)
	for line in io.lines(tocPath) do
		line = line:gsub("\r", "")
		if line ~= "" and not line:match("^#") and line:match("%.lua$") then
			local path = line:gsub("\\", "/")
			local chunk, err = loadfile(path)
			assert(chunk, "failed to load " .. path .. ": " .. tostring(err))
			chunk("Polestar_Arcade", addonTable)
		end
	end
end

-- Seed pre-existing SavedVariables to test load + persistence.
Polestar_ArcadeDB = { width = 640, detail = "high", alwaysRun = true, mouseSens = 1, sound = false, showFPS = false, aggroPause = true, keys = "qwerty" }
Polestar_TetrisDB = { high = 0 }

loadAddonFromTOC("Polestar_Arcade.toc")
fireEvent("ADDON_LOADED", "Polestar_Arcade")

------------------------------------------------------------------------ 1. Keybinds module presence
local KB = PolestarArcadeKeybinds
check(type(KB) == "table", "PolestarArcadeKeybinds module is loaded")
if type(KB) ~= "table" then
	print(fails .. " failures")
	os.exit(1)
end

------------------------------------------------------------------------ 2. Freedoom Arcade keybinds
local D = FreedoomArcade
local G, UI = D.G, D.UI
UI.Open()
local dFrame = UI.Window()
G.InitNew(2, 1, 1)
G.paused = false

-- Default QWERTY: W moves forward, LCTRL fires, P pauses, 2 selects pistol
UI._OnKeyDown(dFrame, "W")
check(G.input.forward == true, "Freedoom default W sets forward=true")
UI._OnKeyUp(dFrame, "W")
check(G.input.forward == false, "Freedoom default W release sets forward=false")

-- Rebind forward -> I
KB.SetKey("freedoom", "forward", "I")
check(Polestar_ArcadeDB.keybinds and Polestar_ArcadeDB.keybinds.forward == "I", "Freedoom custom forward saved in Polestar_ArcadeDB.keybinds")
UI._OnKeyDown(dFrame, "W")
check(G.input.forward == false, "Freedoom old default W no longer moves forward after rebind")
UI._OnKeyUp(dFrame, "W")
UI._OnKeyDown(dFrame, "I")
check(G.input.forward == true, "Freedoom custom I sets forward=true")
UI._OnKeyUp(dFrame, "I")
check(G.input.forward == false, "Freedoom custom I release sets forward=false")

-- Rebind fire -> SPACE (conflicts with default use=F/SPACE; fire takes SPACE, use keeps F)
KB.SetKey("freedoom", "fire", "SPACE")
UI._OnKeyDown(dFrame, "SPACE")
check(G.input.fire == true and G.input.use == false, "Freedoom custom fire=SPACE fires and does not trigger use")
UI._OnKeyUp(dFrame, "SPACE")
check(G.input.fire == false, "Freedoom custom fire=SPACE releases cleanly")
UI._OnKeyDown(dFrame, "F")
check(G.input.use == true, "Freedoom use still works on remaining default F")
UI._OnKeyUp(dFrame, "F")

-- Conflict deduplication: bind use -> SPACE steals SPACE from fire, leaving fire unbound
KB.SetKey("freedoom", "use", "SPACE")
check(Polestar_ArcadeDB.keybinds.use == "SPACE", "Freedoom use bound to SPACE")
check(Polestar_ArcadeDB.keybinds.fire == false, "Freedoom fire cleared on conflict with SPACE")
UI._OnKeyDown(dFrame, "SPACE")
check(G.input.use == true and G.input.fire == false, "Freedoom SPACE now triggers use, not fire")
UI._OnKeyUp(dFrame, "SPACE")

-- Rebind discrete commands (automap, pause, weapon3)
KB.SetKey("freedoom", "automap", "G")
D.AM.active = false
UI._OnKeyDown(dFrame, "G"); UI._OnKeyUp(dFrame, "G")
check(D.AM.active == true, "Freedoom custom automap=G toggles automap on")
UI._OnKeyDown(dFrame, "G"); UI._OnKeyUp(dFrame, "G")
check(D.AM.active == false, "Freedoom custom automap=G toggles automap off")

KB.SetKey("freedoom", "pause", "F1")
G.paused = false
UI._OnKeyDown(dFrame, "F1"); UI._OnKeyUp(dFrame, "F1")
check(G.paused == true, "Freedoom custom pause=F1 pauses game")
UI._OnKeyDown(dFrame, "F1"); UI._OnKeyUp(dFrame, "F1")
check(G.paused == false, "Freedoom custom pause=F1 resumes game")

KB.SetKey("freedoom", "weapon3", "V")
G.input.weapon = nil
UI._OnKeyDown(dFrame, "V"); UI._OnKeyUp(dFrame, "V")
check(G.input.weapon == 2, "Freedoom custom weapon3=V selects weapon slot 2 (shotgun)")

-- Persistence across DB reload simulation
local savedFreedoomKB = {}
for k, v in pairs(Polestar_ArcadeDB.keybinds) do savedFreedoomKB[k] = v end
Polestar_ArcadeDB.keybinds = savedFreedoomKB
UI._SetDB(Polestar_ArcadeDB)
UI.ApplyKeys()
UI._OnKeyDown(dFrame, "I")
check(G.input.forward == true, "Freedoom custom keybinds persist after reload/ApplyKeys")
UI._OnKeyUp(dFrame, "I")

-- Reset to defaults
KB.Reset("freedoom")
check(Polestar_ArcadeDB.keybinds == nil or next(Polestar_ArcadeDB.keybinds) == nil, "Freedoom Reset clears custom overrides")
UI._OnKeyDown(dFrame, "I")
check(G.input.forward == false, "Freedoom I no longer moves forward after Reset")
UI._OnKeyUp(dFrame, "I")
UI._OnKeyDown(dFrame, "W")
check(G.input.forward == true, "Freedoom W moves forward again after Reset")
UI._OnKeyUp(dFrame, "W")

-- Preset layering: AZERTY preset + custom override + reset
Polestar_ArcadeDB.keys = "azerty"
UI.ApplyKeys()
UI._OnKeyDown(dFrame, "Z")
check(G.input.forward == true, "Freedoom AZERTY preset Z sets forward=true")
UI._OnKeyUp(dFrame, "Z")
KB.SetKey("freedoom", "forward", "I")
UI._OnKeyDown(dFrame, "Z")
check(G.input.forward == false, "Freedoom AZERTY Z suppressed when forward overridden to I")
UI._OnKeyUp(dFrame, "Z")
UI._OnKeyDown(dFrame, "Q")
check(G.input.strafeleft == true, "Freedoom AZERTY non-overridden Q still strafes left")
UI._OnKeyUp(dFrame, "Q")
KB.Reset("freedoom")
UI._OnKeyDown(dFrame, "Z")
check(G.input.forward == true, "Freedoom Reset restores active AZERTY preset default Z")
UI._OnKeyUp(dFrame, "Z")
Polestar_ArcadeDB.keys = "qwerty"
UI.ApplyKeys()

-- Modifier keys (LCTRL/LSHIFT) are allowed in key capture
KB.SetKey("freedoom", "use", "LSHIFT")
UI._OnKeyDown(dFrame, "LSHIFT")
check(G.input.use == true, "Freedoom modifier key LSHIFT can be bound to use")
UI._OnKeyUp(dFrame, "LSHIFT")
KB.Reset("freedoom")

-- Dressed Polestar window layout updates bar & note without errors
local fakeClose = CreateFrame("Button", nil, dFrame.bar)
local fakeNote = dFrame.bar:CreateFontString()
dFrame.psDressed = true
Polestar.Arcade.window = { Close = fakeClose, Note = fakeNote }
UI.LayoutBar()
check(dFrame.psKeysBtn ~= nil and dFrame.psKeysBtn:IsShown(), "Freedoom dressed bar creates Polestar-themed Keys button")
KB.SetKey("freedoom", "pause", "F4")
check(fakeNote:GetText():find("F4: pause", 1, true) ~= nil, "Freedoom dressed bar note reflects custom pause key")
KB.Reset("freedoom")
dFrame.psDressed = nil
Polestar.Arcade.window = nil
UI.LayoutBar()

-- Opening Keybinds panel pauses Freedoom and disables game keyboard; closing restores it
G.paused = false
KB.Open("freedoom", dFrame)
check(G.paused == true, "Opening Keybinds panel pauses Freedoom gameplay")
check(dFrame.keyboardEnabled == false, "Opening Keybinds panel suspends Freedoom keyboard capture")
KB.Close()
check(G.paused == false, "Closing Keybinds panel resumes Freedoom gameplay")
check(dFrame.keyboardEnabled == true, "Closing Keybinds panel restores Freedoom keyboard capture")

-- Closing Freedoom while Keybinds panel is open closes Keybinds panel and keeps Freedoom paused
G.paused = false
KB.Open("freedoom", dFrame)
check(KB.IsOpen("freedoom"), "Keybinds panel open for Freedoom")
UI.Close()
check(not KB.IsOpen(), "Closing Freedoom closes Keybinds panel automatically")
check(G.paused == true, "Closing Freedoom while Keybinds open leaves Freedoom paused")

------------------------------------------------------------------------ 3. Tetris keybinds + dynamic repeat
local T = PolestarTetris
PolestarTetrisAPI.Open()
local tFrame = PolestarTetrisFrame
local tKeyDown = tFrame:GetScript("OnKeyDown")
local tKeyUp = tFrame:GetScript("OnKeyUp")
local tUpdate = tFrame:GetScript("OnUpdate")

-- Rebind Move Left -> A, Move Right -> D, Soft Drop -> S, Rotate CW -> W, Pause -> F2
KB.SetKey("tetris", "moveLeft", "A")
KB.SetKey("tetris", "moveRight", "D")
KB.SetKey("tetris", "softDrop", "S")
KB.SetKey("tetris", "rotateCW", "W")
KB.SetKey("tetris", "pause", "F2")

check(Polestar_TetrisDB.keybinds and Polestar_TetrisDB.keybinds.moveLeft == "A", "Tetris custom keybinds saved in Polestar_TetrisDB.keybinds")

-- Start clean run so piece is at known x=4, y=0
T.New()
local g = T.Run()
local startX = g.piece.x

-- Old LEFT arrow should NOT move left anymore
tKeyDown(tFrame, "LEFT"); tKeyUp(tFrame, "LEFT")
check(g.piece.x == startX, "Tetris old default LEFT does not move piece after rebind to A")

-- New A key moves left AND repeats smoothly when held!
tKeyDown(tFrame, "A")
check(g.piece.x == startX - 1, "Tetris custom A moves piece left immediately")
-- Advance clock past initial repeat delay (0.25s) + one repeat interval (0.07s)
tUpdate(tFrame, 0.26)
check(g.piece.x == startX - 2, "Tetris custom A repeats smoothly while held")
tKeyUp(tFrame, "A")
local afterReleaseX = g.piece.x
tUpdate(tFrame, 0.20)
check(g.piece.x == afterReleaseX, "Tetris custom A stops repeating on KeyUp")

-- Custom Soft Drop (S) repeats while held and awards soft-drop score
local scoreBefore = g.score
tKeyDown(tFrame, "S")
check(g.score == scoreBefore + 1, "Tetris custom S soft-drops immediately")
tUpdate(tFrame, 0.26)
check(g.score >= scoreBefore + 2, "Tetris custom S repeats soft-drop while held")
tKeyUp(tFrame, "S")

-- Custom Pause (F2)
tKeyDown(tFrame, "F2"); tKeyUp(tFrame, "F2")
check(g.paused == true, "Tetris custom pause=F2 pauses run")
tKeyDown(tFrame, "F2"); tKeyUp(tFrame, "F2")
check(g.paused == false, "Tetris custom pause=F2 resumes run")

-- Conflict deduplication in Tetris: binding hold -> A steals A from moveLeft
KB.SetKey("tetris", "hold", "A")
check(Polestar_TetrisDB.keybinds.hold == "A", "Tetris hold bound to A")
check(Polestar_TetrisDB.keybinds.moveLeft == false, "Tetris moveLeft cleared on conflict with A")

-- Tetris persistence across simulated reload (Polestar_TetrisDB reloaded)
Polestar_TetrisDB.keybinds = { moveLeft = "J", moveRight = "L" }
T.OnDBLoaded()
T.New()
g = T.Run()
local jx = g.piece.x
tKeyDown(tFrame, "J")
check(g.piece.x == jx - 1, "Tetris reloaded keybind J moves piece left")
tUpdate(tFrame, 0.26)
check(g.piece.x == jx - 2, "Tetris reloaded keybind J repeats while held")
tKeyUp(tFrame, "J")

-- Opening Keybinds panel pauses Tetris; closing resumes
g.paused = false
KB.Open("tetris", tFrame)
check(g.paused == true, "Opening Keybinds panel pauses Tetris")
KB.Close()
check(g.paused == false, "Closing Keybinds panel resumes Tetris")

-- Reset Tetris to defaults
KB.Reset("tetris")
check(Polestar_TetrisDB.keybinds == nil or next(Polestar_TetrisDB.keybinds) == nil, "Tetris Reset clears custom overrides")
T.New()
g = T.Run()
local rx = g.piece.x
tKeyDown(tFrame, "LEFT")
check(g.piece.x == rx - 1, "Tetris LEFT moves left again after Reset")
tUpdate(tFrame, 0.26)
check(g.piece.x == rx - 2, "Tetris LEFT repeats again after Reset")
tKeyUp(tFrame, "LEFT")
PolestarTetrisAPI.Close(true)

------------------------------------------------------------------------ 4. Sky Jewels keybinds
local sj = arcadeGames.skyjewels
check(sj ~= nil, "Sky Jewels registered with Polestar.Arcade")
sj.Open()
local sjFrame = PolestarSkyJewels
check(sjFrame:IsShown(), "Sky Jewels opened")

KB.SetKey("skyjewels", "mute", "M")
check(Polestar_ArcadeDB.skyJewelsKeybinds and Polestar_ArcadeDB.skyJewelsKeybinds.mute == "M", "Sky Jewels custom shortcut saved in Polestar_ArcadeDB")
local mutedBefore = charState.skyJewelsMuted and true or false
local sjKeyDown = sjFrame:GetScript("OnKeyDown")
check(type(sjKeyDown) == "function", "Sky Jewels has OnKeyDown handler")
if sjKeyDown then
	sjKeyDown(sjFrame, "M")
	check((charState.skyJewelsMuted and true or false) ~= mutedBefore, "Sky Jewels custom mute=M toggles sound")
	-- Unbound key should propagate (not steal WoW movement keys)
	sjFrame.propagateKeyboard = false
	sjKeyDown(sjFrame, "W")
	check(sjFrame.propagateKeyboard == true, "Sky Jewels propagates unbound keys back to WoW")
end
KB.Reset("skyjewels")
check(Polestar_ArcadeDB.skyJewelsKeybinds == nil or next(Polestar_ArcadeDB.skyJewelsKeybinds) == nil, "Sky Jewels Reset clears custom shortcuts")
sj.Close()

------------------------------------------------------------------------ 5. Keybinds UI capture flow & combat auto-close
KB.Open("freedoom")
local kbFrame = PolestarArcadeKeybindsFrame
check(kbFrame and kbFrame:IsShown(), "Keybinds UI panel opens")
KB.BeginCapture("fire")
check(KB.Capturing() == "fire", "Capture mode active for fire")
-- Escape cancels capture without closing the panel
local kbKeyDown = kbFrame:GetScript("OnKeyDown")
kbKeyDown(kbFrame, "ESCAPE")
check(KB.Capturing() == nil and kbFrame:IsShown(), "Escape cancels capture and keeps Keybinds panel open")
-- Capturing a real key binds it
KB.BeginCapture("fire")
kbKeyDown(kbFrame, "K")
check(KB.Capturing() == nil and Polestar_ArcadeDB.keybinds.fire == "K", "Key press during capture binds action")
-- Right-clicking a row button clears that action
local fireRowBtn
for _, row in ipairs(kbFrame.Rows) do
	if row.actionId == "fire" then fireRowBtn = row.Button; break end
end
check(fireRowBtn ~= nil, "Keybinds panel renders a row button for fire")
if fireRowBtn then
	fireRowBtn:GetScript("OnClick")(fireRowBtn, "RightButton")
	check(Polestar_ArcadeDB.keybinds.fire == false, "Right-click on keybind button clears action")
end
-- Entering combat closes Keybinds panel immediately
inCombat = true
fireEvent("PLAYER_REGEN_DISABLED")
check(not kbFrame:IsShown(), "Entering combat closes Keybinds panel automatically")
inCombat = false
KB.Reset("freedoom")

------------------------------------------------------------------------ 6. Bindings.xml validation
local xmlFile = io.open("Bindings.xml", "r")
check(xmlFile ~= nil, "Bindings.xml exists at addon root")
if xmlFile then
	local xml = xmlFile:read("*a")
	xmlFile:close()
	check(xml:find("<Bindings>", 1, true) ~= nil and xml:find("</Bindings>", 1, true) ~= nil, "Bindings.xml has <Bindings> root tags")
	local expectedBindings = {
		"POLESTAR_ARCADE_FREEDOOM",
		"POLESTAR_ARCADE_SKYJEWELS",
		"POLESTAR_ARCADE_TETRIS",
	}
	check(type(BINDING_HEADER_POLESTAR_ARCADE) == "string" and #BINDING_HEADER_POLESTAR_ARCADE > 0, "BINDING_HEADER_POLESTAR_ARCADE global is defined")
	for _, bname in ipairs(expectedBindings) do
		check(xml:find('name="' .. bname .. '"', 1, true) ~= nil, "Bindings.xml declares " .. bname)
		local gname = "BINDING_NAME_" .. bname
		check(type(_G[gname]) == "string" and #_G[gname] > 0, gname .. " global is defined")
	end
	-- Verify every <Binding> Lua body compiles cleanly under Lua 5.1
	local bindingCount = 0
	for bname, body in xml:gmatch('<Binding%s+name="([^"]+)"[^>]*>(.-)</Binding>') do
		bindingCount = bindingCount + 1
		local fn, err = loadstring(body, "Bindings.xml:" .. bname)
		check(fn ~= nil, "Bindings.xml Lua body compiles for " .. bname .. (err and (" (" .. err .. ")") or ""))
	end
	check(bindingCount == 3, "Bindings.xml defines exactly 3 game toggle bindings")
	-- Verify no gameplay movement/action bindings leaked into Bindings.xml
	check(xml:find("MOVEFORWARD", 1, true) == nil and xml:find("WASD", 1, true) == nil, "Bindings.xml does not bind global gameplay keys")
	-- Verify Polestar_Arcade.toc still has LoadOnDemand: 1
	local tocText = assert(io.open("Polestar_Arcade.toc", "r")):read("*a")
	check(tocText:find("## LoadOnDemand: 1", 1, true) ~= nil, "Polestar_Arcade.toc keeps LoadOnDemand: 1")
end

print(string.format("%d checks, %d failures", checks, fails))
os.exit(fails == 0 and 0 or 1)
