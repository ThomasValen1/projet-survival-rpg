extends Control
class_name ReloadQTE

signal qte_finished(success: bool)

@export var dial_radius: float = 56.0
@export var dial_thickness: float = 14.0
@export var zone_start_angle: float = 0.95 # ~55 degrees
@export var zone_end_angle: float = 2.05   # ~117 degrees
@export var rotation_duration: float = 1.35 # seconds per 360 rotation

var is_active: bool = false
var current_angle: float = -PI * 0.5 # starts at top
var start_angle: float = -PI * 0.5
var total_rotated: float = 0.0
var result_state: int = 0 # 0 = playing, 1 = success, 2 = failed
var result_timer: float = 0.0

# Struggling / Jammed delay state
var is_struggling: bool = false
var struggle_timer: float = 0.0
var struggle_duration: float = 2.5

@onready var status_label: Label = $StatusLabel
@onready var prompt_label: Label = $PromptLabel
@onready var progress_bar: ProgressBar = $ProgressBar

func _ready() -> void:
	visible = false
	if is_instance_valid(progress_bar):
		progress_bar.visible = false

func start_qte() -> void:
	visible = true
	is_active = true
	is_struggling = false
	current_angle = -PI * 0.5
	total_rotated = 0.0
	result_state = 0
	result_timer = 0.0
	status_label.text = "RECHARGEMENT TACTIQUE"
	status_label.add_theme_color_override("font_color", Color(1.0, 0.9, 0.6))
	prompt_label.text = "[ESPACE / E / CLIC] Zone Jaune !"
	prompt_label.visible = true
	if is_instance_valid(progress_bar):
		progress_bar.visible = false
	queue_redraw()

func _process(delta: float) -> void:
	if not visible:
		return
	
	# If in struggling delay after failure
	if is_struggling:
		struggle_timer += delta
		if is_instance_valid(progress_bar):
			progress_bar.value = (struggle_timer / struggle_duration) * 100.0
		if struggle_timer >= struggle_duration:
			is_struggling = false
			visible = false
			qte_finished.emit(false)
		return
	
	if not is_active:
		if result_state > 0:
			result_timer += delta
			if result_timer > 0.35:
				if result_state == 1:
					# Success completes immediately
					visible = false
					qte_finished.emit(true)
				else:
					# Failure initiates extended struggle delay
					_start_struggle_delay()
		return
	
	# Rotate cursor needle clockwise
	var ang_speed = (2.0 * PI) / rotation_duration
	var d_ang = ang_speed * delta
	current_angle += d_ang
	total_rotated += d_ang
	
	# Full revolution without input = fail
	if total_rotated >= 2.0 * PI:
		_evaluate_input(false)
	
	queue_redraw()

func _input(event: InputEvent) -> void:
	if not visible or not is_active or is_struggling:
		return
	
	var pressed_action = false
	if event.is_action_pressed("interact") and not event.is_echo():
		pressed_action = true
	elif event.is_action_pressed("reload") and not event.is_echo():
		pressed_action = true
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		pressed_action = true
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_SPACE or event.keycode == KEY_E or event.keycode == KEY_R:
			pressed_action = true
	
	if pressed_action:
		_check_needle_hit()
		get_viewport().set_input_as_handled()

func _check_needle_hit() -> void:
	# Normalize current needle angle to [0, 2*PI]
	var norm_angle = fmod(current_angle, 2.0 * PI)
	if norm_angle < 0.0:
		norm_angle += 2.0 * PI
	
	# Check if inside yellow zone
	var is_hit = (norm_angle >= zone_start_angle and norm_angle <= zone_end_angle)
	_evaluate_input(is_hit)

func _evaluate_input(is_hit: bool) -> void:
	is_active = false
	result_timer = 0.0
	prompt_label.visible = false
	
	if is_hit:
		result_state = 1
		status_label.text = "★ RECHARGE PARFAITE ! ★"
		status_label.add_theme_color_override("font_color", Color(0.2, 1.0, 0.4))
	else:
		result_state = 2
		status_label.text = "✖ ENRAYÉ ! DÉBLOCAGE... ✖"
		status_label.add_theme_color_override("font_color", Color(1.0, 0.25, 0.25))
	
	queue_redraw()

func _start_struggle_delay() -> void:
	is_struggling = true
	struggle_timer = 0.0
	if is_instance_valid(progress_bar):
		progress_bar.visible = true
		progress_bar.value = 0.0
	status_label.text = "CULASSE BLOQUÉE... (DÉBLOCAGE)"
	status_label.add_theme_color_override("font_color", Color(1.0, 0.45, 0.2))

func _draw() -> void:
	var center = size * 0.5
	var outer_r = dial_radius
	var inner_r = dial_radius - dial_thickness
	
	# 1. Base Dark Ring
	draw_arc(center, (outer_r + inner_r) * 0.5, 0.0, 2.0 * PI, 48, Color(0.08, 0.1, 0.14, 0.88), dial_thickness, true)
	draw_arc(center, outer_r, 0.0, 2.0 * PI, 48, Color(0.3, 0.35, 0.42, 0.9), 2.0, true)
	draw_arc(center, inner_r, 0.0, 2.0 * PI, 48, Color(0.2, 0.25, 0.3, 0.9), 1.5, true)
	
	# 2. Yellow Success Zone
	var zone_col = Color(1.0, 0.84, 0.15, 0.95)
	if result_state == 1:
		zone_col = Color(0.2, 1.0, 0.4, 0.95)
	elif result_state == 2:
		zone_col = Color(0.9, 0.2, 0.2, 0.8)
	
	draw_arc(center, (outer_r + inner_r) * 0.5, zone_start_angle, zone_end_angle, 24, zone_col, dial_thickness, false)
	
	# 3. Needle / Cursor
	var needle_len = outer_r + 4.0
	var needle_dir = Vector2(cos(current_angle), sin(current_angle))
	var needle_tip = center + needle_dir * needle_len
	var needle_base = center + needle_dir * (inner_r - 4.0)
	
	var needle_col = Color(1.0, 1.0, 1.0, 1.0)
	if result_state == 1:
		needle_col = Color(0.2, 1.0, 0.4)
	elif result_state == 2:
		needle_col = Color(1.0, 0.2, 0.2)
	
	draw_line(needle_base, needle_tip, needle_col, 3.5, true)
	draw_circle(needle_tip, 3.5, needle_col)

