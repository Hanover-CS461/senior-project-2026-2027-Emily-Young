extends Node
## Autoload this as "DungeonProgress" (Project Settings > Globals > Autoload).
##
## Holds everything the Quest Master UI needs to know:
##   * the dungeon list (one playable: The Sealed Sanctum, two sealed placeholders)
##   * the difficulty tiers and their scaling multipliers
##   * which dungeon/difficulty combos have been cleared (saved to disk)
##   * the "current run" so the dungeon can read its difficulty scaling

signal progress_changed
## Connect your gold/XP system to this one - it fires once per successful clear.
signal run_completed(dungeon_id: String, difficulty: int, first_clear: bool)

const SAVE_PATH := "user://dungeon_progress.cfg"

## Scaling keys: enemy_health / enemy_damage / boss_health (multipliers),
## boss_resurrections (extra lives for the boss), reward (gold/xp multiplier).
const DIFFICULTIES := [
	{
		"id": "normal",
		"name": "Normal",
		"color": Color(0.55, 0.85, 0.6),
		"enemy_health": 1.0,
		"enemy_damage": 1.0,
		"boss_health": 1.0,
		"boss_resurrections": 0,
		"reward": 1.0,
		"blurb": "The Sanctum as the Archivists left it. A fair fight for fresh delvers.",
	},
	{
		"id": "hard",
		"name": "Hard",
		"color": Color(1.0, 0.72, 0.3),
		"enemy_health": 1.5,
		"enemy_damage": 1.25,
		"boss_health": 1.5,
		"boss_resurrections": 0,
		"reward": 1.5,
		"blurb": "The dead hit harder and take more killing. Veyl's ward holds longer.",
	},
	{
		"id": "nightmare",
		"name": "Nightmare",
		"color": Color(1.0, 0.3, 0.25),
		"enemy_health": 2.2,
		"enemy_damage": 1.6,
		"boss_health": 2.4,
		"boss_resurrections": 1,
		"reward": 2.5,
		"blurb": "The Sanctum remembers every intruder. Veyl rises one extra time.",
	},
]

## "requires" is "dungeon_id:difficulty_index" - that clear unlocks the dungeon.
## "scene" is filled in by the QuestMasterUI inspector (sealed_sanctum_scene).
const DUNGEONS := [
	{
		"id": "sealed_sanctum",
		"name": "The Sealed Sanctum",
		"subtitle": "Vault of the Hollow Magister",
		"available": true,
		"requires": "",
		"scene": "",
		"story":
		"Beneath Virelune lies a vault the old Archivists locked with four pylons - Seal, Fire, Ice and Heal. They meant to keep something in. Now the dead stir behind the gates, and the Hollow Magister Ossuarch Veyl waits at the heart of the Sanctum, bound to a soul he refuses to lose.",
		"objectives":
		[
			"Break through the Minion Den",
			"Solve the Ancient Seal to open the way",
			"Cut down the Rogue's Gallery",
			"Claim an altar's blessing before the final door",
			"Unmake Ossuarch Veyl - destroy his Soul Phylactery",
		],
		"rewards": {"gold": 250, "xp": 400, "items": ["Sealbreaker's Mark"]},
		"first_clear": "Title: Sealbreaker",
	},
	{
		"id": "drowned_vaults",
		"name": "The Drowned Vaults",
		"subtitle": "Flooded halls beneath the harbour",
		"available": false,
		"requires": "sealed_sanctum:0",
		"scene": "",
		"story": "",
		"objectives": [],
		"rewards": {"gold": 0, "xp": 0, "items": []},
		"first_clear": "",
	},
	{
		"id": "emberforge_depths",
		"name": "Emberforge Depths",
		"subtitle": "The furnace that never cooled",
		"available": false,
		"requires": "sealed_sanctum:1",
		"scene": "",
		"story": "",
		"objectives": [],
		"rewards": {"gold": 0, "xp": 0, "items": []},
		"first_clear": "",
	},
]

var _clears := {}  # "dungeon_id:difficulty" -> {"clears": int, "best": float seconds}
var _scene_paths := {}  # dungeon_id -> res:// path (set by QuestMasterUI)
var _run := {}  # the run currently in progress (empty when none)


func _ready() -> void:
	load_progress()


# ------------------------------------------------------------------ data access
func get_dungeons() -> Array:
	return DUNGEONS


func get_difficulties() -> Array:
	return DIFFICULTIES


func get_dungeon(id: String) -> Dictionary:
	for d in DUNGEONS:
		if d["id"] == id:
			return d
	return {}


func set_scene_path(id: String, path: String) -> void:
	_scene_paths[id] = path


func get_scene_path(id: String) -> String:
	if _scene_paths.has(id) and String(_scene_paths[id]) != "":
		return _scene_paths[id]
	return String(get_dungeon(id).get("scene", ""))


# ------------------------------------------------------------------ progress queries
func _key(id: String, diff: int) -> String:
	return "%s:%d" % [id, diff]


func clears(id: String, diff: int) -> int:
	return int(_clears.get(_key(id, diff), {}).get("clears", 0))


func is_cleared(id: String, diff: int) -> bool:
	return clears(id, diff) > 0


func best_time(id: String, diff: int) -> float:
	return float(_clears.get(_key(id, diff), {}).get("best", 0.0))


## Highest difficulty index cleared for a dungeon, or -1.
func highest_cleared(id: String) -> int:
	var best := -1
	for i in range(DIFFICULTIES.size()):
		if is_cleared(id, i):
			best = i
	return best


func is_dungeon_unlocked(id: String) -> bool:
	var d := get_dungeon(id)
	if d.is_empty() or not bool(d.get("available", false)):
		return false
	var req := String(d.get("requires", ""))
	if req == "":
		return true
	var parts := req.split(":")
	return is_cleared(parts[0], int(parts[1]))


func lock_reason(id: String) -> String:
	var d := get_dungeon(id)
	if d.is_empty():
		return ""
	if not bool(d.get("available", false)):
		return "Sealed. The board has no word on this place yet."
	var req := String(d.get("requires", ""))
	if req != "":
		var parts := req.split(":")
		var need := get_dungeon(parts[0])
		return (
			"Clear %s on %s to unlock."
			% [need.get("name", "?"), DIFFICULTIES[int(parts[1])]["name"]]
		)
	return ""


func is_difficulty_unlocked(id: String, diff: int) -> bool:
	return diff <= 0 or is_cleared(id, diff - 1)


func difficulty_lock_reason(diff: int) -> String:
	if diff <= 0:
		return ""
	return "Clear %s first to unlock." % DIFFICULTIES[diff - 1]["name"]


func reward_lines(id: String, diff: int) -> Array[String]:
	var lines: Array[String] = []
	var d := get_dungeon(id)
	if d.is_empty():
		return lines
	var r: Dictionary = d["rewards"]
	var m := float(DIFFICULTIES[diff]["reward"])
	lines.append("%d gold" % int(round(float(r["gold"]) * m)))
	lines.append("%d XP" % int(round(float(r["xp"]) * m)))
	for item in r["items"]:
		lines.append(String(item))
	if not is_cleared(id, diff) and String(d.get("first_clear", "")) != "":
		lines.append("First clear bonus - %s" % d["first_clear"])
	return lines


# ------------------------------------------------------------------ the current run
func begin_run(id: String, diff: int) -> void:
	_run = {"id": id, "difficulty": diff, "start_ms": Time.get_ticks_msec(), "recorded": false}


func has_run() -> bool:
	return not _run.is_empty()


func current_dungeon_id() -> String:
	return String(_run.get("id", ""))


func current_difficulty_index() -> int:
	return int(_run.get("difficulty", 0))


func current_difficulty_name() -> String:
	return String(DIFFICULTIES[current_difficulty_index()]["name"])


## Scaling multiplier for the current run (1.0 if you launched the dungeon directly).
func mult(key: String) -> float:
	if _run.is_empty():
		return 1.0
	return float(DIFFICULTIES[current_difficulty_index()].get(key, 1.0))


func extra(key: String) -> int:
	if _run.is_empty():
		return 0
	return int(DIFFICULTIES[current_difficulty_index()].get(key, 0))


## Call once when the boss dies (victory_screen.gd does this for you).
## Returns {} if there was no run or it was already recorded.
func record_clear() -> Dictionary:
	if _run.is_empty() or bool(_run.get("recorded", false)):
		return {}
	_run["recorded"] = true
	var id := String(_run["id"])
	var diff := int(_run["difficulty"])
	var secs := (Time.get_ticks_msec() - int(_run["start_ms"])) / 1000.0
	var rec: Dictionary = _clears.get(_key(id, diff), {"clears": 0, "best": 0.0})
	var first := int(rec["clears"]) == 0
	var rewards := reward_lines(id, diff)
	rec["clears"] = int(rec["clears"]) + 1
	if float(rec["best"]) <= 0.0 or secs < float(rec["best"]):
		rec["best"] = secs
	_clears[_key(id, diff)] = rec
	var unlocked := ""
	if first and diff + 1 < DIFFICULTIES.size():
		unlocked = String(DIFFICULTIES[diff + 1]["name"])
	save_progress()
	progress_changed.emit()
	run_completed.emit(id, diff, first)
	return {
		"dungeon": id,
		"difficulty": String(DIFFICULTIES[diff]["name"]),
		"first_clear": first,
		"time": secs,
		"rewards": rewards,
		"unlocked": unlocked,
	}


static func format_time(secs: float) -> String:
	var s := int(secs)
	var minutes: int = floori(float(s) / 60.0)
	var remaining_seconds: int = s % 60
	return "%d:%02d" % [minutes, remaining_seconds]


# ------------------------------------------------------------------ save / load
func save_progress() -> void:
	var cfg := ConfigFile.new()
	for key in _clears:
		cfg.set_value("clears", key, _clears[key])
	cfg.save(SAVE_PATH)


func load_progress() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return
	if cfg.has_section("clears"):
		for key in cfg.get_section_keys("clears"):
			_clears[key] = cfg.get_value("clears", key)
	progress_changed.emit()


## Debug helpers - handy while testing the board.
func reset_progress() -> void:
	_clears.clear()
	save_progress()
	progress_changed.emit()


func debug_mark_cleared(id: String, diff: int) -> void:
	_clears[_key(id, diff)] = {"clears": 1, "best": 300.0}
	save_progress()
	progress_changed.emit()
