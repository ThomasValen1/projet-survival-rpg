extends Area3D
class_name WorldItem

@export var item_id: String = "pistol_9mm"
@export var count: int = -1

var item_data: Dictionary = {}
var halo_mesh: MeshInstance3D = null
var model_root: Node3D = null
var pulse_time: float = 0.0
var base_y: float = 0.0

func _ready() -> void:
	add_to_group("world_items")
	collision_layer = 4 # Interaction layer
	collision_mask = 0
	
	if item_data.is_empty():
		item_data = GameState.create_item(item_id, count)
	
	base_y = position.y
	_build_visuals()

func set_item_data(data: Dictionary) -> void:
	item_data = data
	item_id = data.get("item_id", "pistol_9mm")
	_build_visuals()

func _build_visuals() -> void:
	# Clear previous visuals if any
	for c in get_children():
		if c is MeshInstance3D or c is Node3D and c != self:
			if c.name == "ModelRoot" or c.name == "HaloRing":
				c.queue_free()
	
	# Create ModelRoot for bobbing & rotating
	model_root = Node3D.new()
	model_root.name = "ModelRoot"
	add_child(model_root)
	
	var col = item_data.get("color", Color(0.8, 0.8, 0.2))
	
	# 3D Mesh representing the item
	match item_id:
		"pistol_9mm":
			_create_pistol_mesh(model_root)
		"shotgun":
			_create_shotgun_mesh(model_root)
		"baseball_bat":
			_create_bat_mesh(model_root)
		"medkit":
			_create_medkit_mesh(model_root)
		"ammo_9mm":
			_create_ammo_mesh(model_root, Color(0.9, 0.75, 0.2), "9mm")
		"ammo_shotgun":
			_create_ammo_mesh(model_root, Color(0.85, 0.2, 0.2), "Cal.12")
		_:
			_create_generic_box(model_root, col)
	
	# Create soft ground halo
	_create_ground_halo(col)

func _create_ground_halo(accent_color: Color) -> void:
	halo_mesh = MeshInstance3D.new()
	halo_mesh.name = "HaloRing"
	
	var cylinder = CylinderMesh.new()
	cylinder.top_radius = 0.65
	cylinder.bottom_radius = 0.7
	cylinder.height = 0.04
	halo_mesh.mesh = cylinder
	
	var mat = StandardMaterial3D.new()
	mat.shading_mode = StandardMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(accent_color.r, accent_color.g, accent_color.b, 0.35)
	mat.emission_enabled = true
	mat.emission = accent_color
	mat.emission_energy_multiplier = 0.8
	halo_mesh.material_override = mat
	
	halo_mesh.position = Vector3(0, -base_y + 0.03 if base_y < 0.5 else 0.03, 0)
	add_child(halo_mesh)

func _create_pistol_mesh(parent: Node3D) -> void:
	var slide = MeshInstance3D.new()
	var box = BoxMesh.new()
	box.size = Vector3(0.08, 0.08, 0.32)
	slide.mesh = box
	var mat_metal = StandardMaterial3D.new()
	mat_metal.albedo_color = Color(0.2, 0.22, 0.25)
	mat_metal.metallic = 0.85
	mat_metal.roughness = 0.3
	slide.material_override = mat_metal
	parent.add_child(slide)
	
	var grip = MeshInstance3D.new()
	var grip_box = BoxMesh.new()
	grip_box.size = Vector3(0.07, 0.16, 0.1)
	grip.mesh = grip_box
	var mat_grip = StandardMaterial3D.new()
	mat_grip.albedo_color = Color(0.12, 0.12, 0.12)
	grip.material_override = mat_grip
	grip.position = Vector3(0, -0.1, 0.08)
	grip.rotation_degrees.x = 15
	parent.add_child(grip)

func _create_shotgun_mesh(parent: Node3D) -> void:
	var barrel = MeshInstance3D.new()
	var cyl = CylinderMesh.new()
	cyl.top_radius = 0.04
	cyl.bottom_radius = 0.04
	cyl.height = 0.75
	barrel.mesh = cyl
	barrel.rotation_degrees.x = 90
	var mat_barrel = StandardMaterial3D.new()
	mat_barrel.albedo_color = Color(0.15, 0.17, 0.18)
	mat_barrel.metallic = 0.9
	barrel.material_override = mat_barrel
	parent.add_child(barrel)
	
	var stock = MeshInstance3D.new()
	var sbox = BoxMesh.new()
	sbox.size = Vector3(0.07, 0.12, 0.35)
	stock.mesh = sbox
	var mat_wood = StandardMaterial3D.new()
	mat_wood.albedo_color = Color(0.42, 0.22, 0.1)
	mat_wood.roughness = 0.6
	stock.material_override = mat_wood
	stock.position = Vector3(0, -0.04, 0.45)
	parent.add_child(stock)

func _create_bat_mesh(parent: Node3D) -> void:
	var bat = MeshInstance3D.new()
	var cyl = CylinderMesh.new()
	cyl.top_radius = 0.065
	cyl.bottom_radius = 0.03
	cyl.height = 0.8
	bat.mesh = cyl
	bat.rotation_degrees.z = 45
	var mat_wood = StandardMaterial3D.new()
	mat_wood.albedo_color = Color(0.8, 0.68, 0.48)
	mat_wood.roughness = 0.5
	bat.material_override = mat_wood
	parent.add_child(bat)

func _create_medkit_mesh(parent: Node3D) -> void:
	var body = MeshInstance3D.new()
	var box = BoxMesh.new()
	box.size = Vector3(0.35, 0.25, 0.14)
	body.mesh = box
	var mat_case = StandardMaterial3D.new()
	mat_case.albedo_color = Color(0.92, 0.94, 0.92)
	mat_case.roughness = 0.3
	body.material_override = mat_case
	parent.add_child(body)
	
	var cross_v = MeshInstance3D.new()
	var cv = BoxMesh.new()
	cv.size = Vector3(0.06, 0.18, 0.15)
	cross_v.mesh = cv
	var mat_red = StandardMaterial3D.new()
	mat_red.albedo_color = Color(0.85, 0.15, 0.15)
	cross_v.material_override = mat_red
	parent.add_child(cross_v)
	
	var cross_h = MeshInstance3D.new()
	var ch = BoxMesh.new()
	ch.size = Vector3(0.18, 0.06, 0.15)
	cross_h.mesh = ch
	cross_h.material_override = mat_red
	parent.add_child(cross_h)

func _create_ammo_mesh(parent: Node3D, col: Color, _label: String) -> void:
	var box = MeshInstance3D.new()
	var bmesh = BoxMesh.new()
	bmesh.size = Vector3(0.24, 0.15, 0.16)
	box.mesh = bmesh
	var mat = StandardMaterial3D.new()
	mat.albedo_color = col
	mat.metallic = 0.4
	mat.roughness = 0.4
	box.material_override = mat
	parent.add_child(box)

func _create_generic_box(parent: Node3D, col: Color) -> void:
	var box = MeshInstance3D.new()
	var bmesh = BoxMesh.new()
	bmesh.size = Vector3(0.25, 0.25, 0.25)
	box.mesh = bmesh
	var mat = StandardMaterial3D.new()
	mat.albedo_color = col
	box.material_override = mat
	parent.add_child(box)

func _process(delta: float) -> void:
	pulse_time += delta
	
	# Gentle rotation and bobbing for the item model
	if is_instance_valid(model_root):
		model_root.rotation.y += delta * 1.2
		model_root.position.y = sin(pulse_time * 2.5) * 0.05
	
	# Gentle pulsing for ground halo
	if is_instance_valid(halo_mesh):
		var scale_factor = 1.0 + sin(pulse_time * 3.0) * 0.1
		halo_mesh.scale = Vector3(scale_factor, 1.0, scale_factor)

func get_item_name() -> String:
	var n: String = item_data.get("name", "Objet inconnu")
	if item_data.get("count", 1) > 1:
		n += " (×" + str(item_data["count"]) + ")"
	return n

func pickup() -> Dictionary:
	var data = item_data
	queue_free()
	return data
