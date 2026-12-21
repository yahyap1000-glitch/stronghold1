class_name BattleSim
extends RefCounted
## Real-time individual-soldier battle simulation.
##
## Data-oriented (structure-of-arrays, preallocated, no per-tick allocations):
##   * Spatial grid (counting sort) for neighbour / enemy queries
##   * Staggered AI: each soldier re-targets once every `stagger` ticks
##   * Staggered separation (soft collision) every `sep_stagger` ticks
##   * Group-level A* (AStarGrid2D) with line-of-sight shortcuts, throttled
##   * Pooled projectiles / VFX / corpses (fixed arrays, ring buffers)
## The simulation never reads the graphics profile except for `vfx_scale`, and
## NEVER changes the number of soldiers: army size is decided at setup only.

const ST_IDLE := 0
const ST_MOVE := 1
const ST_ATTACK := 2
const ST_DEAD := 3

const STANCE_HOLD := 0
const STANCE_ADVANCE := 1
const STANCE_CHARGE := 2

const MAX_TEAMS := 3
const SLOT_ARRIVE := 5.0
const SEP_STRENGTH := 70.0
const ARROW_SPEED := 430.0

# ------------------------------------------------------------------ world
var world_w: float = 2400.0
var world_h: float = 1600.0
var seed_value: int = 1
var rng := RandomNumberGenerator.new()

# ------------------------------------------------------------------ soldiers (SoA)
var cap: int = 0
var count: int = 0
var tick: int = 0
var time: float = 0.0

var px := PackedFloat32Array()
var py := PackedFloat32Array()
var vx := PackedFloat32Array()
var vy := PackedFloat32Array()
var hp := PackedFloat32Array()
var maxhp := PackedFloat32Array()
var dmg := PackedFloat32Array()
var rng_r := PackedFloat32Array()      # attack range
var spd := PackedFloat32Array()
var cdmax := PackedFloat32Array()
var armor := PackedFloat32Array()
var rad := PackedFloat32Array()
var cd := PackedFloat32Array()
var face := PackedFloat32Array()
var anim := PackedFloat32Array()
var swing := PackedFloat32Array()
var flash := PackedFloat32Array()
var charge := PackedFloat32Array()
var sepx := PackedFloat32Array()
var sepy := PackedFloat32Array()
var slot_x := PackedFloat32Array()
var slot_y := PackedFloat32Array()
var team := PackedByteArray()
var utype := PackedByteArray()
var civ := PackedByteArray()
var state := PackedByteArray()
var ranged := PackedByteArray()
var target := PackedInt32Array()

# ------------------------------------------------------------------ groups (team*3 + utype)
var g_goal_x := PackedFloat32Array()
var g_goal_y := PackedFloat32Array()
var g_cx := PackedFloat32Array()
var g_cy := PackedFloat32Array()
var g_face := PackedFloat32Array()
var g_alive := PackedInt32Array()
var g_stance := PackedByteArray()
var g_path_i := PackedInt32Array()
var g_paths: Array = []                 # Array[PackedVector2Array]
var g_path_dirty := PackedByteArray()
var g_goal_of_path_x := PackedFloat32Array()
var g_goal_of_path_y := PackedFloat32Array()
var path_queue: Array[int] = []
var path_requests_total: int = 0
var path_astar_calls: int = 0
var path_los_shortcuts: int = 0

# ------------------------------------------------------------------ teams
var team_count: int = 2
var team_civ := PackedInt32Array([0, 0, 0])
var team_ai := PackedByteArray([0, 1, 1])
var team_diff := PackedFloat32Array([1.0, 1.0, 1.0])
var team_alive := PackedInt32Array([0, 0, 0])
var team_initial := PackedInt32Array([0, 0, 0])
var team_kills := PackedInt32Array([0, 0, 0])
var team_minx := PackedFloat32Array([0, 0, 0])
var team_maxx := PackedFloat32Array([0, 0, 0])
var team_miny := PackedFloat32Array([0, 0, 0])
var team_maxy := PackedFloat32Array([0, 0, 0])

# ------------------------------------------------------------------ spatial grid
var gcell: float = 48.0
var gw: int = 0
var gh: int = 0
var cell_start := PackedInt32Array()
var cell_fill := PackedInt32Array()
var cell_items := PackedInt32Array()
var cell_of := PackedInt32Array()
# coarse occupancy grid (4x4 fine cells per coarse cell) used to skip empty rings
const CRATIO := 4
var ccell: float = 192.0
var cgw: int = 0
var cgh: int = 0
var coarse_cnt := PackedInt32Array()

# ------------------------------------------------------------------ static map / pathfinding
var bcell: float = 32.0
var bw: int = 0
var bh: int = 0
var blocked := PackedByteArray()        # raw obstacles
var blocked_infl := PackedByteArray()   # dilated by 1 cell (clearance)
var obstacles: Array = []               # for the renderer: {kind,x,y,r,w,h}
var astar: AStarGrid2D

# ------------------------------------------------------------------ pools
var p_cap: int = 0
var p_x := PackedFloat32Array()
var p_y := PackedFloat32Array()
var p_vx := PackedFloat32Array()
var p_vy := PackedFloat32Array()
var p_life := PackedFloat32Array()
var p_total := PackedFloat32Array()
var p_dmg := PackedFloat32Array()
var p_team := PackedByteArray()
var p_alive := PackedByteArray()
var p_free := PackedInt32Array()
var p_free_n: int = 0
var p_live: int = 0
var p_overflow: int = 0

var v_cap: int = 0
var v_head: int = 0
var v_x := PackedFloat32Array()
var v_y := PackedFloat32Array()
var v_age := PackedFloat32Array()
var v_life := PackedFloat32Array()
var v_kind := PackedByteArray()
var vfx_scale: float = 1.0

var c_cap: int = 0
var c_head: int = 0
var c_n: int = 0
var c_x := PackedFloat32Array()
var c_y := PackedFloat32Array()
var c_face := PackedFloat32Array()
var c_age := PackedFloat32Array()
var c_civ := PackedByteArray()
var c_ut := PackedByteArray()
var corpses_enabled: bool = true

# ------------------------------------------------------------------ audio / stat events (reset by the consumer)
var ev_sword: int = 0
var ev_arrow: int = 0
var ev_death: int = 0
var ev_pos_x: float = 0.0
var ev_pos_y: float = 0.0

# ------------------------------------------------------------------ result
var finished: bool = false
var winner: int = -2                    # -2 running, -1 draw, 0..2 team
var max_time: float = 420.0
var stagger: int = 6
var sep_stagger: int = 2
var max_path_req: int = 2
var max_army: int = 200
var detect_r := PackedFloat32Array([360.0, 420.0, 460.0])
var _gs_x := PackedFloat32Array()
var _gs_y := PackedFloat32Array()
var _gs_n := PackedInt32Array()
var player_team: int = 0
var _ai_timer: int = 0
var profiling: bool = false
var rt_calls: int = 0
var rt_cells: int = 0
var rt_items: int = 0
var rt_none: int = 0
var rt_early: int = 0
var prof := {"grid": 0, "groups": 0, "ai": 0, "paths": 0, "soldiers": 0, "sep": 0, "retarget": 0, "proj": 0, "vfx": 0}
var _fresh_tick_ms: float = 0.0


# =================================================================== setup
## setup dictionary:
## { seed:int, obstacles:int, max_time:float,
##   armies:[{civ:int, size:int, ai:bool, diff:float, comp:[inf,arc,cav] fractions,
##            upgrades:{attack,armor,range,speed}, fortress:int}] }
func setup(s: Dictionary) -> void:
	var armies: Array = s["armies"]
	team_count = armies.size()
	assert(team_count >= 1 and team_count <= MAX_TEAMS)
	var perf: Dictionary = Cfg.data["performance"]
	var limits: Dictionary = Cfg.data["limits"]
	max_army = int(limits["max_army_size"])
	for u in range(3):
		detect_r[u] = float(Cfg.data["unit_types"][u]["detect"])
	gcell = float(perf["grid_cell"])
	bcell = float(perf["block_cell"])
	stagger = int(perf["ai_stagger_groups"])
	sep_stagger = int(perf["separation_stagger"])
	max_path_req = int(perf["max_path_requests_per_tick"])
	world_w = float(Cfg.data["map"]["width"])
	world_h = float(Cfg.data["map"]["height"])
	seed_value = int(s.get("seed", 1))
	rng.seed = seed_value
	max_time = float(s.get("max_time", 420.0))
	var total := 0
	for a in armies:
		var sz: int = int(a["size"])
		# Requests above the design target are rejected LOUDLY (never silently trimmed).
		if sz > max_army:
			push_error("Army size %d exceeds max_army_size %d" % [sz, max_army])
			sz = max_army
			a["size"] = sz
		total += sz
	_alloc_soldiers(total)
	_alloc_grid()
	_alloc_pools(int(perf["projectile_pool"]), int(perf["vfx_pool"]), int(perf["corpse_pool"]))
	_alloc_groups()
	_build_map(int(s.get("obstacles", 10)))
	var tidx := 0
	for a in armies:
		team_civ[tidx] = int(a["civ"])
		team_ai[tidx] = 1 if bool(a.get("ai", true)) else 0
		team_diff[tidx] = float(a.get("diff", 1.0))
		if team_ai[tidx] == 0:
			player_team = tidx
		_spawn_army(tidx, a)
		tidx += 1
	_rebuild_grid()
	_update_groups()
	for g in range(team_count * 3):
		g_goal_x[g] = g_cx[g]
		g_goal_y[g] = g_cy[g]
		g_goal_of_path_x[g] = g_cx[g]
		g_goal_of_path_y[g] = g_cy[g]
	path_queue.clear()
	g_path_dirty.fill(0)
	# AI groups start by advancing at the enemy.
	_ai_think()
	for g in range(team_count * 3):
		if g_alive[g] > 0 and team_ai[g / 3] == 1:
			_queue_path(g)


func _alloc_soldiers(n: int) -> void:
	cap = n
	count = 0
	px = _f32(n)
	py = _f32(n)
	vx = _f32(n)
	vy = _f32(n)
	hp = _f32(n)
	maxhp = _f32(n)
	dmg = _f32(n)
	rng_r = _f32(n)
	spd = _f32(n)
	cdmax = _f32(n)
	armor = _f32(n)
	rad = _f32(n)
	cd = _f32(n)
	face = _f32(n)
	anim = _f32(n)
	swing = _f32(n)
	flash = _f32(n)
	charge = _f32(n)
	sepx = _f32(n)
	sepy = _f32(n)
	slot_x = _f32(n)
	slot_y = _f32(n)
	team = _u8(n)
	utype = _u8(n)
	civ = _u8(n)
	state = _u8(n)
	ranged = _u8(n)
	target = _i32(n, -1)
	cell_of = _i32(n, -1)
	cell_items = _i32(n, 0)


func _alloc_grid() -> void:
	gw = int(ceil(world_w / gcell)) + 1
	gh = int(ceil(world_h / gcell)) + 1
	ccell = gcell * CRATIO
	cgw = int(ceil(world_w / ccell)) + 1
	cgh = int(ceil(world_h / ccell)) + 1
	coarse_cnt = _i32(cgw * cgh * MAX_TEAMS)
	cell_start = _i32(gw * gh * MAX_TEAMS + 1)
	cell_fill = _i32(gw * gh * MAX_TEAMS + 1)


func _alloc_pools(proj: int, vfx: int, corp: int) -> void:
	p_cap = proj
	p_x = _f32(proj)
	p_y = _f32(proj)
	p_vx = _f32(proj)
	p_vy = _f32(proj)
	p_life = _f32(proj)
	p_total = _f32(proj)
	p_dmg = _f32(proj)
	p_team = _u8(proj)
	p_alive = _u8(proj)
	p_free = _i32(proj)
	for i in range(proj):
		p_free[i] = proj - 1 - i
	p_free_n = proj
	p_live = 0
	v_cap = vfx
	v_x = _f32(vfx)
	v_y = _f32(vfx)
	v_age = _f32(vfx, 999.0)
	v_life = _f32(vfx)
	v_kind = _u8(vfx)
	v_head = 0
	c_cap = corp
	c_x = _f32(corp)
	c_y = _f32(corp)
	c_face = _f32(corp)
	c_age = _f32(corp)
	c_civ = _u8(corp)
	c_ut = _u8(corp)
	c_head = 0
	c_n = 0


func _alloc_groups() -> void:
	var n := MAX_TEAMS * 3
	g_goal_x = _f32(n)
	g_goal_y = _f32(n)
	g_cx = _f32(n)
	g_cy = _f32(n)
	g_face = _f32(n)
	g_goal_of_path_x = _f32(n)
	g_goal_of_path_y = _f32(n)
	g_alive = _i32(n)
	g_path_i = _i32(n)
	g_stance = _u8(n, STANCE_ADVANCE)
	g_path_dirty = _u8(n)
	g_paths.clear()
	for i in range(n):
		g_paths.append(PackedVector2Array())


static func _f32(n: int, v: float = 0.0) -> PackedFloat32Array:
	var a := PackedFloat32Array()
	a.resize(n)
	a.fill(v)
	return a


static func _u8(n: int, v: int = 0) -> PackedByteArray:
	var a := PackedByteArray()
	a.resize(n)
	a.fill(v)
	return a


static func _i32(n: int, v: int = 0) -> PackedInt32Array:
	var a := PackedInt32Array()
	a.resize(n)
	a.fill(v)
	return a


# =================================================================== map
func _build_map(n_obstacles: int) -> void:
	bw = int(ceil(world_w / bcell))
	bh = int(ceil(world_h / bcell))
	blocked = _u8(bw * bh)
	obstacles.clear()
	var zones := _spawn_zones(team_count)
	# Central "keep" on odd seeds: a ring of walls with gaps (fortress feel).
	if seed_value % 2 == 1:
		var cx := world_w * 0.5
		var cy := world_h * 0.5
		var hw := 190.0
		var hh := 130.0
		var t := 26.0
		_add_wall(cx - hw, cy - hh, hw * 2.0 - 90.0, t)             # top (gap on right)
		_add_wall(cx + 100.0, cy - hh, 90.0 + 0.0, t)
		_add_wall(cx - hw, cy + hh - t, hw * 2.0, t)                # bottom
		_add_wall(cx - hw, cy - hh, t, hh * 2.0 - 100.0)            # left (gap at bottom)
		_add_wall(cx + hw - t, cy - hh + 100.0, t, hh * 2.0 - 100.0)  # right (gap at top)
	var tries := 0
	var placed := 0
	while placed < n_obstacles and tries < n_obstacles * 40:
		tries += 1
		var kind := "rock" if rng.randf() < 0.5 else "tree"
		var r := rng.randf_range(28.0, 52.0) if kind == "rock" else rng.randf_range(36.0, 60.0)
		var x := rng.randf_range(r + 40.0, world_w - r - 40.0)
		var y := rng.randf_range(r + 40.0, world_h - r - 40.0)
		var ok := true
		for z in zones:
			if Vector2(x, y).distance_to(z) < 360.0 + r:
				ok = false
				break
		if not ok:
			continue
		obstacles.append({"kind": kind, "x": x, "y": y, "r": r})
		_raster_circle(x, y, r * 0.8)
		placed += 1
	# dilation for pathing clearance
	blocked_infl = blocked.duplicate()
	for y in range(bh):
		for x in range(bw):
			if blocked[y * bw + x] == 1:
				for dy in range(-1, 2):
					for dx in range(-1, 2):
						var nx := x + dx
						var ny := y + dy
						if nx >= 0 and ny >= 0 and nx < bw and ny < bh:
							blocked_infl[ny * bw + nx] = 1
	astar = AStarGrid2D.new()
	astar.region = Rect2i(0, 0, bw, bh)
	astar.cell_size = Vector2(bcell, bcell)
	astar.offset = Vector2(bcell * 0.5, bcell * 0.5)
	astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	astar.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	astar.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	astar.update()
	for y in range(bh):
		for x in range(bw):
			if blocked_infl[y * bw + x] == 1:
				astar.set_point_solid(Vector2i(x, y), true)


func _add_wall(x: float, y: float, w: float, h: float) -> void:
	obstacles.append({"kind": "wall", "x": x, "y": y, "w": w, "h": h})
	var x0 := int(floor(x / bcell))
	var x1 := int(floor((x + w) / bcell))
	var y0 := int(floor(y / bcell))
	var y1 := int(floor((y + h) / bcell))
	for cy in range(maxi(0, y0), mini(bh - 1, y1) + 1):
		for cx in range(maxi(0, x0), mini(bw - 1, x1) + 1):
			blocked[cy * bw + cx] = 1


func _raster_circle(x: float, y: float, r: float) -> void:
	var x0 := int(floor((x - r) / bcell))
	var x1 := int(floor((x + r) / bcell))
	var y0 := int(floor((y - r) / bcell))
	var y1 := int(floor((y + r) / bcell))
	for cy in range(maxi(0, y0), mini(bh - 1, y1) + 1):
		for cx in range(maxi(0, x0), mini(bw - 1, x1) + 1):
			var mx := (cx + 0.5) * bcell
			var my := (cy + 0.5) * bcell
			if (mx - x) * (mx - x) + (my - y) * (my - y) <= r * r:
				blocked[cy * bw + cx] = 1


func _spawn_zones(n: int) -> Array:
	if n == 1:
		return [Vector2(world_w * 0.15, world_h * 0.5)]
	if n == 2:
		return [Vector2(world_w * 0.13, world_h * 0.5), Vector2(world_w * 0.87, world_h * 0.5)]
	return [Vector2(world_w * 0.13, world_h * 0.5), Vector2(world_w * 0.84, world_h * 0.22), Vector2(world_w * 0.84, world_h * 0.78)]


func is_blocked(x: float, y: float) -> bool:
	var cx := int(x / bcell)
	var cy := int(y / bcell)
	if cx < 0 or cy < 0 or cx >= bw or cy >= bh:
		return true
	return blocked[cy * bw + cx] == 1


# =================================================================== spawning
func _spawn_army(t: int, a: Dictionary) -> void:
	var n: int = int(a["size"])
	var comp: Array = a.get("comp", Cfg.data["default_composition"])
	var n_inf := int(round(n * float(comp[0])))
	var n_arc := int(round(n * float(comp[1])))
	var n_cav := n - n_inf - n_arc
	if n_cav < 0:
		n_cav = 0
		n_arc = n - n_inf
	var counts := [n_inf, n_arc, n_cav]
	var zones := _spawn_zones(team_count)
	var anchor: Vector2 = zones[t]
	var center := Vector2(world_w * 0.5, world_h * 0.5)
	var facing := (center - anchor).angle()
	var rot := Transform2D(facing, Vector2.ZERO)
	var spacing := 17.0
	# local layout: +x forward. infantry front rank, archers behind, cavalry on flanks.
	var offsets: Array = []
	for ut in range(3):
		var m: int = counts[ut]
		var pts: Array = []
		if ut == 0:
			var cols := maxi(1, int(ceil(sqrt(float(m) * 2.6))))
			for k in range(m):
				var rr := k / cols
				var cc := k % cols
				pts.append(Vector2(-rr * spacing, (cc - (cols - 1) * 0.5) * spacing))
		elif ut == 1:
			var cols2 := maxi(1, int(ceil(sqrt(float(m) * 2.6))))
			var inf_rows := int(ceil(float(n_inf) / float(maxi(1, int(ceil(sqrt(float(n_inf) * 2.6)))))))
			for k in range(m):
				var rr2 := k / cols2
				var cc2 := k % cols2
				pts.append(Vector2(-(inf_rows + 2 + rr2) * spacing, (cc2 - (cols2 - 1) * 0.5) * spacing))
		else:
			var inf_cols := maxi(1, int(ceil(sqrt(float(n_inf) * 2.6))))
			var half := int(ceil(float(m) * 0.5))
			var rows_c := maxi(1, int(ceil(sqrt(float(half) / 2.0))))
			for k in range(m):
				var side := 1.0 if k % 2 == 0 else -1.0
				var kk := k / 2
				var rr3 := kk % rows_c
				var cc3 := kk / rows_c
				pts.append(Vector2(-rr3 * 22.0 - 20.0, side * ((inf_cols * spacing) * 0.5 + 40.0 + cc3 * 22.0)))
		offsets.append(pts)
	var c_info: Dictionary = Cfg.data["civilizations"][int(a["civ"])]
	var up: Dictionary = a.get("upgrades", {})
	var fort: int = int(a.get("fortress", 0))
	var diff: float = float(a.get("diff", 1.0))
	var is_ai: bool = bool(a.get("ai", true))
	for ut in range(3):
		var pts2: Array = offsets[ut]
		var base: Dictionary = Cfg.data["unit_types"][ut]
		var mods: Dictionary = c_info["mods"][base["id"]]
		for k in range(pts2.size()):
			var id := count
			count += 1
			var lp: Vector2 = pts2[k]
			var wp: Vector2 = anchor + rot * lp
			wp.x = clampf(wp.x, 30.0, world_w - 30.0)
			wp.y = clampf(wp.y, 30.0, world_h - 30.0)
			px[id] = wp.x
			py[id] = wp.y
			team[id] = t
			utype[id] = ut
			civ[id] = int(a["civ"])
			state[id] = ST_IDLE
			target[id] = -1
			ranged[id] = 1 if bool(base["ranged"]) else 0
			var var_f := rng.randf_range(0.94, 1.06)
			var hpv: float = float(base["hp"]) * float(mods.get("hp", 1.0)) * (1.0 + 0.04 * fort)
			var dmgv: float = float(base["dmg"]) * float(mods.get("dmg", 1.0)) * (1.0 + float(Cfg.data["upgrades"]["attack"]["per_level"]) * float(up.get("attack", 0)))
			var armv: float = float(base["armor"]) * float(mods.get("armor", 1.0)) + float(c_info["bonus"]["armor"]) + float(Cfg.data["upgrades"]["armor"]["per_level"]) * float(up.get("armor", 0))
			var rngv: float = float(base["range"]) * float(mods.get("range", 1.0))
			var spdv: float = float(base["speed"]) * float(mods.get("speed", 1.0))
			if ut == 1:
				rngv *= 1.0 + float(Cfg.data["upgrades"]["range"]["per_level"]) * float(up.get("range", 0))
			if ut == 2:
				spdv *= 1.0 + float(Cfg.data["upgrades"]["speed"]["per_level"]) * float(up.get("speed", 0))
			if is_ai:
				hpv *= diff
				dmgv *= diff
			hp[id] = hpv * var_f
			maxhp[id] = hp[id]
			dmg[id] = dmgv
			armor[id] = armv
			rng_r[id] = rngv
			spd[id] = spdv * var_f
			cdmax[id] = float(base["cooldown"])
			rad[id] = float(base["radius"])
			cd[id] = rng.randf() * cdmax[id]
			face[id] = facing
			anim[id] = rng.randf() * 3.0
			team_alive[t] += 1
			team_initial[t] += 1
			g_alive[t * 3 + ut] += 1
	# slot offsets relative to the group centroid, expressed in the army frame
	for ut in range(3):
		var sx := 0.0
		var sy := 0.0
		var cnt := 0
		for id in range(count):
			if team[id] == t and utype[id] == ut:
				sx += px[id]
				sy += py[id]
				cnt += 1
		if cnt == 0:
			continue
		sx /= cnt
		sy /= cnt
		var inv := Transform2D(facing, Vector2.ZERO).affine_inverse()
		for id in range(count):
			if team[id] == t and utype[id] == ut:
				var local := inv * Vector2(px[id] - sx, py[id] - sy)
				slot_x[id] = local.x
				slot_y[id] = local.y
		g_face[t * 3 + ut] = facing


# =================================================================== orders
func order_group(t: int, ut: int, x: float, y: float, stance_v: int) -> void:
	# ut = -1 -> all groups of the team
	for u in range(3):
		if ut >= 0 and u != ut:
			continue
		var g := t * 3 + u
		if g_alive[g] == 0:
			continue
		g_goal_x[g] = clampf(x, 30.0, world_w - 30.0)
		g_goal_y[g] = clampf(y, 30.0, world_h - 30.0)
		g_stance[g] = stance_v
		_queue_path(g)


func set_stance(t: int, ut: int, stance_v: int) -> void:
	for u in range(3):
		if ut >= 0 and u != ut:
			continue
		g_stance[t * 3 + u] = stance_v


func _queue_path(g: int) -> void:
	if g_path_dirty[g] == 0:
		g_path_dirty[g] = 1
		path_queue.append(g)


# =================================================================== main step
func step(dt: float) -> void:
	if finished:
		return
	dt = minf(dt, 1.0 / 20.0)
	tick += 1
	time += dt
	if profiling:
		_step_profiled(dt)
		return
	_rebuild_grid()
	if tick % 6 == 0:
		_update_groups()
	if tick % 30 == 0:
		_ai_think()
		_check_end()
	_process_paths()
	_soldiers(dt)
	_projectiles(dt)
	_vfx_corpses(dt)


func _step_profiled(dt: float) -> void:
	var t0 := Time.get_ticks_usec()
	_rebuild_grid()
	var t1 := Time.get_ticks_usec()
	prof["grid"] += t1 - t0
	if tick % 6 == 0:
		_update_groups()
	var t2 := Time.get_ticks_usec()
	prof["groups"] += t2 - t1
	if tick % 30 == 0:
		_ai_think()
		_check_end()
	var t3 := Time.get_ticks_usec()
	prof["ai"] += t3 - t2
	_process_paths()
	var t4 := Time.get_ticks_usec()
	prof["paths"] += t4 - t3
	_soldiers(dt)
	var t5 := Time.get_ticks_usec()
	prof["soldiers"] += t5 - t4
	_projectiles(dt)
	var t6 := Time.get_ticks_usec()
	prof["proj"] += t6 - t5
	_vfx_corpses(dt)
	prof["vfx"] += Time.get_ticks_usec() - t6


# --------------------------------------------------------------- grid
func _rebuild_grid() -> void:
	# Counting sort into (cell, team) buckets: bucket = cell * 3 + team.
	# Items of one cell are contiguous across teams, and enemy-only queries
	# simply skip their own team's bucket (no wasted friendly checks).
	var n_b := gw * gh * MAX_TEAMS
	cell_fill.fill(0)
	coarse_cnt.fill(0)
	for i in range(count):
		if state[i] == ST_DEAD:
			cell_of[i] = -1
			continue
		var cx := clampi(int(px[i] / gcell), 0, gw - 1)
		var cy := clampi(int(py[i] / gcell), 0, gh - 1)
		var c := cy * gw + cx
		cell_of[i] = c
		cell_fill[c * 3 + team[i]] += 1
		coarse_cnt[((cy / CRATIO) * cgw + (cx / CRATIO)) * 3 + team[i]] += 1
	var acc := 0
	for b in range(n_b):
		cell_start[b] = acc
		acc += cell_fill[b]
		cell_fill[b] = 0
	cell_start[n_b] = acc
	for i in range(count):
		var c2 := cell_of[i]
		if c2 < 0:
			continue
		var b2 := c2 * 3 + team[i]
		cell_items[cell_start[b2] + cell_fill[b2]] = i
		cell_fill[b2] += 1


## nearest enemy of soldier i within maxr; -1 if none. Ring expansion with early exit,
## scanning only the buckets of enemy teams.
func _nearest_enemy(i: int, maxr: float) -> int:
	var my_team := team[i]
	var x := px[i]
	var y := py[i]
	# bounding-box early-out against all enemy teams
	var any := false
	for t in range(team_count):
		if t == my_team or team_alive[t] == 0:
			continue
		if x + maxr + 40.0 >= team_minx[t] and x - maxr - 40.0 <= team_maxx[t] and y + maxr + 40.0 >= team_miny[t] and y - maxr - 40.0 <= team_maxy[t]:
			any = true
			break
	rt_calls += 1
	if not any:
		rt_early += 1
		return -1
	var et0 := -1
	var et1 := -1
	for t in range(team_count):
		if t != my_team and team_alive[t] > 0:
			if et0 < 0:
				et0 = t
			else:
				et1 = t
	var cx := clampi(int(x / gcell), 0, gw - 1)
	var cy := clampi(int(y / gcell), 0, gh - 1)
	var rmax := int(ceil(maxr / gcell))
	# --- coarse pre-pass: find the first coarse ring that holds any enemy, skip the empty fine rings
	var ccx := cx / CRATIO
	var ccy := cy / CRATIO
	var rc_max := int(ceil(maxr / ccell)) + 1
	var r_start := -1
	for rc in range(rc_max + 1):
		var found := false
		for yy in range(maxi(0, ccy - rc), mini(cgh - 1, ccy + rc) + 1):
			var edge_row := (yy == ccy - rc or yy == ccy + rc)
			var sx := 1 if edge_row else maxi(1, 2 * rc)
			var xx := ccx - rc
			while xx <= ccx + rc:
				if xx >= 0 and xx < cgw:
					var cb := (yy * cgw + xx) * 3
					if (et0 >= 0 and coarse_cnt[cb + et0] > 0) or (et1 >= 0 and coarse_cnt[cb + et1] > 0):
						found = true
						break
				xx += sx
			if found:
				break
		if found:
			r_start = maxi(0, CRATIO * (rc - 1) - 1)
			break
	if r_start < 0:
		rt_early += 1
		return -1
	var best := -1
	var r_found := 0
	var best_d2 := maxr * maxr
	for r in range(r_start, rmax + 1):
		# approximate-nearest: once a candidate exists, scan at most one more ring.
		# (exact nearest is not needed for soldier AI and this prunes ~half of the ring scans)
		if best >= 0 and r > r_found + 1:
			break
		var y0 := cy - r
		var y1 := cy + r
		var x0 := cx - r
		var x1 := cx + r
		for yy in range(maxi(0, y0), mini(gh - 1, y1) + 1):
			var step_x := 1 if (yy == y0 or yy == y1) else maxi(1, x1 - x0)
			var xx := x0
			while xx <= x1:
				if xx >= 0 and xx < gw:
					var c3 := (yy * gw + xx) * 3
					rt_cells += 1
					for bt in range(2):
						var et := et0 if bt == 0 else et1
						if et < 0:
							break
						var bk := c3 + et
						rt_items += cell_start[bk + 1] - cell_start[bk]
						for k in range(cell_start[bk], cell_start[bk + 1]):
							var j := cell_items[k]
							var dx := px[j] - x
							var dy := py[j] - y
							var d2 := dx * dx + dy * dy
							if d2 < best_d2:
								best_d2 = d2
								if best < 0:
									r_found = r
								best = j
				xx += step_x
	if best < 0:
		rt_none += 1
	return best


# --------------------------------------------------------------- groups
func _update_groups() -> void:
	var gs := team_count * 3
	if _gs_x.size() != gs:
		_gs_x = _f32(gs)
		_gs_y = _f32(gs)
		_gs_n = _i32(gs)
	_gs_x.fill(0.0)
	_gs_y.fill(0.0)
	_gs_n.fill(0)
	var sx := _gs_x
	var sy := _gs_y
	var cn := _gs_n
	for t in range(MAX_TEAMS):
		team_minx[t] = 1e9
		team_maxx[t] = -1e9
		team_miny[t] = 1e9
		team_maxy[t] = -1e9
	for i in range(count):
		if state[i] == ST_DEAD:
			continue
		var g := team[i] * 3 + utype[i]
		sx[g] += px[i]
		sy[g] += py[i]
		cn[g] += 1
		var t := team[i]
		if px[i] < team_minx[t]:
			team_minx[t] = px[i]
		if px[i] > team_maxx[t]:
			team_maxx[t] = px[i]
		if py[i] < team_miny[t]:
			team_miny[t] = py[i]
		if py[i] > team_maxy[t]:
			team_maxy[t] = py[i]
	for g in range(gs):
		g_alive[g] = cn[g]
		if cn[g] > 0:
			g_cx[g] = sx[g] / cn[g]
			g_cy[g] = sy[g] / cn[g]
			# advance the path index when close to the current waypoint
			var path: PackedVector2Array = g_paths[g]
			var pi := g_path_i[g]
			while pi < path.size() - 1 and Vector2(g_cx[g] - path[pi].x, g_cy[g] - path[pi].y).length_squared() < 56.0 * 56.0:
				pi += 1
			g_path_i[g] = pi
			var wx := g_goal_x[g]
			var wy := g_goal_y[g]
			if pi < path.size():
				wx = path[pi].x
				wy = path[pi].y
			var ddx := wx - g_cx[g]
			var ddy := wy - g_cy[g]
			if ddx * ddx + ddy * ddy > 40.0 * 40.0:
				g_face[g] = atan2(ddy, ddx)
			# re-path if the goal drifted (AI) – throttled via the queue
			if g_path_dirty[g] == 0 and (absf(g_goal_x[g] - g_goal_of_path_x[g]) > 90.0 or absf(g_goal_y[g] - g_goal_of_path_y[g]) > 90.0):
				_queue_path(g)


func _ai_think() -> void:
	for t in range(team_count):
		if team_ai[t] == 0 or team_alive[t] == 0:
			continue
		for ut in range(3):
			var g := t * 3 + ut
			if g_alive[g] == 0:
				continue
			# nearest enemy group centroid
			var best := -1
			var best_d2 := 1e18
			for et in range(team_count):
				if et == t or team_alive[et] == 0:
					continue
				for eu in range(3):
					var eg := et * 3 + eu
					if g_alive[eg] == 0:
						continue
					var dx := g_cx[eg] - g_cx[g]
					var dy := g_cy[eg] - g_cy[g]
					var d2 := dx * dx + dy * dy
					if d2 < best_d2:
						best_d2 = d2
						best = eg
			if best < 0:
				continue
			var gx := g_cx[best]
			var gy := g_cy[best]
			if ut == 2 and time < 9.0 and best_d2 > 500.0 * 500.0:
				# cavalry flanks first, then charges
				var ang := atan2(gy - g_cy[g], gx - g_cx[g]) + (PI * 0.5 if (g % 2 == 0) else -PI * 0.5)
				gx += cos(ang) * 340.0
				gy += sin(ang) * 340.0
				g_stance[g] = STANCE_ADVANCE
			elif ut == 2:
				g_stance[g] = STANCE_CHARGE
			else:
				g_stance[g] = STANCE_ADVANCE
			g_goal_x[g] = clampf(gx, 30.0, world_w - 30.0)
			g_goal_y[g] = clampf(gy, 30.0, world_h - 30.0)


func _check_end() -> void:
	var alive_teams := 0
	var last := -1
	for t in range(team_count):
		if team_alive[t] > 0:
			alive_teams += 1
			last = t
	if alive_teams <= 1:
		finished = true
		winner = last
	elif team_alive[player_team] == 0 and team_ai[player_team] == 0:
		finished = true
		winner = -1 if alive_teams == 0 else last
	elif time >= max_time:
		finished = true
		var best := -1
		var best_ratio := -1.0
		for t in range(team_count):
			var r := float(team_alive[t]) / maxf(1.0, float(team_initial[t]))
			if r > best_ratio:
				best_ratio = r
				best = t
		winner = best


# --------------------------------------------------------------- pathfinding
func _process_paths() -> void:
	var n := 0
	while n < max_path_req and not path_queue.is_empty():
		var g: int = path_queue.pop_front()
		g_path_dirty[g] = 0
		if g_alive[g] == 0:
			continue
		_compute_path(g)
		n += 1


func _cell_free(cx: int, cy: int) -> bool:
	return cx >= 0 and cy >= 0 and cx < bw and cy < bh and blocked_infl[cy * bw + cx] == 0


func _nearest_free_cell(x: float, y: float) -> Vector2i:
	var cx := clampi(int(x / bcell), 0, bw - 1)
	var cy := clampi(int(y / bcell), 0, bh - 1)
	if _cell_free(cx, cy):
		return Vector2i(cx, cy)
	for r in range(1, 12):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if absi(dx) != r and absi(dy) != r:
					continue
				if _cell_free(cx + dx, cy + dy):
					return Vector2i(cx + dx, cy + dy)
	return Vector2i(cx, cy)


func _los(x0: float, y0: float, x1: float, y1: float) -> bool:
	var dx := x1 - x0
	var dy := y1 - y0
	var dist := sqrt(dx * dx + dy * dy)
	var steps := int(dist / (bcell * 0.5)) + 1
	for s in range(steps + 1):
		var t := float(s) / float(steps)
		var cx := int((x0 + dx * t) / bcell)
		var cy := int((y0 + dy * t) / bcell)
		if cx < 0 or cy < 0 or cx >= bw or cy >= bh:
			return false
		if blocked_infl[cy * bw + cx] == 1:
			return false
	return true


func _compute_path(g: int) -> void:
	path_requests_total += 1
	var sx := g_cx[g]
	var sy := g_cy[g]
	var gx := g_goal_x[g]
	var gy := g_goal_y[g]
	g_goal_of_path_x[g] = gx
	g_goal_of_path_y[g] = gy
	g_path_i[g] = 0
	if _los(sx, sy, gx, gy):
		path_los_shortcuts += 1
		g_paths[g] = PackedVector2Array([Vector2(gx, gy)])
		return
	path_astar_calls += 1
	var a := _nearest_free_cell(sx, sy)
	var b := _nearest_free_cell(gx, gy)
	var raw: PackedVector2Array = astar.get_point_path(a, b)
	if raw.size() == 0:
		g_paths[g] = PackedVector2Array([Vector2(gx, gy)])
		return
	# string-pull: drop waypoints that are redundant under line of sight
	var out := PackedVector2Array()
	var anchor := Vector2(sx, sy)
	var i := 0
	while i < raw.size():
		var j := raw.size() - 1
		while j > i and not _los(anchor.x, anchor.y, raw[j].x, raw[j].y):
			j -= 1
		out.append(raw[j])
		anchor = raw[j]
		i = j + 1
	out[out.size() - 1] = Vector2(gx, gy) if _cell_free(int(gx / bcell), int(gy / bcell)) else out[out.size() - 1]
	g_paths[g] = out


# --------------------------------------------------------------- soldiers
func _soldiers(dt: float) -> void:
	var inv_stag := stagger
	for i in range(count):
		if state[i] == ST_DEAD:
			continue
		var t_id := team[i]
		var ut := utype[i]
		var g := t_id * 3 + ut
		var stance_v := g_stance[g]
		var x := px[i]
		var y := py[i]
		var c_left := cd[i] - dt
		cd[i] = c_left if c_left > 0.0 else 0.0
		if swing[i] > 0.0:
			swing[i] = maxf(0.0, swing[i] - dt)
		if flash[i] > 0.0:
			flash[i] = maxf(0.0, flash[i] - dt)

		# ---- separation (staggered, cached between updates)
		if (i + tick) % sep_stagger == 0:
			if profiling:
				var ts := Time.get_ticks_usec()
				_separation(i, x, y)
				prof["sep"] += Time.get_ticks_usec() - ts
			else:
				_separation(i, x, y)

		# ---- target acquisition (staggered)
		var tg := target[i]
		if tg >= 0 and state[tg] == ST_DEAD:
			tg = -1
			target[i] = -1
		var period := inv_stag
		if tg >= 0:
			var ddx := px[tg] - x
			var ddy := py[tg] - y
			var rch := rng_r[i] + rad[i] + rad[tg]
			# in contact: the nearest enemy rarely changes -> rescan 4x less often
			period = inv_stag * 4 if ddx * ddx + ddy * ddy <= rch * rch * 2.25 else inv_stag * 2
		if (i + tick) % period == 0:
			var det: float = detect_r[ut]
			if stance_v == STANCE_HOLD:
				det = rng_r[i] + 36.0
			elif stance_v == STANCE_CHARGE:
				det = det * 2.2
			if profiling:
				var tr := Time.get_ticks_usec()
				tg = _nearest_enemy(i, det)
				prof["retarget"] += Time.get_ticks_usec() - tr
			else:
				tg = _nearest_enemy(i, det)
			target[i] = tg

		var dvx := 0.0
		var dvy := 0.0
		var moving := false
		var attacking := false
		var speed_i := spd[i]
		if tg >= 0:
			var dx := px[tg] - x
			var dy := py[tg] - y
			var d2 := dx * dx + dy * dy
			var reach := rng_r[i] + rad[i] + rad[tg]
			if d2 <= reach * reach:
				attacking = true
				face[i] = atan2(dy, dx)
				if cd[i] <= 0.0:
					_do_attack(i, tg, sqrt(d2))
			else:
				var inv := 1.0 / sqrt(d2)
				if stance_v == STANCE_HOLD and ranged[i] == 0:
					# hold: only chase while the target is still inside the leash
					tg = -1
				else:
					dvx = dx * inv * speed_i
					dvy = dy * inv * speed_i
					moving = true
					face[i] = atan2(dy, dx)
		if tg < 0 and not attacking:
			# walk to formation slot (via the group's waypoint)
			var path: PackedVector2Array = g_paths[g]
			var pi := g_path_i[g]
			var wx := g_goal_x[g]
			var wy := g_goal_y[g]
			var is_last := true
			if pi < path.size():
				wx = path[pi].x
				wy = path[pi].y
				is_last = (pi >= path.size() - 1)
			var f := g_face[g]
			var cf := cos(f)
			var sf := sin(f)
			var tx := wx + slot_x[i] * cf - slot_y[i] * sf
			var ty := wy + slot_x[i] * sf + slot_y[i] * cf
			var dx2 := tx - x
			var dy2 := ty - y
			var d22 := dx2 * dx2 + dy2 * dy2
			if d22 > SLOT_ARRIVE * SLOT_ARRIVE:
				var dist := sqrt(d22)
				var sp := speed_i
				if is_last and dist < 40.0:
					sp *= clampf(dist / 40.0, 0.25, 1.0)
				# keep formation: soldiers ahead of their group wait for the rest
				dvx = dx2 / dist * sp
				dvy = dy2 / dist * sp
				moving = true
				face[i] = atan2(dvy, dvx) if dist > 30.0 else lerp_angle(face[i], f, 0.1)

		# ---- steering + integration
		var acc := minf(1.0, 9.0 * dt)
		var nvx := vx[i] + (dvx + sepx[i] * SEP_STRENGTH - vx[i]) * acc
		var nvy := vy[i] + (dvy + sepy[i] * SEP_STRENGTH - vy[i]) * acc
		if attacking:
			nvx *= 0.6
			nvy *= 0.6
		vx[i] = nvx
		vy[i] = nvy
		var nx := x + nvx * dt
		var ny := y + nvy * dt
		# static obstacle collision with sliding
		var inside := nx >= 0.0 and ny >= 0.0 and nx < world_w and ny < world_h
		var hit := true
		if inside:
			hit = blocked[int(ny / bcell) * bw + int(nx / bcell)] == 1
		if hit:
			if nx >= 0.0 and nx < world_w and blocked[int(y / bcell) * bw + int(nx / bcell)] == 0:
				ny = y
				vy[i] = 0.0
			elif ny >= 0.0 and ny < world_h and blocked[int(ny / bcell) * bw + int(x / bcell)] == 0:
				nx = x
				vx[i] = 0.0
			else:
				nx = x
				ny = y
				vx[i] = 0.0
				vy[i] = 0.0
		nx = clampf(nx, 6.0, world_w - 6.0)
		ny = clampf(ny, 6.0, world_h - 6.0)
		# safety net: never end a tick inside an obstacle cell (e.g. after being pushed by a neighbour)
		if blocked[int(ny / bcell) * bw + int(nx / bcell)] == 1:
			var fixed := false
			for off in [[bcell, 0.0], [-bcell, 0.0], [0.0, bcell], [0.0, -bcell]]:
				var fx: float = nx + off[0]
				var fy: float = ny + off[1]
				if fx > 6.0 and fy > 6.0 and fx < world_w - 6.0 and fy < world_h - 6.0 and blocked[int(fy / bcell) * bw + int(fx / bcell)] == 0:
					nx = fx
					ny = fy
					fixed = true
					break
			if not fixed:
				nx = x
				ny = y
		px[i] = nx
		py[i] = ny
		if moving:
			state[i] = ST_MOVE
			anim[i] += dt * (0.5 + 0.5 * (sqrt(nvx * nvx + nvy * nvy) / maxf(1.0, spd[i])))
			if ut == 2 and sqrt(nvx * nvx + nvy * nvy) > spd[i] * 0.85:
				charge[i] = minf(1.5, charge[i] + dt)
		elif attacking:
			state[i] = ST_ATTACK
			charge[i] = maxf(0.0, charge[i] - dt)
		else:
			state[i] = ST_IDLE
			charge[i] = maxf(0.0, charge[i] - dt)


func _separation(i: int, x: float, y: float) -> void:
	var ri := rad[i]
	var reach := ri + 9.0 + 1.5
	var cx0 := clampi(int((x - reach) / gcell), 0, gw - 1)
	var cx1 := clampi(int((x + reach) / gcell), 0, gw - 1)
	var cy0 := clampi(int((y - reach) / gcell), 0, gh - 1)
	var cy1 := clampi(int((y + reach) / gcell), 0, gh - 1)
	var ax := 0.0
	var ay := 0.0
	for yy in range(cy0, cy1 + 1):
		for xx in range(cx0, cx1 + 1):
			var c3 := (yy * gw + xx) * 3
			for k in range(cell_start[c3], cell_start[c3 + 3]):
				var j := cell_items[k]
				if j == i:
					continue
				var dx := x - px[j]
				var dy := y - py[j]
				var rr := ri + rad[j] + 1.5
				var d2 := dx * dx + dy * dy
				if d2 < rr * rr:
					if d2 < 0.0001:
						dx = rng.randf_range(-1.0, 1.0)
						dy = rng.randf_range(-1.0, 1.0)
						d2 = dx * dx + dy * dy + 0.0001
					var d := sqrt(d2)
					var push := (rr - d) / rr
					ax += dx / d * push
					ay += dy / d * push
	sepx[i] = clampf(ax, -1.5, 1.5)
	sepy[i] = clampf(ay, -1.5, 1.5)


func _do_attack(i: int, tg: int, dist: float) -> void:
	cd[i] = cdmax[i] * rng.randf_range(0.9, 1.1)
	swing[i] = 0.32
	if ranged[i] == 1:
		_spawn_projectile(i, tg, dist)
		ev_arrow += 1
		return
	var d := dmg[i]
	if utype[i] == 2 and charge[i] > 0.4:
		d *= 1.0 + 0.5 * minf(1.0, charge[i])
		charge[i] = 0.0
	_apply_damage(tg, d, i)
	ev_sword += 1
	ev_pos_x = px[tg]
	ev_pos_y = py[tg]
	if vfx_scale > 0.0 and rng.randf() < vfx_scale:
		_spawn_vfx(px[tg], py[tg], 0, 0.22)


func _apply_damage(tg: int, raw: float, attacker: int) -> void:
	var red := minf(0.6, armor[tg] * 0.05)
	var d := raw * (1.0 - red)
	hp[tg] -= d
	flash[tg] = 0.12
	if hp[tg] <= 0.0 and state[tg] != ST_DEAD:
		state[tg] = ST_DEAD
		var tt := team[tg]
		team_alive[tt] -= 1
		g_alive[tt * 3 + utype[tg]] -= 1
		if attacker >= 0:
			team_kills[team[attacker]] += 1
		ev_death += 1
		ev_pos_x = px[tg]
		ev_pos_y = py[tg]
		if corpses_enabled:
			var k := c_head
			c_head = (c_head + 1) % c_cap
			c_n = mini(c_cap, c_n + 1)
			c_x[k] = px[tg]
			c_y[k] = py[tg]
			c_face[k] = face[tg]
			c_age[k] = 0.0
			c_civ[k] = civ[tg]
			c_ut[k] = utype[tg]
		if vfx_scale > 0.0 and rng.randf() < vfx_scale:
			_spawn_vfx(px[tg], py[tg], 1, 0.6)
		target[tg] = -1


# --------------------------------------------------------------- projectiles (pooled)
func _spawn_projectile(i: int, tg: int, dist: float) -> void:
	if p_free_n == 0:
		# pool exhausted: resolve as an instant hit so combat stays fair (counted, never silent)
		p_overflow += 1
		if rng.randf() < 0.55:
			_apply_damage(tg, dmg[i], i)
		return
	p_free_n -= 1
	var k := p_free[p_free_n]
	var ft := clampf(dist / ARROW_SPEED, 0.12, 1.2)
	var lx := px[tg] + vx[tg] * ft * 0.7
	var ly := py[tg] + vy[tg] * ft * 0.7
	var spread := rng.randf_range(-1.0, 1.0) * dist * 0.045
	var ang := atan2(ly - py[i], lx - px[i]) + PI * 0.5
	lx += cos(ang) * spread
	ly += sin(ang) * spread
	p_x[k] = px[i]
	p_y[k] = py[i]
	p_vx[k] = (lx - px[i]) / ft
	p_vy[k] = (ly - py[i]) / ft
	p_life[k] = ft
	p_total[k] = ft
	p_dmg[k] = dmg[i]
	p_team[k] = team[i]
	p_alive[k] = 1
	p_live += 1


func _projectiles(dt: float) -> void:
	if p_live == 0:
		return
	for k in range(p_cap):
		if p_alive[k] == 0:
			continue
		p_x[k] += p_vx[k] * dt
		p_y[k] += p_vy[k] * dt
		p_life[k] -= dt
		if p_life[k] <= 0.0:
			p_alive[k] = 0
			p_free[p_free_n] = k
			p_free_n += 1
			p_live -= 1
			_arrow_land(k)


func _arrow_land(k: int) -> void:
	var x := p_x[k]
	var y := p_y[k]
	var pt := p_team[k]
	var cx := clampi(int(x / gcell), 0, gw - 1)
	var cy := clampi(int(y / gcell), 0, gh - 1)
	var best := -1
	var best_d2 := 18.0 * 18.0
	for yy in range(maxi(0, cy - 1), mini(gh - 1, cy + 1) + 1):
		for xx in range(maxi(0, cx - 1), mini(gw - 1, cx + 1) + 1):
			var c3 := (yy * gw + xx) * 3
			for et in range(team_count):
				if et == pt:
					continue
				var bk := c3 + et
				for q in range(cell_start[bk], cell_start[bk + 1]):
					var j := cell_items[q]
					if state[j] == ST_DEAD:
						continue
					var dx := px[j] - x
					var dy := py[j] - y
					var d2 := dx * dx + dy * dy
					if d2 < best_d2:
						best_d2 = d2
						best = j
	if best >= 0:
		_apply_damage(best, p_dmg[k], -1)
		if vfx_scale > 0.0 and rng.randf() < vfx_scale:
			_spawn_vfx(x, y, 0, 0.2)
	elif vfx_scale > 0.0 and rng.randf() < vfx_scale * 0.6:
		_spawn_vfx(x, y, 2, 1.2)


# --------------------------------------------------------------- vfx / corpses (pooled ring buffers)
func _spawn_vfx(x: float, y: float, kind: int, life: float) -> void:
	var k := v_head
	v_head = (v_head + 1) % v_cap
	v_x[k] = x
	v_y[k] = y
	v_age[k] = 0.0
	v_life[k] = life
	v_kind[k] = kind


func _vfx_corpses(dt: float) -> void:
	for k in range(v_cap):
		if v_age[k] < v_life[k]:
			v_age[k] += dt
	if c_n > 0:
		for k in range(c_n):
			c_age[k] += dt


# =================================================================== diagnostics
func total_alive() -> int:
	var n := 0
	for t in range(team_count):
		n += team_alive[t]
	return n


## Returns an empty string when the simulation state is sane, else a description.
func validate() -> String:
	var counted := PackedInt32Array([0, 0, 0])
	for i in range(count):
		if is_nan(px[i]) or is_nan(py[i]) or is_inf(px[i]) or is_inf(py[i]):
			return "NaN/inf position for soldier %d" % i
		if px[i] < -1.0 or py[i] < -1.0 or px[i] > world_w + 1.0 or py[i] > world_h + 1.0:
			return "soldier %d outside the world (%f,%f)" % [i, px[i], py[i]]
		if state[i] != ST_DEAD:
			counted[team[i]] += 1
			if is_nan(hp[i]):
				return "NaN hp for soldier %d" % i
	for t in range(team_count):
		if counted[t] != team_alive[t]:
			return "alive counter mismatch team %d: %d != %d" % [t, counted[t], team_alive[t]]
	return ""


func stuck_in_obstacle() -> int:
	var n := 0
	for i in range(count):
		if state[i] != ST_DEAD and is_blocked(px[i], py[i]):
			n += 1
	return n
