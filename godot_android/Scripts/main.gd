extends Node3D

var player: Node3D
var camera: Camera3D
var menu_layer: CanvasLayer
var hud_layer: CanvasLayer
var info_label: Label
var pressed := {"forward": false, "back": false, "left": false, "right": false}
var started := false
var pulse_cooldown := 0.0
var yaw := 0.0

func _ready() -> void:
	_build_world()
	_build_menu()

func _process(delta: float) -> void:
	if not started:
		return
	var direction := Vector3.ZERO
	if pressed["forward"]:
		direction -= player.global_transform.basis.z
	if pressed["back"]:
		direction += player.global_transform.basis.z
	if pressed["left"]:
		direction -= player.global_transform.basis.x
	if pressed["right"]:
		direction += player.global_transform.basis.x
	if direction.length() > 0.01:
		player.global_position += direction.normalized() * 4.0 * delta
	pulse_cooldown = maxf(0.0, pulse_cooldown - delta)

func _unhandled_input(event: InputEvent) -> void:
	if not started:
		return
	if event is InputEventScreenDrag and event.position.x > get_viewport().size.x * 0.42:
		yaw -= event.relative.x * 0.004
		player.rotation.y = yaw
	elif event is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		yaw -= event.relative.x * 0.004
		player.rotation.y = yaw

func _build_world() -> void:
	var environment := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = Sky.new()
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.48, 0.55, 0.72)
	env.ambient_light_energy = 0.7
	environment.environment = env
	add_child(environment)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, -28, 0)
	sun.light_energy = 1.15
	add_child(sun)

	_add_box("Forest floor", Vector3(0, -0.35, 0), Vector3(70, 0.6, 70), Color(0.12, 0.22, 0.15))
	_add_box("Ancient path", Vector3(0, -0.02, -5), Vector3(5, 0.12, 28), Color(0.34, 0.29, 0.22))

	for i in range(34):
		var x := float((i * 17) % 31) - 15.0
		var z := float((i * 23) % 35) - 17.0
		if absf(x) < 3.5 and z < 5.0 and z > -16.0:
			continue
		_add_tree(Vector3(x, 0, z))

	_add_portal(Vector3(0, 0, -19))
	_add_crystal(Vector3(4, 0, -8))
	_add_crystal(Vector3(-5, 0, -12))

	player = Node3D.new()
	player.name = "Player"
	player.position = Vector3(0, 0.1, 5)
	add_child(player)
	camera = Camera3D.new()
	camera.position = Vector3(0, 1.65, 0)
	camera.current = true
	player.add_child(camera)

func _add_box(label: String, pos: Vector3, size: Vector3, color: Color) -> void:
	var mesh_node := MeshInstance3D.new()
	mesh_node.name = label
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh_node.mesh = mesh
	mesh_node.position = pos
	mesh_node.material_override = _material(color)
	add_child(mesh_node)

func _add_tree(pos: Vector3) -> void:
	var trunk := MeshInstance3D.new()
	var trunk_mesh := CylinderMesh.new()
	trunk_mesh.top_radius = 0.22
	trunk_mesh.bottom_radius = 0.34
	trunk_mesh.height = 2.4
	trunk.mesh = trunk_mesh
	trunk.position = pos + Vector3(0, 1.2, 0)
	trunk.material_override = _material(Color(0.25, 0.15, 0.1))
	add_child(trunk)

	var crown := MeshInstance3D.new()
	var crown_mesh := SphereMesh.new()
	crown_mesh.radius = 1.25
	crown_mesh.height = 2.2
	crown.mesh = crown_mesh
	crown.position = pos + Vector3(0, 2.8, 0)
	crown.material_override = _material(Color(0.12, 0.32, 0.2))
	add_child(crown)

func _add_portal(pos: Vector3) -> void:
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 1.15
	torus.outer_radius = 1.42
	ring.mesh = torus
	ring.position = pos + Vector3(0, 2.1, 0)
	ring.material_override = _material(Color(0.25, 0.68, 1.0), true)
	add_child(ring)
	_add_box("Portal base", pos + Vector3(0, 0.3, 0), Vector3(4.0, 0.6, 0.8), Color(0.22, 0.25, 0.34))

func _add_crystal(pos: Vector3) -> void:
	var crystal := MeshInstance3D.new()
	var mesh := PrismMesh.new()
	mesh.size = Vector3(0.8, 1.8, 0.8)
	crystal.mesh = mesh
	crystal.position = pos + Vector3(0, 0.9, 0)
	crystal.material_override = _material(Color(0.35, 0.72, 1.0), true)
	add_child(crystal)

func _material(color: Color, glow: bool = false) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	if glow:
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = 1.4
	return mat

func _build_menu() -> void:
	menu_layer = CanvasLayer.new()
	add_child(menu_layer)
	var background := ColorRect.new()
	background.color = Color(0.025, 0.035, 0.075, 0.96)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	menu_layer.add_child(background)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	menu_layer.add_child(center)
	var column := VBoxContainer.new()
	column.custom_minimum_size = Vector2(560, 0)
	column.add_theme_constant_override("separation", 22)
	center.add_child(column)

	var title := Label.new()
	title.text = "ECHOES OF\nETERNITY"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 58)
	title.add_theme_color_override("font_color", Color(0.78, 0.86, 1.0))
	column.add_child(title)

	var subtitle := Label.new()
	subtitle.text = "Пробуждение Этерии"
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.add_theme_font_size_override("font_size", 24)
	subtitle.add_theme_color_override("font_color", Color(0.55, 0.72, 0.95))
	column.add_child(subtitle)

	var start_button := _make_button("ИГРАТЬ")
	start_button.pressed.connect(_start_game)
	column.add_child(start_button)

	var settings_button := _make_button("НАСТРОЙКИ")
	settings_button.pressed.connect(func(): _show_message("Настройки появятся в следующем обновлении."))
	column.add_child(settings_button)

	var note := Label.new()
	note.text = "Ранний Android-прототип"
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note.add_theme_color_override("font_color", Color(0.62, 0.66, 0.75))
	column.add_child(note)

func _build_hud() -> void:
	hud_layer = CanvasLayer.new()
	add_child(hud_layer)
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud_layer.add_child(root)

	info_label = Label.new()
	info_label.text = "Лес Этерии"
	info_label.position = Vector2(24, 28)
	info_label.add_theme_font_size_override("font_size", 26)
	root.add_child(info_label)

	var pad := GridContainer.new()
	pad.columns = 3
	pad.position = Vector2(24, 0)
	pad.anchor_top = 1.0
	pad.anchor_bottom = 1.0
	pad.offset_top = -250
	pad.offset_bottom = -30
	pad.add_child(_spacer())
	var up := _make_button("▲")
	_bind_hold(up, "forward")
	pad.add_child(up)
	pad.add_child(_spacer())
	var left := _make_button("◀")
	_bind_hold(left, "left")
	pad.add_child(left)
	var down := _make_button("▼")
	_bind_hold(down, "back")
	pad.add_child(down)
	var right := _make_button("▶")
	_bind_hold(right, "right")
	pad.add_child(right)
	root.add_child(pad)

	var magic := _make_button("ИМПУЛЬС")
	magic.anchor_left = 1.0
	magic.anchor_right = 1.0
	magic.anchor_top = 1.0
	magic.anchor_bottom = 1.0
	magic.offset_left = -230
	magic.offset_right = -24
	magic.offset_top = -130
	magic.offset_bottom = -42
	magic.pressed.connect(_magic_pulse)
	root.add_child(magic)

	var hint := Label.new()
	hint.text = "Проводи пальцем по правой части экрана, чтобы осмотреться"
	hint.anchor_left = 0.5
	hint.anchor_right = 1.0
	hint.anchor_top = 1.0
	hint.anchor_bottom = 1.0
	hint.offset_left = 8
	hint.offset_right = -18
	hint.offset_top = -44
	hint.offset_bottom = -12
	hint.add_theme_font_size_override("font_size", 14)
	hint.add_theme_color_override("font_color", Color(0.85, 0.88, 0.95))
	root.add_child(hint)

func _make_button(label_text: String) -> Button:
	var button := Button.new()
	button.text = label_text
	button.custom_minimum_size = Vector2(150, 78)
	button.add_theme_font_size_override("font_size", 22)
	return button

func _spacer() -> Control:
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(80, 72)
	return spacer

func _bind_hold(button: Button, action_name: String) -> void:
	button.button_down.connect(func(): pressed[action_name] = true)
	button.button_up.connect(func(): pressed[action_name] = false)

func _start_game() -> void:
	started = true
	menu_layer.visible = false
	_build_hud()

func _magic_pulse() -> void:
	if pulse_cooldown > 0.0:
		return
	pulse_cooldown = 1.0
	info_label.text = "Магический импульс! Энергия восстановится через мгновение."

func _show_message(message: String) -> void:
	var dialog := AcceptDialog.new()
	dialog.dialog_text = message
	add_child(dialog)
	dialog.popup_centered()
