extends CharacterBody3D
class_name PlayerController

@export var forward_speed: float = 4.2
@export var backward_speed: float = 2.2
@export var turn_speed: float = 3.0
@export var aim_turn_speed: float = 1.35
@export var aim_pitch_speed: float = 1.6
@export var pickup_distance: float = 1.8

var current_nearby_item: Node = null
var is_aiming: bool = false
var is_reloading: bool = false
var muzzle_flash_timer: float = 0.0
var recoil_offset: float = 0.0
var shoot_cooldown: float = 0.0
var aim_pitch: float = 0.0

# Visual references
@onready var visual_root: Node3D = $VisualRoot
@onready var vest_mesh: MeshInstance3D = $VisualRoot/Body/Vest
@onready var head_mesh: MeshInstance3D = $VisualRoot/Head
@onready var head_band_mesh: MeshInstance3D = $VisualRoot/Head/Band
@onready var aim_pivot: Node3D = $VisualRoot/AimPivot
@onready var aim_raycast: RayCast3D = $VisualRoot/AimPivot/AimRayCast
@onready var laser_beam: MeshInstance3D = $VisualRoot/AimPivot/LaserBeam
@onready var laser_dot: MeshInstance3D = $VisualRoot/AimPivot/LaserDot
@onready var muzzle_flash: Node3D = $VisualRoot/AimPivot/MuzzleFlash

var laser_beam_mat: StandardMaterial3D = null
var laser_dot_mat: StandardMaterial3D = null

# HUD references
@onready var interaction_prompt_panel: Control = $HUD/InteractionPrompt
@onready var interaction_label: Label = $HUD/InteractionPrompt/Label
@onready var char_badge_panel: PanelContainer = $HUD/CharBadge
@onready var char_badge_label: Label = $HUD/CharBadge/VBox/Label
@onready var weapon_hud: Control = $HUD/WeaponHUD
@onready var weapon_name_label: Label = $HUD/WeaponHUD/VBox/WeaponName
@onready var ammo_counter_label: Label = $HUD/WeaponHUD/VBox/AmmoCounter
@onready var reserve_ammo_label: Label = $HUD/WeaponHUD/VBox/ReserveAmmo
@onready var aim_crosshair: Control = $HUD/AimCrosshair
@onready var toast_label: Label = $HUD/ToastLabel
@onready var reload_qte: Control = $HUD/ReloadQTE

var toast_timer: float = 0.0

func _ready() -> void:
	GameState.player_node = self
	GameState.character_switched.connect(_on_character_switched)
	GameState.inventory_updated.connect(_update_weapon_hud)
	GameState.combat_started.connect(_on_combat_started)
	
	if is_instance_valid(reload_qte):
		reload_qte.qte_finished.connect(_on_reload_qte_finished)
		reload_qte.visible = false
	
	if is_instance_valid(laser_beam):
		laser_beam_mat = laser_beam.material_override as StandardMaterial3D
		laser_beam.visible = false
	if is_instance_valid(laser_dot):
		laser_dot_mat = laser_dot.material_override as StandardMaterial3D
		laser_dot.visible = false
	if is_instance_valid(muzzle_flash):
		muzzle_flash.visible = false
	if is_instance_valid(aim_crosshair):
		aim_crosshair.visible = false
	if is_instance_valid(toast_label):
		toast_label.visible = false
	
	interaction_prompt_panel.visible = false
	_update_character_appearance()
	_update_weapon_hud()

func _physics_process(delta: float) -> void:
	# Recoil smooth recovery
	if recoil_offset > 0.001:
		recoil_offset = lerp(recoil_offset, 0.0, delta * 12.0)
		visual_root.position.z = recoil_offset
	else:
		visual_root.position.z = 0.0
	
	if shoot_cooldown > 0.0:
		shoot_cooldown -= delta
	
	# Muzzle flash timeout
	if muzzle_flash_timer > 0.0:
		muzzle_flash_timer -= delta
		if muzzle_flash_timer <= 0.0 and is_instance_valid(muzzle_flash):
			muzzle_flash.visible = false
	
	# Toast notification timeout
	if toast_timer > 0.0:
		toast_timer -= delta
		if toast_timer <= 0.0 and is_instance_valid(toast_label):
			toast_label.visible = false
	
	# Movement blocking states: Inventory open, Reloading QTE active
	if GameState.is_inventory_open or is_reloading:
		velocity.x = 0.0
		velocity.z = 0.0
		move_and_slide()
		return
	
	_handle_aim_state(delta)
	_handle_movement(delta)
	_check_nearby_items()
	_handle_input()

func _handle_aim_state(delta: float) -> void:
	var wants_aim = Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) or Input.is_key_pressed(KEY_ALT)
	if is_reloading or GameState.is_inventory_open:
		wants_aim = false
	
	is_aiming = wants_aim
	
	if is_instance_valid(aim_crosshair):
		aim_crosshair.visible = is_aiming
	
	if is_aiming:
		# Vertical Pitch Aiming (Z / W / Haut = Viser vers le haut | S / Bas = Viser vers le bas)
		var pitch_input: float = 0.0
		if Input.is_action_pressed("move_forward") or Input.is_key_pressed(KEY_Z) or Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
			pitch_input += 1.0 # Haut
		if Input.is_action_pressed("move_backward") or Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
			pitch_input -= 1.0 # Bas
		
		if pitch_input != 0.0:
			aim_pitch += pitch_input * aim_pitch_speed * delta
			aim_pitch = clamp(aim_pitch, deg_to_rad(-42.0), deg_to_rad(38.0))
		
		if is_instance_valid(aim_pivot):
			aim_pivot.rotation.x = aim_pitch
		if is_instance_valid(head_mesh):
			head_mesh.rotation.x = aim_pitch * 0.55
		if is_instance_valid(vest_mesh):
			vest_mesh.rotation.x = aim_pitch * 0.3
		
		# RE4-style Laser Sight stopping at first obstacle or enemy
		_update_laser_sight()
	else:
		# Smoothly reset aim pitch back to level when not aiming
		if abs(aim_pitch) > 0.001:
			aim_pitch = lerp(aim_pitch, 0.0, delta * 9.0)
			if is_instance_valid(aim_pivot):
				aim_pivot.rotation.x = aim_pitch
			if is_instance_valid(head_mesh):
				head_mesh.rotation.x = aim_pitch * 0.55
			if is_instance_valid(vest_mesh):
				vest_mesh.rotation.x = aim_pitch * 0.3
		
		if is_instance_valid(laser_beam):
			laser_beam.visible = false
		if is_instance_valid(laser_dot):
			laser_dot.visible = false

func _update_laser_sight() -> void:
	if not is_instance_valid(aim_raycast) or not is_instance_valid(laser_beam) or not is_instance_valid(aim_pivot):
		return
	
	aim_raycast.force_raycast_update()
	var is_hit: bool = aim_raycast.is_colliding()
	var dist: float = 25.0
	var is_enemy: bool = false
	
	if is_hit:
		var hit_pt: Vector3 = aim_raycast.get_collision_point()
		var local_pt: Vector3 = aim_pivot.to_local(hit_pt)
		dist = max(0.12, -local_pt.z)
		
		var col = aim_raycast.get_collider()
		if col is ZombieController or (col and col.is_in_group("enemies")):
			is_enemy = true
	
	# Laser beam stops exactly at obstacle/enemy
	laser_beam.visible = true
	laser_beam.position = Vector3(0.0, 0.0, -dist * 0.5)
	laser_beam.scale = Vector3(1.0, dist, 1.0)
	
	# Laser dot on contact surface
	if is_instance_valid(laser_dot):
		if is_hit:
			laser_dot.visible = true
			laser_dot.position = Vector3(0.0, 0.0, -dist + 0.015)
		else:
			laser_dot.visible = false
	
	# Colors: Classic RE4 red vs. target-locked green
	var beam_col = Color(0.2, 1.0, 0.35, 0.85) if is_enemy else Color(1.0, 0.15, 0.15, 0.8)
	var dot_col = Color(0.3, 1.0, 0.45, 1.0) if is_enemy else Color(1.0, 0.2, 0.2, 1.0)
	
	if laser_beam_mat:
		laser_beam_mat.albedo_color = beam_col
	if laser_dot_mat:
		laser_dot_mat.albedo_color = dot_col

func _handle_movement(delta: float) -> void:
	# 1. Tank Controls - Rotation (Q/A = gauche, D = droite)
	var turn_input: float = 0.0
	if Input.is_action_pressed("move_left") or Input.is_key_pressed(KEY_Q) or Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		turn_input += 1.0
	if Input.is_action_pressed("move_right") or Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		turn_input -= 1.0
	
	# Slower fine rotation when aiming
	var current_turn_speed = aim_turn_speed if is_aiming else turn_speed
	if turn_input != 0.0:
		rotate_y(turn_input * current_turn_speed * delta)
	
	# When aiming, character is stationary (Z and S control vertical pitch)
	if is_aiming:
		velocity.x = move_toward(velocity.x, 0.0, forward_speed * 12.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, forward_speed * 12.0 * delta)
		move_and_slide()
		return
	
	# 2. Tank Controls - Avancer / Reculer dans l'axe du personnage (Z/W = avant, S = arrière)
	var move_input: float = 0.0
	if Input.is_action_pressed("move_forward") or Input.is_key_pressed(KEY_Z) or Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		move_input += 1.0
	if Input.is_action_pressed("move_backward") or Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		move_input -= 1.0
	
	var current_forward_speed: float = forward_speed
	if Input.is_key_pressed(KEY_SHIFT):
		current_forward_speed *= 1.35
	
	var forward_dir: Vector3 = -global_transform.basis.z
	forward_dir.y = 0.0
	forward_dir = forward_dir.normalized()
	
	if move_input > 0.0:
		velocity.x = forward_dir.x * current_forward_speed
		velocity.z = forward_dir.z * current_forward_speed
	elif move_input < 0.0:
		velocity.x = -forward_dir.x * backward_speed
		velocity.z = -forward_dir.z * backward_speed
	else:
		velocity.x = move_toward(velocity.x, 0.0, forward_speed * 10.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, forward_speed * 10.0 * delta)
	
	if not is_on_floor():
		velocity.y -= 9.8 * delta
	else:
		velocity.y = 0.0
	
	move_and_slide()

func _handle_input() -> void:
	if GameState.is_inventory_open or is_reloading:
		return
	
	# Instant character switch (Tab or F)
	if Input.is_action_just_pressed("switch_char") or (Input.is_key_pressed(KEY_TAB) and not Input.is_key_pressed(KEY_CTRL)):
		GameState.switch_to_next_character()
	
	# Pickup item (E or Space)
	if Input.is_action_just_pressed("interact") or Input.is_key_pressed(KEY_E):
		if is_instance_valid(current_nearby_item):
			var item_data = current_nearby_item.pickup()
			current_nearby_item = null
			interaction_prompt_panel.visible = false
			GameState.notify_item_pickup(item_data)
			return
	
	# Reload equipped weapon (R)
	if Input.is_action_just_pressed("reload") or Input.is_key_pressed(KEY_R):
		_try_reload()
		return

func _unhandled_input(event: InputEvent) -> void:
	if GameState.is_inventory_open or is_reloading:
		return
	
	# Single shot per click when aiming (Semi-automatic)
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		if is_aiming and shoot_cooldown <= 0.0:
			shoot_cooldown = 0.35
			_try_shoot()
			get_viewport().set_input_as_handled()
	elif event.is_action_pressed("shoot") and not event.is_echo():
		if is_aiming and shoot_cooldown <= 0.0:
			shoot_cooldown = 0.35
			_try_shoot()
			get_viewport().set_input_as_handled()
	
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_R:
			_try_reload()
			get_viewport().set_input_as_handled()

func _try_shoot() -> void:
	var weapon = GameState.get_equipped_ranged()
	if weapon.is_empty():
		_show_toast("⚠ Aucune arme à distance équipée ! Ouvrez l'inventaire [I]")
		return
	
	var cur_ammo: int = weapon.get("current_ammo", 0)
	if cur_ammo <= 0:
		_show_toast("✖ CLIC ! Chargeur vide ! [R pour recharger]")
		return
	
	# Decrement ammo by 1
	weapon["current_ammo"] = cur_ammo - 1
	GameState.weapon_fired.emit(GameState.current_char_index, weapon)
	GameState.inventory_updated.emit()
	_update_weapon_hud()
	
	# Visual Effects: Recoil & Muzzle Flash
	recoil_offset = 0.12
	muzzle_flash_timer = 0.08
	if is_instance_valid(muzzle_flash):
		muzzle_flash.visible = true
	
	# Raycast forward to check hit along current pitch & direction
	aim_raycast.force_raycast_update()
	if aim_raycast.is_colliding():
		var target = aim_raycast.get_collider()
		if target and target.has_method("take_gunshot_hit"):
			var dmg: int = weapon.get("damage", 20)
			var vuln: float = weapon.get("vulnerability_per_shot", 35.0)
			target.take_gunshot_hit(dmg, vuln)
			_show_toast("🎯 IMPACT RÉUSSI ! (%s dégâts)" % dmg)
		else:
			_show_toast("Tir dans le décor.")
	else:
		_show_toast("Tir manqué.")

func _try_reload() -> void:
	if is_reloading:
		return
	
	var weapon = GameState.get_equipped_ranged()
	if weapon.is_empty():
		_show_toast("⚠ Aucune arme à distance équipée.")
		return
	
	var cur_ammo: int = weapon.get("current_ammo", 0)
	var max_cap: int = weapon.get("mag_capacity", 0)
	if cur_ammo >= max_cap:
		_show_toast("Le chargeur est déjà plein (%d/%d)." % [cur_ammo, max_cap])
		return
	
	var ammo_id: String = weapon.get("ammo_type", "")
	var reserve: int = GameState.get_ammo_count_in_inventory(GameState.current_char_index, ammo_id)
	if reserve <= 0:
		_show_toast("✖ Aucune munition en réserve dans l'inventaire !")
		return
	
	# Start Reload QTE
	is_reloading = true
	if is_instance_valid(reload_qte):
		reload_qte.start_qte()
	else:
		GameState.reload_equipped_weapon()
		is_reloading = false
		_update_weapon_hud()

func _on_reload_qte_finished(success: bool) -> void:
	GameState.reload_equipped_weapon()
	is_reloading = false
	_update_weapon_hud()
	
	if success:
		_show_toast("★ Recharge rapide réussie ! Chargeur plein.")
	else:
		_show_toast("Culasse débloquée et arme rechargée.")

func _update_weapon_hud() -> void:
	if not is_instance_valid(weapon_hud):
		return
	
	var weapon = GameState.get_equipped_ranged()
	if weapon.is_empty():
		weapon_name_label.text = "[AUCUNE ARME ÉQUIPÉE]"
		ammo_counter_label.text = "-- / --"
		reserve_ammo_label.text = "Ouvrez l'inventaire [I]"
		weapon_name_label.add_theme_color_override("font_color", Color(0.6, 0.6, 0.6))
	else:
		var w_name: String = weapon.get("name", "Arme")
		var cur: int = weapon.get("current_ammo", 0)
		var max_cap: int = weapon.get("mag_capacity", 0)
		var ammo_id: String = weapon.get("ammo_type", "")
		var reserve: int = GameState.get_ammo_count_in_inventory(GameState.current_char_index, ammo_id)
		
		weapon_name_label.text = w_name.to_upper()
		ammo_counter_label.text = "%02d / %02d" % [cur, max_cap]
		reserve_ammo_label.text = "RÉSERVE : %d | [R] Recharger" % reserve
		
		var col = Color(0.9, 0.9, 0.9)
		if cur == 0:
			col = Color(1.0, 0.25, 0.25)
		elif cur <= 3:
			col = Color(1.0, 0.7, 0.2)
		ammo_counter_label.add_theme_color_override("font_color", col)
		weapon_name_label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.4))

func _show_toast(msg: String) -> void:
	if is_instance_valid(toast_label):
		toast_label.text = msg
		toast_label.visible = true
		toast_timer = 2.4

func _check_nearby_items() -> void:
	var items = get_tree().get_nodes_in_group("world_items")
	var closest_item: WorldItem = null
	var min_dist: float = pickup_distance
	
	for item in items:
		if is_instance_valid(item) and item is WorldItem:
			var d = global_position.distance_to(item.global_position)
			if d < min_dist:
				min_dist = d
				closest_item = item
	
	current_nearby_item = closest_item
	
	if is_instance_valid(current_nearby_item):
		interaction_prompt_panel.visible = true
		interaction_label.text = "[E / ESPACE] Ramasser : " + current_nearby_item.get_item_name()
	else:
		interaction_prompt_panel.visible = false

func _on_character_switched(_new_index: int) -> void:
	_update_character_appearance()
	_update_weapon_hud()

func _update_character_appearance() -> void:
	var cur_char = GameState.get_current_character()
	var accent_col: Color = cur_char["accent_color"]
	var char_name: String = cur_char["name"]
	
	if is_instance_valid(vest_mesh):
		var mat = StandardMaterial3D.new()
		mat.albedo_color = accent_col
		mat.roughness = 0.5
		mat.metallic = 0.1
		vest_mesh.material_override = mat
	
	if is_instance_valid(head_band_mesh):
		var bmat = StandardMaterial3D.new()
		bmat.albedo_color = accent_col
		head_band_mesh.material_override = bmat
	
	if is_instance_valid(char_badge_label):
		char_badge_label.text = char_name.to_upper()
	
	if is_instance_valid(char_badge_panel):
		var style = StyleBoxFlat.new()
		style.bg_color = Color(accent_col.r * 0.25, accent_col.g * 0.25, accent_col.b * 0.25, 0.85)
		style.border_color = accent_col
		style.border_width_left = 3
		style.border_width_top = 2
		style.border_width_right = 2
		style.border_width_bottom = 2
		style.corner_radius_top_left = 4
		style.corner_radius_top_right = 4
		style.corner_radius_bottom_right = 4
		style.corner_radius_bottom_left = 4
		char_badge_panel.add_theme_stylebox_override("panel", style)

func _on_combat_started(_init: String, _enemy: Node, _e_stun: bool, _p_stun: bool) -> void:
	_update_weapon_hud()
