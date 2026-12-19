extends Node3D

const CONTENT_URL := "https://github.com/ziman718ru-png/ECHOES-OF-ETERNITY/releases/download/android-content/ECHOES_CONTENT.pck"
const CONTENT_PATH := "user://downloads/ECHOES_CONTENT.pck"

var player: Node3D
var camera: Camera3D
var menu_layer: CanvasLayer
var menu_column: VBoxContainer
var hud_layer: CanvasLayer
var info_label: Label
var joystick: Control
var loading_label: Label
var loading_bar: ProgressBar
var download_request: HTTPRequest
var started := false
var pulse_cooldown := 0.0
var yaw := 0.0
var loading_active := false

# Adaptive mobile quality controller.
var _quality_timer := 0.0
var _quality_frame_time := 0.0
var _quality_frames := 0
var _slow_samples := 0
var _good_samples := 0
var _render_scale := 1.0
var _min_render_scale := 0.60
var _max_render_scale := 0.90
var _target_low_fps := 48.0
var _target_high_fps := 57.0
var _quality_profile_name := "balanced"
var _sun_light: DirectionalLight3D
var _world_ready := false
var _motion_smoothing_enabled := false
var _motion_smoothing_toggle: CheckButton
const USER_SETTINGS_PATH := "user://settings.cfg"
const LOD_NEAR_DISTANCE := 20.0
const LOD_FAR_DISTANCE := 42.0

func _ready() -> void:
	_load_user_settings()
	_apply_mobile_optimizations()
	get_tree().physics_interpolation = _motion_smoothing_enabled
	# CI smoke test builds the actual 3D world and imports the bundled models.
	if "--smoke-world" in OS.get_cmdline_user_args():
		await _build_world()
		print("WORLD_SMOKE_TEST_OK")
		get_tree().quit()
		return
	_build_menu()

func _load_user_settings() -> void:
	var config := ConfigFile.new()
	if config.load(USER_SETTINGS_PATH) == OK:
		_motion_smoothing_enabled = bool(config.get_value("graphics", "motion_smoothing", false))

func _save_user_settings() -> void:
	var config := ConfigFile.new()
	config.set_value("graphics", "motion_smoothing", _motion_smoothing_enabled)
	var err := config.save(USER_SETTINGS_PATH)
	if err != OK:
		push_warning("Could not save graphics settings: %s" % error_string(err))

func _on_motion_smoothing_toggled(enabled: bool) -> void:
	_motion_smoothing_enabled = enabled
	get_tree().physics_interpolation = enabled
	if is_instance_valid(player):
		player.reset_physics_interpolation()
	_save_user_settings()

func _apply_mobile_optimizations() -> void:
	var viewport := get_viewport()
	var screen_size := DisplayServer.screen_get_size()
	var pixel_count := int(screen_size.x) * int(screen_size.y)
	var cpu_cores := OS.get_processor_count()
	var model := OS.get_model_name().to_lower()
	var adapter := (RenderingServer.get_video_adapter_name() + " " + RenderingServer.get_video_adapter_vendor()).to_lower()
	# Avoid classifying a low-cost 8-core phone as a flagship from CPU count alone.
	# Infinix Hot 50i is deliberately assigned Performance until physical profiling proves otherwise.
	var known_entry_phone := model.contains("hot 50i") or model.contains("x6531b") or model.contains("redmi a") or model.contains("galaxy a0")
	var known_fast_gpu := adapter.contains("adreno 7") or adapter.contains("adreno 8") or adapter.contains("mali-g7") or adapter.contains("immortalis")
	if known_entry_phone or cpu_cores <= 4 or pixel_count >= 2500000:
		_quality_profile_name = "performance"
		_min_render_scale = 0.55
		_max_render_scale = 0.72
		_render_scale = 0.65
		_target_low_fps = 27.0
		_target_high_fps = 33.0
	elif cpu_cores >= 8 and pixel_count <= 1600000 and known_fast_gpu:
		_quality_profile_name = "quality"
		_min_render_scale = 0.70
		_max_render_scale = 0.92
		_render_scale = 0.86
		_target_low_fps = 48.0
		_target_high_fps = 57.0
	else:
		_quality_profile_name = "balanced"
		_min_render_scale = 0.60
		_max_render_scale = 0.82
		_render_scale = 0.74
		_target_low_fps = 40.0
		_target_high_fps = 50.0
	viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	viewport.scaling_3d_scale = _render_scale
	viewport.mesh_lod_threshold = 1.5
	RenderingServer.set_default_clear_color(Color(0.025, 0.035, 0.07, 1.0))
	Engine.max_fps = 60
	Engine.physics_ticks_per_second = 30
	# Compatibility renderer provides frustum culling; explicit distance LOD is used as fallback.
	print("Mobile graphics profile: %s (%d CPU cores, %d pixels, model: %s, GPU: %s)" % [_quality_profile_name, cpu_cores, pixel_count, model, adapter])
func _process(delta: float) -> void:
	if loading_active and is_instance_valid(download_request):
		var total := download_request.get_body_size()
		var received := download_request.get_downloaded_bytes()
		if total > 0:
			loading_bar.value = clampf(float(received) / float(total) * 100.0, 0.0, 99.0)
			loading_label.text = "Загрузка ресурсов: %d%%" % int(loading_bar.value)
		else:
			loading_label.text = "Подключение к серверу ресурсов…"
	if started:
		_update_dynamic_quality(delta)
	pulse_cooldown = maxf(0.0, pulse_cooldown - delta)

func _physics_process(delta: float) -> void:
	if not started or not is_instance_valid(player):
		return
	# Apply camera/player rotation and movement on fixed ticks so Godot can
	# interpolate transforms smoothly between physics updates.
	player.rotation.y = yaw
	var stick := Vector2.ZERO
	if is_instance_valid(joystick):
		stick = joystick.get("output")
	var direction := player.global_transform.basis.x * stick.x
	direction += player.global_transform.basis.z * stick.y
	direction.y = 0.0
	if direction.length() > 0.08:
		player.global_position += direction.normalized() * 4.5 * minf(stick.length(), 1.0) * delta

func _update_dynamic_quality(delta: float) -> void:
	_quality_timer += delta
	_quality_frame_time += delta
	_quality_frames += 1
	if _quality_timer < 2.0:
		return
	var measured_fps := float(_quality_frames) / maxf(_quality_frame_time, 0.001)
	_quality_timer = 0.0
	_quality_frame_time = 0.0
	_quality_frames = 0
	if measured_fps < _target_low_fps:
		_slow_samples += 1
		_good_samples = 0
		if _slow_samples >= 2:
			if _render_scale > _min_render_scale:
				_render_scale = maxf(_min_render_scale, _render_scale - 0.06)
				get_viewport().scaling_3d_scale = _render_scale
			elif is_instance_valid(_sun_light) and _sun_light.shadow_enabled:
				_sun_light.shadow_enabled = false
			_slow_samples = 0
	elif measured_fps > _target_high_fps:
		_good_samples += 1
		_slow_samples = 0
		if _good_samples >= 4:
			if _render_scale < _max_render_scale:
				_render_scale = minf(_max_render_scale, _render_scale + 0.02)
				get_viewport().scaling_3d_scale = _render_scale
			elif is_instance_valid(_sun_light) and not _sun_light.shadow_enabled and _quality_profile_name != "performance":
				_sun_light.shadow_enabled = true
			_good_samples = 0
	else:
		_slow_samples = 0
		_good_samples = 0
func _unhandled_input(event: InputEvent) -> void:
	if not started:
		return
	if event is InputEventScreenDrag and event.position.x > get_viewport().size.x * 0.42:
		yaw -= event.relative.x * 0.004
	elif event is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		yaw -= event.relative.x * 0.004

func _build_menu() -> void:
	menu_layer = CanvasLayer.new()
	menu_layer.layer = 10
	add_child(menu_layer)

	var background := ColorRect.new()
	background.color = Color(0.018, 0.028, 0.055, 1.0)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	menu_layer.add_child(background)

	var backdrop := ColorRect.new()
	backdrop.color = Color(0.10, 0.18, 0.25, 0.28)
	backdrop.anchor_left = 0.0
	backdrop.anchor_right = 1.0
	backdrop.anchor_top = 0.0
	backdrop.anchor_bottom = 0.58
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	menu_layer.add_child(backdrop)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.offset_left = 20
	center.offset_right = -20
	menu_layer.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(minf(440.0, get_viewport().get_visible_rect().size.x - 40.0), 0.0)
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.035, 0.055, 0.09, 0.94)
	panel_style.border_color = Color(0.24, 0.48, 0.68, 0.72)
	panel_style.set_border_width_all(1)
	panel_style.set_corner_radius_all(22)
	panel_style.content_margin_left = 28
	panel_style.content_margin_right = 28
	panel_style.content_margin_top = 34
	panel_style.content_margin_bottom = 30
	panel.add_theme_stylebox_override("panel", panel_style)
	center.add_child(panel)

	var column := VBoxContainer.new()
	menu_column = column
	column.add_theme_constant_override("separation", 14)
	panel.add_child(column)

	var emblem := Label.new()
	emblem.text = "✦"
	emblem.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	emblem.add_theme_font_size_override("font_size", 34)
	emblem.add_theme_color_override("font_color", Color(0.45, 0.78, 1.0))
	column.add_child(emblem)

	var eyebrow := Label.new()
	eyebrow.text = "A FANTASY ADVENTURE"
	eyebrow.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	eyebrow.add_theme_font_size_override("font_size", 12)
	eyebrow.add_theme_color_override("font_color", Color(0.52, 0.70, 0.83))
	column.add_child(eyebrow)

	var title := Label.new()
	title.text = "ECHOES OF\nETERNITY"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 42)
	title.add_theme_color_override("font_color", Color(0.88, 0.93, 1.0))
	column.add_child(title)

	var divider := ColorRect.new()
	divider.custom_minimum_size = Vector2(92, 2)
	divider.color = Color(0.28, 0.63, 0.86, 0.9)
	divider.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	column.add_child(divider)

	var subtitle := Label.new()
	subtitle.text = "Пробудись. Исследуй. Измени Этерию."
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	subtitle.add_theme_font_size_override("font_size", 16)
	subtitle.add_theme_color_override("font_color", Color(0.67, 0.77, 0.88))
	column.add_child(subtitle)

	var spacer := Control.new()
	spacer.custom_minimum_size.y = 12
	column.add_child(spacer)

	var start_button := _make_button("НАЧАТЬ ПУТЕШЕСТВИЕ")
	start_button.custom_minimum_size = Vector2(0, 62)
	start_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var button_style := StyleBoxFlat.new()
	button_style.bg_color = Color(0.12, 0.38, 0.58, 1.0)
	button_style.border_color = Color(0.38, 0.72, 0.92, 1.0)
	button_style.set_border_width_all(1)
	button_style.set_corner_radius_all(13)
	button_style.content_margin_top = 10
	button_style.content_margin_bottom = 10
	start_button.add_theme_stylebox_override("normal", button_style)
	var hover_style := button_style.duplicate() as StyleBoxFlat
	hover_style.bg_color = Color(0.16, 0.48, 0.69, 1.0)
	start_button.add_theme_stylebox_override("hover", hover_style)
	start_button.add_theme_stylebox_override("pressed", hover_style)
	start_button.add_theme_color_override("font_color", Color(0.96, 0.98, 1.0))
	start_button.add_theme_font_size_override("font_size", 17)
	start_button.pressed.connect(_begin_resource_download)
	column.add_child(start_button)

	var footer := Label.new()
	footer.text = "ANDROID  •  EARLY ACCESS"
	footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	footer.add_theme_font_size_override("font_size", 10)
	footer.add_theme_color_override("font_color", Color(0.42, 0.52, 0.63))
	column.add_child(footer)

	loading_label = Label.new()
	loading_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	loading_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	loading_label.add_theme_font_size_override("font_size", 15)
	loading_label.add_theme_color_override("font_color", Color(0.75, 0.87, 0.96))
	loading_label.visible = false
	column.add_child(loading_label)

	loading_bar = ProgressBar.new()
	loading_bar.custom_minimum_size = Vector2(0, 12)
	loading_bar.min_value = 0
	loading_bar.max_value = 100
	loading_bar.value = 0
	loading_bar.show_percentage = true
	loading_bar.visible = false
	column.add_child(loading_bar)

func _begin_resource_download() -> void:
	if loading_active:
		return
	var existing := FileAccess.open(CONTENT_PATH, FileAccess.READ)
	if existing != null:
		existing.close()
		if ProjectSettings.load_resource_pack(CONTENT_PATH, true):
			_start_world()
			return
		DirAccess.remove_absolute(ProjectSettings.globalize_path(CONTENT_PATH))

	loading_active = true
	_set_menu_loading(true)
	loading_label.text = "Подготовка загрузки…"
	loading_bar.value = 0
	var folder := ProjectSettings.globalize_path("user://downloads")
	var make_dir_error := DirAccess.make_dir_recursive_absolute(folder)
	if make_dir_error != OK and make_dir_error != ERR_ALREADY_EXISTS:
		_download_failed("Не удалось подготовить память телефона.")
		return

	download_request = HTTPRequest.new()
	download_request.timeout = 300.0
	download_request.download_file = ProjectSettings.globalize_path(CONTENT_PATH)
	download_request.body_size_limit = 300 * 1024 * 1024
	add_child(download_request)
	download_request.request_completed.connect(_on_content_downloaded)
	var err := download_request.request(CONTENT_URL)
	if err != OK:
		_download_failed("Не удалось начать загрузку. Проверь интернет и нажми «Повторить».")

func _on_content_downloaded(result: int, response_code: int, _headers: PackedStringArray, _body: PackedByteArray) -> void:
	loading_active = false
	if result != HTTPRequest.RESULT_SUCCESS or response_code != 200:
		_download_failed("Загрузка не удалась (HTTP %d). Проверь интернет и попробуй ещё раз." % response_code)
		return
	loading_bar.value = 100
	loading_label.text = "Проверка игровых ресурсов…"
	if not ProjectSettings.load_resource_pack(CONTENT_PATH, true):
		_download_failed("Пакет ресурсов повреждён. Нажми «Повторить» для новой загрузки.")
		return
	if is_instance_valid(download_request):
		download_request.queue_free()
	_start_world()

func _download_failed(message: String) -> void:
	loading_active = false
	if is_instance_valid(download_request):
		download_request.queue_free()
	var file_path := ProjectSettings.globalize_path(CONTENT_PATH)
	if FileAccess.file_exists(CONTENT_PATH):
		DirAccess.remove_absolute(file_path)
	loading_label.text = message
	loading_bar.visible = false
	var retry := _make_button("ПОВТОРИТЬ")
	retry.pressed.connect(_begin_resource_download)
	menu_column.add_child(retry)
	loading_active = false

func _set_menu_loading(is_loading: bool) -> void:
	loading_label.visible = true
	loading_bar.visible = is_loading
	for child in menu_column.get_children():
		if child is Button:
			child.disabled = is_loading

func _start_world() -> void:
	loading_active = false
	if is_instance_valid(menu_layer):
		menu_layer.queue_free()
	await _build_world()
	_build_hud()
	started = true
	_world_ready = true

func _build_world() -> void:
	var environment := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color(0.12, 0.22, 0.4)
	sky_material.sky_horizon_color = Color(0.55, 0.64, 0.72)
	sky_material.ground_bottom_color = Color(0.08, 0.1, 0.09)
	sky_material.ground_horizon_color = Color(0.28, 0.32, 0.3)
	sky.sky_material = sky_material
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.48, 0.55, 0.72)
	env.ambient_light_energy = 0.7
	# Mobile-safe baseline: no expensive screen-space effects.
	env.ssao_enabled = false
	env.ssil_enabled = false
	env.glow_enabled = false
	env.volumetric_fog_enabled = false
	env.fog_enabled = true
	env.fog_light_color = Color(0.48, 0.57, 0.66)
	env.fog_density = 0.006
	environment.environment = env
	add_child(environment)

	_sun_light = DirectionalLight3D.new()
	_sun_light.rotation_degrees = Vector3(-48, -28, 0)
	_sun_light.light_energy = 1.15
	_sun_light.shadow_enabled = _quality_profile_name != "performance"
	_sun_light.directional_shadow_max_distance = 18.0 if _quality_profile_name == "balanced" else 24.0
	_sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	add_child(_sun_light)

	_add_box("Forest floor", Vector3(0, -0.35, 0), Vector3(70, 0.6, 70), Color(0.12, 0.22, 0.15))
	_add_box("Ancient path", Vector3(0, -0.02, -5), Vector3(5, 0.12, 28), Color(0.34, 0.29, 0.22))
	# Batched low-cost forest is always present; a small number of detailed
	# foreground assets add visual variety without flooding mobile draw calls.
	_add_fallback_forest()
	await _add_polyhaven_models()
	_add_portal(Vector3(0, 0, -19))
	_add_crystal(Vector3(4, 0, -8))
	_add_crystal(Vector3(-5, 0, -12))

	player = Node3D.new()
	player.name = "Player"
	player.position = Vector3(0, 0.1, 5)
	add_child(player)
	player.reset_physics_interpolation()
	camera = Camera3D.new()
	camera.position = Vector3(0, 1.65, 0)
	camera.far = 44.0 if _quality_profile_name == "performance" else (50.0 if _quality_profile_name == "balanced" else 58.0)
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

func _add_fallback_forest() -> void:
	# Four instanced batches create two stylized tree silhouettes with very few draw calls.
	var broadleaf_positions := PackedVector3Array()
	var pine_positions := PackedVector3Array()
	for i in range(24):
		var x := float((i * 17) % 39) - 19.0
		var z := float((i * 23) % 43) - 21.0
		if absf(x) < 4.0 and z < 6.0 and z > -18.0:
			continue
		var tree_pos := Vector3(x, 0.0, z)
		if i % 3 == 0:
			pine_positions.append(tree_pos)
		else:
			broadleaf_positions.append(tree_pos)
	if not broadleaf_positions.is_empty():
		var trunk := CylinderMesh.new()
		trunk.top_radius = 0.13
		trunk.bottom_radius = 0.24
		trunk.height = 2.5
		_add_multimesh_batch(trunk, _material(Color(0.28, 0.17, 0.11)), broadleaf_positions, Vector3(0.0, 1.25, 0.0), Vector3.ONE, 52.0)
		var broadleaf := _make_broadleaf_canopy_mesh()
		_add_multimesh_batch(broadleaf, _material(Color(0.16, 0.38, 0.24)), broadleaf_positions, Vector3(0.0, 2.75, 0.0), Vector3.ONE, 52.0)
	if not pine_positions.is_empty():
		var pine_trunk := CylinderMesh.new()
		pine_trunk.top_radius = 0.10
		pine_trunk.bottom_radius = 0.19
		pine_trunk.height = 3.0
		_add_multimesh_batch(pine_trunk, _material(Color(0.26, 0.16, 0.11)), pine_positions, Vector3(0.0, 1.5, 0.0), Vector3.ONE, 52.0)
		_add_multimesh_batch(_make_pine_canopy_mesh(), _material(Color(0.10, 0.30, 0.22)), pine_positions, Vector3(0.0, 0.0, 0.0), Vector3.ONE, 52.0)

func _make_broadleaf_canopy_mesh() -> Mesh:
	var sphere := SphereMesh.new()
	sphere.radial_segments = 7
	sphere.rings = 4
	sphere.radius = 1.0
	sphere.height = 1.9
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.append_from(sphere, 0, Transform3D(Basis.IDENTITY.scaled(Vector3(1.0, 0.92, 0.95)), Vector3(0.0, 0.25, 0.0)))
	surface.append_from(sphere, 0, Transform3D(Basis.IDENTITY.scaled(Vector3(0.78, 0.76, 0.78)), Vector3(-0.72, 0.72, 0.0)))
	surface.append_from(sphere, 0, Transform3D(Basis.IDENTITY.scaled(Vector3(0.80, 0.78, 0.80)), Vector3(0.68, 0.68, 0.08)))
	surface.generate_normals()
	return surface.commit()

func _make_pine_canopy_mesh() -> Mesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var levels: Array[Vector2] = [Vector2(1.18, 0.85), Vector2(1.85, 0.68), Vector2(2.48, 0.48), Vector2(3.12, 0.05)]
	var segments := 7
	for level in range(levels.size() - 1):
		var lower: Vector2 = levels[level]
		var upper: Vector2 = levels[level + 1]
		for i in range(segments):
			var a0 := TAU * float(i) / float(segments)
			var a1 := TAU * float(i + 1) / float(segments)
			var p0 := Vector3(cos(a0) * lower.y, lower.x, sin(a0) * lower.y)
			var p1 := Vector3(cos(a1) * lower.y, lower.x, sin(a1) * lower.y)
			var tip := Vector3(0.0, upper.x, 0.0)
			surface.add_vertex(p0)
			surface.add_vertex(p1)
			surface.add_vertex(tip)
	surface.generate_normals()
	return surface.commit()

func _add_multimesh_batch(mesh: Mesh, material: Material, positions: PackedVector3Array, offset: Vector3, object_scale: Vector3, visible_distance: float) -> void:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = mesh
	batch.instance_count = positions.size()
	for i in range(positions.size()):
		var basis := Basis.IDENTITY.scaled(object_scale)
		batch.set_instance_transform(i, Transform3D(basis, positions[i] + offset))
	var batch_node := MultiMeshInstance3D.new()
	batch_node.multimesh = batch
	batch_node.material_override = material
	batch_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	batch_node.visibility_range_end = visible_distance
	batch_node.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	add_child(batch_node)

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
	mat.roughness = 0.88
	if glow:
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = 1.4
	return mat

func _build_hud() -> void:
	hud_layer = CanvasLayer.new()
	hud_layer.layer = 5
	add_child(hud_layer)
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud_layer.add_child(root)
	info_label = Label.new()
	info_label.text = "Лес Этерии"
	info_label.position = Vector2(24, 28)
	info_label.add_theme_font_size_override("font_size", 26)
	root.add_child(info_label)
	joystick = Control.new()
	joystick.name = "VirtualJoystick"
	joystick.set_script(load("res://Scripts/virtual_joystick.gd"))
	joystick.anchor_left = 0.0
	joystick.anchor_right = 0.0
	joystick.anchor_top = 1.0
	joystick.anchor_bottom = 1.0
	joystick.offset_left = 28
	joystick.offset_right = 220
	joystick.offset_top = -220
	joystick.offset_bottom = -28
	joystick.z_index = 10
	root.add_child(joystick)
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
	hint.text = "Левая сторона — движение · Правая — обзор"
	hint.anchor_left = 0.5
	hint.anchor_right = 1.0
	hint.anchor_top = 0.0
	hint.anchor_bottom = 0.0
	hint.offset_left = 8
	hint.offset_right = -18
	hint.offset_top = 24
	hint.offset_bottom = 52
	hint.add_theme_font_size_override("font_size", 16)
	hint.add_theme_color_override("font_color", Color(0.85, 0.88, 0.95))
	root.add_child(hint)

func _make_button(label_text: String) -> Button:
	var button := Button.new()
	button.text = label_text
	button.custom_minimum_size = Vector2(150, 68)
	button.add_theme_font_size_override("font_size", 22)
	return button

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

func _add_polyhaven_models() -> bool:
	var manifest_path := "res://Assets/PolyHaven/asset_manifest.json"
	if not FileAccess.file_exists(manifest_path):
		push_warning("Optional environment pack is missing; using fallback forest.")
		return false
	var file := FileAccess.open(manifest_path, FileAccess.READ)
	if file == null:
		push_warning("Could not read the environment asset manifest.")
		return false
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if not parsed is Dictionary or not parsed.has("assets"):
		push_warning("Environment asset manifest is invalid.")
		return false
	var tree_scenes: Array[PackedScene] = []
	var rock_scenes: Array[PackedScene] = []
	# Prefer the hand-picked CC0 stylized tree pack over photorealistic fallback models.
	var stylized_manifest_path := "res://Assets/StylizedTrees/tree_manifest.json"
	if FileAccess.file_exists(stylized_manifest_path):
		var stylized_file := FileAccess.open(stylized_manifest_path, FileAccess.READ)
		if stylized_file != null:
			var stylized_data: Variant = JSON.parse_string(stylized_file.get_as_text())
			if stylized_data is Dictionary:
				for model_path in stylized_data.get("trees", []):
					var stylized_scene := load(str(model_path)) as PackedScene
					if stylized_scene != null:
						tree_scenes.append(stylized_scene)

	for asset in parsed["assets"]:
		if not asset is Dictionary or not asset.has("model"):
			continue
		var packed := load(str(asset["model"])) as PackedScene
		if packed == null:
			continue
		if str(asset.get("role", "")) == "tree":
			if tree_scenes.is_empty():
				tree_scenes.append(packed)
		elif str(asset.get("role", "")) in ["rock", "plant"]:
			rock_scenes.append(packed)
	var rng := RandomNumberGenerator.new()
	rng.seed = 87123
	if not tree_scenes.is_empty():
		for i in range(5):
			var instance := tree_scenes[i % tree_scenes.size()].instantiate()
			var x := rng.randf_range(-25.0, 25.0)
			var z := rng.randf_range(-25.0, 20.0)
			if absf(x) < 5.0 and z < 5.0 and z > -18.0:
				x = 8.0 if x >= 0.0 else -8.0
			instance.position = Vector3(x, 0.0, z)
			instance.rotation.y = rng.randf_range(0.0, TAU)
			instance.scale = Vector3.ONE * rng.randf_range(0.85, 1.2)
			_add_world_instance(instance, LOD_FAR_DISTANCE, "tree")
			# Spread scene instantiation across frames to avoid a single large hitch.
			await get_tree().process_frame
	if not rock_scenes.is_empty():
		for i in range(4):
			var instance := rock_scenes[rng.randi_range(0, rock_scenes.size() - 1)].instantiate()
			instance.position = Vector3(rng.randf_range(-27.0, 27.0), 0.0, rng.randf_range(-25.0, 23.0))
			instance.rotation.y = rng.randf_range(0.0, TAU)
			instance.scale = Vector3.ONE * rng.randf_range(0.55, 1.25)
			_add_world_instance(instance, 30.0, "rock")
			await get_tree().process_frame
	return not tree_scenes.is_empty()

func _add_world_instance(instance: Node3D, visible_distance: float, lod_type: String) -> void:
	# High-detail imported model is only drawn in the near field.
	_set_geometry_visibility(instance, 2.0, LOD_NEAR_DISTANCE)
	add_child(instance)
	# A cheap primitive silhouette replaces the imported mesh at medium range.
	var lod := _make_mobile_lod_proxy(lod_type)
	lod.transform = instance.transform
	_set_geometry_visibility(lod, LOD_NEAR_DISTANCE, visible_distance)
	add_child(lod)

func _set_geometry_visibility(root: Node3D, near_distance: float, far_distance: float) -> void:
	if root is GeometryInstance3D:
		var root_geometry := root as GeometryInstance3D
		root_geometry.visibility_range_begin = near_distance
		root_geometry.visibility_range_end = far_distance
		root_geometry.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		root_geometry.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for node in root.find_children("*", "GeometryInstance3D", true, false):
		var geometry := node as GeometryInstance3D
		geometry.visibility_range_begin = near_distance
		geometry.visibility_range_end = far_distance
		geometry.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		geometry.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _make_mobile_lod_proxy(lod_type: String) -> Node3D:
	var proxy := Node3D.new()
	proxy.name = "MobileLOD_" + lod_type
	if lod_type == "tree":
		var trunk := MeshInstance3D.new()
		var trunk_mesh := CylinderMesh.new()
		trunk_mesh.top_radius = 0.16
		trunk_mesh.bottom_radius = 0.25
		trunk_mesh.height = 2.1
		trunk.mesh = trunk_mesh
		trunk.position.y = 1.05
		trunk.material_override = _material(Color(0.25, 0.15, 0.1))
		proxy.add_child(trunk)
		var crown := MeshInstance3D.new()
		var crown_mesh := SphereMesh.new()
		crown_mesh.radius = 1.05
		crown_mesh.height = 1.9
		crown.mesh = crown_mesh
		crown.position.y = 2.45
		crown.material_override = _material(Color(0.12, 0.32, 0.2))
		proxy.add_child(crown)
	else:
		var rock := MeshInstance3D.new()
		var rock_mesh := SphereMesh.new()
		rock_mesh.radius = 0.8
		rock_mesh.height = 1.1
		rock.mesh = rock_mesh
		rock.position.y = 0.45
		rock.scale = Vector3(1.25, 0.7, 1.0)
		rock.material_override = _material(Color(0.30, 0.32, 0.34))
		proxy.add_child(rock)
	return proxy
