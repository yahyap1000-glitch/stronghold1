extends Node
## Global read-only configuration (data/config.json, bundled in the APK).
## Everything the game needs is local: no network, no CDN.

const CONFIG_PATH := "res://data/config.json"
const PROFILE_ORDER := ["HIGH", "BALANCED", "PERFORMANCE"]

var data: Dictionary = {}
var max_army_size: int = 200
var max_total_soldiers: int = 600


func _init() -> void:
	var f := FileAccess.open(CONFIG_PATH, FileAccess.READ)
	if f == null:
		push_error("Cannot open %s" % CONFIG_PATH)
		return
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("Invalid JSON in %s" % CONFIG_PATH)
		return
	data = parsed
	max_army_size = int(data["limits"]["max_army_size"])
	max_total_soldiers = int(data["limits"]["max_total_soldiers"])


func profile(name: String) -> Dictionary:
	return data["profiles"][name]


func civ_color(i: int) -> Color:
	return Color.html(data["civilizations"][i]["color"])


## Colour used to tell *teams* apart on the battlefield (independent of civilization).
func team_color(t: int) -> Color:
	var cols := [Color(0.25, 0.62, 1.0), Color(1.0, 0.3, 0.28), Color(0.98, 0.82, 0.2)]
	return cols[t % 3]


func building_cost(id: String, level: int) -> Dictionary:
	var b: Dictionary = data["buildings"][id]
	return _scaled_cost(b["cost"], float(b["growth"]), level)


func upgrade_cost(id: String, level: int) -> Dictionary:
	var u: Dictionary = data["upgrades"][id]
	return _scaled_cost(u["cost"], float(u["growth"]), level)


func _scaled_cost(base: Dictionary, growth: float, level: int) -> Dictionary:
	var out := {}
	var mult := pow(growth, level)
	for k in base.keys():
		out[k] = int(round(float(base[k]) * mult))
	return out
