extends Node
## Re-skins the two free-asset pieces we deliberately kept (they carry your scripts/physics):
##   * the stairs  -> Virelune stone / bronze
##   * the gates   -> dark iron + bronze
## Everything else in the dungeon is the new Virelune shell. Meshes that already have a
## material override (like your braziers) are left alone, so nothing scripted is disturbed.
## Paths are relative to this node's PARENT (Main).

@export var shader: Shader
@export var stone_targets: Array[NodePath] = [^"stairs-wide2"]
@export var iron_targets: Array[NodePath] = [
	^"gate-metal-bars3",
	^"Dungeon1Map/Minion_Den/den_entrance/gate-metal-bars2",
	^"RogueRoom/RogueDoor",
	^"RogueRoom/BossDoor",
	^"RogueRoom/RogueDoor2",
	^"RogueRoom/ExitGate",
]
## Tweak live in the inspector if too much / too little turns bronze.
@export var bronze_sat_lo := 0.22
@export var bronze_sat_hi := 0.5
@export var rune_glow := 0.9

var _cache := {}
var _cull_shader: Shader


func _ready() -> void:
	if shader == null:
		push_warning("VireluneSkin: assign virelune_stone.gdshader to `shader`.")
		return
	var parent := get_parent()
	for p in stone_targets:
		var n := parent.get_node_or_null(p)
		if n:
			_skin_tree(n, false)
	for p in iron_targets:
		var n := parent.get_node_or_null(p)
		if n:
			_skin_tree(n, true)


func _skin_tree(n: Node, iron: bool) -> void:
	if n is MeshInstance3D:
		_skin_mesh(n as MeshInstance3D, iron)
	for c in n.get_children():
		_skin_tree(c, iron)


func _skin_mesh(mi: MeshInstance3D, iron: bool) -> void:
	if mi.mesh == null or mi.material_override != null:
		return
	for s in range(mi.mesh.get_surface_count()):
		if mi.get_surface_override_material(s) != null:
			continue
		mi.set_surface_override_material(s, _material_for(mi.mesh.surface_get_material(s), iron))


func _material_for(src: Material, iron: bool) -> ShaderMaterial:
	var tex: Texture2D = null
	var col := Color.WHITE
	var cull := BaseMaterial3D.CULL_BACK
	if src is BaseMaterial3D:
		tex = (src as BaseMaterial3D).albedo_texture
		col = (src as BaseMaterial3D).albedo_color
		cull = (src as BaseMaterial3D).cull_mode
	var key := "%d|%s|%d|%s" % [tex.get_instance_id() if tex else 0, col.to_html(), cull, str(iron)]
	if _cache.has(key):
		return _cache[key]
	var m := ShaderMaterial.new()
	m.shader = _shader_for_cull(cull)
	m.set_shader_parameter("orig_tex", tex)
	m.set_shader_parameter("use_tex", tex != null)
	m.set_shader_parameter("orig_color", col)
	m.set_shader_parameter("iron_mode", iron)
	m.set_shader_parameter("bronze_sat_lo", bronze_sat_lo)
	m.set_shader_parameter("bronze_sat_hi", bronze_sat_hi)
	m.set_shader_parameter("rune_glow", rune_glow)
	_cache[key] = m
	return m


## Keeps double-sided meshes double-sided.
func _shader_for_cull(cull: int) -> Shader:
	if cull == BaseMaterial3D.CULL_BACK:
		return shader
	if _cull_shader == null:
		_cull_shader = Shader.new()
		_cull_shader.code = shader.code.replace(
			"shader_type spatial;", "shader_type spatial;\nrender_mode cull_disabled;"
		)
	return _cull_shader
