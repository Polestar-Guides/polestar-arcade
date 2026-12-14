-- Deep Driller by kraemernet, a digging game in Polestar Arcade (games/driller).
-- GPL-3.0-only: see CREDITS.md.
-- The window, its keys and the station's shop; DrillerEngine.lua holds the rules. The window is drawn
-- with Polestar's widgets and theme. Polestar's Maps/Arcade.lua opens it (the flight card,
-- /polestar drill, the guide menu), puts it away before a landing, and keeps one game open at a time.
local ns = Polestar
local D = PolestarDriller
local L = ns.L
local floor, min, max, abs = math.floor, math.min, math.max, math.abs

-- The engine's names (DrillerEngine.lua: ores, upgrades, items), each a literal key, so Polestar's
-- translation tools find them.
local NAMES = {
	["Coal"] = L["Coal"],
	["Copper"] = L["Copper"],
	["Tin"] = L["Tin"],
	["Iron"] = L["Iron"],
	["Silver"] = L["Silver"],
	["Gold"] = L["Gold"],
	["Moonstone"] = L["Moonstone"],
	["Star sapphire"] = L["Star sapphire"],
	["Dragon glass"] = L["Dragon glass"],
	["Ember Heart"] = L["Ember Heart"],
	["Drill"] = L["Drill"],
	["Hull"] = L["Hull"],
	["Fuel tank"] = L["Fuel tank"],
	["Cargo bay"] = L["Cargo bay"],
	["Thruster"] = L["Thruster"],
	["Recall rune"] = L["Recall rune"],
	["Repair kit"] = L["Repair kit"],
	["Fuel can"] = L["Fuel can"],
	["Blasting charge"] = L["Blasting charge"],
}
local function tr(name) return NAMES[name] or name end

local Driller = { title = L["Deep Driller"], command = "/polestar drill" }
PolestarDrillerAPI = Driller

local CELL, VW, VH = 20, 22, 21          -- cell size in pixels, cells shown across and down
local VIEW_W, VIEW_H = VW * CELL, VH * CELL
-- The window: the title, the view on the left, a panel of readouts on the right, one message line under the view.
local PADX, TOP, GAP, SIDE_W = 14, 44, 16, 256
local SIDE_X = PADX + VIEW_W + GAP
local FRAME_W, FRAME_H = SIDE_X + SIDE_W + PADX, TOP + VIEW_H + 34
-- The window's size: Ctrl + mouse wheel over it (saved for the account).
local SCALE_DEFAULT, SCALE_MIN, SCALE_MAX = 1.25, 0.8, 2.5
local SIZE = D.SIZE
local T = D.T

local frame, view, canvas, cells, rig, sign, shop, pauseCover, hint
local sky, dark, flash -- the clouds and sun, the deep's dimming, a flash over the view
local hud = {}
local held = {}
local lastX, lastY, lastVersion
local messageAt, toggleAt = 0, {}
local clock = 0

---------------------------------------------------------------------------
-- Colours
---------------------------------------------------------------------------

local DIRT_STOPS = {
	{ 0, 0.58, 0.40, 0.24 }, { 60, 0.48, 0.33, 0.26 }, { 140, 0.40, 0.28, 0.32 },
	{ 230, 0.36, 0.20, 0.18 }, { 320, 0.30, 0.12, 0.10 },
}
local function dirtColor(depth)
	for i = 2, #DIRT_STOPS do
		local b = DIRT_STOPS[i]
		if depth <= b[1] then
			local a = DIRT_STOPS[i - 1]
			local f = (depth - a[1]) / (b[1] - a[1])
			return a[2] + (b[2] - a[2]) * f, a[3] + (b[3] - a[3]) * f, a[4] + (b[4] - a[4]) * f
		end
	end
	local z = DIRT_STOPS[#DIRT_STOPS]
	return z[2], z[3], z[4]
end

local function setDeco(tex, r, g, b, a, w, h, x, y)
	tex:SetColorTexture(r, g, b, a or 1)
	tex:SetSize(w, h)
	tex:ClearAllPoints()
	tex:SetPoint("TOPLEFT", tex.cell, "TOPLEFT", x, -y)
	tex:SetAlpha(1)
	tex:Show()
end

-- The cells that move (ore that glints, lava that glows), found as the view is painted: { tex, kind, phase }.
local anim = {}

local function skyColor(wy)
	local f = max(0, wy) / D.SKY
	return 0.30 + 0.32 * f, 0.52 + 0.28 * f, 0.86 + 0.09 * f
end

-- A stable pseudo-random number 0..1 for a cell, so its look never flickers between paints.
local function hash(x, y, k)
	local n = (x * 374761 + y * 668265 + (k or 0) * 92821) % 2147483647
	n = (n * 1103515245 + 12345) % 2147483648
	return (n % 10007) / 10007
end

local function paintCell(c, t, wx, wy)
	local base, d1, d2, d3, d4 = c.base, c.d1, c.d2, c.d3, c.d4
	d1:Hide(); d2:Hide(); d3:Hide(); d4:Hide()
	local depth = wy - D.SKY
	local shade = 1 - min(0.45, max(0, depth) / 700)
	local grain = (hash(wx, wy) - 0.5) * 0.06
	if t == T.AIR then
		if wy < D.SKY then
			base:SetColorTexture(skyColor(wy))
		else
			-- A dug tunnel: the dark back wall, a stone in it here and there, the floor's lip.
			local r, g, b = dirtColor(depth)
			base:SetColorTexture(r * 0.22 * shade, g * 0.2 * shade, b * 0.2 * shade, 1)
			if hash(wx, wy, 1) < 0.35 then
				setDeco(d1, r * 0.32, g * 0.3, b * 0.3, 1, 3, 2, 3 + floor(hash(wx, wy, 2) * 12), 4 + floor(hash(wx, wy, 3) * 12))
			end
			local below = D.Tile(wx, wy + 1)
			if below ~= T.AIR and below ~= nil then setDeco(d2, r * 0.45, g * 0.42, b * 0.4, 1, CELL, 2, 0, CELL - 2) end
		end
		return
	end
	if t == T.BASE or t == T.ROOF then
		base:SetColorTexture(skyColor(wy))
		if t == T.ROOF then
			-- The roof: red tiles with a lighter edge and a shadow under them.
			setDeco(d1, 0.70, 0.20, 0.16, 1, CELL, 9, 0, 11)
			setDeco(d2, 0.88, 0.34, 0.26, 1, CELL, 2, 0, 11)
			setDeco(d3, 0.45, 0.12, 0.10, 1, CELL, 2, 0, 18)
			if wx % 2 == 0 then setDeco(d4, 0.55, 0.16, 0.13, 1, 1, 9, 10, 11) end
		else
			-- The wall: grey panels, a lit window, rivets.
			setDeco(d1, 0.40, 0.43, 0.49, 1, CELL, CELL, 0, 0)
			setDeco(d4, 0.33, 0.35, 0.41, 1, 1, CELL, CELL - 1, 0)
			if wx % 2 == 0 then
				setDeco(d2, 0.20, 0.22, 0.26, 1, 10, 9, 5, 4)
				setDeco(d3, 0.99, 0.86, 0.45, 1, 8, 7, 6, 5)
				anim[#anim + 1] = { d3, "window", hash(wx, wy) * 6 }
			else
				setDeco(d2, 0.55, 0.58, 0.64, 1, 2, 2, 4, 4)
				setDeco(d3, 0.55, 0.58, 0.64, 1, 2, 2, 14, 4)
			end
		end
		return
	end
	if t == T.PAD then
		base:SetColorTexture(0.28, 0.30, 0.34, 1)
		setDeco(d1, 0.95, 0.78, 0.15, 1, CELL, 3, 0, 0)
		setDeco(d2, 0.12, 0.12, 0.14, 1, 4, 3, (wx % 2) * 10 + 2, 0)
		setDeco(d3, 0.20, 0.22, 0.25, 1, CELL, 2, 0, CELL - 2)
		return
	end
	if t == T.GRANITE then
		local v = (0.40 + grain) * shade
		base:SetColorTexture(v, v, v + 0.04, 1)
		setDeco(d1, v + 0.13, v + 0.13, v + 0.16, 1, 7, 3, 2 + floor(hash(wx, wy, 1) * 8), 3 + floor(hash(wx, wy, 2) * 5))
		setDeco(d2, v - 0.1, v - 0.1, v - 0.08, 1, 6, 2, 6 + floor(hash(wx, wy, 3) * 8), 11 + floor(hash(wx, wy, 4) * 5))
		setDeco(d3, v - 0.12, v - 0.12, v - 0.1, 1, CELL, 2, 0, CELL - 2)
		setDeco(d4, v + 0.08, v + 0.08, v + 0.1, 1, CELL, 1, 0, 0)
		return
	end
	if t == T.LAVA then
		base:SetColorTexture(0.72, 0.18 + grain, 0.03, 1)
		setDeco(d1, 1, 0.6, 0.1, 1, 9, 5, 2 + floor(hash(wx, wy, 1) * 8), 3 + floor(hash(wx, wy, 2) * 6))
		setDeco(d2, 1, 0.85, 0.3, 1, 4, 3, 4 + floor(hash(wx, wy, 3) * 10), 11 + floor(hash(wx, wy, 4) * 5))
		setDeco(d3, 0.45, 0.08, 0.02, 1, CELL, 2, 0, CELL - 2)
		anim[#anim + 1] = { d1, "lava", hash(wx, wy) * 6 }
		anim[#anim + 1] = { d2, "lava2", hash(wx, wy, 5) * 6 }
		return
	end
	local r, g, b = dirtColor(depth)
	r, g, b = (r + grain) * shade, (g + grain) * shade, (b + grain) * shade
	base:SetColorTexture(r, g, b, 1)
	-- Soil: a darker lower edge (the cells read as blocks), a pebble, a lighter speck.
	setDeco(d4, r * 0.78, g * 0.76, b * 0.76, 1, CELL, 2, 0, CELL - 2)
	if depth == 0 and t ~= T.CORE then
		-- Grass: a band with tufts.
		setDeco(d3, 0.30, 0.60, 0.20, 1, CELL, 4, 0, 0)
		setDeco(d1, 0.42, 0.74, 0.28, 1, 2, 3, 3 + floor(hash(wx, wy, 1) * 6), 0)
		if t == T.DIRT then
			setDeco(d2, 0.38, 0.70, 0.25, 1, 2, 2, 12 + floor(hash(wx, wy, 2) * 5), 0)
			return
		end
	elseif t == T.DIRT or t == T.GAS then
		if hash(wx, wy, 1) < 0.6 then
			setDeco(d1, r * 0.8, g * 0.78, b * 0.78, 1, 3, 2, 2 + floor(hash(wx, wy, 2) * 13), 3 + floor(hash(wx, wy, 3) * 12))
		end
		if hash(wx, wy, 4) < 0.5 then
			setDeco(d3, min(1, r * 1.18), min(1, g * 1.18), min(1, b * 1.18), 1, 2, 2, 2 + floor(hash(wx, wy, 5) * 14), 2 + floor(hash(wx, wy, 6) * 14))
		end
	end
	if t == T.GAS then
		-- Gas looks like the ground round it, with a faint bubble for the watchful.
		setDeco(d2, r + 0.08, g + 0.12, b, 1, 3, 3, 12, 6)
		return
	end
	local o = D.ORES[t]
	if o then
		-- A nugget: the ore's body, a second lump, a dark rim and a glint that twinkles.
		local sz = t == T.CORE and 14 or 9
		local off = (CELL - sz) / 2
		local jx, jy = floor((hash(wx, wy, 7) - 0.5) * 4), floor((hash(wx, wy, 8) - 0.5) * 4)
		setDeco(d1, o.color[1] * 0.6, o.color[2] * 0.6, o.color[3] * 0.6, 1, sz + 2, sz + 2, off - 1 + jx, off - 1 + jy)
		setDeco(d3, o.color[1], o.color[2], o.color[3], 1, sz, sz, off + jx, off + jy)
		setDeco(d2, o.shine[1], o.shine[2], o.shine[3], 1, 3, 3, off + 2 + jx, off + 2 + jy)
		anim[#anim + 1] = { d2, t == T.CORE and "core" or "glint", hash(wx, wy, 9) * 6 }
		if t == T.CORE then anim[#anim + 1] = { d3, "coreBody", 0, o.color } end
	end
end

-- Moves what moves in the painted cells: glints, lava, the station's windows.
local function animateCells()
	for i = 1, #anim do
		local a = anim[i]
		local tex, kind, p = a[1], a[2], a[3]
		if kind == "glint" then
			local s = math.sin(clock * 2.2 + p)
			tex:SetAlpha(s > 0.6 and 1 or 0.25 + 0.4 * max(0, s))
		elseif kind == "core" then
			tex:SetAlpha(0.5 + 0.5 * math.sin(clock * 5 + p))
		elseif kind == "coreBody" then
			local f = 0.85 + 0.15 * math.sin(clock * 3)
			tex:SetColorTexture(min(1, a[4][1] * f + 0.1), a[4][2] * f, a[4][3] * f, 1)
		elseif kind == "lava" then
			local f = 0.5 + 0.5 * math.sin(clock * 1.6 + p)
			tex:SetColorTexture(1, 0.45 + 0.3 * f, 0.08, 1)
		elseif kind == "lava2" then
			tex:SetAlpha(0.4 + 0.6 * (0.5 + 0.5 * math.sin(clock * 2.4 + p)))
		elseif kind == "window" then
			tex:SetAlpha(0.85 + 0.15 * math.sin(clock * 1.3 + p))
		end
	end
end

---------------------------------------------------------------------------
-- Drawing
---------------------------------------------------------------------------

local function camera(r)
	local cx = r.x + SIZE / 2 - VW / 2
	local cy = r.y + SIZE / 2 - VH / 2
	cx = max(0, min(D.W - VW, cx))
	cy = max(0, min(D.H - VH, cy))
	return cx, cy
end

local function bar(b, value, maxValue)
	local f = maxValue > 0 and max(0, min(1, value / maxValue)) or 0
	b.Fill:SetWidth(max(1, floor(b.width * f + 0.5)))
	b.Text:SetText(("%d / %d"):format(floor(value + 0.5), maxValue))
end

---------------------------------------------------------------------------
-- Effects: particles, floating words, shake, flash (all drawn, nothing changes the game)
---------------------------------------------------------------------------

local random = math.random
local function rnd(a, b) return a + (b - a) * random() end

local fx = { parts = {}, free = {}, words = {}, shake = 0, flash = 0, hurt = 0, emit = {}, track = 0 }
local MAX_PARTS = 160

-- One particle at a world position (cells), speed in cells per second, size in pixels.
local function spawn(wx, wy, vx, vy, life, size, r, g, b, grav, drag)
	if not fx.layer then return end
	local p = table.remove(fx.free)
	if not p then
		if #fx.parts >= MAX_PARTS then return end
		p = { tex = fx.layer:CreateTexture(nil, "ARTWORK") }
	end
	p.wx, p.wy, p.vx, p.vy = wx, wy, vx, vy
	p.life, p.max, p.size, p.grav, p.drag = life, life, size, grav or 0, drag or 0
	p.tex:SetColorTexture(r, g, b, 1)
	p.tex:SetSize(size, size)
	p.tex:Show()
	fx.parts[#fx.parts + 1] = p
end

local function burst(wx, wy, n, speed, life, size, color, grav)
	for _ = 1, n do
		local a = rnd(0, 2 * math.pi)
		local s = rnd(0.3, 1) * speed
		local r, g, b = color()
		spawn(wx, wy, math.cos(a) * s, math.sin(a) * s - speed * 0.3, rnd(0.6, 1) * life, size + random(0, 1), r, g, b, grav, 1.5)
	end
end

-- A word that rises and fades over the view (a find, a sale).
local function floatWord(wx, wy, text, r, g, b)
	if not fx.layer then return end
	local w
	for _, x in ipairs(fx.words) do if x.life <= 0 then w = x break end end
	if not w then
		if #fx.words >= 5 then w = fx.words[1] else
			w = { fs = ns.Widgets.Text(fx.layer, "label", "text") }
			if ns.Theme and ns.Theme.SetShadow then ns.Theme.SetShadow(w.fs, true) end
			w.fs:SetWordWrap(false)
			fx.words[#fx.words + 1] = w
		end
	end
	w.wx, w.wy, w.life, w.max = wx, wy, 1.4, 1.4
	w.fs:SetText(text)
	w.fs:SetTextColor(r, g, b)
	w.fs:Show()
end

local function addShake(n) fx.shake = max(fx.shake, n) end
local function addFlash(r, g, b, a)
	if not flash then return end
	flash:SetColorTexture(r, g, b, 1)
	fx.flash = max(fx.flash, a)
end

local function dirtAt(wx, wy)
	local depth = wy - D.SKY
	local r, g, b = dirtColor(depth)
	local s = 1 - min(0.45, max(0, depth) / 700)
	return r * s, g * s, b * s
end

local function explosion(wx, wy, big)
	burst(wx, wy, big and 34 or 18, big and 9 or 6, 0.8, 3, function()
		local k = random()
		if k < 0.5 then return 1, rnd(0.45, 0.85), 0.1 end
		if k < 0.75 then return 1, 0.95, 0.6 end
		return dirtAt(wx, wy)
	end, 14)
	burst(wx, wy, big and 10 or 6, 2.5, 1.4, 5, function() local v = rnd(0.25, 0.45) return v, v, v end, -1)
	addShake(big and 7 or 4)
	addFlash(1, 0.7, 0.3, big and 0.45 or 0.3)
end

-- What the game's events look like.
local function fxEvent(key, a, b)
	local r = D.Run()
	local cx, cy = r.x + SIZE / 2, r.y + SIZE / 2
	if key == "ORE" or key == "CORE" then
		local o = D.ORES[a or D.T.CORE] or D.ORES[D.T.CORE]
		burst(cx, cy, key == "CORE" and 40 or 14, key == "CORE" and 7 or 4, 0.7, 2, function()
			if random() < 0.5 then return o.shine[1], o.shine[2], o.shine[3] end
			return o.color[1], o.color[2], o.color[3]
		end, 6)
		if key == "ORE" then
			floatWord(cx, r.y - 0.2, "+1 " .. tr(o.name), o.shine[1], o.shine[2], o.shine[3])
		else
			floatWord(cx, r.y - 0.2, tr(o.name) .. "!", 1, 0.6, 0.2)
			addFlash(1, 0.5, 0.15, 0.35)
		end
	elseif key == "FULL" then
		burst(cx, cy, 6, 2, 0.6, 2, function() return 0.6, 0.6, 0.6 end, 4)
	elseif key == "HURT" then
		fx.hurt = 0.35
		if a == "GAS" then
			explosion(cx, cy, true)
		elseif a == "LAVA" then
			burst(cx, cy, 20, 5, 0.7, 2, function() return 1, rnd(0.3, 0.7), 0.05 end, 10)
			addShake(3)
			addFlash(1, 0.3, 0.05, 0.3)
		else
			burst(cx, r.y + SIZE, 14, 4, 0.6, 2, function() return dirtAt(cx, r.y + SIZE + 0.5) end, 12)
			addShake(3.5)
			addFlash(1, 0.2, 0.15, 0.2)
		end
	elseif key == "USED" then
		if a == "dynamite" then
			explosion(cx, cy, true)
		elseif a == "repair" then
			burst(cx, cy, 14, 3, 0.8, 2, function() return 0.4, 1, 0.5 end, -2)
		elseif a == "fuel" then
			burst(cx, cy, 14, 3, 0.8, 2, function() return 1, 0.75, 0.2 end, 4)
		elseif a == "recall" then
			burst(cx, cy, 24, 4, 0.9, 2, function() return 0.7, 0.5, 1 end, -3)
			addFlash(0.6, 0.4, 1, 0.3)
		end
	elseif key == "SOLD" or key == "SOLDCORE" then
		burst(cx, r.y, 16, 4, 0.9, 2, function() return 1, rnd(0.75, 0.9), 0.2 end, 10)
		if key == "SOLD" then floatWord(cx, r.y - 0.3, L["+%d coins"]:format(a or 0), 1, 0.85, 0.25) end
	elseif key == "WRECKED" then
		addShake(6)
		addFlash(1, 0.2, 0.1, 0.4)
	end
end

-- Moves the particles and words; places them for the camera at (camX, camY) with the shake (ox, oy).
local function stepParticles(dt, camX, camY, ox, oy)
	local parts = fx.parts
	for i = #parts, 1, -1 do
		local p = parts[i]
		p.life = p.life - dt
		if p.life <= 0 then
			p.tex:Hide()
			parts[i] = parts[#parts]
			parts[#parts] = nil
			fx.free[#fx.free + 1] = p
		else
			p.vy = p.vy + p.grav * dt
			if p.drag > 0 then
				local k = max(0, 1 - p.drag * dt)
				p.vx, p.vy = p.vx * k, p.vy * k
			end
			p.wx, p.wy = p.wx + p.vx * dt, p.wy + p.vy * dt
			local x, y = (p.wx - camX) * CELL - p.size / 2 + ox, (p.wy - camY) * CELL - p.size / 2 + oy
			if x < -8 or y < -8 or x > VIEW_W + 8 or y > VIEW_H + 8 then
				p.tex:Hide()
			else
				p.tex:ClearAllPoints()
				p.tex:SetPoint("TOPLEFT", fx.layer, "TOPLEFT", x, -y)
				p.tex:SetAlpha(min(1, p.life / p.max * 1.6))
				p.tex:Show()
			end
		end
	end
	for _, w in ipairs(fx.words) do
		if w.life > 0 then
			w.life = w.life - dt
			w.wy = w.wy - dt * 0.9
			if w.life <= 0 then
				w.fs:Hide()
			else
				w.fs:ClearAllPoints()
				w.fs:SetPoint("BOTTOM", fx.layer, "TOPLEFT", (w.wx - camX) * CELL + ox, -((w.wy - camY) * CELL + oy))
				w.fs:SetAlpha(min(1, w.life / w.max * 2))
			end
		end
	end
end

-- The particles the driller makes as it goes: drill debris, thrust, exhaust, dust.
local function emitRate(key, rate, dt)
	local acc = (fx.emit[key] or 0) + rate * dt
	local n = floor(acc)
	fx.emit[key] = acc - n
	return n
end

local function emitters(dt, r)
	if r.paused or r.shop then return end
	local cx = r.x + SIZE / 2
	local d = r.drill
	if d then
		local t = D.Tile(d.tx, d.ty)
		local o = D.ORES[t]
		local px, py, vx0, vy0
		if d.dir == "down" then
			px, py, vx0, vy0 = cx, r.y + SIZE + 0.05, 0, -4
		elseif d.dir == "left" then
			px, py, vx0, vy0 = r.x - 0.05, r.y + SIZE * 0.6, 3, -3
		else
			px, py, vx0, vy0 = r.x + SIZE + 0.05, r.y + SIZE * 0.6, -3, -3
		end
		for _ = 1, emitRate("drill", 40, dt) do
			local cr, cg, cb
			if o and random() < 0.4 then
				cr, cg, cb = o.color[1], o.color[2], o.color[3]
			elseif t == T.GRANITE then
				cr, cg, cb = 0.55, 0.55, 0.6
			else
				cr, cg, cb = dirtAt(d.tx, d.ty)
				local k = rnd(0.8, 1.2)
				cr, cg, cb = min(1, cr * k), min(1, cg * k), min(1, cb * k)
			end
			spawn(px, py, vx0 + rnd(-3, 3), vy0 + rnd(-2, 1.5), rnd(0.3, 0.6), random(2, 3), cr, cg, cb, 22, 0.5)
		end
		if o or t == T.LAVA then
			for _ = 1, emitRate("spark", 10, dt) do
				spawn(px, py, rnd(-5, 5), rnd(-5, -1), 0.3, 2, 1, 0.95, 0.6, 10)
			end
		end
	elseif r.thrusting then
		local by = r.y + SIZE + 0.05
		for _ = 1, emitRate("flame", 55, dt) do
			spawn(cx + rnd(-0.12, 0.12), by, rnd(-0.8, 0.8), rnd(4, 7), rnd(0.12, 0.25), random(2, 4), 1, rnd(0.45, 0.9), 0.1, 0)
		end
		for _ = 1, emitRate("smoke", 9, dt) do
			local v = rnd(0.45, 0.65)
			spawn(cx + rnd(-0.2, 0.2), by + 0.3, rnd(-0.6, 0.6), rnd(1, 2), rnd(0.6, 1), random(3, 5), v, v, v, -1.5, 1)
		end
	end
	-- The exhaust pipe puffs now and then; tracks throw dust while driving on the ground.
	local back = (r.facing or 1) < 0 and (r.x + SIZE - 0.15) or (r.x + 0.15)
	for _ = 1, emitRate("pipe", (d or r.thrusting) and 6 or 2, dt) do
		local v = rnd(0.5, 0.7)
		spawn(back, r.y - 0.05, rnd(-0.3, 0.3), rnd(-1.4, -0.8), rnd(0.7, 1.1), random(2, 3), v, v, v, 0.3, 0.6)
	end
	local onGround = abs(r.vy or 0) < 0.01
	if onGround and abs(r.vx or 0) > 1 and not d then
		for _ = 1, emitRate("dust", 14, dt) do
			local cr, cg, cb = dirtAt(cx, r.y + SIZE + 0.5)
			spawn(cx + rnd(-0.3, 0.3), r.y + SIZE - 0.05, -(r.vx > 0 and 1 or -1) * rnd(0.5, 2), rnd(-1.5, -0.5), rnd(0.3, 0.5), 2, min(1, cr * 1.2), min(1, cg * 1.2), min(1, cb * 1.2), 8, 1)
		end
	end
	-- A landing kicks up a little dust.
	if fx.lastVy and fx.lastVy > 6 and onGround then
		burst(cx, r.y + SIZE, 8, 2.5, 0.5, 2, function() return dirtAt(cx, r.y + SIZE + 0.5) end, 8)
	end
	fx.lastVy = r.vy
	fx.track = fx.track + abs((r.x - (fx.lastX or r.x)))
	fx.lastX = r.x
end

local function itemName(id) return tr(D.ITEM[id].name) end
local function upgradeName(id) return tr(D.UPGRADE[id].name) end
local function oreName(t) return tr(D.ORES[t].name) end

local MESSAGES = {
	NEW = function() return L["A new claim! Drill for ore and sell it at the station."] end,
	ORE = function(t) return L["+1 %s"]:format(oreName(t)) end,
	FULL = function(t) return L["Cargo bay full: %s lost."]:format(oreName(t)) end,
	CORE = function() return L["You found the Ember Heart! Bring it to the station."] end,
	SOLDCORE = function() return L["The Ember Heart is safe. You have conquered the deep!"] end,
	SOLD = function(v) return L["Sold for %d coins."]:format(v) end,
	HURT = function(why, n)
		if why == "LAVA" then return L["Lava! Hull -%d"]:format(n) end
		if why == "GAS" then return L["A gas pocket explodes! Hull -%d"]:format(n) end
		return L["Hard landing! Hull -%d"]:format(n)
	end,
	WRECKED = function(fee) return L["Your driller is wrecked! The rescue costs %d coins and the cargo is lost."]:format(fee) end,
	TOWED = function(fee) return L["Out of fuel! Towed back for %d coins."]:format(fee) end,
	CALLED = function(fee) return L["The rescue team towed you back for %d coins."]:format(fee) end,
	LOWFUEL = function() return L["Fuel is low: head back to the station!"] end,
	GRANITE = function() return L["Granite is too hard for any drill."] end,
	POOR = function() return L["Not enough coins."] end,
	UPGRADED = function(id, lvl) return L["%s upgraded to level %d."]:format(upgradeName(id), lvl) end,
	BOUGHT = function(id) return L["%s bought."]:format(itemName(id)) end,
	USED = function(id) return L["%s used."]:format(itemName(id)) end,
}

local function message(text)
	hud.Message:SetText(text or "")
	messageAt = clock
end

local function flushEvents()
	local last
	for _, e in ipairs(D.Events()) do
		local fn = MESSAGES[e[1]]
		if fn then last = fn(e[2], e[3]) end
		pcall(fxEvent, e[1], e[2], e[3])
	end
	if last then message(last) end
end

local renderShop

local restartArmedAt -- when Start over asked "Really?"
local camState -- the camera, following the driller smoothly: { x, y }
local frameDt = 0

local function render()
	if not frame then return end
	local r = D.Run()
	local tx, ty = camera(r)
	if not camState or abs(camState.x - tx) > 4 or abs(camState.y - ty) > 4 then
		camState = { x = tx, y = ty }
	else
		local k = 1 - math.exp(-frameDt * 9)
		camState.x = camState.x + (tx - camState.x) * k
		camState.y = camState.y + (ty - camState.y) * k
	end
	local camX, camY = camState.x, camState.y
	local ix, iy = floor(camX), floor(camY)
	if ix ~= lastX or iy ~= lastY or r.version ~= lastVersion then
		lastX, lastY, lastVersion = ix, iy, r.version
		anim = {}
		for j = 0, VH do
			for i = 0, VW do
				local wx, wy = ix + i, iy + j
				paintCell(cells[j][i], D.Tile(wx, wy), wx, wy)
			end
		end
	end
	animateCells()

	-- The shake: a few pixels this way and that, dying away.
	local ox, oy = 0, 0
	if fx.shake > 0.05 then
		ox, oy = rnd(-fx.shake, fx.shake), rnd(-fx.shake, fx.shake)
		fx.shake = max(0, fx.shake - frameDt * 14)
	end
	canvas:ClearAllPoints()
	canvas:SetPoint("TOPLEFT", view, "TOPLEFT", -floor((camX - ix) * CELL + 0.5) + ox, floor((camY - iy) * CELL + 0.5) - oy)

	-- The sky: clouds that drift, the sun.
	for _, c in ipairs(sky.clouds) do
		c.x = c.x + frameDt * c.speed
		if c.x > D.W + 4 then c.x = -5 end
		local px, py = (c.x - camX) * CELL + ox, (c.y - camY) * CELL + oy
		c.f:ClearAllPoints()
		c.f:SetPoint("TOPLEFT", view, "TOPLEFT", floor(px), -floor(py))
		c.f:SetShown(py > -30 and py < VIEW_H)
	end
	local sunX, sunY = (D.W - 4 - camX) * CELL + ox, (0.6 - camY) * CELL + oy
	sky.sun:ClearAllPoints()
	sky.sun:SetPoint("CENTER", view, "TOPLEFT", sunX, -sunY)
	sky.sun:SetShown(sunY > -30 and sunY < VIEW_H)

	-- Deeper is darker (the driller and its sparks stay bright).
	local depth = max(0, camY + VH / 2 - D.SKY)
	dark:SetAlpha(min(0.55, depth / 220))

	-- The station's sign over its roof.
	local sx, sy = (D.BASE_X1 - camX) * CELL + ox, (D.SKY - 2 - camY) * CELL - 14 + oy
	sign:ClearAllPoints()
	sign:SetPoint("BOTTOMLEFT", view, "TOPLEFT", sx, -sy)
	sign:SetShown(sy > -20 and sy < VIEW_H)

	-- The driller: its drill points the way it goes and spins while it bites.
	local px, py = (r.x - camX) * CELL + ox, (r.y - camY) * CELL + oy
	local d = r.drill
	if d then
		px = px + (floor(clock * 30) % 2 == 0 and 1 or -1)
	end
	rig:ClearAllPoints()
	rig:SetPoint("TOPLEFT", view, "TOPLEFT", floor(px + 0.5), -floor(py + 0.5))
	local facing = (r.facing and r.facing < 0) and "left" or "right"
	local dir = d and d.dir or facing
	local spin = floor(clock * (d and 24 or 6)) % 2 == 0
	local BIT = { 10, 8, 6, 4, 2 }
	for i, size in ipairs(BIT) do
		local t = rig.Bit[i]
		t:ClearAllPoints()
		local step = (i - 1) * 2
		if dir == "down" then
			t:SetSize(size, 2)
			t:SetPoint("TOP", rig, "BOTTOM", 0, 1 - step)
		elseif dir == "left" then
			t:SetSize(2, size)
			t:SetPoint("RIGHT", rig, "LEFT", 1 - step, -1)
		else
			t:SetSize(2, size)
			t:SetPoint("LEFT", rig, "RIGHT", step - 1, -1)
		end
		local light = ((i % 2 == 0) ~= spin)
		local g = light and 0.85 or 0.55
		t:SetColorTexture(g, g, g + 0.06, 1)
	end
	-- The cabin at the front, the exhaust at the back, the lamp beam ahead underground.
	local front = facing == "right"
	rig.Cabin:ClearAllPoints()
	rig.Cabin:SetPoint("TOPLEFT", rig, "TOPLEFT", front and 8 or 0, 0)
	rig.Pipe:ClearAllPoints()
	rig.Pipe:SetPoint("BOTTOMLEFT", rig.Body, "TOPLEFT", front and 2 or 12, 0)
	rig.Lamp:ClearAllPoints()
	rig.Lamp:SetPoint(front and "LEFT" or "RIGHT", rig.Body, front and "RIGHT" or "LEFT", front and -2 or 2, 1)
	rig.Beam:ClearAllPoints()
	rig.Beam:SetPoint(front and "LEFT" or "RIGHT", rig.Lamp, front and "RIGHT" or "LEFT", 0, 0)
	rig.Beam:SetShown(r.y > D.SKY and not d)
	-- Tracks: their links run with the driller.
	local shift = floor(fx.track * CELL) % 4
	if facing == "left" then shift = 3 - shift end
	for i, t in ipairs(rig.Links) do
		t:ClearAllPoints()
		t:SetPoint("BOTTOMLEFT", rig, "BOTTOMLEFT", ((i - 1) * 4 + shift) % 16, 1)
	end
	-- A hit: the body flashes red.
	if fx.hurt > 0 then
		fx.hurt = max(0, fx.hurt - frameDt)
		local f = floor(fx.hurt * 20) % 2 == 0
		rig.Body:SetColorTexture(f and 1 or 0.95, f and 0.3 or 0.72, f and 0.25 or 0.18, 1)
	else
		rig.Body:SetColorTexture(0.95, 0.72, 0.18, 1)
	end
	-- The flame under it: two layers that flicker.
	local burning = r.thrusting and not d and not r.paused and not r.shop
	rig.Flame:SetShown(burning)
	rig.FlameCore:SetShown(burning)
	if burning then
		local len = 6 + floor(rnd(0, 5))
		rig.Flame:SetSize(8, len)
		rig.FlameCore:SetSize(4, max(2, len - 3))
	end

	stepParticles(frameDt, camX, camY, ox, oy)
	if fx.flash > 0 then
		fx.flash = max(0, fx.flash - frameDt * 2.5)
		flash:SetAlpha(fx.flash)
		flash:Show()
	else
		flash:Hide()
	end
	frameDt = 0

	-- Start over asks once; the question goes away after 4 seconds.
	local rs = frame.Restart
	if rs and restartArmedAt and clock - restartArmedAt > 4 then
		restartArmedAt = nil
		ns.Widgets.SetButtonText(rs, L["Start over"])
	end

	-- The readouts.
	hud.Depth:SetText(("%d m"):format(D.Depth()))
	hud.Money:SetText(L["%d coins"]:format(r.money))
	hud.Best:SetText(("%d m"):format(D.db.best))
	bar(hud.Fuel, r.fuel, D.Value("tank"))
	bar(hud.Hull, r.hull, D.Value("hull"))
	local low = r.fuel < D.Value("tank") * 0.2
	hud.Fuel.Fill:SetColorTexture(0.95, low and 0.3 or 0.65, 0.12, 1)
	local hurtHull = r.hull < D.Value("hull") * 0.3
	hud.Hull.Fill:SetColorTexture(hurtHull and 0.9 or 0.35, hurtHull and 0.25 or 0.75, hurtHull and 0.2 or 0.4, 1)
	bar(hud.Cargo, r.load, D.Value("cargo"))
	hud.Cargo.Fill:SetColorTexture(0.55, 0.6, 0.95, 1)
	hud.CargoValue:SetText(L["Value: %d coins"]:format(D.CargoValue()))
	for _, it in ipairs(D.ITEMS) do
		hud.ItemCount[it.id]:SetText(("%d"):format(r.items[it.id] or 0))
	end
	if clock - messageAt > 4 then hud.Message:SetText("") end

	local atStation = D.AtStation() and not r.shop
	hint:SetShown(atStation and not r.paused)
	sign:SetAlpha(r.shop and 0 or 1)
	pauseCover:SetShown(r.paused and not r.shop)
	shop:SetShown(r.shop and true or false)
	if r.shop then renderShop() end
end

---------------------------------------------------------------------------
-- The station's shop
---------------------------------------------------------------------------

local function act(fn, ...)
	fn(...)
	flushEvents()
	render()
end

-- An upgrade's value as the player reads it: drill power ×1.6, a tank in litres, the rest as numbers.
local function upgradeValue(id, v)
	if id == "drill" then return ("×%.1f"):format(v) end
	if id == "tank" then return L["%d L"]:format(v) end
	return ("%d"):format(v)
end

local GOLD, DIM = { 1, 0.82, 0.25 }, { 0.55, 0.55, 0.58 }

function renderShop()
	local r = D.Run()
	local W = ns.Widgets
	shop.Money:SetText(L["%d coins"]:format(r.money))
	local value = D.CargoValue()
	W.SetButtonText(shop.Sell, value > 0 and L["Sell ore: +%d"]:format(value) or L["No ore to sell"])
	shop.Sell:SetEnabled(value > 0)
	local fuel = D.RefuelCost()
	W.SetButtonText(shop.Refuel, fuel > 0 and L["Refuel: %d"]:format(fuel) or L["Tank is full"])
	shop.Refuel:SetEnabled(fuel > 0 and r.money > 0)
	local repair = D.RepairCost()
	W.SetButtonText(shop.Repair, repair > 0 and L["Repair: %d"]:format(repair) or L["Hull is whole"])
	shop.Repair:SetEnabled(repair > 0 and r.money > 0)
	for _, u in ipairs(D.UPGRADES) do
		local row = shop.Upgrades[u.id]
		local lvl = r.levels[u.id]
		local price = D.UpgradePrice(u.id)
		local maxLvl = #u.value
		for i, pip in ipairs(row.Pips) do
			pip:SetShown(i <= maxLvl)
			if i <= lvl then pip:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 1) else pip:SetColorTexture(0.22, 0.22, 0.25, 1) end
		end
		local now = upgradeValue(u.id, u.value[lvl])
		if price then
			row.Value:SetText(L["%s, next %s"]:format(now, upgradeValue(u.id, u.value[lvl + 1])))
			W.SetButtonText(row.Buy, L["%d coins"]:format(price))
			row.Buy:SetEnabled(r.money >= price)
			row.Buy:Show()
			row.Max:Hide()
		else
			row.Value:SetText(now)
			row.Buy:Hide()
			row.Max:Show()
		end
		local can = price and r.money >= price
		row.Mark:SetColorTexture(can and GOLD[1] or DIM[1], can and GOLD[2] or DIM[2], can and GOLD[3] or DIM[3], can and 1 or 0.4)
	end
	for _, it in ipairs(D.ITEMS) do
		local row = shop.Items[it.id]
		row.Count:SetText(("×%d"):format(r.items[it.id] or 0))
		W.SetButtonText(row.Buy, L["%d coins"]:format(it.price))
		row.Buy:SetEnabled(r.money >= it.price)
		local can = r.money >= it.price
		row.Mark:SetColorTexture(can and GOLD[1] or DIM[1], can and GOLD[2] or DIM[2], can and GOLD[3] or DIM[3], can and 1 or 0.4)
	end
end

-- The station: services and items on the left, the upgrades on the right, each a row with its level,
-- what it does now and next, and a button with its price.
local function buildShop(W)
	local s = CreateFrame("Frame", nil, view)
	s:SetAllPoints(view)
	s:SetFrameLevel(view:GetFrameLevel() + 20)
	s:EnableMouse(true)
	local bg = s:CreateTexture(nil, "BACKGROUND", nil, -8)
	bg:SetAllPoints(s)
	bg:SetColorTexture(0.07, 0.07, 0.09, 1)
	local M = 8
	local LEFT_W = 176
	local RIGHT_X = M + LEFT_W + M
	local RIGHT_W = VIEW_W - RIGHT_X - M
	-- The header: the station's name, a line, the coins.
	local title = W.Text(s, "heading", "accent")
	title:SetPoint("TOPLEFT", s, "TOPLEFT", M + 2, -10)
	title:SetText(L["Drill station"])
	s.Money = W.Text(s, "body", "accent")
	s.Money:SetPoint("TOPRIGHT", s, "TOPRIGHT", -M - 2, -12)
	local rule = s:CreateTexture(nil, "ARTWORK")
	rule:SetColorTexture(1, 0.82, 0.25, 0.35)
	rule:SetPoint("TOPLEFT", s, "TOPLEFT", M, -34)
	rule:SetPoint("TOPRIGHT", s, "TOPRIGHT", -M, -34)
	rule:SetHeight(1)

	local function head(text, x, y)
		local t = W.Text(s, "label", "textDim")
		t:SetPoint("TOPLEFT", s, "TOPLEFT", x, -y)
		t:SetText(text)
		t:SetWordWrap(false)
	end
	-- A row: a dark strip with a mark on its left that lights up when it can be bought.
	local function strip(x, y, w, h)
		local row = CreateFrame("Frame", nil, s)
		row:SetPoint("TOPLEFT", s, "TOPLEFT", x, -y)
		row:SetSize(w, h)
		local t = row:CreateTexture(nil, "BACKGROUND")
		t:SetAllPoints(row)
		t:SetColorTexture(0.14, 0.14, 0.17, 1)
		row.Mark = row:CreateTexture(nil, "ARTWORK")
		row.Mark:SetPoint("TOPLEFT", row, "TOPLEFT")
		row.Mark:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT")
		row.Mark:SetWidth(2)
		return row
	end

	head(L["Services"], M + 2, 44)
	s.Sell = W.Button(s, "", function() act(D.Sell) end, { width = LEFT_W, height = 24, primary = true })
	s.Sell:SetPoint("TOPLEFT", s, "TOPLEFT", M, -62)
	s.Refuel = W.Button(s, "", function() act(D.Refuel) end, { width = LEFT_W, height = 24 })
	s.Refuel:SetPoint("TOPLEFT", s, "TOPLEFT", M, -90)
	s.Repair = W.Button(s, "", function() act(D.Repair) end, { width = LEFT_W, height = 24 })
	s.Repair:SetPoint("TOPLEFT", s, "TOPLEFT", M, -118)

	-- A price button as wide as its price ("1500 coins" in any language), 8px either side.
	local function priceButton(parent, onClick, height, primary)
		local b = W.Button(parent, "", onClick, { height = height, primary = primary })
		b.psTight = true
		return b
	end

	head(L["Items"], M + 2, 156)
	s.Items = {}
	for i, it in ipairs(D.ITEMS) do
		-- Two lines: the key and the name across the row, then how many and the price button under them.
		local row = strip(M, 174 + (i - 1) * 46, LEFT_W, 42)
		local key = W.Text(row, "note", "accent")
		key:SetPoint("TOPLEFT", row, "TOPLEFT", 8, -4)
		key:SetText(tostring(it.key))
		local name = W.Text(row, "note", "text")
		name:SetPoint("TOPLEFT", row, "TOPLEFT", 20, -4)
		name:SetPoint("RIGHT", row, "RIGHT", -6, 0)
		name:SetJustifyH("LEFT")
		name:SetText(tr(it.name))
		name:SetWordWrap(false)
		row.Buy = priceButton(row, function() act(D.Buy, it.id) end, 20)
		row.Buy:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -4, 3)
		row.Count = W.Text(row, "note", "textDim")
		row.Count:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 20, 6)
		s.Items[it.id] = row
	end

	head(L["Upgrades"], RIGHT_X + 2, 44)
	s.Upgrades = {}
	for i, u in ipairs(D.UPGRADES) do
		-- The name, what it does now and next, and its level as pips, left of a price button as wide as its price.
		local row = strip(RIGHT_X, 62 + (i - 1) * 56, RIGHT_W, 52)
		row.Buy = priceButton(row, function() act(D.Upgrade, u.id) end, 24, true)
		row.Buy:SetPoint("RIGHT", row, "RIGHT", -6, 0)
		local name = W.Text(row, "body", "text")
		name:SetPoint("TOPLEFT", row, "TOPLEFT", 10, -5)
		name:SetPoint("RIGHT", row.Buy, "LEFT", -6, 0)
		name:SetJustifyH("LEFT")
		name:SetText(tr(u.name))
		name:SetWordWrap(false)
		row.Value = W.Text(row, "note", "textDim")
		row.Value:SetPoint("TOPLEFT", row, "TOPLEFT", 10, -23)
		row.Value:SetPoint("RIGHT", row.Buy, "LEFT", -6, 0)
		row.Value:SetJustifyH("LEFT")
		row.Value:SetWordWrap(false)
		row.Pips = {}
		for p = 1, 6 do
			local pip = row:CreateTexture(nil, "ARTWORK")
			pip:SetSize(8, 5)
			pip:SetPoint("TOPLEFT", row, "TOPLEFT", 10 + (p - 1) * 10, -40)
			row.Pips[p] = pip
		end
		row.Max = W.Text(row, "label", "accent")
		row.Max:SetPoint("RIGHT", row, "RIGHT", -12, 0)
		row.Max:SetText(L["Max"])
		s.Upgrades[u.id] = row
	end

	local leave = W.Button(s, L["Back to drilling (E)"], function() act(D.CloseShop) end, { primary = true, height = 26, width = RIGHT_W })
	leave:SetPoint("BOTTOMRIGHT", s, "BOTTOMRIGHT", -M, M)
	s.Leave = leave
	s:Hide()
	return s
end

---------------------------------------------------------------------------
-- Keys
---------------------------------------------------------------------------

local MOVE = {
	LEFT = "left", A = "left", PADDLEFT = "left",
	RIGHT = "right", D = "right", PADDRIGHT = "right",
	UP = "up", W = "up", SPACE = "up", PADDUP = "up", PAD1 = "up",
	DOWN = "down", S = "down", PADDDOWN = "down",
}
local ITEM_KEYS = { ["1"] = "recall", ["2"] = "repair", ["3"] = "fuel", ["4"] = "dynamite", PAD3 = "fuel", PAD4 = "recall" }

local function toggleShop()
	local r = D.Run()
	if r.shop then D.CloseShop() elseif not r.paused then D.OpenShop() end
end

local function togglePause()
	local r = D.Run()
	if r.shop then return end
	D.SetPaused(not r.paused)
	if not r.paused then frame.NewGame.armed = nil; ns.Widgets.SetButtonText(frame.NewGame, L["New game"]) end
end

-- One press of a key that toggles (keyboard and gamepad may both report it): at most every 0.2 s.
local function once(key)
	if toggleAt[key] and clock - toggleAt[key] < 0.2 then return false end
	toggleAt[key] = clock
	return true
end

-- A key the game uses: true. Any other key goes on to WoW (Enter and / open the chat, and so on).
local function keyDown(key)
	local move = MOVE[key]
	if move then held[move] = key; return true end
	if key == "P" or key == "PADFORWARD" then
		if once("pause") then togglePause() end
	elseif key == "E" or key == "PAD2" then
		if once("shop") then toggleShop() end
	elseif key == "ESCAPE" or key == "PADRSHOULDER" then
		Driller.Close(true)
		return true
	elseif ITEM_KEYS[key] then
		D.Use(ITEM_KEYS[key])
	else
		return false
	end
	flushEvents()
	render()
	return true
end

local function keyUp(key)
	local move = MOVE[key]
	if move and held[move] == key then held[move] = nil end
end

---------------------------------------------------------------------------
-- The window
---------------------------------------------------------------------------

local function build()
	local W, Theme = ns.Widgets, ns.Theme
	local f = CreateFrame("Frame", "PolestarDrillerFrame", ns.UIParent or UIParent)
	f:SetSize(FRAME_W, FRAME_H)
	f:SetFrameStrata("DIALOG")
	f:SetToplevel(true)
	f:SetClampedToScreen(true)
	f:SetMovable(true)
	f:EnableMouse(true)
	f:EnableKeyboard(true)
	if f.EnableGamePadButton then f:EnableGamePadButton(true) end
	f:Hide()
	f.psBgAlpha = 1
	f:SetScale(Driller.Scale())
	f:EnableMouseWheel(true)
	f:SetScript("OnMouseWheel", function(_, delta)
		if IsControlKeyDown and IsControlKeyDown() then Driller.SetScale(Driller.Scale() + delta * 0.1) end
	end)
	f.psTitle = Driller.title -- the title a skin with a title bar shows (else "Polestar")
	Theme.Skin(f, "window")
	-- A solid back under the theme's, so the world never shows through the game.
	local back = f:CreateTexture(nil, "BACKGROUND", nil, -8)
	back:SetPoint("TOPLEFT", f, "TOPLEFT", 4, -4)
	back:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -4, 4)
	back:SetColorTexture(0.06, 0.06, 0.08, 1)

	local header = CreateFrame("Frame", nil, f)
	header:SetPoint("TOPLEFT", f, "TOPLEFT", 2, -2)
	header:SetPoint("TOPRIGHT", f, "TOPRIGHT", -40, -2)
	header:SetHeight(40)
	ns.DragWindow(header, f)
	local title = W.Text(f, "title", "title")
	title:SetPoint("TOPLEFT", f, "TOPLEFT", PADX, -10)
	title:SetText(Driller.title)
	local close = W.IconButton(f, "close", 22, L["Close"], function() Driller.Close(true) end)
	close:SetPoint("TOPRIGHT", f, "TOPRIGHT", -10, -9)
	-- Start over: the first click asks, the second (within 4 seconds) starts a new claim.
	local restart = W.Button(f, L["Start over"], function(self)
		if not restartArmedAt or clock - restartArmedAt > 4 then
			restartArmedAt = clock
			W.SetButtonText(self, L["Really? Click again"])
			return
		end
		restartArmedAt = nil
		W.SetButtonText(self, L["Start over"])
		D.New()
		D.CloseShop()
		D.SetPaused(false)
		flushEvents()
		lastVersion, camState = nil, nil
		render()
	end, { height = 22, width = 150 })
	restart:SetPoint("RIGHT", close, "LEFT", -10, 0)
	f.Restart = restart

	view = CreateFrame("Frame", nil, f)
	view:SetSize(VIEW_W, VIEW_H)
	view:SetPoint("TOPLEFT", f, "TOPLEFT", PADX, -TOP)
	if view.SetClipsChildren then view:SetClipsChildren(true) end
	canvas = CreateFrame("Frame", nil, view)
	canvas:SetSize((VW + 1) * CELL, (VH + 1) * CELL)
	cells = {}
	for j = 0, VH do
		cells[j] = {}
		for i = 0, VW do
			local holder = {}
			local base = canvas:CreateTexture(nil, "BACKGROUND")
			base:SetSize(CELL, CELL)
			base:SetPoint("TOPLEFT", canvas, "TOPLEFT", i * CELL, -j * CELL)
			holder.base = base
			holder.d1 = canvas:CreateTexture(nil, "ARTWORK", nil, 1)
			holder.d2 = canvas:CreateTexture(nil, "ARTWORK", nil, 3)
			holder.d3 = canvas:CreateTexture(nil, "ARTWORK", nil, 2)
			holder.d4 = canvas:CreateTexture(nil, "BORDER", nil, 1)
			holder.d1.cell, holder.d2.cell, holder.d3.cell, holder.d4.cell = base, base, base, base
			cells[j][i] = holder
		end
	end

	-- Over the cells: clouds and the sun in the sky, then the deep's dimming.
	local skyLayer = CreateFrame("Frame", nil, view)
	skyLayer:SetAllPoints(view)
	skyLayer:SetFrameLevel(canvas:GetFrameLevel() + 1)
	sky = { clouds = {} }
	local halo = skyLayer:CreateTexture(nil, "BACKGROUND")
	halo:SetColorTexture(1, 0.95, 0.6, 0.25)
	halo:SetSize(30, 30)
	sky.sun = CreateFrame("Frame", nil, skyLayer)
	sky.sun:SetSize(30, 30)
	halo:SetAllPoints(sky.sun)
	local sun = sky.sun:CreateTexture(nil, "ARTWORK")
	sun:SetColorTexture(1, 0.92, 0.45, 1)
	sun:SetSize(16, 16)
	sun:SetPoint("CENTER", sky.sun, "CENTER")
	local CLOUDS = { { 1, 0.5, 0.35 }, { 9, 1.6, 0.22 }, { 15, 0.3, 0.3 }, { 21, 1.2, 0.18 } }
	for _, c in ipairs(CLOUDS) do
		local f = CreateFrame("Frame", nil, skyLayer)
		f:SetSize(60, 20)
		for _, p in ipairs({ { 0, 8, 44, 10 }, { 8, 2, 22, 10 }, { 22, 0, 16, 12 } }) do
			local t = f:CreateTexture(nil, "ARTWORK")
			t:SetColorTexture(1, 1, 1, 0.85)
			t:SetPoint("TOPLEFT", f, "TOPLEFT", p[1], -p[2])
			t:SetSize(p[3], p[4])
		end
		local s = f:CreateTexture(nil, "BORDER")
		s:SetColorTexture(0.82, 0.88, 0.95, 0.85)
		s:SetPoint("TOPLEFT", f, "TOPLEFT", 2, -16)
		s:SetSize(40, 3)
		sky.clouds[#sky.clouds + 1] = { f = f, x = c[1], y = c[2], speed = c[3] }
	end
	local darkLayer = CreateFrame("Frame", nil, view)
	darkLayer:SetAllPoints(view)
	darkLayer:SetFrameLevel(canvas:GetFrameLevel() + 2)
	dark = darkLayer:CreateTexture(nil, "ARTWORK")
	dark:SetAllPoints(view)
	dark:SetColorTexture(0.02, 0.01, 0.03, 1)
	dark:SetAlpha(0)

	local top = CreateFrame("Frame", nil, view)
	top:SetAllPoints(view)
	top:SetFrameLevel(canvas:GetFrameLevel() + 5)
	sign = W.Text(top, "label", "text")
	sign:SetText(L["Station"])
	Theme.SetShadow(sign, true)

	rig = CreateFrame("Frame", nil, top)
	rig:SetSize(SIZE * CELL, SIZE * CELL)
	local function tex(layer, sub, r, g, b, a)
		local t = rig:CreateTexture(nil, layer, nil, sub)
		t:SetColorTexture(r, g, b, a or 1)
		return t
	end
	-- The lamp's beam (under everything), the body with its light top edge and shaded bottom, the
	-- cabin with a window and its glint, the exhaust pipe, the tracks with their links, the drill bit.
	rig.Beam = tex("BACKGROUND", 0, 1, 0.95, 0.7, 0.22)
	rig.Beam:SetSize(40, 10)
	rig.Body = tex("ARTWORK", 1, 0.95, 0.72, 0.18)
	rig.Body:SetPoint("TOPLEFT", rig, "TOPLEFT", 0, -5)
	rig.Body:SetPoint("BOTTOMRIGHT", rig, "BOTTOMRIGHT", 0, 4)
	local edge = tex("ARTWORK", 2, 1, 0.9, 0.5)
	edge:SetPoint("TOPLEFT", rig.Body, "TOPLEFT")
	edge:SetPoint("TOPRIGHT", rig.Body, "TOPRIGHT")
	edge:SetHeight(1)
	local under = tex("ARTWORK", 2, 0.7, 0.45, 0.08)
	under:SetPoint("BOTTOMLEFT", rig.Body, "BOTTOMLEFT")
	under:SetPoint("BOTTOMRIGHT", rig.Body, "BOTTOMRIGHT")
	under:SetHeight(2)
	local stripe = tex("ARTWORK", 3, 0.2, 0.18, 0.16)
	stripe:SetPoint("LEFT", rig.Body, "LEFT", 3, -1)
	stripe:SetSize(10, 1)
	rig.Cabin = CreateFrame("Frame", nil, rig)
	rig.Cabin:SetSize(8, 7)
	local cab = rig.Cabin:CreateTexture(nil, "ARTWORK", nil, 3)
	cab:SetColorTexture(0.16, 0.18, 0.22, 1)
	cab:SetAllPoints(rig.Cabin)
	local glass = rig.Cabin:CreateTexture(nil, "ARTWORK", nil, 4)
	glass:SetColorTexture(0.5, 0.82, 1, 1)
	glass:SetPoint("TOPLEFT", rig.Cabin, "TOPLEFT", 1, -1)
	glass:SetSize(6, 4)
	local glint = rig.Cabin:CreateTexture(nil, "ARTWORK", nil, 5)
	glint:SetColorTexture(1, 1, 1, 0.9)
	glint:SetPoint("TOPLEFT", glass, "TOPLEFT", 1, 0)
	glint:SetSize(2, 1)
	rig.Pipe = tex("ARTWORK", 0, 0.35, 0.35, 0.38)
	rig.Pipe:SetSize(2, 4)
	rig.Lamp = tex("ARTWORK", 4, 1, 0.95, 0.6)
	rig.Lamp:SetSize(2, 2)
	local tracks = tex("ARTWORK", 2, 0.16, 0.16, 0.18)
	tracks:SetPoint("BOTTOMLEFT", rig, "BOTTOMLEFT", 0, 0)
	tracks:SetPoint("BOTTOMRIGHT", rig, "BOTTOMRIGHT", 0, 0)
	tracks:SetHeight(4)
	rig.Links = {}
	for i = 1, 4 do
		local t = tex("ARTWORK", 3, 0.42, 0.42, 0.45)
		t:SetSize(2, 2)
		rig.Links[i] = t
	end
	rig.Bit = {}
	for i = 1, 5 do rig.Bit[i] = tex("ARTWORK", 0, 0.7, 0.7, 0.75) end
	rig.Flame = tex("ARTWORK", 0, 1, 0.5, 0.1)
	rig.Flame:SetPoint("TOP", rig, "BOTTOM", 0, 1)
	rig.FlameCore = tex("ARTWORK", 1, 1, 0.9, 0.45)
	rig.FlameCore:SetPoint("TOP", rig, "BOTTOM", 0, 1)

	-- Particles and floating words over the driller; a flash over everything in the view.
	local fxl = CreateFrame("Frame", nil, view)
	fxl:SetAllPoints(view)
	fxl:SetFrameLevel(top:GetFrameLevel() + 1)
	fx.layer = fxl
	flash = fxl:CreateTexture(nil, "OVERLAY")
	flash:SetAllPoints(view)
	flash:SetColorTexture(1, 1, 1, 1)
	flash:Hide()

	hint = W.Text(top, "label", "text")
	hint:SetPoint("TOP", view, "TOP", 0, -8)
	hint:SetText(L["Press E to enter the station"])
	Theme.SetShadow(hint, true)

	pauseCover = CreateFrame("Frame", nil, view)
	pauseCover:SetAllPoints(view)
	pauseCover:SetFrameLevel(top:GetFrameLevel() + 5)
	pauseCover:EnableMouse(true)
	W.Color(W.Fill(pauseCover, "panel"), "panel", 0.82)
	local paused = W.Text(pauseCover, "display", "title")
	paused:SetPoint("BOTTOM", pauseCover, "CENTER", 0, 62)
	paused:SetText(L["Paused"])
	local resume = W.Button(pauseCover, L["Resume (P)"], function() togglePause(); render() end, { primary = true, height = 26 })
	resume:SetPoint("TOP", pauseCover, "CENTER", 0, 50)
	f.NewGame = W.Button(pauseCover, L["New game"], function(self)
		if not self.armed then
			self.armed = true
			W.SetButtonText(self, L["Really? Click again"])
			return
		end
		self.armed = nil
		W.SetButtonText(self, L["New game"])
		D.New()
		flushEvents()
		lastVersion = nil
		render()
	end, { height = 24 })
	f.NewGame:SetPoint("TOP", resume, "BOTTOM", 0, -10)
	local tow = W.Button(pauseCover, L["Stuck? Call the rescue team"], function()
		D.CallRescue()
		flushEvents()
		render()
	end, { height = 24 })
	tow:SetPoint("TOP", f.NewGame, "BOTTOM", 0, -6)
	f.Tow = tow
	local story = W.Text(pauseCover, "note", "textDim")
	story:SetPoint("TOP", tow, "BOTTOM", 0, -12)
	story:SetWidth(VIEW_W - 40)
	story:SetWordWrap(true)
	story:SetJustifyH("CENTER")
	story:SetText(L["Deep under the claim lies the Ember Heart. Dig down, sell your ore at the station, upgrade your driller and bring the heart up."])

	shop = buildShop(W)

	-- The panel right of the view: readouts, items and keys, each a line of its own.
	local function text(role, color, x, y, width, justify)
		local t = W.Text(f, role, color)
		t:SetPoint("TOPLEFT", f, "TOPLEFT", x, -y)
		if width then t:SetWidth(width) end
		t:SetJustifyH(justify or "LEFT")
		t:SetWordWrap(false)
		return t
	end
	local function head(label, y)
		local t = text("label", "accent", SIDE_X, y, SIDE_W)
		t:SetText(label)
		local line = f:CreateTexture(nil, "ARTWORK")
		line:SetColorTexture(1, 1, 1, 0.12)
		line:SetHeight(1)
		line:SetPoint("TOPLEFT", f, "TOPLEFT", SIDE_X, -(y + 17))
		line:SetWidth(SIDE_W)
	end
	-- A line: its label on the left, its value on the right.
	local function row(label, y, role, color)
		local l = text("note", "textDim", SIDE_X, y, SIDE_W * 0.6)
		l:SetText(label)
		return text(role or "note", color or "text", SIDE_X + SIDE_W * 0.4, y, SIDE_W * 0.6, "RIGHT")
	end
	local LABEL_W = 56
	local function makeBar(label, y)
		local l = text("note", "textDim", SIDE_X, y, LABEL_W)
		l:SetText(label)
		local b = { width = SIDE_W - LABEL_W }
		local track = f:CreateTexture(nil, "ARTWORK")
		track:SetColorTexture(0.1, 0.1, 0.12, 0.9)
		track:SetSize(b.width, 14)
		track:SetPoint("TOPLEFT", f, "TOPLEFT", SIDE_X + LABEL_W, -(y - 1))
		b.Fill = f:CreateTexture(nil, "ARTWORK", nil, 1)
		b.Fill:SetPoint("TOPLEFT", track, "TOPLEFT")
		b.Fill:SetHeight(14)
		b.Text = W.Text(f, "note", "text")
		b.Text:SetPoint("CENTER", track, "CENTER")
		b.Text:SetWordWrap(false)
		Theme.SetShadow(b.Text, true)
		return b
	end

	local y = TOP
	head(L["Keys"], y)
	local KEYS = {
		{ L["Arrows / WASD"], L["drive, drill"] },
		{ L["Up / W / Space"], L["thrust"] },
		{ "E", L["station"] },
		{ "P", L["pause"] },
		{ "Esc", L["close"] },
		{ L["Ctrl + wheel"], L["window size"] },
	}
	for i, k in ipairs(KEYS) do
		local ly = y + 24 + (i - 1) * 15
		local key = text("note", "accent", SIDE_X, ly, 146)
		key:SetText(k[1])
		local what = text("note", "textDim", SIDE_X + 150, ly, SIDE_W - 150)
		what:SetText(k[2])
	end
	y = y + 24 + 6 * 15 + 12
	head(L["Claim"], y)
	hud.Depth = row(L["Depth"], y + 24, "body", "text")
	hud.Best = row(L["Record"], y + 42)
	hud.Money = row(L["Coins"], y + 58, "body", "accent")
	y = y + 86
	head(L["Driller"], y)
	hud.Fuel = makeBar(L["Fuel"], y + 25)
	hud.Hull = makeBar(L["Hull"], y + 45)
	hud.Cargo = makeBar(L["Cargo"], y + 65)
	hud.CargoValue = text("note", "textDim", SIDE_X + LABEL_W, y + 83, SIDE_W - LABEL_W)
	y = y + 108
	head(L["Items"], y)
	hud.ItemCount = {}
	for i, it in ipairs(D.ITEMS) do
		local ly = y + 24 + (i - 1) * 16
		local key = text("note", "accent", SIDE_X, ly, 16)
		key:SetText(tostring(it.key))
		local name = text("note", "text", SIDE_X + 18, ly, SIDE_W - 60)
		name:SetText(tr(it.name))
		hud.ItemCount[it.id] = text("note", "text", SIDE_X + SIDE_W - 40, ly, 40, "RIGHT")
	end

	-- The message line under the view.
	hud.Message = text("body", "accent", PADX, TOP + VIEW_H + 9, FRAME_W - 2 * PADX, "LEFT")

	f:SetScript("OnKeyDown", function(self, key)
		local used = keyDown(key)
		-- Out of combat only (the window is closed in a fight anyway): the call is protected there.
		if self.SetPropagateKeyboardInput and not (InCombatLockdown and InCombatLockdown()) then
			pcall(self.SetPropagateKeyboardInput, self, not used)
		end
	end)
	f:SetScript("OnKeyUp", function(_, key) keyUp(key) end)
	f:SetScript("OnGamePadButtonDown", function(_, key) keyDown(key) end)
	f:SetScript("OnGamePadButtonUp", function(_, key) keyUp(key) end)
	f:SetScript("OnUpdate", function(_, dt)
		clock = clock + dt
		frameDt = min(0.1, dt)
		if D.Tick(dt, held) then flushEvents() end
		pcall(emitters, dt, D.Run())
		render()
	end)
	f:SetScript("OnHide", function(self)
		held = {}
		Driller.SavePosition()
		D.Save()
	end)
	if ns.Gamepad and ns.Gamepad.Register then
		ns.Gamepad.Register(f, {
			rows = function() return {} end,
			key = function(key) keyDown(key); return true end,
			back = function() Driller.Close(true) end,
		})
	end
	return f
end

-- Where the window is: its centre as a share of the screen (0..1 across and up), so a new size,
-- a new scale or another screen never puts it off the edge. Anything else saved: the middle.
function Driller.SavePosition()
	if not frame then return end
	local cx, cy = frame:GetCenter()
	local s, w, h = frame:GetEffectiveScale(), UIParent:GetWidth(), UIParent:GetHeight()
	local us = UIParent:GetEffectiveScale()
	if not (cx and cy and s and w and h and w > 0 and h > 0 and us and us > 0) then return end
	D.db.pos = { "share", cx * s / us / w, cy * s / us / h }
end

local function placeWindow()
	local pos = D.db.pos
	local fx, fy = 0.5, 0.52
	if type(pos) == "table" and pos[1] == "share" then
		local x, y = tonumber(pos[2]), tonumber(pos[3])
		if x and y and x >= 0 and x <= 1 and y >= 0 and y <= 1 then fx, fy = x, y end
	end
	local s, us = frame:GetEffectiveScale(), UIParent:GetEffectiveScale()
	local w, h = UIParent:GetWidth(), UIParent:GetHeight()
	frame:ClearAllPoints()
	if not (s and us and s > 0 and w and h) then
		frame:SetPoint("CENTER", UIParent, "CENTER")
		return
	end
	-- Kept whole on the screen.
	local k = s / us
	local halfW, halfH = FRAME_W * k / 2, FRAME_H * k / 2
	local x = max(halfW, min(w - halfW, fx * w))
	local y = max(halfH, min(h - halfH, fy * h))
	frame:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x / k, y / k)
end

function Driller.Scale()
	local s = tonumber(D.db.scale) or SCALE_DEFAULT
	return max(SCALE_MIN, min(SCALE_MAX, s))
end

-- The window keeps its centre where it was as it grows or shrinks.
function Driller.SetScale(s)
	s = max(SCALE_MIN, min(SCALE_MAX, floor((tonumber(s) or SCALE_DEFAULT) * 10 + 0.5) / 10))
	D.db.scale = s
	if not frame then return s end
	Driller.SavePosition()
	frame:SetScale(s)
	placeWindow()
	return s
end

function Driller.IsOpen() return frame and frame:IsShown() or false end

-- Polestar's Arcade (Maps/Arcade.lua) puts another game away before it opens this one, and this one
-- away before a landing.
function Driller.Open()
	if ns.Compat.InCombat() then return false end
	if Driller.IsOpen() then return true end
	if not frame then frame = build() end
	placeWindow()
	D.Run()
	lastVersion = nil
	camState = nil
	frame:Show()
	flushEvents()
	render()
	return Driller.IsOpen()
end

-- saveAndPause: the run is paused (P goes on) and written to the saved variables.
function Driller.Close(saveAndPause)
	if not Driller.IsOpen() then return false end
	local r = D.Run()
	if saveAndPause then
		D.CloseShop()
		r.paused = true
	end
	frame:Hide()
	return D.Save()
end

-- A fight with the window open (on the ground as on a flight): the run is saved and paused and the
-- keys are the character's again.
ns.RegisterEvent("PLAYER_REGEN_DISABLED", function()
	if not Driller.IsOpen() then return end
	Driller.Close(true)
	ns.Print(L["Deep Driller is saved and paused for the fight: type %s to continue."]:format(Driller.command))
end)

ns.Arcade.Register("driller", Driller)
