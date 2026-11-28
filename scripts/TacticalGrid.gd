extends Node3D
class_name TacticalGrid

@export var cell_size: float = 1.0
@export var min_x: float = -5.5
@export var max_x: float = 5.5
@export var min_z: float = -6.5
@export var max_z: float = 6.5
@export var grid_color: Color = Color(0.2, 0.75, 1.0, 0.45)
@export var highlight_color: Color = Color(1.0, 0.8, 0.2, 0.6)

var mesh_instance: MeshInstance3D = null

func _ready() -> void:
	visible = false
	_create_grid_mesh()
	GameState.combat_started.connect(_on_combat_started)

func _create_grid_mesh() -> void:
	mesh_instance = MeshInstance3D.new()
	add_child(mesh_instance)
	
	var im = ImmediateMesh.new()
	mesh_instance.mesh = im
	
	var mat = StandardMaterial3D.new()
	mat.shading_mode = StandardMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = grid_color
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh_instance.material_override = mat
	
	im.clear_surfaces()
	im.surface_begin(Mesh.PRIMITIVE_LINES)
	
	var y = 0.03 # slightly above floor
	
	# Horizontal lines (along X)
	var z = min_z
	while z <= max_z + 0.01:
		im.surface_add_vertex(Vector3(min_x, y, z))
		im.surface_add_vertex(Vector3(max_x, y, z))
		z += cell_size
	
	# Vertical lines (along Z)
	var x = min_x
	while x <= max_x + 0.01:
		im.surface_add_vertex(Vector3(x, y, min_z))
		im.surface_add_vertex(Vector3(x, y, max_z))
		x += cell_size
	
	im.surface_end()

func _on_combat_started(_initiative: String, _enemy_node: Node, _enemy_stunned: bool, _player_stunned: bool) -> void:
	visible = true

func hide_grid() -> void:
	visible = false

