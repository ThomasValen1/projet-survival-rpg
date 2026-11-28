extends CanvasLayer
class_name CombatUI

signal next_turn_requested()
signal end_combat_requested()

@onready var panel_container: PanelContainer = $RootPanel
@onready var initiative_label: Label = $RootPanel/VBox/InitiativeLabel
@onready var details_label: Label = $RootPanel/VBox/DetailsLabel
@onready var stun_label: Label = $RootPanel/VBox/StunLabel
@onready var turn_label: Label = $RootPanel/VBox/TurnLabel
@onready var next_turn_btn: Button = $RootPanel/VBox/ButtonsHBox/NextTurnBtn
@onready var end_combat_btn: Button = $RootPanel/VBox/ButtonsHBox/EndCombatBtn

# Team roster labels
@onready var team_vbox: VBoxContainer = $RootPanel/VBox/TeamHBox/TeamVBox
@onready var enemy_vbox: VBoxContainer = $RootPanel/VBox/TeamHBox/EnemyVBox

var turn_count: int = 1
var is_player_turn: bool = true

func _ready() -> void:
	visible = false
	GameState.combat_started.connect(_on_combat_started)
	next_turn_btn.pressed.connect(_on_next_turn_pressed)
	end_combat_btn.pressed.connect(_on_end_combat_pressed)

func _on_combat_started(initiative: String, enemy_node: Node, enemy_stunned: bool, player_stunned: bool) -> void:
	visible = true
	turn_count = 1
	is_player_turn = (initiative == "player")
	
	if initiative == "player":
		initiative_label.text = "★ COMBAT TACTIQUE — INITIATIVE : JOUEUR ★"
		initiative_label.add_theme_color_override("font_color", Color(0.2, 1.0, 0.4))
		details_label.text = "Vulnérabilité maximale atteinte ! Les 3 survivants prennent position dans la pièce."
		if enemy_stunned:
			stun_label.visible = true
			stun_label.text = "⚡ EFFET D'EMBUSCADE : LE ZOMBIE EST ÉTOURDI (Passe son tour) !"
			stun_label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.2))
		else:
			stun_label.visible = false
	else:
		initiative_label.text = "☠ COMBAT TACTIQUE — INITIATIVE : ENNEMI ☠"
		initiative_label.add_theme_color_override("font_color", Color(1.0, 0.25, 0.25))
		details_label.text = "Le Zombie vous a surpris ! Le joueur actif subit 10 dégâts."
		if player_stunned:
			stun_label.visible = true
			var char_name = GameState.get_current_character()["name"]
			stun_label.text = "⚡ CHOC D'AMBUSCADE : %s EST ÉTOURDI (Passe son tour) !" % char_name.to_upper()
			stun_label.add_theme_color_override("font_color", Color(1.0, 0.35, 0.35))
		else:
			stun_label.visible = false
	
	_update_turn_display()
	_update_roster(enemy_node)

func _update_turn_display() -> void:
	var actor = "TOUR DE L'ÉQUIPE (SURVIVANTS)" if is_player_turn else "TOUR DE L'ENNEMI (ZOMBIE)"
	var col = Color(0.3, 0.9, 0.5) if is_player_turn else Color(1.0, 0.3, 0.3)
	turn_label.text = "TOUR %d : %s" % [turn_count, actor]
	turn_label.add_theme_color_override("font_color", col)

func _update_roster(enemy_node: Node) -> void:
	# Clear previous roster
	for c in team_vbox.get_children():
		c.queue_free()
	for c in enemy_vbox.get_children():
		c.queue_free()
	
	# Populate 3 characters
	var team_title = Label.new()
	team_title.text = "ÉQUIPE TACTIQUE (3 SURVIVANTS) :"
	team_title.add_theme_color_override("font_color", Color(0.9, 0.9, 0.5))
	team_title.add_theme_font_size_override("font_size", 12)
	team_vbox.add_child(team_title)
	
	for i in range(GameState.characters.size()):
		var c_data = GameState.characters[i]
		var l = Label.new()
		var role = " [ACTIF]" if i == GameState.current_char_index else ""
		var w_name = "Aucune arme"
		if c_data["equipment"]["ranged"]:
			w_name = c_data["equipment"]["ranged"]["name"]
		elif c_data["equipment"]["melee"]:
			w_name = c_data["equipment"]["melee"]["name"]
		
		var stun_txt = " (ÉTOURDI)" if c_data.get("is_stunned", false) else ""
		l.text = "• %s%s : %d/%d PV | Arme: %s%s" % [c_data["name"], role, c_data["hp"], c_data["max_hp"], w_name, stun_txt]
		l.add_theme_color_override("font_color", c_data["accent_color"])
		l.add_theme_font_size_override("font_size", 11)
		team_vbox.add_child(l)
	
	# Populate Enemy
	var enemy_title = Label.new()
	enemy_title.text = "ENNEMIS :"
	enemy_title.add_theme_color_override("font_color", Color(1.0, 0.4, 0.4))
	enemy_title.add_theme_font_size_override("font_size", 12)
	enemy_vbox.add_child(enemy_title)
	
	var el = Label.new()
	var z_hp = 60
	var z_stun = false
	if is_instance_valid(enemy_node):
		z_hp = enemy_node.get("hp") if "hp" in enemy_node else 60
		z_stun = enemy_node.get("is_stunned") if "is_stunned" in enemy_node else false
	
	el.text = "• ZOMBIE : %d PV %s" % [z_hp, "(ÉTOURDI - PASSE LE TOUR)" if z_stun else ""]
	el.add_theme_color_override("font_color", Color(0.9, 0.6, 0.6))
	el.add_theme_font_size_override("font_size", 11)
	enemy_vbox.add_child(el)

func _on_next_turn_pressed() -> void:
	is_player_turn = not is_player_turn
	if is_player_turn:
		turn_count += 1
	_update_turn_display()
	next_turn_requested.emit()

func _on_end_combat_pressed() -> void:
	visible = false
	GameState.end_combat()
	end_combat_requested.emit()

