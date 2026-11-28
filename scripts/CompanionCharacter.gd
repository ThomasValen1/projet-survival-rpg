extends Node3D
class_name CompanionCharacter

@export var char_index: int = 1 # 0 = Chris, 1 = Jill, 2 = Barry
@onready var vest_mesh: MeshInstance3D = $VisualRoot/Body/Vest
@onready var band_mesh: MeshInstance3D = $VisualRoot/Head/Band
@onready var name_label: Label = $BillboardHUD/SubViewport/Panel/VBox/NameLabel
@onready var hp_label: Label = $BillboardHUD/SubViewport/Panel/VBox/HpLabel

func _ready() -> void:
	update_appearance()

func update_appearance() -> void:
	if char_index < 0 or char_index >= GameState.characters.size():
		return
	
	var char_data = GameState.characters[char_index]
	var col: Color = char_data["accent_color"]
	var c_name: String = char_data["short_name"].to_upper()
	var hp: int = char_data.get("hp", 100)
	var max_hp: int = char_data.get("max_hp", 100)
	
	# Apply accent color to vest and head band
	if is_instance_valid(vest_mesh):
		var mat = StandardMaterial3D.new()
		mat.albedo_color = col
		mat.roughness = 0.5
		vest_mesh.material_override = mat
	
	if is_instance_valid(band_mesh):
		var bmat = StandardMaterial3D.new()
		bmat.albedo_color = col
		band_mesh.material_override = bmat
	
	if is_instance_valid(name_label):
		name_label.text = c_name
		name_label.add_theme_color_override("font_color", col)
	
	if is_instance_valid(hp_label):
		hp_label.text = "PV: %d / %d" % [hp, max_hp]

