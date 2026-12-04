extends Node3D
## 3D-комната: 60 FPS на Godot 4.7 GL Compatibility, детализированные 3D-модели комплектующих,
## корпус без стекла (стекло докупается отдельно) и кнопка связки ПК с монитором.

@onready var player: CharacterBody3D = $Player
@onready var room_light: OmniLight3D = $RoomLight
@onready var architecture: Node3D = $Architecture
@onready var props: Node3D = $Props
@onready var items_container: Node3D = $Items
@onready var boxes_container: Node3D = $Boxes
@onready var hud: CanvasLayer = $GameHUD

var _pc_case_body: RigidBody3D
var _pc_case_internals: Node3D
var _pc_glass_mesh: MeshInstance3D
var _pc_rgb_mesh: MeshInstance3D
var _pc_rgb_light: OmniLight3D
var _mon_screen_mesh: MeshInstance3D
var _cable_mesh: MeshInstance3D
var _trash_pos := Vector3.ZERO
var _trash_lid_pivot: Node3D
var _trash_open := false
var _snow_particles: CPUParticles3D
var _phys_mat: PhysicsMaterial
var _desk_top_y: float = 0.82
var _desk_z: float = -2.4

func _ready() -> void:
	_phys_mat = PhysicsMaterial.new()
	_phys_mat.bounce = 0.0
	_phys_mat.friction = 0.95

	GameState.state_changed.connect(_sync_room_visuals)
	player.target_changed.connect(hud.set_interact_hint)
	player.hand_changed.connect(hud.set_hand_label)
	player.tap_static_object.connect(_on_tap_static_object)
	player.dropped_held_body.connect(_on_dropped_held_body)

	_build_room_geometry()
	_spawn_movable_props()
	_sync_room_visuals()

func _exit_tree() -> void:
	if GameState.state_changed.is_connected(_sync_room_visuals):
		GameState.state_changed.disconnect(_sync_room_visuals)

func _make_tile_mat() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.70, 0.68, 0.63))
	img.fill_rect(Rect2i(0, 0, 64, 2), Color(0.55, 0.54, 0.50))
	img.fill_rect(Rect2i(0, 0, 2, 64), Color(0.55, 0.54, 0.50))
	var tex := ImageTexture.create_from_image(img)
	mat.albedo_texture = tex
	mat.uv1_scale = Vector3(12, 12, 12)
	mat.roughness = 0.55
	return mat

func _make_parquet_mat() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.38, 0.26, 0.17))
	for y in range(64):
		if y % 16 == 0:
			img.fill_rect(Rect2i(0, y, 64, 1), Color(0.24, 0.16, 0.10))
	for x in range(0, 64, 32):
		img.fill_rect(Rect2i(x, 0, 1, 64), Color(0.26, 0.17, 0.11))
	var tex := ImageTexture.create_from_image(img)
	mat.albedo_texture = tex
	mat.uv1_scale = Vector3(8, 8, 8)
	mat.roughness = 0.45
	mat.metallic = 0.05
	return mat

func _make_mat(color: Color, roughness: float = 0.7, metallic: float = 0.0, emission_energy: float = 0.0, alpha: float = 1.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness
	mat.metallic = metallic
	if alpha < 0.99:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color.a = alpha
	if emission_energy > 0.0:
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = emission_energy
	return mat

func _make_box(parent: Node3D, pos: Vector3, size: Vector3, mat: Material, interact_type := "", interact_label := "", rot := Vector3.ZERO) -> MeshInstance3D:
	var body := StaticBody3D.new()
	body.position = pos
	body.rotation = rot
	if not interact_type.is_empty():
		body.set_meta("interact_type", interact_type)
		body.set_meta("interact_label", interact_label)

	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	body.add_child(col)

	var mesh := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	bm.material = mat
	mesh.mesh = bm
	body.add_child(mesh)

	parent.add_child(body)
	return mesh

func _add_part_box(parent: Node3D, pos: Vector3, size: Vector3, color: Color, metallic: float = 0.2, rough: float = 0.4, rot := Vector3.ZERO) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	bm.material = _make_mat(color, rough, metallic)
	mi.mesh = bm
	mi.position = pos
	mi.rotation_degrees = rot
	parent.add_child(mi)

func _add_part_cyl(parent: Node3D, pos: Vector3, radius: float, height: float, color: Color, rot := Vector3.ZERO, metallic: float = 0.5, rough: float = 0.3) -> void:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius
	cm.height = height
	cm.radial_segments = 16
	cm.material = _make_mat(color, rough, metallic)
	mi.mesh = cm
	mi.position = pos
	mi.rotation_degrees = rot
	parent.add_child(mi)

func _spawn_glb(parent: Node3D, res_path: String, pos: Vector3, target_height: float, rot_y_deg: float = 0.0) -> bool:
	if not ResourceLoader.exists(res_path):
		return false
	var packed := load(res_path) as PackedScene
	if packed == null:
		return false
	var inst := packed.instantiate() as Node3D
	if inst == null:
		return false

	var pivot := Node3D.new()
	pivot.position = pos
	pivot.rotation_degrees.y = rot_y_deg
	pivot.add_child(inst)
	parent.add_child(pivot)

	var aabb := _get_local_aabb(inst, Transform3D.IDENTITY)
	if aabb.size.y > 0.001:
		var s: float = target_height / aabb.size.y
		inst.scale = Vector3(s, s, s)
		var center := aabb.get_center()
		inst.position = Vector3(-center.x * s, -aabb.position.y * s, -center.z * s)
	return true

func _get_local_aabb(node: Node3D, parent_xform: Transform3D) -> AABB:
	var cur_xform: Transform3D = parent_xform * node.transform
	var result := AABB()
	var first := true
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh:
			result = cur_xform * mi.get_aabb()
			first = false
	for child in node.get_children():
		if child is Node3D:
			var sub := _get_local_aabb(child as Node3D, cur_xform)
			if sub.size != Vector3.ZERO:
				if first:
					result = sub
					first = false
				else:
					result = result.merge(sub)
	return result

func _build_room_geometry() -> void:
	for c in architecture.get_children():
		c.queue_free()
	for c in props.get_children():
		c.queue_free()

	var sz: String = GameState.room_config["size"]
	var is_two_story := (sz == "Большая двухэтажная")
	var scale := 1.0 if sz == "Маленькая" else (1.35 if sz == "Средняя" else 1.75)
	var w := 6.5 * scale
	var d := 6.5 * scale
	var h := 6.4 if is_two_story else 3.8

	var floor_mat := _make_tile_mat()
	var wall_light := _make_mat(Color(0.76, 0.73, 0.50), 0.85)
	var wall_accent := _make_mat(Color(0.76, 0.73, 0.50), 0.85)
	var ceil_mat := _make_mat(Color(0.94, 0.95, 0.96), 0.9)
	var trim_mat := _make_mat(Color(0.10, 0.11, 0.13), 0.4, 0.2)

	# Пол 0.6м + стены + плинтусы + коврик + окно
	_make_box(architecture, Vector3(0, -0.3, 0), Vector3(w, 0.6, d), floor_mat)
	_make_box(architecture, Vector3(0, h + 0.1, 0), Vector3(w, 0.2, d), ceil_mat)
	_make_box(architecture, Vector3(0, h / 2.0, -d / 2.0), Vector3(w, h, 0.3), wall_accent)
	_make_box(architecture, Vector3(0, h / 2.0, d / 2.0), Vector3(w, h, 0.3), wall_light)
	_make_box(architecture, Vector3(-w / 2.0, h / 2.0, 0), Vector3(0.3, h, d), wall_light)
	_make_box(architecture, Vector3(w / 2.0, h / 2.0, 0), Vector3(0.3, h, d), wall_light)

	_make_box(architecture, Vector3(0, 0.05, -d / 2.0 + 0.17), Vector3(w, 0.10, 0.04), trim_mat)
	_make_box(architecture, Vector3(0, 0.008, -d / 2.0 + 1.35), Vector3(3.4, 0.015, 2.3), _make_mat(Color(0.12, 0.13, 0.17), 0.95))
	_make_box(architecture, Vector3(w / 2.0 - 0.16, 2.0, 0.8), Vector3(0.04, 1.5, 1.8), _make_mat(Color(0.68, 0.85, 1.0), 0.1, 0.0, 1.2))
	_make_box(architecture, Vector3(0, h - 0.04, -0.3), Vector3(1.1, 0.06, 1.1), _make_mat(Color(1.0, 0.97, 0.90), 0.2, 0.0, 1.8))

	if is_two_story:
		_make_box(architecture, Vector3(w * 0.16, 3.0, -d * 0.22), Vector3(w * 0.65, 0.18, d * 0.52), floor_mat)
		_make_box(architecture, Vector3(-w * 0.28, 1.5, 0.3), Vector3(1.3, 0.14, 4.6), floor_mat, "", "", Vector3(0.68, 0, 0))

	_desk_z = -d / 2.0 + 0.95
	_desk_top_y = 0.82

	# Стол
	_make_box(architecture, Vector3(0.0, _desk_top_y - 0.06, _desk_z), Vector3(2.5, 0.12, 1.15), _make_mat(Color(0.14, 0.15, 0.18), 0.4, 0.2))
	_make_box(architecture, Vector3(0.0, _desk_top_y + 0.015, _desk_z - 0.55), Vector3(2.4, 0.025, 0.025), _make_mat(Color(1.0, 0.55, 0.0), 0.2, 0.0, 1.8))
	var leg_mat := _make_mat(Color(0.08, 0.09, 0.11), 0.3, 0.8)
	for lx in [-1.15, 1.15]:
		for lz in [_desk_z - 0.50, _desk_z + 0.50]:
			_make_box(architecture, Vector3(lx, (_desk_top_y - 0.12) * 0.5, lz), Vector3(0.07, _desk_top_y - 0.12, 0.07), leg_mat)

	_spawn_glb(props, "res://assets/models/office_chair.glb", Vector3(-0.2, 0.0, _desk_z + 1.08), 1.02, 180.0)
	# Быстрое лёгкое растение в горшке (без тяжёлого 1.5МБ GLB, чтобы комната открывалась мгновенно)
	var plant_pos := Vector3(-w / 2.0 + 0.65, 0.0, -d / 2.0 + 0.65)
	_add_part_cyl(props, plant_pos + Vector3(0, 0.22, 0), 0.22, 0.44, Color(0.55, 0.32, 0.20), Vector3.ZERO, 0.1, 0.7)
	_add_part_cyl(props, plant_pos + Vector3(0, 0.75, 0), 0.04, 0.7, Color(0.28, 0.18, 0.10))
	_add_part_box(props, plant_pos + Vector3(0, 1.05, 0), Vector3(0.45, 0.45, 0.45), Color(0.14, 0.48, 0.20), 0.0, 0.8)
	_spawn_glb(props, "res://assets/models/shelf.glb", Vector3(1.85, 1.45, -d / 2.0 + 0.32), 0.95, 0.0)

	# Монитор + кабель связи с ПК
	_make_box(architecture, Vector3(-0.25, _desk_top_y + 0.11, _desk_z - 0.24), Vector3(0.10, 0.22, 0.10), leg_mat)
	_make_box(architecture, Vector3(-0.25, _desk_top_y + 0.38, _desk_z - 0.26), Vector3(GameState.pc["monitor_w"] + 0.05, 0.53, 0.03), leg_mat)
	_mon_screen_mesh = _make_box(architecture, Vector3(-0.25, _desk_top_y + 0.38, _desk_z - 0.23), Vector3(GameState.pc["monitor_w"], 0.48, 0.02), _make_mat(Color(0.03, 0.04, 0.06), 0.1, 0.2), "monitor", "Монитор ПК (Тапните для ОС)")
	_cable_mesh = _make_box(architecture, Vector3(0.25, _desk_top_y + 0.02, _desk_z - 0.25), Vector3(0.95, 0.02, 0.02), _make_mat(Color(0.1, 0.7, 1.0), 0.3, 0.0, 1.4))

	_spawn_movable_pc_case(Vector3(0.74, _desk_top_y + 0.33, _desk_z - 0.08))

	# Зелёная мусорка с открывающейся крышкой (как в оригинале!)
	_trash_pos = Vector3(1.75, 0.0, _desk_z)
	_make_box(architecture, Vector3(_trash_pos.x, 0.30, _trash_pos.z), Vector3(0.55, 0.60, 0.55), _make_mat(Color(0.05, 0.62, 0.28), 0.5), "trash", "Мусорка (Тап — открыть/закрыть крышку)")
	_trash_lid_pivot = Node3D.new()
	_trash_lid_pivot.position = Vector3(_trash_pos.x, 0.61, _desk_z - 0.27)
	architecture.add_child(_trash_lid_pivot)
	_make_box(_trash_lid_pivot, Vector3(0, 0.02, 0.27), Vector3(0.58, 0.04, 0.58), _make_mat(Color(0.04, 0.52, 0.22), 0.45), "trash", "Крышка мусорки (Тап — открыть/закрыть)")

	# Снежинки/холодный воздух из кондиционера при температуре <= 5°C
	_snow_particles = CPUParticles3D.new()
	_snow_particles.position = Vector3(w / 2.0 - 0.5, 2.3, -0.5)
	_snow_particles.amount = 36
	_snow_particles.lifetime = 2.2
	_snow_particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_snow_particles.emission_box_extents = Vector3(0.2, 0.1, 0.45)
	_snow_particles.gravity = Vector3(-0.6, -1.2, 0.0)
	var smesh := BoxMesh.new()
	smesh.size = Vector3(0.04, 0.04, 0.04)
	_snow_particles.mesh = smesh
	_snow_particles.emitting = (GameState.room_temp <= 5)
	props.add_child(_snow_particles)

	_make_box(architecture, Vector3(w / 2.0 - 0.22, 2.5, -0.5), Vector3(0.22, 0.35, 1.0), _make_mat(Color(0.92, 0.94, 0.96), 0.3), "ac", "Кондиционер (-20°C .. +30°C)")
	# Неоновый постер на левой стене + ручка двери + рама окна
	_make_box(architecture, Vector3(-w / 2.0 + 0.17, 1.9, 1.4), Vector3(0.03, 0.9, 0.65), _make_mat(Color(0.08, 0.09, 0.12), 0.4))
	_make_box(architecture, Vector3(-w / 2.0 + 0.19, 1.9, 1.4), Vector3(0.01, 0.78, 0.55), _make_mat(Color(0.18, 0.55, 1.0), 0.2, 0.0, 1.5))
	_make_box(architecture, Vector3(-w / 2.0 + 0.22, 1.05, -0.45), Vector3(0.06, 0.04, 0.14), _make_mat(Color(0.82, 0.84, 0.88), 0.2, 0.9))
	_make_box(architecture, Vector3(-w / 2.0 + 0.17, 1.35, 0.5), Vector3(0.04, 0.18, 0.12), _make_mat(Color(0.96, 0.96, 0.96), 0.3), "light", "Выключатель света")
	_make_box(architecture, Vector3(-w / 2.0 + 0.17, 1.05, -0.8), Vector3(0.08, 2.1, 1.0), _make_mat(Color(0.38, 0.24, 0.12), 0.6), "door", "Дверь доставки (Магазин)")

	if not GameState.room_config["hardcore"]:
		_make_box(architecture, Vector3(-1.6, 1.85, -d / 2.0 + 0.18), Vector3(1.3, 0.85, 0.03), _make_mat(Color(0.09, 0.30, 0.72), 0.45), "blueprint", "Blueprint (Схема сборки ПК)")

func _spawn_movable_pc_case(pos: Vector3) -> void:
	_pc_case_body = RigidBody3D.new()
	_pc_case_body.position = pos
	_pc_case_body.mass = 4.5
	_pc_case_body.lock_rotation = true
	_pc_case_body.continuous_cd = true
	_pc_case_body.linear_damp = 2.0
	_pc_case_body.physics_material_override = _phys_mat
	_pc_case_body.gravity_scale = 1.0 if GameState.room_config["gravity"] else 0.0
	_pc_case_body.set_meta("movable", true)
	_pc_case_body.set_meta("item_kind", "pc_case")
	_pc_case_body.set_meta("item_name", "Корпус ПК")
	_pc_case_body.set_meta("interact_type", "pc")
	_pc_case_body.set_meta("interact_label", "Корпус ПК (Зажмите чтобы перенести / Тап — Вкл)")

	var case_col := CollisionShape3D.new()
	var case_sh := BoxShape3D.new()
	case_sh.size = Vector3(0.46, 0.62, 0.56)
	case_col.shape = case_sh
	_pc_case_body.add_child(case_col)

	var frame_mat := _make_mat(Color(0.10, 0.11, 0.14), 0.3, 0.8)
	for part in [
		[Vector3(0, -0.29, 0), Vector3(0.44, 0.04, 0.54)],
		[Vector3(0, 0.29, 0), Vector3(0.44, 0.04, 0.54)],
		[Vector3(0.20, 0, 0), Vector3(0.04, 0.56, 0.54)],
		[Vector3(0, 0, -0.25), Vector3(0.44, 0.56, 0.04)],
		[Vector3(0, 0, 0.25), Vector3(0.44, 0.56, 0.04)]
	]:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = part[1]
		bm.material = frame_mat
		mi.mesh = bm
		mi.position = part[0]
		_pc_case_body.add_child(mi)

	# Боковое стекло (по умолчанию скрыто! Появляется только после покупки стекла)
	_pc_glass_mesh = MeshInstance3D.new()
	var gbm := BoxMesh.new()
	gbm.size = Vector3(0.015, 0.54, 0.50)
	gbm.material = _make_mat(Color(0.65, 0.82, 0.95), 0.05, 0.1, 0.0, 0.25)
	_pc_glass_mesh.mesh = gbm
	_pc_glass_mesh.position = Vector3(-0.21, 0, 0)
	_pc_glass_mesh.visible = GameState.pc["has_glass"]
	_pc_case_body.add_child(_pc_glass_mesh)

	_pc_case_internals = Node3D.new()
	_pc_case_body.add_child(_pc_case_internals)

	_pc_rgb_mesh = MeshInstance3D.new()
	var rbm := BoxMesh.new()
	rbm.size = Vector3(0.45, 0.03, 0.55)
	rbm.material = _make_mat(GameState.pc["rgb_color"], 0.1, 0.0, 2.0)
	_pc_rgb_mesh.mesh = rbm
	_pc_rgb_mesh.position = Vector3(0, 0.27, 0)
	_pc_case_body.add_child(_pc_rgb_mesh)

	_pc_rgb_light = OmniLight3D.new()
	_pc_rgb_light.position = Vector3(0, 0.1, 0.15)
	_pc_rgb_light.omni_range = 2.4
	_pc_rgb_light.light_energy = 1.0
	_pc_case_body.add_child(_pc_rgb_light)

	items_container.add_child(_pc_case_body)

## Создаёт детализированную 3D-модель любой комплектующей прямо на сцене!

func _add_fan_blades(parent: Node3D, pos: Vector3, radius: float, hub_col := Color(0.75, 0.78, 0.82)) -> void:
	_add_part_cyl(parent, pos, radius, 0.008, Color(0.05, 0.06, 0.07), Vector3.ZERO, 0.3, 0.5)
	_add_part_cyl(parent, pos + Vector3(0, 0.003, 0), radius * 0.34, 0.010, hub_col, Vector3.ZERO, 0.8, 0.25)
	for b in range(8):
		var ang := float(b) * (TAU / 8.0)
		var bx := cos(ang) * radius * 0.58
		var bz := sin(ang) * radius * 0.58
		_add_part_box(parent, pos + Vector3(bx, 0.003, bz), Vector3(radius * 0.55, 0.004, radius * 0.16), Color(0.14, 0.15, 0.18), 0.4, 0.4, Vector3(18, -rad_to_deg(ang), 0))

func _add_gpu_pcb_and_bracket(parent: Node3D, w: float, thick: float, length: float, side_label: String, side_col: Color) -> void:
	# Чёрная PCB + золотая гребёнка PCIe сбоку + детали на обратной стороне (как на фото 17836!)
	_add_part_box(parent, Vector3(0, -thick * 0.42, 0), Vector3(w * 0.96, 0.008, length * 0.96), Color(0.06, 0.06, 0.07), 0.2, 0.5)
	_add_part_box(parent, Vector3(-w * 0.52, -thick * 0.42, -0.02), Vector3(0.016, 0.006, 0.13), Color(0.88, 0.70, 0.16), 0.9, 0.2)
	# Детали на обратной стороне платы (рамка GPU, SMD-элементы)
	_add_part_box(parent, Vector3(0, -thick * 0.48, -0.02), Vector3(0.042, 0.003, 0.042), Color(0.18, 0.18, 0.20), 0.5, 0.4)
	_add_part_box(parent, Vector3(0.02, -thick * 0.48, 0.06), Vector3(0.05, 0.003, 0.012), Color(0.75, 0.78, 0.82), 0.6, 0.4)
	# L-образная металлическая I/O планка сзади
	_add_part_box(parent, Vector3(0, 0, length * 0.5 + 0.004), Vector3(w + 0.016, thick + 0.012, 0.006), Color(0.76, 0.78, 0.82), 0.85, 0.25)
	_add_part_box(parent, Vector3(-w * 0.5 - 0.012, 0, length * 0.5 + 0.014), Vector3(0.024, 0.014, 0.020), Color(0.76, 0.78, 0.82), 0.85, 0.25)
	# Боковая надпись GEFORCE GTX / RTX / RADEON
	var lbl := Label3D.new()
	lbl.text = side_label
	lbl.position = Vector3(w * 0.505, 0.002, 0)
	lbl.rotation_degrees = Vector3(0, 90, 0)
	lbl.pixel_size = 0.0018
	lbl.font_size = 18
	lbl.modulate = side_col
	parent.add_child(lbl)

func _add_part_label(parent: Node3D, text_str: String, pos: Vector3, rot := Vector3(-90, 0, 0), px_size: float = 0.0025) -> void:
	var lbl := Label3D.new()
	lbl.text = text_str
	lbl.position = pos
	lbl.rotation_degrees = rot
	lbl.pixel_size = px_size
	lbl.font_size = 18
	lbl.modulate = Color(0.95, 0.97, 1.0)
	parent.add_child(lbl)

func _build_component_visual(parent: Node3D, item_data: Dictionary) -> void:
	var cat: String = item_data.get("cat", "")
	var item_id: String = item_data.get("id", "")
	var item_name: String = item_data.get("name", "")
	var price: float = float(item_data.get("price", 50))
	var is_btc: bool = (item_data.get("cur", "USD") == "BTC")
	var is_high_end: bool = is_btc or price >= 450.0
	var accent_col := Color(1.0, 0.55, 0.0) if is_btc else (Color(0.15, 0.72, 1.0) if is_high_end else Color(0.25, 0.78, 0.35))

	match cat:
		"Процессор":
			var sock: String = item_data.get("socket", "LGA1151")
			var is_amd: bool = ("Ryzen" in item_name) or ("Threadripper" in item_name)
			var is_lga1700: bool = (sock == "LGA1700")
			var is_tr: bool = (item_id == "c10")
			var w := 0.13 if is_tr else (0.088 if is_lga1700 else 0.098)
			var l := 0.17 if is_tr else (0.114 if is_lga1700 else 0.098)
			var pcb_col := Color(0.08, 0.42, 0.22) if is_amd else (Color(0.09, 0.30, 0.36) if is_lga1700 else Color(0.10, 0.32, 0.26))
			# Золотые контакты снизу + текстолит
			_add_part_box(parent, Vector3(0, -0.011, 0), Vector3(w * 0.94, 0.004, l * 0.94), Color(0.88, 0.70, 0.18), 0.9, 0.2)
			_add_part_box(parent, Vector3(0, -0.005, 0), Vector3(w, 0.008, l), pcb_col, 0.15, 0.5)
			if is_amd and not is_tr:
				# AMD Ryzen: гладкая квадратная крышка почти на всю площадь + маркировка RYZEN
				_add_part_box(parent, Vector3(0, 0.006, 0), Vector3(w * 0.88, 0.013, l * 0.88), Color(0.80, 0.81, 0.83), 0.85, 0.22)
				_add_part_label(parent, "AMD RYZEN\n" + item_name, Vector3(0, 0.014, 0), Vector3(-90, 0, 0), 0.0012)
			else:
				# Intel LGA1151 (квадратный) / LGA1700 (вытянутый) / Threadripper: крышка IHS + боковые ушки + треугольный ключ
				_add_part_box(parent, Vector3(0, 0.006, 0), Vector3(w * 0.76, 0.014, l * 0.80), Color(0.78, 0.79, 0.81), 0.88, 0.22)
				_add_part_box(parent, Vector3(0, 0.004, 0), Vector3(w * 0.94, 0.006, l * 0.28), Color(0.75, 0.77, 0.80), 0.88, 0.22)
				_add_part_box(parent, Vector3(-w * 0.34, 0.013, l * 0.36), Vector3(0.010, 0.002, 0.010), Color(0.92, 0.75, 0.15), 0.8, 0.2)
				_add_part_label(parent, "INTEL\n" + item_name, Vector3(0, 0.015, 0), Vector3(-90, 0, 0), 0.0012)

		"Видеокарта":
			if item_id == "g1":
				# GT 710: компактная плата + высокий чёрный ребристый радиатор (без кулеров) + I/O планка
				_add_gpu_pcb_and_bracket(parent, 0.09, 0.036, 0.17, "GT 710", Color(0.8, 0.8, 0.8))
				for fin in range(9):
					_add_part_box(parent, Vector3(-0.036 + fin * 0.009, 0.010, -0.01), Vector3(0.004, 0.034, 0.12), Color(0.08, 0.09, 0.11), 0.5, 0.35)
				_add_part_label(parent, "MSI GT 710", Vector3(0, 0.029, -0.01))
			elif item_id == "g2":
				# GTX 1050 Ti: чёрный кожух с оранжевыми полосами + 8-лопастной вентилятор
				_add_gpu_pcb_and_bracket(parent, 0.12, 0.044, 0.21, "GEFORCE GTX", Color(0.25, 0.95, 0.25))
				_add_part_box(parent, Vector3(0, 0.002, 0), Vector3(0.118, 0.038, 0.20), Color(0.11, 0.12, 0.14), 0.35, 0.45)
				_add_part_box(parent, Vector3(-0.045, 0.023, 0.01), Vector3(0.012, 0.004, 0.14), Color(1.0, 0.38, 0.0))
				_add_part_box(parent, Vector3(0.045, 0.023, 0.01), Vector3(0.012, 0.004, 0.14), Color(1.0, 0.38, 0.0))
				_add_fan_blades(parent, Vector3(0, 0.023, 0.0), 0.044, Color(0.75, 0.78, 0.82))
				_add_part_label(parent, "GTX 1050 Ti", Vector3(0, 0.024, 0.075))
			elif item_id == "g3":
				# GTX 1660 Super: серебристо-чёрный кожух (как на 17835!) + 2 лопастных вентилятора + рёбра радиатора
				_add_gpu_pcb_and_bracket(parent, 0.12, 0.046, 0.25, "GEFORCE GTX", Color(0.25, 0.95, 0.25))
				_add_part_box(parent, Vector3(0, 0.002, 0), Vector3(0.118, 0.038, 0.24), Color(0.14, 0.15, 0.18), 0.4, 0.4)
				_add_part_box(parent, Vector3(0, 0.022, 0), Vector3(0.116, 0.006, 0.23), Color(0.72, 0.75, 0.79), 0.7, 0.3)
				for fz in [-0.062, 0.062]:
					_add_fan_blades(parent, Vector3(0, 0.026, fz), 0.044)
				_add_part_label(parent, "GTX 1660S", Vector3(0, 0.027, 0.0))
			elif item_id == "g4":
				# RTX 3060: длинный серебристо-чёрный кожух + 3 лопастных вентилятора
				_add_gpu_pcb_and_bracket(parent, 0.12, 0.048, 0.30, "GEFORCE RTX", Color(0.25, 0.95, 0.25))
				_add_part_box(parent, Vector3(0, 0.002, 0), Vector3(0.118, 0.040, 0.29), Color(0.12, 0.13, 0.15), 0.45, 0.4)
				_add_part_box(parent, Vector3(0.052, 0.024, 0), Vector3(0.016, 0.006, 0.28), Color(0.75, 0.78, 0.82), 0.75, 0.25)
				for fz in [-0.095, 0.0, 0.095]:
					_add_fan_blades(parent, Vector3(0, 0.024, fz), 0.041)
				_add_part_label(parent, "RTX 3060", Vector3(0, 0.027, 0.12))
			elif item_id == "g5" or item_id == "g6":
				# RTX 4070 / 4090 Founders Edition: титаново-чёрный корпус с Х-образной рамкой и 8-лопастным вентилятором!
				var thick := 0.078 if item_id == "g6" else 0.048
				var length := 0.33 if item_id == "g6" else 0.26
				_add_gpu_pcb_and_bracket(parent, 0.14, thick, length, "GEFORCE RTX", Color(0.85, 0.92, 1.0))
				_add_part_box(parent, Vector3(0, 0.002, 0), Vector3(0.138, thick - 0.01, length - 0.01), Color(0.10, 0.11, 0.13), 0.5, 0.4)
				_add_part_box(parent, Vector3(0, thick * 0.5 + 0.002, 0), Vector3(0.142, 0.008, 0.018), Color(0.66, 0.64, 0.60), 0.85, 0.25, Vector3(0, 42, 0))
				_add_part_box(parent, Vector3(0, thick * 0.5 + 0.002, 0), Vector3(0.142, 0.008, 0.018), Color(0.66, 0.64, 0.60), 0.85, 0.25, Vector3(0, -42, 0))
				_add_fan_blades(parent, Vector3(0, thick * 0.5 + 0.002, length * 0.26), 0.050, Color(0.78, 0.78, 0.82))
				_add_part_label(parent, "RTX 4090" if item_id == "g6" else "RTX 4070", Vector3(0, thick * 0.5 + 0.008, -length * 0.22))
			elif item_id == "g7":
				# RX 7900 XTX Phantom Gaming: чёрная, 3 лопастных вентилятора с красными ступицами и RGB-полосой
				_add_gpu_pcb_and_bracket(parent, 0.13, 0.055, 0.32, "RADEON RX", Color(0.95, 0.2, 0.25))
				_add_part_box(parent, Vector3(0, 0.002, 0), Vector3(0.128, 0.046, 0.31), Color(0.10, 0.10, 0.12), 0.5, 0.4)
				_add_part_box(parent, Vector3(0.065, 0.018, 0), Vector3(0.008, 0.010, 0.28), Color(0.95, 0.15, 0.45), 0.1, 0.2)
				for fz in [-0.10, 0.0, 0.10]:
					_add_fan_blades(parent, Vector3(0, 0.026, fz), 0.043, Color(0.88, 0.14, 0.16))
				_add_part_label(parent, "RX 7900 XTX", Vector3(0, 0.030, 0.0))
			else:
				# RTX 6000 Ada: строгий чёрно-золотой турбинный корпус Workstation
				_add_gpu_pcb_and_bracket(parent, 0.12, 0.050, 0.29, "NVIDIA ADA", Color(0.92, 0.75, 0.25))
				_add_part_box(parent, Vector3(0, 0.002, 0), Vector3(0.118, 0.042, 0.28), Color(0.08, 0.09, 0.11), 0.75, 0.22)
				_add_part_box(parent, Vector3(0.060, -0.004, 0), Vector3(0.006, 0.024, 0.20), Color(0.85, 0.68, 0.22), 0.9, 0.2)
				_add_fan_blades(parent, Vector3(0, 0.024, -0.08), 0.042, Color(0.85, 0.68, 0.22))
				_add_part_label(parent, "RTX 6000 Ada", Vector3(0, 0.026, 0.04))

		"Материнская плата":
			if item_id == "m1":
				# ASUS PRIME H310M-R: компактная Micro-ATX, без крупных радиаторов VRM, 2 слота RAM, 1 PCIe
				_add_part_box(parent, Vector3(0, 0, 0), Vector3(0.25, 0.015, 0.26), Color(0.11, 0.10, 0.10), 0.15, 0.55)
				_add_part_box(parent, Vector3(-0.01, 0.014, -0.04), Vector3(0.085, 0.012, 0.085), Color(0.76, 0.78, 0.82), 0.8, 0.25)
				for r in range(2):
					_add_part_box(parent, Vector3(0.065 + r * 0.018, 0.016, -0.04), Vector3(0.008, 0.016, 0.14), Color(0.18, 0.19, 0.21))
				_add_part_box(parent, Vector3(-0.02, 0.016, 0.06), Vector3(0.16, 0.016, 0.016), Color(0.15, 0.16, 0.18))
				_add_part_cyl(parent, Vector3(-0.05, 0.013, 0.09), 0.016, 0.007, Color(0.86, 0.88, 0.92), Vector3.ZERO, 0.9, 0.2)
				_add_part_box(parent, Vector3(-0.11, 0.022, -0.02), Vector3(0.028, 0.028, 0.16), Color(0.72, 0.75, 0.78), 0.8, 0.3)
				_add_part_label(parent, "ASUS H310M", Vector3(0.02, 0.010, 0.10), Vector3(-90, 0, 0), 0.0014)
			elif item_id == "m2":
				# MSI B450 GAMING PLUS: чёрная ATX с КРАСНЫМИ слотами RAM и КРАСНЫМИ слотами PCIe!
				_add_part_box(parent, Vector3(0, 0, 0), Vector3(0.31, 0.016, 0.36), Color(0.10, 0.10, 0.11), 0.15, 0.55)
				_add_part_box(parent, Vector3(-0.01, 0.014, -0.06), Vector3(0.088, 0.010, 0.088), Color(0.75, 0.77, 0.80), 0.7, 0.3)
				for r in range(4):
					var rc := Color(0.82, 0.14, 0.16) if r % 2 == 1 else Color(0.12, 0.12, 0.14)
					_add_part_box(parent, Vector3(0.075 + r * 0.016, 0.016, -0.06), Vector3(0.008, 0.016, 0.16), rc)
				_add_part_box(parent, Vector3(-0.02, 0.016, 0.06), Vector3(0.19, 0.016, 0.018), Color(0.82, 0.14, 0.16))
				_add_part_box(parent, Vector3(-0.02, 0.016, 0.13), Vector3(0.19, 0.016, 0.018), Color(0.82, 0.14, 0.16))
				_add_part_box(parent, Vector3(-0.12, 0.024, -0.05), Vector3(0.045, 0.032, 0.15), Color(0.14, 0.14, 0.16), 0.7, 0.3)
				_add_part_box(parent, Vector3(0.08, 0.018, 0.11), Vector3(0.075, 0.018, 0.075), Color(0.12, 0.12, 0.14), 0.7, 0.3)
				_add_part_label(parent, "MSI B450", Vector3(0.02, 0.012, 0.02), Vector3(-90, 0, 0), 0.0015)
			elif item_id == "m3":
				# GIGABYTE B550 AORUS ELITE: чёрно-серая с оранжевым акцентом AORUS и массивным кожухом I/O
				_add_part_box(parent, Vector3(0, 0, 0), Vector3(0.32, 0.016, 0.36), Color(0.11, 0.12, 0.14), 0.2, 0.5)
				_add_part_box(parent, Vector3(-0.01, 0.014, -0.06), Vector3(0.088, 0.010, 0.088), Color(0.75, 0.77, 0.80), 0.7, 0.3)
				for r in range(4):
					_add_part_box(parent, Vector3(0.075 + r * 0.016, 0.016, -0.06), Vector3(0.008, 0.016, 0.16), Color(0.10, 0.11, 0.13))
				_add_part_box(parent, Vector3(-0.12, 0.032, -0.04), Vector3(0.06, 0.048, 0.18), Color(0.18, 0.20, 0.24), 0.7, 0.3)
				_add_part_box(parent, Vector3(-0.10, 0.042, -0.04), Vector3(0.01, 0.015, 0.08), Color(1.0, 0.42, 0.0))
				_add_part_box(parent, Vector3(-0.02, 0.016, 0.07), Vector3(0.19, 0.016, 0.018), Color(0.80, 0.82, 0.86), 0.85, 0.2)
				_add_part_box(parent, Vector3(0.09, 0.020, 0.11), Vector3(0.08, 0.020, 0.08), Color(0.16, 0.18, 0.22), 0.7, 0.3)
				_add_part_label(parent, "AORUS B550", Vector3(0.02, 0.012, 0.02), Vector3(-90, 0, 0), 0.0015)
			elif item_id == "m4":
				# ASUS ROG STRIX Z390-F: чёрная с неоновым бирюзово-фиолетовым лого ROG на кожухе I/O!
				_add_part_box(parent, Vector3(0, 0, 0), Vector3(0.32, 0.016, 0.36), Color(0.09, 0.10, 0.12), 0.2, 0.5)
				_add_part_box(parent, Vector3(-0.01, 0.014, -0.06), Vector3(0.088, 0.012, 0.088), Color(0.78, 0.80, 0.84), 0.85, 0.25)
				for r in range(4):
					_add_part_box(parent, Vector3(0.075 + r * 0.016, 0.016, -0.06), Vector3(0.008, 0.016, 0.16), Color(0.10, 0.11, 0.13))
				_add_part_box(parent, Vector3(-0.12, 0.032, -0.04), Vector3(0.06, 0.048, 0.18), Color(0.12, 0.13, 0.16), 0.7, 0.3)
				_add_part_box(parent, Vector3(-0.115, 0.057, -0.06), Vector3(0.035, 0.004, 0.06), Color(0.0, 0.85, 0.95))
				_add_part_box(parent, Vector3(-0.02, 0.016, 0.07), Vector3(0.19, 0.016, 0.018), Color(0.80, 0.82, 0.86), 0.85, 0.2)
				_add_part_box(parent, Vector3(0.09, 0.020, 0.10), Vector3(0.08, 0.020, 0.08), Color(0.24, 0.26, 0.30), 0.8, 0.3, Vector3(0, 35, 0))
				_add_part_label(parent, "ROG Z390", Vector3(0.02, 0.012, 0.02), Vector3(-90, 0, 0), 0.0015)
			elif item_id == "m5":
				# ASUS PRIME Z690-A: чёрная плата с яркими БЕЛО-СЕРЕБРИСТЫМИ радиаторами и кожухом I/O!
				_add_part_box(parent, Vector3(0, 0, 0), Vector3(0.32, 0.016, 0.36), Color(0.10, 0.11, 0.13), 0.2, 0.5)
				_add_part_box(parent, Vector3(-0.01, 0.014, -0.06), Vector3(0.084, 0.012, 0.104), Color(0.78, 0.80, 0.84), 0.85, 0.25)
				for r in range(4):
					_add_part_box(parent, Vector3(0.075 + r * 0.016, 0.016, -0.06), Vector3(0.008, 0.016, 0.16), Color(0.10, 0.11, 0.13))
				_add_part_box(parent, Vector3(-0.125, 0.032, -0.04), Vector3(0.065, 0.048, 0.18), Color(0.88, 0.90, 0.93), 0.7, 0.25)
				_add_part_box(parent, Vector3(-0.01, 0.026, -0.145), Vector3(0.12, 0.032, 0.045), Color(0.88, 0.90, 0.93), 0.7, 0.25)
				_add_part_box(parent, Vector3(-0.02, 0.022, 0.04), Vector3(0.16, 0.014, 0.035), Color(0.86, 0.88, 0.92), 0.7, 0.25)
				_add_part_box(parent, Vector3(0.09, 0.020, 0.10), Vector3(0.085, 0.020, 0.085), Color(0.88, 0.90, 0.93), 0.7, 0.25, Vector3(0, 30, 0))
				_add_part_label(parent, "PRIME Z690", Vector3(0.02, 0.012, 0.02), Vector3(-90, 0, 0), 0.0015)
			elif item_id == "m6":
				# MSI X670E GAMING PLUS: чёрная плата с бело-голубыми радиаторами и сокетом AM5!
				_add_part_box(parent, Vector3(0, 0, 0), Vector3(0.32, 0.016, 0.36), Color(0.11, 0.12, 0.14), 0.2, 0.5)
				_add_part_box(parent, Vector3(-0.01, 0.014, -0.06), Vector3(0.092, 0.012, 0.092), Color(0.76, 0.78, 0.82), 0.85, 0.25)
				for r in range(4):
					_add_part_box(parent, Vector3(0.075 + r * 0.016, 0.016, -0.06), Vector3(0.008, 0.016, 0.16), Color(0.10, 0.11, 0.13))
				_add_part_box(parent, Vector3(-0.125, 0.032, -0.04), Vector3(0.065, 0.048, 0.18), Color(0.84, 0.90, 0.94), 0.65, 0.28)
				_add_part_box(parent, Vector3(0.09, 0.020, 0.10), Vector3(0.085, 0.020, 0.085), Color(0.84, 0.90, 0.94), 0.65, 0.28)
				_add_part_box(parent, Vector3(-0.02, 0.022, 0.08), Vector3(0.17, 0.014, 0.045), Color(0.84, 0.90, 0.94), 0.65, 0.28)
				_add_part_label(parent, "MSI X670E", Vector3(0.02, 0.012, 0.02), Vector3(-90, 0, 0), 0.0015)
			else:
				# ASUS PRIME TRX40-PRO S: огромная плата sTRX4, 8 слотов RAM (4 слева + 4 справа от сокета) и белые радиаторы!
				_add_part_box(parent, Vector3(0, 0, 0), Vector3(0.35, 0.018, 0.39), Color(0.11, 0.12, 0.14), 0.2, 0.5)
				_add_part_box(parent, Vector3(0.02, 0.016, -0.07), Vector3(0.11, 0.014, 0.14), Color(0.78, 0.80, 0.84), 0.85, 0.25)
				for r in range(4):
					_add_part_box(parent, Vector3(-0.065 - r * 0.012, 0.018, -0.07), Vector3(0.006, 0.016, 0.16), Color(0.10, 0.11, 0.13))
					_add_part_box(parent, Vector3(0.105 + r * 0.012, 0.018, -0.07), Vector3(0.006, 0.016, 0.16), Color(0.10, 0.11, 0.13))
				_add_part_box(parent, Vector3(-0.14, 0.036, -0.06), Vector3(0.055, 0.052, 0.20), Color(0.90, 0.92, 0.95), 0.7, 0.25)
				_add_part_box(parent, Vector3(0.08, 0.022, 0.12), Vector3(0.12, 0.022, 0.10), Color(0.88, 0.90, 0.94), 0.7, 0.25)
				_add_part_label(parent, "PRIME TRX40", Vector3(0.0, 0.014, 0.04), Vector3(-90, 0, 0), 0.0015)

		"Оперативная память":
			_add_part_box(parent, Vector3(0, 0.005, 0), Vector3(0.018, 0.062, 0.21), Color(0.15, 0.18, 0.24), 0.7, 0.3)
			_add_part_box(parent, Vector3(0, 0.040, 0), Vector3(0.020, 0.010, 0.21), accent_col, 0.2, 0.2)
			_add_part_box(parent, Vector3(0, -0.032, 0), Vector3(0.010, 0.012, 0.19), Color(0.88, 0.70, 0.15), 0.9, 0.2)
			_add_part_label(parent, item_name, Vector3(0.012, 0.005, 0), Vector3(0, 90, 0), 0.0014)

		"Блок питания":
			_add_part_box(parent, Vector3(0, 0, 0), Vector3(0.20, 0.14, 0.22), Color(0.10, 0.11, 0.13), 0.6, 0.4)
			_add_part_cyl(parent, Vector3(0, 0.072, 0), 0.075, 0.008, Color(0.20, 0.22, 0.25), Vector3.ZERO, 0.7, 0.3)
			_add_part_box(parent, Vector3(0, -0.02, 0.112), Vector3(0.05, 0.035, 0.01), Color(0.85, 0.15, 0.15))
			_add_part_label(parent, item_name, Vector3(0.102, 0, 0), Vector3(0, 90, 0))

		"Накопитель":
			_add_part_box(parent, Vector3(0, 0, 0), Vector3(0.11, 0.016, 0.15), Color(0.10, 0.12, 0.16), 0.5, 0.4)
			_add_part_box(parent, Vector3(0, 0.011, 0), Vector3(0.08, 0.006, 0.11), accent_col, 0.4, 0.3)
			_add_part_box(parent, Vector3(0, -0.002, 0.078), Vector3(0.06, 0.008, 0.012), Color(0.88, 0.70, 0.15), 0.9, 0.2)

		"Кулер":
			if item_id == "cl1":
				# Стоковый низкопрофильный круглый кулер
				_add_part_cyl(parent, Vector3(0, -0.02, 0), 0.058, 0.035, Color(0.72, 0.75, 0.80), Vector3.ZERO, 0.85, 0.25)
				_add_part_cyl(parent, Vector3(0, 0.012, 0), 0.055, 0.025, Color(0.08, 0.09, 0.11), Vector3.ZERO, 0.3, 0.5)
			else:
				# Башенный кулер / СЖО с медной пяткой, трубками, пластинами и RGB-вентилятором
				_add_part_box(parent, Vector3(0, -0.06, 0), Vector3(0.06, 0.015, 0.06), Color(0.82, 0.45, 0.20), 0.9, 0.2)
				for px in [-0.025, 0.025]:
					_add_part_cyl(parent, Vector3(px, 0.0, 0), 0.006, 0.13, Color(0.82, 0.45, 0.20), Vector3.ZERO, 0.9, 0.2)
				for fin in range(6):
					_add_part_box(parent, Vector3(0, -0.03 + fin * 0.020, 0), Vector3(0.12, 0.005, 0.09), Color(0.72, 0.75, 0.80), 0.85, 0.25)
				_add_part_cyl(parent, Vector3(0, 0.01, 0.055), 0.058, 0.022, accent_col, Vector3(90, 0, 0), 0.3, 0.4)
		_:
			_add_part_box(parent, Vector3(0, 0, 0), Vector3(0.16, 0.08, 0.16), accent_col, 0.3, 0.4)

func _spawn_movable_item(item_name: String, item_kind: String, pos: Vector3, size: Vector3, glb_path: String, target_h: float, rot_y: float = 0.0, item_data: Dictionary = {}) -> void:
	var body := RigidBody3D.new()
	body.position = pos
	body.mass = 1.0
	body.continuous_cd = true
	body.angular_damp = 2.8
	body.linear_damp = 0.8
	body.physics_material_override = _phys_mat
	body.gravity_scale = 1.0 if GameState.room_config["gravity"] else 0.0
	body.set_meta("movable", true)
	body.set_meta("item_kind", item_kind)
	body.set_meta("item_name", item_name)
	if not item_data.is_empty():
		body.set_meta("item_data", item_data)
		if item_data.get("cat", "") == "Материнская плата":
			body.set_meta("sub_parts", {"cpu": null, "ram": null, "cooler": null, "gpu": null})
			var sub_node := Node3D.new()
			sub_node.name = "SubParts"
			body.add_child(sub_node)
	body.set_meta("interact_label", "%s (Зажмите палец, чтобы взять)" % item_name)

	var col := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	col.shape = sh
	body.add_child(col)

	var ok := false
	if not glb_path.is_empty():
		ok = _spawn_glb(body, glb_path, Vector3(0, -size.y * 0.5, 0), target_h, rot_y)
	if not ok:
		_build_component_visual(body, item_data)

	items_container.add_child(body)

func _spawn_movable_props() -> void:
	_spawn_movable_item("Молоток", "hammer", Vector3(1.85, 1.55, _desk_z - 0.55), Vector3(0.24, 0.16, 0.46), "res://assets/models/hammer.glb", 0.38, 35.0)
	_spawn_movable_item("Клавиатура", "decor_move", Vector3(-0.25, _desk_top_y + 0.03, _desk_z + 0.18), Vector3(0.44, 0.05, 0.18), "res://assets/models/keyboard.glb", 0.04, 0.0)
	_spawn_movable_item("Наушники", "decor_move", Vector3(-0.72, _desk_top_y + 0.12, _desk_z + 0.02), Vector3(0.22, 0.22, 0.18), "res://assets/models/headset.glb", 0.22, 25.0)
	_spawn_movable_item("Лампа", "decor_move", Vector3(-0.95, _desk_top_y + 0.22, _desk_z - 0.22), Vector3(0.22, 0.42, 0.22), "res://assets/models/desk_lamp.glb", 0.42, 35.0)

func _spawn_3d_component(item_data: Dictionary, spawn_pos: Vector3) -> void:
	var cat: String = item_data.get("cat", "")
	var item_id: String = item_data.get("id", "")
	var size := Vector3(0.22, 0.08, 0.22)
	match cat:
		"Процессор":
			size = Vector3(0.14, 0.04, 0.18) if item_id == "c10" else Vector3(0.10, 0.035, 0.10)
		"Видеокарта":
			if item_id == "g1": size = Vector3(0.10, 0.05, 0.18)
			elif item_id == "g2": size = Vector3(0.12, 0.05, 0.22)
			elif item_id == "g6": size = Vector3(0.16, 0.09, 0.35)
			else: size = Vector3(0.13, 0.06, 0.31)
		"Кулер":
			size = Vector3(0.16, 0.16, 0.16)
		"Материнская плата":
			if item_id == "m1": size = Vector3(0.25, 0.04, 0.26)
			elif item_id == "m7": size = Vector3(0.35, 0.06, 0.39)
			else: size = Vector3(0.32, 0.05, 0.36)
		"Оперативная память":
			size = Vector3(0.04, 0.08, 0.22)
		"Блок питания":
			size = Vector3(0.20, 0.14, 0.22)
		"Накопитель":
			size = Vector3(0.12, 0.03, 0.16)

	_spawn_movable_item(item_data["name"], "part", spawn_pos, size, "", 0.1, 0.0, item_data)

func _rebuild_case_internals() -> void:
	if _pc_case_internals == null:
		return
	for c in _pc_case_internals.get_children():
		c.queue_free()

	if GameState.pc["mobo"] != null:
		_add_part_box(_pc_case_internals, Vector3(0.14, 0.02, 0.0), Vector3(0.03, 0.34, 0.32), Color(0.10, 0.30, 0.18))
	if GameState.pc["cpu"] != null:
		_add_part_box(_pc_case_internals, Vector3(0.11, 0.08, 0.0), Vector3(0.02, 0.09, 0.09), Color(0.78, 0.80, 0.84), 0.85, 0.25)
	if GameState.pc["cooler"] != null:
		_add_part_box(_pc_case_internals, Vector3(0.04, 0.08, 0.0), Vector3(0.12, 0.13, 0.13), Color(0.66, 0.70, 0.75), 0.8, 0.25)
	if GameState.pc["ram"] != null:
		_add_part_box(_pc_case_internals, Vector3(0.10, 0.08, 0.09), Vector3(0.05, 0.14, 0.02), Color(0.2, 0.55, 0.95))
	if GameState.pc["gpu"] != null:
		_add_part_box(_pc_case_internals, Vector3(0.02, -0.06, 0.02), Vector3(0.22, 0.06, 0.32), Color(0.16, 0.16, 0.20), 0.6, 0.35)
	if GameState.pc["psu"] != null:
		_add_part_box(_pc_case_internals, Vector3(0.0, -0.20, -0.14), Vector3(0.20, 0.13, 0.20), Color(0.1, 0.1, 0.12))
	if GameState.pc["storage"] != null:
		_add_part_box(_pc_case_internals, Vector3(0.06, -0.18, 0.14), Vector3(0.12, 0.03, 0.14), Color(0.15, 0.45, 0.85))

func _sync_room_visuals() -> void:
	if not is_inside_tree():
		return
	room_light.light_energy = 0.75 if GameState.lights_on else 0.08
	if _snow_particles:
		_snow_particles.emitting = (GameState.room_temp <= 5)
	if _pc_case_body:
		_pc_case_body.visible = GameState.pc["has_case"]
		_pc_case_body.set_meta("movable", GameState.pc["has_case"])
		_rebuild_case_internals()
	if _pc_glass_mesh:
		_pc_glass_mesh.visible = GameState.pc["has_glass"]
	if _cable_mesh:
		_cable_mesh.visible = GameState.pc["connected_to_monitor"]
	if _pc_rgb_mesh:
		_pc_rgb_mesh.visible = GameState.pc["has_case"] and GameState.pc["powered_on"]
		var bm_rgb: BoxMesh = _pc_rgb_mesh.mesh as BoxMesh
		var mat: StandardMaterial3D = bm_rgb.material as StandardMaterial3D if bm_rgb else null
		if mat:
			mat.albedo_color = GameState.pc["rgb_color"]
			mat.emission = GameState.pc["rgb_color"]
	if _pc_rgb_light:
		_pc_rgb_light.visible = GameState.pc["has_case"] and GameState.pc["powered_on"]
		_pc_rgb_light.light_color = GameState.pc["rgb_color"]
	if _mon_screen_mesh:
		var bm_mon: BoxMesh = _mon_screen_mesh.mesh as BoxMesh
		var mmat: StandardMaterial3D = bm_mon.material as StandardMaterial3D if bm_mon else null
		if mmat:
			var active: bool = GameState.pc["powered_on"] and GameState.pc["connected_to_monitor"]
			mmat.emission_enabled = active
			mmat.emission = Color(0.18, 0.48, 0.95)
			mmat.emission_energy_multiplier = 1.4
	_respawn_boxes()

func _respawn_boxes() -> void:
	for c in boxes_container.get_children():
		c.queue_free()

	for i in range(GameState.boxes.size()):
		var box_data: Dictionary = GameState.boxes[i]
		var body := RigidBody3D.new()
		body.position = Vector3(-2.4 + (i % 3) * 0.55, 0.4 + int(i / 3) * 0.55, -0.8 + (i % 2) * 0.4)
		body.mass = 2.0
		body.continuous_cd = true
		body.angular_damp = 2.5
		body.linear_damp = 0.8
		body.physics_material_override = _phys_mat
		body.gravity_scale = 1.0 if GameState.room_config["gravity"] else 0.0
		body.set_meta("movable", true)
		body.set_meta("item_kind", "box")
		body.set_meta("box_index", i)
		body.set_meta("item_name", "Коробка: " + box_data["name"])
		body.set_meta("interact_label", "Коробка: %s (Зажмите чтобы перенести)" % box_data["name"])

		var col := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = Vector3(0.45, 0.45, 0.45)
		col.shape = shape
		body.add_child(col)

		var ok := _spawn_glb(body, "res://assets/models/cardboard_box.glb", Vector3(0, -0.22, 0), 0.45, 0.0)
		if not ok:
			var mesh := MeshInstance3D.new()
			var box_m := BoxMesh.new()
			box_m.size = Vector3(0.45, 0.45, 0.45)
			box_m.material = _make_mat(Color(0.76, 0.58, 0.32), 0.85, 0.0)
			mesh.mesh = box_m
			body.add_child(mesh)

		boxes_container.add_child(body)

func _try_attach_to_mobo(mobo_body: RigidBody3D, part_data: Dictionary) -> String:
	var mobo_data: Dictionary = mobo_body.get_meta("item_data", {})
	var sub: Dictionary = mobo_body.get_meta("sub_parts", {})
	var cat: String = part_data.get("cat", "")
	var sub_node := mobo_body.get_node_or_null("SubParts") as Node3D

	match cat:
		"Процессор":
			if mobo_data.get("socket", "") != part_data.get("socket", ""):
				return "Несовместимость: сокет %s != %s" % [part_data.get("socket", ""), mobo_data.get("socket", "")]
			sub["cpu"] = part_data
			if sub_node:
				_add_part_box(sub_node, Vector3(-0.02, 0.028, -0.05), Vector3(0.074, 0.014, 0.074), Color(0.78, 0.80, 0.84), 0.9, 0.2)
		"Оперативная память":
			if mobo_data.get("ram_type", "") != part_data.get("ram_type", ""):
				return "Несовместимость: нужна память %s" % mobo_data.get("ram_type", "")
			sub["ram"] = part_data
			if sub_node:
				_add_part_box(sub_node, Vector3(0.08, 0.048, -0.05), Vector3(0.018, 0.06, 0.16), Color(0.0, 0.82, 1.0), 0.5, 0.3)
		"Кулер":
			if sub.get("cpu") == null:
				return "Сначала установите процессор на плату!"
			sub["cooler"] = part_data
			if sub_node:
				_add_part_box(sub_node, Vector3(-0.02, 0.09, -0.05), Vector3(0.11, 0.11, 0.10), Color(0.68, 0.72, 0.76), 0.8, 0.25)
		"Видеокарта":
			sub["gpu"] = part_data
			if sub_node:
				_add_part_box(sub_node, Vector3(-0.02, 0.065, 0.08), Vector3(0.24, 0.08, 0.05), Color(0.18, 0.20, 0.24), 0.6, 0.35)
		_:
			return "На материнку ставятся CPU, ОЗУ, Кулер или Видеокарта"

	mobo_body.set_meta("sub_parts", sub)
	mobo_body.set_meta("interact_label", "%s (Собранная плата — зажмите чтобы перенести)" % mobo_data.get("name", "Плата"))
	return "OK"

func _on_dropped_held_body(body: RigidBody3D) -> void:
	if body == null or not is_instance_valid(body):
		return
	var kind: String = str(body.get_meta("item_kind", ""))
	var pos := body.global_position

	# 1. Можно вставить CPU / RAM / Кулер / Видеокарту прямо в Материнскую плату на столе ДО вставки в корпус!
	if kind == "part":
		var item_data: Dictionary = body.get_meta("item_data", {})
		var cat: String = item_data.get("cat", "")
		if cat in ["Процессор", "Оперативная память", "Кулер", "Видеокарта"]:
			for other in items_container.get_children():
				if other is RigidBody3D and other != body:
					var odata: Dictionary = other.get_meta("item_data", {})
					if odata.get("cat", "") == "Материнская плата" and pos.distance_to((other as RigidBody3D).global_position) < 0.55:
						var mres := _try_attach_to_mobo(other as RigidBody3D, item_data)
						if mres == "OK":
							body.queue_free()
							hud.show_toast("Установлено на материнскую плату: " + item_data["name"])
						else:
							hud.show_toast(mres)
						return

		# 2. Вставка детали (или всей собранной Материнки!) в корпус ПК
		if _pc_case_body and _pc_case_body.visible and pos.distance_to(_pc_case_body.global_position) < 0.78:
			var res := "OK"
			if cat == "Материнская плата":
				var sub: Dictionary = body.get_meta("sub_parts", {})
				res = GameState.install_mobo_bundle(item_data, sub)
			else:
				res = GameState.install_part_data(item_data)
			if res == "OK":
				body.queue_free()
				hud.show_toast("Вставлено в кейс: " + item_data["name"])
			else:
				hud.show_toast(res)
			return

	if kind == "hammer":
		for box_node in boxes_container.get_children():
			if box_node is RigidBody3D and pos.distance_to((box_node as RigidBody3D).global_position) < 0.85:
				_break_box(box_node as RigidBody3D)
				return

	if kind != "hammer" and kind != "pc_case" and pos.distance_to(_trash_pos + Vector3(0, 0.3, 0)) < 0.65:
		var iname := str(body.get_meta("item_name", "Предмет"))
		body.queue_free()
		hud.show_toast("Выброшено в мусорку: " + iname)

func link_pc_to_monitor() -> void:
	if not GameState.pc["has_case"]:
		hud.show_toast("Сначала установите корпус ПК!")
		return
	GameState.pc["connected_to_monitor"] = not GameState.pc["connected_to_monitor"]
	GameState.emit_signal("state_changed")
	hud.show_toast("ПК подключён к монитору!" if GameState.pc["connected_to_monitor"] else "Кабель от монитора отключён")

func _on_tap_static_object(target: Object) -> void:
	if target == null or not target.has_meta("interact_type"):
		return
	var t: String = str(target.get_meta("interact_type"))
	match t:
		"pc":
			if not GameState.pc["powered_on"]:
				var chk := GameState.can_power_on()
				if chk == "OK":
					GameState.pc["powered_on"] = true
					GameState.emit_signal("state_changed")
					hud.show_toast("ПК включён! Нажмите «🔌 Связать ПК» и тапните по монитору.")
				else:
					hud.show_toast(chk)
			else:
				GameState.pc["powered_on"] = false
				GameState.emit_signal("state_changed")
				hud.show_toast("ПК выключен")
		"monitor":
			if not GameState.pc["connected_to_monitor"]:
				hud.show_toast("Нет сигнала! Нажмите «🔌 Связать ПК» сверху, чтобы подключить кабель.")
				return
			hud.open_os_panel()
		"trash":
			_trash_open = not _trash_open
			if _trash_lid_pivot:
				var tw := create_tween()
				tw.tween_property(_trash_lid_pivot, "rotation_degrees:x", -95.0 if _trash_open else 0.0, 0.25)
		"light":
			GameState.lights_on = not GameState.lights_on
			_sync_room_visuals()
			hud.show_toast("Свет " + ("включён" if GameState.lights_on else "выключен"))
		"ac":
			GameState.room_temp -= 5
			if GameState.room_temp < -20:
				GameState.room_temp = 30
			GameState.emit_signal("state_changed")
			hud.show_toast("Кондиционер: %d°C" % GameState.room_temp)
		"blueprint":
			hud.show_toast("Blueprint: Корпус -> Материнка -> CPU+Кулер -> RAM -> GPU -> БП -> SSD")
		"door":
			hud.open_shop_panel()

func _break_box(box_body: RigidBody3D) -> void:
	var idx: int = int(box_body.get_meta("box_index", 0))
	if idx < 0 or idx >= GameState.boxes.size():
		return
	var pos := box_body.global_position
	var box_data: Dictionary = GameState.boxes[idx]
	GameState.boxes.remove_at(idx)

	var cat: String = box_data.get("cat", "")
	if cat == "Корпус":
		GameState.pc["has_case"] = true
		GameState.pc["case_name"] = box_data["name"]
		GameState.pc["max_gpu"] = box_data.get("max_gpu", 340)
		hud.show_toast("Корпус «%s» (без стекла) установлен!" % box_data["name"])
	elif cat == "Мониторы":
		GameState.pc["monitor_name"] = box_data["name"]
		GameState.pc["monitor_w"] = box_data.get("w", 0.9)
		_build_room_geometry()
		hud.show_toast("Установлен монитор: " + box_data["name"])
	else:
		_spawn_3d_component(box_data, pos + Vector3(0, 0.25, 0))
		hud.show_toast("Коробка разбита! Зажмите %s и перетащите в корпус." % box_data["name"])

	GameState.emit_signal("state_changed")
