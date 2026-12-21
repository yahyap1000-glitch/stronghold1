class_name BattleView
extends Node2D
## Draws the whole battlefield from a BattleSim.
##
## Performance features:
##   * camera culling (only soldiers inside the view rectangle are drawn)
##   * LOD: far/small soldiers -> single coloured dot, mid -> static frame, near -> animated
##   * animation frame rate reduced for distant soldiers (and per profile)
##   * atlas swap (64px / 32px) + shadow quality + particles + corpses per graphics profile
##   * everything is drawn from a handful of textures so the renderer can batch the calls

const FRAMES_W := 8
const DIR_STEP := TAU / 16.0

var sim: BattleSim
var cam_zoom: float = 1.0
var view_rect := Rect2()
var selected_group: int = -1   # group id (team*3+type) of the selection highlight, -1 none
var show_health_bars_force: bool = false
var marker_pos := Vector2.ZERO
var marker_age: float = 99.0

var _atlas: Texture2D
var _atlas_cell: int = 64
var _ground: Texture2D
var _shadow: Texture2D
var _ring: Texture2D
var _dot: Texture2D
var _rock: Texture2D
var _tree: Texture2D
var _wall: Texture2D
var _prof: Dictionary
var _tex_cache := {}
var _flash_mod := Color(1.9, 1.9, 1.9, 1.0)
var _team_cols: Array[Color] = []
var _anim_t := 0.0
var _vis := PackedInt32Array()
var _vis_n := 0
var draw_ms_sum: float = 0.0
var draw_frames: int = 0
var draw_ms_last: float = 0.0

# frame statistics (read by HUD / benchmark)
var stat_drawn: int = 0
var stat_culled: int = 0
var stat_lod_dot: int = 0
var stat_lod_static: int = 0
var stat_lod_anim: int = 0

# ambient particles (pooled, fixed)
var _amb_pos := PackedVector2Array()
var _amb_vel := PackedVector2Array()
var _amb_n := 0


func setup(s: BattleSim) -> void:
	sim = s
	for t in range(3):
		_team_cols.append(Cfg.team_color(t))
	_ring = _tex("sprites/ring.png")
	_dot = _tex("sprites/dot.png")
	_shadow = _tex("sprites/shadow.png")
	_rock = _tex("sprites/rock.png")
	_tree = _tex("sprites/tree.png")
	_wall = _tex("sprites/wall.png")
	apply_profile()
	Perf.profile_changed.connect(func(_n, _r): apply_profile())
	z_index = 0
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED


func _tex(rel: String) -> Texture2D:
	if not _tex_cache.has(rel):
		_tex_cache[rel] = load("res://assets/" + rel)
	return _tex_cache[rel]


func apply_profile() -> void:
	_prof = Perf.profile()
	var atlas_name: String = _prof["atlas"]
	_atlas = _tex("sprites/%s.png" % atlas_name)
	_atlas_cell = 64 if atlas_name == "soldiers_64" else 32
	_ground = _tex("sprites/%s.png" % _prof["ground"])
	var filt: String = _prof["texture_filter"]
	match filt:
		"nearest": texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		"linear": texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		_: texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	if sim:
		sim.vfx_scale = float(_prof["vfx_scale"])
		sim.corpses_enabled = bool(_prof["corpses"])
	var n := int(_prof["ambient_particles"])
	_amb_n = n
	_amb_pos.resize(n)
	_amb_vel.resize(n)
	var r := RandomNumberGenerator.new()
	r.seed = 99
	for i in range(n):
		_amb_pos[i] = Vector2(r.randf() * 1600.0, r.randf() * 900.0)
		_amb_vel[i] = Vector2(r.randf_range(8.0, 22.0), r.randf_range(-4.0, 6.0))
	queue_redraw()


func _process(delta: float) -> void:
	_anim_t += delta
	marker_age += delta
	if _amb_n > 0:
		for i in range(_amb_n):
			var p := _amb_pos[i] + _amb_vel[i] * delta
			if p.x > 1700.0:
				p.x = -100.0
			if p.y < -50.0 or p.y > 950.0:
				p.y = fposmod(p.y, 900.0)
			_amb_pos[i] = p
	queue_redraw()


func _draw() -> void:
	if sim == null:
		return
	var t_draw := Time.get_ticks_usec()
	_draw_ground()
	_draw_obstacles()
	if sim.corpses_enabled:
		_draw_corpses()
	_draw_soldiers()
	_draw_projectiles()
	_draw_vfx()
	_draw_ambient()
	draw_ms_last = float(Time.get_ticks_usec() - t_draw) / 1000.0
	draw_ms_sum += draw_ms_last
	draw_frames += 1
	if marker_age < 0.9:
		var u := marker_age / 0.9
		var mr := (14.0 + 26.0 * u) / maxf(0.35, cam_zoom) * 0.8
		draw_arc(marker_pos, mr, 0.0, TAU, 20, Color(1, 1, 1, 1.0 - u), 3.0 / maxf(0.5, cam_zoom))


# ------------------------------------------------------------------ ground / props
func _draw_ground() -> void:
	var w := sim.world_w
	var h := sim.world_h
	draw_texture_rect(_ground, Rect2(0, 0, w, h), true)
	# subtle darkening toward the borders (cheap vignette via 4 rects)
	var edge := Color(0, 0, 0, 0.35)
	draw_rect(Rect2(-600, -600, w + 1200, 600), edge)
	draw_rect(Rect2(-600, h, w + 1200, 600), edge)
	draw_rect(Rect2(-600, 0, 600, h), edge)
	draw_rect(Rect2(w, 0, 600, h), edge)


func _draw_obstacles() -> void:
	var deco: bool = _prof["decorations"]
	var vr := view_rect.grow(120.0)
	for o in sim.obstacles:
		var kind: String = o["kind"]
		if kind == "wall":
			var r := Rect2(o["x"], o["y"], o["w"], o["h"])
			if not vr.intersects(r):
				continue
			draw_texture_rect(_wall, r, true)
			draw_rect(r, Color(0, 0, 0, 0.55), false, 2.0)
			continue
		var rad: float = o["r"]
		var c := Vector2(o["x"], o["y"])
		if not vr.has_point(c) and not vr.grow(rad).has_point(c):
			continue
		if not deco and kind == "tree":
			draw_circle(c, rad * 0.9, Color(0.16, 0.38, 0.2))
			continue
		var tex := _rock if kind == "rock" else _tree
		if _prof["shadow"] != "minimal":
			draw_texture_rect(_shadow, Rect2(c.x - rad * 1.0, c.y + rad * 0.25, rad * 2.2, rad * 1.2), false, Color(1, 1, 1, 0.8))
		draw_texture_rect(tex, Rect2(c.x - rad * 1.25, c.y - rad * 1.25, rad * 2.5, rad * 2.5), false)


# ------------------------------------------------------------------ corpses
func _draw_corpses() -> void:
	var n := sim.c_n
	if n == 0:
		return
	var vr := view_rect.grow(40.0)
	var cs := float(_atlas_cell)
	var size := Vector2(cs, cs) * 0.5 if _atlas_cell == 64 else Vector2(cs, cs) * 0.9
	var dark := Color(0.55, 0.5, 0.5, 0.7)
	for k in range(n):
		var p := Vector2(sim.c_x[k], sim.c_y[k])
		if not vr.has_point(p):
			continue
		var age := sim.c_age[k]
		if age > 40.0:
			continue
		var col := dark
		col.a = 0.7 * clampf(1.0 - (age - 25.0) / 15.0, 0.0, 1.0)
		var row := int(sim.c_civ[k]) * 3 + int(sim.c_ut[k])
		var src := Rect2(4 * _atlas_cell, row * _atlas_cell, _atlas_cell, _atlas_cell)
		draw_set_transform(p, sim.c_face[k] + PI * 0.5 + 1.2, Vector2.ONE)
		draw_texture_rect_region(_atlas, Rect2(-size * 0.5, size), src, col)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


# ------------------------------------------------------------------ soldiers
func _draw_soldiers() -> void:
	var n := sim.count
	var vr := view_rect.grow(40.0)
	var z := cam_zoom
	var far_px: float = _prof["lod_far_px"]
	var dot_px: float = _prof["lod_dot_px"]
	var cs := float(_atlas_cell)
	var cell_f := cs
	var anim_fps: float = _prof["anim_fps"]
	var far_fps: float = _prof["far_anim_fps"]
	var shadow_mode: String = _prof["shadow"]
	var hb: bool = _prof["health_bars"] or show_health_bars_force
	if _vis.size() < sim.count:
		_vis.resize(sim.count)
	_vis_n = 0
	var drawn := 0
	var culled := 0
	var n_dot := 0
	var n_static := 0
	var n_anim := 0
	var base_size := cs * (0.5 if _atlas_cell == 64 else 1.0)    # on-screen design size in world px
	# soldier design size is ~38 world px tall for infantry
	var dsz := 38.0
	var screen_h := dsz * z
	var as_dots := screen_h < dot_px
	var shadow_alpha := 0.55 if shadow_mode == "advanced" else (0.38 if shadow_mode == "reduced" else 0.0)
	# --- pass 1: shadows (batched, same texture)
	if shadow_alpha > 0.0 and not as_dots:
		var sc := Color(1, 1, 1, shadow_alpha)
		for i in range(n):
			if sim.state[i] == BattleSim.ST_DEAD:
				continue
			var x := sim.px[i]
			var y := sim.py[i]
			if not vr.has_point(Vector2(x, y)):
				continue
			var r := sim.rad[i]
			var wsz := r * 2.6
			var off_y := r * 0.5
			if shadow_mode == "advanced":
				# long soft shadow cast to lower-right
				draw_texture_rect(_shadow, Rect2(x - wsz * 0.5 + r * 0.5, y - wsz * 0.3 + off_y, wsz * 1.15, wsz * 0.8), false, sc)
			else:
				draw_texture_rect(_shadow, Rect2(x - wsz * 0.5, y - wsz * 0.3 + off_y, wsz, wsz * 0.7), false, sc)
	# --- pass 2: soldiers
	var t_now := _anim_t
	for i in range(n):
		if sim.state[i] == BattleSim.ST_DEAD:
			continue
		var x2 := sim.px[i]
		var y2 := sim.py[i]
		var p := Vector2(x2, y2)
		if not vr.has_point(p):
			culled += 1
			continue
		drawn += 1
		var t_id := sim.team[i]
		if as_dots:
			var r2 := maxf(2.2 / z, sim.rad[i] * 0.8)
			draw_texture_rect(_dot, Rect2(x2 - r2, y2 - r2, r2 * 2.0, r2 * 2.0), false, _team_cols[t_id])
			n_dot += 1
			continue
		var ut := sim.utype[i]
		var row := sim.civ[i] * 3 + ut
		var st := sim.state[i]
		var frame := 4
		var is_far := z * 1.0 < 0.0 or (far_px > 0.0 and screen_h < far_px * 0.0 + 0.0)
		# distance-based animation LOD: use zoom (screen size) as the "distance"
		var detail_full := z >= 0.55
		if st == BattleSim.ST_MOVE:
			var fps_here := anim_fps if detail_full else far_fps
			if fps_here > 0.0:
				frame = int((t_now + sim.anim[i]) * fps_here) % 4
			else:
				frame = 1
			n_anim += 1 if detail_full else 0
			n_static += 0 if detail_full else 1
		elif st == BattleSim.ST_ATTACK or sim.swing[i] > 0.0:
			var sw := sim.swing[i]
			if sw > 0.0:
				var ph := 1.0 - sw / 0.32
				frame = 5 + clampi(int(ph * 3.0), 0, 2)
			else:
				frame = 4
			n_anim += 1
		else:
			n_static += 1
		var ang := sim.face[i] + PI * 0.5            # sprites face UP in the atlas
		ang = snappedf(ang, DIR_STEP) if not detail_full else ang
		var s := dsz * (1.0 if ut != 2 else 1.25)
		var half := s * 0.5
		var src := Rect2(frame * _atlas_cell, row * _atlas_cell, cs, cs)
		var mod := Color.WHITE
		if sim.flash[i] > 0.0:
			mod = _flash_mod
		draw_set_transform(p, ang, Vector2.ONE)
		draw_texture_rect_region(_atlas, Rect2(-half, -half, s, s), src, mod)
		_vis[_vis_n] = i
		_vis_n += 1
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# --- pass 3: team rings (one texture -> one batch). Readable at any zoom.
	for k in range(_vis_n):
		var q := _vis[k]
		var rr := sim.rad[q] * 1.25
		var cx := sim.px[q]
		var cy := sim.py[q]
		draw_texture_rect(_ring, Rect2(cx - rr, cy - rr, rr * 2.0, rr * 2.0), false, Color(_team_cols[sim.team[q]], 0.85))
	# --- pass 4: health bars (only wounded soldiers)
	if hb:
		for k in range(_vis_n):
			var q2 := _vis[k]
			var frac := sim.hp[q2] / sim.maxhp[q2]
			if frac < 0.995:
				var bx := sim.px[q2] - 8.0
				var by := sim.py[q2] - 23.0
				draw_rect(Rect2(bx, by, 16.0, 3.0), Color(0, 0, 0, 0.6))
				draw_rect(Rect2(bx, by, 16.0 * frac, 3.0), Color(1.0 - frac, frac, 0.15, 1.0))
	# selection highlight
	if selected_group >= 0:
		for i in range(n):
			if sim.state[i] == BattleSim.ST_DEAD:
				continue
			if sim.team[i] * 3 + sim.utype[i] != selected_group:
				continue
			var p2 := Vector2(sim.px[i], sim.py[i])
			if vr.has_point(p2):
				var q := sim.rad[i] * 1.9
				draw_texture_rect(_ring, Rect2(p2.x - q, p2.y - q, q * 2.0, q * 2.0), false, Color(1, 1, 1, 0.9))
	stat_drawn = drawn
	stat_culled = culled
	stat_lod_dot = n_dot
	stat_lod_static = n_static
	stat_lod_anim = n_anim


# ------------------------------------------------------------------ projectiles / vfx
func _draw_projectiles() -> void:
	if sim.p_live == 0:
		return
	var vr := view_rect.grow(30.0)
	var trails: bool = _prof["projectile_trails"]
	for k in range(sim.p_cap):
		if sim.p_alive[k] == 0:
			continue
		var p := Vector2(sim.p_x[k], sim.p_y[k])
		if not vr.has_point(p):
			continue
		var v := Vector2(sim.p_vx[k], sim.p_vy[k])
		var d := v.normalized()
		# fake height arc: arrows look bigger mid-flight
		var u := 1.0 - sim.p_life[k] / maxf(0.001, sim.p_total[k])
		var lift := sin(u * PI) * 18.0
		var tip := p + Vector2(0, -lift)
		draw_line(tip - d * 9.0, tip, Color(0.95, 0.9, 0.75), 1.6)
		if trails:
			draw_line(tip - d * 18.0, tip - d * 9.0, Color(1, 1, 1, 0.25), 1.0)


func _draw_vfx() -> void:
	if sim.vfx_scale <= 0.0:
		return
	var vr := view_rect.grow(30.0)
	for k in range(sim.v_cap):
		var age := sim.v_age[k]
		var life := sim.v_life[k]
		if age >= life:
			continue
		var p := Vector2(sim.v_x[k], sim.v_y[k])
		if not vr.has_point(p):
			continue
		var u := age / life
		match sim.v_kind[k]:
			0:  # hit spark
				var r := 3.0 + 9.0 * u
				draw_arc(p, r, 0.0, TAU, 8, Color(1.0, 0.85, 0.4, 1.0 - u), 1.6)
			1:  # death puff
				var r2 := 6.0 + 16.0 * u
				draw_circle(p, r2, Color(0.35, 0.05, 0.05, 0.5 * (1.0 - u)))
			2:  # arrow stuck in the ground
				draw_line(p, p + Vector2(0, -6), Color(0.9, 0.85, 0.7, 1.0 - u * u), 1.4)


func _draw_ambient() -> void:
	if _amb_n == 0:
		return
	# screen-space-ish dust/leaves: positions wrap inside the view
	var vr := view_rect
	for i in range(_amb_n):
		var p := Vector2(vr.position.x + fposmod(_amb_pos[i].x, vr.size.x), vr.position.y + fposmod(_amb_pos[i].y, vr.size.y))
		draw_circle(p, 1.4 / maxf(0.4, cam_zoom), Color(1, 1, 0.85, 0.22))
