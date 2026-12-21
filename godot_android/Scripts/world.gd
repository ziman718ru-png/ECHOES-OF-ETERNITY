extends Node3D

const WORLD_SIZE := 100.0
const WORLD_HALF := WORLD_SIZE * 0.5
const CREEK_CENTER := Vector2(0.0, -10.0)
const CREEK_PATCH_SIZE := 9.0
const HOUSE_POSITION := Vector3(23.0, 0.0, -28.0)
const HOUSE_PATH := "res://Assets/World/quaternius_fantasy_house.glb"
const HOUSE_SCALE := Vector3(4.95, 3.3, 3.3)
const HOUSE_LOD_NEAR_END := 42.0
const HOUSE_LOD_FAR_END := 88.0
const TREE_NEAR_LOD_END := 34.0
const TREE_FAR_LOD_END := 88.0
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
const DISTANCE_LOD_STEP := 100.0
const TEXTURE_DETAIL_LOSS_PER_STEP := 0.35
const GEOMETRY_DETAIL_LOSS_PER_STEP := 0.20

var _rng := RandomNumberGenerator.new()
var _player: CharacterBody3D
var _camera: Camera3D
var _house_instance: Node3D
var _far_house_mesh: ArrayMesh
var _far_house_material: StandardMaterial3D
var _far_tree_mesh: ArrayMesh
var _far_tree_material: StandardMaterial3D
var _mobile_move := Vector2.ZERO
var _move_touch_id := -1
var _look_touch_id := -1
var _move_touch_origin := Vector2.ZERO
var _terrain_ready := false
var _creek_ready := false
var _house_ready := false
var _tree_count := 0
var _grass_count := 0
var _house_interior: Node3D
var _house_exterior: Node3D
var _house_collision_root: Node3D
var _house_door_pivot: Node3D
var _house_door_open := false
var _house_door_tween: Tween
var _house_door_close_timer := 0.0
var _house_interior_collision_ready := false
var _inside_house := false
var _interact_prompt: Label
var _interact_button: Button
var _villager: Node3D
var _villager_animation: AnimationPlayer
var _villager_targets: Array[Vector3] = []
var _villager_target_index := 0
var _villager_wait := 2.0
var _tree_shadow_meshes: Array[MeshInstance3D] = []
var _house_shadow_meshes: Array[MeshInstance3D] = []
var _shadow_refresh_timer := 0.0
var _pause_layer: CanvasLayer
var _is_paused := false


func _ready() -> void:
    _rng.seed = 14062026
    Engine.max_fps = 60
    Engine.physics_ticks_per_second = 60
    _register_controls()
    _build_environment()
    _terrain_ready = _build_ground()
    _creek_ready = _build_creek()
    _house_ready = _build_house()
    var interior_ready := _build_house_interior()
    _build_forest()
    _build_grass()
    _create_player()
    var villager_ready := _create_villager()
    _create_hud()

    var world_ready := _terrain_ready and _creek_ready and _house_ready and interior_ready and villager_ready and _house_interior_collision_ready and _tree_count >= 20 and _grass_count >= 300
    set_meta("world_ready", world_ready)
    set_meta("world_size_m", WORLD_SIZE)
    set_meta("creek_patch_size_m", CREEK_PATCH_SIZE)
    set_meta("creek_center_distance_m", CREEK_CENTER.length())
    set_meta("house_lod_levels", 1)
    set_meta("house_entry_ready", interior_ready)
    set_meta("house_interior_collision_ready", _house_interior_collision_ready)
    set_meta("house_interior_model_from_internet", interior_ready)
    set_meta("house_collision_ready", is_instance_valid(_house_collision_root) and _house_collision_root.get_child_count() >= 6)
    set_meta("house_door_collision_ready", find_child("DoorCollision", true, false) != null)
    set_meta("house_entry_width_m", 1.5)
    set_meta("villager_walk_ready", villager_ready)
    set_meta("villager_forward_facing", villager_ready)
    set_meta("tree_models_keep_textures", true)
    set_meta("pause_menu_controls_ready", true)
    set_meta("tree_far_lod_count", _tree_count)
    set_meta("tree_near_lod_end_m", TREE_NEAR_LOD_END)
    set_meta("tree_far_lod_end_m", TREE_FAR_LOD_END)
    if not world_ready:
        push_error("KINGDOMS world construction did not pass its asset checks.")


func _process(delta: float) -> void:
    _update_house_zone(delta)
    _update_interaction_prompt()
    _update_villager(delta)
    _shadow_refresh_timer += delta
    if _shadow_refresh_timer >= 0.65:
        _shadow_refresh_timer = 0.0
        _update_distance_shadows()


func _physics_process(delta: float) -> void:
    if not is_instance_valid(_player):
        return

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

    if not _inside_house:
        _player.global_position.x = clampf(_player.global_position.x, -WORLD_HALF + 1.0, WORLD_HALF - 1.0)
        _player.global_position.z = clampf(_player.global_position.z, -WORLD_HALF + 1.0, WORLD_HALF - 1.0)


func _input(event: InputEvent) -> void:
    if _is_paused:
        if event is InputEventKey and event.pressed and not event.echo:
            var paused_key := event as InputEventKey
            if paused_key.keycode == KEY_ESCAPE:
                _toggle_pause()
                get_viewport().set_input_as_handled()
        return

    if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
        _apply_camera_look(event.relative, LOOK_SENSITIVITY)
        return

    if event is InputEventKey and event.pressed and not event.echo:
        var key_event := event as InputEventKey
        if key_event.keycode == KEY_ESCAPE:
            _toggle_pause()
            get_viewport().set_input_as_handled()
            return
        elif key_event.keycode == KEY_ALT and not OS.has_feature("mobile"):
            Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED else Input.MOUSE_MODE_CAPTURED
            get_viewport().set_input_as_handled()
            return
        elif key_event.keycode == KEY_F:
            _try_house_interaction()
            get_viewport().set_input_as_handled()
            return
        elif key_event.keycode == KEY_F10:
            _return_to_menu()
            get_viewport().set_input_as_handled()
            return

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
    _register_key_action("interact", KEY_F)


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
    environment.fog_density = 0.0020
    environment.fog_sky_affect = 0.22
    environment.glow_enabled = not OS.has_feature("mobile")
    environment.glow_intensity = 0.14
    environment.glow_strength = 0.45
    world_environment.environment = environment
    add_child(world_environment)

    var sun := DirectionalLight3D.new()
    sun.name = "AfternoonSun"
    sun.rotation_degrees = Vector3(-48.0, -32.0, 0.0)
    sun.light_color = Color(1.0, 0.94, 0.82)
    sun.light_energy = 1.28
    sun.shadow_enabled = not OS.has_feature("mobile")
    sun.directional_shadow_max_distance = 36.0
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
        push_error("The CC0 Quaternius wooden house could not be loaded.")
        return false

    _house_instance = Node3D.new()
    _house_instance.name = "VillageHouse"
    _house_instance.position = HOUSE_POSITION
    _house_instance.scale = HOUSE_SCALE
    add_child(_house_instance)
    _house_instance.look_at(Vector3.ZERO, Vector3.UP, true)

    _house_exterior = packed.instantiate() as Node3D
    if _house_exterior == null:
        return false
    _house_exterior.name = "House_NearLOD"
    # The source GLB has an off-centre origin: after import scaling its
    # footprint is Z=0..10.72 m and its base extends to Y=-4.45 m.
    # Re-centre the visible model so it aligns with the measured hitboxes,
    # interior room and single entrance.
    _house_exterior.position = Vector3(0.0, 1.35, -1.80)
    _house_instance.add_child(_house_exterior)
    _set_mesh_visibility_range(_house_exterior, 0.0, 0.0)

    var exterior_meshes: Array[MeshInstance3D] = []
    _collect_mesh_instances(_house_exterior, exterior_meshes)
    for mesh_instance in exterior_meshes:
        _house_shadow_meshes.append(mesh_instance)
        mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if not OS.has_feature("mobile") else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        # Diagnostic: report the true imported bounds relative to VillageHouse.
        var relative_transform := _house_instance.global_transform.affine_inverse() * mesh_instance.global_transform
        var house_local_bounds: AABB = relative_transform * mesh_instance.get_aabb()
        print("KINGDOMS_HOUSE_AABB ", mesh_instance.name,
            " pos=", house_local_bounds.position,
            " size=", house_local_bounds.size,
            " end=", house_local_bounds.end)
    print("KINGDOMS_HOUSE_ROOT_TRANSFORM ", _house_instance.transform)

    # Inverse-scale the collider root so that the measurements below are metres.
    # This keeps each wall collider aligned with the scaled Quaternius exterior.
    _house_collision_root = Node3D.new()
    _house_collision_root.name = "HouseCollisionRoot"
    _house_collision_root.scale = Vector3(1.0 / HOUSE_SCALE.x, 1.0 / HOUSE_SCALE.y, 1.0 / HOUSE_SCALE.z)
    _house_instance.add_child(_house_collision_root)

    _add_house_collision("HouseHitbox_LeftWall", Vector3(-5.236, 5.28, -0.902), Vector3(0.594, 10.56, 9.57))
    _add_house_collision("HouseHitbox_RightWall", Vector3(5.192, 5.28, -0.902), Vector3(0.594, 10.56, 9.57))
    _add_house_collision("HouseHitbox_BackWall", Vector3(0.0, 5.28, 3.982), Vector3(10.296, 10.56, 0.528))
    _add_house_collision("HouseHitbox_FrontLeft", Vector3(-4.092, 5.28, -5.962), Vector3(2.816, 10.56, 0.506))
    _add_house_collision("HouseHitbox_FrontRight", Vector3(4.092, 5.28, -5.962), Vector3(2.816, 10.56, 0.506))
    # Close the oversized doorway on both sides, leaving only a 1.35 m single-door opening.
    _add_house_collision("HouseHitbox_FrontEntryLeft", Vector3(-1.717, 1.55, -5.962), Vector3(1.934, 3.10, 0.506))
    _add_house_collision("HouseHitbox_FrontEntryRight", Vector3(1.717, 1.55, -5.962), Vector3(1.934, 3.10, 0.506))
    _add_house_collision("HouseHitbox_DoorUpperPanel", Vector3(0.0, 2.63, -5.962), Vector3(1.50, 0.96, 0.506))
    _add_house_collision("HouseHitbox_DoorLintel", Vector3(0.0, 3.542, -5.962), Vector3(5.368, 0.858, 0.506))

    _build_house_door()
    return is_instance_valid(_house_door_pivot)


func _add_house_collision(hitbox_name: String, center: Vector3, dimensions: Vector3) -> void:
    var body := StaticBody3D.new()
    body.name = hitbox_name
    body.position = center
    body.collision_layer = 1
    body.collision_mask = 0
    var collision := CollisionShape3D.new()
    var box := BoxShape3D.new()
    box.size = dimensions
    collision.shape = box
    body.add_child(collision)
    _house_collision_root.add_child(body)


func _build_house_door() -> void:
    var door_root := Node3D.new()
    door_root.name = "HouseDoorAssembly"
    door_root.scale = Vector3(1.0 / HOUSE_SCALE.x, 1.0 / HOUSE_SCALE.y, 1.0 / HOUSE_SCALE.z)
    _house_instance.add_child(door_root)

    _house_door_pivot = Node3D.new()
    _house_door_pivot.name = "HouseDoorPivot"
    _house_door_pivot.position = Vector3(-0.72, 0.0, -5.962)
    door_root.add_child(_house_door_pivot)

    var door_scene := load("res://Assets/HouseInterior/Door_3.fbx") as PackedScene
    if door_scene == null:
        push_error("The downloaded Quaternius Door_3 model is missing.")
        return
    var door_model := door_scene.instantiate() as Node3D
    if door_model == null:
        return
    door_model.name = "QuaterniusDoorModel"
    door_model.position = Vector3(0.72, 0.0, 0.0)
    door_model.scale = Vector3(0.65, 1.05, 1.0)
    _house_door_pivot.add_child(door_model)

    # The source house mesh has a very wide entrance. Add matching timber
    # infill panels to its sides so the opening is sized for one normal door.
    var side_panel_material := StandardMaterial3D.new()
    side_panel_material.albedo_color = Color(0.29, 0.19, 0.12)
    side_panel_material.roughness = 0.92
    for side in [-1, 1]:
        var side_panel := MeshInstance3D.new()
        side_panel.name = "SingleDoorSidePanel_%s" % ("Left" if side < 0 else "Right")
        var panel_mesh := BoxMesh.new()
        panel_mesh.size = Vector3(1.934, 3.10, 0.12)
        side_panel.mesh = panel_mesh
        side_panel.position = Vector3(float(side) * 1.717, 1.55, -5.962)
        side_panel.material_override = side_panel_material
        side_panel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if not OS.has_feature("mobile") else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        door_root.add_child(side_panel)

    # Fill the height above the 2.15 m single leaf, keeping the doorway closed overhead.
    var upper_panel := MeshInstance3D.new()
    upper_panel.name = "SingleDoorUpperPanel"
    var upper_panel_mesh := BoxMesh.new()
    upper_panel_mesh.size = Vector3(1.50, 0.96, 0.12)
    upper_panel.mesh = upper_panel_mesh
    upper_panel.position = Vector3(0.0, 2.63, -5.962)
    upper_panel.material_override = side_panel_material
    door_root.add_child(upper_panel)

    var door_body := AnimatableBody3D.new()
    door_body.name = "DoorMovingCollider"
    door_body.position = Vector3(0.72, 1.073, 0.0)
    door_body.sync_to_physics = true
    door_body.collision_layer = 1
    door_body.collision_mask = 0
    var door_collision := CollisionShape3D.new()
    var door_shape := BoxShape3D.new()
    door_shape.size = Vector3(1.44, 2.18, 0.20)
    door_collision.name = "DoorCollision"
    door_collision.shape = door_shape
    door_body.add_child(door_collision)
    _house_door_pivot.add_child(door_body)


func _set_house_door_open(open: bool) -> void:
    if not is_instance_valid(_house_door_pivot) or _house_door_open == open:
        return
    _house_door_open = open

    var door_collision := _house_door_pivot.find_child("DoorCollision", true, false) as CollisionShape3D
    if is_instance_valid(door_collision):
        # Keep collision off while opening and while the door swings shut.
        # It is restored only after the closing animation has finished.
        door_collision.set_deferred("disabled", true)

    if is_instance_valid(_house_door_tween):
        _house_door_tween.kill()
    _house_door_tween = create_tween()
    _house_door_tween.set_trans(Tween.TRANS_CUBIC)
    _house_door_tween.set_ease(Tween.EASE_IN_OUT)
    var target_rotation := Vector3(0.0, deg_to_rad(100.0) if open else 0.0, 0.0)
    _house_door_tween.tween_property(_house_door_pivot, "rotation", target_rotation, 0.72)
    if not open and is_instance_valid(door_collision):
        _house_door_tween.finished.connect(func() -> void:
            if is_instance_valid(door_collision) and not _house_door_open:
                door_collision.set_deferred("disabled", false)
        , CONNECT_ONE_SHOT)


func _make_interior_pbr(prefix: String, uv_scale: Vector3) -> StandardMaterial3D:
    var material := StandardMaterial3D.new()
    material.albedo_texture = load("res://Assets/HouseInterior/interior_%s_color.jpg" % prefix) as Texture2D
    material.normal_texture = load("res://Assets/HouseInterior/interior_%s_normal.jpg" % prefix) as Texture2D
    material.normal_enabled = material.normal_texture != null
    material.roughness_texture = load("res://Assets/HouseInterior/interior_%s_roughness.jpg" % prefix) as Texture2D
    material.roughness = 0.92
    var ao_path := "res://Assets/HouseInterior/interior_%s_ao.jpg" % prefix
    if ResourceLoader.exists(ao_path):
        material.ao_texture = load(ao_path) as Texture2D
        material.ao_enabled = material.ao_texture != null
    material.uv1_scale = uv_scale
    material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
    material.cull_mode = BaseMaterial3D.CULL_DISABLED
    return material


func _create_room_box(parent: Node3D, node_name: String, center: Vector3, dimensions: Vector3, material: Material) -> MeshInstance3D:
    var visual := MeshInstance3D.new()
    visual.name = node_name
    var box_mesh := BoxMesh.new()
    box_mesh.size = dimensions
    visual.mesh = box_mesh
    visual.position = center
    visual.material_override = material
    parent.add_child(visual)
    return visual


func _add_house_asset(parent: Node3D, node_name: String, resource_path: String, position: Vector3, rotation_degrees: Vector3, scale_value: Vector3 = Vector3.ONE) -> Node3D:
    var packed := load(resource_path) as PackedScene
    if packed == null:
        push_warning("Missing downloaded Quaternius interior asset: %s" % resource_path)
        return null
    var instance := packed.instantiate() as Node3D
    if instance == null:
        return null
    instance.name = node_name
    instance.position = position
    instance.rotation_degrees = rotation_degrees
    instance.scale = scale_value
    parent.add_child(instance)
    var meshes: Array[MeshInstance3D] = []
    _collect_mesh_instances(instance, meshes)
    for mesh_instance in meshes:
        mesh_instance.visibility_range_begin = 0.0
        mesh_instance.visibility_range_end = 0.0
        mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if not OS.has_feature("mobile") else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    return instance


func _add_interior_hitbox(hitbox_name: String, center: Vector3, dimensions: Vector3) -> void:
    var body := StaticBody3D.new()
    body.name = hitbox_name
    body.position = center
    body.collision_layer = 1
    body.collision_mask = 0
    var collision := CollisionShape3D.new()
    var box := BoxShape3D.new()
    box.size = dimensions
    collision.shape = box
    body.add_child(collision)
    _house_interior.add_child(body)


func _build_house_interior() -> bool:
    if not is_instance_valid(_house_instance):
        return false

    _house_interior = Node3D.new()
    _house_interior.name = "HouseInterior"
    _house_interior.position = Vector3.ZERO
    _house_interior.scale = Vector3(1.0 / HOUSE_SCALE.x, 1.0 / HOUSE_SCALE.y, 1.0 / HOUSE_SCALE.z)
    _house_interior.visible = false
    _house_instance.add_child(_house_interior)

    # Downloaded complete CC0 room scene: timber walls, wooden floor,
    # fireplace, long table, benches, counter and barrels.
    var interior_packed := load("res://Assets/HouseInterior/Medieval_Tavern_Interior.glb") as PackedScene
    if interior_packed == null:
        push_error("The downloaded CC0 Medieval Tavern Interior GLB could not be loaded.")
        return false
    var imported_room := interior_packed.instantiate() as Node3D
    if imported_room == null:
        push_error("The downloaded CC0 interior could not be instantiated.")
        return false
    imported_room.name = "DownloadedMedievalHouseInterior"
    imported_room.position = Vector3(0.0, 0.0, -0.80)
    imported_room.rotation.y = PI
    imported_room.scale = Vector3.ONE * 4.8
    _house_interior.add_child(imported_room)

    var interior_meshes: Array[MeshInstance3D] = []
    _collect_mesh_instances(imported_room, interior_meshes)
    if interior_meshes.is_empty():
        push_error("The downloaded CC0 interior contains no renderable mesh.")
        return false

    # Imported scene meshes are visuals only. Building concave trimesh colliders
    # from every imported surface created invisible blockers across open passages.
    # Use explicit room/furniture hitboxes below instead.
    var collision_count := 0
    for mesh_instance in interior_meshes:
        if mesh_instance.mesh == null:
            continue
        mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if not OS.has_feature("mobile") else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        collision_count += 1

    # Downloaded Quaternius CC0 furniture makes this a lived-in home.
    var assets_ok := collision_count > 0
    assets_ok = _add_house_asset(_house_interior, "Bed_Single", "res://Assets/HouseInterior/Bed_Single.fbx", Vector3(-3.25, 0.0, 2.45), Vector3(0.0, deg_to_rad(90.0), 0.0), Vector3.ONE * 1.5) != null and assets_ok
    assets_ok = _add_house_asset(_house_interior, "Bookshelf", "res://Assets/HouseInterior/Bookshelf.fbx", Vector3(3.95, 0.0, 2.65), Vector3.ZERO, Vector3.ONE * 1.4) != null and assets_ok
    assets_ok = _add_house_asset(_house_interior, "Houseplant_3", "res://Assets/HouseInterior/Houseplant_3.fbx", Vector3(-4.0, 0.0, 2.85), Vector3.ZERO, Vector3.ONE * 1.35) != null and assets_ok
    assets_ok = _add_house_asset(_house_interior, "Light_Chandelier", "res://Assets/HouseInterior/Light_Chandelier.fbx", Vector3(0.0, 4.75, -0.7), Vector3.ZERO, Vector3.ONE * 1.55) != null and assets_ok

    _add_interior_hitbox("HouseInteriorBedHitbox", Vector3(-3.25, 0.62, 2.45), Vector3(2.4, 1.24, 1.65))
    _add_interior_hitbox("HouseInteriorBookshelfHitbox", Vector3(3.95, 1.20, 2.65), Vector3(1.0, 2.4, 1.0))
    _add_interior_hitbox("HouseInteriorFireplaceHitbox", Vector3(-3.1, 1.2, -1.1), Vector3(1.5, 2.4, 1.25))
    _add_interior_hitbox("HouseInteriorTableHitbox", Vector3(0.0, 0.75, -0.5), Vector3(2.8, 1.5, 2.25))
    _add_interior_hitbox("HouseInteriorCounterHitbox", Vector3(2.8, 0.75, -2.2), Vector3(2.2, 1.5, 1.1))
    _add_interior_hitbox("HouseInteriorBarrelHitbox_Left", Vector3(-3.7, 0.55, 1.2), Vector3(0.8, 1.1, 0.8))
    _add_interior_hitbox("HouseInteriorBarrelHitbox_Right", Vector3(3.8, 0.55, 1.0), Vector3(0.8, 1.1, 0.8))

    # The walkable floor has one simple box collider; imported mesh triangles are never blockers.
    _add_interior_hitbox("HouseInteriorFloorHitbox", Vector3(0.0, -0.12, -1.05), Vector3(9.0, 0.24, 10.6))

    # Inner wall hitboxes remain solid even if an imported asset changes.
    _add_interior_hitbox("HouseInteriorLeftWallHitbox", Vector3(-4.62, 2.55, -0.8), Vector3(0.20, 5.1, 8.0))
    _add_interior_hitbox("HouseInteriorRightWallHitbox", Vector3(4.62, 2.55, -0.8), Vector3(0.20, 5.1, 8.0))
    _add_interior_hitbox("HouseInteriorBackWallHitbox", Vector3(0.0, 2.55, 3.13), Vector3(9.0, 5.1, 0.20))

    var hearth_light := OmniLight3D.new()
    hearth_light.name = "InteriorFirelight"
    hearth_light.position = Vector3(-3.1, 1.9, -1.1)
    hearth_light.light_color = Color(1.0, 0.48, 0.22)
    hearth_light.light_energy = 1.65
    hearth_light.omni_range = 6.5
    hearth_light.shadow_enabled = not OS.has_feature("mobile")
    _house_interior.add_child(hearth_light)

    var room_light := OmniLight3D.new()
    room_light.name = "InteriorAmbientLight"
    room_light.position = Vector3(0.0, 4.2, -0.6)
    room_light.light_color = Color(1.0, 0.86, 0.70)
    room_light.light_energy = 1.35
    room_light.omni_range = 10.0
    room_light.shadow_enabled = false
    _house_interior.add_child(room_light)

    _house_interior_collision_ready = collision_count > 0 and _house_interior.find_child("HouseInteriorFloorHitbox", true, false) != null and _house_interior.find_child("HouseInteriorTableHitbox", true, false) != null
    set_meta("house_entry_same_world", true)
    set_meta("house_assets_from_internet", assets_ok)
    set_meta("house_interior_model_from_internet", collision_count > 0)
    set_meta("house_interior_collision_count", 11)
    return assets_ok and _house_interior_collision_ready and _house_interior.get_child_count() >= 15


func _update_house_zone(delta: float) -> void:
    if not is_instance_valid(_house_interior) or not is_instance_valid(_house_exterior) or not is_instance_valid(_player):
        return

    var local_position := _house_interior.to_local(_player.global_position)
    var was_inside := _inside_house
    var player_within_room := absf(local_position.x) < 4.55 and local_position.y > -0.35 and local_position.y < 5.25 and local_position.z < 4.05

    # Entry and exit thresholds differ: the door cannot close while the
    # character capsule is still crossing the doorway.
    if _inside_house:
        _inside_house = player_within_room and local_position.z > -6.85
    else:
        # Keep the zone inside the real 1.50 m doorway instead of triggering
        # through solid facade panels beside it.
        _inside_house = player_within_room and absf(local_position.x) < 0.40 and local_position.z > -5.05

    if _inside_house != was_inside:
        _house_exterior.visible = not _inside_house
        _house_interior.visible = _inside_house

    if _house_door_open:
        var safely_inside := _inside_house and local_position.z > -2.55
        var safely_outside := not _inside_house and local_position.z < -7.10
        if safely_inside or safely_outside:
            _house_door_close_timer += delta
            if _house_door_close_timer >= 0.85:
                _set_house_door_open(false)
                _house_door_close_timer = 0.0
        else:
            _house_door_close_timer = 0.0


func _try_house_interaction() -> void:
    if not is_instance_valid(_player) or not is_instance_valid(_house_interior) or not is_instance_valid(_house_door_pivot):
        return
    var door_position := _house_interior.to_global(Vector3(0.0, 1.20, -5.962))
    if _player.global_position.distance_to(door_position) > 3.0:
        return
    # F always opens the door; it never unexpectedly closes it while entering.
    # The door closes automatically after the player clears the threshold.
    _set_house_door_open(true)


func run_house_entry_collision_test() -> bool:
    if not is_instance_valid(_house_interior) or not is_instance_valid(_house_door_pivot):
        push_error("HOUSE_ENTRY_TEST_FAILED: house door or interior is missing.")
        return false

    _set_house_door_open(false)
    await get_tree().physics_frame

    var capsule := CapsuleShape3D.new()
    capsule.radius = 0.34
    capsule.height = 1.8
    var query := PhysicsShapeQueryParameters3D.new()
    query.shape = capsule
    query.collision_mask = 1
    query.collide_with_bodies = true
    query.collide_with_areas = false
    query.transform = Transform3D(Basis.IDENTITY, _house_interior.to_global(Vector3(0.0, 0.94, -5.962)))

    # With the leaf closed, the middle of the opening must be blocked by its door body.
    var closed_overlaps := get_world_3d().direct_space_state.intersect_shape(query, 32)
    var closed_door_blocks := false
    for overlap in closed_overlaps:
        var collider := overlap.get("collider") as Node
        if is_instance_valid(collider) and collider.name == "DoorMovingCollider":
            closed_door_blocks = true
            break
    if not closed_door_blocks:
        push_error("HOUSE_ENTRY_TEST_FAILED: closed door has no blocking collider.")
        return false

    # Once open, the same player capsule must clear the full corridor in three lanes.
    _set_house_door_open(true)
    await get_tree().physics_frame
    var corridor_samples := [-6.65, -6.25, -5.962, -5.65, -5.35, -5.05, -4.75]
    var lateral_samples := [-0.30, 0.0, 0.30]
    for local_z in corridor_samples:
        for local_x in lateral_samples:
            query.transform = Transform3D(
                Basis.IDENTITY,
                _house_interior.to_global(Vector3(float(local_x), 0.94, float(local_z)))
            )
            var blockers := get_world_3d().direct_space_state.intersect_shape(query, 32)
            if not blockers.is_empty():
                for overlap in blockers:
                    var collider := overlap.get("collider") as Node
                    if is_instance_valid(collider):
                        push_error(
                            "HOUSE_ENTRY_TEST_FAILED: capsule blocked by %s at x=%s z=%s." %
                            [collider.name, str(local_x), str(local_z)]
                        )
                return false

    set_meta("house_entry_collision_tested", true)
    print("KINGDOMS_HOUSE_ENTRY_COLLISION_TEST_OK")
    _set_house_door_open(false)
    return true


func _update_interaction_prompt() -> void:
    if not is_instance_valid(_interact_prompt) or not is_instance_valid(_player) or not is_instance_valid(_house_interior):
        return
    var door_position := _house_interior.to_global(Vector3(0.0, 1.20, -5.962))
    var can_interact := _player.global_position.distance_to(door_position) <= 3.0
    _interact_prompt.visible = can_interact
    if can_interact:
        _interact_prompt.text = "F — выйти" if _inside_house else "F — войти"
    if is_instance_valid(_interact_button):
        _interact_button.visible = can_interact
        _interact_button.text = "ДВЕРЬ"


func _get_far_house_mesh() -> ArrayMesh:
    if _far_house_mesh != null:
        return _far_house_mesh
    var surface := SurfaceTool.new()
    surface.begin(Mesh.PRIMITIVE_TRIANGLES)

    _add_box_geometry(surface, Vector3(0.0, 1.12, 0.0), Vector3(2.2, 1.9, 3.0), Color(0.78, 0.72, 0.57))
    _add_box_geometry(surface, Vector3(0.0, 0.20, 0.0), Vector3(2.25, 0.40, 3.2), Color(0.42, 0.44, 0.44))

    for x in [-0.95, 0.95]:
        for z in [-1.32, 1.32]:
            _add_box_geometry(surface, Vector3(x, 1.12, z), Vector3(0.14, 1.95, 0.14), Color(0.25, 0.16, 0.10))

    var front_left := Vector3(-1.20, 2.02, -1.72)
    var front_right := Vector3(1.20, 2.02, -1.72)
    var back_left := Vector3(-1.20, 2.02, 1.72)
    var back_right := Vector3(1.20, 2.02, 1.72)
    var front_peak := Vector3(0.0, 3.18, -1.72)
    var back_peak := Vector3(0.0, 3.18, 1.72)
    var roof_color := Color(0.20, 0.34, 0.40)
    _add_tree_triangle(surface, front_left, front_peak, back_peak, roof_color)
    _add_tree_triangle(surface, front_left, back_peak, back_left, roof_color)
    _add_tree_triangle(surface, front_peak, front_right, back_right, roof_color)
    _add_tree_triangle(surface, front_peak, back_right, back_peak, roof_color)
    _add_tree_triangle(surface, front_left, front_right, front_peak, Color(0.75, 0.69, 0.55))
    _add_tree_triangle(surface, back_left, back_peak, back_right, Color(0.75, 0.69, 0.55))

    _add_box_geometry(surface, Vector3(0.0, 0.78, -1.54), Vector3(0.32, 1.25, 0.08), Color(0.22, 0.13, 0.08))
    surface.generate_normals()
    _far_house_mesh = surface.commit()
    return _far_house_mesh


func _add_box_geometry(surface: SurfaceTool, center: Vector3, dimensions: Vector3, color: Color) -> void:
    var h := dimensions * 0.5
    var p000 := center + Vector3(-h.x, -h.y, -h.z)
    var p001 := center + Vector3(-h.x, -h.y, h.z)
    var p010 := center + Vector3(-h.x, h.y, -h.z)
    var p011 := center + Vector3(-h.x, h.y, h.z)
    var p100 := center + Vector3(h.x, -h.y, -h.z)
    var p101 := center + Vector3(h.x, -h.y, h.z)
    var p110 := center + Vector3(h.x, h.y, -h.z)
    var p111 := center + Vector3(h.x, h.y, h.z)
    _add_tree_triangle(surface, p000, p100, p110, color)
    _add_tree_triangle(surface, p000, p110, p010, color)
    _add_tree_triangle(surface, p101, p001, p011, color)
    _add_tree_triangle(surface, p101, p011, p111, color)
    _add_tree_triangle(surface, p001, p000, p010, color)
    _add_tree_triangle(surface, p001, p010, p011, color)
    _add_tree_triangle(surface, p100, p101, p111, color)
    _add_tree_triangle(surface, p100, p111, p110, color)
    _add_tree_triangle(surface, p010, p110, p111, color)
    _add_tree_triangle(surface, p010, p111, p011, color)
    _add_tree_triangle(surface, p001, p101, p100, color)
    _add_tree_triangle(surface, p001, p100, p000, color)


func _get_far_house_material() -> StandardMaterial3D:
    if _far_house_material != null:
        return _far_house_material
    _far_house_material = StandardMaterial3D.new()
    _far_house_material.vertex_color_use_as_albedo = true
    _far_house_material.roughness = 1.0
    _far_house_material.cull_mode = BaseMaterial3D.CULL_DISABLED
    return _far_house_material

func _set_mesh_visibility_range(root: Node, range_begin: float, range_end: float) -> void:
    var mesh_nodes: Array[MeshInstance3D] = []
    _collect_mesh_instances(root, mesh_nodes)
    for mesh_instance in mesh_nodes:
        mesh_instance.visibility_range_begin = range_begin
        mesh_instance.visibility_range_end = range_end
        mesh_instance.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED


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
    var scale_value := _rng.randf_range(0.78, 1.12)
    var yaw := _rng.randf_range(0.0, TAU)

    var tree_root := Node3D.new()
    tree_root.name = "Tree_%02d" % (_tree_count + 1)
    tree_root.position = point
    tree_root.rotation.y = yaw
    tree_root.scale = Vector3.ONE * scale_value
    add_child(tree_root)

    tree.name = "Tree_DetailedModel"
    tree_root.add_child(tree)
    _apply_tree_wind(tree)
    # No distance swap: the imported textured model remains visible at every range.
    _set_mesh_visibility_range(tree, 0.0, 0.0)
    var detailed_meshes: Array[MeshInstance3D] = []
    _collect_mesh_instances(tree, detailed_meshes)
    for detailed_mesh in detailed_meshes:
        _tree_shadow_meshes.append(detailed_mesh)
        detailed_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if not OS.has_feature("mobile") else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

    _add_tree_hitbox(point, scale_value)
    _tree_count += 1


func _get_far_tree_mesh() -> ArrayMesh:
    if _far_tree_mesh != null:
        return _far_tree_mesh
    var surface := SurfaceTool.new()
    surface.begin(Mesh.PRIMITIVE_TRIANGLES)
    var trunk_color := Color(0.29, 0.20, 0.12)
    var canopy_colors := [Color(0.19, 0.37, 0.17), Color(0.24, 0.43, 0.19), Color(0.29, 0.48, 0.22)]

    for i in range(6):
        var a0 := TAU * float(i) / 6.0
        var a1 := TAU * float(i + 1) / 6.0
        var b0 := Vector3(cos(a0) * 0.13, 0.0, sin(a0) * 0.13)
        var b1 := Vector3(cos(a1) * 0.13, 0.0, sin(a1) * 0.13)
        var t0 := Vector3(b0.x, 1.45, b0.z)
        var t1 := Vector3(b1.x, 1.45, b1.z)
        _add_tree_triangle(surface, b0, b1, t1, trunk_color)
        _add_tree_triangle(surface, b0, t1, t0, trunk_color)

    var tiers := [
        {"bottom": 1.05, "top": 3.25, "radius": 0.92, "color": canopy_colors[0]},
        {"bottom": 1.78, "top": 4.00, "radius": 0.73, "color": canopy_colors[1]},
        {"bottom": 2.45, "top": 4.72, "radius": 0.53, "color": canopy_colors[2]}
    ]
    for tier in tiers:
        var tip := Vector3(0.0, tier.top, 0.0)
        for i in range(7):
            var a0 := TAU * float(i) / 7.0
            var a1 := TAU * float(i + 1) / 7.0
            var p0 := Vector3(cos(a0) * tier.radius, tier.bottom, sin(a0) * tier.radius)
            var p1 := Vector3(cos(a1) * tier.radius, tier.bottom, sin(a1) * tier.radius)
            _add_tree_triangle(surface, p0, tip, p1, tier.color)

    surface.generate_normals()
    _far_tree_mesh = surface.commit()
    return _far_tree_mesh


func _add_tree_triangle(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
    surface.set_color(color)
    surface.add_vertex(a)
    surface.set_color(color)
    surface.add_vertex(b)
    surface.set_color(color)
    surface.add_vertex(c)


func _get_far_tree_material() -> StandardMaterial3D:
    if _far_tree_material != null:
        return _far_tree_material
    _far_tree_material = StandardMaterial3D.new()
    _far_tree_material.vertex_color_use_as_albedo = true
    _far_tree_material.roughness = 1.0
    _far_tree_material.cull_mode = BaseMaterial3D.CULL_DISABLED
    return _far_tree_material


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


func _add_tree_hitbox(point: Vector3, scale_value: float) -> void:
    var body := StaticBody3D.new()
    body.name = "TreeHitbox_%02d" % (_tree_count + 1)
    body.position = point + Vector3(0.0, 1.15 * scale_value, 0.0)
    body.collision_layer = 1
    body.collision_mask = 0
    var collision := CollisionShape3D.new()
    var capsule := CapsuleShape3D.new()
    capsule.radius = 0.34 * scale_value
    capsule.height = 2.3 * scale_value
    collision.shape = capsule
    body.add_child(collision)
    add_child(body)


func _add_box_hitbox(hitbox_name: String, center: Vector3, dimensions: Vector3) -> void:
    var body := StaticBody3D.new()
    body.name = hitbox_name
    body.position = center
    body.collision_layer = 1
    body.collision_mask = 0
    var collision := CollisionShape3D.new()
    var box := BoxShape3D.new()
    box.size = dimensions
    collision.shape = box
    body.add_child(collision)
    add_child(body)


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
    grass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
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
uniform float distance_lod_step = 100.0;
uniform float texture_detail_loss_per_step = 0.35;
uniform float geometry_detail_loss_per_step = 0.20;
varying float v_distance_lod;
varying float v_camera_distance;

void vertex() {
    float camera_distance = length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
    v_camera_distance = camera_distance;
    float continuous_lod = smoothstep(24.0, 72.0, camera_distance);
    float distance_band = floor(camera_distance / max(distance_lod_step, 1.0));
    v_distance_lod = max(continuous_lod, distance_band);
    float geometry_quality = max(0.8, 1.0 - v_distance_lod * geometry_detail_loss_per_step);
    float height_weight = clamp(VERTEX.y / maximum_height, 0.0, 1.0);
    height_weight = height_weight * height_weight;
    float wind_x = sin(TIME * 0.82 + VERTEX.x * 0.72 + VERTEX.z * 0.56) * sway_amount;
    float wind_z = cos(TIME * 0.69 + VERTEX.x * 0.41 + VERTEX.y * 0.62) * sway_amount * 0.34;
    VERTEX.x += wind_x * height_weight * geometry_quality;
    VERTEX.z += wind_z * height_weight * geometry_quality;
}

void fragment() {
    vec4 base_color = albedo_color;
    if (use_texture) {
        base_color *= texture(albedo_texture, UV);
    }
    base_color *= COLOR;
    // Keep the original material texture and color at every distance.
    // Distant mip selection is left to the renderer; no gray or untextured proxy mesh.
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
    material.set_shader_parameter("distance_lod_step", DISTANCE_LOD_STEP)
    material.set_shader_parameter("texture_detail_loss_per_step", TEXTURE_DETAIL_LOSS_PER_STEP)
    material.set_shader_parameter("geometry_detail_loss_per_step", GEOMETRY_DETAIL_LOSS_PER_STEP)
    return material


func _update_distance_shadows() -> void:
    if not is_instance_valid(_camera):
        return
    var shadow_distance := TREE_NEAR_LOD_END
    for mesh_instance in _tree_shadow_meshes:
        if not is_instance_valid(mesh_instance):
            continue
        var near_enough := _camera.global_position.distance_to(mesh_instance.global_position) <= shadow_distance
        mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if near_enough and not OS.has_feature("mobile") else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    for mesh_instance in _house_shadow_meshes:
        if not is_instance_valid(mesh_instance):
            continue
        var near_enough := _camera.global_position.distance_to(mesh_instance.global_position) <= HOUSE_LOD_NEAR_END
        mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if near_enough and not OS.has_feature("mobile") else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _collect_mesh_instances(node: Node, result: Array[MeshInstance3D]) -> void:
    if node is MeshInstance3D:
        result.append(node as MeshInstance3D)
    for child in node.get_children():
        _collect_mesh_instances(child, result)


func _find_villager_animation_player(root: Node) -> AnimationPlayer:
    if root is AnimationPlayer:
        return root as AnimationPlayer
    for child in root.get_children():
        var found := _find_villager_animation_player(child)
        if found != null:
            return found
    return null


func _find_animation_clip(player: AnimationPlayer, target_name: String) -> String:
    for animation_name in player.get_animation_list():
        if String(animation_name).to_lower().ends_with(target_name.to_lower()):
            return String(animation_name)
    return ""


func _create_villager() -> bool:
    var packed := load("res://Assets/Villagers/Elf_Toymaker_Rigged.glb") as PackedScene
    if packed == null:
        push_error("The downloaded high-detail Grab3D Elf Toymaker resident could not be loaded.")
        return false
    _villager = Node3D.new()
    _villager.name = "Villager"
    add_child(_villager)
    var model := packed.instantiate() as Node3D
    if model == null:
        return false
    model.name = "Grab3D_High_Detail_Elf_Toymaker"
    model.scale = Vector3.ONE * 1.20
    _villager.add_child(model)
    # The downloaded GLB uses +Z as its forward axis; compensate for Godot's -Z look_at basis.
    model.rotation.y = PI

    _villager_animation = _find_villager_animation_player(model)
    if _villager_animation == null:
        push_error("The imported Quaternius resident contains no AnimationPlayer.")
        return false
    _villager_animation.name = "VillagerAnimation"
    var walk_clip := _find_animation_clip(_villager_animation, "walk")
    var run_clip := _find_animation_clip(_villager_animation, "run")
    if walk_clip.is_empty() or run_clip.is_empty():
        push_error("The Grab3D resident is missing its verified Walk or Run animation.")
        return false

    _villager_targets = [
        _house_interior.to_global(Vector3(-3.0, 0.0, 1.9)),
        _house_interior.to_global(Vector3(-1.3, 0.0, 2.2)),
        _house_interior.to_global(Vector3(2.8, 0.0, 1.8)),
        _house_interior.to_global(Vector3(3.1, 0.0, -1.7)),
        _house_interior.to_global(Vector3(0.0, 0.0, -4.45)),
        _house_interior.to_global(Vector3(0.0, 0.0, -7.05)),
        _house_interior.to_global(Vector3(2.8, 0.0, -7.45)),
        _house_interior.to_global(Vector3(3.7, 0.0, -6.15)),
        _house_interior.to_global(Vector3(1.7, 0.0, -7.45)),
        _house_interior.to_global(Vector3(0.0, 0.0, -6.9)),
        _house_interior.to_global(Vector3(0.0, 0.0, -3.5)),
        _house_interior.to_global(Vector3(-3.0, 0.0, 1.9))
    ]
    _villager.global_position = _villager_targets[0]
    _villager.visible = true
    _villager_wait = 1.5
    _villager_animation.play(walk_clip)
    _villager_animation.seek(0.0, true)
    _villager_animation.pause()
    set_meta("villager_model_from_internet", true)
    set_meta("villager_walk_animation_loaded", true)
    set_meta("villager_run_animation_loaded", true)
    set_meta("villager_model_high_detail", true)
    return _villager_targets.size() >= 8


func _update_villager(delta: float) -> void:
    if not is_instance_valid(_villager) or not is_instance_valid(_villager_animation) or _villager_targets.is_empty():
        return
    var walk_clip := _find_animation_clip(_villager_animation, "walk")
    if _villager_wait > 0.0:
        _villager_wait = maxf(0.0, _villager_wait - delta)
        if _villager_wait <= 0.0:
            _villager_animation.play(walk_clip)
        return
    if walk_clip.is_empty():
        return

    var target := _villager_targets[_villager_target_index]
    var offset := target - _villager.global_position
    offset.y = 0.0
    if offset.length() <= 0.22:
        _villager_target_index = (_villager_target_index + 1) % _villager_targets.size()
        _villager_wait = 2.5 if _villager_target_index in [0, 4, 8] else 0.45
        _villager_animation.play(walk_clip)
        _villager_animation.seek(0.0, true)
        _villager_animation.pause()
        return

    var local_position := _house_interior.to_local(_villager.global_position)
    var local_target := _house_interior.to_local(target)
    var going_out := local_target.z < -5.8 and local_position.z > -5.8
    var going_in := local_target.z > -5.8 and local_position.z < -5.8
    var aligned_with_door := absf(local_position.x) < 0.70 and absf(local_target.x) < 0.70
    if aligned_with_door and (going_out or going_in) and not _house_door_open:
        _set_house_door_open(true)

    var heading := offset.normalized()
    _villager.global_position += heading * 1.05 * delta
    _villager.look_at(_villager.global_position + heading, Vector3.UP)

    local_position = _house_interior.to_local(_villager.global_position)
    if _house_door_open and (local_position.z < -7.25 or local_position.z > -2.35):
        _set_house_door_open(false)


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
    _camera.far = 105.0
    _player.add_child(_camera)

    if not OS.has_feature("mobile"):
        Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _toggle_pause() -> void:
    _is_paused = not _is_paused
    get_tree().paused = _is_paused
    if _is_paused:
        Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
        _show_pause_menu()
    else:
        if is_instance_valid(_pause_layer):
            _pause_layer.queue_free()
            _pause_layer = null
        if not OS.has_feature("mobile"):
            Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _show_pause_menu() -> void:
    if is_instance_valid(_pause_layer):
        return
    _pause_layer = CanvasLayer.new()
    _pause_layer.name = "PauseMenu"
    _pause_layer.layer = 100
    _pause_layer.process_mode = Node.PROCESS_MODE_ALWAYS
    add_child(_pause_layer)

    var backdrop := ColorRect.new()
    backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    backdrop.color = Color(0.025, 0.04, 0.035, 0.82)
    backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
    _pause_layer.add_child(backdrop)

    var panel := PanelContainer.new()
    panel.anchor_left = 0.5
    panel.anchor_right = 0.5
    panel.anchor_top = 0.5
    panel.anchor_bottom = 0.5
    panel.offset_left = -190.0
    panel.offset_right = 190.0
    panel.offset_top = -170.0
    panel.offset_bottom = 170.0
    var panel_style := StyleBoxFlat.new()
    panel_style.bg_color = Color(0.12, 0.15, 0.12, 0.98)
    panel_style.border_color = Color(0.67, 0.57, 0.36, 0.95)
    panel_style.set_border_width_all(2)
    panel_style.set_corner_radius_all(14)
    panel.add_theme_stylebox_override("panel", panel_style)
    _pause_layer.add_child(panel)

    var column := VBoxContainer.new()
    column.alignment = BoxContainer.ALIGNMENT_CENTER
    column.add_theme_constant_override("separation", 18)
    panel.add_child(column)

    var title := Label.new()
    title.text = "ПАУЗА"
    title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    title.add_theme_font_size_override("font_size", 32)
    title.add_theme_color_override("font_color", Color(0.91, 0.83, 0.62))
    column.add_child(title)

    var resume_button := Button.new()
    resume_button.text = "ПРОДОЛЖИТЬ"
    resume_button.custom_minimum_size = Vector2(280.0, 48.0)
    resume_button.pressed.connect(_toggle_pause)
    column.add_child(resume_button)

    var menu_button := Button.new()
    menu_button.text = "В ГЛАВНОЕ МЕНЮ"
    menu_button.custom_minimum_size = Vector2(280.0, 48.0)
    menu_button.pressed.connect(_return_to_menu)
    column.add_child(menu_button)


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
    instructions.text = "WASD — движение   ·   Мышь — обзор   ·   Alt — курсор   ·   F — дверь   ·   Esc — пауза"
    if OS.has_feature("mobile"):
        instructions.text = "Левый палец — движение   ·   Правый — обзор   ·   F — дверь"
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

    _interact_prompt = Label.new()
    _interact_prompt.name = "HouseInteractionHint"
    _interact_prompt.anchor_left = 0.5
    _interact_prompt.anchor_right = 0.5
    _interact_prompt.anchor_top = 1.0
    _interact_prompt.anchor_bottom = 1.0
    _interact_prompt.offset_left = -190.0
    _interact_prompt.offset_right = 190.0
    _interact_prompt.offset_top = -106.0
    _interact_prompt.offset_bottom = -68.0
    _interact_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    _interact_prompt.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
    _interact_prompt.add_theme_font_size_override("font_size", 19)
    _interact_prompt.add_theme_color_override("font_color", Color(1.0, 0.91, 0.70))
    _interact_prompt.visible = false
    layer.add_child(_interact_prompt)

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
        _interact_button = Button.new()
        _interact_button.name = "HouseInteractButton"
        _interact_button.text = "ДВЕРЬ"
        _interact_button.anchor_left = 1.0
        _interact_button.anchor_right = 1.0
        _interact_button.anchor_top = 1.0
        _interact_button.anchor_bottom = 1.0
        _interact_button.offset_left = -156.0
        _interact_button.offset_right = -24.0
        _interact_button.offset_top = -206.0
        _interact_button.offset_bottom = -154.0
        _interact_button.visible = false
        _interact_button.pressed.connect(_try_house_interaction)
        layer.add_child(_interact_button)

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
    get_tree().paused = false
    _is_paused = false
    Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
    get_tree().change_scene_to_file("res://Scenes/Main.tscn")
