-- Deep Driller by hologramm0220, a digging game in Polestar Arcade (games/driller).
-- GPL-3.0-only: see CREDITS.md.
-- The rules, with no frames: a world of cells, the drill's physics, the station's shop and the saved run.
-- Positions are in cells (x right, y down), the drill a box SIZE cells wide whose top left is (x, y).
-- Rows 0 .. SKY-1 are sky; the ground starts at row SKY. The run is account-wide, like Tetris's.
local ADDON = ...

local D = {}
PolestarDriller = D

local floor, ceil, min, max, random = math.floor, math.ceil, math.min, math.max, math.random

local W, H, SKY = 24, 320, 5
local SIZE = 0.8
local GRAVITY = 20
local MAX_FALL, MAX_RISE = 16, 7
local SAFE_FALL = 11    -- landing faster than this hurts
local METERS = 5        -- one cell is 5 m deep
D.W, D.H, D.SKY, D.SIZE, D.METERS = W, H, SKY, SIZE, METERS

-- Tiles.
local AIR, DIRT, GRANITE, LAVA, GAS = 0, 1, 3, 4, 5
local CORE, BASE, ROOF, PAD = 19, 20, 21, 22
D.T = { AIR = AIR, DIRT = DIRT, GRANITE = GRANITE, LAVA = LAVA, GAS = GAS, CORE = CORE, BASE = BASE, ROOF = ROOF, PAD = PAD }
D.BASE_X1, D.BASE_X2 = 2, 5   -- the station's columns
D.START_X = 8

-- Ores: tile id 10 .. 18, then the Ember Heart (CORE) at the bottom. min: the depth in cells they start at.
local ORES = {
	[10] = { name = "Coal", value = 15, min = 0, color = { 0.12, 0.12, 0.13 }, shine = { 0.4, 0.4, 0.42 } },
	[11] = { name = "Copper", value = 35, min = 8, color = { 0.85, 0.45, 0.2 }, shine = { 1, 0.7, 0.45 } },
	[12] = { name = "Tin", value = 60, min = 22, color = { 0.66, 0.7, 0.72 }, shine = { 0.92, 0.95, 0.97 } },
	[13] = { name = "Iron", value = 100, min = 40, color = { 0.55, 0.3, 0.25 }, shine = { 0.8, 0.55, 0.5 } },
	[14] = { name = "Silver", value = 180, min = 65, color = { 0.82, 0.84, 0.9 }, shine = { 1, 1, 1 } },
	[15] = { name = "Gold", value = 320, min = 95, color = { 0.95, 0.75, 0.15 }, shine = { 1, 0.95, 0.6 } },
	[16] = { name = "Moonstone", value = 600, min = 135, color = { 0.55, 0.75, 0.95 }, shine = { 0.9, 0.97, 1 } },
	[17] = { name = "Star sapphire", value = 1100, min = 180, color = { 0.2, 0.3, 0.95 }, shine = { 0.65, 0.75, 1 } },
	[18] = { name = "Dragon glass", value = 2200, min = 230, color = { 0.2, 0.85, 0.45 }, shine = { 0.75, 1, 0.8 } },
	[CORE] = { name = "Ember Heart", value = 40000, min = H, color = { 1, 0.35, 0.1 }, shine = { 1, 0.9, 0.5 } },
}
D.ORES = ORES

-- Upgrades: level 1 .. 6, value[level], price[level] buys the next level.
local UPGRADES = {
	{ id = "drill", name = "Drill", value = { 1, 1.6, 2.4, 3.5, 5, 7 }, price = { 400, 1200, 3500, 9000, 22000 } },
	{ id = "hull", name = "Hull", value = { 10, 18, 30, 48, 75, 110 }, price = { 350, 1000, 3000, 8000, 20000 } },
	{ id = "tank", name = "Fuel tank", value = { 12, 18, 28, 42, 60, 85 }, price = { 300, 900, 2600, 7000, 17000 } },
	{ id = "cargo", name = "Cargo bay", value = { 8, 13, 20, 30, 44, 60 }, price = { 250, 800, 2400, 6500, 16000 } },
	{ id = "engine", name = "Thruster", value = { 30, 36, 43, 51, 60, 70 }, price = { 300, 1000, 3000, 8000, 19000 } },
}
local UPGRADE = {}
for _, u in ipairs(UPGRADES) do UPGRADE[u.id] = u end
D.UPGRADES, D.UPGRADE = UPGRADES, UPGRADE

-- Items, used with the keys 1 .. 4.
local ITEMS = {
	{ id = "recall", name = "Recall rune", price = 1500 },
	{ id = "repair", name = "Repair kit", price = 700, amount = 25 },
	{ id = "fuel", name = "Fuel can", price = 400, amount = 20 },
	{ id = "dynamite", name = "Blasting charge", price = 900 },
}
local ITEM = {}
for i, it in ipairs(ITEMS) do it.key = i; ITEM[it.id] = it end
D.ITEMS, D.ITEM = ITEMS, ITEM

local FUEL_PRICE, REPAIR_PRICE = 3, 6
D.FUEL_PRICE, D.REPAIR_PRICE = FUEL_PRICE, REPAIR_PRICE

---------------------------------------------------------------------------
-- The saved run
---------------------------------------------------------------------------

local db = type(Polestar_DrillerDB) == "table" and Polestar_DrillerDB or {}
Polestar_DrillerDB = db
D.db = db

local run, grid -- the run (saved as it is, but for the grid) and its grid: grid[y][x], 0-based

local function encodeRows()
	local rows = {}
	for y = 0, H - 1 do
		local row, out = grid[y], {}
		for x = 0, W - 1 do out[x + 1] = string.char(48 + row[x]) end
		rows[y + 1] = table.concat(out)
	end
	return rows
end

local function decodeRows(rows)
	if type(rows) ~= "table" or #rows ~= H then return nil end
	local g = {}
	for y = 0, H - 1 do
		local s = rows[y + 1]
		if type(s) ~= "string" or #s ~= W then return nil end
		local row = {}
		for x = 0, W - 1 do row[x] = s:byte(x + 1) - 48 end
		g[y] = row
	end
	return g
end

local function fixDB()
	db.best = tonumber(db.best) or 0
	db.cores = tonumber(db.cores) or 0
end
fixDB()

local loader = CreateFrame("Frame")
loader:RegisterEvent("ADDON_LOADED")
loader:RegisterEvent("PLAYER_LOGOUT")
loader:SetScript("OnEvent", function(_, event, name)
	if event == "PLAYER_LOGOUT" then
		D.Save()
		return
	end
	if name ~= ADDON then return end
	if type(Polestar_DrillerDB) ~= "table" then Polestar_DrillerDB = {} end
	db = Polestar_DrillerDB
	D.db = db
	fixDB()
	run, grid = nil, nil
	loader:UnregisterEvent("ADDON_LOADED")
end)

---------------------------------------------------------------------------
-- The world
---------------------------------------------------------------------------

local function chance(p) return random() < p end

-- An ore for a cell `depth` cells under the ground: the newest ores there are the likeliest.
local function pickOre(depth)
	local total, weights = 0, {}
	for id = 10, 18 do
		local o = ORES[id]
		if depth >= o.min then
			local w = 1 / (1 + (depth - o.min) / 45)
			weights[id] = w
			total = total + w
		end
	end
	local roll = random() * total
	for id = 10, 18 do
		local w = weights[id]
		if w then
			roll = roll - w
			if roll <= 0 then return id end
		end
	end
	return 10
end

local function generate()
	local g = {}
	for y = 0, H - 1 do
		local row = {}
		local depth = y - SKY
		for x = 0, W - 1 do
			local t = AIR
			if y >= SKY then
				t = DIRT
				if depth >= 2 then
					if depth > 15 and chance(min(0.1, 0.02 + depth / 3000)) then
						t = GRANITE
					elseif depth > 40 and chance(min(0.07, 0.008 + depth / 4500)) then
						t = LAVA
					elseif depth > 70 and chance(min(0.05, 0.004 + depth / 7000)) then
						t = GAS
					elseif depth > 25 and chance(0.02) then
						t = AIR -- a cave
					elseif chance(0.11 + min(0.07, depth / 2500)) then
						t = pickOre(depth)
					end
				elseif depth >= 1 and chance(0.08) then
					t = 10
				end
			end
			row[x] = t
		end
		g[y] = row
	end
	-- The station on its pad.
	for x = D.BASE_X1, D.BASE_X2 do
		g[SKY - 2][x], g[SKY - 1][x], g[SKY][x] = ROOF, BASE, PAD
	end
	-- Under the start the first cells are plain ground.
	for y = SKY, SKY + 2 do g[y][D.START_X] = DIRT end
	-- The bottom: bedrock, and a chamber of lava round the Ember Heart.
	for x = 0, W - 1 do g[H - 1][x], g[H - 2][x] = GRANITE, GRANITE end
	local cx = random(4, W - 5)
	local cy = H - 5
	for y = cy - 1, cy + 1 do
		for x = cx - 2, cx + 2 do g[y][x] = LAVA end
	end
	g[cy][cx] = CORE
	g[cy - 1][cx] = DIRT
	return g
end

local function tile(x, y)
	if x < 0 or x >= W or y >= H then return GRANITE end
	if y < 0 then return AIR end
	return grid[y][x]
end
D.Tile = tile

local function solid(t) return t ~= AIR and t ~= BASE and t ~= ROOF end
local function drillable(t) return solid(t) and t ~= GRANITE and t ~= PAD end
D.Solid, D.Drillable = solid, drillable

-- Seconds to drill a tile at row y with the drill at power `power`.
function D.DrillTime(t, y, power)
	local depth = max(0, y - SKY)
	local hard = 1 + depth / 90
	if ORES[t] then hard = hard + 0.15 * (t - 9) end
	if t == CORE then hard = hard + 3 end
	return 0.32 * hard / power
end

---------------------------------------------------------------------------
-- The run
---------------------------------------------------------------------------

local events = {}
local function say(key, a, b)
	events[#events + 1] = { key, a, b }
end
-- The messages since the last call: { { key, arg, arg }, ... }.
function D.Events()
	local out = events
	events = {}
	return out
end

local function value(id) return UPGRADE[id].value[run.levels[id]] end
D.Value = function(id) return run and value(id) end

local function dirty() run.version = (run.version or 0) + 1 end

local function home()
	run.x, run.y = D.BASE_X1 + 2 + (1 - SIZE) / 2, SKY - SIZE -- on the station's pad
	run.vx, run.vy = 0, 0
	run.drill = nil
	run.facing = 1
end

function D.New()
	grid = generate()
	run = {
		money = 50, fuel = UPGRADE.tank.value[1], hull = UPGRADE.hull.value[1],
		levels = { drill = 1, hull = 1, tank = 1, cargo = 1, engine = 1 },
		items = { recall = 0, repair = 0, fuel = 0, dynamite = 0 },
		cargo = {}, load = 0, deepest = 0, time = 0, paused = false,
	}
	home()
	dirty()
	db.run = run
	say("NEW")
	return run
end

-- The run, loaded from the saved variables the first time (a fresh one when there is none).
function D.Run()
	if run then return run end
	local saved = db.run
	if type(saved) == "table" and type(saved.levels) == "table" then
		local g = decodeRows(saved.rows)
		if g then
			grid, run = g, saved
			run.rows = nil
			run.drill = nil
			run.paused = true
			run.cargo = type(run.cargo) == "table" and run.cargo or {}
			run.items = type(run.items) == "table" and run.items or {}
			for _, it in ipairs(ITEMS) do run.items[it.id] = tonumber(run.items[it.id]) or 0 end
			for _, u in ipairs(UPGRADES) do
				local l = tonumber(run.levels[u.id]) or 1
				run.levels[u.id] = max(1, min(#u.value, l))
			end
			dirty()
			return run
		end
	end
	return D.New()
end

-- Writes the grid into the saved run (the rest of the run is saved as it is).
function D.Save()
	if not (run and grid) then return false end
	run.rows = encodeRows()
	db.run = run
	return true
end

function D.SetPaused(paused)
	local r = D.Run()
	r.paused = paused and true or false
end

function D.Depth(y)
	return max(0, floor(((y or run.y) + SIZE - SKY) * METERS + 0.5))
end

function D.AtStation()
	if not run then return false end
	local cx = floor(run.x + SIZE / 2)
	return cx >= D.BASE_X1 and cx <= D.BASE_X2 and run.y + SIZE >= SKY - 0.05 and run.y < SKY
end

function D.CargoValue()
	local total = 0
	for id, n in pairs(run.cargo) do
		if ORES[id] then total = total + ORES[id].value * n end
	end
	return total
end

-- Hurt the hull; at 0 the drill is wrecked.
local rescue
local function hurt(amount, why)
	if amount <= 0 then return false end
	run.hull = max(0, run.hull - amount)
	say("HURT", why, amount)
	if run.hull <= 0 then
		rescue("wreck")
		return true
	end
	return false
end

-- Wrecked or out of fuel: the rescue team brings the drill to the station, for a fee.
function rescue(why)
	local fee = min(run.money, max(why == "wreck" and 100 or 50, floor(run.money * 0.1)))
	run.money = run.money - fee
	if why == "wreck" then
		-- The cargo is lost; the Ember Heart sinks back to where it lay, so the claim can still be won.
		local at = run.heartAt
		if run.cargo[CORE] and type(at) == "table" and grid[at[2]] and grid[at[2]][at[1]] then
			grid[at[2]][at[1]] = CORE
			dirty()
		end
		run.heartAt = nil
		run.cargo, run.load = {}, 0
		run.lowSaid = nil
		run.hull = max(1, floor(value("hull") * 0.5))
		run.fuel = max(run.fuel, value("tank") * 0.3)
	elseif why == "fuel" then
		run.fuel = value("tank") * 0.3
	end
	home()
	say(why == "wreck" and "WRECKED" or why == "fuel" and "TOWED" or "CALLED", fee)
end

local function collect(t, x, y)
	if t == CORE then
		run.cargo[CORE] = (run.cargo[CORE] or 0) + 1
		run.heartAt = { x, y } -- where it lay: a wreck puts it back there
		db.cores = db.cores + 1
		say("CORE")
		return
	end
	if run.load >= value("cargo") then
		say("FULL", t)
		return
	end
	run.cargo[t] = (run.cargo[t] or 0) + 1
	run.load = run.load + 1
	say("ORE", t)
end

-- Clears the cells round (cx, cy) in a radius of one; keeps bedrock at the edge, the pad and the heart.
local function blast(cx, cy, keepGranite)
	for y = cy - 1, cy + 1 do
		for x = cx - 1, cx + 1 do
			if x >= 0 and x < W and y >= SKY and y < H - 2 then
				local t = grid[y][x]
				if t ~= PAD and t ~= CORE and t ~= BASE and t ~= ROOF and not (keepGranite and t == GRANITE) then
					grid[y][x] = AIR
				end
			end
		end
	end
	dirty()
end

local function finishDrill()
	local d = run.drill
	run.drill = nil
	local t = grid[d.ty][d.tx]
	grid[d.ty][d.tx] = AIR
	run.x, run.y = d.ex, d.ey
	run.vx, run.vy = 0, 0
	dirty()
	if ORES[t] then
		collect(t, d.tx, d.ty)
	elseif t == LAVA then
		hurt(5 + floor((d.ty - SKY) / 25), "LAVA")
	elseif t == GAS then
		blast(d.tx, d.ty, true)
		hurt(7 + floor((d.ty - SKY) / 18), "GAS")
	end
end

local function startDrill(tx, ty, dir)
	local t = tile(tx, ty)
	if not drillable(t) then
		if t == GRANITE and not run.hardSaid then
			run.hardSaid = true
			say("GRANITE")
		end
		return false
	end
	run.hardSaid = nil
	run.drill = {
		tx = tx, ty = ty, dir = dir, t = 0, dur = D.DrillTime(t, ty, value("drill")),
		sx = run.x, sy = run.y, ex = tx + (1 - SIZE) / 2, ey = ty + 1 - SIZE,
	}
	return true
end

-- Moves the box along one axis, stopping at solid cells: blocked, speed at impact.
local EPS = 1e-4
local function moveX(dx)
	if dx == 0 then return false end
	local nx = run.x + dx
	local top, bottom = floor(run.y + EPS), floor(run.y + SIZE - EPS)
	if dx > 0 then
		local col = floor(nx + SIZE - EPS)
		for y = top, bottom do
			if solid(tile(col, y)) then run.x = col - SIZE; return true end
		end
	else
		local col = floor(nx + EPS)
		for y = top, bottom do
			if solid(tile(col, y)) then run.x = col + 1; return true end
		end
	end
	run.x = nx
	return false
end

local function moveY(dy)
	if dy == 0 then return false end
	local ny = run.y + dy
	local left, right = floor(run.x + EPS), floor(run.x + SIZE - EPS)
	if dy > 0 then
		local row = floor(ny + SIZE - EPS)
		for x = left, right do
			if solid(tile(x, row)) then run.y = row - SIZE; return true end
		end
	else
		local row = floor(ny + EPS)
		for x = left, right do
			if solid(tile(x, row)) then run.y = row + 1; return true end
		end
	end
	run.y = ny
	return false
end

local function grounded()
	local row = floor(run.y + SIZE + 0.02)
	if run.y + SIZE < row - 0.02 then return false end
	local left, right = floor(run.x + EPS), floor(run.x + SIZE - EPS)
	for x = left, right do
		if solid(tile(x, row)) then return true end
	end
	return false
end
D.Grounded = function() return run and grounded() end

local function burn(amount)
	run.fuel = run.fuel - amount
	if run.fuel <= 0 then
		run.fuel = 0
		rescue("fuel")
		return true
	end
	if not run.lowSaid and run.fuel < value("tank") * 0.2 then
		run.lowSaid = true
		say("LOWFUEL")
	elseif run.fuel >= value("tank") * 0.2 then
		run.lowSaid = nil
	end
	return false
end

local function step(dt, input)
	local d = run.drill
	if d then
		d.t = d.t + dt
		local f = min(1, d.t / d.dur)
		run.x = d.sx + (d.ex - d.sx) * f
		run.y = d.sy + (d.ey - d.sy) * f
		if burn(0.2 * dt) then return end
		if f >= 1 then finishDrill() end
		return
	end
	local dir = (input.right and 1 or 0) - (input.left and 1 or 0)
	if dir ~= 0 then run.facing = dir end
	local onGround = grounded()
	local maxH = 4.2 + 0.25 * (run.levels.engine - 1)
	local accel = onGround and 28 or 14
	local target = dir * maxH
	if run.vx < target then
		run.vx = min(target, run.vx + accel * dt)
	elseif run.vx > target then
		run.vx = max(target, run.vx - accel * dt)
	end
	run.vy = run.vy + GRAVITY * dt
	run.thrusting = input.up and true or false
	if input.up then run.vy = run.vy - value("engine") * dt end
	run.vy = max(-MAX_RISE, min(MAX_FALL, run.vy))
	-- The engine idles, runs harder moving and harder still with the thruster.
	local use = 0.035 + (dir ~= 0 and 0.06 or 0) + (input.up and 0.2 or 0)
	if burn(use * dt) then return end

	local blockedX = moveX(run.vx * dt)
	if blockedX then run.vx = 0 end
	local fall = run.vy
	if moveY(run.vy * dt) then
		run.vy = 0
		if fall > SAFE_FALL and hurt(floor((fall - SAFE_FALL) * 1.3 + 0.5), "FALL") then return end
	end
	if run.y < -2 then run.y, run.vy = -2, 0 end
	if run.drill then return end
	onGround = grounded()
	local cx, cy = floor(run.x + SIZE / 2), floor(run.y + SIZE / 2)
	if onGround and input.down and dir == 0 then
		local below = floor(run.y + SIZE + 0.02)
		if drillable(tile(cx, below)) then
			startDrill(cx, below, "down")
		elseif tile(cx, below) == GRANITE then
			startDrill(cx, below, "down") -- says so
		end
	elseif onGround and dir ~= 0 and blockedX then
		local side = dir > 0 and floor(run.x + SIZE + 0.02) or floor(run.x - 0.02)
		startDrill(side, cy, dir > 0 and "right" or "left")
	end
	local depth = D.Depth()
	if depth > run.deepest then run.deepest = depth end
	if depth > db.best then db.best = depth end
end

-- Advances the run by dt seconds with input { left, right, up, down }: true when anything moved.
function D.Tick(dt, input)
	local r = D.Run()
	if r.paused or r.shop then return false end
	dt = min(dt, 0.1)
	r.time = (r.time or 0) + dt
	local steps = ceil(dt / 0.02)
	local h = dt / steps
	for _ = 1, steps do step(h, input) end
	return true
end

---------------------------------------------------------------------------
-- The station and the items
---------------------------------------------------------------------------

function D.OpenShop()
	if not D.AtStation() then return false end
	run.shop = true
	return true
end
function D.CloseShop() if run then run.shop = nil end end

function D.Sell()
	local total = D.CargoValue()
	if total <= 0 then return false end
	local heart = run.cargo[CORE]
	run.money = run.money + total
	run.cargo, run.load = {}, 0
	say("SOLD", total)
	-- Said last, so it is the line the window keeps.
	if heart then say("SOLDCORE"); run.heartAt = nil end
	return true
end

function D.RefuelCost() return ceil((value("tank") - run.fuel) * FUEL_PRICE) end
function D.RepairCost() return ceil((value("hull") - run.hull) * REPAIR_PRICE) end

function D.Refuel()
	local missing = value("tank") - run.fuel
	if missing <= 0.01 then return false end
	local liters = min(missing, run.money / FUEL_PRICE)
	if liters <= 0 then say("POOR"); return false end
	run.money = run.money - ceil(liters * FUEL_PRICE - 0.001)
	run.money = max(0, run.money)
	run.fuel = run.fuel + liters
	run.lowSaid = nil
	return true
end

function D.Repair()
	local missing = value("hull") - run.hull
	if missing <= 0 then return false end
	local points = min(missing, floor(run.money / REPAIR_PRICE))
	if points <= 0 then say("POOR"); return false end
	run.money = run.money - points * REPAIR_PRICE
	run.hull = run.hull + points
	return true
end

-- The price of the next level, or nil at the top.
function D.UpgradePrice(id)
	local u = UPGRADE[id]
	return u.price[run.levels[id]]
end

function D.Upgrade(id)
	local price = D.UpgradePrice(id)
	if not price then return false end
	if run.money < price then say("POOR"); return false end
	local oldTank, oldHull = value("tank"), value("hull")
	run.money = run.money - price
	run.levels[id] = run.levels[id] + 1
	-- A bigger tank or hull comes filled by what was added.
	if id == "tank" then run.fuel = run.fuel + value("tank") - oldTank end
	if id == "hull" then run.hull = run.hull + value("hull") - oldHull end
	say("UPGRADED", id, run.levels[id])
	return true
end

function D.Buy(id)
	local it = ITEM[id]
	if not it then return false end
	if run.money < it.price then say("POOR"); return false end
	run.money = run.money - it.price
	run.items[id] = run.items[id] + 1
	say("BOUGHT", id)
	return true
end

function D.Use(id)
	local r = D.Run()
	if r.paused or r.shop or (r.items[id] or 0) <= 0 then return false end
	if id == "recall" then
		home()
	elseif id == "repair" then
		if r.hull >= value("hull") then return false end
		r.hull = min(value("hull"), r.hull + ITEM.repair.amount)
	elseif id == "fuel" then
		if r.fuel >= value("tank") - 0.5 then return false end
		r.fuel = min(value("tank"), r.fuel + ITEM.fuel.amount)
		r.lowSaid = nil
	elseif id == "dynamite" then
		if r.y + SIZE < SKY + 0.5 then return false end
		r.drill = nil
		blast(floor(r.x + SIZE / 2), floor(r.y + SIZE / 2), false)
	else
		return false
	end
	r.items[id] = r.items[id] - 1
	say("USED", id)
	return true
end

-- Stuck: the rescue team tows the driller to the station for a fee; the cargo stays aboard.
function D.CallRescue()
	local r = D.Run()
	if r.shop or D.AtStation() then return false end
	r.paused = false
	rescue("called")
	return true
end

-- For the tests and the window: the grid (read only).
function D.Grid() return grid end
