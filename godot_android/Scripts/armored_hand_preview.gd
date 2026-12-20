extends Node3D
## Standalone cosmetic first-person gauntlet preview.
## It is deliberately not attached to weapon or attack logic.

const MAT_LEATHER := Color(0.055, 0.075, 0.105)
const MAT_STEEL := Color(0.49, 0.62, 0.70)
const MAT_DARK_STEEL := Color(0.105, 0.16, 0.22)
const MAT_BRONZE := Color(0.47, 0.27, 0.105)
const MAT_GOLD := Color(0.78, 0.57, 0.25)
const MAT_BLUE := Color(0.045, 0.23, 0.68)

var leather: StandardMaterial3D
var steel: StandardMaterial3D
var dark_steel: StandardMaterial3D
var bronze: StandardMaterial3D
var gold: StandardMaterial3D
var blue_gem: StandardMaterial3D
var black: StandardMaterial3D
var preview_mode := true
var _mesh_batches: Dictionary = {}

func _ready() -> void:
    _make_materials()
    _build_gauntlet()
    if preview_mode:
        _setup_preview_lighting()
    var mesh_parts := 0
    for child in get_children():
        if child is MeshInstance3D:
            mesh_parts += 1
    print("ARMORED_HAND_PREVIEW_OK batches=", mesh_parts)

func _setup_preview_lighting() -> void:
    var environment_node := WorldEnvironment.new()
    var environment := Environment.new()
    environment.background_mode = Environment.BG_COLOR
    environment.background_color = Color(0.012, 0.020, 0.038)
    environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    environment.ambient_light_color = Color(0.32, 0.39, 0.52)
    environment.ambient_light_energy = 0.62
    environment_node.environment = environment
    add_child(environment_node)

    var camera := Camera3D.new()
    camera.name = "PreviewCamera"
    camera.position = Vector3(1.25, 0.88, 2.10)
    camera.fov = 38.0
    add_child(camera)
    camera.look_at(Vector3(0.0, 0.0, -0.38), Vector3.UP)
    camera.current = true

    var key_light := DirectionalLight3D.new()
    key_light.name = "PreviewKeyLight"
    key_light.rotation_degrees = Vector3(-42.0, -32.0, 0.0)
    key_light.light_energy = 1.85
    key_light.shadow_enabled = true
    add_child(key_light)

    var fill_light := OmniLight3D.new()
    fill_light.name = "PreviewBlueFill"
    fill_light.position = Vector3(-0.85, 0.55, -0.15)
    fill_light.light_color = Color(0.34, 0.52, 1.0)
    fill_light.light_energy = 0.62
    fill_light.omni_range = 4.4
    add_child(fill_light)

    var rim_light := OmniLight3D.new()
    rim_light.name = "PreviewVioletRim"
    rim_light.position = Vector3(0.75, 0.35, 0.3)
    rim_light.light_color = Color(0.48, 0.34, 1.0)
    rim_light.light_energy = 0.28
    rim_light.omni_range = 3.2
    add_child(rim_light)

func _make_materials() -> void:
    leather = _pbr(MAT_LEATHER, 0.12, 0.78, 0.0)
    steel = _pbr(MAT_STEEL, 0.88, 0.25, 0.0)
    dark_steel = _pbr(MAT_DARK_STEEL, 0.82, 0.31, 0.0)
    bronze = _pbr(MAT_BRONZE, 0.76, 0.34, 0.0)
    gold = _pbr(MAT_GOLD, 0.86, 0.23, 0.0)
    blue_gem = _pbr(MAT_BLUE, 0.62, 0.18, 0.36)
    blue_gem.emission_enabled = true
    blue_gem.emission = Color(0.025, 0.12, 0.62)
    blue_gem.emission_energy_multiplier = 0.32
    black = _pbr(Color(0.018, 0.025, 0.035), 0.34, 0.48, 0.0)

func _pbr(color: Color, metal: float, rough: float, emission: float) -> StandardMaterial3D:
    var material := StandardMaterial3D.new()
    material.metallic = metal
    material.roughness = rough
    if emission > 0.0:
        material.emission_enabled = true
        material.emission = color
        material.emission_energy_multiplier = emission

    # Small baked color texture: subtle grain, worn patches and fine directional scratches.
    # This avoids a flat plastic look without requiring large external texture downloads.
    var noise := FastNoiseLite.new()
    noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
    noise.seed = int(color.r * 10000.0 + color.g * 1000.0 + color.b * 100.0)
    noise.frequency = 0.075
    noise.fractal_octaves = 3
    var image := Image.create(128, 128, false, Image.FORMAT_RGBA8)
    var roughness_image := Image.create(128, 128, false, Image.FORMAT_RGBA8)
    for y in range(128):
        for x in range(128):
            var n := noise.get_noise_2d(float(x), float(y))
            var fine_grain := sin(float(x) * 0.48 + sin(float(y) * 0.08) * 1.7) * 0.018
            var scratch := 1.0
            if (x * 7 + y * 11) % 173 < 2:
                scratch = 0.84
            var factor := clampf(0.94 + n * 0.085 + fine_grain, 0.76, 1.06) * scratch
            image.set_pixel(x, y, Color(
                clampf(color.r * factor, 0.0, 1.0),
                clampf(color.g * factor, 0.0, 1.0),
                clampf(color.b * factor, 0.0, 1.0),
                1.0
            ))
            var rough_factor := clampf(0.88 + n * 0.12, 0.58, 1.0)
            roughness_image.set_pixel(x, y, Color(rough_factor, rough_factor, rough_factor, 1.0))
    material.albedo_color = Color.WHITE
    material.albedo_texture = ImageTexture.create_from_image(image)
    material.roughness_texture = ImageTexture.create_from_image(roughness_image)
    material.uv1_scale = Vector3(2.4, 2.4, 2.4)
    return material

func _mesh_node(node_name: String, mesh: Mesh, pos: Vector3, scl: Vector3, material: Material, rot_deg: Vector3 = Vector3.ZERO) -> void:
    var rotation_radians := Vector3(deg_to_rad(rot_deg.x), deg_to_rad(rot_deg.y), deg_to_rad(rot_deg.z))
    var basis := Basis.from_euler(rotation_radians) * Basis.from_scale(scl)
    var mesh_transform := Transform3D(basis, pos)
    var key := material.get_instance_id()
    var tool: SurfaceTool
    if _mesh_batches.has(key):
        tool = _mesh_batches[key]["tool"] as SurfaceTool
    else:
        tool = SurfaceTool.new()
        tool.begin(Mesh.PRIMITIVE_TRIANGLES)
        _mesh_batches[key] = {"tool": tool, "material": material}
    for surface_index in range(mesh.get_surface_count()):
        tool.append_from(mesh, surface_index, mesh_transform)

func _flush_mesh_batches() -> void:
    var batch_index := 0
    for key in _mesh_batches:
        var batch: Dictionary = _mesh_batches[key]
        var combined_mesh := (batch["tool"] as SurfaceTool).commit()
        if combined_mesh == null:
            continue
        var instance := MeshInstance3D.new()
        instance.name = "ArmoredHand_Batch_%02d" % batch_index
        instance.mesh = combined_mesh
        instance.material_override = batch["material"]
        instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        add_child(instance)
        batch_index += 1
    _mesh_batches.clear()

func _ellipsoid(node_name: String, pos: Vector3, scl: Vector3, material: Material) -> void:
    var mesh := SphereMesh.new()
    mesh.radius = 0.5
    mesh.height = 1.0
    mesh.radial_segments = 24
    mesh.rings = 12
    _mesh_node(node_name, mesh, pos, scl, material)

func _capsule(node_name: String, pos: Vector3, radius: float, height: float, rot: Vector3, material: Material) -> void:
    var mesh := CapsuleMesh.new()
    mesh.radius = radius
    mesh.height = height
    mesh.radial_segments = 16
    mesh.rings = 8
    _mesh_node(node_name, mesh, pos, Vector3.ONE, material, rot)

func _box(node_name: String, pos: Vector3, size: Vector3, rot: Vector3, material: Material) -> void:
    var mesh := BoxMesh.new()
    mesh.size = size
    _mesh_node(node_name, mesh, pos, Vector3.ONE, material, rot)

func _torus(node_name: String, pos: Vector3, outer: float, inner: float, material: Material) -> void:
    var mesh := TorusMesh.new()
    mesh.inner_radius = inner
    mesh.outer_radius = outer
    mesh.rings = 32
    mesh.ring_segments = 12
    _mesh_node(node_name, mesh, pos, Vector3.ONE, material, Vector3(90.0, 0.0, 0.0))

func _add_glove_base_sphere(combiner: CSGCombiner3D, node_name: String, pos: Vector3, dimensions: Vector3) -> void:
    var shape := CSGSphere3D.new()
    shape.name = node_name
    shape.radius = 0.5
    shape.radial_segments = 18
    shape.rings = 12
    shape.smooth_faces = true
    shape.scale = dimensions
    shape.position = pos
    shape.material = leather
    shape.operation = CSGShape3D.OPERATION_UNION
    combiner.add_child(shape)

func _add_glove_base_cylinder(combiner: CSGCombiner3D, node_name: String, pos: Vector3, radius: float, height: float, rot_deg: Vector3) -> void:
    var shape := CSGCylinder3D.new()
    shape.name = node_name
    shape.radius = radius
    shape.height = height
    shape.sides = 18
    shape.smooth_faces = true
    shape.position = pos
    shape.rotation_degrees = rot_deg
    shape.material = leather
    shape.operation = CSGShape3D.OPERATION_UNION
    combiner.add_child(shape)

func _build_continuous_glove_base() -> void:
    # CSG union makes the leather forearm, palm, four fingers and thumb a
    # single continuous surface instead of overlapping independent capsules.
    var combiner := CSGCombiner3D.new()
    combiner.name = "ContinuousLeatherHand"
    combiner.operation = CSGShape3D.OPERATION_UNION
    combiner.material_override = leather
    combiner.use_collision = false
    combiner.calculate_tangents = true
    combiner.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    add_child(combiner)

    # Forearm and wrist are one rounded base that flows directly into the palm.
    _add_glove_base_cylinder(combiner, "ForearmCore", Vector3(0.0, 0.0, 0.15), 0.165, 0.88, Vector3(90.0, 0.0, 0.0))
    _add_glove_base_sphere(combiner, "ForearmWristEnd", Vector3(0.0, 0.0, -0.29), Vector3(0.33, 0.33, 0.33))
    _add_glove_base_sphere(combiner, "ForearmRearEnd", Vector3(0.0, 0.0, 0.59), Vector3(0.33, 0.33, 0.33))
    _add_glove_base_sphere(combiner, "PalmUnion", Vector3(0.0, 0.0, -0.615), Vector3(0.68, 0.28, 0.70))

    # Finger roots overlap the palm. Their shafts and end caps are unioned,
    # and the web spaces are bridged with the same leather surface.
    var finger_x: Array[float] = [-0.160, -0.054, 0.054, 0.160]
    var finger_lengths: Array[float] = [0.315, 0.405, 0.375, 0.315]
    for i in range(4):
        var x: float = finger_x[i]
        var finger_length: float = finger_lengths[i]
        var root_z := -0.805 - (0.018 if i == 1 or i == 2 else 0.0)
        _add_glove_base_cylinder(
            combiner,
            "FingerBase_%d" % i,
            Vector3(x, -0.012, root_z - finger_length * 0.5),
            0.056,
            finger_length,
            Vector3(90.0, 0.0, 0.0)
        )
        _add_glove_base_sphere(combiner, "FingerRoot_%d" % i, Vector3(x, -0.012, root_z), Vector3(0.116, 0.116, 0.116))
        _add_glove_base_sphere(combiner, "FingerTip_%d" % i, Vector3(x, -0.012, root_z - finger_length), Vector3(0.094, 0.094, 0.094))

    for i in range(3):
        var web_x: float = (finger_x[i] + finger_x[i + 1]) * 0.5
        _add_glove_base_sphere(combiner, "FingerWeb_%d" % i, Vector3(web_x, -0.015, -0.795), Vector3(0.13, 0.13, 0.19))

    # The thumb grows diagonally from the palm instead of floating beside it.
    _add_glove_base_sphere(combiner, "ThumbRoot", Vector3(0.205, -0.01, -0.565), Vector3(0.20, 0.16, 0.23))
    _add_glove_base_cylinder(combiner, "ThumbBase", Vector3(0.265, -0.01, -0.635), 0.061, 0.27, Vector3(68.0, 0.0, -42.0))
    _add_glove_base_sphere(combiner, "ThumbTip", Vector3(0.335, -0.015, -0.735), Vector3(0.105, 0.105, 0.105))

func _build_gauntlet() -> void:
    _build_continuous_glove_base()
    _ellipsoid("ForearmTopPadding", Vector3(0.0, 0.135, 0.10), Vector3(0.255, 0.075, 0.48), black)

    # Overlapping, tapered-looking armor scales across the forearm.
    _ellipsoid("ForearmPlateRear", Vector3(0.0, 0.192, 0.34), Vector3(0.235, 0.070, 0.18), dark_steel)
    _ellipsoid("ForearmPlateMiddle", Vector3(0.0, 0.203, 0.09), Vector3(0.245, 0.075, 0.19), steel)
    _ellipsoid("ForearmPlateFront", Vector3(0.0, 0.197, -0.16), Vector3(0.225, 0.068, 0.17), dark_steel)

    # Raised ribs, brass piping and rivets.
    for z in [0.43, 0.18, -0.07, -0.29]:
        _torus("BronzeArmorSeam", Vector3(0.0, 0.0, z), 0.174, 0.153, bronze)
    for x in [-0.145, 0.145]:
        for z in [0.32, 0.07, -0.18]:
            _ellipsoid("GoldRivet", Vector3(x, 0.195, z), Vector3(0.026, 0.018, 0.026), gold)

    # Wrist guard with a dark inset and a narrow polished edge.
    _ellipsoid("WristGuardBase", Vector3(0.0, 0.19, -0.34), Vector3(0.245, 0.075, 0.145), bronze)
    _ellipsoid("WristGuardSteelFace", Vector3(0.0, 0.235, -0.35), Vector3(0.205, 0.055, 0.105), steel)
    _box("WristEtchedLine", Vector3(0.0, 0.291, -0.35), Vector3(0.17, 0.006, 0.012), Vector3.ZERO, gold)

    # Palm armour sits on the fused leather base, not on separate floating parts.
    _ellipsoid("PalmArmorBacking", Vector3(0.0, 0.105, -0.615), Vector3(0.300, 0.060, 0.275), dark_steel)
    _ellipsoid("PalmMainPlate", Vector3(0.0, 0.145, -0.615), Vector3(0.235, 0.052, 0.205), steel)
    _ellipsoid("PalmCenterInlay", Vector3(0.0, 0.190, -0.615), Vector3(0.075, 0.016, 0.115), bronze)

    # Metal knuckles and small dorsal inlays decorate the continuous fingers.
    var finger_x: Array[float] = [-0.160, -0.054, 0.054, 0.160]
    var finger_lengths: Array[float] = [0.315, 0.405, 0.375, 0.315]
    var finger_roots: Array[float] = []
    for i in range(4):
        var x: float = finger_x[i]
        var finger_length: float = finger_lengths[i]
        var root_z := -0.805 - (0.018 if i == 1 or i == 2 else 0.0)
        finger_roots.append(root_z)
        _ellipsoid("KnucklePlate_%d" % i, Vector3(x, 0.050, root_z - 0.015), Vector3(0.046, 0.018, 0.036), steel)
        _ellipsoid("FingerArmorInset_%d" % i, Vector3(x, 0.044, root_z - finger_length * 0.43), Vector3(0.030, 0.012, 0.060), dark_steel)
        _ellipsoid("FingerTipCap_%d" % i, Vector3(x, 0.026, root_z - finger_length + 0.025), Vector3(0.028, 0.014, 0.035), steel)
        _ellipsoid("FingerRivet_%d" % i, Vector3(x, 0.078, root_z - 0.015), Vector3(0.009, 0.007, 0.009), gold)

    # A compact articulated thumb plate follows the fused thumb underneath.
    _ellipsoid("ThumbArmor", Vector3(0.295, 0.060, -0.615), Vector3(0.052, 0.022, 0.062), steel)
    _ellipsoid("ThumbTipPlate", Vector3(0.325, 0.035, -0.700), Vector3(0.043, 0.022, 0.055), dark_steel)

    # Knuckle rail and ornate blue crest; all details are static cosmetic geometry.
    _ellipsoid("KnuckleRail", Vector3(0.0, 0.105, -0.735), Vector3(0.285, 0.040, 0.070), bronze)
    _ellipsoid("CrestMount", Vector3(0.0, 0.180, -0.525), Vector3(0.112, 0.045, 0.125), gold)
    _ellipsoid("CrestDarkSocket", Vector3(0.0, 0.218, -0.525), Vector3(0.084, 0.026, 0.098), black)
    _ellipsoid("BlueCrestGem", Vector3(0.0, 0.245, -0.525), Vector3(0.050, 0.026, 0.068), blue_gem)

    # Fine decorative bars and small fasteners.
    for side in [-1.0, 1.0]:
        _box("CuffEngraving", Vector3(side * 0.12, 0.205, 0.415), Vector3(0.012, 0.012, 0.105), Vector3(0.0, 0.0, side * 12.0), gold)
        _ellipsoid("CuffStud", Vector3(side * 0.13, 0.19, 0.39), Vector3(0.025, 0.022, 0.025), gold)

    # Small layered shoulder of the gauntlet gives the wrist a finished silhouette.
    _ellipsoid("OuterWristWing_L", Vector3(-0.19, 0.09, -0.30), Vector3(0.10, 0.045, 0.16), dark_steel)
    _ellipsoid("OuterWristWing_R", Vector3(0.19, 0.09, -0.30), Vector3(0.10, 0.045, 0.16), dark_steel)

    # Decorative vambrace spine: a dark inset, a bronze border and thin gilded rails.
    _ellipsoid("VambraceSpineShadow", Vector3(0.0, 0.258, 0.10), Vector3(0.072, 0.018, 0.345), black)
    _ellipsoid("VambraceSpineBronze", Vector3(0.0, 0.274, 0.10), Vector3(0.046, 0.012, 0.305), bronze)
    _ellipsoid("VambraceSpineSteel", Vector3(0.0, 0.285, 0.10), Vector3(0.026, 0.009, 0.265), steel)
    for side in [-1.0, 1.0]:
        _box("VambraceGoldPinstripe", Vector3(side * 0.092, 0.265, 0.10), Vector3(0.009, 0.008, 0.36), Vector3(0.0, 0.0, side * 2.0), gold)
        _ellipsoid("VambraceSideRivet", Vector3(side * 0.177, 0.168, 0.09), Vector3(0.022, 0.018, 0.022), gold)

    # Fine engraved geometry on the back of the hand, arranged like an ornamental crest.
    _box("PalmFiligreeStem", Vector3(0.0, 0.213, -0.60), Vector3(0.010, 0.006, 0.205), Vector3.ZERO, gold)
    _box("PalmFiligreeCrossbar", Vector3(0.0, 0.214, -0.60), Vector3(0.155, 0.006, 0.010), Vector3.ZERO, gold)
    _box("PalmFiligreeDiagonalL", Vector3(-0.047, 0.213, -0.60), Vector3(0.010, 0.006, 0.105), Vector3(0.0, 0.0, -32.0), gold)
    _box("PalmFiligreeDiagonalR", Vector3(0.047, 0.213, -0.60), Vector3(0.010, 0.006, 0.105), Vector3(0.0, 0.0, 32.0), gold)
    _ellipsoid("CrestSideGem_L", Vector3(-0.105, 0.207, -0.525), Vector3(0.018, 0.012, 0.025), blue_gem)
    _ellipsoid("CrestSideGem_R", Vector3(0.105, 0.207, -0.525), Vector3(0.018, 0.012, 0.025), blue_gem)

    # Small tip studs finish the smooth continuous finger silhouette.
    for i in range(4):
        var x: float = finger_x[i]
        _ellipsoid("FingerTipRivet_%d" % i, Vector3(x, 0.043, finger_roots[i] - finger_lengths[i] + 0.025), Vector3(0.010, 0.008, 0.010), gold)

    # Thumb clasp and side vents make the silhouette read as articulated armor, not a solid glove.
    _ellipsoid("ThumbClaspBase", Vector3(0.355, 0.044, -0.545), Vector3(0.035, 0.020, 0.060), bronze)
    _ellipsoid("ThumbClaspStud", Vector3(0.365, 0.062, -0.545), Vector3(0.014, 0.010, 0.022), gold)
    for side in [-1.0, 1.0]:
        for vent in range(3):
            _box("WristVent", Vector3(side * 0.212, 0.228, -0.29 - float(vent) * 0.035), Vector3(0.020, 0.006, 0.008), Vector3(0.0, 0.0, side * 10.0), black)

    # Three stacked bands at the cuff and tiny studs finish the rear silhouette.
    for band_z in [0.34, 0.385, 0.43]:
        _box("CuffBandInlay", Vector3(0.0, 0.218, band_z), Vector3(0.17, 0.008, 0.010), Vector3.ZERO, gold)
    _ellipsoid("CuffCenterSeal", Vector3(0.0, 0.235, 0.445), Vector3(0.045, 0.018, 0.038), blue_gem)

    _flush_mesh_batches()
