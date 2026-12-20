extends Node3D

# Final release rebuild: keeps the Android content pack synchronized with the latest menu and environment.

const CONTENT_MANIFEST_URL := "https://github.com/ziman718ru-png/ECHOES-OF-ETERNITY/releases/download/android-content/content_manifest.json"
const CONTENT_PATH := "user://downloads/ECHOES_CONTENT.pck"
const CONTENT_TEMP_PATH := "user://downloads/ECHOES_CONTENT.pck.part"
const CONTENT_BACKUP_PATH := "user://downloads/ECHOES_CONTENT.pck.previous"
const CONTENT_VERSION_PATH := "user://downloads/content_version.txt"
const PARALLEL_DOWNLOAD_STREAMS := 2
const DOWNLOAD_RANGE_MIN_SIZE := 8 * 1024 * 1024
const DOWNLOAD_CHUNK_RETRIES := 2
const DOWNLOAD_BUFFER_SIZE := 512 * 1024
const DOWNLOAD_CHUNK_TIMEOUT := 180.0
const DOWNLOAD_SINGLE_TIMEOUT := 600.0
const DOWNLOAD_RETRY_DELAY := 1.5
const DOWNLOAD_STALL_TIMEOUT := 45.0

var player: Node3D
var camera: Camera3D
var camera_pitch := 0.0
var _camera_touch_index := -1
var _camera_sensitivity := 0.0045
var _master_volume := 0.85
var castle_menu_diorama: Node3D
var _menu_background_timer := 0.0
var _castle_background_active := false
var menu_layer: CanvasLayer
var _pause_menu_layer: CanvasLayer
var _windowed_mode_before_fullscreen := DisplayServer.WINDOW_MODE_WINDOWED
var menu_column: VBoxContainer
var hud_layer: CanvasLayer
var info_label: Label
var joystick: Control
var loading_label: Label
var loading_bar: ProgressBar
var loading_details_label: Label
var loading_speed_label: Label
var loading_eta_label: Label
var loading_stats_panel: VBoxContainer
var download_request: HTTPRequest
var _pending_content_version := ""
var _pending_content_url := ""
var _pending_content_size_bytes := 0
var _pending_content_sha256 := ""
var _parallel_download_chunks: Array[Dictionary] = []
var _parallel_download_active := false
var _parallel_download_merge_active := false
var _parallel_download_total_bytes := 0
var _parallel_download_completed_chunks := 0
var _parallel_merge_bytes := 0
var _single_download_attempts := 0
var started := false
var pulse_cooldown := 0.0
var yaw := 0.0
var loading_active := false
var menu_diorama: Node3D
var _menu_time := 0.0
var _menu_backdrop_material: ShaderMaterial
var _menu_serif_font: Font
var _menu_float_nodes: Array[Node3D] = []
var _menu_float_origins: Array[Vector3] = []
var _menu_spin_speeds: Array[float] = []
var _menu_light: DirectionalLight3D
var _menu_button_tweens: Dictionary = {}
var _loading_tracks_file_download := false
var _loading_last_sample_bytes := 0
var _loading_last_sample_time := 0.0
var _loading_last_progress_bytes := 0
var _loading_last_progress_time := 0.0
var _loading_smoothed_speed := 0.0

# Tutorial, player vitality and arcane combo-combat state.
const PLAYER_MAX_HP := 200
const ENEMY_MAX_HP := 120
var tutorial_elapsed := 0.0
var tutorial_seen := false
var quest_started := false
var quest_completed := false
var player_hp := PLAYER_MAX_HP
var player_style := "Арканная магия"
var player_damage := 25
var enemies: Array[Dictionary] = []
var attack_button: Button
var dodge_button: Button
var health_bar: ProgressBar
var health_value_label: Label
var quest_status_label: Label
var combo_status_label: Label
var combat_message_label: Label
var _combat_message_timer := 0.0
var combo_stage := 0
var combo_window_timer := 0.0
var attack_cooldown := 0.0
var dodge_cooldown := 0.0
var dodge_time := 0.0
var player_invulnerability := 0.0
var dodge_direction := Vector3.ZERO
var _fist_visual: Node3D
var _fist_visual_home := Vector3(0.53, -0.46, -0.94)
var _attack_tween: Tween
var _arcane_idle_rune: Node3D
var _arcane_idle_clock := 0.0
var _camera_home_position := Vector3(0.0, 1.62, 0.0)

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
var _sway_trees_enabled := true
var _sway_foliage_enabled := true
var _sway_grass_enabled := true
var _sway_nodes: Array[Dictionary] = []
var _sway_clock := 0.0
var _task_tutorial_tween: Tween
var _task_dialog_open := false
var _task_tutorial_overlay: ColorRect
var _quest_overlay: ColorRect
var _task_tutorial_button: Button
var _quest_close_button: Button
var _combat_ui_refresh_timer := 0.0
var _grass_sway_material: ShaderMaterial
var quest_journal_button: Button
var quest_journal_panel: PanelContainer
var quest_journal_open := false
var _cursor_was_captured_before_journal := false
var quest_title_label: Label
var quest_description_label: Label
var quest_detail_status: Label
var quest_objective_label: Label
var quest_progress_bar: ProgressBar
var quest_reward_label: Label
var quest_inventory_label: Label
var quest_account_label: Label
var quest_accept_button: Button
var player_gold := 0
var player_adventure_xp := 0
var quest_kills := 0
var quest_reward_given := false
var player_inventory: Dictionary = {}
const SAVE_PROGRESS_PATH := "user://progress.cfg"
const USER_SETTINGS_PATH := "user://settings.cfg"
const LOD_NEAR_DISTANCE := 20.0
const LOD_FAR_DISTANCE := 42.0

func _safe_node3d(value: Variant) -> Node3D:
	if not is_instance_valid(value):
		return null
	return value as Node3D

func _safe_http_request(value: Variant) -> HTTPRequest:
	if not is_instance_valid(value):
		return null
	return value as HTTPRequest

func _is_pc_build() -> bool:
	return OS.has_feature("pc") or "--force-pc" in OS.get_cmdline_user_args()

func _ready() -> void:
	_load_user_settings()
	_load_game_progress()
	_apply_mobile_optimizations()
	get_tree().physics_interpolation = _motion_smoothing_enabled
	# PC smoke test checks imported environment assets, touch UI removal, Ctrl mouse capture and task overlay lifecycle.
	if "--smoke-pc" in OS.get_cmdline_user_args():
		if not _is_pc_build():
			push_error("PC_FEATURE_NOT_ENABLED")
			get_tree().quit(1)
			return
		quest_completed = false
		quest_started = false
		quest_reward_given = false
		quest_kills = 0
		player_gold = 0
		player_adventure_xp = 0
		player_inventory.clear()
		await _build_world()
		_build_hud()
		started = true
		var assets_ok := _sway_nodes.size() >= 100 and is_instance_valid(_grass_sway_material)
		var touch_ui_hidden := not joystick.visible and not attack_button.visible and not dodge_button.visible
		var notebook_visible := is_instance_valid(quest_journal_button) and quest_journal_button.visible
		var ctrl_event := InputEventKey.new()
		ctrl_event.keycode = KEY_CTRL
		ctrl_event.pressed = true
		_unhandled_input(ctrl_event)
		var ctrl_releases := Input.mouse_mode == Input.MOUSE_MODE_VISIBLE
		ctrl_event.pressed = false
		_unhandled_input(ctrl_event)
		var ctrl_recaptures := DisplayServer.get_name() == "headless" or Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
		_open_quest_journal()
		var journal_opens := is_instance_valid(quest_journal_panel) and quest_journal_panel.visible
		_accept_first_quest()
		var quest_accepted := quest_started and not quest_journal_panel.visible
		for enemy_index in range(3):
			_apply_enemy_damage(enemy_index, ENEMY_MAX_HP)
		var rewards_auto_granted := quest_completed and quest_reward_given and player_gold == 100 and player_adventure_xp == 150 and int(player_inventory.get("wanderer_seal", 0)) == 1
		var gold_before_duplicate := player_gold
		_grant_quest_rewards()
		var rewards_only_once := player_gold == gold_before_duplicate
		_open_quest_journal()
		var completed_state_visible := quest_journal_panel.visible and quest_detail_status.text.contains("ЗАВЕРШЕНО")
		_close_quest_journal()
		var fullscreen_handler_ready := has_method("_toggle_fullscreen")
		_open_pause_menu()
		var pause_opens := get_tree().paused and is_instance_valid(_pause_menu_layer)
		_close_pause_menu()
		# Allow queued UI nodes and pressed-button tweens to be freed before CI exits.
		await get_tree().create_timer(0.9).timeout
		var pause_closes := not get_tree().paused and _pause_menu_layer == null
		if assets_ok and touch_ui_hidden and notebook_visible and ctrl_releases and ctrl_recaptures and journal_opens and quest_accepted and rewards_auto_granted and rewards_only_once and completed_state_visible and fullscreen_handler_ready and pause_opens and pause_closes:
			print("QUEST_REWARD_AUTO_GRANT_OK gold=", player_gold, " xp=", player_adventure_xp, " seal=", player_inventory.get("wanderer_seal", 0))
			print("WINDOWS_PC_FEATURES_SMOKE_TEST_OK sway_nodes=", _sway_nodes.size())
			print("PAUSE_MENU_SMOKE_TEST_OK fullscreen_handler=true")
		else:
			push_error("WINDOWS_PC_FEATURES_SMOKE_TEST_FAILED assets=%s touch=%s notebook=%s ctrl=%s/%s journal=%s accepted=%s rewards=%s once=%s completed_ui=%s fullscreen=%s pause=%s/%s" % [assets_ok, touch_ui_hidden, notebook_visible, ctrl_releases, ctrl_recaptures, journal_opens, quest_accepted, rewards_auto_granted, rewards_only_once, completed_state_visible, fullscreen_handler_ready, pause_opens, pause_closes])
		var all_ok := assets_ok and touch_ui_hidden and notebook_visible and ctrl_releases and ctrl_recaptures and journal_opens and quest_accepted and rewards_auto_granted and rewards_only_once and completed_state_visible and fullscreen_handler_ready and pause_opens and pause_closes
		get_tree().quit(0 if all_ok else 1)
		return
	# CI smoke tests exercise both the imported 3D world and the interactive menu.
	if "--smoke-world" in OS.get_cmdline_user_args():
		await _build_world()
		print("WORLD_SMOKE_TEST_OK")
		get_tree().quit()
		return
	if "--smoke-controls" in OS.get_cmdline_user_args():
		await _build_world()
		_build_hud()
		started = true
		await get_tree().process_frame
		var valid_player := player is CharacterBody3D and is_instance_valid(camera) and is_instance_valid(joystick)
		var has_player_hitbox := is_instance_valid(player.get_node_or_null("PlayerHitbox"))
		if valid_player and has_player_hitbox and joystick.anchor_right == 0.5:
			print("GAMEPLAY_CONTROLS_SMOKE_TEST_OK")
		else:
			push_error("GAMEPLAY_CONTROLS_SMOKE_TEST_FAILED")
		get_tree().quit()
		return
	if "--smoke-quest" in OS.get_cmdline_user_args():
		await _build_world()
		_build_hud()
		started = true
		_start_first_quest()
		await get_tree().process_frame
		var valid_quest := enemies.size() == 3 and player_hp == 200 and player_damage == 25
		if valid_quest:
			print("FIRST_QUEST_SMOKE_TEST_OK")
		else:
			push_error("FIRST_QUEST_SMOKE_TEST_FAILED")
		get_tree().quit()
		return

	if "--smoke-combat" in OS.get_cmdline_user_args():
		# Make the combat test independent from any saved progress on this PC.
		quest_started = false
		quest_completed = false
		quest_reward_given = false
		quest_kills = 0
		player_hp = PLAYER_MAX_HP
		player_damage = 25
		player_gold = 0
		player_adventure_xp = 0
		player_inventory.clear()
		enemies.clear()
		await _build_world()
		_build_hud()
		started = true
		_start_first_quest()
		for hit_index in range(16):
			attack_cooldown = 0.0
			_player_attack()
		var valid_combat := quest_completed and enemies.size() == 3 and player_damage == 32 and player_hp == PLAYER_MAX_HP
		var arcane_hand_ok := is_instance_valid(_fist_visual) and _fist_visual.name == "FirstPersonArcaneHand"
		var arcane_pulse_ok := get_node_or_null("ArcanePulse_1") != null or get_node_or_null("ArcanePulse_2") != null or get_node_or_null("ArcanePulse_3") != null
		if valid_combat and arcane_hand_ok and arcane_pulse_ok:
			print("COMBAT_COMBO_SMOKE_TEST_OK")
			print("ARCANE_HAND_AND_PULSE_SMOKE_TEST_OK")
		else:
			push_error("COMBAT_COMBO_SMOKE_TEST_FAILED combat=%s hand=%s pulse=%s" % [valid_combat, arcane_hand_ok, arcane_pulse_ok])
		# Let short visual tweens and impact cleanup finish before the headless test exits.
		await get_tree().create_timer(0.9).timeout
		get_tree().quit()
		return
	if "--smoke-death" in OS.get_cmdline_user_args():
		var death_test_nodes: Array[Node3D] = []
		for i in range(3):
			var dummy := Node3D.new()
			dummy.name = "DeathSmokeDummy_%d" % i
			dummy.position = Vector3(float(i) * 2.0, 1.5, 0.0)
			add_child(dummy)
			death_test_nodes.append(dummy)
			_play_cube_death(dummy, i)
		await get_tree().create_timer(1.35).timeout
		await get_tree().process_frame
		var all_removed := true
		for dummy in death_test_nodes:
			if is_instance_valid(dummy):
				all_removed = false
		for i in range(3):
			if is_instance_valid(get_node_or_null("CubeDeathEffect_%d" % i)):
				all_removed = false
		if all_removed:
			print("UNIQUE_DEATH_SMOKE_TEST_OK")
		else:
			push_error("UNIQUE_DEATH_SMOKE_TEST_FAILED")
		get_tree().quit()
		return
	if "--smoke-menu" in OS.get_cmdline_user_args():
		_build_menu()
		await get_tree().process_frame
		var version_footer := menu_column.get_child(menu_column.get_child_count() - 3) as Label if is_instance_valid(menu_column) and menu_column.get_child_count() >= 3 else null
		if is_instance_valid(_menu_backdrop_material) and is_instance_valid(menu_column) and menu_column.get_child_count() >= 8 and version_footer != null and version_footer.text.contains("BUILD 0.3.0"):
			print("MENU_SMOKE_TEST_OK version=0.3.0")
		else:
			push_error("MENU_SMOKE_TEST_FAILED")
		get_tree().quit()
		return
	_build_menu()

func _load_user_settings() -> void:
	var config := ConfigFile.new()
	if config.load(USER_SETTINGS_PATH) == OK:
		_motion_smoothing_enabled = bool(config.get_value("graphics", "motion_smoothing", false))
		_sway_trees_enabled = bool(config.get_value("graphics", "sway_trees", true))
		_sway_foliage_enabled = bool(config.get_value("graphics", "sway_foliage", true))
		_sway_grass_enabled = bool(config.get_value("graphics", "sway_grass", true))
		_camera_sensitivity = float(config.get_value("controls", "camera_sensitivity", 0.0045))
		_master_volume = float(config.get_value("audio", "master_volume", 0.85))
		AudioServer.set_bus_volume_db(0, linear_to_db(clampf(_master_volume, 0.0, 1.0)))

func _save_user_settings() -> void:
	var config := ConfigFile.new()
	config.set_value("graphics", "motion_smoothing", _motion_smoothing_enabled)
	config.set_value("graphics", "sway_trees", _sway_trees_enabled)
	config.set_value("graphics", "sway_foliage", _sway_foliage_enabled)
	config.set_value("graphics", "sway_grass", _sway_grass_enabled)
	config.set_value("controls", "camera_sensitivity", _camera_sensitivity)
	config.set_value("audio", "master_volume", _master_volume)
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
	if _is_pc_build():
		_quality_profile_name = "desktop"
		_render_scale = 1.0
		_min_render_scale = 1.0
		_max_render_scale = 1.0
		_target_low_fps = 55.0
		_target_high_fps = 60.0
		viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
		viewport.scaling_3d_scale = 1.0
		viewport.mesh_lod_threshold = 1.0
		Engine.max_fps = 60
		Engine.physics_ticks_per_second = 60
		RenderingServer.set_default_clear_color(Color(0.025, 0.035, 0.07, 1.0))
		print("Windows PC graphics profile: desktop / full render scale / 60 FPS")
		return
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
func _update_world_sway(delta: float) -> void:
	_sway_clock += delta
	if is_instance_valid(_grass_sway_material):
		_grass_sway_material.set_shader_parameter("sway_enabled", _sway_grass_enabled)
	for entry in _sway_nodes:
		var node := _safe_node3d(entry.get("node"))
		if not is_instance_valid(node):
			continue
		var kind := str(entry.get("kind", "foliage"))
		var enabled := _sway_trees_enabled if kind == "tree" else _sway_foliage_enabled
		if not enabled:
			continue
		var origin: Vector3 = entry.get("origin", Vector3.ZERO)
		var phase := float(entry.get("phase", 0.0))
		var strength := 0.018 if kind == "tree" else 0.055
		node.rotation = origin + Vector3(sin(_sway_clock * 1.15 + phase) * strength, 0.0, cos(_sway_clock * 0.83 + phase) * strength * 0.65)

func _process(delta: float) -> void:
	if not started:
		_menu_time += delta
		if is_instance_valid(_menu_backdrop_material):
			_menu_backdrop_material.set_shader_parameter("time", _menu_time)
		if not _menu_float_nodes.is_empty():
			_menu_background_timer += delta
			if _menu_background_timer >= 12.0:
				_menu_background_timer = 0.0
				_castle_background_active = not _castle_background_active
				if is_instance_valid(menu_diorama): menu_diorama.visible = not _castle_background_active
				if is_instance_valid(castle_menu_diorama): castle_menu_diorama.visible = _castle_background_active
				if _castle_background_active and is_instance_valid(castle_menu_diorama):
					var castle_camera := castle_menu_diorama.find_child("Camera3D", true, false) as Camera3D
					if castle_camera != null: castle_camera.make_current()
				elif is_instance_valid(menu_diorama):
					var island_camera := menu_diorama.find_child("Camera3D", true, false) as Camera3D
					if island_camera != null: island_camera.make_current()
			for i in range(_menu_float_nodes.size()):
				var floating_node: Node3D = _menu_float_nodes[i]
				if is_instance_valid(floating_node):
					floating_node.rotation.y += delta * _menu_spin_speeds[i]
					floating_node.position.y = _menu_float_origins[i].y + sin(_menu_time * 1.15 + float(i) * 1.63) * 0.13
			if is_instance_valid(_menu_light):
				_menu_light.light_energy = 1.28 + sin(_menu_time * 0.7) * 0.08
	if loading_active:
		_update_loading_progress()
	if started:
		_update_world_sway(delta)
		_update_dynamic_quality(delta)
		_update_quest_simulation(delta)
		_update_combat_timers(delta)
		if is_instance_valid(_arcane_idle_rune):
			_arcane_idle_clock += delta
			_arcane_idle_rune.rotation.z = _arcane_idle_clock * 0.62
			_arcane_idle_rune.rotation.x = sin(_arcane_idle_clock * 0.75) * 0.10
			var rune_pulse := 1.0 + sin(_arcane_idle_clock * 2.4) * 0.035
			_arcane_idle_rune.scale = Vector3.ONE * rune_pulse
	pulse_cooldown = maxf(0.0, pulse_cooldown - delta)

func _physics_process(delta: float) -> void:
	if not started or not is_instance_valid(player) or not player is CharacterBody3D:
		return
	player.rotation.y = yaw
	camera.rotation.x = camera_pitch
	var stick := Vector2.ZERO
	if _is_pc_build():
		stick.y = float(Input.is_key_pressed(KEY_S)) - float(Input.is_key_pressed(KEY_W))
		stick.x = float(Input.is_key_pressed(KEY_D)) - float(Input.is_key_pressed(KEY_A))
		if stick.length() > 1.0:
			stick = stick.normalized()
	elif is_instance_valid(joystick):
		stick = joystick.get("output")
	var right := player.global_transform.basis.x
	var forward := -player.global_transform.basis.z
	var direction := right * stick.x - forward * stick.y
	direction.y = 0.0
	if direction.length() > 1.0:
		direction = direction.normalized()
	var body := player as CharacterBody3D
	if dodge_time > 0.0:
		body.velocity.x = dodge_direction.x * 10.5
		body.velocity.z = dodge_direction.z * 10.5
		dodge_time = maxf(0.0, dodge_time - delta)
	else:
		body.velocity.x = direction.x * (5.0 if _is_pc_build() else 4.5) * minf(stick.length(), 1.0)
		body.velocity.z = direction.z * (5.0 if _is_pc_build() else 4.5) * minf(stick.length(), 1.0)
	if not body.is_on_floor():
		body.velocity.y -= 18.0 * delta
	else:
		body.velocity.y = -0.25
	body.move_and_slide()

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
	# Fullscreen is available from the title screen and during gameplay.
	if _is_pc_build() and event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F11:
		_toggle_fullscreen()
		get_viewport().set_input_as_handled()
		return
	if not _is_pc_build():
		if not started:
			return
		var screen_width := get_viewport().get_visible_rect().size.x
		var camera_zone_left := screen_width * 0.5
		if event is InputEventScreenTouch:
			if event.pressed and event.position.x >= camera_zone_left and _camera_touch_index == -1:
				_camera_touch_index = event.index
			elif not event.pressed and event.index == _camera_touch_index:
				_camera_touch_index = -1
		elif event is InputEventScreenDrag and event.index == _camera_touch_index:
			yaw -= event.relative.x * _camera_sensitivity
			camera_pitch = clampf(camera_pitch - event.relative.y * _camera_sensitivity, deg_to_rad(-68.0), deg_to_rad(68.0))
		elif event is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and event.position.x >= camera_zone_left:
			yaw -= event.relative.x * _camera_sensitivity
			camera_pitch = clampf(camera_pitch - event.relative.y * _camera_sensitivity, deg_to_rad(-68.0), deg_to_rad(68.0))
		return
	if not started:
		return
	if event is InputEventKey and event.keycode == KEY_CTRL:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if event.pressed else Input.MOUSE_MODE_CAPTURED
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_J:
		if quest_journal_open:
			_close_quest_journal()
		else:
			_open_quest_journal()
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE and quest_journal_open:
		_close_quest_journal()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_F:
				_player_attack()
			KEY_SPACE:
				_begin_dodge()
			KEY_P:
				_open_pause_menu()
			KEY_F1:
				_open_menu_settings()
			KEY_ESCAPE:
				_open_pause_menu()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_player_attack()
	elif event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		yaw -= event.relative.x * _camera_sensitivity
		camera_pitch = clampf(camera_pitch - event.relative.y * _camera_sensitivity, deg_to_rad(-68.0), deg_to_rad(68.0))

func _build_menu() -> void:
	menu_layer = CanvasLayer.new()
	menu_layer.layer = 10
	add_child(menu_layer)

	var root_control := Control.new()
	root_control.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	menu_layer.add_child(root_control)

	var backdrop := ColorRect.new()
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var landscape_shader := Shader.new()
	landscape_shader.code = """
shader_type canvas_item;
uniform float time = 0.0;

float hash12(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash12(i);
	float b = hash12(i + vec2(1.0, 0.0));
	float c = hash12(i + vec2(0.0, 1.0));
	float d = hash12(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm(vec2 p) {
	float value = 0.0;
	float amplitude = 0.5;
	for (int i = 0; i < 4; i++) {
		value += noise2(p) * amplitude;
		p *= 2.03;
		amplitude *= 0.5;
	}
	return value;
}

float pine_layer(float x, float y, float count, float base_y, float min_h, float max_h) {
	float cell_x = x * count;
	float cell = floor(cell_x);
	float local_x = fract(cell_x) - 0.5;
	float seed = hash12(vec2(cell, count * 1.73));
	if (seed < 0.12) {
		return 0.0;
	}
	float tree_height = mix(min_h, max_h, seed);
	float tree_top = base_y - tree_height;
	float along_tree = clamp((y - tree_top) / tree_height, 0.0, 1.0);
	float branch_profile = 0.91 + 0.09 * sin(along_tree * 18.0 + seed * 5.0);
	float half_width = mix(0.008, 0.42, pow(along_tree, 0.92)) * branch_profile;
	float shape = 1.0 - smoothstep(half_width, half_width + 0.018, abs(local_x));
	float vertical = smoothstep(tree_top - 0.010, tree_top + 0.010, y);
	vertical *= 1.0 - smoothstep(base_y - 0.012, base_y + 0.012, y);
	return shape * vertical;
}

void fragment() {
	vec2 uv = UV;
	float fine_noise = fbm(vec2(uv.x * 8.0, uv.y * 11.0));

	vec3 sky_top = vec3(0.96, 0.63, 0.39);
	vec3 sky_horizon = vec3(1.00, 0.72, 0.49);
	vec3 sky_rose = vec3(0.91, 0.43, 0.43);
	vec3 color = mix(sky_top, sky_horizon, smoothstep(0.02, 0.44, uv.y));
	color = mix(color, sky_rose, smoothstep(0.30, 0.72, uv.y) * 0.48);

	float sun_glow = exp(-distance(uv, vec2(0.69, 0.29)) * 5.2) * 0.28;
	color += vec3(1.0, 0.49, 0.24) * sun_glow;

	vec2 cloud_uv = vec2(uv.x * 4.2 + time * 0.006, uv.y * 15.0 + 1.7);
	float cloud_noise = fbm(cloud_uv);
	float cloud_band = 1.0 - smoothstep(0.20, 0.39, uv.y);
	float clouds = smoothstep(0.60, 0.79, cloud_noise) * cloud_band;
	clouds *= 0.44;
	color = mix(color, vec3(1.0, 0.84, 0.64), clouds);

	float massif = exp(-pow((uv.x - 0.70) * 4.4, 2.0)) * 0.085;
	float sharp_peaks = max(0.0, 0.075 - abs(uv.x - 0.60) * 2.5);
	sharp_peaks = max(sharp_peaks, max(0.0, 0.145 - abs(uv.x - 0.665) * 3.0));
	sharp_peaks = max(sharp_peaks, max(0.0, 0.175 - abs(uv.x - 0.725) * 3.5));
	sharp_peaks = max(sharp_peaks, max(0.0, 0.135 - abs(uv.x - 0.790) * 3.1));
	sharp_peaks = max(sharp_peaks, max(0.0, 0.075 - abs(uv.x - 0.845) * 2.5));
	float ridge_detail = (fbm(vec2(uv.x * 18.0, 3.2)) - 0.5) * 0.060;
	ridge_detail += (fbm(vec2(uv.x * 37.0, 6.4)) - 0.5) * 0.024;
	ridge_detail += (noise2(vec2(uv.x * 54.0, 2.7)) - 0.5) * 0.016;
	float mountain_ridge = 0.440 - massif - sharp_peaks + ridge_detail;
	float mountain_mask = smoothstep(mountain_ridge - 0.004, mountain_ridge + 0.004, uv.y);
	vec3 mountain_color = mix(vec3(0.91, 0.29, 0.31), vec3(0.65, 0.18, 0.34), smoothstep(0.24, 0.64, uv.y));
	color = mix(color, mountain_color, mountain_mask);

	float ridge_2 = 0.505 + (fbm(vec2(uv.x * 7.8, 4.4)) - 0.5) * 0.040;
	float ridge_2_mask = smoothstep(ridge_2 - 0.008, ridge_2 + 0.008, uv.y);
	color = mix(color, vec3(0.36, 0.16, 0.36), ridge_2_mask);

	float far_forest = pine_layer(uv.x, uv.y, 45.0, 0.565, 0.030, 0.090);
	far_forest = max(far_forest, pine_layer(uv.x + 0.018, uv.y, 61.0, 0.575, 0.025, 0.070));
	color = mix(color, vec3(0.30, 0.115, 0.32), far_forest);

	float mid_forest = pine_layer(uv.x + 0.013, uv.y, 31.0, 0.785, 0.085, 0.195);
	mid_forest = max(mid_forest, pine_layer(uv.x - 0.021, uv.y, 46.0, 0.800, 0.065, 0.155));
	color = mix(color, vec3(0.105, 0.055, 0.16), mid_forest);

	float foreground = pine_layer(uv.x + 0.027, uv.y, 23.0, 1.04, 0.15, 0.32);
	foreground = max(foreground, pine_layer(uv.x - 0.016, uv.y, 39.0, 1.03, 0.11, 0.25));
	color = mix(color, vec3(0.055, 0.045, 0.105), foreground);

	float valley_darkening = smoothstep(0.72, 1.0, uv.y) * 0.48;
	color = mix(color, vec3(0.075, 0.055, 0.12), valley_darkening);

	float mist = exp(-pow((uv.y - 0.57) * 20.0, 2.0)) * 0.15;
	color = mix(color, vec3(0.72, 0.34, 0.43), mist);

	float left_shade = 1.0 - smoothstep(0.02, 0.68, uv.x);
	color = mix(color, vec3(0.12, 0.075, 0.13), left_shade * 0.46);

	float vignette = 1.0 - smoothstep(0.48, 1.02, distance(uv, vec2(0.50, 0.47)));
	color *= mix(0.70, 1.0, vignette);
	color += vec3(0.018, 0.012, 0.008) * (fine_noise - 0.5);
	COLOR = vec4(color, 1.0);
}
"""
	_menu_backdrop_material = ShaderMaterial.new()
	_menu_backdrop_material.shader = landscape_shader
	backdrop.material = _menu_backdrop_material
	root_control.add_child(backdrop)

	_menu_serif_font = SystemFont.new()
	(_menu_serif_font as SystemFont).font_names = PackedStringArray(["Georgia", "Noto Serif", "Liberation Serif", "serif"])

	var top_kicker := Label.new()
	top_kicker.text = "A FANTASY ADVENTURE"
	top_kicker.anchor_left = 0.038
	top_kicker.anchor_right = 0.70
	top_kicker.anchor_top = 0.065
	top_kicker.anchor_bottom = 0.105
	top_kicker.add_theme_font_size_override("font_size", 12)
	top_kicker.add_theme_color_override("font_color", Color(1.0, 0.90, 0.78, 0.93))
	top_kicker.add_theme_constant_override("shadow_offset_x", 1)
	top_kicker.add_theme_constant_override("shadow_offset_y", 1)
	top_kicker.add_theme_font_override("font", _menu_serif_font)
	root_control.add_child(top_kicker)

	var title := Label.new()
	title.text = "ECHOES OF ETERNITY"
	title.anchor_left = 0.035
	title.anchor_right = 0.77
	title.anchor_top = 0.09
	title.anchor_bottom = 0.205
	title.add_theme_font_size_override("font_size", 42)
	title.add_theme_color_override("font_color", Color(1.0, 0.95, 0.86, 0.98))
	title.add_theme_color_override("font_shadow_color", Color(0.20, 0.10, 0.14, 0.78))
	title.add_theme_constant_override("shadow_offset_x", 2)
	title.add_theme_constant_override("shadow_offset_y", 3)
	title.add_theme_font_override("font", _menu_serif_font)
	root_control.add_child(title)

	var title_rule := ColorRect.new()
	title_rule.anchor_left = 0.04
	title_rule.anchor_right = 0.33
	title_rule.anchor_top = 0.205
	title_rule.anchor_bottom = 0.209
	title_rule.color = Color(1.0, 0.89, 0.76, 0.82)
	title_rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_control.add_child(title_rule)

	var tagline := Label.new()
	tagline.text = "THE WORLD REMEMBERS"
	tagline.anchor_left = 0.04
	tagline.anchor_right = 0.48
	tagline.anchor_top = 0.225
	tagline.anchor_bottom = 0.265
	tagline.add_theme_font_size_override("font_size", 11)
	tagline.add_theme_color_override("font_color", Color(1.0, 0.82, 0.72, 0.90))
	tagline.add_theme_font_override("font", _menu_serif_font)
	root_control.add_child(tagline)

	var column := VBoxContainer.new()
	menu_column = column
	column.anchor_left = 0.04
	column.anchor_right = 0.04
	column.anchor_top = 0.465
	column.anchor_bottom = 0.91
	column.offset_right = 282.0
	column.add_theme_constant_override("separation", 6)
	column.alignment = BoxContainer.ALIGNMENT_BEGIN
	root_control.add_child(column)

	var play_button := _make_button("ИГРАТЬ")
	play_button.custom_minimum_size = Vector2(260.0, 40.0)
	play_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_menu_button(play_button, true)
	play_button.pressed.connect(_begin_resource_download)
	_wire_menu_button_animation(play_button)
	column.add_child(play_button)

	var settings_button := _make_button("НАСТРОЙКИ")
	settings_button.custom_minimum_size = Vector2(260.0, 40.0)
	settings_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_menu_button(settings_button, false)
	settings_button.pressed.connect(_open_menu_settings)
	_wire_menu_button_animation(settings_button)
	column.add_child(settings_button)

	var credits_button := _make_button("АВТОРЫ И РЕСУРСЫ")
	credits_button.custom_minimum_size = Vector2(260.0, 40.0)
	credits_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_menu_button(credits_button, false)
	credits_button.pressed.connect(_open_credits)
	_wire_menu_button_animation(credits_button)
	column.add_child(credits_button)

	var quit_button := _make_button("ВЫЙТИ")
	quit_button.custom_minimum_size = Vector2(260.0, 40.0)
	quit_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_menu_button(quit_button, false)
	quit_button.pressed.connect(_exit_game)
	_wire_menu_button_animation(quit_button)
	column.add_child(quit_button)

	var spacer := Control.new()
	spacer.custom_minimum_size.y = 8.0
	column.add_child(spacer)

	var footer := Label.new()
	footer.text = "EARLY ACCESS  •  BUILD 0.3.0"
	footer.add_theme_font_size_override("font_size", 10)
	footer.add_theme_color_override("font_color", Color(1.0, 0.86, 0.77, 0.72))
	footer.add_theme_font_override("font", _menu_serif_font)
	column.add_child(footer)

	loading_label = Label.new()
	loading_label.text = "ПОДГОТОВКА МИРА…"
	loading_label.add_theme_font_size_override("font_size", 14)
	loading_label.add_theme_color_override("font_color", Color(1.0, 0.95, 0.87, 0.98))
	loading_label.add_theme_font_override("font", _menu_serif_font)
	loading_label.visible = false
	column.add_child(loading_label)

	loading_bar = ProgressBar.new()
	loading_bar.custom_minimum_size = Vector2(268.0, 11.0)
	loading_bar.min_value = 0.0
	loading_bar.max_value = 100.0
	loading_bar.value = 0.0
	loading_bar.show_percentage = true
	loading_bar.visible = false
	var bar_background := StyleBoxFlat.new()
	bar_background.bg_color = Color(0.10, 0.07, 0.12, 0.72)
	bar_background.border_color = Color(1.0, 0.87, 0.73, 0.36)
	bar_background.set_border_width_all(1)
	bar_background.set_corner_radius_all(2)
	var bar_fill := StyleBoxFlat.new()
	bar_fill.bg_color = Color(1.0, 0.73, 0.48, 0.98)
	bar_fill.set_corner_radius_all(2)
	loading_bar.add_theme_stylebox_override("background", bar_background)
	loading_bar.add_theme_stylebox_override("fill", bar_fill)
	column.add_child(loading_bar)

	loading_stats_panel = VBoxContainer.new()
	loading_stats_panel.anchor_left = 0.04
	loading_stats_panel.anchor_right = 0.04
	loading_stats_panel.anchor_top = 0.73
	loading_stats_panel.anchor_bottom = 0.91
	loading_stats_panel.offset_right = 300.0
	loading_stats_panel.add_theme_constant_override("separation", 5)
	loading_stats_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	loading_stats_panel.visible = false
	root_control.add_child(loading_stats_panel)

	loading_details_label = Label.new()
	loading_details_label.add_theme_font_size_override("font_size", 12)
	loading_details_label.add_theme_color_override("font_color", Color(1.0, 0.92, 0.82, 0.92))
	loading_stats_panel.add_child(loading_details_label)

	loading_speed_label = Label.new()
	loading_speed_label.add_theme_font_size_override("font_size", 12)
	loading_speed_label.add_theme_color_override("font_color", Color(1.0, 0.82, 0.67, 0.98))
	loading_stats_panel.add_child(loading_speed_label)

	loading_eta_label = Label.new()
	loading_eta_label.add_theme_font_size_override("font_size", 12)
	loading_eta_label.add_theme_color_override("font_color", Color(1.0, 0.92, 0.82, 0.88))
	loading_stats_panel.add_child(loading_eta_label)

	loading_details_label.text = "ОБЪЁМ ДАННЫХ: определяется"
	loading_speed_label.text = "СКОРОСТЬ: 0,00 МБ/с"
	loading_eta_label.text = "ОСТАЛОСЬ: —"
	_reset_loading_metrics()



func _build_menu_diorama() -> void:
	menu_diorama = Node3D.new()
	menu_diorama.name = "AnimatedMenuDiorama"
	add_child(menu_diorama)

	var world_environment := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.20, 0.10, 0.25)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.72, 0.48, 0.62)
	environment.ambient_light_energy = 0.82
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	world_environment.environment = environment
	menu_diorama.add_child(world_environment)

	_menu_light = DirectionalLight3D.new()
	_menu_light.rotation_degrees = Vector3(-38, -28, 0)
	_menu_light.light_color = Color(1.0, 0.72, 0.57)
	_menu_light.light_energy = 1.28
	_menu_light.shadow_enabled = false
	menu_diorama.add_child(_menu_light)

	var fill_light := OmniLight3D.new()
	fill_light.position = Vector3(-5.0, 4.0, 5.0)
	fill_light.light_color = Color(0.53, 0.48, 1.0)
	fill_light.light_energy = 1.1
	fill_light.omni_range = 18.0
	fill_light.shadow_enabled = false
	menu_diorama.add_child(fill_light)

	var camera_3d := Camera3D.new()
	camera_3d.position = Vector3(0.0, 5.0, 20.0)
	camera_3d.fov = 49.0
	menu_diorama.add_child(camera_3d)
	camera_3d.look_at(Vector3(0.0, -0.65, 0.0), Vector3.UP)
	camera_3d.current = true

	var underside := CylinderMesh.new()
	underside.top_radius = 1.8
	underside.bottom_radius = 3.15
	underside.height = 2.7
	underside.radial_segments = 10
	_add_menu_mesh(menu_diorama, underside, Vector3(0, -3.55, 0), _material(Color(0.27, 0.19, 0.28)), Vector3.ONE, Vector3.ZERO, "FloatingIslandRock")

	var stone_shelf := CylinderMesh.new()
	stone_shelf.top_radius = 6.35
	stone_shelf.bottom_radius = 6.0
	stone_shelf.height = 0.78
	stone_shelf.radial_segments = 14
	_add_menu_mesh(menu_diorama, stone_shelf, Vector3(0, -2.02, 0), _material(Color(0.49, 0.34, 0.39)), Vector3.ONE, Vector3.ZERO, "IslandStoneShelf")

	var top_grass := CylinderMesh.new()
	top_grass.top_radius = 6.28
	top_grass.bottom_radius = 6.24
	top_grass.height = 0.18
	top_grass.radial_segments = 18
	_add_menu_mesh(menu_diorama, top_grass, Vector3(0, -1.55, 0), _material(Color(0.35, 0.34, 0.25)), Vector3.ONE, Vector3.ZERO, "IslandMossTop")

	# Ruined monoliths frame a suspended, glowing ancient gateway.
	var tower_positions: Array[Vector3] = [Vector3(-3.55, 0.15, -0.15), Vector3(3.55, 0.55, -0.45), Vector3(-5.15, -0.45, 0.55), Vector3(5.1, -0.15, 0.6)]
	var tower_heights: Array[float] = [3.7, 4.2, 2.45, 2.8]
	for i in range(tower_positions.size()):
		var tower_mesh := CylinderMesh.new()
		tower_mesh.top_radius = 0.43 if i < 2 else 0.34
		tower_mesh.bottom_radius = 0.72 if i < 2 else 0.55
		tower_mesh.height = tower_heights[i]
		tower_mesh.radial_segments = 6
		_add_menu_mesh(menu_diorama, tower_mesh, tower_positions[i], _material(Color(0.62, 0.43, 0.48) if i % 2 == 0 else Color(0.54, 0.39, 0.48)), Vector3.ONE, Vector3(0, 0, float(i) * 7.0), "AncientMonolith")

		var cap := BoxMesh.new()
		cap.size = Vector3(1.12, 0.25, 1.1)
		_add_menu_mesh(menu_diorama, cap, tower_positions[i] + Vector3(0, tower_heights[i] * 0.5, 0), _material(Color(0.76, 0.55, 0.52)), Vector3.ONE, Vector3(0, 0, 0), "BrokenStoneCap")

	var arch_pillar := CylinderMesh.new()
	arch_pillar.top_radius = 0.30
	arch_pillar.bottom_radius = 0.43
	arch_pillar.height = 2.45
	arch_pillar.radial_segments = 7
	for side in [-1.0, 1.0]:
		_add_menu_mesh(menu_diorama, arch_pillar, Vector3(side * 1.05, -0.23, -0.7), _material(Color(0.70, 0.49, 0.52)), Vector3.ONE, Vector3.ZERO, "GatewayPillar")
	var arch_top := BoxMesh.new()
	arch_top.size = Vector3(2.55, 0.42, 0.58)
	_add_menu_mesh(menu_diorama, arch_top, Vector3(0, 1.0, -0.7), _material(Color(0.72, 0.48, 0.51)), Vector3.ONE, Vector3(0, 0, -3.0), "GatewayLintel")

	var gateway_ring := TorusMesh.new()
	gateway_ring.inner_radius = 0.88
	gateway_ring.outer_radius = 0.98
	var ring_material := _material(Color(0.50, 0.84, 1.0), true)
	ring_material.emission_energy_multiplier = 1.7
	_add_menu_mesh(menu_diorama, gateway_ring, Vector3(0, 0.55, -1.02), ring_material, Vector3(1.0, 1.25, 1.0), Vector3(90, 0, 0), "FloatingGatewayRing")

	# Angular fragments drift gently around the island to give the menu depth.
	for i in range(9):
		var fragment_mesh := SphereMesh.new()
		fragment_mesh.radial_segments = 6
		fragment_mesh.rings = 4
		fragment_mesh.radius = 0.75
		fragment_mesh.height = 1.25
		var angle := TAU * float(i) / 9.0
		var fragment_pos := Vector3(cos(angle) * (5.8 + float(i % 3) * 0.8), rng_safe_lerp(0.0, 3.4, float(i % 4) / 3.0), sin(angle) * 2.8 - 0.8)
		var fragment := _add_menu_mesh(menu_diorama, fragment_mesh, fragment_pos, _material(Color(0.55, 0.39, 0.50)), Vector3(0.55, 1.1, 0.62), Vector3(0, float(i) * 19.0, float(i) * 8.0), "FloatingStoneFragment")
		_menu_float_nodes.append(fragment)
		_menu_float_origins.append(fragment.position)
		_menu_spin_speeds.append(0.06 if i % 2 == 0 else -0.05)

	var sparkle_material := _material(Color(0.55, 0.84, 1.0), true)
	sparkle_material.emission_energy_multiplier = 2.0
	for i in range(18):
		var sparkle_mesh := SphereMesh.new()
		sparkle_mesh.radial_segments = 5
		sparkle_mesh.rings = 3
		sparkle_mesh.radius = 0.045 if i % 3 else 0.075
		var angle := TAU * float(i) / 18.0
		var sparkle_pos := Vector3(cos(angle) * rng_safe_lerp(2.2, 7.2, float((i * 7) % 18) / 18.0), rng_safe_lerp(-0.25, 3.6, float((i * 5) % 18) / 18.0), -1.7 + sin(angle) * 2.4)
		var sparkle := _add_menu_mesh(menu_diorama, sparkle_mesh, sparkle_pos, sparkle_material, Vector3.ONE, Vector3.ZERO, "MagicSparkle")
		_menu_float_nodes.append(sparkle)
		_menu_float_origins.append(sparkle.position)
		_menu_spin_speeds.append(0.12 if i % 2 == 0 else -0.1)

func _build_castle_menu_diorama() -> void:
	castle_menu_diorama = Node3D.new()
	castle_menu_diorama.name = "SunsetCastleMenuBackdrop"
	castle_menu_diorama.visible = false
	add_child(castle_menu_diorama)
	var world_env := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.34,0.13,0.24)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(1.0,0.47,0.31)
	env.ambient_light_energy = 0.9
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	world_env.environment = env
	castle_menu_diorama.add_child(world_env)
	var sun_light := DirectionalLight3D.new()
	sun_light.rotation_degrees = Vector3(-28,-35,0)
	sun_light.light_color = Color(1.0,0.47,0.25)
	sun_light.light_energy = 1.8
	sun_light.shadow_enabled = false
	castle_menu_diorama.add_child(sun_light)
	var castle_camera := Camera3D.new()
	castle_camera.position = Vector3(0,5.2,20)
	castle_camera.fov = 48.0
	castle_menu_diorama.add_child(castle_camera)
	castle_camera.look_at(Vector3(0,3.2,0),Vector3.UP)
	var cliff := BoxMesh.new()
	cliff.size = Vector3(42,1.4,34)
	_add_menu_mesh(castle_menu_diorama,cliff,Vector3(0,-1.7,-2),_material(Color(0.18,0.20,0.19)),Vector3.ONE,Vector3.ZERO,"CastleCliff")
	for i in range(5):
		var tower := BoxMesh.new()
		tower.size = Vector3(2.0+float(i%2)*0.45,5.0+float(i%3)*1.1,2.1)
		var x := float(i-2)*3.1
		_add_menu_mesh(castle_menu_diorama,tower,Vector3(x,1.3,-1.0),_material(Color(0.18,0.14,0.20)),Vector3.ONE,Vector3.ZERO,"CastleTower")
		var roof := PrismMesh.new()
		roof.size = Vector3(2.7,2.2,2.7)
		_add_menu_mesh(castle_menu_diorama,roof,Vector3(x,4.7+float(i%3)*0.55,-1.0),_material(Color(0.12,0.10,0.18)),Vector3.ONE,Vector3(0,45,0),"CastleRoof")
	var wall := BoxMesh.new()
	wall.size = Vector3(16,3.4,1.5)
	_add_menu_mesh(castle_menu_diorama,wall,Vector3(0,-0.2,0.2),_material(Color(0.22,0.16,0.22)),Vector3.ONE,Vector3.ZERO,"CastleWall")
	for i in range(11):
		var battlement := BoxMesh.new()
		battlement.size = Vector3(0.8,0.9,1.0)
		_add_menu_mesh(castle_menu_diorama,battlement,Vector3(-7.3+float(i)*1.46,1.8,0.2),_material(Color(0.25,0.18,0.23)),Vector3.ONE,Vector3.ZERO,"CastleBattlement")
	var gate_pillar := CylinderMesh.new()
	gate_pillar.top_radius = 0.42
	gate_pillar.bottom_radius = 0.52
	gate_pillar.height = 3.0
	gate_pillar.radial_segments = 8
	for side in [-1.0,1.0]:
		_add_menu_mesh(castle_menu_diorama,gate_pillar,Vector3(side*2.3,-0.2,1.2),_material(Color(0.37,0.22,0.24)),Vector3.ONE,Vector3.ZERO,"SunsetGatePillar")
	var arch := BoxMesh.new()
	arch.size = Vector3(5.2,0.5,1.2)
	_add_menu_mesh(castle_menu_diorama,arch,Vector3(0,1.5,1.2),_material(Color(0.43,0.25,0.24)),Vector3.ONE,Vector3.ZERO,"SunsetGateLintel")
	var sun_disc := SphereMesh.new()
	sun_disc.radius = 2.6
	sun_disc.height = 0.25
	var sun_mat := _material(Color(1.0,0.65,0.25),true)
	sun_mat.emission_energy_multiplier = 2.2
	_add_menu_mesh(castle_menu_diorama,sun_disc,Vector3(7.5,3.2,-7),sun_mat,Vector3.ONE,Vector3(90,0,0),"SunsetDisc")
	for i in range(13):
		var island := SphereMesh.new()
		island.radius = 0.5+float(i%3)*0.22
		island.height = 1.0
		_add_menu_mesh(castle_menu_diorama,island,Vector3(-9.0+float(i)*1.5,4.0+sin(float(i))*1.3,-8.0),_material(Color(0.23,0.18,0.25)),Vector3(1.0,1.3,0.8),Vector3(0,float(i)*13,12),"FloatingSkyIsland")

func rng_safe_lerp(from_value: float, to_value: float, weight: float) -> float:
	return lerpf(from_value, to_value, clampf(weight, 0.0, 1.0))

func _add_menu_mesh(parent: Node3D, mesh: Mesh, position_value: Vector3, material: Material, scale_value: Vector3 = Vector3.ONE, rotation_value: Vector3 = Vector3.ZERO, node_name: String = "MenuMesh") -> MeshInstance3D:
	var mesh_node := MeshInstance3D.new()
	mesh_node.name = node_name
	mesh_node.mesh = mesh
	mesh_node.position = position_value
	mesh_node.scale = scale_value
	mesh_node.rotation_degrees = rotation_value
	mesh_node.material_override = material
	mesh_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mesh_node)
	return mesh_node

func _style_menu_button(button: Button, primary: bool) -> void:
	button.focus_mode = Control.FOCUS_NONE
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_font_override("font", _menu_serif_font)
	button.add_theme_font_size_override("font_size", 17)
	button.add_theme_color_override("font_color", Color(1.0, 0.93, 0.84, 0.84) if not primary else Color(1.0, 0.98, 0.90, 0.98))
	button.add_theme_color_override("font_hover_color", Color(1.0, 0.79, 0.57, 1.0))
	button.add_theme_color_override("font_pressed_color", Color(1.0, 0.98, 0.92, 1.0))
	button.add_theme_color_override("font_focus_color", Color(1.0, 0.82, 0.64, 1.0))

	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.07, 0.045, 0.10, 0.0)
	normal.border_color = Color(1.0, 0.91, 0.82, 0.54)
	normal.set_border_width_all(0)
	normal.border_width_bottom = 1
	normal.set_corner_radius_all(0)
	normal.content_margin_left = 0.0
	normal.content_margin_right = 0.0
	normal.content_margin_top = 4.0
	normal.content_margin_bottom = 7.0

	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.11, 0.065, 0.12, 0.26)
	hover.border_color = Color(1.0, 0.81, 0.65, 0.98)
	var pressed := hover.duplicate() as StyleBoxFlat
	pressed.bg_color = Color(0.15, 0.075, 0.12, 0.40)
	pressed.border_color = Color(1.0, 0.92, 0.82, 1.0)

	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", pressed)
	button.add_theme_stylebox_override("focus", hover)



func _wire_menu_button_animation(button: Button) -> void:
	button.pivot_offset = button.size * 0.5
	button.resized.connect(func() -> void: button.pivot_offset = button.size * 0.5)
	button.mouse_entered.connect(_on_menu_button_hovered.bind(button))
	button.mouse_exited.connect(_on_menu_button_exited.bind(button))
	button.button_down.connect(_on_menu_button_pressed.bind(button))
	button.button_up.connect(_on_menu_button_released.bind(button))

func _animate_menu_button(button: Button, target_scale: float, duration: float) -> void:
	var key := button.get_instance_id()
	var previous := _menu_button_tweens.get(key) as Tween
	if previous != null and previous.is_running():
		previous.kill()
	var tween := create_tween()
	tween.set_trans(Tween.TRANS_BACK)
	tween.set_ease(Tween.EASE_OUT)
	_menu_button_tweens[key] = tween
	tween.tween_property(button, "scale", Vector2.ONE * target_scale, duration)

func _on_menu_button_hovered(button: Button) -> void:
	_play_ui_sound("hover")
	_animate_menu_button(button, 1.035, 0.13)

func _on_menu_button_exited(button: Button) -> void:
	_animate_menu_button(button, 1.0, 0.16)

func _on_menu_button_pressed(button: Button) -> void:
	_play_ui_sound("click")
	_animate_menu_button(button, 0.975, 0.07)

func _on_menu_button_released(button: Button) -> void:
	_animate_menu_button(button, 1.025, 0.13)

func _play_ui_sound(kind: String = "click") -> void:
	var sample_rate := 22050
	var duration := 0.075
	var start_frequency := 360.0
	var end_frequency := 235.0
	var volume := 0.12
	var second_frequency := 0.0
	var noise_amount := 0.0

	match kind:
		"hover":
			duration = 0.060
			start_frequency = 690.0
			end_frequency = 940.0
			second_frequency = 1380.0
			volume = 0.065
		"confirm":
			duration = 0.190
			start_frequency = 523.25
			end_frequency = 784.0
			second_frequency = 1046.5
			volume = 0.115
		"back":
			duration = 0.145
			start_frequency = 620.0
			end_frequency = 275.0
			second_frequency = 415.0
			volume = 0.105
		"click":
			duration = 0.085
			start_frequency = 420.0
			end_frequency = 205.0
			second_frequency = 315.0
			volume = 0.12
			noise_amount = 0.10
		"error":
			duration = 0.180
			start_frequency = 270.0
			end_frequency = 155.0
			second_frequency = 190.0
			volume = 0.10

	var sample_count := int(float(sample_rate) * duration)
	var audio_data := PackedByteArray()
	audio_data.resize(sample_count * 2)
	var phase := 0.0
	var second_phase := 0.0
	for i in range(sample_count):
		var t := float(i) / float(sample_count)
		var frequency := lerpf(start_frequency, end_frequency, t)
		phase += TAU * frequency / float(sample_rate)
		var envelope := pow(maxf(0.0, 1.0 - t), 2.15)
		var wave := sin(phase) * 0.72
		wave += sin(phase * 2.01) * 0.12
		if second_frequency > 0.0:
			var second := lerpf(second_frequency, second_frequency * 0.92, t)
			second_phase += TAU * second / float(sample_rate)
			wave += sin(second_phase) * (0.22 if kind == "confirm" else 0.13)
		if noise_amount > 0.0 and i < sample_count / 5:
			var tick := sin(float(i) * 91.73) * sin(float(i) * 17.31)
			wave += tick * noise_amount * (1.0 - t * 5.0)
		wave *= envelope * volume
		audio_data.encode_s16(i * 2, int(clampf(wave, -1.0, 1.0) * 32767.0))

	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = sample_rate
	stream.stereo = false
	stream.data = audio_data

	var sound_player := AudioStreamPlayer.new()
	sound_player.stream = stream
	sound_player.volume_db = -5.0
	add_child(sound_player)
	sound_player.finished.connect(sound_player.queue_free)
	sound_player.play()



func _open_menu_settings() -> void:
	_play_ui_sound("back")
	var dialog := AcceptDialog.new()
	dialog.title = "НАСТРОЙКИ"
	var content := VBoxContainer.new()
	content.custom_minimum_size = Vector2(430, 0)
	content.add_theme_constant_override("separation", 12)
	var graphics := Label.new()
	graphics.text = "ГРАФИКА · %s · динамическое разрешение" % _quality_profile_name.to_upper()
	content.add_child(graphics)
	var trees := CheckButton.new()
	trees.text = "Покачивание деревьев"
	trees.button_pressed = _sway_trees_enabled
	trees.toggled.connect(func(value: bool): _sway_trees_enabled = value; _save_user_settings())
	content.add_child(trees)
	var foliage := CheckButton.new()
	foliage.text = "Покачивание листьев и кустов"
	foliage.button_pressed = _sway_foliage_enabled
	foliage.toggled.connect(func(value: bool): _sway_foliage_enabled = value; _save_user_settings())
	content.add_child(foliage)
	var grass := CheckButton.new()
	grass.text = "Покачивание травы"
	grass.button_pressed = _sway_grass_enabled
	grass.toggled.connect(func(value: bool): _sway_grass_enabled = value; _save_user_settings())
	content.add_child(grass)
	var smooth := CheckButton.new()
	smooth.text = "Плавная интерполяция движения"
	smooth.button_pressed = _motion_smoothing_enabled
	smooth.toggled.connect(_on_motion_smoothing_toggled)
	content.add_child(smooth)
	var sensitivity_label := Label.new()
	sensitivity_label.text = "Чувствительность камеры"
	content.add_child(sensitivity_label)
	var sensitivity := HSlider.new()
	sensitivity.min_value = 0.0015
	sensitivity.max_value = 0.009
	sensitivity.step = 0.0005
	sensitivity.value = _camera_sensitivity
	sensitivity.value_changed.connect(func(value: float): _camera_sensitivity = value; _save_user_settings())
	content.add_child(sensitivity)
	var audio_label := Label.new()
	audio_label.text = "Громкость"
	content.add_child(audio_label)
	var volume := HSlider.new()
	volume.min_value = 0.0
	volume.max_value = 1.0
	volume.step = 0.05
	volume.value = _master_volume
	volume.value_changed.connect(func(value: float): _master_volume = value; AudioServer.set_bus_volume_db(0, linear_to_db(maxf(value, 0.001))); _save_user_settings())
	content.add_child(volume)
	dialog.add_child(content)
	add_child(dialog)
	dialog.confirmed.connect(dialog.queue_free)
	dialog.canceled.connect(dialog.queue_free)
	dialog.popup_centered(Vector2i(500, 520))

func _open_credits() -> void:
	_play_ui_sound("back")
	var dialog := AcceptDialog.new()
	dialog.title = "АВТОРЫ И РЕСУРСЫ"
	dialog.dialog_text = "ECHOES OF ETERNITY\nОригинальная разработка и игровые системы.\n\nQuaternius — Stylized Nature MegaKit (CC0 1.0).\nPoly Haven — модели окружения (CC0 1.0).\n\nЗвуки интерфейса создаются процедурно."
	add_child(dialog)
	dialog.confirmed.connect(dialog.queue_free)
	dialog.canceled.connect(dialog.queue_free)
	dialog.popup_centered(Vector2i(460, 270))

func _exit_game() -> void:
	_play_ui_sound("back")
	get_tree().quit()

func _set_menu_loading(active: bool) -> void:
	if not is_instance_valid(menu_column):
		return
	for child in menu_column.get_children():
		if child == loading_label or child == loading_bar:
			child.visible = active
		else:
			child.visible = not active
	if is_instance_valid(loading_stats_panel):
		loading_stats_panel.visible = active
	if active:
		loading_label.text = "ПРОВЕРКА ОБНОВЛЕНИЙ…"
		loading_bar.value = 0.0
		_reset_loading_metrics()
		if is_instance_valid(loading_details_label):
			loading_details_label.text = "ПОДКЛЮЧЕНИЕ К СЕРВЕРУ РЕСУРСОВ"
		if is_instance_valid(loading_speed_label):
			loading_speed_label.text = "СКОРОСТЬ: 0,00 МБ/с"
		if is_instance_valid(loading_eta_label):
			loading_eta_label.text = "ОСТАЛОСЬ: —"

func _reset_loading_metrics() -> void:
	_loading_last_sample_bytes = 0
	_loading_last_sample_time = float(Time.get_ticks_msec()) / 1000.0
	_loading_last_progress_bytes = 0
	_loading_last_progress_time = _loading_last_sample_time
	_loading_smoothed_speed = 0.0

func _format_data_size(byte_count: int) -> String:
	var megabytes := float(maxi(byte_count, 0)) / 1048576.0
	if megabytes >= 1.0:
		return "%.2f МБ" % megabytes
	var kilobytes := float(maxi(byte_count, 0)) / 1024.0
	return "%.0f КБ" % kilobytes

func _format_eta(seconds_value: float) -> String:
	var seconds := maxi(0, int(ceil(seconds_value)))
	var minutes := int(seconds / 60)
	var remainder := seconds % 60
	if minutes > 99:
		return "> 99 мин."
	return "%02d:%02d" % [minutes, remainder]

func _get_downloaded_content_bytes() -> int:
	if _parallel_download_active:
		var bytes_total := 0
		for chunk in _parallel_download_chunks:
			if bool(chunk.get("completed", false)):
				bytes_total += int(chunk.get("expected_bytes", 0))
			else:
				var request := _safe_http_request(chunk.get("request"))
				if is_instance_valid(request):
					bytes_total += maxi(request.get_downloaded_bytes(), 0)
		return mini(bytes_total, _parallel_download_total_bytes)
	if _parallel_download_merge_active:
		return _parallel_download_total_bytes
	if is_instance_valid(download_request):
		return maxi(download_request.get_downloaded_bytes(), 0)
	return 0

func _update_loading_progress() -> void:
	if not _loading_tracks_file_download or not is_instance_valid(loading_bar):
		return

	if _parallel_download_merge_active:
		var merge_percent := 100.0
		if _parallel_download_total_bytes > 0:
			merge_percent = clampf(float(_parallel_merge_bytes) / float(_parallel_download_total_bytes) * 100.0, 0.0, 100.0)
		loading_bar.value = merge_percent
		loading_label.text = "СБОРКА ФАЙЛА И ПРОВЕРКА ЧАСТЕЙ…"
		loading_details_label.text = "ОБЪЕДИНЕНИЕ: %s / %s" % [
			_format_data_size(_parallel_merge_bytes),
			_format_data_size(_parallel_download_total_bytes)
		]
		loading_speed_label.text = "СКОРОСТЬ СКАЧИВАНИЯ: ГОТОВО"
		loading_eta_label.text = "ПРОВЕРКА ЦЕЛОСТНОСТИ ПАКЕТА…"
		return

	var downloaded := _get_downloaded_content_bytes()
	var total := _parallel_download_total_bytes if _parallel_download_active else _pending_content_size_bytes
	if total <= 0 and is_instance_valid(download_request):
		total = download_request.get_body_size()

	var now := float(Time.get_ticks_msec()) / 1000.0
	if not _parallel_download_merge_active:
		if downloaded != _loading_last_progress_bytes:
			_loading_last_progress_bytes = downloaded
			_loading_last_progress_time = now
		elif now - _loading_last_progress_time >= DOWNLOAD_STALL_TIMEOUT:
			if _parallel_download_active:
				_fallback_to_single_download("нет входящих данных в течение 45 секунд")
			elif is_instance_valid(download_request):
				_retry_single_content_download("сервер не передавал данные в течение 45 секунд")
			return

	var elapsed := now - _loading_last_sample_time
	if elapsed >= 0.25:
		if downloaded < _loading_last_sample_bytes:
			# A retried part restarted from zero. Do not count the old bytes twice.
			_loading_smoothed_speed = 0.0
			_loading_last_sample_bytes = downloaded
		else:
			var gained_bytes := downloaded - _loading_last_sample_bytes
			var instant_speed := float(gained_bytes) / maxf(elapsed, 0.001)
			if _loading_smoothed_speed <= 0.0:
				_loading_smoothed_speed = instant_speed
			else:
				_loading_smoothed_speed = lerpf(_loading_smoothed_speed, instant_speed, 0.34)
			_loading_last_sample_bytes = downloaded
		_loading_last_sample_time = now

	var speed_megabytes := _loading_smoothed_speed / 1048576.0
	if total > 0:
		var percent := clampf(float(downloaded) / float(total) * 100.0, 0.0, 99.5)
		loading_bar.value = percent
		var remaining_bytes := maxi(total - downloaded, 0)
		loading_details_label.text = "ЗАГРУЖЕНО  %s / %s   ·   ОСТАЛОСЬ %s" % [
			_format_data_size(downloaded),
			_format_data_size(total),
			_format_data_size(remaining_bytes)
		]
		if _loading_smoothed_speed > 1024.0:
			loading_eta_label.text = "ПРИМЕРНО ДО ГОТОВНОСТИ: %s" % _format_eta(float(remaining_bytes) / _loading_smoothed_speed)
		else:
			loading_eta_label.text = "ПРИМЕРНО ДО ГОТОВНОСТИ: рассчитываем…"
	else:
		loading_bar.value = 0.0
		loading_details_label.text = "ПОЛУЧЕНО  %s   ·   ОБЩИЙ ОБЪЁМ ПОКА НЕИЗВЕСТЕН" % _format_data_size(downloaded)
		loading_eta_label.text = "ОСТАЛОСЬ: появится после ответа сервера"

	loading_speed_label.text = "СКОРОСТЬ ЗАГРУЗКИ: %.2f МБ/с" % speed_megabytes

func _recover_previous_content_backup() -> void:
	if not FileAccess.file_exists(CONTENT_BACKUP_PATH):
		return
	var backup_absolute := ProjectSettings.globalize_path(CONTENT_BACKUP_PATH)
	var destination_absolute := ProjectSettings.globalize_path(CONTENT_PATH)
	if not FileAccess.file_exists(CONTENT_PATH):
		var restore_error := DirAccess.rename_absolute(backup_absolute, destination_absolute)
		if restore_error != OK:
			push_warning("Could not restore the previous content pack: %s" % error_string(restore_error))
	else:
		# The new destination was hash-verified before the atomic rename.
		DirAccess.remove_absolute(backup_absolute)

func _begin_resource_download() -> void:
	if loading_active:
		return
	_recover_previous_content_backup()
	loading_active = true
	_loading_tracks_file_download = false
	_single_download_attempts = 0
	_pending_content_size_bytes = 0
	_pending_content_sha256 = ""
	_clear_parallel_downloads(true)
	_set_menu_loading(true)
	loading_label.text = "ПРОВЕРКА ОБНОВЛЕНИЙ…"
	loading_details_label.text = "ПОДКЛЮЧЕНИЕ К СЕРВЕРУ РЕСУРСОВ"
	loading_speed_label.text = "СКОРОСТЬ ЗАГРУЗКИ: 0,00 МБ/с"
	loading_eta_label.text = "ОСТАЛОСЬ: —"
	loading_bar.value = 0.0
	var folder := ProjectSettings.globalize_path("user://downloads")
	var make_dir_error := DirAccess.make_dir_recursive_absolute(folder)
	if make_dir_error != OK and make_dir_error != ERR_ALREADY_EXISTS:
		_download_failed("Не удалось подготовить память телефона.")
		return
	if is_instance_valid(download_request):
		download_request.queue_free()
	download_request = HTTPRequest.new()
	download_request.timeout = 45.0
	download_request.use_threads = true
	download_request.download_chunk_size = 64 * 1024
	add_child(download_request)
	download_request.request_completed.connect(_on_manifest_downloaded)
	var manifest_url := CONTENT_MANIFEST_URL + "?v=" + str(Time.get_unix_time_from_system())
	var err := download_request.request(manifest_url)
	if err != OK:
		_download_failed("Не удалось проверить обновления. Проверь интернет.")

func _on_manifest_downloaded(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS or response_code != 200:
		_try_cached_content_or_fail("Не удалось проверить обновления (HTTP %d)." % response_code)
		return
	var parsed: Variant = JSON.parse_string(body.get_string_from_utf8())
	if not parsed is Dictionary:
		_try_cached_content_or_fail("Сервер обновлений вернул неверный манифест.")
		return
	var remote_version := str(parsed.get("version", "")).strip_edges()
	var remote_url := str(parsed.get("url", "")).strip_edges()
	if remote_version.is_empty() or not remote_url.begins_with("https://"):
		_try_cached_content_or_fail("Манифест обновлений неполный.")
		return
	_pending_content_version = remote_version
	_pending_content_url = remote_url
	_pending_content_size_bytes = int(parsed.get("size_bytes", 0))
	_pending_content_sha256 = str(parsed.get("sha256", "")).strip_edges().to_lower()
	if FileAccess.file_exists(CONTENT_PATH):
		var cached_file := FileAccess.open(CONTENT_PATH, FileAccess.READ)
		var cached_size := cached_file.get_length() if cached_file != null else -1
		if cached_file != null:
			cached_file.close()
		var cache_matches_manifest := cached_size >= 0
		if _pending_content_size_bytes > 0:
			cache_matches_manifest = cache_matches_manifest and cached_size == _pending_content_size_bytes
		if cache_matches_manifest and not _pending_content_sha256.is_empty():
			var cached_sha256 := FileAccess.get_sha256(ProjectSettings.globalize_path(CONTENT_PATH)).to_lower()
			cache_matches_manifest = cached_sha256 == _pending_content_sha256
		if cache_matches_manifest and ProjectSettings.load_resource_pack(CONTENT_PATH, true):
			var version_file := FileAccess.open(CONTENT_VERSION_PATH, FileAccess.WRITE)
			if version_file != null:
				version_file.store_string(remote_version)
				version_file.close()
			loading_bar.value = 100.0
			loading_label.text = "РЕСУРСЫ УЖЕ ОБНОВЛЕНЫ"
			loading_details_label.text = "ПАКЕТ ПРОВЕРЕН И СОХРАНЁН НА УСТРОЙСТВЕ"
			loading_speed_label.text = "СКОРОСТЬ: —"
			loading_eta_label.text = "ОСТАЛОСЬ: 00:00"
			_start_world()
			return
		push_warning("Cached resource pack did not match the manifest; downloading a verified copy.")
	_start_content_download()

func _start_content_download() -> void:
	if is_instance_valid(download_request):
		download_request.queue_free()
	download_request = null
	if _pending_content_size_bytes >= DOWNLOAD_RANGE_MIN_SIZE:
		_start_parallel_content_download()
	else:
		_start_single_content_download()

func _start_parallel_content_download() -> void:
	if _pending_content_size_bytes < DOWNLOAD_RANGE_MIN_SIZE or _pending_content_url.is_empty():
		_start_single_content_download()
		return

	var folder := ProjectSettings.globalize_path("user://downloads")
	var make_dir_error := DirAccess.make_dir_recursive_absolute(folder)
	if make_dir_error != OK and make_dir_error != ERR_ALREADY_EXISTS:
		_start_single_content_download()
		return

	if FileAccess.file_exists(CONTENT_TEMP_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(CONTENT_TEMP_PATH))

	_clear_parallel_downloads(true)
	_parallel_download_total_bytes = _pending_content_size_bytes
	_parallel_download_active = true
	_parallel_download_merge_active = false
	_parallel_download_completed_chunks = 0
	_parallel_merge_bytes = 0

	var version_tag := _pending_content_sha256.substr(0, 16) if _pending_content_sha256.length() >= 16 else _pending_content_version.substr(0, 16)
	var chunk_count := mini(
		PARALLEL_DOWNLOAD_STREAMS,
		maxi(2, int(ceil(float(_pending_content_size_bytes) / float(8 * 1024 * 1024))))
	)
	_parallel_download_chunks.clear()

	for index in range(chunk_count):
		var start_byte := int(floor(float(_pending_content_size_bytes) * float(index) / float(chunk_count)))
		var end_byte := int(floor(float(_pending_content_size_bytes) * float(index + 1) / float(chunk_count))) - 1
		var expected_bytes := end_byte - start_byte + 1
		var part_path := "user://downloads/ECHOES_CONTENT_%s_%d.part" % [version_tag, index]
		var chunk := {
			"start": start_byte,
			"end": end_byte,
			"expected_bytes": expected_bytes,
			"path": part_path,
			"request": null,
			"attempt": 0,
			"completed": false
		}

		# Keep a fully downloaded range if the game was closed before the other ranges finished.
		if FileAccess.file_exists(part_path):
			var cached_part := FileAccess.open(part_path, FileAccess.READ)
			if cached_part != null:
				if cached_part.get_length() == expected_bytes:
					chunk["completed"] = true
					_parallel_download_completed_chunks += 1
				cached_part.close()
			if not bool(chunk["completed"]):
				DirAccess.remove_absolute(ProjectSettings.globalize_path(part_path))

		_parallel_download_chunks.append(chunk)

	loading_label.text = "ЗАГРУЗКА ИГРОВЫХ РЕСУРСОВ"
	loading_details_label.text = "ПОДГОТОВКА ЗАГРУЗКИ…"
	loading_speed_label.text = "СКОРОСТЬ ЗАГРУЗКИ: 0,00 МБ/с"
	loading_eta_label.text = "ОСТАЛОСЬ: рассчитываем…"
	loading_bar.value = 0.0
	_loading_tracks_file_download = true
	_reset_loading_metrics()

	for index in range(_parallel_download_chunks.size()):
		if not bool(_parallel_download_chunks[index].get("completed", false)):
			_start_parallel_download_chunk(index, 0)
		if not _parallel_download_active:
			return

	if _parallel_download_completed_chunks >= _parallel_download_chunks.size():
		_merge_parallel_download_chunks()

func _start_parallel_download_chunk(index: int, attempt: int) -> void:
	if not _parallel_download_active or index < 0 or index >= _parallel_download_chunks.size():
		return

	var chunk: Dictionary = _parallel_download_chunks[index]
	var part_path := str(chunk.get("path", ""))
	if FileAccess.file_exists(part_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(part_path))

	var request := HTTPRequest.new()
	request.timeout = DOWNLOAD_CHUNK_TIMEOUT
	request.use_threads = true
	request.download_chunk_size = DOWNLOAD_BUFFER_SIZE
	request.max_redirects = 8
	request.download_file = ProjectSettings.globalize_path(part_path)
	add_child(request)

	chunk["request"] = request
	chunk["attempt"] = attempt
	_parallel_download_chunks[index] = chunk
	request.request_completed.connect(_on_parallel_chunk_completed.bind(index, attempt))

	var start_byte := int(chunk.get("start", 0))
	var end_byte := int(chunk.get("end", 0))
	var headers := PackedStringArray([
		"Range: bytes=%d-%d" % [start_byte, end_byte],
		"Accept-Encoding: identity"
	])
	var err := request.request(_pending_content_url, headers)
	if err != OK:
		request.queue_free()
		chunk["request"] = null
		_parallel_download_chunks[index] = chunk
		_retry_parallel_download_chunk(index, attempt, "не удалось запустить HTTP-запрос")

func _get_response_header_value(headers: PackedStringArray, target_name: String) -> String:
	for header_line in headers:
		var separator := header_line.find(":")
		if separator < 0:
			continue
		var name := header_line.substr(0, separator).strip_edges().to_lower()
		if name == target_name.to_lower():
			return header_line.substr(separator + 1).strip_edges()
	return ""

func _on_parallel_chunk_completed(
	result: int,
	response_code: int,
	headers: PackedStringArray,
	_body: PackedByteArray,
	index: int,
	attempt: int
) -> void:
	if not _parallel_download_active or index < 0 or index >= _parallel_download_chunks.size():
		return

	var chunk: Dictionary = _parallel_download_chunks[index]
	if int(chunk.get("attempt", -1)) != attempt or bool(chunk.get("completed", false)):
		return

	var start_byte := int(chunk.get("start", 0))
	var end_byte := int(chunk.get("end", 0))
	var expected_bytes := int(chunk.get("expected_bytes", 0))
	var part_path := str(chunk.get("path", ""))
	var expected_range := "bytes %d-%d/%d" % [start_byte, end_byte, _parallel_download_total_bytes]
	var received_range := _get_response_header_value(headers, "Content-Range").to_lower()

	if result == HTTPRequest.RESULT_SUCCESS and response_code == 206:
		if received_range != expected_range.to_lower():
			_fallback_to_single_download("сервер вернул другой диапазон байтов")
			return
		var part_file := FileAccess.open(part_path, FileAccess.READ)
		var actual_part_size := part_file.get_length() if part_file != null else -1
		if part_file != null:
			part_file.close()
		if actual_part_size != expected_bytes:
			_retry_parallel_download_chunk(index, attempt, "размер полученной части не совпал")
			return
	else:
		if response_code == 200 or response_code == 416:
			_fallback_to_single_download("сервер не подтвердил частичную загрузку")
			return
		_retry_parallel_download_chunk(index, attempt, "ошибка сети или ответа сервера")
		return

	var request := _safe_http_request(chunk.get("request"))
	if is_instance_valid(request):
		request.queue_free()
	chunk["request"] = null
	chunk["completed"] = true
	_parallel_download_chunks[index] = chunk
	_parallel_download_completed_chunks += 1
	if _parallel_download_completed_chunks >= _parallel_download_chunks.size():
		_merge_parallel_download_chunks()

func _retry_parallel_download_chunk(index: int, attempt: int, reason: String) -> void:
	if not _parallel_download_active or index < 0 or index >= _parallel_download_chunks.size():
		return
	var chunk: Dictionary = _parallel_download_chunks[index]
	var request := _safe_http_request(chunk.get("request"))
	if is_instance_valid(request):
		request.cancel_request()
		request.queue_free()
	chunk["request"] = null
	_parallel_download_chunks[index] = chunk
	var part_path := str(chunk.get("path", ""))
	if FileAccess.file_exists(part_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(part_path))

	if attempt < DOWNLOAD_CHUNK_RETRIES:
		var retry_number := attempt + 1
		loading_details_label.text = "ВОССТАНАВЛИВАЕМ СОЕДИНЕНИЕ…"
		await get_tree().create_timer(DOWNLOAD_RETRY_DELAY * float(retry_number)).timeout
		if _parallel_download_active and index < _parallel_download_chunks.size():
			_start_parallel_download_chunk(index, retry_number)
	else:
		_fallback_to_single_download("не удалось загрузить одну из частей: %s" % reason)

func _fallback_to_single_download(reason: String) -> void:
	if not _parallel_download_active and _parallel_download_chunks.is_empty():
		return
	push_warning("Parallel range download fallback: %s" % reason)
	_clear_parallel_downloads(true)
	_single_download_attempts = 0
	loading_label.text = "ЗАГРУЗКА ИГРОВЫХ РЕСУРСОВ"
	loading_details_label.text = "ПЕРЕПОДКЛЮЧЕНИЕ К СЕРВЕРУ…"
	_reset_loading_metrics()
	_start_single_content_download()

func _clear_parallel_downloads(remove_files: bool) -> void:
	for chunk in _parallel_download_chunks:
		var request := _safe_http_request(chunk.get("request"))
		if is_instance_valid(request):
			request.cancel_request()
			request.queue_free()
		if remove_files:
			var part_path := str(chunk.get("path", ""))
			if not part_path.is_empty() and FileAccess.file_exists(part_path):
				DirAccess.remove_absolute(ProjectSettings.globalize_path(part_path))
	_parallel_download_chunks.clear()
	_parallel_download_active = false
	_parallel_download_merge_active = false
	_parallel_download_total_bytes = 0
	_parallel_download_completed_chunks = 0
	_parallel_merge_bytes = 0

func _merge_parallel_download_chunks() -> void:
	if not _parallel_download_active or _parallel_download_merge_active:
		return
	_parallel_download_active = false
	_parallel_download_merge_active = true
	_parallel_merge_bytes = 0
	loading_label.text = "СОБИРАЕМ ПАКЕТ РЕСУРСОВ…"
	loading_details_label.text = "ОБЪЕДИНЕНИЕ ЗАГРУЖЕННЫХ ЧАСТЕЙ"
	loading_speed_label.text = "СКОРОСТЬ ЗАГРУЗКИ: ГОТОВО"
	loading_eta_label.text = "ПРОВЕРКА ЦЕЛОСТНОСТИ…"

	if FileAccess.file_exists(CONTENT_TEMP_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(CONTENT_TEMP_PATH))
	var output := FileAccess.open(CONTENT_TEMP_PATH, FileAccess.WRITE)
	if output == null:
		_fallback_to_single_download("не удалось создать итоговый файл")
		return

	for chunk in _parallel_download_chunks:
		var part_path := str(chunk.get("path", ""))
		var source := FileAccess.open(part_path, FileAccess.READ)
		if source == null or source.get_length() != int(chunk.get("expected_bytes", 0)):
			if source != null:
				source.close()
			output.close()
			_fallback_to_single_download("одна из частей не сохранилась")
			return

		while source.get_position() < source.get_length():
			var bytes_left := source.get_length() - source.get_position()
			var read_size := mini(DOWNLOAD_BUFFER_SIZE * 4, bytes_left)
			var buffer := source.get_buffer(read_size)
			if buffer.is_empty():
				source.close()
				output.close()
				_fallback_to_single_download("ошибка чтения временной части")
				return
			output.store_buffer(buffer)
			_parallel_merge_bytes += buffer.size()
			await get_tree().process_frame
		source.close()

	output.flush()
	output.close()
	var merged_file := FileAccess.open(CONTENT_TEMP_PATH, FileAccess.READ)
	var merged_size := merged_file.get_length() if merged_file != null else -1
	if merged_file != null:
		merged_file.close()
	if merged_size != _parallel_download_total_bytes:
		_fallback_to_single_download("итоговый размер пакета не совпал")
		return

	for chunk in _parallel_download_chunks:
		var part_path := str(chunk.get("path", ""))
		if FileAccess.file_exists(part_path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(part_path))
	_parallel_download_chunks.clear()
	_parallel_download_merge_active = false
	await _on_content_downloaded(HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(), PackedByteArray())

func _start_single_content_download() -> void:
	_clear_parallel_downloads(true)
	if is_instance_valid(download_request):
		download_request.queue_free()
	download_request = null
	var temp_absolute := ProjectSettings.globalize_path(CONTENT_TEMP_PATH)
	if FileAccess.file_exists(CONTENT_TEMP_PATH):
		DirAccess.remove_absolute(temp_absolute)
	download_request = HTTPRequest.new()
	download_request.timeout = DOWNLOAD_SINGLE_TIMEOUT
	download_request.use_threads = true
	download_request.download_chunk_size = DOWNLOAD_BUFFER_SIZE
	download_request.max_redirects = 8
	download_request.download_file = temp_absolute
	add_child(download_request)
	download_request.request_completed.connect(_on_content_downloaded)
	_loading_tracks_file_download = true
	_reset_loading_metrics()
	loading_label.text = "ЗАГРУЗКА ИГРОВЫХ РЕСУРСОВ"
	loading_details_label.text = "ПОЛУЧЕНИЕ ДАННЫХ ОТ СЕРВЕРА…"
	loading_speed_label.text = "СКОРОСТЬ ЗАГРУЗКИ: 0,00 МБ/с"
	loading_eta_label.text = "ОСТАЛОСЬ: рассчитываем…"
	loading_bar.value = 0.0
	var err := download_request.request(_pending_content_url, PackedStringArray(["Accept-Encoding: identity"]))
	if err != OK:
		_retry_single_content_download("Не удалось начать загрузку (код %d)." % err)

func _on_content_downloaded(result: int, response_code: int, _headers: PackedStringArray, _body: PackedByteArray) -> void:
	_loading_tracks_file_download = false
	if result != HTTPRequest.RESULT_SUCCESS or response_code != 200 or not FileAccess.file_exists(CONTENT_TEMP_PATH):
		var failure_message := "Загрузка обновления не удалась (HTTP %d, код сети %d)." % [response_code, result]
		_retry_single_content_download(failure_message)
		return

	var temporary := ProjectSettings.globalize_path(CONTENT_TEMP_PATH)
	var destination := ProjectSettings.globalize_path(CONTENT_PATH)
	var backup := ProjectSettings.globalize_path(CONTENT_BACKUP_PATH)
	var downloaded_file := FileAccess.open(CONTENT_TEMP_PATH, FileAccess.READ)
	var actual_size := downloaded_file.get_length() if downloaded_file != null else -1
	if downloaded_file != null:
		downloaded_file.close()
	if _pending_content_size_bytes > 0 and actual_size != _pending_content_size_bytes:
		DirAccess.remove_absolute(temporary)
		_try_cached_content_or_fail("Размер загруженного пакета не совпал с манифестом.")
		return

	if not _pending_content_sha256.is_empty():
		loading_label.text = "ПРОВЕРКА SHA-256…"
		loading_details_label.text = "СРАВНЕНИЕ КОНТРОЛЬНОЙ СУММЫ ПАКЕТА"
		loading_speed_label.text = "СКОРОСТЬ: —"
		loading_eta_label.text = "ПРОВЕРКА ЦЕЛОСТНОСТИ…"
		var actual_sha256 := FileAccess.get_sha256(temporary).to_lower()
		if actual_sha256.is_empty() or actual_sha256 != _pending_content_sha256:
			DirAccess.remove_absolute(temporary)
			_try_cached_content_or_fail("Контрольная сумма пакета не совпала. Повторите загрузку.")
			return

	# Keep the old verified cache until the new package is in its final location.
	if FileAccess.file_exists(CONTENT_BACKUP_PATH):
		DirAccess.remove_absolute(backup)
	var had_previous_content := FileAccess.file_exists(CONTENT_PATH)
	if had_previous_content:
		var backup_error := DirAccess.rename_absolute(destination, backup)
		if backup_error != OK:
			DirAccess.remove_absolute(temporary)
			_try_cached_content_or_fail("Не удалось сохранить предыдущую версию ресурсов.")
			return

	var rename_error := DirAccess.rename_absolute(temporary, destination)
	if rename_error != OK:
		if had_previous_content and FileAccess.file_exists(CONTENT_BACKUP_PATH):
			DirAccess.rename_absolute(backup, destination)
		_download_failed("Не удалось сохранить обновление на устройстве.")
		return

	loading_bar.value = 100.0
	loading_label.text = "ПРОВЕРКА ИГРОВЫХ РЕСУРСОВ…"
	loading_details_label.text = "ЗАГРУЗКА ЗАВЕРШЕНА: %s" % _format_data_size(maxi(actual_size, 0))
	loading_speed_label.text = "СКОРОСТЬ: 100%"
	loading_eta_label.text = "ОСТАЛОСЬ: 00:00"

	# Mount the PCK only after it has its permanent filename. Godot keeps the
	# mount path and would otherwise continue looking for the temporary .part file.
	if not ProjectSettings.load_resource_pack(CONTENT_PATH, true):
		DirAccess.remove_absolute(destination)
		if had_previous_content and FileAccess.file_exists(CONTENT_BACKUP_PATH):
			DirAccess.rename_absolute(backup, destination)
		_try_cached_content_or_fail("Пакет обновления повреждён. Старая версия сохранена.")
		return

	if FileAccess.file_exists(CONTENT_BACKUP_PATH):
		DirAccess.remove_absolute(backup)
	var version_file := FileAccess.open(CONTENT_VERSION_PATH, FileAccess.WRITE)
	if version_file != null:
		version_file.store_string(_pending_content_version)
		version_file.close()
	if is_instance_valid(download_request):
		download_request.queue_free()
	download_request = null
	_clear_parallel_downloads(true)
	_single_download_attempts = 0
	_start_world()

func _retry_single_content_download(reason: String) -> void:
	_loading_tracks_file_download = false
	if _single_download_attempts >= DOWNLOAD_CHUNK_RETRIES:
		_try_cached_content_or_fail(reason)
		return

	_single_download_attempts += 1
	var attempt_number := _single_download_attempts
	loading_label.text = "СОЕДИНЕНИЕ ПРЕРВАНО · ПОВТОР %d/%d" % [attempt_number, DOWNLOAD_CHUNK_RETRIES]
	loading_details_label.text = "ПЕРЕЗАПУСКАЕМ ЗАГРУЗКУ. НЕ ЗАКРЫВАЙ ИГРУ."
	loading_speed_label.text = "СКОРОСТЬ: 0,00 МБ/с"
	loading_eta_label.text = "ОСТАЛОСЬ: ПЕРЕСЧИТАЕМ ПОСЛЕ ПОДКЛЮЧЕНИЯ"
	_reset_loading_metrics()

	if is_instance_valid(download_request):
		download_request.cancel_request()
		download_request.queue_free()
	download_request = null
	if FileAccess.file_exists(CONTENT_TEMP_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(CONTENT_TEMP_PATH))

	await get_tree().create_timer(DOWNLOAD_RETRY_DELAY * float(attempt_number)).timeout
	if loading_active and not started:
		_start_single_content_download()

func _try_cached_content_or_fail(message: String) -> void:
	_loading_tracks_file_download = false
	_clear_parallel_downloads(true)
	if is_instance_valid(download_request):
		download_request.queue_free()
	download_request = null
	if FileAccess.file_exists(CONTENT_PATH) and ProjectSettings.load_resource_pack(CONTENT_PATH, true):
		loading_label.text = "НЕТ СОЕДИНЕНИЯ — ЗАПУСКАЕТСЯ СОХРАНЁННАЯ ВЕРСИЯ"
		loading_details_label.text = "ИСПОЛЬЗУЕМ РАНЕЕ ЗАГРУЖЕННЫЕ РЕСУРСЫ"
		loading_speed_label.text = "СКОРОСТЬ: —"
		loading_eta_label.text = "ОСТАЛОСЬ: 00:00"
		_start_world()
		return
	_download_failed(message)

func _download_failed(message: String) -> void:
	# The APK already contains the complete base world. A failed optional
	# content update must never trap the player in the menu or add retry buttons.
	loading_active = false
	_loading_tracks_file_download = false
	_clear_parallel_downloads(true)
	if is_instance_valid(download_request):
		download_request.queue_free()
	download_request = null
	push_warning("%s Запускается встроенная версия мира." % message)
	loading_label.text = "ЗАПУСК ВСТРОЕННОГО МИРА…"
	loading_bar.value = 100.0
	loading_details_label.text = "СЕТЕВОЙ ПАКЕТ НЕ НУЖЕН — ИСПОЛЬЗУЕМ ВСТРОЕННУЮ ВЕРСИЮ"
	loading_speed_label.text = "СКОРОСТЬ: —"
	loading_eta_label.text = "ОСТАЛОСЬ: 00:00"
	await get_tree().process_frame
	if not started:
		await _start_world()

func _start_world() -> void:
	loading_active = false
	_loading_tracks_file_download = false
	if is_instance_valid(menu_layer):
		menu_layer.queue_free()
	if is_instance_valid(menu_diorama):
		menu_diorama.queue_free()
	if is_instance_valid(castle_menu_diorama):
		castle_menu_diorama.queue_free()
	_menu_float_nodes.clear()
	_menu_float_origins.clear()
	_menu_spin_speeds.clear()
	await _build_world()
	_build_hud()
	started = true
	_world_ready = true
	if _is_pc_build():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _build_world() -> void:
	_sway_nodes.clear()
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
	env.fog_enabled = not _is_pc_build()
	env.fog_light_color = Color(0.48, 0.57, 0.66)
	env.fog_density = 0.006
	environment.environment = env
	add_child(environment)

	_sun_light = DirectionalLight3D.new()
	_sun_light.rotation_degrees = Vector3(-48, -28, 0)
	_sun_light.light_energy = 1.15
	_sun_light.shadow_enabled = true if _is_pc_build() else _quality_profile_name != "performance"
	_sun_light.directional_shadow_max_distance = 32.0 if _is_pc_build() else (18.0 if _quality_profile_name == "balanced" else 24.0)
	_sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	add_child(_sun_light)

	_add_terrain_and_path()
	# Prefer the downloaded, textured tree models. Primitive fallback trees are
	# created only when the imported asset manifest is genuinely unavailable.
	var imported_forest_ready := await _add_polyhaven_models()
	if not imported_forest_ready:
		_add_fallback_forest()
	# _add_terrain_and_path() already creates the grass batch; do not duplicate it.
	print("BASE_ENVIRONMENT_READY imported_trees=", imported_forest_ready, " grass_instances=", 740 if _is_pc_build() else 620)
	_add_portal(Vector3(0, 0, -19))
	_add_crystal(Vector3(4, 0, -8))
	_add_crystal(Vector3(-5, 0, -12))

	var body := CharacterBody3D.new()
	body.name = "Player"
	body.position = Vector3(0, 0.08, 5)
	body.floor_snap_length = 0.25
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.34
	capsule.height = 1.72
	var collider := CollisionShape3D.new()
	collider.name = "PlayerHitbox"
	collider.shape = capsule
	collider.position.y = 0.88
	body.add_child(collider)
	player = body
	add_child(body)
	body.reset_physics_interpolation()
	camera = Camera3D.new()
	camera.position = Vector3(0, 1.62, 0)
	camera.far = 44.0 if _quality_profile_name == "performance" else (50.0 if _quality_profile_name == "balanced" else 58.0)
	camera.current = true
	body.add_child(camera)
	_camera_home_position = camera.position
	_create_fist_visual()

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
	var crystal_body := StaticBody3D.new()
	var crystal_shape := CollisionShape3D.new()
	var crystal_hitbox := BoxShape3D.new()
	crystal_hitbox.size = Vector3(0.95,1.9,0.95)
	crystal_shape.shape = crystal_hitbox
	crystal_body.add_child(crystal_shape)
	crystal.add_child(crystal_body)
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


func _create_fist_visual() -> void:
	# Detailed cosmetic runic gauntlet. Its geometry is shared with the standalone preview scene.
	_fist_visual = Node3D.new()
	_fist_visual.name = "FirstPersonArcaneHand"
	_fist_visual.position = _fist_visual_home
	camera.add_child(_fist_visual)

	var gauntlet := Node3D.new()
	gauntlet.name = "RunicArcaneGauntlet"
	gauntlet.set_script(load("res://Scripts/armored_hand_preview.gd"))
	gauntlet.set("preview_mode", false)
	gauntlet.position = Vector3(0.0, -0.035, 0.06)
	gauntlet.rotation_degrees = Vector3(-16.0, 0.0, -2.0)
	gauntlet.scale = Vector3.ONE * 0.68
	_fist_visual.add_child(gauntlet)

	# A restrained orbiting sigil keeps the palm crystal alive even while idle.
	_arcane_idle_rune = Node3D.new()
	_arcane_idle_rune.name = "PalmOrbitSigil"
	_arcane_idle_rune.position = Vector3(0.0, 0.265, -0.525)
	gauntlet.add_child(_arcane_idle_rune)

	var outer_ring := MeshInstance3D.new()
	var outer_mesh := TorusMesh.new()
	outer_mesh.inner_radius = 0.155
	outer_mesh.outer_radius = 0.169
	outer_mesh.rings = 28
	outer_mesh.ring_segments = 10
	outer_ring.mesh = outer_mesh
	outer_ring.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	outer_ring.material_override = _arcane_material(Color(0.18, 0.74, 1.0), 1.45)
	_arcane_idle_rune.add_child(outer_ring)

	var inner_ring := MeshInstance3D.new()
	var inner_mesh := TorusMesh.new()
	inner_mesh.inner_radius = 0.103
	inner_mesh.outer_radius = 0.112
	inner_mesh.rings = 24
	inner_mesh.ring_segments = 8
	inner_ring.mesh = inner_mesh
	inner_ring.rotation_degrees = Vector3(90.0, 22.0, 0.0)
	inner_ring.material_override = _arcane_material(Color(0.62, 0.42, 1.0), 1.25)
	_arcane_idle_rune.add_child(inner_ring)

	for rune_index in range(4):
		var angle := TAU * float(rune_index) / 4.0
		var mote := MeshInstance3D.new()
		var mote_mesh := SphereMesh.new()
		mote_mesh.radius = 0.018
		mote_mesh.height = 0.036
		mote_mesh.radial_segments = 10
		mote_mesh.rings = 6
		mote.mesh = mote_mesh
		mote.position = Vector3(cos(angle) * 0.16, sin(angle) * 0.16, 0.0)
		mote.material_override = _arcane_material(Color(0.72, 0.91, 1.0), 1.8)
		_arcane_idle_rune.add_child(mote)

func _arcane_material(color: Color, emission_energy: float = 1.8, alpha: float = 1.0) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(color.r, color.g, color.b, alpha)
	material.metallic = 0.16
	material.roughness = 0.2
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.emission_enabled = true
	material.emission = color
	material.emission_energy_multiplier = emission_energy
	if alpha < 0.999:
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return material
func _spawn_arcane_cast(stage: int, target_index: int) -> void:
	if not is_instance_valid(camera):
		return
	var forward := -camera.global_basis.z.normalized()
	var right := camera.global_basis.x
	var origin := camera.global_position + forward * 0.58 + right * 0.24 + Vector3(0.0, -0.14, 0.0)
	var destination := origin + forward * 5.5
	if target_index >= 0 and target_index < enemies.size():
		var target_node := _safe_node3d(enemies[target_index].get("node"))
		if is_instance_valid(target_node):
			destination = target_node.global_position + Vector3(0.0, 0.82, 0.0)

	var palette := [
		Color(0.16, 0.76, 1.0),
		Color(0.63, 0.36, 1.0),
		Color(0.38, 0.91, 1.0)
	]
	var accent: Color = palette[clampi(stage - 1, 0, 2)]
	var bolt := Node3D.new()
	bolt.name = "ArcanePulse_%d" % stage
	add_child(bolt)
	bolt.global_position = origin
	bolt.look_at(destination, Vector3.UP)

	var visual := Node3D.new()
	visual.name = "ArcanePulseVisual"
	bolt.add_child(visual)
	visual.scale = Vector3.ONE * (0.82 if stage < 3 else 1.08)

	# Soft tapered energy tail behind the bright core.
	var tail := MeshInstance3D.new()
	var tail_mesh := SphereMesh.new()
	tail_mesh.radius = 0.075
	tail_mesh.height = 0.15
	tail_mesh.radial_segments = 14
	tail_mesh.rings = 8
	tail.mesh = tail_mesh
	tail.position = Vector3(0.0, 0.0, 0.22)
	tail.scale = Vector3(1.05, 1.05, 3.8 if stage < 3 else 4.5)
	tail.material_override = _arcane_material(accent, 1.35, 0.34)
	visual.add_child(tail)

	var core := MeshInstance3D.new()
	var core_mesh := SphereMesh.new()
	core_mesh.radius = 0.12 if stage < 3 else 0.155
	core_mesh.height = core_mesh.radius * 2.0
	core_mesh.radial_segments = 24
	core_mesh.rings = 12
	core.mesh = core_mesh
	core.material_override = _arcane_material(accent.lightened(0.12), 2.8)
	visual.add_child(core)

	var inner_crystal := MeshInstance3D.new()
	var crystal_mesh := PrismMesh.new()
	crystal_mesh.size = Vector3(0.13, 0.19, 0.13) if stage < 3 else Vector3(0.17, 0.23, 0.17)
	inner_crystal.mesh = crystal_mesh
	inner_crystal.rotation_degrees = Vector3(16.0, 26.0, 42.0)
	inner_crystal.material_override = _arcane_material(Color(0.9, 0.98, 1.0), 2.1)
	visual.add_child(inner_crystal)

	var halo := MeshInstance3D.new()
	var halo_mesh := TorusMesh.new()
	halo_mesh.inner_radius = 0.15
	halo_mesh.outer_radius = 0.18
	halo_mesh.rings = 28
	halo_mesh.ring_segments = 10
	halo.mesh = halo_mesh
	halo.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	halo.material_override = _arcane_material(Color(0.82, 0.95, 1.0), 1.9)
	visual.add_child(halo)

	var orbit := MeshInstance3D.new()
	var orbit_mesh := TorusMesh.new()
	orbit_mesh.inner_radius = 0.22
	orbit_mesh.outer_radius = 0.238
	orbit_mesh.rings = 24
	orbit_mesh.ring_segments = 8
	orbit.mesh = orbit_mesh
	orbit.rotation_degrees = Vector3(38.0, 58.0, 18.0)
	orbit.material_override = _arcane_material(accent.lightened(0.24), 1.75)
	visual.add_child(orbit)

	for orbit_index in range(3):
		var angle := TAU * float(orbit_index) / 3.0
		var spark := MeshInstance3D.new()
		var spark_mesh := SphereMesh.new()
		spark_mesh.radius = 0.026
		spark_mesh.height = 0.052
		spark_mesh.radial_segments = 10
		spark_mesh.rings = 6
		spark.mesh = spark_mesh
		spark.position = Vector3(cos(angle) * 0.225, sin(angle) * 0.225, 0.0)
		spark.material_override = _arcane_material(Color(0.88, 0.96, 1.0), 2.0)
		visual.add_child(spark)

	var travel_time := 0.22 if stage == 1 else (0.25 if stage == 2 else 0.30)
	var travel_tween := create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	travel_tween.tween_property(bolt, "global_position", destination, travel_time)
	travel_tween.parallel().tween_property(visual, "rotation", Vector3(0.0, TAU, TAU * 0.65), travel_time)
	travel_tween.parallel().tween_property(visual, "scale", Vector3.ONE * (1.22 if stage < 3 else 1.48), travel_time)
	travel_tween.tween_callback(_spawn_arcane_impact.bind(destination, stage, accent))
	travel_tween.tween_callback(bolt.queue_free)

func _spawn_arcane_impact(world_position: Vector3, stage: int, accent: Color) -> void:
	var impact := Node3D.new()
	impact.name = "ArcaneImpact_%d" % stage
	add_child(impact)
	impact.global_position = world_position

	# Two expanding rune rings give the impact a distinct magical silhouette.
	var ring := MeshInstance3D.new()
	var ring_mesh := TorusMesh.new()
	ring_mesh.inner_radius = 0.22
	ring_mesh.outer_radius = 0.28
	ring_mesh.rings = 28
	ring_mesh.ring_segments = 10
	ring.mesh = ring_mesh
	ring.rotation_degrees.x = 90.0
	var ring_material := _arcane_material(accent, 1.8, 0.96)
	ring.material_override = ring_material
	impact.add_child(ring)

	var inner_ring := MeshInstance3D.new()
	var inner_mesh := TorusMesh.new()
	inner_mesh.inner_radius = 0.115
	inner_mesh.outer_radius = 0.145
	inner_mesh.rings = 24
	inner_mesh.ring_segments = 8
	inner_ring.mesh = inner_mesh
	inner_ring.rotation_degrees = Vector3(90.0, 0.0, 34.0)
	var inner_material := _arcane_material(Color(0.88, 0.97, 1.0), 2.0, 0.96)
	inner_ring.material_override = inner_material
	impact.add_child(inner_ring)

	var shell := MeshInstance3D.new()
	var shell_mesh := SphereMesh.new()
	shell_mesh.radius = 0.14
	shell_mesh.height = 0.28
	shell_mesh.radial_segments = 16
	shell_mesh.rings = 8
	shell.mesh = shell_mesh
	var shell_material := _arcane_material(accent, 1.0, 0.22)
	shell.material_override = shell_material
	impact.add_child(shell)

	var flash := MeshInstance3D.new()
	var flash_mesh := SphereMesh.new()
	flash_mesh.radius = 0.15 if stage < 3 else 0.21
	flash_mesh.height = flash_mesh.radius * 2.0
	flash_mesh.radial_segments = 16
	flash_mesh.rings = 10
	flash.mesh = flash_mesh
	flash.material_override = _arcane_material(Color(0.94, 0.98, 1.0), 3.1)
	impact.add_child(flash)

	var fade := create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	fade.tween_property(ring, "scale", Vector3.ONE * (2.15 if stage < 3 else 2.65), 0.38)
	fade.parallel().tween_property(ring_material, "albedo_color", Color(accent.r, accent.g, accent.b, 0.0), 0.38)
	fade.parallel().tween_property(inner_ring, "scale", Vector3.ONE * 1.85, 0.34)
	fade.parallel().tween_property(inner_material, "albedo_color", Color(0.88, 0.97, 1.0, 0.0), 0.34)
	fade.parallel().tween_property(shell, "scale", Vector3.ONE * 4.0, 0.32)
	fade.parallel().tween_property(shell_material, "albedo_color", Color(accent.r, accent.g, accent.b, 0.0), 0.32)
	fade.parallel().tween_property(flash, "scale", Vector3.ONE * 0.035, 0.20)
	fade.tween_callback(impact.queue_free)

	# Small crystal motes fan outward; the count stays modest for mobile GPUs.
	var shard_count := 4 if stage < 3 else 6
	for shard_index in range(shard_count):
		var angle := TAU * float(shard_index) / float(shard_count)
		var shard := MeshInstance3D.new()
		var shard_mesh := PrismMesh.new()
		shard_mesh.size = Vector3(0.07, 0.13, 0.06)
		shard.mesh = shard_mesh
		shard.position = Vector3(cos(angle) * 0.20, sin(angle) * 0.20, 0.0)
		shard.rotation = Vector3(0.0, 0.0, angle)
		shard.material_override = _arcane_material(accent.lightened(0.28), 1.7)
		impact.add_child(shard)
		var shard_end := Vector3(cos(angle) * 0.58, sin(angle) * 0.58, 0.0)
		var shard_tween := create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		shard_tween.tween_property(shard, "position", shard_end, 0.30)
		shard_tween.parallel().tween_property(shard, "scale", Vector3.ZERO, 0.30)
		shard_tween.tween_callback(shard.queue_free)

	var mote_count := 6 if stage < 3 else 8
	for mote_index in range(mote_count):
		var angle := TAU * float(mote_index) / float(mote_count)
		var mote := MeshInstance3D.new()
		var mote_mesh := SphereMesh.new()
		mote_mesh.radius = 0.022
		mote_mesh.height = 0.044
		mote_mesh.radial_segments = 8
		mote_mesh.rings = 4
		mote.mesh = mote_mesh
		mote.position = Vector3(cos(angle) * 0.08, sin(angle) * 0.08, 0.0)
		mote.material_override = _arcane_material(accent.lightened(0.36), 2.1)
		impact.add_child(mote)
		var mote_end := Vector3(cos(angle) * 0.48, sin(angle) * 0.48, 0.04 * float(mote_index % 2))
		var mote_tween := create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		mote_tween.tween_property(mote, "position", mote_end, 0.28)
		mote_tween.parallel().tween_property(mote, "scale", Vector3.ZERO, 0.28)
		mote_tween.tween_callback(mote.queue_free)
func _update_combat_timers(delta: float) -> void:
	attack_cooldown = maxf(0.0, attack_cooldown - delta)
	combo_window_timer = maxf(0.0, combo_window_timer - delta)
	if combo_window_timer <= 0.0:
		combo_stage = 0
	dodge_cooldown = maxf(0.0, dodge_cooldown - delta)
	player_invulnerability = maxf(0.0, player_invulnerability - delta)
	_combat_message_timer = maxf(0.0, _combat_message_timer - delta)
	if _combat_message_timer <= 0.0 and is_instance_valid(combat_message_label):
		combat_message_label.visible = false
	if is_instance_valid(combo_status_label):
		combo_status_label.text = "КОМБО  ×%d" % maxi(combo_stage, 1) if combo_window_timer > 0.0 else "КОМБО"
	if is_instance_valid(dodge_button):
		dodge_button.disabled = dodge_cooldown > 0.0
		dodge_button.text = "РЫВОК  %.1f" % dodge_cooldown if dodge_cooldown > 0.0 else "РЫВОК"

func _update_quest_simulation(delta: float) -> void:
	if quest_started and not quest_completed:
		for i in range(enemies.size()):
			var data: Dictionary = enemies[i]
			var enemy := _safe_node3d(data.get("node"))
			if not is_instance_valid(enemy) or int(data.get("hp", 0)) <= 0:
				continue
			var phase := float(data.get("phase", 0.0)) + delta
			var flying := bool(data.get("flying", true))
			if flying:
				enemy.position.y = 1.65 + sin(phase * 2.6 + float(i)) * 0.14
				enemy.rotation.y += delta * (0.75 + float(i) * 0.08)
				var to_player := player.global_position - enemy.global_position
				to_player.y = 0.0
				if to_player.length() > 2.5:
					enemy.global_position += to_player.normalized() * 0.48 * delta
				var windup := float(data.get("windup", 0.0))
				if windup > 0.0:
					windup = maxf(0.0, windup - delta)
					data["windup"] = windup
					if windup <= 0.0:
						_enemy_pulse_attack(enemy)
						data["attack_cooldown"] = 2.0 + float(i) * 0.28
				else:
					var attack_timer := float(data.get("attack_cooldown", 1.5)) - delta
					data["attack_cooldown"] = attack_timer
					if attack_timer <= 0.0:
						data["windup"] = 0.52
						_set_cube_telegraph(enemy, true)
			else:
				enemy.position.y = lerpf(enemy.position.y, 0.50, minf(1.0, delta * 8.0))
				var rest_timer := float(data.get("attack_cooldown", 0.0)) - delta
				data["attack_cooldown"] = rest_timer
				if phase >= 5.0:
					flying = true
					phase = 0.0
					data["flying"] = true
					data["attack_cooldown"] = 0.8 + float(i) * 0.35
					_set_cube_sleeping(enemy, false)
					var lift := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
					lift.tween_property(enemy, "position:y", 1.65, 0.82)
			if flying and phase >= 10.0:
				flying = false
				phase = 0.0
				data["flying"] = false
				data["windup"] = 0.0
				_set_cube_sleeping(enemy, true)
				var land := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
				land.tween_property(enemy, "position:y", 0.50, 0.42)
			data["phase"] = phase
			data["flying"] = flying
			enemies[i] = data
	_combat_ui_refresh_timer += delta
	if _combat_ui_refresh_timer >= 0.2:
		_combat_ui_refresh_timer = 0.0
		_refresh_combat_ui()

func _enemy_pulse_attack(enemy: Node3D) -> void:
	_set_cube_telegraph(enemy, false)
	if not is_instance_valid(player):
		return
	var distance := enemy.global_position.distance_to(player.global_position)
	if distance <= 4.7:
		_apply_player_damage(8)
		_show_message("Волна куба: −8 HP")

func _set_cube_telegraph(enemy: Node3D, active: bool) -> void:
	var core := enemy.get_node_or_null("Core") as MeshInstance3D
	if core == null:
		return
	core.material_override = _material(Color(1.0, 0.26, 0.16) if active else Color(0.24, 0.86, 1.0), true)

func _show_task_tutorial() -> void:
	if _task_dialog_open or not is_instance_valid(hud_layer):
		return
	_task_dialog_open = true
	var shade := ColorRect.new()
	_task_tutorial_overlay = shade
	shade.color = Color(0.015, 0.025, 0.04, 0.56)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	hud_layer.add_child(shade)
	var card := PanelContainer.new()
	card.anchor_left = 0.5
	card.anchor_right = 0.5
	card.offset_left = -145
	card.offset_right = 145
	card.offset_top = 18
	card.offset_bottom = 98
	shade.add_child(card)
	var button := Button.new()
	_task_tutorial_button = button
	button.text = "▤  ЗАДАНИЯ"
	button.custom_minimum_size = Vector2(280, 68)
	button.add_theme_font_size_override("font_size", 22)
	card.add_child(button)
	_task_tutorial_tween = create_tween().set_loops()
	_task_tutorial_tween.tween_property(card, "scale", Vector2(1.035, 1.035), 0.8)
	_task_tutorial_tween.tween_property(card, "scale", Vector2.ONE, 0.8)
	button.pressed.connect(func():
		if is_instance_valid(_task_tutorial_tween):
			_task_tutorial_tween.kill()
		_task_dialog_open = false
		_task_tutorial_overlay = null
		_task_tutorial_button = null
		shade.queue_free()
		_open_first_quest_menu()
	)

func _open_first_quest_menu() -> void:
	if _task_dialog_open or not is_instance_valid(hud_layer):
		return
	_task_dialog_open = true
	var shade := ColorRect.new()
	_quest_overlay = shade
	shade.color = Color(0.015, 0.025, 0.04, 0.78)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud_layer.add_child(shade)
	var panel := PanelContainer.new()
	panel.anchor_left = 0.04
	panel.anchor_right = 0.96
	panel.anchor_top = 0.12
	panel.anchor_bottom = 0.88
	shade.add_child(panel)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	panel.add_child(row)
	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(145, 0)
	row.add_child(left)
	var heading := Label.new()
	heading.text = "ЗАДАНИЯ"
	heading.add_theme_font_size_override("font_size", 20)
	left.add_child(heading)
	var mission := Button.new()
	mission.text = "✦ Первое испытание"
	mission.custom_minimum_size = Vector2(140, 66)
	left.add_child(mission)
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(right)
	var title := Label.new()
	title.text = "Пробуждение древних"
	title.add_theme_font_size_override("font_size", 22)
	right.add_child(title)
	var description := Label.new()
	description.text = "Три оживших куба появились у древнего пути. Победи их, чтобы освоить цепочку ударов клинком.\n\nНаграда: мастерство комбо — более сильный завершающий удар."
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right.add_child(description)
	var accept := Button.new()
	accept.text = "ПРИНЯТЬ ЗАДАНИЕ"
	accept.custom_minimum_size = Vector2(0, 54)
	right.add_child(accept)
	accept.pressed.connect(func():
		_task_dialog_open = false
		_quest_overlay = null
		_quest_close_button = null
		shade.queue_free()
		_start_first_quest()
	)
	var close_button := Button.new()
	_quest_close_button = close_button
	close_button.text = "ЗАКРЫТЬ"
	close_button.custom_minimum_size = Vector2(0, 42)
	right.add_child(close_button)
	close_button.pressed.connect(func():
		_task_dialog_open = false
		_quest_overlay = null
		_quest_close_button = null
		shade.queue_free()
	)

func _start_first_quest() -> void:
	if quest_started:
		return
	quest_started = true
	player_style = "Арканная ладонь"
	player_damage = 25
	combo_stage = 0
	combo_window_timer = 0.0
	for i in range(3):
		var enemy := _make_quest_cube(i)
		enemies.append({
			"node": enemy,
			"hp": ENEMY_MAX_HP,
			"phase": 0.0,
			"flying": true,
			"attack_cooldown": 1.1 + float(i) * 0.48,
			"windup": 0.0
		})
	_show_message("Задание принято! Следи за атаками кубов и используй уклонение.")
	_refresh_combat_ui()

func _make_quest_cube(index: int) -> Node3D:
	var root := Node3D.new()
	root.name = "AwakenedCube_%d" % index
	var lateral := float(index - 1) * 1.55
	root.position = player.global_position + Vector3(lateral, 1.55, -3.35)
	var body := MeshInstance3D.new()
	body.name = "CubeBody"
	var cube := BoxMesh.new()
	cube.size = Vector3(1.12, 1.12, 1.12)
	body.mesh = cube
	body.material_override = _material(Color(0.13, 0.45, 0.60))
	root.add_child(body)
	var core := MeshInstance3D.new()
	core.name = "Core"
	var core_mesh := SphereMesh.new()
	core_mesh.radius = 0.28
	core_mesh.height = 0.56
	core.mesh = core_mesh
	core.position = Vector3(0.0, 0.02, -0.58)
	core.material_override = _material(Color(0.24, 0.86, 1.0), true)
	root.add_child(core)
	for side in [-1.0, 1.0]:
		var eye := MeshInstance3D.new()
		var orb := SphereMesh.new()
		orb.radius = 0.085
		orb.height = 0.17
		eye.mesh = orb
		eye.position = Vector3(side * 0.23, 0.16, -0.58)
		eye.material_override = _material(Color(1.0, 0.38, 0.23), true)
		root.add_child(eye)
	for i in range(4):
		var plate := MeshInstance3D.new()
		var plate_mesh := BoxMesh.new()
		plate_mesh.size = Vector3(0.22, 0.22, 0.22)
		plate.mesh = plate_mesh
		var angle := TAU * float(i) / 4.0
		plate.position = Vector3(cos(angle) * 0.74, sin(angle) * 0.55, 0.0)
		plate.rotation.z = angle
		plate.material_override = _material(Color(0.36, 0.65, 0.82), true)
		root.add_child(plate)
	var ring_node := MeshInstance3D.new()
	var ring := TorusMesh.new()
	ring.inner_radius = 0.58
	ring.outer_radius = 0.64
	ring_node.mesh = ring
	ring_node.rotation.x = PI / 2.0
	ring_node.position.y = -0.78
	ring_node.material_override = _material(Color(0.26, 0.86, 1.0), true)
	root.add_child(ring_node)
	add_child(root)
	return root

func _set_cube_sleeping(enemy: Node3D, sleeping: bool) -> void:
	var body := enemy.get_node_or_null("CubeBody") as MeshInstance3D
	var core := enemy.get_node_or_null("Core") as MeshInstance3D
	if body != null:
		body.material_override = _material(Color(0.24, 0.27, 0.32) if sleeping else Color(0.13, 0.45, 0.60))
	if core != null:
		core.material_override = _material(Color(0.35, 0.39, 0.44) if sleeping else Color(0.24, 0.86, 1.0), not sleeping)
	for child in enemy.get_children():
		if child is MeshInstance3D and child.name == "RuneOrbit":
			child.visible = not sleeping

func _find_combo_target() -> int:
	if not is_instance_valid(player):
		return -1
	var forward := -player.global_transform.basis.z
	var best_index := -1
	var best_distance := 4.75
	for i in range(enemies.size()):
		var data: Dictionary = enemies[i]
		var enemy := _safe_node3d(data.get("node"))
		if int(data.get("hp", 0)) <= 0 or not is_instance_valid(enemy):
			continue
		var offset := enemy.global_position - player.global_position
		offset.y = 0.0
		var distance := offset.length()
		if distance <= best_distance and distance > 0.05 and forward.dot(offset.normalized()) > 0.34:
			best_distance = distance
			best_index = i
	return best_index

func _player_attack() -> void:
	if not quest_started or quest_completed or attack_cooldown > 0.0:
		return
	combo_stage = mini(combo_stage + 1, 3) if combo_window_timer > 0.0 else 1
	combo_window_timer = 0.88
	attack_cooldown = 0.34 if combo_stage < 3 else 0.48
	var combo_damage := [player_damage, int(float(player_damage) * 1.28), int(float(player_damage) * 1.72)]
	var damage := int(combo_damage[combo_stage - 1])
	var target_index := _find_combo_target()
	_play_combo_animation(combo_stage)
	_spawn_arcane_cast(combo_stage, target_index)
	if is_instance_valid(combo_status_label):
		combo_status_label.text = "АРКАННОЕ КОМБО  ×%d  ·  %d" % [combo_stage, damage]
	if target_index < 0:
		_show_message("Направь ладонь на хранителя и подойди ближе.")
		return
	_launch_arcane_projectile(target_index, damage)

func _launch_arcane_projectile(target_index: int, damage: int) -> void:
	if target_index < 0 or target_index >= enemies.size():
		return
	var enemy_data: Dictionary = enemies[target_index]
	var target := _safe_node3d(enemy_data.get("node"))
	if not is_instance_valid(target) or int(enemy_data.get("hp", 0)) <= 0:
		return
	var orb := MeshInstance3D.new()
	orb.name = "ArcaneProjectile"
	var orb_mesh := SphereMesh.new()
	orb_mesh.radius = 0.16
	orb_mesh.height = 0.32
	orb.mesh = orb_mesh
	orb.material_override = _material(Color(0.28, 0.82, 1.0), true)
	var start_position := camera.global_position + (-camera.global_transform.basis.z * 0.58) + (camera.global_transform.basis.x * 0.34) + (camera.global_transform.basis.y * -0.22)
	orb.global_position = start_position
	add_child(orb)
	var glow := OmniLight3D.new()
	glow.light_color = Color(0.20, 0.72, 1.0)
	glow.light_energy = 1.8
	glow.omni_range = 2.6
	orb.add_child(glow)
	var trail := MeshInstance3D.new()
	var trail_mesh := SphereMesh.new()
	trail_mesh.radius = 0.24
	trail_mesh.height = 0.48
	trail.mesh = trail_mesh
	var trail_material := _material(Color(0.16, 0.55, 1.0), true)
	trail_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	trail_material.albedo_color.a = 0.28
	trail.material_override = trail_material
	orb.add_child(trail)
	var destination := target.global_position + Vector3(0.0, 0.12, 0.0)
	var flight_time := clampf(start_position.distance_to(destination) / 15.0, 0.09, 0.22)
	var flight := create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	flight.tween_property(orb, "global_position", destination, flight_time)
	flight.tween_callback(_apply_enemy_damage.bind(target_index, damage))
	flight.tween_callback(orb.queue_free)

func _play_combo_animation(stage: int) -> void:
	if is_instance_valid(_fist_visual):
		if _attack_tween != null and _attack_tween.is_running():
			_attack_tween.kill()
		_attack_tween = create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		var side := -0.10 if stage == 1 else (0.10 if stage == 2 else 0.0)
		var rotation_amount := -16.0 if stage == 1 else (16.0 if stage == 2 else 0.0)
		var lift := 0.16 if stage == 3 else 0.07
		var reach := 0.30 if stage == 1 else (0.40 if stage == 2 else 0.54)
		_attack_tween.tween_property(_fist_visual, "position", _fist_visual_home + Vector3(side, lift, -reach), 0.12)
		_attack_tween.parallel().tween_property(_fist_visual, "rotation", Vector3(deg_to_rad(-10.0 if stage == 3 else -4.0), deg_to_rad(rotation_amount), deg_to_rad(-rotation_amount * 0.45)), 0.12)
		_attack_tween.parallel().tween_property(_fist_visual, "scale", Vector3.ONE * (1.055 if stage == 3 else 1.025), 0.12)
		_attack_tween.tween_property(_fist_visual, "position", _fist_visual_home, 0.22)
		_attack_tween.parallel().tween_property(_fist_visual, "rotation", Vector3.ZERO, 0.22)
		_attack_tween.parallel().tween_property(_fist_visual, "scale", Vector3.ONE, 0.22)
	_play_ui_sound("confirm")

func _play_cube_death(enemy: Node3D, enemy_index: int) -> void:
	if not is_instance_valid(enemy) or bool(enemy.get_meta("death_started", false)):
		return
	enemy.set_meta("death_started", true)
	var origin := enemy.global_position
	var palettes := [
		Color(0.20, 0.88, 1.0),
		Color(0.58, 0.39, 1.0),
		Color(1.0, 0.53, 0.22)
	]
	var accent: Color = palettes[enemy_index % palettes.size()]
	var pattern := enemy_index % 3
	var debris := Node3D.new()
	debris.name = "CubeDeathEffect_%d" % enemy_index
	debris.position = origin
	add_child(debris)

	# A readable impact ring anchors the effect without using expensive real-time particles.
	var ring_node := MeshInstance3D.new()
	var ring_mesh := TorusMesh.new()
	ring_mesh.inner_radius = 0.48
	ring_mesh.outer_radius = 0.55
	ring_node.mesh = ring_mesh
	ring_node.rotation.x = PI / 2.0
	ring_node.position.y = -0.48
	var ring_material := _material(Color(accent.r, accent.g, accent.b, 0.82), true)
	ring_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring_node.material_override = ring_material
	debris.add_child(ring_node)
	var ring_tween := create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	ring_tween.tween_property(ring_node, "scale", Vector3.ONE * 2.15, 0.58)
	ring_tween.parallel().tween_property(ring_material, "albedo_color", Color(accent.r, accent.g, accent.b, 0.0), 0.58)

	# Twelve individually animated fragments create three distinct, deterministic death styles.
	for piece_index in range(12):
		var angle := TAU * float(piece_index) / 12.0 + float(enemy_index) * 0.61
		var width := 0.11 + float((piece_index * 5 + enemy_index) % 5) * 0.035
		var shard := MeshInstance3D.new()
		var shard_mesh := BoxMesh.new()
		shard_mesh.size = Vector3(width, width * (0.75 + float(piece_index % 4) * 0.18), width)
		shard.mesh = shard_mesh
		shard.material_override = _material(accent.lerp(Color(0.78, 0.96, 1.0), float(piece_index % 4) * 0.16), true)
		shard.position = Vector3(cos(angle) * 0.25, float(piece_index % 3) * 0.13 - 0.12, sin(angle) * 0.25)
		debris.add_child(shard)

		var destination := Vector3.ZERO
		var duration := 0.48
		if pattern == 0:
			# Implosion: fragments fold toward the core before vanishing.
			destination = Vector3(cos(angle) * 0.10, -0.10 + float(piece_index % 3) * 0.06, sin(angle) * 0.10)
			duration = 0.30
		elif pattern == 1:
			# Fracture: shards burst outward, spin, then fall.
			destination = Vector3(cos(angle) * (0.85 + float(piece_index % 3) * 0.16), -0.65 + float(piece_index % 4) * 0.28, sin(angle) * (0.85 + float(piece_index % 3) * 0.16))
			duration = 0.52
		else:
			# Ascension: fragments spiral upward like energy being pulled away.
			destination = Vector3(cos(angle + 1.1) * 0.48, 1.05 + float(piece_index % 4) * 0.19, sin(angle + 1.1) * 0.48)
			duration = 0.62

		var shard_tween := create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		shard_tween.tween_property(shard, "position", destination, duration)
		shard_tween.parallel().tween_property(shard, "rotation", Vector3(angle * 1.7, angle * 2.2, -angle * 1.4), duration)
		shard_tween.tween_property(shard, "scale", Vector3.ZERO, 0.18)

		# A smaller light mote trails each fragment and fades out.
		var mote := MeshInstance3D.new()
		var mote_mesh := SphereMesh.new()
		mote_mesh.radius = 0.035
		mote_mesh.height = 0.07
		mote.mesh = mote_mesh
		mote.material_override = _material(Color(0.78, 0.97, 1.0), true)
		mote.position = shard.position
		debris.add_child(mote)
		var mote_tween := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		mote_tween.tween_property(mote, "position", destination * 0.82 + Vector3(0.0, 0.18, 0.0), duration)
		mote_tween.parallel().tween_property(mote, "scale", Vector3.ZERO, duration)
		mote_tween.tween_callback(mote.queue_free)

	# Each enemy body has its own silhouette motion before it is removed.
	var body_tween := create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	if pattern == 0:
		body_tween.tween_property(enemy, "scale", Vector3(0.82, 0.06, 0.82), 0.27)
		body_tween.parallel().tween_property(enemy, "rotation:y", enemy.rotation.y + TAU * 0.45, 0.27)
	elif pattern == 1:
		body_tween.tween_property(enemy, "rotation", enemy.rotation + Vector3(0.85, 0.0, 0.72), 0.34)
		body_tween.parallel().tween_property(enemy, "position:y", origin.y - 0.62, 0.34)
		body_tween.tween_property(enemy, "scale", Vector3(0.18, 0.18, 0.18), 0.22)
	else:
		body_tween.tween_property(enemy, "position:y", origin.y + 1.35, 0.46)
		body_tween.parallel().tween_property(enemy, "rotation:y", enemy.rotation.y + TAU * 0.8, 0.46)
		body_tween.parallel().tween_property(enemy, "scale", Vector3(0.12, 0.12, 0.12), 0.46)
	body_tween.tween_callback(enemy.queue_free)

	var cleanup := create_tween()
	cleanup.tween_interval(1.15)
	cleanup.tween_callback(debris.queue_free)


func _apply_enemy_damage(index: int, damage: int) -> void:
	if index < 0 or index >= enemies.size():
		return
	var data: Dictionary = enemies[index]
	var enemy := _safe_node3d(data.get("node"))
	if not is_instance_valid(enemy) or bool(data.get("dying", false)) or int(data.get("hp", 0)) <= 0:
		return
	var remaining_hp := maxi(0, int(data.get("hp", ENEMY_MAX_HP)) - damage)
	data["hp"] = remaining_hp
	if remaining_hp <= 0:
		data["dying"] = true
		quest_kills = mini(quest_kills + 1, 3)
	enemies[index] = data
	var core := enemy.get_node_or_null("Core") as MeshInstance3D
	if core != null:
		var health_ratio := float(remaining_hp) / float(ENEMY_MAX_HP)
		core.scale = Vector3.ONE * (0.55 + health_ratio * 0.45)
		core.material_override = _material(Color(1.0, 0.30, 0.18) if health_ratio < 0.35 else Color(0.24, 0.86, 1.0), true)
	var hit_tween := create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	hit_tween.tween_property(enemy, "scale", Vector3(1.16, 0.84, 1.16), 0.07)
	hit_tween.tween_property(enemy, "scale", Vector3.ONE, 0.13)
	var spark := MeshInstance3D.new()
	var spark_mesh := SphereMesh.new()
	spark_mesh.radius = 0.20
	spark_mesh.height = 0.40
	spark.mesh = spark_mesh
	spark.material_override = _material(Color(0.70, 0.94, 1.0), true)
	spark.position = enemy.global_position + Vector3(0.0, 0.2, -0.72)
	add_child(spark)
	var spark_tween := create_tween()
	spark_tween.tween_property(spark, "scale", Vector3.ONE * 1.8, 0.16)
	spark_tween.parallel().tween_property(spark, "position:y", spark.position.y + 0.32, 0.16)
	spark_tween.tween_callback(spark.queue_free)
	if remaining_hp <= 0:
		_play_cube_death(enemy, index)
		var remaining := 0
		for check in enemies:
			if int(check.get("hp", 0)) > 0:
				remaining += 1
		if remaining == 0:
			_complete_first_quest()
	_refresh_combat_ui()
	_show_message("Импульс: −%d · Куб: %d/%d HP" % [damage, remaining_hp, ENEMY_MAX_HP])

func _complete_first_quest() -> void:
	if quest_completed:
		return
	quest_completed = true
	_grant_quest_rewards()
	player_style = "Мастерство клинка"
	player_damage = 32
	combo_stage = 0
	combo_window_timer = 0.0
	_show_message("Испытание пройдено! Мастерство комбо пробуждено: импульс усилен до 32.")
	_refresh_combat_ui()

func _begin_dodge() -> void:
	if not started or dodge_cooldown > 0.0 or not is_instance_valid(player):
		return
	var stick := Vector2.ZERO
	if _is_pc_build():
		stick.y = float(Input.is_key_pressed(KEY_W)) - float(Input.is_key_pressed(KEY_S))
		stick.x = float(Input.is_key_pressed(KEY_D)) - float(Input.is_key_pressed(KEY_A))
		if stick.length() > 1.0:
			stick = stick.normalized()
	elif is_instance_valid(joystick):
		stick = joystick.get("output")
	if stick.length() > 0.15:
		var right := player.global_transform.basis.x
		var forward := -player.global_transform.basis.z
		dodge_direction = right * stick.x - forward * stick.y
	else:
		dodge_direction = -player.global_transform.basis.z
	dodge_direction.y = 0.0
	dodge_direction = dodge_direction.normalized()
	dodge_time = 0.22
	dodge_cooldown = 1.2
	player_invulnerability = 0.38
	_play_ui_sound("click")

func _apply_player_damage(amount: int) -> void:
	if player_invulnerability > 0.0 or player_hp <= 0:
		return
	player_hp = maxi(0, player_hp - amount)
	player_invulnerability = 0.62
	if is_instance_valid(camera):
		var shake := create_tween()
		shake.tween_property(camera, "position", _camera_home_position + Vector3(0.055, 0.025, 0.0), 0.045)
		shake.tween_property(camera, "position", _camera_home_position, 0.10)
	_refresh_combat_ui()
	if player_hp <= 0:
		_show_message("Сила иссякла. Ты возвращаешься к порталу.")
		var respawn := get_tree().create_timer(1.15)
		respawn.timeout.connect(func():
			if is_instance_valid(player):
				player.global_position = Vector3(0.0, 0.08, 5.0)
				(player as CharacterBody3D).velocity = Vector3.ZERO
			player_hp = PLAYER_MAX_HP
			player_invulnerability = 1.0
			_refresh_combat_ui()
		)

func _refresh_combat_ui() -> void:
	if is_instance_valid(health_bar):
		health_bar.max_value = PLAYER_MAX_HP
		health_bar.value = player_hp
	if is_instance_valid(health_value_label):
		health_value_label.text = "ЗДОРОВЬЕ  %d / %d" % [player_hp, PLAYER_MAX_HP]
	if is_instance_valid(quest_status_label):
		var remaining := 0
		var nearest_hp := -1
		var nearest_distance := INF
		for data in enemies:
			var enemy := _safe_node3d(data.get("node"))
			var hp := int(data.get("hp", 0))
			if hp > 0:
				remaining += 1
				if is_instance_valid(enemy) and is_instance_valid(player):
					var distance := enemy.global_position.distance_to(player.global_position)
					if distance < nearest_distance:
						nearest_distance = distance
						nearest_hp = hp
		if quest_completed:
			quest_status_label.text = "✦ МАСТЕРСТВО КОМБО ОТКРЫТО"
		elif quest_started:
			quest_status_label.text = "КУБЫ: %d / 3   ·   БЛИЖАЙШИЙ: %s HP" % [remaining, str(nearest_hp) if nearest_hp >= 0 else "—"]
		else:
			quest_status_label.text = "Исследуй древний путь"
	if is_instance_valid(combo_status_label) and combo_window_timer <= 0.0:
		combo_status_label.text = "КОМБО"
	if is_instance_valid(quest_journal_button):
		quest_journal_button.text = "▤  ЗАДАНИЯ" + ("  ✓" if quest_completed else ("  •" if quest_started else ""))
	if is_instance_valid(quest_journal_panel):
		_refresh_quest_journal()

func _build_hud() -> void:
	hud_layer = CanvasLayer.new()
	hud_layer.layer = 5
	add_child(hud_layer)
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_layer.add_child(root)

	var status_panel := PanelContainer.new()
	status_panel.position = Vector2(18.0, 16.0)
	status_panel.custom_minimum_size = Vector2(252.0, 70.0)
	var status_style := StyleBoxFlat.new()
	status_style.bg_color = Color(0.025, 0.045, 0.085, 0.78)
	status_style.border_color = Color(0.36, 0.72, 0.92, 0.78)
	status_style.set_border_width_all(1)
	status_style.set_corner_radius_all(12)
	status_panel.add_theme_stylebox_override("panel", status_style)
	root.add_child(status_panel)
	var status_column := VBoxContainer.new()
	status_column.add_theme_constant_override("separation", 4)
	status_panel.add_child(status_column)
	health_value_label = Label.new()
	health_value_label.add_theme_font_size_override("font_size", 14)
	health_value_label.add_theme_color_override("font_color", Color(0.93, 0.97, 1.0))
	status_column.add_child(health_value_label)
	health_bar = ProgressBar.new()
	health_bar.custom_minimum_size = Vector2(220.0, 13.0)
	health_bar.max_value = PLAYER_MAX_HP
	health_bar.value = player_hp
	health_bar.show_percentage = false
	status_column.add_child(health_bar)

	quest_status_label = Label.new()
	quest_status_label.position = Vector2(22.0, 154.0)
	quest_status_label.add_theme_font_size_override("font_size", 14)
	quest_status_label.add_theme_color_override("font_color", Color(0.77, 0.91, 1.0))
	root.add_child(quest_status_label)

	combo_status_label = Label.new()
	combo_status_label.anchor_left = 0.5
	combo_status_label.anchor_right = 0.5
	combo_status_label.offset_left = -105.0
	combo_status_label.offset_right = 105.0
	combo_status_label.offset_top = 20.0
	combo_status_label.offset_bottom = 52.0
	combo_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	combo_status_label.add_theme_font_size_override("font_size", 17)
	combo_status_label.add_theme_color_override("font_color", Color(0.62, 0.88, 1.0))
	root.add_child(combo_status_label)

	combat_message_label = Label.new()
	combat_message_label.anchor_left = 0.5
	combat_message_label.anchor_right = 0.5
	combat_message_label.offset_left = -220.0
	combat_message_label.offset_right = 220.0
	combat_message_label.offset_top = 62.0
	combat_message_label.offset_bottom = 96.0
	combat_message_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	combat_message_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	combat_message_label.add_theme_font_size_override("font_size", 15)
	combat_message_label.add_theme_color_override("font_color", Color(1.0, 0.91, 0.70))
	combat_message_label.visible = false
	root.add_child(combat_message_label)

	joystick = Control.new()
	joystick.name = "VirtualJoystick"
	joystick.set_script(load("res://Scripts/virtual_joystick.gd"))
	joystick.anchor_left = 0.0
	joystick.anchor_right = 0.5
	joystick.anchor_top = 0.0
	joystick.anchor_bottom = 1.0
	joystick.offset_left = 0
	joystick.offset_right = 0
	joystick.offset_top = 0
	joystick.offset_bottom = 0
	joystick.z_index = 10
	root.add_child(joystick)

	attack_button = _make_button("УДАР КЛИНКОМ")
	attack_button.custom_minimum_size = Vector2(146.0, 82.0)
	attack_button.anchor_left = 1.0
	attack_button.anchor_right = 1.0
	attack_button.anchor_top = 1.0
	attack_button.anchor_bottom = 1.0
	attack_button.offset_left = -170.0
	attack_button.offset_right = -20.0
	attack_button.offset_top = -112.0
	attack_button.offset_bottom = -26.0
	attack_button.add_theme_font_size_override("font_size", 17)
	_style_action_button(attack_button, true)
	attack_button.pressed.connect(_player_attack)
	root.add_child(attack_button)

	dodge_button = _make_button("РЫВОК")
	dodge_button.custom_minimum_size = Vector2(126.0, 66.0)
	dodge_button.anchor_left = 1.0
	dodge_button.anchor_right = 1.0
	dodge_button.anchor_top = 1.0
	dodge_button.anchor_bottom = 1.0
	dodge_button.offset_left = -158.0
	dodge_button.offset_right = -28.0
	dodge_button.offset_top = -192.0
	dodge_button.offset_bottom = -126.0
	dodge_button.add_theme_font_size_override("font_size", 15)
	_style_action_button(dodge_button, false)
	dodge_button.pressed.connect(_begin_dodge)
	root.add_child(dodge_button)

	quest_journal_button = _make_button("▤  ЗАДАНИЯ")
	quest_journal_button.name = "QuestJournalButton"
	quest_journal_button.position = Vector2(18.0, 98.0)
	quest_journal_button.custom_minimum_size = Vector2(190.0, 46.0)
	quest_journal_button.add_theme_font_size_override("font_size", 16)
	_style_action_button(quest_journal_button, true)
	quest_journal_button.pressed.connect(_open_quest_journal)
	root.add_child(quest_journal_button)

	var pause_button := _make_button("Ⅱ")
	pause_button.custom_minimum_size = Vector2(58.0, 58.0)
	pause_button.anchor_left = 1.0
	pause_button.anchor_right = 1.0
	pause_button.anchor_top = 0.0
	pause_button.anchor_bottom = 0.0
	pause_button.offset_left = -76.0
	pause_button.offset_right = -18.0
	pause_button.offset_top = 18.0
	pause_button.offset_bottom = 76.0
	pause_button.pressed.connect(_open_pause_menu)
	_style_action_button(pause_button, false)
	root.add_child(pause_button)
	if _is_pc_build():
		joystick.hide()
		attack_button.hide()
		dodge_button.hide()
		pause_button.hide()
		var controls_hint := Label.new()
		controls_hint.text = "WASD — движение   •   Мышь — обзор   •   SPACE — рывок   •   ESC / P — пауза   •   F11 — полный экран   •   CTRL — курсор"
		controls_hint.anchor_left = 0.5
		controls_hint.anchor_right = 0.5
		controls_hint.anchor_top = 1.0
		controls_hint.anchor_bottom = 1.0
		controls_hint.offset_left = -390.0
		controls_hint.offset_right = 390.0
		controls_hint.offset_top = -34.0
		controls_hint.offset_bottom = -8.0
		controls_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		controls_hint.add_theme_font_size_override("font_size", 12)
		controls_hint.add_theme_color_override("font_color", Color(0.91, 0.94, 1.0, 0.82))
		root.add_child(controls_hint)
	_build_quest_journal(root)
	_refresh_combat_ui()

func _build_quest_journal(root: Control) -> void:
	quest_journal_panel = PanelContainer.new()
	quest_journal_panel.name = "QuestJournalPanel"
	quest_journal_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	quest_journal_panel.offset_left = 52.0
	quest_journal_panel.offset_right = -52.0
	quest_journal_panel.offset_top = 42.0
	quest_journal_panel.offset_bottom = -42.0
	quest_journal_panel.visible = false
	quest_journal_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	quest_journal_panel.z_index = 30
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.025, 0.035, 0.055, 0.97)
	panel_style.border_color = Color(0.72, 0.59, 0.35, 0.96)
	panel_style.set_border_width_all(2)
	panel_style.set_corner_radius_all(8)
	panel_style.content_margin_left = 20.0
	panel_style.content_margin_right = 20.0
	panel_style.content_margin_top = 18.0
	panel_style.content_margin_bottom = 18.0
	quest_journal_panel.add_theme_stylebox_override("panel", panel_style)
	root.add_child(quest_journal_panel)

	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 14)
	quest_journal_panel.add_child(layout)
	var header := HBoxContainer.new()
	layout.add_child(header)
	var journal_heading := Label.new()
	journal_heading.text = "ЖУРНАЛ ПУТЕШЕСТВЕННИКА"
	journal_heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	journal_heading.add_theme_font_size_override("font_size", 23)
	journal_heading.add_theme_color_override("font_color", Color(0.91, 0.82, 0.62))
	header.add_child(journal_heading)
	var close := Button.new()
	close.text = "✕"
	close.custom_minimum_size = Vector2(44, 40)
	close.pressed.connect(_close_quest_journal)
	header.add_child(close)
	layout.add_child(HSeparator.new())

	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 18)
	layout.add_child(body)
	var left_panel := PanelContainer.new()
	left_panel.custom_minimum_size = Vector2(260, 0)
	var left_style := StyleBoxFlat.new()
	left_style.bg_color = Color(0.055, 0.065, 0.085, 0.96)
	left_style.border_color = Color(0.32, 0.36, 0.40, 0.8)
	left_style.set_border_width_all(1)
	left_style.set_corner_radius_all(5)
	left_panel.add_theme_stylebox_override("panel", left_style)
	body.add_child(left_panel)
	var left_content := VBoxContainer.new()
	left_content.add_theme_constant_override("separation", 12)
	left_panel.add_child(left_content)
	var category := Label.new()
	category.text = "СЮЖЕТНЫЕ ЗАДАНИЯ"
	category.add_theme_font_size_override("font_size", 14)
	category.add_theme_color_override("font_color", Color(0.77, 0.69, 0.53))
	left_content.add_child(category)
	var quest_row := Button.new()
	quest_row.text = "✦  Пробуждение древних"
	quest_row.custom_minimum_size = Vector2(0, 62)
	quest_row.alignment = HORIZONTAL_ALIGNMENT_LEFT
	quest_row.add_theme_font_size_override("font_size", 15)
	quest_row.pressed.connect(_refresh_quest_journal)
	left_content.add_child(quest_row)
	var left_hint := Label.new()
	left_hint.text = "Текущая глава\nПуть клинка"
	left_hint.add_theme_color_override("font_color", Color(0.68, 0.70, 0.73))
	left_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	left_content.add_child(left_hint)

	var detail := VBoxContainer.new()
	detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail.add_theme_constant_override("separation", 10)
	body.add_child(detail)
	quest_title_label = Label.new()
	quest_title_label.add_theme_font_size_override("font_size", 24)
	quest_title_label.add_theme_color_override("font_color", Color(0.94, 0.85, 0.68))
	detail.add_child(quest_title_label)
	quest_detail_status = Label.new()
	quest_detail_status.add_theme_font_size_override("font_size", 13)
	quest_detail_status.add_theme_color_override("font_color", Color(0.72, 0.82, 0.91))
	detail.add_child(quest_detail_status)
	quest_description_label = Label.new()
	quest_description_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	quest_description_label.custom_minimum_size = Vector2(0, 74)
	quest_description_label.add_theme_font_size_override("font_size", 15)
	detail.add_child(quest_description_label)
	var objective_heading := Label.new()
	objective_heading.text = "ЦЕЛИ ЗАДАНИЯ"
	objective_heading.add_theme_font_size_override("font_size", 14)
	objective_heading.add_theme_color_override("font_color", Color(0.83, 0.74, 0.55))
	detail.add_child(objective_heading)
	quest_objective_label = Label.new()
	quest_objective_label.add_theme_font_size_override("font_size", 15)
	detail.add_child(quest_objective_label)
	quest_progress_bar = ProgressBar.new()
	quest_progress_bar.custom_minimum_size = Vector2(0, 14)
	quest_progress_bar.max_value = 3
	quest_progress_bar.show_percentage = false
	detail.add_child(quest_progress_bar)
	var reward_heading := Label.new()
	reward_heading.text = "НАГРАДА ЗА ВЫПОЛНЕНИЕ"
	reward_heading.add_theme_font_size_override("font_size", 14)
	reward_heading.add_theme_color_override("font_color", Color(0.83, 0.74, 0.55))
	detail.add_child(reward_heading)
	quest_reward_label = Label.new()
	quest_reward_label.add_theme_font_size_override("font_size", 15)
	quest_reward_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail.add_child(quest_reward_label)
	quest_inventory_label = Label.new()
	quest_inventory_label.add_theme_color_override("font_color", Color(0.72, 0.82, 0.88))
	quest_inventory_label.add_theme_font_size_override("font_size", 13)
	detail.add_child(quest_inventory_label)
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	detail.add_child(spacer)
	var footer := HBoxContainer.new()
	detail.add_child(footer)
	quest_account_label = Label.new()
	quest_account_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	quest_account_label.add_theme_color_override("font_color", Color(0.85, 0.79, 0.66))
	footer.add_child(quest_account_label)
	quest_accept_button = Button.new()
	quest_accept_button.custom_minimum_size = Vector2(220, 48)
	quest_accept_button.pressed.connect(_accept_first_quest)
	footer.add_child(quest_accept_button)
	_refresh_quest_journal()

func _open_quest_journal() -> void:
	if not is_instance_valid(quest_journal_panel):
		return
	_cursor_was_captured_before_journal = _is_pc_build() and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	quest_journal_panel.visible = true
	quest_journal_open = true
	if _is_pc_build():
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_refresh_quest_journal()

func _close_quest_journal() -> void:
	if is_instance_valid(quest_journal_panel):
		quest_journal_panel.visible = false
	quest_journal_open = false
	if _cursor_was_captured_before_journal and _is_pc_build():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_cursor_was_captured_before_journal = false

func _refresh_quest_journal() -> void:
	if not is_instance_valid(quest_title_label):
		return
	quest_title_label.text = "Пробуждение древних"
	quest_description_label.text = "У древнего пути пробудились три хранителя. Исследуй поляну, одолей существ и открой мастерство клинка."
	quest_progress_bar.max_value = 3
	quest_progress_bar.value = quest_kills
	if quest_completed:
		quest_detail_status.text = "ЗАВЕРШЕНО  ·  НАГРАДА ВЫДАНА АВТОМАТИЧЕСКИ"
		quest_objective_label.text = "✓ Побеждено хранителей: 3 / 3"
		quest_accept_button.text = "ЗАДАНИЕ ВЫПОЛНЕНО"
		quest_accept_button.disabled = true
	elif quest_started:
		quest_detail_status.text = "АКТИВНОЕ ЗАДАНИЕ"
		quest_objective_label.text = "Победить хранителей: %d / 3" % quest_kills
		quest_accept_button.text = "ЗАДАНИЕ ПРИНЯТО"
		quest_accept_button.disabled = true
	else:
		quest_detail_status.text = "НОВОЕ СЮЖЕТНОЕ ЗАДАНИЕ"
		quest_objective_label.text = "Победить хранителей: 0 / 3"
		quest_accept_button.text = "ПРИНЯТЬ ЗАДАНИЕ"
		quest_accept_button.disabled = false
	quest_reward_label.text = "150 опыта приключений\n100 золотых монет\nПечать странника ×1"
	quest_inventory_label.text = "В сумке: Печать странника ×%d" % int(player_inventory.get("wanderer_seal", 0))
	quest_account_label.text = "ОПЫТ %d     МОНЕТЫ %d" % [player_adventure_xp, player_gold]

func _accept_first_quest() -> void:
	if quest_started or quest_completed:
		return
	_start_first_quest()
	_refresh_quest_journal()
	_close_quest_journal()

func _load_game_progress() -> void:
	var config := ConfigFile.new()
	if config.load(SAVE_PROGRESS_PATH) != OK:
		return
	player_gold = int(config.get_value("player", "gold", 0))
	player_adventure_xp = int(config.get_value("player", "adventure_xp", 0))
	quest_completed = bool(config.get_value("quests", "first_completed", false))
	quest_reward_given = bool(config.get_value("quests", "first_reward_given", quest_completed))
	if config.has_section("inventory"):
		for key in config.get_section_keys("inventory"):
			player_inventory[key] = int(config.get_value("inventory", key, 0))
	if quest_completed:
		quest_started = false
		quest_kills = 3
		player_damage = 32
		player_style = "Мастерство комбо"

func _save_game_progress() -> void:
	var config := ConfigFile.new()
	config.set_value("player", "gold", player_gold)
	config.set_value("player", "adventure_xp", player_adventure_xp)
	config.set_value("quests", "first_completed", quest_completed)
	config.set_value("quests", "first_reward_given", quest_reward_given)
	for key in player_inventory.keys():
		config.set_value("inventory", str(key), int(player_inventory[key]))
	var error_code := config.save(SAVE_PROGRESS_PATH)
	if error_code != OK:
		push_warning("Could not save player progress: %s" % error_string(error_code))

func _grant_quest_rewards() -> void:
	if quest_reward_given:
		return
	player_gold += 100
	player_adventure_xp += 150
	player_inventory["wanderer_seal"] = int(player_inventory.get("wanderer_seal", 0)) + 1
	quest_reward_given = true
	_save_game_progress()
	_refresh_quest_journal()
	_show_message("Награда получена: +150 опыта, +100 монет, Печать странника ×1")

func _style_action_button(button: Button, primary: bool) -> void:
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_color_override("font_color", Color(0.96, 0.98, 1.0))
	button.add_theme_color_override("font_hover_color", Color.WHITE)
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.08, 0.25, 0.38, 0.94) if primary else Color(0.04, 0.09, 0.16, 0.88)
	normal.border_color = Color(0.36, 0.83, 1.0, 0.96) if primary else Color(0.58, 0.72, 0.88, 0.84)
	normal.set_border_width_all(2)
	normal.set_corner_radius_all(18)
	normal.content_margin_left = 10.0
	normal.content_margin_right = 10.0
	normal.content_margin_top = 8.0
	normal.content_margin_bottom = 8.0
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = hover.bg_color.lightened(0.18)
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = pressed.bg_color.darkened(0.25)
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", pressed)
	button.add_theme_stylebox_override("focus", hover)

func _make_button(label_text: String) -> Button:
	var button := Button.new()
	button.text = label_text
	button.custom_minimum_size = Vector2(150.0, 68.0)
	button.add_theme_font_size_override("font_size", 19)
	button.button_down.connect(_play_ui_sound.bind("click"))
	return button

func _toggle_fullscreen() -> void:
	if not _is_pc_build() or DisplayServer.get_name() == "headless":
		return
	var current_mode := DisplayServer.window_get_mode()
	if current_mode == DisplayServer.WINDOW_MODE_FULLSCREEN or current_mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN:
		DisplayServer.window_set_mode(_windowed_mode_before_fullscreen)
	else:
		_windowed_mode_before_fullscreen = current_mode
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)

func _open_pause_menu() -> void:
	if is_instance_valid(_pause_menu_layer):
		return
	_play_ui_sound("back")
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().paused = true

	_pause_menu_layer = CanvasLayer.new()
	_pause_menu_layer.name = "PauseMenuLayer"
	_pause_menu_layer.layer = 30
	_pause_menu_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_pause_menu_layer)

	var root := Control.new()
	root.name = "PauseMenuController"
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.process_mode = Node.PROCESS_MODE_ALWAYS
	root.set_script(load("res://Scripts/pause_menu_controller.gd"))
	root.escape_pressed.connect(_close_pause_menu)
	root.fullscreen_pressed.connect(_toggle_fullscreen)
	_pause_menu_layer.add_child(root)

	var dim := ColorRect.new()
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.012, 0.018, 0.035, 0.78)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(dim)

	var panel := PanelContainer.new()
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.anchor_top = 0.5
	panel.anchor_bottom = 0.5
	panel.offset_left = -205.0
	panel.offset_right = 205.0
	panel.offset_top = -215.0
	panel.offset_bottom = 215.0
	panel.custom_minimum_size = Vector2(410.0, 430.0)
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.035, 0.045, 0.075, 0.97)
	panel_style.border_color = Color(0.68, 0.55, 0.38, 0.86)
	panel_style.set_border_width_all(1)
	panel_style.set_corner_radius_all(10)
	panel_style.set_content_margin_all(28.0)
	panel.add_theme_stylebox_override("panel", panel_style)
	root.add_child(panel)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 13)
	panel.add_child(column)

	var title := Label.new()
	title.text = "ПАУЗА"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 30)
	title.add_theme_color_override("font_color", Color(0.96, 0.86, 0.69))
	column.add_child(title)

	var subtitle := Label.new()
	subtitle.text = "ПУТЕШЕСТВИЕ ПРИОСТАНОВЛЕНО"
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.add_theme_font_size_override("font_size", 11)
	subtitle.add_theme_color_override("font_color", Color(0.65, 0.75, 0.88, 0.9))
	column.add_child(subtitle)

	var separator := ColorRect.new()
	separator.custom_minimum_size = Vector2(0.0, 1.0)
	separator.color = Color(0.68, 0.55, 0.38, 0.55)
	column.add_child(separator)

	var continue_button := _make_button("ПРОДОЛЖИТЬ")
	continue_button.custom_minimum_size = Vector2(0.0, 54.0)
	_style_action_button(continue_button, true)
	continue_button.pressed.connect(_close_pause_menu)
	_wire_menu_button_animation(continue_button)
	column.add_child(continue_button)

	var title_button := _make_button("В ГЛАВНОЕ МЕНЮ")
	title_button.custom_minimum_size = Vector2(0.0, 54.0)
	_style_action_button(title_button, false)
	title_button.pressed.connect(_return_to_main_menu_from_pause)
	_wire_menu_button_animation(title_button)
	column.add_child(title_button)

	var quit_button := _make_button("ВЫЙТИ ИЗ ИГРЫ")
	quit_button.custom_minimum_size = Vector2(0.0, 54.0)
	_style_action_button(quit_button, false)
	quit_button.pressed.connect(_exit_game)
	_wire_menu_button_animation(quit_button)
	column.add_child(quit_button)

	var hint := Label.new()
	hint.text = "ESC — продолжить     F11 — полный экран"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 11)
	hint.add_theme_color_override("font_color", Color(0.67, 0.73, 0.82, 0.78))
	column.add_child(hint)

func _close_pause_menu() -> void:
	get_tree().paused = false
	if is_instance_valid(_pause_menu_layer):
		_pause_menu_layer.queue_free()
	_pause_menu_layer = null
	if started and _is_pc_build():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _return_to_main_menu_from_pause() -> void:
	get_tree().paused = false
	if is_instance_valid(_pause_menu_layer):
		_pause_menu_layer.queue_free()
	_pause_menu_layer = null
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().reload_current_scene()

func _show_message(message: String) -> void:
	if is_instance_valid(combat_message_label):
		combat_message_label.text = message
		combat_message_label.visible = true
		_combat_message_timer = 2.35
	else:
		push_warning(message)

func _add_terrain_and_path() -> void:
	var ground := StaticBody3D.new()
	ground.name = "TerrainCollision"
	var ground_shape := BoxShape3D.new()
	ground_shape.size = Vector3(70.0, 0.55, 70.0)
	var ground_collider := CollisionShape3D.new()
	ground_collider.shape = ground_shape
	ground_collider.position.y = -0.28
	ground.add_child(ground_collider)
	add_child(ground)
	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(70.0, 70.0)
	floor_mesh.mesh = plane
	floor_mesh.position.y = -0.005
	var grass_shader := Shader.new()
	grass_shader.code = """
shader_type spatial;
void fragment() {
 vec2 p = UV * 70.0;
 float n = fract(sin(dot(floor(p * 0.43), vec2(127.1,311.7))) * 43758.5453);
 float fleck = smoothstep(0.68, 0.98, fract(sin(dot(floor(p*2.7),vec2(23.4,91.7)))*15731.743));
 ALBEDO = mix(vec3(0.12,0.22,0.12),vec3(0.19,0.29,0.15),n*0.55)+vec3(0.035,0.045,0.018)*fleck;
 ROUGHNESS = 0.96;
}
"""
	var grass_material := ShaderMaterial.new()
	grass_material.shader = grass_shader
	floor_mesh.material_override = grass_material
	add_child(floor_mesh)
	var path_scene: PackedScene = null
	var optional_path_model := "res://Assets/World/MedievalDirtPathTile.glb"
	if ResourceLoader.exists(optional_path_model):
		path_scene = load(optional_path_model) as PackedScene
	if path_scene != null:
		for i in range(7):
			var tile := path_scene.instantiate() as Node3D
			tile.position = Vector3(sin(float(i)*0.35)*0.55,0.0,7.0-float(i)*4.0)
			tile.rotation.y = sin(float(i)*0.35)*0.10
			_set_geometry_visibility(tile,1.0,34.0)
			add_child(tile)
	else:
		var road := MeshInstance3D.new()
		road.name = "WindingAncientRoad"
		var mesh := ArrayMesh.new()
		var vertices := PackedVector3Array()
		var uvs := PackedVector2Array()
		var indices := PackedInt32Array()
		for i in range(49):
			var z := 9.0 - float(i)*0.58
			var bend := sin(float(i)*0.13)*1.2
			var width := 2.0 + sin(float(i)*0.31)*0.22
			vertices.append(Vector3(bend-width,0.025,z))
			vertices.append(Vector3(bend+width,0.025,z))
			uvs.append(Vector2(0,float(i)*0.18))
			uvs.append(Vector2(1,float(i)*0.18))
			if i < 48:
				var k := i*2
				indices.append_array(PackedInt32Array([k,k+1,k+2,k+1,k+3,k+2]))
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = vertices
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		arrays[Mesh.ARRAY_INDEX] = indices
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
		road.mesh = mesh
		var dirt_shader := Shader.new()
		dirt_shader.code = """
	shader_type spatial;
	render_mode unshaded;
	void fragment(){
	 float grain=fract(sin(dot(floor(UV*vec2(34.0,190.0)),vec2(12.9898,78.233)))*43758.5453);
	 ALBEDO=mix(vec3(0.27,0.20,0.14),vec3(0.42,0.31,0.20),grain*0.75);
	 ROUGHNESS=1.0;
	}
	"""
		var dirt_material := ShaderMaterial.new()
		dirt_material.shader = dirt_shader
		road.material_override = dirt_material
		add_child(road)
	
	var road_body := StaticBody3D.new()
	road_body.name = "RoadCollision"
	var road_shape := BoxShape3D.new()
	road_shape.size = Vector3(4.4,0.18,28.0)
	var road_collider := CollisionShape3D.new()
	road_collider.shape = road_shape
	road_collider.position = Vector3(0,-0.01,-5.0)
	road_body.add_child(road_collider)
	add_child(road_body)
	_add_grass_detail()

func _add_grass_detail() -> void:
	var blade := ArrayMesh.new()
	var vertices := PackedVector3Array([
		Vector3(-0.055,0.0,0.0),Vector3(0.055,0.0,0.0),Vector3(0.0,0.38,0.0),
		Vector3(0.0,0.0,-0.055),Vector3(0.0,0.0,0.055),Vector3(0.0,0.31,0.0),
		Vector3(-0.04,0.0,-0.04),Vector3(0.04,0.0,0.04),Vector3(0.0,0.28,0.0)
	])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	blade.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	var grass_shader := Shader.new()
	grass_shader.code = """
shader_type spatial;
render_mode unshaded, cull_disabled;
uniform bool sway_enabled = true;
void vertex() {
 if (sway_enabled) {
  float phase = TIME * 1.45 + MODEL_MATRIX[3].x * 0.73 + MODEL_MATRIX[3].z * 0.61;
  VERTEX.x += sin(phase) * 0.075 * VERTEX.y;
  VERTEX.z += cos(phase * 0.83) * 0.045 * VERTEX.y;
 }
}
void fragment() { ALBEDO = vec3(0.23, 0.38, 0.19); ROUGHNESS = 1.0; }
"""
	_grass_sway_material = ShaderMaterial.new()
	_grass_sway_material.shader = grass_shader
	_grass_sway_material.set_shader_parameter("sway_enabled", _sway_grass_enabled)
	var rng := RandomNumberGenerator.new()
	rng.seed = 612903
	var count := 740 if _is_pc_build() else (620 if _quality_profile_name == "performance" else (1150 if _quality_profile_name == "balanced" else 1750))
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = blade
	batch.instance_count = count
	var placed := 0
	var attempts := 0
	while placed < count and attempts < count * 3:
		attempts += 1
		var x := rng.randf_range(-32.0,32.0)
		var z := rng.randf_range(-31.0,31.0)
		if absf(x - sin((9.0-z)*0.22)*1.2) < 2.5 and z < 10.0 and z > -20.0:
			continue
		var scale_value := rng.randf_range(0.7,1.35)
		var basis := Basis(Vector3.UP,rng.randf_range(0.0,TAU)).scaled(Vector3(scale_value,scale_value,scale_value))
		batch.set_instance_transform(placed,Transform3D(basis,Vector3(x,0.0,z)))
		placed += 1
	batch.instance_count = placed
	var grass_node := MultiMeshInstance3D.new()
	grass_node.name = "DenseIndividualGrassTufts"
	grass_node.multimesh = batch
	grass_node.material_override = _grass_sway_material
	grass_node.visibility_range_end = 34.0
	add_child(grass_node)

func _add_polyhaven_models() -> bool:
	var tree_scenes: Array[PackedScene] = []
	var foliage_scenes: Array[PackedScene] = []
	var rock_scenes: Array[PackedScene] = []

	# Load the bundled Quaternius models first. Poly Haven is optional and must
	# never prevent the primary stylized environment assets from loading.
	var stylized_manifest_path := "res://Assets/StylizedTrees/tree_manifest.json"
	if FileAccess.file_exists(stylized_manifest_path):
		var stylized_file := FileAccess.open(stylized_manifest_path, FileAccess.READ)
		if stylized_file != null:
			var stylized_data: Variant = JSON.parse_string(stylized_file.get_as_text())
			if stylized_data is Dictionary:
				for model_path in stylized_data.get("trees", []):
					var tree_scene := load(str(model_path)) as PackedScene
					if tree_scene != null:
						tree_scenes.append(tree_scene)
				for model_path in stylized_data.get("foliage", []):
					var foliage_scene := load(str(model_path)) as PackedScene
					if foliage_scene != null:
						foliage_scenes.append(foliage_scene)

	# Poly Haven assets are an optional supplement (primarily for rocks).
	var manifest_path := "res://Assets/PolyHaven/asset_manifest.json"
	if FileAccess.file_exists(manifest_path):
		var file := FileAccess.open(manifest_path, FileAccess.READ)
		if file != null:
			var parsed: Variant = JSON.parse_string(file.get_as_text())
			if parsed is Dictionary and parsed.get("assets", null) is Array:
				for asset in parsed["assets"]:
					if not asset is Dictionary or not asset.has("model"):
						continue
					var packed := load(str(asset["model"])) as PackedScene
					if packed == null:
						continue
					var role := str(asset.get("role", ""))
					if role == "tree" and tree_scenes.is_empty():
						tree_scenes.append(packed)
					elif role == "rock":
						rock_scenes.append(packed)
					elif role == "plant" and foliage_scenes.is_empty():
						foliage_scenes.append(packed)

	if tree_scenes.is_empty():
		push_warning("No imported tree models were found; the forest will use the lightweight fallback.")
		return false

	var rng := RandomNumberGenerator.new()
	rng.seed = 87123
	var tree_count := 30 if _is_pc_build() else (18 if _quality_profile_name == "performance" else (30 if _quality_profile_name == "balanced" else 42))
	for i in range(tree_count):
		var x := rng.randf_range(-30.0, 30.0)
		var z := rng.randf_range(-29.0, 23.0)
		for attempt in range(12):
			if not (absf(x) < 4.7 and z < 7.0 and z > -20.0):
				break
			x = rng.randf_range(-30.0, 30.0)
			z = rng.randf_range(-29.0, 23.0)
		var instance := tree_scenes[rng.randi_range(0, tree_scenes.size() - 1)].instantiate()
		instance.position = Vector3(x, 0.0, z)
		instance.rotation.y = rng.randf_range(0.0, TAU)
		instance.scale = Vector3.ONE * rng.randf_range(0.72, 1.16)
		_add_world_instance(instance, LOD_FAR_DISTANCE, "tree")
		await get_tree().process_frame

	if not foliage_scenes.is_empty():
		var foliage_count := 115 if _is_pc_build() else (80 if _quality_profile_name == "performance" else (130 if _quality_profile_name == "balanced" else 190))
		for i in range(foliage_count):
			var x := rng.randf_range(-31.0, 31.0)
			var z := rng.randf_range(-29.0, 23.0)
			for attempt in range(12):
				if not (absf(x) < 3.5 and z < 7.0 and z > -20.0):
					break
				x = rng.randf_range(-31.0, 31.0)
				z = rng.randf_range(-29.0, 23.0)
			var plant := foliage_scenes[rng.randi_range(0, foliage_scenes.size() - 1)].instantiate()
			plant.position = Vector3(x, 0.0, z)
			plant.rotation.y = rng.randf_range(0.0, TAU)
			plant.scale = Vector3.ONE * rng.randf_range(0.62, 1.28)
			_add_world_instance(plant, 25.0, "foliage")
			await get_tree().process_frame

	if not rock_scenes.is_empty():
		for i in range(7 if _is_pc_build() else 5):
			var rock := rock_scenes[rng.randi_range(0, rock_scenes.size() - 1)].instantiate()
			rock.position = Vector3(rng.randf_range(-28.0, 28.0), 0.0, rng.randf_range(-26.0, 23.0))
			rock.rotation.y = rng.randf_range(0.0, TAU)
			rock.scale = Vector3.ONE * rng.randf_range(0.62, 1.3)
			_add_world_instance(rock, 30.0, "rock")
			await get_tree().process_frame

	print("STYLIZED_ASSETS_READY tree_variants=%d foliage_variants=%d rock_models=%d" % [tree_scenes.size(), foliage_scenes.size(), rock_scenes.size()])
	return true

func _add_world_instance(instance: Node3D, visible_distance: float, lod_type: String) -> void:
	# Imported trees and rocks receive simple physics proxies; foliage remains decorative.
	var near_distance := 13.0 if lod_type == "foliage" else LOD_NEAR_DISTANCE
	# Keep imported tree meshes and their downloaded materials visible at every
	# distance. The old primitive sphere/cylinder proxy caused obvious pop-outs.
	var detailed_tree_distance := visible_distance if lod_type == "tree" else near_distance
	_set_geometry_visibility(instance, 1.5, detailed_tree_distance)
	if lod_type == "tree" or lod_type == "rock":
		var hit_body := StaticBody3D.new()
		var hit_shape := CollisionShape3D.new()
		if lod_type == "tree":
			var trunk_shape := CylinderShape3D.new()
			trunk_shape.radius = 0.48
			trunk_shape.height = 2.8
			hit_shape.shape = trunk_shape
			hit_shape.position.y = 1.35
		else:
			var rock_shape := SphereShape3D.new()
			rock_shape.radius = 0.8
			hit_shape.shape = rock_shape
			hit_shape.position.y = 0.55
		hit_body.add_child(hit_shape)
		instance.add_child(hit_body)
	add_child(instance)
	if lod_type == "tree" or lod_type == "foliage":
		_sway_nodes.append({"node": instance, "origin": instance.rotation, "phase": float(_sway_nodes.size()) * 1.71, "kind": lod_type})
	if lod_type != "tree":
		var lod := _make_mobile_lod_proxy(lod_type)
		lod.transform = instance.transform
		_set_geometry_visibility(lod, near_distance, visible_distance)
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
	if lod_type == "foliage":
		var foliage := MeshInstance3D.new()
		var foliage_mesh := SphereMesh.new()
		foliage_mesh.radial_segments = 5
		foliage_mesh.rings = 3
		foliage_mesh.radius = 0.55
		foliage_mesh.height = 0.8
		foliage.mesh = foliage_mesh
		foliage.position.y = 0.38
		foliage.scale = Vector3(1.25, 0.72, 1.0)
		foliage.material_override = _material(Color(0.28, 0.42, 0.25))
		proxy.add_child(foliage)
	elif lod_type == "tree":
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
