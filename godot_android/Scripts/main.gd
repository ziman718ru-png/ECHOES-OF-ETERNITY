extends Node3D

# KINGDOMS — clean menu shell with a verified remote resource-pack downloader.
const CONTENT_MANIFEST_URL := "https://github.com/ziman718ru-png/ECHOES-OF-ETERNITY/releases/download/kingdoms-content/content_manifest.json"
const CONTENT_PATH := "user://downloads/KINGDOMS_CONTENT.pck"
const CONTENT_TEMP_PATH := "user://downloads/KINGDOMS_CONTENT.pck.part"
const CONTENT_BACKUP_PATH := "user://downloads/KINGDOMS_CONTENT.pck.previous"
const CONTENT_VERSION_PATH := "user://downloads/content_version.txt"
const PARALLEL_DOWNLOAD_STREAMS := 2
const DOWNLOAD_RANGE_MIN_SIZE := 8 * 1024 * 1024
const DOWNLOAD_CHUNK_RETRIES := 2
const DOWNLOAD_BUFFER_SIZE := 512 * 1024
const DOWNLOAD_CHUNK_TIMEOUT := 180.0
const DOWNLOAD_SINGLE_TIMEOUT := 600.0
const DOWNLOAD_RETRY_DELAY := 1.5
const DOWNLOAD_STALL_TIMEOUT := 45.0
const USER_SETTINGS_PATH := "user://kingdoms_settings.cfg"

var menu_layer: CanvasLayer
var menu_column: VBoxContainer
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
var loading_active := false
var _loading_tracks_file_download := false
var _loading_last_sample_bytes := 0
var _loading_last_sample_time := 0.0
var _loading_last_progress_bytes := 0
var _loading_last_progress_time := 0.0
var _loading_smoothed_speed := 0.0
var _menu_time := 0.0
var _menu_backdrop_material: ShaderMaterial
var _menu_serif_font: Font
var _menu_button_tweens: Dictionary = {}
var _master_volume := 0.85
var _resource_package_ready := false

func _ready() -> void:
	_load_user_settings()
	_build_menu()
	if "--smoke-menu" in OS.get_cmdline_user_args():
		var valid := is_instance_valid(menu_layer) and is_instance_valid(menu_column)
		valid = valid and menu_column.get_child_count() >= 8
		valid = valid and is_instance_valid(_menu_backdrop_material)
		if valid:
			print("KINGDOMS_MENU_SMOKE_TEST_OK")
			get_tree().quit(0)
		else:
			push_error("KINGDOMS_MENU_SMOKE_TEST_FAILED")
			get_tree().quit(1)
		return

	if "--smoke-world" in OS.get_cmdline_user_args():
		var world_packed := load("res://Scenes/World.tscn") as PackedScene
		if world_packed == null:
			push_error("KINGDOMS_WORLD_SMOKE_TEST_FAILED: world scene did not load")
			get_tree().quit(1)
			return
		var world_instance := world_packed.instantiate() as Node3D
		if world_instance == null:
			push_error("KINGDOMS_WORLD_SMOKE_TEST_FAILED: world root is invalid")
			get_tree().quit(1)
			return
		add_child(world_instance)
		var world_valid := bool(world_instance.get_meta("world_ready", false))
		world_valid = world_valid and float(world_instance.get_meta("world_size_m", 0.0)) == 100.0
		world_valid = world_valid and float(world_instance.get_meta("creek_patch_size_m", 0.0)) == 9.0
		world_valid = world_valid and absf(float(world_instance.get_meta("creek_center_distance_m", 0.0)) - 10.0) < 0.01
		world_valid = world_valid and world_instance.find_child("CreekWater", true, false) != null
		world_valid = world_valid and world_instance.find_child("VillageHouse", true, false) != null
		world_valid = world_valid and world_instance.find_child("House_NearLOD", true, false) != null
		world_valid = world_valid and world_instance.find_child("HouseInterior", true, false) != null
		world_valid = world_valid and world_instance.find_child("HouseDoorPivot", true, false) != null
		world_valid = world_valid and world_instance.find_child("DoorMovingCollider", true, false) != null
		world_valid = world_valid and world_instance.find_child("Bed_Single", true, false) != null
		world_valid = world_valid and world_instance.find_child("Bookshelf", true, false) != null
		world_valid = world_valid and world_instance.find_child("DownloadedMedievalHouseInterior", true, false) != null
		world_valid = world_valid and world_instance.find_child("HouseInteriorMeshCollider", true, false) != null
		world_valid = world_valid and world_instance.find_child("HouseInteriorTableHitbox", true, false) != null
		world_valid = world_valid and world_instance.find_child("HouseInteriorLeftWallHitbox", true, false) != null
		world_valid = world_valid and world_instance.find_child("HouseHitbox_LeftWall", true, false) != null
		world_valid = world_valid and world_instance.find_child("HouseHitbox_FrontLeft", true, false) != null
		world_valid = world_valid and world_instance.find_child("Tree_DetailedModel", true, false) != null
		world_valid = world_valid and world_instance.find_child("Villager", true, false) != null
		world_valid = world_valid and world_instance.find_child("VillagerAnimation", true, false) != null
		world_valid = world_valid and world_instance.find_child("Quaternius_Animated_Resident", true, false) != null
		world_valid = world_valid and bool(world_instance.get_meta("house_entry_same_world", false))
		world_valid = world_valid and bool(world_instance.get_meta("house_assets_from_internet", false))
		world_valid = world_valid and bool(world_instance.get_meta("house_interior_model_from_internet", false))
		world_valid = world_valid and bool(world_instance.get_meta("house_interior_collision_ready", false))
		world_valid = world_valid and bool(world_instance.get_meta("house_collision_ready", false))
		world_valid = world_valid and bool(world_instance.get_meta("villager_forward_facing", false))
		world_valid = world_valid and bool(world_instance.get_meta("villager_model_from_internet", false))
		world_valid = world_valid and bool(world_instance.get_meta("villager_walk_animation_loaded", false))
		world_valid = world_valid and int(world_instance.get_meta("house_lod_levels", 0)) == 1
		world_valid = world_valid and int(world_instance.get_meta("tree_far_lod_count", 0)) >= 20
		world_valid = world_valid and bool(world_instance.get_meta("house_entry_ready", false))
		world_valid = world_valid and bool(world_instance.get_meta("villager_walk_ready", false))
		world_valid = world_valid and bool(world_instance.get_meta("tree_models_keep_textures", false))
		if world_valid:
			print("KINGDOMS_WORLD_SMOKE_TEST_OK")
			get_tree().quit(0)
		else:
			push_error("KINGDOMS_WORLD_SMOKE_TEST_FAILED: world validation returned false")
			get_tree().quit(1)
		return

func _process(delta: float) -> void:
	_menu_time += delta
	if is_instance_valid(_menu_backdrop_material):
		_menu_backdrop_material.set_shader_parameter("time", _menu_time)
	if loading_active:
		_update_loading_progress()

func _make_button(caption: String) -> Button:
	var button := Button.new()
	button.text = caption
	return button

func _load_user_settings() -> void:
	var config := ConfigFile.new()
	if config.load(USER_SETTINGS_PATH) == OK:
		_master_volume = clampf(float(config.get_value("audio", "master_volume", 0.85)), 0.0, 1.0)
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(_master_volume, 0.001)))

func _save_user_settings() -> void:
	var config := ConfigFile.new()
	config.set_value("audio", "master_volume", _master_volume)
	var error_code := config.save(USER_SETTINGS_PATH)
	if error_code != OK:
		push_warning("Could not save KINGDOMS settings: %s" % error_string(error_code))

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

	float sun_breath = 0.94 + 0.06 * sin(time * 0.32);
	float sun_glow = exp(-distance(uv, vec2(0.69, 0.29)) * 5.2) * 0.28 * sun_breath;
	color += vec3(1.0, 0.49, 0.24) * sun_glow;

	vec2 cloud_uv = vec2(uv.x * 4.2 + time * 0.010, uv.y * 15.0 + 1.7 + sin(time * 0.10) * 0.025);
	vec2 high_cloud_uv = vec2(uv.x * 2.8 - time * 0.004, uv.y * 9.0 + 4.1);
	float cloud_noise = fbm(cloud_uv);
	float high_cloud_noise = fbm(high_cloud_uv);
	float cloud_band = 1.0 - smoothstep(0.20, 0.39, uv.y);
	float clouds = smoothstep(0.60, 0.79, cloud_noise) * cloud_band;
	clouds += smoothstep(0.64, 0.82, high_cloud_noise) * (1.0 - smoothstep(0.10, 0.31, uv.y)) * 0.22;
	clouds *= 0.40;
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
	float mountain_ridge = 0.440 - massif - sharp_peaks + ridge_detail + sin(time * 0.035) * 0.0015;
	float mountain_mask = smoothstep(mountain_ridge - 0.004, mountain_ridge + 0.004, uv.y);
	vec3 mountain_color = mix(vec3(0.91, 0.29, 0.31), vec3(0.65, 0.18, 0.34), smoothstep(0.24, 0.64, uv.y));
	color = mix(color, mountain_color, mountain_mask);

	float ridge_2 = 0.505 + (fbm(vec2(uv.x * 7.8, 4.4)) - 0.5) * 0.040;
	float ridge_2_mask = smoothstep(ridge_2 - 0.008, ridge_2 + 0.008, uv.y);
	color = mix(color, vec3(0.36, 0.16, 0.36), ridge_2_mask);

	float far_sway = sin(time * 0.24 + uv.x * 17.0) * 0.0015;
	float far_forest = pine_layer(uv.x + far_sway, uv.y, 45.0, 0.565, 0.030, 0.090);
	far_forest = max(far_forest, pine_layer(uv.x + 0.018, uv.y, 61.0, 0.575, 0.025, 0.070));
	color = mix(color, vec3(0.30, 0.115, 0.32), far_forest);

	float mid_sway = sin(time * 0.20 + uv.x * 13.0) * 0.0025;
	float mid_forest = pine_layer(uv.x + 0.013 + mid_sway, uv.y, 31.0, 0.785, 0.085, 0.195);
	mid_forest = max(mid_forest, pine_layer(uv.x - 0.021, uv.y, 46.0, 0.800, 0.065, 0.155));
	color = mix(color, vec3(0.105, 0.055, 0.16), mid_forest);

	float foreground_sway = sin(time * 0.18 + uv.x * 9.0) * 0.0035;
	float foreground = pine_layer(uv.x + 0.027 + foreground_sway, uv.y, 23.0, 1.04, 0.15, 0.32);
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
	top_kicker.text = "A MEDIEVAL ADVENTURE"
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
	title.text = "KINGDOMS"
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
	tagline.text = "BUILD YOUR LEGACY"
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
	footer.text = "EARLY ACCESS  •  KINGDOMS 0.1.0"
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
	_start_menu_ambient_animation(root_control, title, title_rule, tagline, column)



func _start_menu_ambient_animation(root_control: Control, title: Label, title_rule: Control, tagline: Label, column: VBoxContainer) -> void:
	# Cinematic fade-in for the complete menu.
	root_control.modulate.a = 0.0
	var intro := create_tween()
	intro.set_trans(Tween.TRANS_SINE)
	intro.set_ease(Tween.EASE_OUT)
	intro.tween_property(root_control, "modulate:a", 1.0, 1.35)

	# Slow title breathing and a soft light pulse on the underline.
	title.pivot_offset = title.size * 0.5
	title.resized.connect(func() -> void: title.pivot_offset = title.size * 0.5)
	var title_breathe := create_tween()
	title_breathe.set_loops()
	title_breathe.set_trans(Tween.TRANS_SINE)
	title_breathe.tween_property(title, "scale", Vector2(1.012, 1.012), 2.8)
	title_breathe.tween_property(title, "scale", Vector2.ONE, 2.8)

	var rule_breathe := create_tween()
	rule_breathe.set_loops()
	rule_breathe.set_trans(Tween.TRANS_SINE)
	rule_breathe.tween_property(title_rule, "modulate:a", 0.68, 2.2)
	rule_breathe.tween_property(title_rule, "modulate:a", 1.0, 2.2)

	var tagline_breathe := create_tween()
	tagline_breathe.set_loops()
	tagline_breathe.set_trans(Tween.TRANS_SINE)
	tagline_breathe.tween_property(tagline, "modulate:a", 0.78, 3.4)
	tagline_breathe.tween_property(tagline, "modulate:a", 1.0, 3.4)

	# Stagger the menu controls in gently, without shifting their layout.
	var delay := 0.32
	for child in column.get_children():
		if child is Button:
			var button := child as Button
			button.modulate.a = 0.0
			var button_intro := create_tween()
			button_intro.tween_interval(delay)
			button_intro.set_trans(Tween.TRANS_SINE)
			button_intro.set_ease(Tween.EASE_OUT)
			button_intro.tween_property(button, "modulate:a", 1.0, 0.48)
			delay += 0.13
		elif child is Label:
			var footer_label := child as Label
			if footer_label.text.begins_with("EARLY ACCESS"):
				footer_label.modulate.a = 0.0
				var footer_intro := create_tween()
				footer_intro.tween_interval(delay)
				footer_intro.set_trans(Tween.TRANS_SINE)
				footer_intro.set_ease(Tween.EASE_OUT)
				footer_intro.tween_property(footer_label, "modulate:a", 1.0, 0.55)

func _open_menu_settings() -> void:
	_play_ui_sound("back")
	var dialog := AcceptDialog.new()
	dialog.title = "НАСТРОЙКИ"
	var content := VBoxContainer.new()
	content.custom_minimum_size = Vector2(360, 0)
	content.add_theme_constant_override("separation", 14)
	var label := Label.new()
	label.text = "ГРОМКОСТЬ ИНТЕРФЕЙСА"
	content.add_child(label)
	var volume := HSlider.new()
	volume.min_value = 0.0
	volume.max_value = 1.0
	volume.step = 0.05
	volume.value = _master_volume
	volume.value_changed.connect(func(value: float) -> void:
		_master_volume = value
		AudioServer.set_bus_volume_db(0, linear_to_db(maxf(value, 0.001)))
		_save_user_settings()
	)
	content.add_child(volume)
	dialog.add_child(content)
	add_child(dialog)
	dialog.confirmed.connect(dialog.queue_free)
	dialog.canceled.connect(dialog.queue_free)
	dialog.popup_centered(Vector2i(430, 210))

func _open_credits() -> void:
	_play_ui_sound("back")
	_show_notice("О ПРОЕКТЕ И РЕСУРСАХ KINGDOMS", "KINGDOMS — средневековый мир 100 × 100 метров.\n\nПрирода: Quaternius Stylized Nature MegaKit, CC0 1.0.\nДом: Tevy Timber-Framed House, CC0 1.0.\nPBR-текстуры земли: ambientCG Grass001, CC0 1.0.\n\nВода, трава, кроны деревьев, ставни и дверь имеют плавные анимации.")

func _show_notice(title_text: String, body_text: String) -> void:
	var dialog := AcceptDialog.new()
	dialog.title = title_text
	dialog.dialog_text = body_text
	add_child(dialog)
	dialog.confirmed.connect(dialog.queue_free)
	dialog.canceled.connect(dialog.queue_free)
	dialog.popup_centered(Vector2i(520, 250))

func _exit_game() -> void:
	_play_ui_sound("back")
	get_tree().quit()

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
		loading_details_label.text = "ПОДКЛЮЧЕНИЕ К СЕРВЕРУ РЕСУРСОВ"
		loading_speed_label.text = "СКОРОСТЬ: 0,00 МБ/с"
		loading_eta_label.text = "ОСТАЛОСЬ: —"

func _safe_http_request(value: Variant) -> HTTPRequest:
	if not is_instance_valid(value):
		return null
	return value as HTTPRequest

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
		var part_path := "user://downloads/KINGDOMS_CONTENT_%s_%d.part" % [version_tag, index]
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
	if loading_active:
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
	loading_active = false
	_loading_tracks_file_download = false
	_clear_parallel_downloads(true)
	if is_instance_valid(download_request):
		download_request.cancel_request()
		download_request.queue_free()
	download_request = null
	_single_download_attempts = 0
	_set_menu_loading(false)
	if is_instance_valid(loading_bar):
		loading_bar.value = 0.0
	push_warning("KINGDOMS resource download failed: %s" % message)
	_show_notice("НЕ УДАЛОСЬ ЗАГРУЗИТЬ РЕСУРСЫ", "%s\n\nГлавное меню осталось доступным. Проверь подключение и попробуй позже." % message)



func _start_world() -> void:
	loading_active = false
	_loading_tracks_file_download = false
	_clear_parallel_downloads(true)
	if is_instance_valid(download_request):
		download_request.queue_free()
	download_request = null
	_resource_package_ready = true
	_set_menu_loading(false)

	var world_scene := load("res://Scenes/World.tscn") as PackedScene
	if world_scene == null:
		_show_notice("МИР НЕ ЗАГРУЖЕН", "Не удалось открыть сцену мира. Пакет ресурсов сохранён, главное меню доступно.")
		return

	var world_instance := world_scene.instantiate() as Node3D
	if world_instance == null:
		_show_notice("МИР НЕ ЗАГРУЖЕН", "Не удалось создать мир. Главное меню доступно.")
		return

	if is_instance_valid(menu_layer):
		menu_layer.visible = false
	add_child(world_instance)
