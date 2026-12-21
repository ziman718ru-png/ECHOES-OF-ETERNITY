extends Node3D

const WORLD_SIZE := 100.0
const WORLD_HALF := WORLD_SIZE * 0.5
const CREEK_CENTER := Vector2(0.0, -10.0)
const CREEK_PATCH_SIZE := 9.0
const HOUSE_POSITION := Vector3(23.0, 0.0, -28.0)
const HOUSE_PATH := "res://Assets/World/timber_house_lod1.glb"
const GRASS_PATH := "res://Assets/StylizedTrees/glTF/Grass_Common_Short.gltf"
const TREE_PATHS := [
    "res://Assets/StylizedTrees/glTF/CommonTree_1.gltf",
    "res://Assets/StylizedTrees/glTF/CommonTree_2.gltf",
    "res://Assets/StylizedTrees/glTF/Pine_1.gltf",
    "res://Assets/StylizedTrees/glTF/Pine_2.gltf",
    "res://Assets/StylizedTrees/glTF/CommonTree_3.gltf",
    "res://Assets/StylizedTrees/glTF/CommonTree_4.gltf",
    "res://Assets/StylizedTrees/glTF/Pine_4.gltf"
]
const PLAYER_SPEED := 5.0
const LOOK_SENSITIVITY := 0.0025
const MOBILE_LOOK_SENSITIVITY := 0.0040
const GRAVITY := 22.0

var _rng := RandomNumberGenerator.new()
var _player: CharacterBody3D
var _camera: Camera3D
var _house_instance: Node3D
var _door_node: Node3D
var _door_base_rotation := 0.0
var _door_is_open := false
var _shutters: Array[Dictionary] = []
var _world_clock := 0.0
var _interaction_label: Label
var _mobile_move := Vector2.ZERO
var _move_touch_id := -1
var _look_touch_id := -1
var _move_touch_origin := Vector2.ZERO
var _terrain_ready := false
var _creek_ready := false
var _house_ready := false
var _tree_count := 0
var _grass_count := 0


func _ready() -> void:
    _rng.seed = 14062026
    _register_controls()
    _build_environment()
    _terrain_ready = _build_ground()
    _creek_ready = _build_creek()
    _house_ready = _build_house()
    _build_forest()
    _build_grass()
    _create_player()
    _create_hud()

    var world_ready := _terrain_ready and _creek_ready and _house_ready and _tree_count >= 20 and _grass_count >= 300
    set_meta("world_ready", world_ready)
    set_meta("world_size_m", WORLD_SIZE)
    set_meta("creek_patch_size_m", CREEK_PATCH_SIZE)
    set_meta("creek_center_distance_m", CREEK_CENTER.length())
    if not world_ready:
        push_error("KINGDOMS world construction did not pass its asset checks.")


func _process(delta: float) -> void:
    _world_clock += delta
    for shutter_data in _shutters:
        var shutter_node: Node3D = shutter_data.get("node")
        if is_instance_valid(shutter_node):
            var base_rotation := float(shutter_data.get("base_rotation", 0.0))
            var phase := float(shutter_data.get("phase", 0.0))
            shutter_node.rotation.y = base_rotation + sin(_world_clock * 0.55 + phase) * 0.022

    if is_instance_valid(_interaction_label):
        _interaction_label.visible = _is_near_house()
        if _interaction_label.visible:
            _interaction_label.text = "E — открыть / закрыть дверь"
        elif OS.has_feature("mobile"):
            _interaction_label.text = "Левый палец — движение · правый — обзор"


func _physics_process(delta: float) -> void:
    if not is_instance_valid(_player):
        return

    if Input.is_action_just_pressed("interact"):
        _try_interact_with_house()

    var movement := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
    movement = (movement + _mobile_move).limit_length(1.0)
    var local_direction := Vector3(movement.x, 0.0, movement.y)
    var direction := (_player.global_transform.basis * local_direction).normalized()

    _player.velocity.x = direction.x * PLAYER_SPEED
    _player.velocity.z = direction.z * PLAYER_SPEED
    if not _player.is_on_floor():
        _player.velocity.y -= GRAVITY * delta
    else:
        _player.velocity.y = -0.08
    _player.move_and_slide()

    _player.global_position.x = clampf(_player.global_position.x, -WORLD_HALF + 1.0, WORLD_HALF - 1.0)
    _player.global_position.z = clampf(_player.global_position.z, -WORLD_HALF + 1.0, WORLD_HALF - 1.0)


func _input(event: InputEvent) -> void:
    if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
        _apply_camera_look(event.relative, LOOK_SENSITIVITY)
        return

    if event is InputEventKey and event.pressed and not event.echo:
        var key_event := event as InputEventKey
        if key_event.keycode == KEY_ESCAPE and not OS.has_feature("mobile"):
            Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED else Input.MOUSE_MODE_CAPTURED
            get_viewport().set_input_as_handled()
        elif key_event.keycode == KEY_F10:
            _return_to_menu()
            get_viewport().set_input_as_handled()

    if event is InputEventScreenTouch:
        var touch := event as InputEventScreenTouch
        var viewport_width := get_viewport().get_visible_rect().size.x
        if touch.pressed:
            if touch.position.x < viewport_width * 0.46 and _move_touch_id == -1:
                _move_touch_id = touch.index
                _move_touch_origin = touch.position
                _mobile_move = Vector2.ZERO
            elif touch.position.x >= viewport_width * 0.46 and _look_touch_id == -1:
                if touch.position.x < viewport_width - 170.0 or touch.position.y > 105.0:
                    _look_touch_id = touch.index
        else:
            if touch.index == _move_touch_id:
                _move_touch_id = -1
                _mobile_move = Vector2.ZERO
            if touch.index == _look_touch_id:
                _look_touch_id = -1
    elif event is InputEventScreenDrag:
        var drag := event as InputEventScreenDrag
        if drag.index == _move_touch_id:
            _mobile_move = ((drag.position - _move_touch_origin) / 86.0).limit_length(1.0)
        elif drag.index == _look_touch_id:
            _apply_camera_look(drag.relative, MOBILE_LOOK_SENSITIVITY)


func _register_controls() -> void:
    _register_key_action("move_forward", KEY_W)
    _register_key_action("move_back", KEY_S)
    _register_key_action("move_left", KEY_A)
    _register_key_action("move_right", KEY_D)
    _register_key_action("interact", KEY_E)


func _register_key_action(action_name: String, physical_code: int) -> void:
    if not InputMap.has_action(action_name):
        InputMap.add_action(action_name)
    var key_event := InputEventKey.new()
    key_event.physical_keycode = physical_code
    if not InputMap.action_has_event(action_name, key_event):
        InputMap.action_add_event(action_name, key_event)


func _apply_camera_look(relative: Vector2, sensitivity: float) -> void:
    if not is_instance_valid(_player) or not is_instance_valid(_camera):
        return
    _player.rotate_y(-relative.x * sensitivity)
    _camera.rotation.x = clampf(_camera.rotation.x - relative.y * sensitivity, deg_to_rad(-82.0), deg_to_rad(82.0))


func _build_environment() -> void:
    var world_environment := WorldEnvironment.new()
    world_environment.name = "WorldEnvironment"

    var environment := Environment.new()
    environment.background_mode = Environment.BG_SKY
    environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    environment.ambient_light_color = Color(0.58, 0.68, 0.62)
    environment.ambient_light_energy = 0.72
    environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC

    var sky := Sky.new()
    var sky_material := ProceduralSkyMaterial.new()
    sky_material.sky_top_color = Color(0.30, 0.52, 0.69)
    sky_material.sky_horizon_color = Color(0.79, 0.84, 0.79)
    sky_material.ground_bottom_color = Color(0.15, 0.20, 0.15)
    sky_material.ground_horizon_color = Color(0.67, 0.71, 0.62)
    sky_material.sun_angle_max = 18.0
    sky_material.sun_curve = 0.18
    sky.sky_material = sky_material
    environment.sky = sky

    environment.fog_enabled = true
    environment.fog_light_color = Color(0.67, 0.77, 0.72)
    environment.fog_density = 0.0014
    environment.fog_sky_affect = 0.22
    environment.glow_enabled = true
    environment.glow_intensity = 0.18
    environment.glow_strength = 0.55
    world_environment.environment = environment
    add_child(world_environment)

    var sun := DirectionalLight3D.new()
    sun.name = "AfternoonSun"
    sun.rotation_degrees = Vector3(-48.0, -32.0, 0.0)
    sun.light_color = Color(1.0, 0.94, 0.82)
    sun.light_energy = 1.28
    sun.shadow_enabled = true
    sun.directional_shadow_max_distance = 68.0
    sun.shadow_bias = 0.035
    add_child(sun)


func _build_ground() -> bool:
    var ground := MeshInstance3D.new()
    ground.name = "Terrain"
    var plane := PlaneMesh.new()
    plane.size = Vector2(WORLD_SIZE, WORLD_SIZE)
    plane.subdivide_width = 1
    plane.subdivide_depth = 1
    ground.mesh = plane
    ground.position.y = -0.018

    var material := StandardMaterial3D.new()
    material.albedo_texture = load("res://Assets/World/grass_color.jpg") as Texture2D
    material.normal_enabled = true
    material.normal_texture = load("res://Assets/World/grass_normal.jpg") as Texture2D
    material.normal_scale = 0.62
    material.roughness = 1.0
    material.roughness_texture = load("res://Assets/World/grass_roughness.jpg") as Texture2D
    material.ao_enabled = true
    material.ao_texture = load("res://Assets/World/grass_ao.jpg") as Texture2D
    material.ao_light_affect = 0.45
    material.uv1_scale = Vector3(58.0, 58.0, 1.0)
    material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
    material.albedo_color = Color(0.92, 1.0, 0.88)
    ground.material_override = material
    add_child(ground)

    var ground_body := StaticBody3D.new()
    ground_body.name = "GroundCollision"
    var collision := CollisionShape3D.new()
    var box := BoxShape3D.new()
    box.size = Vector3(WORLD_SIZE, 0.2, WORLD_SIZE)
    collision.shape = box
    collision.position.y = -0.1
    ground_body.add_child(collision)
    add_child(ground_body)

    return material.albedo_texture != null and material.normal_texture != null


func _build_creek() -> bool:
    var bank := MeshInstance3D.new()
    bank.name = "CreekBank"
    bank.mesh = _make_creek_ribbon(1.12, 0.002)
    var bank_material := StandardMaterial3D.new()
    bank_material.albedo_color = Color(0.31, 0.29, 0.22)
    bank_material.roughness = 0.96
    bank_material.cull_mode = BaseMaterial3D.CULL_DISABLED
    bank.material_override = bank_material
    add_child(bank)

    var water := MeshInstance3D.new()
    water.name = "CreekWater"
    water.mesh = _make_creek_ribbon(0.58, 0.038)
    water.material_override = _make_water_material()
    add_child(water)
    return bank.mesh != null and water.mesh != null


func _make_creek_ribbon(half_width: float, surface_y: float) -> ArrayMesh:
    var surface := SurfaceTool.new()
    surface.begin(Mesh.PRIMITIVE_TRIANGLES)
    var segments := 52
    for i in range(segments):
        var t0 := float(i) / float(segments)
        var t1 := float(i + 1) / float(segments)
        var z0 := -CREEK_PATCH_SIZE * 0.5 + t0 * CREEK_PATCH_SIZE
        var z1 := -CREEK_PATCH_SIZE * 0.5 + t1 * CREEK_PATCH_SIZE
        var x0 := _creek_center_x(t0)
        var x1 := _creek_center_x(t1)
        var slope0 := _creek_center_slope(t0)
        var slope1 := _creek_center_slope(t1)
        var side0 := Vector3(-CREEK_PATCH_SIZE, 0.0, slope0).normalized()
        var side1 := Vector3(-CREEK_PATCH_SIZE, 0.0, slope1).normalized()
        var center0 := Vector3(CREEK_CENTER.x + x0, surface_y, CREEK_CENTER.y + z0)
        var center1 := Vector3(CREEK_CENTER.x + x1, surface_y, CREEK_CENTER.y + z1)
        var left0 := center0 + side0 * half_width
        var right0 := center0 - side0 * half_width
        var left1 := center1 + side1 * half_width
        var right1 := center1 - side1 * half_width

        surface.set_uv(Vector2(0.0, t0))
        surface.add_vertex(left0)
        surface.set_uv(Vector2(1.0, t0))
        surface.add_vertex(right0)
        surface.set_uv(Vector2(0.0, t1))
        surface.add_vertex(left1)
        surface.set_uv(Vector2(1.0, t0))
        surface.add_vertex(right0)
        surface.set_uv(Vector2(1.0, t1))
        surface.add_vertex(right1)
        surface.set_uv(Vector2(0.0, t1))
        surface.add_vertex(left1)

    surface.generate_normals()
    return surface.commit()


func _creek_center_x(t: float) -> float:
    return sin(t * TAU * 0.72 + 0.25) * 1.15 + sin(t * TAU * 1.35 + 0.4) * 0.34


func _creek_center_slope(t: float) -> float:
    return cos(t * TAU * 0.72 + 0.25) * 1.15 * TAU * 0.72 + cos(t * TAU * 1.35 + 0.4) * 0.34 * TAU * 1.35


func _make_water_material() -> ShaderMaterial:
    var shader := Shader.new()
    shader.code = """
shader_type spatial;
render_mode cull_disabled, blend_mix, depth_draw_opaque, diffuse_burley, specular_schlick_ggx;

uniform vec3 deep_water : source_color = vec3(0.035, 0.23, 0.28);
uniform vec3 shallow_water : source_color = vec3(0.16, 0.55, 0.56);
uniform vec3 foam_color : source_color = vec3(0.72, 0.88, 0.78);

void vertex() {
    float wave_a = sin(UV.y * 42.0 - TIME * 1.85 + sin(UV.x * 8.0 + TIME) * 0.45);
    float wave_b = cos(UV.y * 67.0 - TIME * 2.45 + UV.x * 13.0);
    VERTEX.y += wave_a * 0.014 + wave_b * 0.008;
}

void fragment() {
    float wave_a = sin(UV.y * 42.0 - TIME * 1.85 + sin(UV.x * 8.0 + TIME) * 0.45);
    float wave_b = cos(UV.y * 71.0 - TIME * 2.3 + UV.x * 15.0);
    float shimmer = 0.5 + 0.5 * sin(UV.y * 31.0 - TIME * 2.6 + UV.x * 7.0);
    float edge_distance = min(UV.x, 1.0 - UV.x);
    float shore_foam = 1.0 - smoothstep(0.015, 0.13, edge_distance);
    vec3 water_color = mix(deep_water, shallow_water, 0.46 + wave_a * 0.12 + wave_b * 0.055);
    water_color += vec3(0.035, 0.065, 0.055) * shimmer * 0.30;
    ALBEDO = mix(water_color, foam_color, shore_foam * 0.34);
    ROUGHNESS = 0.16;
    METALLIC = 0.02;
    SPECULAR = 0.92;
    EMISSION = vec3(0.008, 0.035, 0.032) * shimmer * 0.22;
    ALPHA = mix(0.84, 0.94, 1.0 - shore_foam);
}
"""
    var material := ShaderMaterial.new()
    material.shader = shader
    return material


func _build_house() -> bool:
    var packed := load(HOUSE_PATH) as PackedScene
    if packed == null:
        push_error("The CC0 timber-frame village house could not be loaded.")
        return false

    _house_instance = packed.instantiate() as Node3D
    if _house_instance == null:
        return false
    _house_instance.name = "VillageHouse"
    _house_instance.position = HOUSE_POSITION
    _house_instance.scale = Vector3.ONE * 0.58
    add_child(_house_instance)
    _house_instance.look_at(Vector3(0.0, 0.0, 0.0), Vector3.UP)

    var door_candidate := _house_instance.find_child("door", true, false)
    if door_candidate is Node3D:
        _door_node = door_candidate as Node3D
        _door_base_rotation = _door_node.rotation.y

    for index in range(1, 5):
        var shutter_candidate := _house_instance.find_child("shutter_%d" % index, true, false)
        if shutter_candidate is Node3D:
            var shutter := shutter_candidate as Node3D
            _shutters.append({
                "node": shutter,
                "base_rotation": shutter.rotation.y,
                "phase": float(index) * 1.37
            })
    return _door_node != null and _shutters.size() >= 2


func _is_near_house() -> bool:
    return is_instance_valid(_player) and is_instance_valid(_house_instance) and _player.global_position.distance_to(_house_instance.global_position) < 5.2


func _try_interact_with_house() -> void:
    if not _is_near_house() or not is_instance_valid(_door_node):
        return
    _door_is_open = not _door_is_open
    var target_rotation := _door_base_rotation + (deg_to_rad(88.0) if _door_is_open else 0.0)
    var tween := create_tween()
    tween.set_trans(Tween.TRANS_CUBIC)
    tween.set_ease(Tween.EASE_IN_OUT)
    tween.tween_property(_door_node, "rotation:y", target_rotation, 0.72)


func _build_forest() -> void:
    var tree_scenes: Array[PackedScene] = []
    for path in TREE_PATHS:
        var packed := load(path) as PackedScene
        if packed != null:
            tree_scenes.append(packed)
    if tree_scenes.size() < 3:
        push_error("Not enough Quaternius CC0 tree models were imported.")
        return

    for i in range(32):
        var angle := TAU * float(i) / 32.0 + _rng.randf_range(-0.10, 0.10)
        var radius := _rng.randf_range(38.0, 47.0)
        var point := Vector3(cos(angle) * radius, 0.0, sin(angle) * radius)
        _place_tree(tree_scenes, point)

    var placed := 0
    var attempts := 0
    while placed < 17 and attempts < 120:
        attempts += 1
        var point := Vector3(_rng.randf_range(-39.0, 39.0), 0.0, _rng.randf_range(-39.0, 39.0))
        if _is_reserved_area(point):
            continue
        _place_tree(tree_scenes, point)
        placed += 1


func _place_tree(tree_scenes: Array[PackedScene], point: Vector3) -> void:
    if _is_reserved_area(point):
        return
    var packed := tree_scenes[_rng.randi_range(0, tree_scenes.size() - 1)]
    var tree := packed.instantiate() as Node3D
    if tree == null:
        return
    tree.name = "Tree_%02d" % (_tree_count + 1)
    tree.position = point
    tree.rotation.y = _rng.randf_range(0.0, TAU)
    var scale_value := _rng.randf_range(0.78, 1.12)
    tree.scale = Vector3.ONE * scale_value
    _apply_tree_wind(tree)
    add_child(tree)
    _tree_count += 1


func _is_reserved_area(point: Vector3) -> bool:
    if Vector2(point.x, point.z).length() < 6.0:
        return true
    if Vector2(point.x - CREEK_CENTER.x, point.z - CREEK_CENTER.y).length() < 7.5:
        return true
    if Vector2(point.x - HOUSE_POSITION.x, point.z - HOUSE_POSITION.z).length() < 9.0:
        return true
    return false


func _apply_tree_wind(root: Node) -> void:
    var mesh_nodes: Array[MeshInstance3D] = []
    _collect_mesh_instances(root, mesh_nodes)
    for mesh_instance in mesh_nodes:
        if mesh_instance.mesh == null:
            continue
        for surface_index in range(mesh_instance.mesh.get_surface_count()):
            var source_material := mesh_instance.get_active_material(surface_index) as BaseMaterial3D
            mesh_instance.set_surface_override_material(surface_index, _make_wind_material(source_material, false))


func _build_grass() -> void:
    var packed := load(GRASS_PATH) as PackedScene
    if packed == null:
        push_error("The Quaternius short grass model could not be loaded.")
        return
    var source_root := packed.instantiate()
    var mesh_nodes: Array[MeshInstance3D] = []
    _collect_mesh_instances(source_root, mesh_nodes)
    if mesh_nodes.is_empty() or mesh_nodes[0].mesh == null:
        source_root.free()
        push_error("The short grass model contains no mesh.")
        return

    var source_mesh := mesh_nodes[0]
    var multi_mesh := MultiMesh.new()
    multi_mesh.transform_format = MultiMesh.TRANSFORM_3D
    multi_mesh.use_colors = true
    multi_mesh.mesh = source_mesh.mesh

    var transforms: Array[Transform3D] = []
    var colors: Array[Color] = []
    var attempts := 0
    while transforms.size() < 760 and attempts < 4200:
        attempts += 1
        var x := _rng.randf_range(-48.0, 48.0)
        var z := _rng.randf_range(-48.0, 48.0)
        var point := Vector3(x, 0.015, z)
        if _is_reserved_area(point):
            continue
        var yaw := _rng.randf_range(0.0, TAU)
        var scale_value := _rng.randf_range(0.52, 0.82)
        var basis := Basis(Vector3.UP, yaw).scaled(Vector3.ONE * scale_value)
        transforms.append(Transform3D(basis, point) * source_mesh.transform)
        var tint := _rng.randf_range(0.92, 1.08)
        colors.append(Color(0.94 * tint, 1.0 * tint, 0.88 * tint, 1.0))

    multi_mesh.instance_count = transforms.size()
    for i in range(transforms.size()):
        multi_mesh.set_instance_transform(i, transforms[i])
        multi_mesh.set_instance_color(i, colors[i])

    var grass := MultiMeshInstance3D.new()
    grass.name = "AnimatedGrass"
    grass.multimesh = multi_mesh
    var source_material := source_mesh.get_active_material(0) as BaseMaterial3D
    grass.material_override = _make_wind_material(source_material, true)
    add_child(grass)
    _grass_count = transforms.size()
    source_root.free()


func _make_wind_material(source_material: BaseMaterial3D, for_grass: bool) -> ShaderMaterial:
    var shader := Shader.new()
    var maximum_height := 1.3 if for_grass else 7.1
    var sway_amount := 0.13 if for_grass else 0.085
    shader.code = """
shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform sampler2D albedo_texture : source_color, filter_linear_mipmap;
uniform vec4 albedo_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform bool use_texture = false;
uniform float maximum_height = 7.0;
uniform float sway_amount = 0.08;

void vertex() {
    float height_weight = clamp(VERTEX.y / maximum_height, 0.0, 1.0);
    height_weight = height_weight * height_weight;
    float wind_x = sin(TIME * 0.82 + VERTEX.x * 0.72 + VERTEX.z * 0.56) * sway_amount;
    float wind_z = cos(TIME * 0.69 + VERTEX.x * 0.41 + VERTEX.y * 0.62) * sway_amount * 0.34;
    VERTEX.x += wind_x * height_weight;
    VERTEX.z += wind_z * height_weight;
}

void fragment() {
    vec4 base_color = albedo_color;
    if (use_texture) {
        base_color *= texture(albedo_texture, UV);
    }
    base_color *= COLOR;
    ALBEDO = base_color.rgb;
    ALPHA = base_color.a;
    ALPHA_SCISSOR_THRESHOLD = 0.32;
    ROUGHNESS = 0.9;
}
"""
    var material := ShaderMaterial.new()
    material.shader = shader
    if source_material != null:
        material.set_shader_parameter("albedo_color", source_material.albedo_color)
        material.set_shader_parameter("albedo_texture", source_material.albedo_texture)
        material.set_shader_parameter("use_texture", source_material.albedo_texture != null)
    else:
        material.set_shader_parameter("albedo_color", Color(0.40, 0.66, 0.28, 1.0))
    material.set_shader_parameter("maximum_height", maximum_height)
    material.set_shader_parameter("sway_amount", sway_amount)
    return material


func _collect_mesh_instances(node: Node, result: Array[MeshInstance3D]) -> void:
    if node is MeshInstance3D:
        result.append(node as MeshInstance3D)
    for child in node.get_children():
        _collect_mesh_instances(child, result)


func _create_player() -> void:
    _player = CharacterBody3D.new()
    _player.name = "Player"
    _player.position = Vector3(0.0, 0.04, 0.0)
    add_child(_player)

    var collision := CollisionShape3D.new()
    var capsule := CapsuleShape3D.new()
    capsule.radius = 0.34
    capsule.height = 1.8
    collision.shape = capsule
    collision.position.y = 0.9
    _player.add_child(collision)

    _camera = Camera3D.new()
    _camera.name = "Camera3D"
    _camera.position = Vector3(0.0, 1.58, 0.0)
    _camera.current = true
    _camera.fov = 76.0
    _player.add_child(_camera)

    if not OS.has_feature("mobile"):
        Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _create_hud() -> void:
    var layer := CanvasLayer.new()
    layer.name = "WorldHUD"
    layer.layer = 20
    add_child(layer)

    var instructions := Label.new()
    instructions.name = "ControlsHint"
    instructions.position = Vector2(22.0, 18.0)
    instructions.add_theme_font_size_override("font_size", 14)
    instructions.add_theme_color_override("font_color", Color(0.97, 0.96, 0.87, 0.95))
    instructions.add_theme_color_override("font_shadow_color", Color(0.05, 0.10, 0.08, 0.8))
    instructions.add_theme_constant_override("shadow_offset_x", 1)
    instructions.add_theme_constant_override("shadow_offset_y", 2)
    instructions.text = "WASD — движение   ·   Мышь — обзор   ·   E — дверь   ·   F10 — меню"
    if OS.has_feature("mobile"):
        instructions.text = "Левый палец — движение   ·   Правый — обзор"
    layer.add_child(instructions)

    var crosshair := Label.new()
    crosshair.name = "Crosshair"
    crosshair.text = "+"
    crosshair.anchor_left = 0.5
    crosshair.anchor_right = 0.5
    crosshair.anchor_top = 0.5
    crosshair.anchor_bottom = 0.5
    crosshair.offset_left = -8.0
    crosshair.offset_right = 8.0
    crosshair.offset_top = -13.0
    crosshair.offset_bottom = 13.0
    crosshair.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    crosshair.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
    crosshair.add_theme_font_size_override("font_size", 20)
    crosshair.add_theme_color_override("font_color", Color(1.0, 0.97, 0.86, 0.88))
    layer.add_child(crosshair)

    _interaction_label = Label.new()
    _interaction_label.name = "InteractionHint"
    _interaction_label.anchor_left = 0.5
    _interaction_label.anchor_right = 0.5
    _interaction_label.anchor_top = 0.82
    _interaction_label.anchor_bottom = 0.90
    _interaction_label.offset_left = -170.0
    _interaction_label.offset_right = 170.0
    _interaction_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    _interaction_label.add_theme_font_size_override("font_size", 16)
    _interaction_label.add_theme_color_override("font_color", Color(1.0, 0.91, 0.72, 1.0))
    _interaction_label.visible = false
    layer.add_child(_interaction_label)

    var menu_button := Button.new()
    menu_button.name = "ReturnToMenu"
    menu_button.text = "В МЕНЮ"
    menu_button.anchor_left = 1.0
    menu_button.anchor_right = 1.0
    menu_button.offset_left = -142.0
    menu_button.offset_right = -22.0
    menu_button.offset_top = 18.0
    menu_button.offset_bottom = 58.0
    menu_button.focus_mode = Control.FOCUS_NONE
    menu_button.pressed.connect(_return_to_menu)
    layer.add_child(menu_button)

    if OS.has_feature("mobile"):
        var stick_base := Panel.new()
        stick_base.name = "TouchJoystickBase"
        stick_base.position = Vector2(46.0, get_viewport().get_visible_rect().size.y - 164.0)
        stick_base.size = Vector2(118.0, 118.0)
        var base_style := StyleBoxFlat.new()
        base_style.bg_color = Color(0.10, 0.18, 0.15, 0.28)
        base_style.border_color = Color(0.88, 0.92, 0.78, 0.38)
        base_style.set_border_width_all(2)
        base_style.set_corner_radius_all(64)
        stick_base.add_theme_stylebox_override("panel", base_style)
        layer.add_child(stick_base)

        var stick_center := Panel.new()
        stick_center.position = stick_base.position + Vector2(37.0, 37.0)
        stick_center.size = Vector2(44.0, 44.0)
        var center_style := StyleBoxFlat.new()
        center_style.bg_color = Color(0.81, 0.88, 0.73, 0.30)
        center_style.set_corner_radius_all(32)
        stick_center.add_theme_stylebox_override("panel", center_style)
        layer.add_child(stick_center)


func _return_to_menu() -> void:
    Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
    get_tree().change_scene_to_file("res://Scenes/Main.tscn")
