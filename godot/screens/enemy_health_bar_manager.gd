
extends Node3D
## Enemy health bars for a crowded split-screen game.
##
## Regular enemies: floating health bars above their heads.
## Bars appear after damage, stay visible, then fade.
##
## Boss: screen-space health bar.

@export var enemy_groups: Array[String] = [
	"enemies",
	"gate_minions",
	"boss_summons"
]

@export var show_seconds: float = 4.0
@export var fade_seconds: float = 0.8
@export var max_distance: float = 9.0

@export var show_when_full: bool = false
@export var bar_width_factor: float = 0.5

@export var boss_group: String = "boss"
@export var boss_name: String = "SKELETON MAGE"

@export_range(0.0, 1.0) var boss_bar_anchor_y: float = 0.5
@export var boss_bar_width: float = 460.0

const SHADER_CODE = """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;

instance uniform float ratio = 1.0;
instance uniform float opacity = 1.0;

uniform vec4 fill_color : source_color = vec4(0.85, 0.12, 0.12, 1.0);
uniform vec4 back_color : source_color = vec4(0.05, 0.05, 0.05, 0.75);
uniform vec4 border_color : source_color = vec4(0.0, 0.0, 0.0, 0.95);
uniform vec2 border = vec2(0.012, 0.16);

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}

void fragment() {
	vec4 c = back_color;

	if (UV.x <= ratio) {
		c = fill_color;
	}

	if (UV.x < border.x || UV.x > 1.0 - border.x || UV.y < border.y || UV.y > 1.0 - border.y) {
		c = border_color;
	}

	ALBEDO = c.rgb;
	ALPHA = c.a * opacity;
}
"""

var material: ShaderMaterial
var tracked: Dictionary = {}
var scan_timer: float = 0.0

var player1
var player2

# Boss UI
var boss_panel: PanelContainer
var boss_name_label: Label
var boss_bar: ProgressBar
var boss_fill: StyleBoxFlat
var boss_hp_label: Label
var boss_status: Label
var boss_max_seen: float = 0.0


func _ready() -> void:
	var shader = Shader.new()
	shader.code = SHADER_CODE

	material = ShaderMaterial.new()
	material.shader = shader

	build_boss_ui()

	print("ENEMY HEALTH BAR MANAGER READY")


func _process(delta: float) -> void:
	if player1 == null or not is_instance_valid(player1):
		player1 = get_tree().get_first_node_in_group("player1")

	if player2 == null or not is_instance_valid(player2):
		player2 = get_tree().get_first_node_in_group("player2")

	scan_timer -= delta

	if scan_timer <= 0.0:
		scan_timer = 0.3
		scan_for_enemies()

	for id in tracked.keys():
		update_enemy(id)

	update_boss(delta)


# ============================================================
# PROPERTY HELPERS
# ============================================================

func has_property(object: Object, property_name: String) -> bool:
	if object == null or not is_instance_valid(object):
		return false

	for property in object.get_property_list():
		if property["name"] == property_name:
			return true

	return false


func get_optional_property(object: Object, property_name: String):
	if has_property(object, property_name):
		return object.get(property_name)

	return null


func get_enemy_hp(enemy: Object) -> float:
	if has_property(enemy, "current_health"):
		return float(enemy.get("current_health"))

	if has_property(enemy, "health"):
		return float(enemy.get("health"))

	return 0.0


func get_enemy_max_hp(enemy: Object, fallback: float) -> float:
	var max_value = get_optional_property(enemy, "max_health")

	if max_value != null:
		return max(float(max_value), fallback)

	if has_property(enemy, "current_health") and has_property(enemy, "health"):
		return max(float(enemy.get("health")), fallback)

	return max(fallback, 1.0)


func enemy_is_dead(enemy: Object) -> bool:
	return (
		get_optional_property(enemy, "is_dead") == true
		or get_optional_property(enemy, "is_dying") == true
	)


# ============================================================
# ENEMY SCANNING
# ============================================================

func scan_for_enemies() -> void:
	for group_name in enemy_groups:
		for enemy in get_tree().get_nodes_in_group(group_name):
			if not is_instance_valid(enemy):
				continue

			var id = enemy.get_instance_id()

			if tracked.has(id):
				continue

			if enemy.is_in_group(boss_group):
				continue

			if not has_property(enemy, "health") and not has_property(enemy, "current_health"):
				continue

			register_enemy(enemy)


func register_enemy(enemy: Node) -> void:
	var quad = QuadMesh.new()
	quad.size = Vector2(0.5, 0.06)

	var mesh = MeshInstance3D.new()
	mesh.mesh = quad
	mesh.material_override = material
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# Visible to both split-screen cameras.
	mesh.layers = 3
	mesh.visible = false

	add_child(mesh)

	mesh.set_instance_shader_parameter("ratio", 1.0)
	mesh.set_instance_shader_parameter("opacity", 0.0)

	var hp = get_enemy_hp(enemy)
	var max_hp = get_enemy_max_hp(enemy, hp)

	var id = enemy.get_instance_id()

	tracked[id] = {
		"enemy": enemy,
		"mesh": mesh,
		"quad": quad,
		"last_hp": hp,
		"max_hp": max_hp,
		"last_hit": -100000.0,
		"top": -1.0
	}

	connect_enemy_health_signal(enemy, id)

	print(
		"HEALTH BAR REGISTERED: ",
		enemy.name,
		" | HP: ",
		hp,
		"/",
		max_hp
	)


# ============================================================
# HEALTH SIGNAL CONNECTION
# ============================================================

func connect_enemy_health_signal(enemy: Node, id: int) -> void:
	if not is_instance_valid(enemy):
		return

	if not enemy.has_signal("health_changed"):
		print("WARNING: ", enemy.name, " has no health_changed signal.")
		return

	var callback = Callable(
		self,
		"_on_enemy_health_changed"
	).bind(id)

	if enemy.is_connected("health_changed", callback):
		return

	var result = enemy.connect("health_changed", callback)

	if result == OK:
		print("HEALTH SIGNAL CONNECTED: ", enemy.name)
	else:
		push_warning(
			"Could not connect health_changed for " + enemy.name
		)


func _on_enemy_health_changed(
	current_health: float,
	maximum_health: float,
	id: int
) -> void:
	if not tracked.has(id):
		print("WARNING: Health signal received for an untracked enemy.")
		return

	var data = tracked[id]
	var old_hp = float(data["last_hp"])

	if current_health < old_hp - 0.001:
		data["last_hit"] = Time.get_ticks_msec() / 1000.0

		print(
			"HEALTH BAR ACTIVATED BY DAMAGE: ",
			data["enemy"].name,
			" | ",
			current_health,
			"/",
			maximum_health
		)

	data["last_hp"] = current_health
	data["max_hp"] = max(
		float(data["max_hp"]),
		maximum_health,
		current_health
	)


# ============================================================
# FLOATING HEALTH BARS
# ============================================================

func update_enemy(id: int) -> void:
	if not tracked.has(id):
		return

	var data = tracked[id]
	var enemy = data["enemy"]
	var mesh: MeshInstance3D = data["mesh"]

	if not is_instance_valid(enemy):
		if is_instance_valid(mesh):
			mesh.queue_free()

		tracked.erase(id)
		return

	var hp = get_enemy_hp(enemy)

	data["max_hp"] = max(
		float(data["max_hp"]),
		get_enemy_max_hp(enemy, float(data["max_hp"]))
	)

	# Fallback damage detection.
	if hp < float(data["last_hp"]) - 0.001:
		data["last_hit"] = Time.get_ticks_msec() / 1000.0

	data["last_hp"] = hp

	var dead = enemy_is_dead(enemy)
	var alpha: float = 0.0

	# IMPORTANT:
	# Do not require fight_started or is_awake.
	# Those properties control enemy AI, not health-bar visibility.

	if not dead and hp > 0.0:
		var age = (
			Time.get_ticks_msec() / 1000.0
			- float(data["last_hit"])
		)

		if show_when_full or age < show_seconds:
			alpha = 1.0

		elif age < show_seconds + fade_seconds:
			if fade_seconds > 0.0:
				alpha = 1.0 - (
					(age - show_seconds) / fade_seconds
				)

	# Distance check.
	if alpha > 0.0:
		var distance = nearest_player_distance(enemy)

		if distance > max_distance:
			alpha = 0.0

			if age_for_debug(data) < show_seconds:
				pass

	if alpha <= 0.0:
		mesh.visible = false
		return

	# Calculate bar height once.
	if float(data["top"]) < 0.0:
		var top = compute_top(enemy)
		data["top"] = top

		var width = clampf(
			top * bar_width_factor,
			0.4,
			1.1
		)

		data["quad"].size = Vector2(
			width,
			width * 0.13
		)

	mesh.visible = true

	mesh.global_position = (
		enemy.global_position
		+ Vector3.UP * (float(data["top"]) + 0.12)
	)

	var max_hp = maxf(float(data["max_hp"]), 1.0)

	mesh.set_instance_shader_parameter(
		"ratio",
		clampf(hp / max_hp, 0.0, 1.0)
	)

	mesh.set_instance_shader_parameter("opacity", alpha)


func age_for_debug(data: Dictionary) -> float:
	return (
		Time.get_ticks_msec() / 1000.0
		- float(data["last_hit"])
	)


func compute_top(enemy: Node3D) -> float:
	var visual_root: Node = enemy

	var parent = enemy.get_parent()

	if parent != null:
		var rogue_visual = parent.get_node_or_null("Rig_Medium")

		if rogue_visual != null:
			visual_root = rogue_visual

	var top: float = 0.0
	var found: bool = false

	for m in visual_root.find_children(
		"*",
		"MeshInstance3D",
		true,
		false
	):
		var box = m.get_aabb()
		var xform = m.global_transform

		for i in range(8):
			var corner = xform * box.get_endpoint(i)
			top = maxf(
				top,
				corner.y - enemy.global_position.y
			)

			found = true

	if not found or top < 0.3 or top > 5.0:
		return 1.0

	return top


func nearest_player_distance(node: Node3D) -> float:
	var best = INF

	for p in [player1, player2]:
		if p != null and is_instance_valid(p):
			best = minf(
				best,
				node.global_position.distance_to(p.global_position)
			)

	return best


# ============================================================
# BOSS BAR
# ============================================================

func build_boss_ui() -> void:
	var layer = CanvasLayer.new()
	layer.layer = 9
	add_child(layer)

	boss_panel = PanelContainer.new()
	boss_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	boss_panel.visible = false

	var style = StyleBoxFlat.new()
	style.bg_color = Color(0, 0, 0, 0.65)
	style.set_corner_radius_all(8)
	style.content_margin_left = 12
	style.content_margin_right = 12
	style.content_margin_top = 5
	style.content_margin_bottom = 6

	boss_panel.add_theme_stylebox_override("panel", style)

	layer.add_child(boss_panel)

	boss_panel.anchor_left = 0.5
	boss_panel.anchor_right = 0.5
	boss_panel.anchor_top = boss_bar_anchor_y
	boss_panel.anchor_bottom = boss_bar_anchor_y
	boss_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	boss_panel.grow_vertical = Control.GROW_DIRECTION_BOTH

	var box = VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	boss_panel.add_child(box)

	boss_name_label = Label.new()
	boss_name_label.text = boss_name
	boss_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	boss_name_label.add_theme_font_size_override("font_size", 15)
	boss_name_label.add_theme_color_override(
		"font_color",
		Color(0.85, 0.65, 1.0)
	)
	box.add_child(boss_name_label)

	boss_bar = ProgressBar.new()
	boss_bar.custom_minimum_size = Vector2(boss_bar_width, 18)
	boss_bar.show_percentage = false
	boss_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var back = StyleBoxFlat.new()
	back.bg_color = Color(0.08, 0.06, 0.1, 0.95)
	back.set_corner_radius_all(4)

	boss_fill = StyleBoxFlat.new()
	boss_fill.bg_color = Color(0.7, 0.3, 1.0)
	boss_fill.set_corner_radius_all(4)

	boss_bar.add_theme_stylebox_override("background", back)
	boss_bar.add_theme_stylebox_override("fill", boss_fill)
	box.add_child(boss_bar)

	boss_hp_label = Label.new()
	boss_hp_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	boss_hp_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	boss_hp_label.add_theme_font_size_override("font_size", 13)
	boss_hp_label.add_theme_color_override(
		"font_outline_color",
		Color.BLACK
	)
	boss_hp_label.add_theme_constant_override("outline_size", 5)
	boss_hp_label.mouse_filter = Control.MOUSE_FILTER_IGNORE

	boss_bar.add_child(boss_hp_label)
	boss_hp_label.set_anchors_and_offsets_preset(
		Control.PRESET_FULL_RECT
	)

	boss_status = Label.new()
	boss_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	boss_status.add_theme_font_size_override("font_size", 13)
	boss_status.add_theme_color_override(
		"font_color",
		Color(0.55, 0.8, 1.0)
	)
	box.add_child(boss_status)


func update_boss(delta: float) -> void:
	var boss = get_tree().get_first_node_in_group(boss_group)

	if (
		boss == null
		or not is_instance_valid(boss)
		or not has_property(boss, "health")
	):
		boss_panel.visible = false
		return

	var hp = float(boss.get("health"))
	var awake = get_optional_property(boss, "fight_started")
	var dying = enemy_is_dead(boss)

	if awake != true or dying or hp <= 0.0:
		boss_panel.visible = false
		return

	boss_panel.visible = true

	var max_value = get_optional_property(boss, "max_health")

	boss_max_seen = maxf(boss_max_seen, hp)
	var max_hp = boss_max_seen

	if max_value != null:
		max_hp = maxf(float(max_value), hp)

	max_hp = maxf(max_hp, 1.0)

	boss_bar.max_value = max_hp
	boss_bar.value = lerpf(
		boss_bar.value,
		hp,
		minf(1.0, delta * 6.0)
	)

	boss_hp_label.text = "%d / %d" % [
		int(ceil(hp)),
		int(round(max_hp))
	]

	# Shielded while summons remain alive.
	var alive = 0
	var summons = get_optional_property(boss, "active_summons")

	if summons is Array:
		for s in summons:
			if is_instance_valid(s) and not enemy_is_dead(s):
				alive += 1

	if alive > 0:
		boss_status.text = "Shielded by %d summon%s - defeat them!" % [
			alive,
			"" if alive == 1 else "s"
		]

		boss_fill.bg_color = Color(0.45, 0.55, 0.75)

	else:
		boss_status.text = ""
		boss_fill.bg_color = Color(0.7, 0.3, 1.0)
