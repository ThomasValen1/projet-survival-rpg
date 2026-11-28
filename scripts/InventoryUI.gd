extends CanvasLayer

const CELL_SIZE: int = 50
const GRID_COLS: int = 4
const GRID_ROWS: int = 5

@onready var main_container: Control = $MainContainer
@onready var char_columns: Array[Control] = [
	$MainContainer/Panel/VBox/ColumnsHBox/Char0,
	$MainContainer/Panel/VBox/ColumnsHBox/Char1,
	$MainContainer/Panel/VBox/ColumnsHBox/Char2
]
@onready var drop_zone_panel: PanelContainer = $MainContainer/Panel/VBox/BottomHBox/DropZone
@onready var details_label: Label = $MainContainer/Panel/VBox/BottomHBox/DetailsPanel/VBox/DescLabel
@onready var details_title: Label = $MainContainer/Panel/VBox/BottomHBox/DetailsPanel/VBox/TitleLabel
@onready var equip_btn: Button = $MainContainer/Panel/VBox/BottomHBox/DetailsPanel/VBox/EquipBtn
@onready var held_preview: Control = $HeldPreview

# Drag & Drop State
var held_item: Dictionary = {}
var held_source_char: int = -1
var held_rotation: int = 0
var selected_item: Dictionary = {}
var selected_char: int = -1

# Hover state
var hovered_char: int = -1
var hovered_cell: Vector2i = Vector2i(-1, -1)
var is_valid_placement: bool = false

func _ready() -> void:
	visible = false
	held_preview.visible = false
	GameState.inventory_updated.connect(_on_inventory_updated)
	GameState.character_switched.connect(_on_character_switched)
	GameState.item_held_from_world.connect(_on_item_held_from_world)
	
	equip_btn.pressed.connect(_on_equip_btn_pressed)
	$MainContainer/Panel/VBox/TopBar/CloseBtn.pressed.connect(toggle_inventory)
	drop_zone_panel.gui_input.connect(_on_drop_zone_gui_input)
	
	_setup_grids()
	_update_all_displays()

func _input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_inventory") and not event.is_echo():
		toggle_inventory()
		return
	
	if not visible:
		return
	
	# Interactions while holding an item
	if not held_item.is_empty():
		# 1. R key ALWAYS rotates the held item
		if event.is_action_pressed("rotate_item") and not event.is_echo():
			rotate_held_item()
			get_viewport().set_input_as_handled()
			return
		
		# 2. Right Click while holding an item:
		# If hovering over a valid free cell, place 1 unit from the stack!
		# If hovering over an existing compatible stack, deposit 1 unit!
		# Otherwise, rotate the item.
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			var m_pos = get_viewport().get_mouse_position()
			var placed_single = false
			
			for c_idx in range(3):
				var col = char_columns[c_idx]
				var grid_control = col.get_node("GridPanel/GridControl")
				var g_rect = grid_control.get_global_rect()
				if g_rect.has_point(m_pos):
					var local_pos = grid_control.get_local_mouse_position()
					var cell_x = int(floor(local_pos.x / float(CELL_SIZE)))
					var cell_y = int(floor(local_pos.y / float(CELL_SIZE)))
					
					# Case A: Free valid spot
					if GameState.can_place_item(c_idx, held_item, cell_x, cell_y, held_rotation):
						if held_item.get("stackable", false) or held_item.get("count", 1) > 1:
							# Split 1 from the stack and place it
							var single_item = held_item.duplicate(true)
							GameState.next_instance_counter += 1
							single_item["instance_id"] = "inst_" + str(GameState.next_instance_counter)
							single_item["count"] = 1
							single_item["equipped"] = false
							
							var placed = GameState.place_item(c_idx, single_item, cell_x, cell_y, held_rotation, -1)
							if placed:
								held_item["count"] -= 1
								if held_item["count"] <= 0:
									held_item = {}
									held_preview.visible = false
									_clear_hover_overlays()
								else:
									_update_held_preview_visual()
									_update_hover_detection()
								_update_all_displays()
								placed_single = true
								get_viewport().set_input_as_handled()
								return
						elif held_item.get("count", 1) == 1:
							# Last item in hand, place it
							var placed = GameState.place_item(c_idx, held_item, cell_x, cell_y, held_rotation, held_source_char)
							if placed:
								held_item = {}
								held_preview.visible = false
								_clear_hover_overlays()
								_update_all_displays()
								placed_single = true
								get_viewport().set_input_as_handled()
								return
					
					# Case B: Existing compatible stackable item
					var existing = GameState.get_item_at_cell(c_idx, cell_x, cell_y)
					if not existing.is_empty() and GameState.can_stack(held_item, existing):
						existing["count"] += 1
						held_item["count"] -= 1
						if held_item["count"] <= 0:
							held_item = {}
							held_preview.visible = false
							_clear_hover_overlays()
						else:
							_update_held_preview_visual()
							_update_hover_detection()
						GameState.inventory_updated.emit()
						placed_single = true
						get_viewport().set_input_as_handled()
						return
			
			if not placed_single:
				rotate_held_item()
				get_viewport().set_input_as_handled()
				return
		
		# 3. Left click to place entire item or drop on ground
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			var m_pos = get_viewport().get_mouse_position()
			
			# Check drop zone
			if drop_zone_panel.get_global_rect().has_point(m_pos):
				GameState.drop_item_to_floor(held_source_char, held_item)
				held_item = {}
				held_source_char = -1
				held_preview.visible = false
				_clear_hover_overlays()
				_highlight_drop_zone(false)
				_update_all_displays()
				get_viewport().set_input_as_handled()
				return
			
			# Check 3 character grids
			for c_idx in range(3):
				var col = char_columns[c_idx]
				var grid_control = col.get_node("GridPanel/GridControl")
				var g_rect = grid_control.get_global_rect()
				if g_rect.has_point(m_pos):
					var local_pos = grid_control.get_local_mouse_position()
					var cell_x = int(floor(local_pos.x / float(CELL_SIZE)))
					var cell_y = int(floor(local_pos.y / float(CELL_SIZE)))
					
					# Check if clicking on an existing stackable item of same type (MERGE)
					var existing = GameState.get_item_at_cell(c_idx, cell_x, cell_y)
					if not existing.is_empty() and GameState.can_stack(held_item, existing):
						var space_left = existing.get("max_stack", 99) - existing.get("count", 1)
						var to_add = min(held_item.get("count", 1), space_left)
						if to_add > 0:
							existing["count"] += to_add
							held_item["count"] -= to_add
							if held_item["count"] <= 0:
								held_item = {}
								held_source_char = -1
								held_preview.visible = false
								_clear_hover_overlays()
							else:
								_update_held_preview_visual()
								_update_hover_detection()
							GameState.inventory_updated.emit()
							get_viewport().set_input_as_handled()
							return
					
					# Place entire held item into free slot
					if GameState.can_place_item(c_idx, held_item, cell_x, cell_y, held_rotation, held_item.get("instance_id", "")):
						var placed = GameState.place_item(c_idx, held_item, cell_x, cell_y, held_rotation, held_source_char)
						if placed:
							_select_item(held_item, c_idx)
							held_item = {}
							held_source_char = -1
							held_preview.visible = false
							_clear_hover_overlays()
							_update_all_displays()
							get_viewport().set_input_as_handled()
							return

func _process(_delta: float) -> void:
	if not visible:
		return
	
	if not held_item.is_empty():
		_update_held_preview_position()
		_update_hover_detection()
	else:
		hovered_char = -1
		hovered_cell = Vector2i(-1, -1)

func toggle_inventory() -> void:
	set_open(not visible)

func set_open(open_state: bool) -> void:
	visible = open_state
	GameState.is_inventory_open = open_state
	if visible:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		_update_all_displays()
	else:
		# If closing while holding an item picked from world, drop it back
		if not held_item.is_empty():
			if held_source_char == -1:
				GameState.drop_item_to_floor(-1, held_item)
			else:
				# Put back to source char if possible
				var placed = GameState.place_item(held_source_char, held_item, held_item["grid_x"], held_item["grid_y"], held_item["rotation"], held_source_char)
				if not placed:
					GameState.drop_item_to_floor(held_source_char, held_item)
			held_item = {}
			held_source_char = -1
			held_preview.visible = false
		_clear_hover_overlays()

func _on_item_held_from_world(item_data: Dictionary) -> void:
	set_open(true)
	held_item = item_data
	held_source_char = -1
	held_rotation = item_data.get("rotation", 0)
	held_preview.visible = true
	_update_held_preview_visual()
	_select_item(item_data, -1)

func _setup_grids() -> void:
	# Ensure drop zone text labels do not block clicks
	var dz_vbox = drop_zone_panel.get_node_or_null("VBox")
	if dz_vbox:
		dz_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
		for child in dz_vbox.get_children():
			if child is Control:
				child.mouse_filter = Control.MOUSE_FILTER_IGNORE
	
	for c_idx in range(3):
		var col = char_columns[c_idx]
		var grid_control = col.get_node("GridPanel/GridControl")
		grid_control.custom_minimum_size = Vector2(GRID_COLS * CELL_SIZE, GRID_ROWS * CELL_SIZE)
		grid_control.gui_input.connect(_on_grid_gui_input.bind(c_idx))
		
		# Make sure background cells never block mouse
		var cells_grid = grid_control.get_node_or_null("CellsGrid")
		if cells_grid:
			cells_grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
			for cell in cells_grid.get_children():
				if cell is Control:
					cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
		
		# Setup equipment slot clicks
		var eq_box = col.get_node("EquipSlots/HBox")
		var melee_btn = eq_box.get_node("MeleeSlot")
		var ranged_btn = eq_box.get_node("RangedSlot")
		var passive_btn = eq_box.get_node("PassiveSlot")
		
		melee_btn.pressed.connect(_on_equip_slot_clicked.bind(c_idx, "melee"))
		ranged_btn.pressed.connect(_on_equip_slot_clicked.bind(c_idx, "ranged"))
		passive_btn.pressed.connect(_on_equip_slot_clicked.bind(c_idx, "passive"))
		
		# Setup character switch button
		var switch_btn = col.get_node("Header/SwitchBtn")
		switch_btn.pressed.connect(_on_switch_char_pressed.bind(c_idx))

func _update_all_displays() -> void:
	for c_idx in range(3):
		_update_character_column(c_idx)
	_update_details_panel()

func _update_character_column(c_idx: int) -> void:
	var char_data = GameState.characters[c_idx]
	var col = char_columns[c_idx]
	var is_active = (GameState.current_char_index == c_idx)
	
	# Header styling
	var header_title = col.get_node("Header/HBox/CharName")
	header_title.text = char_data["name"]
	var active_tag = col.get_node("Header/HBox/ActiveTag")
	active_tag.visible = is_active
	
	var header_panel = col.get_node("Header")
	var h_style = StyleBoxFlat.new()
	var accent: Color = char_data["accent_color"]
	h_style.bg_color = Color(accent.r * 0.35, accent.g * 0.35, accent.b * 0.35, 0.95)
	h_style.border_color = accent
	h_style.border_width_left = 3
	h_style.border_width_top = 2
	h_style.border_width_right = 2
	h_style.border_width_bottom = 2
	h_style.corner_radius_top_left = 6
	h_style.corner_radius_top_right = 6
	header_panel.add_theme_stylebox_override("panel", h_style)
	
	# Equipment slots
	var eq_box = col.get_node("EquipSlots/HBox")
	_update_equip_slot_ui(eq_box.get_node("MeleeSlot"), "Mêlée", char_data["equipment"]["melee"])
	_update_equip_slot_ui(eq_box.get_node("RangedSlot"), "Distance", char_data["equipment"]["ranged"])
	_update_equip_slot_ui(eq_box.get_node("PassiveSlot"), "Passif", char_data["equipment"]["passive"])
	
	# Grid items redraw
	var items_container = col.get_node("GridPanel/GridControl/ItemsContainer")
	for child in items_container.get_children():
		child.queue_free()
	
	for item in char_data["inventory"]:
		_create_item_button(item, c_idx, items_container)

func _update_equip_slot_ui(btn: Button, slot_title: String, item) -> void:
	if item != null and not item.is_empty():
		btn.text = slot_title + ":\n" + item.get("name", "Équipé")
		var sbox = StyleBoxFlat.new()
		sbox.bg_color = Color(0.65, 0.15, 0.15, 0.9) # Red badge for equipped
		sbox.border_color = Color(1.0, 0.3, 0.3)
		sbox.border_width_left = 2
		sbox.border_width_top = 2
		sbox.border_width_right = 2
		sbox.border_width_bottom = 2
		sbox.corner_radius_top_left = 4
		sbox.corner_radius_top_right = 4
		sbox.corner_radius_bottom_right = 4
		sbox.corner_radius_bottom_left = 4
		btn.add_theme_stylebox_override("normal", sbox)
	else:
		btn.text = slot_title + ":\n[Vide]"
		var sbox = StyleBoxFlat.new()
		sbox.bg_color = Color(0.12, 0.14, 0.16, 0.7)
		sbox.border_color = Color(0.3, 0.35, 0.4)
		sbox.border_width_left = 1
		sbox.border_width_top = 1
		sbox.border_width_right = 1
		sbox.border_width_bottom = 1
		sbox.corner_radius_top_left = 4
		sbox.corner_radius_top_right = 4
		sbox.corner_radius_bottom_right = 4
		sbox.corner_radius_bottom_left = 4
		btn.add_theme_stylebox_override("normal", sbox)

func _create_item_button(item: Dictionary, c_idx: int, container: Control) -> void:
	var btn = Button.new()
	var w = item["width"] * CELL_SIZE
	var h = item["height"] * CELL_SIZE
	btn.position = Vector2(item["grid_x"] * CELL_SIZE, item["grid_y"] * CELL_SIZE)
	btn.size = Vector2(w, h)
	btn.custom_minimum_size = Vector2(w, h)
	btn.text = item["name"]
	if item.get("count", 1) > 1:
		btn.text += " (×" + str(item["count"]) + ")"
	
	btn.clip_text = true
	btn.alignment = HORIZONTAL_ALIGNMENT_CENTER
	btn.focus_mode = Control.FOCUS_NONE
	
	var is_equipped: bool = item.get("equipped", false)
	var base_col: Color = item.get("color", Color(0.4, 0.5, 0.6))
	
	# Item style
	var style = StyleBoxFlat.new()
	style.bg_color = Color(base_col.r * 0.6, base_col.g * 0.6, base_col.b * 0.6, 0.9)
	if is_equipped:
		style.border_color = Color(0.95, 0.2, 0.2) # Red border when equipped
		style.border_width_left = 3
		style.border_width_top = 3
		style.border_width_right = 3
		style.border_width_bottom = 3
	else:
		style.border_color = Color(base_col.r * 1.3, base_col.g * 1.3, base_col.b * 1.3)
		style.border_width_left = 2
		style.border_width_top = 2
		style.border_width_right = 2
		style.border_width_bottom = 2
	
	style.corner_radius_top_left = 4
	style.corner_radius_top_right = 4
	style.corner_radius_bottom_right = 4
	style.corner_radius_bottom_left = 4
	btn.add_theme_stylebox_override("normal", style)
	
	var hover_style = style.duplicate()
	hover_style.bg_color = style.bg_color.lightened(0.2)
	btn.add_theme_stylebox_override("hover", hover_style)
	
	# Equipped Badge
	if is_equipped:
		var badge = Label.new()
		badge.text = "ÉQUIPÉ"
		badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		var b_style = StyleBoxFlat.new()
		b_style.bg_color = Color(0.85, 0.15, 0.15, 0.95)
		b_style.corner_radius_top_left = 3
		b_style.corner_radius_top_right = 3
		b_style.corner_radius_bottom_right = 3
		b_style.corner_radius_bottom_left = 3
		badge.add_theme_stylebox_override("panel", b_style)
		badge.add_theme_font_size_override("font_size", 10)
		badge.size = Vector2(w - 6, 18)
		badge.position = Vector2(3, 3)
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(badge)
	
	btn.gui_input.connect(_on_item_gui_input.bind(item, c_idx))
	container.add_child(btn)

func _on_item_gui_input(event: InputEvent, item: Dictionary, c_idx: int) -> void:
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT:
			if held_item.is_empty():
				# Pick up this item into hand
				_select_item(item, c_idx)
				held_item = GameState.remove_item_from_character(c_idx, item["instance_id"], false)
				held_source_char = c_idx
				held_rotation = item["rotation"]
				held_preview.visible = true
				_update_held_preview_visual()
				_update_all_displays()
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			if held_item.is_empty():
				_select_item(item, c_idx)
				if item.get("stackable", false) and item.get("count", 1) > 1:
					# Split stack in half into hand
					var take_count = int(ceil(item["count"] / 2.0))
					item["count"] -= take_count
					held_item = item.duplicate(true)
					GameState.next_instance_counter += 1
					held_item["instance_id"] = "inst_" + str(GameState.next_instance_counter)
					held_item["count"] = take_count
					held_source_char = c_idx
					held_rotation = item["rotation"]
					held_preview.visible = true
					_update_held_preview_visual()
					_update_all_displays()
					GameState.inventory_updated.emit()
				else:
					# Right click toggles equip if equippable
					GameState.toggle_equip(c_idx, item["instance_id"])

func _on_grid_gui_input(event: InputEvent, c_idx: int) -> void:
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT:
			if not held_item.is_empty():
				var col = char_columns[c_idx]
				var grid_control = col.get_node("GridPanel/GridControl")
				var m_pos = grid_control.get_local_mouse_position()
				var cell_x = int(m_pos.x / CELL_SIZE)
				var cell_y = int(m_pos.y / CELL_SIZE)
				
				if GameState.can_place_item(c_idx, held_item, cell_x, cell_y, held_rotation, held_item.get("instance_id", "")):
					var placed = GameState.place_item(c_idx, held_item, cell_x, cell_y, held_rotation, held_source_char)
					if placed:
						_select_item(held_item, c_idx)
						held_item = {}
						held_source_char = -1
						held_preview.visible = false
						_clear_hover_overlays()
						_update_all_displays()

func _update_held_preview_position() -> void:
	var m_pos = get_viewport().get_mouse_position()
	held_preview.global_position = m_pos + Vector2(12, 12)

func _update_held_preview_visual() -> void:
	if held_item.is_empty():
		held_preview.visible = false
		return
	
	var size = GameState.get_rotated_size(held_item["base_width"], held_item["base_height"], held_rotation)
	var w = size.x * CELL_SIZE
	var h = size.y * CELL_SIZE
	held_preview.size = Vector2(w, h)
	
	var label = held_preview.get_node("Label")
	var count_str = ""
	if held_item.get("count", 1) > 1:
		count_str = " (×" + str(held_item["count"]) + ")"
	label.text = held_item["name"] + count_str + "\n(" + str(size.x) + "×" + str(size.y) + ")"
	
	var style = StyleBoxFlat.new()
	var col: Color = held_item.get("color", Color(0.4, 0.6, 0.8))
	style.bg_color = Color(col.r, col.g, col.b, 0.7)
	style.border_color = Color(1.0, 1.0, 1.0, 0.9)
	style.border_width_left = 2
	style.border_width_top = 2
	style.border_width_right = 2
	style.border_width_bottom = 2
	style.corner_radius_top_left = 4
	style.corner_radius_top_right = 4
	style.corner_radius_bottom_right = 4
	style.corner_radius_bottom_left = 4
	held_preview.get_node("Panel").add_theme_stylebox_override("panel", style)

func rotate_held_item() -> void:
	if held_item.is_empty():
		return
	held_rotation = (held_rotation + 90) % 360
	_update_held_preview_visual()
	_update_hover_detection()

func _update_hover_detection() -> void:
	_clear_hover_overlays()
	
	# Check if hovering drop zone
	var m_pos = get_viewport().get_mouse_position()
	var dz_rect = drop_zone_panel.get_global_rect()
	if dz_rect.has_point(m_pos):
		_highlight_drop_zone(true)
		return
	else:
		_highlight_drop_zone(false)
	
	# Check characters grids
	for c_idx in range(3):
		var col = char_columns[c_idx]
		var grid_control = col.get_node("GridPanel/GridControl")
		var g_rect = grid_control.get_global_rect()
		if g_rect.has_point(m_pos):
			var local_pos = grid_control.get_local_mouse_position()
			var cell_x = int(floor(local_pos.x / float(CELL_SIZE)))
			var cell_y = int(floor(local_pos.y / float(CELL_SIZE)))
			
			hovered_char = c_idx
			hovered_cell = Vector2i(cell_x, cell_y)
			
			var can_fit = GameState.can_place_item(c_idx, held_item, cell_x, cell_y, held_rotation, held_item.get("instance_id", ""))
			var existing = GameState.get_item_at_cell(c_idx, cell_x, cell_y)
			var can_merge = not existing.is_empty() and GameState.can_stack(held_item, existing)
			_draw_hover_overlay(c_idx, cell_x, cell_y, can_fit or can_merge)
			return

func _draw_hover_overlay(c_idx: int, cell_x: int, cell_y: int, valid: bool) -> void:
	var col = char_columns[c_idx]
	var overlay = col.get_node("GridPanel/GridControl/HoverOverlay")
	overlay.visible = true
	
	var size = GameState.get_rotated_size(held_item["base_width"], held_item["base_height"], held_rotation)
	overlay.position = Vector2(cell_x * CELL_SIZE, cell_y * CELL_SIZE)
	overlay.size = Vector2(size.x * CELL_SIZE, size.y * CELL_SIZE)
	
	var style = StyleBoxFlat.new()
	if valid:
		# Green valid preview
		style.bg_color = Color(0.15, 0.85, 0.25, 0.45)
		style.border_color = Color(0.2, 1.0, 0.3)
	else:
		# Red invalid preview
		style.bg_color = Color(0.9, 0.15, 0.15, 0.45)
		style.border_color = Color(1.0, 0.2, 0.2)
	style.border_width_left = 2
	style.border_width_top = 2
	style.border_width_right = 2
	style.border_width_bottom = 2
	overlay.add_theme_stylebox_override("panel", style)

func _clear_hover_overlays() -> void:
	for c_idx in range(3):
		var col = char_columns[c_idx]
		var overlay = col.get_node("GridPanel/GridControl/HoverOverlay")
		overlay.visible = false

func _highlight_drop_zone(highlight: bool) -> void:
	var style = StyleBoxFlat.new()
	if highlight:
		style.bg_color = Color(0.7, 0.2, 0.2, 0.75)
		style.border_color = Color(1.0, 0.4, 0.4)
		style.border_width_left = 3
		style.border_width_top = 3
		style.border_width_right = 3
		style.border_width_bottom = 3
	else:
		style.bg_color = Color(0.18, 0.2, 0.22, 0.8)
		style.border_color = Color(0.4, 0.45, 0.5)
		style.border_width_left = 1
		style.border_width_top = 1
		style.border_width_right = 1
		style.border_width_bottom = 1
	style.corner_radius_top_left = 6
	style.corner_radius_top_right = 6
	style.corner_radius_bottom_right = 6
	style.corner_radius_bottom_left = 6
	drop_zone_panel.add_theme_stylebox_override("panel", style)

func _on_drop_zone_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if not held_item.is_empty():
			GameState.drop_item_to_floor(held_source_char, held_item)
			held_item = {}
			held_source_char = -1
			held_preview.visible = false
			_highlight_drop_zone(false)
			_update_all_displays()

func _on_equip_slot_clicked(c_idx: int, slot_name: String) -> void:
	var item = GameState.characters[c_idx]["equipment"][slot_name]
	if item != null and not item.is_empty():
		GameState.unequip_item(c_idx, slot_name)
		_update_all_displays()

func _on_switch_char_pressed(c_idx: int) -> void:
	GameState.set_current_character(c_idx)

func _select_item(item: Dictionary, c_idx: int) -> void:
	selected_item = item
	selected_char = c_idx
	_update_details_panel()

func _update_details_panel() -> void:
	if selected_item.is_empty():
		details_title.text = "Sélectionnez un objet"
		details_label.text = "Cliquez sur un objet pour le prendre / le déplacer.\nClic droit ou 'R' pour tourner à 90°.\nGlissez vers un autre personnage pour transférer."
		equip_btn.visible = false
		return
	
	details_title.text = selected_item.get("name", "Objet")
	var cat = selected_item.get("category", "")
	var cat_label = ""
	match cat:
		"melee": cat_label = "Arme de mêlée"
		"ranged": cat_label = "Arme à distance"
		"passive": cat_label = "Objet à effets passifs"
		"ammo": cat_label = "Munitions (non équipable)"
		_: cat_label = cat
	
	var dim_str = str(selected_item.get("width", 1)) + "×" + str(selected_item.get("height", 1)) + " cases"
	var text = "Catégorie : " + cat_label
	if selected_item.get("stackable", false):
		text += " | Quantité : " + str(selected_item.get("count", 1)) + "/" + str(selected_item.get("max_stack", 99))
	text += " | Taille : " + dim_str + "\n"
	text += selected_item.get("description", "")
	details_label.text = text
	
	if cat in ["melee", "ranged", "passive"] and selected_char >= 0:
		equip_btn.visible = true
		if selected_item.get("equipped", false):
			equip_btn.text = "DÉSÉQUIPER"
		else:
			equip_btn.text = "ÉQUIPER"
	else:
		equip_btn.visible = false

func _on_equip_btn_pressed() -> void:
	if not selected_item.is_empty() and selected_char >= 0:
		GameState.toggle_equip(selected_char, selected_item["instance_id"])
		_update_details_panel()
		_update_all_displays()

func _on_inventory_updated() -> void:
	_update_all_displays()

func _on_character_switched(_new_idx: int) -> void:
	_update_all_displays()
