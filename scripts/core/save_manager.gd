extends Node
## Local persistence (works fully offline). Atomic writes + rolling backup.
## Stores: campaign progress, civilization, resources, buildings, army upgrades, settings.

signal changed

const SAVE_PATH := "user://save.json"
const BACKUP_PATH := "user://save.bak.json"
const TMP_PATH := "user://save.tmp"
const VERSION := 1

var d: Dictionary = {}
var _dirty := false
var _timer: Timer


func _init() -> void:
	d = default_data()
	load_game()


func _ready() -> void:
	_timer = Timer.new()
	_timer.one_shot = true
	_timer.wait_time = 0.6
	_timer.timeout.connect(save_now)
	add_child(_timer)


func default_data() -> Dictionary:
	var st: Dictionary = Cfg.data["economy"]["start"]
	return {
		"version": VERSION,
		"civ": -1,
		"res": {"food": int(st["food"]), "wood": int(st["wood"]), "gold": int(st["gold"])},
		"buildings": {"town_hall": 1, "farm": 1, "lumber": 1, "mine": 1, "barracks": 1, "forge": 1, "fortress": 0},
		"upgrades": {"attack": 0, "armor": 0, "range": 0, "speed": 0},
		"campaign": {"unlocked": 1, "stars": {}, "wins": 0},
		"last_collect": Time.get_unix_time_from_system(),
		"settings": {"profile": "HIGH", "auto_profile": true, "music": 0.6, "sfx": 0.8, "lang": "ar", "show_fps": false},
	}


# ------------------------------------------------------------------ persistence
func load_game() -> void:
	for path in [SAVE_PATH, BACKUP_PATH]:
		if not FileAccess.file_exists(path):
			continue
		var f := FileAccess.open(path, FileAccess.READ)
		if f == null:
			continue
		var parsed: Variant = JSON.parse_string(f.get_as_text())
		f.close()
		if typeof(parsed) == TYPE_DICTIONARY:
			d = _normalize(_merge(default_data(), parsed))
			return
		push_warning("Save file %s is corrupt, trying backup" % path)
	d = default_data()


## JSON has no integer type: turn whole-number floats back into ints (levels, resources...).
func _normalize(v: Variant) -> Variant:
	match typeof(v):
		TYPE_DICTIONARY:
			for k in v.keys():
				if k == "last_collect":
					continue
				v[k] = _normalize(v[k])
			return v
		TYPE_ARRAY:
			for i in range(v.size()):
				v[i] = _normalize(v[i])
			return v
		TYPE_FLOAT:
			if v == floor(v) and absf(v) < 1e15:
				return int(v)
	return v


## Recursively overlay `src` on `base`, keeping every default key (forward compatible).
func _merge(base: Dictionary, src: Dictionary) -> Dictionary:
	for k in src.keys():
		if base.has(k) and typeof(base[k]) == TYPE_DICTIONARY and typeof(src[k]) == TYPE_DICTIONARY and k != "stars":
			base[k] = _merge(base[k], src[k])
		else:
			base[k] = src[k]
	return base


func request_save() -> void:
	_dirty = true
	changed.emit()
	if _timer and is_inside_tree():
		_timer.start()


func save_now() -> void:
	_dirty = false
	var text := JSON.stringify(d)
	var f := FileAccess.open(TMP_PATH, FileAccess.WRITE)
	if f == null:
		push_warning("Cannot write save file")
		return
	f.store_string(text)
	f.close()
	var da := DirAccess.open("user://")
	if da == null:
		return
	if FileAccess.file_exists(SAVE_PATH):
		if FileAccess.file_exists(BACKUP_PATH):
			da.remove("save.bak.json")
		da.rename("save.json", "save.bak.json")
	da.rename("save.tmp", "save.json")


func reset_all() -> void:
	var lang: String = d["settings"]["lang"]
	d = default_data()
	d["settings"]["lang"] = lang
	save_now()
	changed.emit()


# ------------------------------------------------------------------ settings helpers
func setting(key: String) -> Variant:
	return d["settings"][key]


func set_setting(key: String, v: Variant) -> void:
	d["settings"][key] = v
	request_save()


# ------------------------------------------------------------------ economy
func can_afford(cost: Dictionary) -> bool:
	for k in cost.keys():
		if int(d["res"].get(k, 0)) < int(cost[k]):
			return false
	return true


func spend(cost: Dictionary) -> bool:
	if not can_afford(cost):
		return false
	for k in cost.keys():
		d["res"][k] = int(d["res"][k]) - int(cost[k])
	request_save()
	return true


func add_res(gain: Dictionary) -> void:
	for k in gain.keys():
		d["res"][k] = int(d["res"].get(k, 0)) + int(gain[k])
	request_save()


func income_per_min() -> Dictionary:
	var out := {"food": 0.0, "wood": 0.0, "gold": 0.0}
	var b: Dictionary = d["buildings"]
	var mult := 1.0 + 0.08 * float(b["town_hall"])
	if int(d["civ"]) >= 0:
		mult *= float(Cfg.data["civilizations"][int(d["civ"])]["bonus"]["income"])
	for id in ["farm", "lumber", "mine"]:
		var inc: Dictionary = Cfg.data["buildings"][id]["income"]
		for res in inc.keys():
			out[res] += float(inc[res]) * float(b[id]) * mult
	return out


## Adds the income earned since the last collection (offline progression, capped).
func collect_income() -> Dictionary:
	var now := Time.get_unix_time_from_system()
	var cap_sec := float(Cfg.data["economy"]["offline_cap_hours"]) * 3600.0
	var elapsed := clampf(now - float(d["last_collect"]), 0.0, cap_sec)
	var minutes := elapsed / 60.0
	var inc := income_per_min()
	var gained := {}
	for k in inc.keys():
		gained[k] = int(floor(inc[k] * minutes))
	d["last_collect"] = now
	add_res(gained)
	return gained


func pending_income() -> Dictionary:
	var now := Time.get_unix_time_from_system()
	var cap_sec := float(Cfg.data["economy"]["offline_cap_hours"]) * 3600.0
	var minutes := clampf(now - float(d["last_collect"]), 0.0, cap_sec) / 60.0
	var inc := income_per_min()
	var out := {}
	for k in inc.keys():
		out[k] = int(floor(inc[k] * minutes))
	return out


# ------------------------------------------------------------------ progression
func building_level(id: String) -> int:
	return int(d["buildings"][id])


func upgrade_level(id: String) -> int:
	return int(d["upgrades"][id])


func army_capacity() -> int:
	var b: Dictionary = Cfg.data["buildings"]["barracks"]
	var lvl := building_level("barracks")
	return mini(Cfg.max_army_size, int(b["army_base"]) + int(b["army_per_level"]) * lvl)


func upgrade_cap() -> int:
	return building_level("forge")


func try_upgrade_building(id: String) -> bool:
	var lvl := building_level(id)
	if lvl >= int(Cfg.data["buildings"][id]["max"]):
		return false
	if not spend(Cfg.building_cost(id, lvl)):
		return false
	d["buildings"][id] = lvl + 1
	request_save()
	return true


func try_upgrade_army(id: String) -> bool:
	var lvl := upgrade_level(id)
	if lvl >= int(Cfg.data["upgrades"][id]["max"]) or lvl >= upgrade_cap():
		return false
	if not spend(Cfg.upgrade_cost(id, lvl)):
		return false
	d["upgrades"][id] = lvl + 1
	request_save()
	return true


func record_victory(mission_id: int, stars: int, reward: Dictionary) -> void:
	var cur: int = int(d["campaign"]["stars"].get(str(mission_id), 0))
	if stars > cur:
		d["campaign"]["stars"][str(mission_id)] = stars
	if int(d["campaign"]["unlocked"]) <= mission_id:
		d["campaign"]["unlocked"] = mission_id + 1
	d["campaign"]["wins"] = int(d["campaign"]["wins"]) + 1
	add_res(reward)
	save_now()
