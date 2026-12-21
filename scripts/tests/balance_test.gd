extends Node
## Fairness check: mirror matches (same civ both sides) and swapped pairings should not favour slot 0/1.
func run(ca: int, cb: int, seed_v: int, n: int) -> Array:
	var s := BattleSim.new()
	s.setup({"seed": seed_v, "obstacles": 8, "armies": [{"civ": ca, "size": n, "ai": true}, {"civ": cb, "size": n, "ai": true}]})
	var g := 0
	while not s.finished and g < 60 * 300:
		s.step(1.0 / 30.0); g += 1
	return [s.winner, s.team_alive[0], s.team_alive[1]]

func _ready() -> void:
	var pairs_only := "--pairs-only" in OS.get_cmdline_user_args()
	if not pairs_only:
		_mirror()
	_pairs()
	get_tree().quit()

func _mirror() -> void:
	print("== MIRROR (same civ both sides, 100v100) : wins slot0 / slot1 over 8 seeds ==")
	for c in range(3):
		var w := [0, 0]
		for sd in range(1, 9):
			var r := run(c, c, sd, 100)
			if r[0] >= 0: w[r[0]] += 1
		print("civ %d vs civ %d : %d / %d" % [c, c, w[0], w[1]])

func _pairs() -> void:
	print("== PAIRINGS (both orders, 100v100, 6 seeds): wins of civ A / civ B ==")
	for pair in [[0, 1], [1, 2], [2, 0]]:
		var a_wins := 0
		var b_wins := 0
		for sd in range(1, 7):
			var r1 := run(pair[0], pair[1], sd, 100)
			if r1[0] == 0: a_wins += 1
			elif r1[0] == 1: b_wins += 1
			var r2 := run(pair[1], pair[0], sd, 100)
			if r2[0] == 1: a_wins += 1
			elif r2[0] == 0: b_wins += 1
		print("civ %d vs civ %d : %d / %d" % [pair[0], pair[1], a_wins, b_wins])
