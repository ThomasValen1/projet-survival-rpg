extends Node

# Signal declarations
signal character_switched(new_index: int)
signal inventory_updated()
signal item_held_from_world(item_data: Dictionary)
signal item_dropped_to_world(item_data: Dictionary, world_pos: Vector3)
signal active_camera_changed(cam_index: int, cam_name: String)
signal combat_started(initiative: String, enemy_node: Node, enemy_stunned: bool, player_stunned: bool)
signal combat_ended()
@warning_ignore("unused_signal")
signal weapon_fired(char_index: int, weapon_data: Dictionary)
signal weapon_reloaded(char_index: int, weapon_data: Dictionary)
@warning_ignore("unused_signal")
signal player_health_changed(char_index: int, new_hp: int)

const GRID_COLS: int = 4
const GRID_ROWS: int = 5

# Item definitions templates
const ITEM_TEMPLATES: Dictionary = {
	"pistol_9mm": {
		"item_id": "pistol_9mm",
		"name": "Pistolet 9mm",
		"category": "ranged", # "melee", "ranged", "passive", "ammo"
		"stackable": false,
		"max_stack": 1,
		"mag_capacity": 15,
		"current_ammo": 15,
		"ammo_type": "ammo_9mm",
		"damage": 20,
		"vulnerability_per_shot": 35.0,
		"base_width": 3,
		"base_height": 2,
		"color": Color(0.32, 0.45, 0.55),
		"count": 1,
		"description": "Arme à distance : pistolet 9mm semi-automatique (Chargeur: 15 balles)."
	},
	"shotgun": {
		"item_id": "shotgun",
		"name": "Fusil à pompe",
		"category": "ranged",
		"stackable": false,
		"max_stack": 1,
		"mag_capacity": 7,
		"current_ammo": 7,
		"ammo_type": "ammo_shotgun",
		"damage": 45,
		"vulnerability_per_shot": 100.0,
		"base_width": 4,
		"base_height": 1,
		"color": Color(0.55, 0.35, 0.25),
		"count": 1,
		"description": "Arme à distance : calibre 12 lourd (Chargeur: 7 cartouches)."
	},
	"baseball_bat": {
		"item_id": "baseball_bat",
		"name": "Batte de baseball",
		"category": "melee",
		"stackable": false,
		"max_stack": 1,
		"damage": 25,
		"base_width": 3,
		"base_height": 1,
		"color": Color(0.78, 0.62, 0.42),
		"count": 1,
		"description": "Arme de mêlée : batte en bois solide et maniable."
	},
	"medkit": {
		"item_id": "medkit",
		"name": "Trousse de soin",
		"category": "passive",
		"stackable": false,
		"max_stack": 1,
		"base_width": 2,
		"base_height": 1,
		"color": Color(0.2, 0.68, 0.4),
		"count": 1,
		"description": "Objet passif : kit de premiers soins avec pansements et sérum."
	},
	"ammo_9mm": {
		"item_id": "ammo_9mm",
		"name": "Balles de pistolet",
		"category": "ammo",
		"stackable": true,
		"max_stack": 50,
		"base_width": 2,
		"base_height": 1,
		"color": Color(0.85, 0.65, 0.15),
		"count": 15,
		"description": "Munitions : cartouches 9mm Parabellum. Empilables."
	},
	"ammo_shotgun": {
		"item_id": "ammo_shotgun",
		"name": "Balles de fusil à pompe",
		"category": "ammo",
		"stackable": true,
		"max_stack": 20,
		"base_width": 2,
		"base_height": 1,
		"color": Color(0.78, 0.22, 0.22),
		"count": 7,
		"description": "Munitions : cartouches lourdes calibre 12. Empilables."
	}
}

# 3 Playable characters data
var characters: Array = [
	{
		"id": 0,
		"name": "Chris (Perso 1)",
		"short_name": "Chris",
		"accent_color": Color(0.18, 0.8, 0.44), # Green
		"hp": 100,
		"max_hp": 100,
		"is_stunned": false,
		"inventory": [],
		"equipment": {
			"melee": null,
			"ranged": null,
			"passive": null
		}
	},
	{
		"id": 1,
		"name": "Jill (Perso 2)",
		"short_name": "Jill",
		"accent_color": Color(0.2, 0.6, 1.0), # Blue
		"hp": 100,
		"max_hp": 100,
		"is_stunned": false,
		"inventory": [],
		"equipment": {
			"melee": null,
			"ranged": null,
			"passive": null
		}
	},
	{
		"id": 2,
		"name": "Barry (Perso 3)",
		"short_name": "Barry",
		"accent_color": Color(0.95, 0.3, 0.25), # Red
		"hp": 100,
		"max_hp": 100,
		"is_stunned": false,
		"inventory": [],
		"equipment": {
			"melee": null,
			"ranged": null,
			"passive": null
		}
	}
]

var current_char_index: int = 0
var next_instance_counter: int = 100
var is_inventory_open: bool = false

# Combat state
var is_in_combat: bool = false
var combat_initiative: String = "" # "player" or "enemy"
var combat_enemy: Node = null

# Player reference in world
var player_node: CharacterBody3D = null

func _ready() -> void:
	_setup_input_actions()
	_init_test_loadout()

func _init_test_loadout() -> void:
	# Chris (Perso 1) begins equipped with a 9mm pistol and lots of ammo for testing
	var pistol = create_item("pistol_9mm")
	pistol["grid_x"] = 0
	pistol["grid_y"] = 0
	pistol["width"] = 3
	pistol["height"] = 2
	characters[0]["inventory"].append(pistol)
	equip_item(0, pistol["instance_id"])
	
	# Add 4 stacks of 50 9mm rounds (200 bullets in total)
	var ammo_slots = [
		Vector2i(0, 2),
		Vector2i(2, 2),
		Vector2i(0, 3),
		Vector2i(2, 3),
	]
	for pos in ammo_slots:
		var ammo = create_item("ammo_9mm", 50)
		ammo["grid_x"] = pos.x
		ammo["grid_y"] = pos.y
		ammo["width"] = 2
		ammo["height"] = 1
		characters[0]["inventory"].append(ammo)
	
	inventory_updated.emit()

func _setup_input_actions() -> void:
	var actions = {
		"move_forward": [KEY_W, KEY_Z, KEY_UP],
		"move_backward": [KEY_S, KEY_DOWN],
		"move_left": [KEY_A, KEY_Q, KEY_LEFT],
		"move_right": [KEY_D, KEY_RIGHT],
		"interact": [KEY_E, KEY_SPACE],
		"switch_char": [KEY_TAB, KEY_F],
		"toggle_inventory": [KEY_I],
		"rotate_item": [KEY_R],
		"toggle_camera": [KEY_C],
		"aim": [MOUSE_BUTTON_RIGHT],
		"shoot": [MOUSE_BUTTON_LEFT],
		"reload": [KEY_R]
	}
	
	for action_name in actions:
		if not InputMap.has_action(action_name):
			InputMap.add_action(action_name)
		for key in actions[action_name]:
			if key is int:
				if key == MOUSE_BUTTON_LEFT or key == MOUSE_BUTTON_RIGHT:
					var mb = InputEventMouseButton.new()
					mb.button_index = key
					InputMap.action_add_event(action_name, mb)
				else:
					var ev = InputEventKey.new()
					ev.physical_keycode = key
					InputMap.action_add_event(action_name, ev)

# Create an item instance
func create_item(item_id: String, count: int = -1) -> Dictionary:
	if not ITEM_TEMPLATES.has(item_id):
		push_error("Unknown item template: " + item_id)
		return {}
	
	var tmpl = ITEM_TEMPLATES[item_id]
	next_instance_counter += 1
	
	var item = {
		"instance_id": "inst_" + str(next_instance_counter),
		"item_id": item_id,
		"name": tmpl["name"],
		"category": tmpl["category"],
		"stackable": tmpl.get("stackable", false),
		"max_stack": tmpl.get("max_stack", 1),
		"mag_capacity": tmpl.get("mag_capacity", 0),
		"current_ammo": tmpl.get("current_ammo", 0),
		"ammo_type": tmpl.get("ammo_type", ""),
		"damage": tmpl.get("damage", 10),
		"vulnerability_per_shot": tmpl.get("vulnerability_per_shot", 25.0),
		"base_width": tmpl["base_width"],
		"base_height": tmpl["base_height"],
		"rotation": 0,
		"width": tmpl["base_width"],
		"height": tmpl["base_height"],
		"grid_x": 0,
		"grid_y": 0,
		"equipped": false,
		"color": tmpl["color"],
		"count": count if count > 0 else tmpl["count"],
		"description": tmpl["description"]
	}
	return item

# Calculate width and height after rotation
func get_rotated_size(base_w: int, base_h: int, rot_degrees: int) -> Vector2i:
	var r = (rot_degrees % 360 + 360) % 360
	if r == 90 or r == 270:
		return Vector2i(base_h, base_w)
	return Vector2i(base_w, base_h)

# Check if item fits in character's 5x4 grid
func can_place_item(char_index: int, item: Dictionary, target_x: int, target_y: int, target_rot: int, ignore_inst_id: String = "") -> bool:
	if char_index < 0 or char_index >= characters.size():
		return false
	
	var size = get_rotated_size(item["base_width"], item["base_height"], target_rot)
	var w = size.x
	var h = size.y
	
	# Check boundaries
	if target_x < 0 or target_y < 0:
		return false
	if target_x + w > GRID_COLS:
		return false
	if target_y + h > GRID_ROWS:
		return false
	
	# Check overlaps with existing items in this character's inventory
	var char_data = characters[char_index]
	var occupied_cells = {}
	
	for other_item in char_data["inventory"]:
		if other_item["instance_id"] == ignore_inst_id:
			continue
		var ox = other_item["grid_x"]
		var oy = other_item["grid_y"]
		var ow = other_item["width"]
		var oh = other_item["height"]
		for cx in range(ox, ox + ow):
			for cy in range(oy, oy + oh):
				occupied_cells[Vector2i(cx, cy)] = true
	
	# Verify target cells are free
	for cx in range(target_x, target_x + w):
		for cy in range(target_y, target_y + h):
			if occupied_cells.has(Vector2i(cx, cy)):
				return false
	
	return true

# Get item occupying a specific grid cell
func get_item_at_cell(char_index: int, cell_x: int, cell_y: int, ignore_inst_id: String = "") -> Dictionary:
	if char_index < 0 or char_index >= characters.size():
		return {}
	var char_data = characters[char_index]
	for item in char_data["inventory"]:
		if item.get("instance_id", "") == ignore_inst_id:
			continue
		var ox: int = item["grid_x"]
		var oy: int = item["grid_y"]
		var ow: int = item["width"]
		var oh: int = item["height"]
		if cell_x >= ox and cell_x < ox + ow and cell_y >= oy and cell_y < oy + oh:
			return item
	return {}

# Check if two items can stack together
func can_stack(item_a: Dictionary, item_b: Dictionary) -> bool:
	if item_a.is_empty() or item_b.is_empty():
		return false
	if not item_a.get("stackable", false) or not item_b.get("stackable", false):
		return false
	if item_a.get("item_id", "") != item_b.get("item_id", ""):
		return false
	return item_b.get("count", 1) < item_b.get("max_stack", 99)

# Place or move an item to a character's inventory
func place_item(char_index: int, item: Dictionary, target_x: int, target_y: int, target_rot: int, source_char_index: int = -1) -> bool:
	if not can_place_item(char_index, item, target_x, target_y, target_rot, item.get("instance_id", "")):
		return false
	
	if source_char_index >= 0 and source_char_index != char_index:
		if item.get("equipped", false):
			unequip_item(source_char_index, item["category"])
			item["equipped"] = false
		remove_item_from_character(source_char_index, item["instance_id"], false)
	elif source_char_index == char_index:
		remove_item_from_character(char_index, item["instance_id"], false)
	
	var size = get_rotated_size(item["base_width"], item["base_height"], target_rot)
	item["grid_x"] = target_x
	item["grid_y"] = target_y
	item["rotation"] = (target_rot % 360 + 360) % 360
	item["width"] = size.x
	item["height"] = size.y
	
	characters[char_index]["inventory"].append(item)
	
	if item.get("equipped", false):
		characters[char_index]["equipment"][item["category"]] = item
	
	inventory_updated.emit()
	return true

# Remove item from character
func remove_item_from_character(char_index: int, instance_id: String, unequip_if_needed: bool = true) -> Dictionary:
	if char_index < 0 or char_index >= characters.size():
		return {}
	
	var char_data = characters[char_index]
	for i in range(char_data["inventory"].size()):
		var it = char_data["inventory"][i]
		if it["instance_id"] == instance_id:
			if unequip_if_needed and it.get("equipped", false):
				unequip_item(char_index, it["category"])
				it["equipped"] = false
			char_data["inventory"].remove_at(i)
			inventory_updated.emit()
			return it
	return {}

# Toggle equip item
func toggle_equip(char_index: int, instance_id: String) -> bool:
	if char_index < 0 or char_index >= characters.size():
		return false
	
	var char_data = characters[char_index]
	var item: Dictionary = {}
	for it in char_data["inventory"]:
		if it["instance_id"] == instance_id:
			item = it
			break
	
	if item.is_empty():
		return false
	
	var cat = item["category"]
	if cat not in ["melee", "ranged", "passive"]:
		return false
	
	if item.get("equipped", false):
		unequip_item(char_index, cat)
		return true
	else:
		equip_item(char_index, instance_id)
		return true

# Equip item
func equip_item(char_index: int, instance_id: String) -> bool:
	if char_index < 0 or char_index >= characters.size():
		return false
	
	var char_data = characters[char_index]
	var target_item: Dictionary = {}
	for it in char_data["inventory"]:
		if it["instance_id"] == instance_id:
			target_item = it
			break
	
	if target_item.is_empty():
		return false
	
	var cat = target_item["category"]
	if cat not in ["melee", "ranged", "passive"]:
		return false
	
	for it in char_data["inventory"]:
		if it["category"] == cat and it.get("equipped", false):
			it["equipped"] = false
	
	target_item["equipped"] = true
	char_data["equipment"][cat] = target_item
	inventory_updated.emit()
	return true

# Unequip slot
func unequip_item(char_index: int, category: String) -> void:
	if char_index < 0 or char_index >= characters.size():
		return
	var char_data = characters[char_index]
	for it in char_data["inventory"]:
		if it["category"] == category and it.get("equipped", false):
			it["equipped"] = false
	char_data["equipment"][category] = null
	inventory_updated.emit()

# Drop item on floor from character inventory
func drop_item_to_floor(char_index: int, item: Dictionary) -> void:
	if char_index >= 0:
		remove_item_from_character(char_index, item.get("instance_id", ""), true)
	
	item["equipped"] = false
	var drop_pos = Vector3.ZERO
	if is_instance_valid(player_node):
		drop_pos = player_node.global_position + (-player_node.global_transform.basis.z * 1.0)
		drop_pos.y = 0.2
	
	item_dropped_to_world.emit(item, drop_pos)
	inventory_updated.emit()

# Switch character
func switch_to_next_character() -> void:
	if is_in_combat:
		return
	current_char_index = (current_char_index + 1) % characters.size()
	character_switched.emit(current_char_index)

func set_current_character(index: int) -> void:
	if index >= 0 and index < characters.size():
		current_char_index = index
		character_switched.emit(current_char_index)

func get_current_character() -> Dictionary:
	return characters[current_char_index]

# Weapon & Ammo helpers
func get_equipped_ranged(char_index: int = -1) -> Dictionary:
	var c_idx = char_index if char_index >= 0 else current_char_index
	if c_idx < 0 or c_idx >= characters.size():
		return {}
	var w = characters[c_idx]["equipment"]["ranged"]
	return w if w != null else {}

func get_ammo_count_in_inventory(char_index: int, ammo_id: String) -> int:
	if char_index < 0 or char_index >= characters.size():
		return 0
	var total = 0
	for item in characters[char_index]["inventory"]:
		if item.get("item_id", "") == ammo_id:
			total += item.get("count", 1)
	return total

func consume_ammo_from_inventory(char_index: int, ammo_id: String, amount_needed: int) -> int:
	if char_index < 0 or char_index >= characters.size() or amount_needed <= 0:
		return 0
	var remaining_needed = amount_needed
	var total_consumed = 0
	var char_inv = characters[char_index]["inventory"]
	var i = char_inv.size() - 1
	while i >= 0 and remaining_needed > 0:
		var item = char_inv[i]
		if item.get("item_id", "") == ammo_id:
			var cnt: int = item.get("count", 1)
			if cnt <= remaining_needed:
				total_consumed += cnt
				remaining_needed -= cnt
				char_inv.remove_at(i)
			else:
				total_consumed += remaining_needed
				item["count"] = cnt - remaining_needed
				remaining_needed = 0
		i -= 1
	inventory_updated.emit()
	return total_consumed

func reload_equipped_weapon(char_index: int = -1) -> bool:
	var c_idx = char_index if char_index >= 0 else current_char_index
	var weapon = get_equipped_ranged(c_idx)
	if weapon.is_empty():
		return false
	var max_cap: int = weapon.get("mag_capacity", 0)
	var cur: int = weapon.get("current_ammo", 0)
	var ammo_id: String = weapon.get("ammo_type", "")
	var missing = max_cap - cur
	if missing <= 0:
		return false
	var retrieved = consume_ammo_from_inventory(c_idx, ammo_id, missing)
	if retrieved <= 0:
		return false
	weapon["current_ammo"] = cur + retrieved
	weapon_reloaded.emit(c_idx, weapon)
	inventory_updated.emit()
	return true

func trigger_combat(initiative: String, enemy_node: Node, enemy_stunned: bool, player_stunned: bool) -> void:
	if is_in_combat:
		return
	is_in_combat = true
	combat_initiative = initiative
	combat_enemy = enemy_node
	if player_stunned:
		characters[current_char_index]["is_stunned"] = true
	combat_started.emit(initiative, enemy_node, enemy_stunned, player_stunned)

func end_combat() -> void:
	is_in_combat = false
	combat_initiative = ""
	combat_enemy = null
	for c in characters:
		c["is_stunned"] = false
	combat_ended.emit()

func notify_item_pickup(item_data: Dictionary) -> void:
	item_held_from_world.emit(item_data)

func notify_camera_changed(cam_index: int, cam_name: String) -> void:
	active_camera_changed.emit(cam_index, cam_name)
