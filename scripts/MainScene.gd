extends Node3D

@onready var cam01: Camera3D = $Cameras/Cam01_NE
@onready var cam02: Camera3D = $Cameras/Cam02_NW
@onready var cam03: Camera3D = $Cameras/Cam03_South
@onready var player: PlayerController = $Player
@onready var items_container: Node3D = $WorldItems
@onready var cam_label: Label = $SurveillanceUI/VBox/Header/CamLabel
@onready var rec_dot: Label = $SurveillanceUI/VBox/Header/RecDot
@onready var auto_btn: Button = $SurveillanceUI/VBox/ControlsHBox/AutoBtn
@onready var ps1_btn: Button = $SurveillanceUI/VBox/ControlsHBox/Ps1Btn
@onready var ps1_post_process: CanvasLayer = $PS1PostProcess
@onready var tactical_grid: Node3D = $TacticalGrid
@onready var companions_container: Node3D = $CompanionsContainer
@onready var combat_ui: CanvasLayer = $CombatUI

var cameras: Array[Camera3D] = []
var cam_names: Array[String] = [
	"CAM 01 - NORD-EST",
	"CAM 02 - NORD-OUEST",
	"CAM 03 - SUD"
]

var active_cam_index: int = 0
var manual_override: bool = false
var rec_timer: float = 0.0

const WORLD_ITEM_SCENE = preload("res://scenes/WorldItem.tscn")
const COMPANION_SCENE = preload("res://scenes/CompanionCharacter.tscn")

func _ready() -> void:
	cameras = [cam01, cam02, cam03]
	GameState.item_dropped_to_world.connect(_on_item_dropped_to_world)
	GameState.combat_started.connect(_on_combat_started)
	
	if is_instance_valid(combat_ui):
		combat_ui.end_combat_requested.connect(_on_end_combat_requested)
	
	# Connect surveillance UI buttons
	$SurveillanceUI/VBox/ControlsHBox/Cam1Btn.pressed.connect(func(): _set_camera(0, true))
	$SurveillanceUI/VBox/ControlsHBox/Cam2Btn.pressed.connect(func(): _set_camera(1, true))
	$SurveillanceUI/VBox/ControlsHBox/Cam3Btn.pressed.connect(func(): _set_camera(2, true))
	auto_btn.pressed.connect(_toggle_auto_camera)
	ps1_btn.pressed.connect(_toggle_ps1_filter)
	$SurveillanceUI/VBox/ControlsHBox/InvBtn.pressed.connect(func(): $InventoryUI.toggle_inventory())
	
	_spawn_initial_items()
	_set_camera(0, false)
	
	if is_instance_valid(companions_container):
		companions_container.visible = false

func _process(delta: float) -> void:
	# Blinking REC dot
	rec_timer += delta
	if is_instance_valid(rec_dot):
		rec_dot.visible = fmod(rec_timer, 1.0) < 0.65
	
	# Manual switch key 'C'
	if Input.is_action_just_pressed("toggle_camera") or Input.is_key_pressed(KEY_C):
		# Only toggle on fresh press
		pass
	
	# Auto-switch camera based on player position if not in manual override
	if not manual_override and is_instance_valid(player):
		_update_auto_camera()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_C:
			_cycle_camera_manual()

func _update_auto_camera() -> void:
	var pos = player.global_position
	var target_cam: int = 0
	
	if pos.z > 0.5:
		target_cam = 2 # CAM 03 - Sud
	else:
		if pos.x < -0.4:
			target_cam = 1 # CAM 02 - Nord-Ouest
		else:
			target_cam = 0 # CAM 01 - Nord-Est
	
	if target_cam != active_cam_index:
		_set_camera(target_cam, false)

func _set_camera(index: int, is_manual: bool) -> void:
	active_cam_index = index
	manual_override = is_manual
	
	for i in range(cameras.size()):
		cameras[i].current = (i == active_cam_index)
	
	var mode_text = " [MANUEL]" if manual_override else " [AUTO]"
	cam_label.text = cam_names[active_cam_index] + mode_text
	auto_btn.text = "MODE: " + ("MANUEL" if manual_override else "AUTO")
	
	GameState.notify_camera_changed(active_cam_index, cam_names[active_cam_index])

func _cycle_camera_manual() -> void:
	var next_cam = (active_cam_index + 1) % cameras.size()
	_set_camera(next_cam, true)

func _toggle_auto_camera() -> void:
	if manual_override:
		_set_camera(active_cam_index, false)
	else:
		_set_camera(active_cam_index, true)

func _toggle_ps1_filter() -> void:
	ps1_post_process.visible = not ps1_post_process.visible
	ps1_btn.text = "PS1: " + ("ACTIF" if ps1_post_process.visible else "OFF")
	var col = Color(0.3, 0.9, 0.5) if ps1_post_process.visible else Color(0.7, 0.7, 0.7)
	ps1_btn.add_theme_color_override("font_color", col)

func _spawn_initial_items() -> void:
	for c in items_container.get_children():
		c.queue_free()
	
	# 1. Pistolet 9mm : on central table
	_spawn_item("pistol_9mm", Vector3(0.15, 0.95, -0.4))
	
	# 2. Fusil à pompe : on military crates (East)
	_spawn_item("shotgun", Vector3(4.8, 1.15, 1.1))
	
	# 3. Batte de baseball : near/on shelf (West)
	_spawn_item("baseball_bat", Vector3(-5.7, 1.05, 1.0))
	
	# 4. Trousse de soin : on NW desk
	_spawn_item("medkit", Vector3(-4.6, 0.95, -5.6))
	
	# 5. Balles de pistolet (x15) : on NW desk
	_spawn_item("ammo_9mm", Vector3(-4.0, 0.95, -5.9))
	
	# 6. Balles de fusil à pompe (x7) : near East crates
	_spawn_item("ammo_shotgun", Vector3(4.3, 0.15, 2.2))

func _spawn_item(item_id: String, world_pos: Vector3) -> void:
	var item_node = WORLD_ITEM_SCENE.instantiate() as WorldItem
	item_node.item_id = item_id
	item_node.position = world_pos
	items_container.add_child(item_node)

func _on_item_dropped_to_world(item_data: Dictionary, world_pos: Vector3) -> void:
	var item_node = WORLD_ITEM_SCENE.instantiate() as WorldItem
	item_node.item_id = item_data.get("item_id", "pistol_9mm")
	item_node.item_data = item_data
	item_node.position = world_pos
	items_container.add_child(item_node)

func _on_combat_started(_init: String, _enemy: Node, _e_stun: bool, _p_stun: bool) -> void:
	# Show ground grid tiles
	if is_instance_valid(tactical_grid):
		tactical_grid.visible = true
	
	# Spawn/position the 2 companions next to the active player
	_deploy_companions_for_combat()

func _deploy_companions_for_combat() -> void:
	if not is_instance_valid(companions_container) or not is_instance_valid(player):
		return
	
	for c in companions_container.get_children():
		c.queue_free()
	
	companions_container.visible = true
	var p_pos = player.global_position
	var p_rot = player.global_rotation
	var right_dir = player.global_transform.basis.x.normalized()
	var fwd_dir = -player.global_transform.basis.z.normalized()
	
	var cur_char = GameState.current_char_index
	var other_chars = []
	for i in range(3):
		if i != cur_char:
			other_chars.append(i)
	
	# Companion 1 to the left (-1.4m)
	if other_chars.size() >= 1:
		var c1 = COMPANION_SCENE.instantiate() as CompanionCharacter
		c1.char_index = other_chars[0]
		c1.position = p_pos - right_dir * 1.4 + fwd_dir * 0.2
		c1.rotation = p_rot
		companions_container.add_child(c1)
	
	# Companion 2 to the right (+1.4m)
	if other_chars.size() >= 2:
		var c2 = COMPANION_SCENE.instantiate() as CompanionCharacter
		c2.char_index = other_chars[1]
		c2.position = p_pos + right_dir * 1.4 + fwd_dir * 0.2
		c2.rotation = p_rot
		companions_container.add_child(c2)

func _on_end_combat_requested() -> void:
	if is_instance_valid(tactical_grid):
		tactical_grid.visible = false
	if is_instance_valid(companions_container):
		companions_container.visible = false
		for c in companions_container.get_children():
			c.queue_free()
	
	for enemy in get_tree().get_nodes_in_group("enemies"):
		if enemy.has_method("reset_vulnerability"):
			enemy.reset_vulnerability()
