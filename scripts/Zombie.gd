extends CharacterBody3D
class_name ZombieController

signal vulnerability_changed(current: float, max_val: float)

@export var max_hp: int = 60
var hp: int = 60
var vulnerability: float = 0.0 # 0.0 to 100.0
var is_stunned: bool = false

# Visual nodes
@onready var visual_root: Node3D = $VisualRoot
@onready var body_mesh: MeshInstance3D = $VisualRoot/Body
@onready var head_mesh: MeshInstance3D = $VisualRoot/Head

# Screen-space HUD (Layer 6: above PS1 post-processing filter, crisp unpixelated text)
@onready var screen_hud_layer: CanvasLayer = $ScreenHUD
@onready var vuln_percent_label: Label = $ScreenHUD/VulnPercentLabel

var flash_timer: float = 0.0
var idle_bob_timer: float = 0.0

func _ready() -> void:
	add_to_group("enemies")
	hp = max_hp
	if is_instance_valid(vuln_percent_label):
		vuln_percent_label.visible = false
	
	# Connect touch area for ambush combat
	$TouchArea.body_entered.connect(_on_touch_area_body_entered)
	GameState.combat_ended.connect(_on_combat_ended)

func _on_combat_ended() -> void:
	reset_vulnerability()

func reset_vulnerability() -> void:
	vulnerability = 0.0
	is_stunned = false
	if is_instance_valid(vuln_percent_label):
		vuln_percent_label.visible = false
		vuln_percent_label.text = "0%"
	vulnerability_changed.emit(0.0, 100.0)

func _process(delta: float) -> void:
	# Subtle eerie idle swaying
	idle_bob_timer += delta * 1.8
	if not GameState.is_in_combat and is_instance_valid(visual_root):
		visual_root.rotation.z = sin(idle_bob_timer) * 0.05
		visual_root.rotation.y = sin(idle_bob_timer * 0.7) * 0.08
	
	# Damage flash
	if flash_timer > 0.0:
		flash_timer -= delta
		if flash_timer <= 0.0:
			_reset_materials()
	
	# Update screen-space unprojected HUD position
	_update_screen_hud_position()

func _update_screen_hud_position() -> void:
	if not is_instance_valid(vuln_percent_label):
		return
	
	# Only display when vulnerable and outside of turn-based combat
	if vulnerability <= 0.0 or GameState.is_in_combat:
		vuln_percent_label.visible = false
		return
	
	var viewport = get_viewport()
	if not viewport:
		return
	var cam = viewport.get_camera_3d()
	if not cam:
		vuln_percent_label.visible = false
		return
	
	var head_pos = global_position + Vector3(0.0, 2.25, 0.0)
	if cam.is_position_behind(head_pos):
		vuln_percent_label.visible = false
		return
	
	var screen_pos = cam.unproject_position(head_pos)
	vuln_percent_label.visible = true
	vuln_percent_label.position = screen_pos - vuln_percent_label.size * 0.5

func _on_touch_area_body_entered(body: Node) -> void:
	if GameState.is_in_combat:
		return
	
	if body is PlayerController or body == GameState.player_node:
		# WAY 2: Enemy touches player!
		_trigger_enemy_ambush_combat()

func _trigger_enemy_ambush_combat() -> void:
	var player_stun = randf() < 0.05 # 5% chance player is stunned
	
	# Deal 10 damage to player
	var cur_char = GameState.get_current_character()
	cur_char["hp"] = max(0, cur_char.get("hp", 100) - 10)
	GameState.player_health_changed.emit(GameState.current_char_index, cur_char["hp"])
	
	if is_instance_valid(vuln_percent_label):
		vuln_percent_label.visible = false
	
	# Start combat with ENEMY initiative
	GameState.trigger_combat("enemy", self, false, player_stun)

func take_gunshot_hit(damage: int, vuln_amount: float) -> void:
	_flash_red()
	
	if GameState.is_in_combat:
		# In turn-based combat, takes direct damage
		hp = max(0, hp - damage)
		return
	
	# Out of combat: fill vulnerability gauge!
	vulnerability = clamp(vulnerability + vuln_amount, 0.0, 100.0)
	vulnerability_changed.emit(vulnerability, 100.0)
	
	_update_hud()
	
	# Check if vulnerability gauge is full!
	if vulnerability >= 100.0:
		_trigger_player_advantage_combat(damage)

func _trigger_player_advantage_combat(initial_damage: int) -> void:
	# Zombie takes ambush damage
	hp = max(0, hp - initial_damage)
	
	# 10% chance to be stunned
	is_stunned = randf() < 0.10
	
	if is_instance_valid(vuln_percent_label):
		vuln_percent_label.visible = false
	
	# Start combat with PLAYER initiative!
	GameState.trigger_combat("player", self, is_stunned, false)

func _update_hud() -> void:
	if not is_instance_valid(vuln_percent_label):
		return
	
	vuln_percent_label.text = "%d%%" % int(vulnerability)
	vuln_percent_label.visible = true
	
	# Color shift: Yellow -> Orange -> Red
	var col = Color(1.0, 0.92, 0.25) # Yellow
	if vulnerability >= 90.0:
		col = Color(1.0, 0.25, 0.2) # Deep Red
	elif vulnerability >= 50.0:
		col = Color(1.0, 0.62, 0.15) # Intense Orange
	vuln_percent_label.add_theme_color_override("font_color", col)

func _flash_red() -> void:
	flash_timer = 0.2
	var mat = StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.2, 0.2)
	mat.emission_enabled = true
	mat.emission = Color(0.9, 0.1, 0.1)
	if is_instance_valid(body_mesh):
		body_mesh.material_override = mat
	if is_instance_valid(head_mesh):
		head_mesh.material_override = mat

func _reset_materials() -> void:
	if is_instance_valid(body_mesh):
		body_mesh.material_override = null
	if is_instance_valid(head_mesh):
		head_mesh.material_override = null
