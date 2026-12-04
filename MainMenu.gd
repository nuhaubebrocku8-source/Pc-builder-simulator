extends Node3D
## 3D Главное меню: реальные 3D-модели монитора, системника, клавиатуры и лампы на столе + CRT-интерфейс.

@onready var cam: Camera3D = $Camera3D
@onready var rgb_light: OmniLight3D = $RgbLight
@onready var models_3d: Node3D = $Models3D
@onready var title_label: Label = $UI/CRTBezel/CRTScreen/VBox/MainRow/Content/TitleLabel
@onready var menu_box: VBoxContainer = $UI/CRTBezel/CRTScreen/VBox/MainRow/Content/MenuBox
@onready var fps_label: Label = $UI/CRTBezel/CRTScreen/VBox/TopBar/FPSLabel
@onready var crt_overlay: ColorRect = $UI/CRTShaderLayer

var _cursor_timer := 0.0
var _cursor_on := true
var _flash := 0.0
var _t := 0.0
var _cam_base_pos := Vector3.ZERO

func _ready() -> void:
	_cam_base_pos = cam.position
	_spawn_menu_3d_setup()
	_show_main_menu()

func _spawn_menu_3d_setup() -> void:
	# Реальные 3D-модели на столе в главном меню вместо кубов!
	_spawn_glb("res://assets/models/retro_pc.glb", Vector3(0.05, 0.70, -0.10), 0.58, -12.0)
	_spawn_glb("res://assets/models/computer_tower.glb", Vector3(0.95, 0.70, -0.05), 0.62, -24.0)
	_spawn_glb("res://assets/models/keyboard.glb", Vector3(0.05, 0.70, 0.25), 0.04, 0.0)
	_spawn_glb("res://assets/models/mousepad.glb", Vector3(0.50, 0.70, 0.25), 0.012, 0.0)
	_spawn_glb("res://assets/models/headset.glb", Vector3(-0.45, 0.70, 0.12), 0.22, 25.0)
	_spawn_glb("res://assets/models/desk_lamp.glb", Vector3(-0.82, 0.70, -0.20), 0.44, 35.0)
	_spawn_glb("res://assets/models/office_chair.glb", Vector3(0.05, 0.0, 0.95), 1.02, 165.0)

func _spawn_glb(res_path: String, pos: Vector3, target_height: float, rot_y_deg: float) -> void:
	if not ResourceLoader.exists(res_path):
		return
	var packed := load(res_path) as PackedScene
	if packed == null:
		return
	var inst := packed.instantiate() as Node3D
	if inst == null:
		return
	var pivot := Node3D.new()
	pivot.position = pos
	pivot.rotation_degrees.y = rot_y_deg
	pivot.add_child(inst)
	models_3d.add_child(pivot)

	var aabb := _get_local_aabb(inst, Transform3D.IDENTITY)
	if aabb.size.y > 0.001:
		var s: float = target_height / aabb.size.y
		inst.scale = Vector3(s, s, s)
		var center := aabb.get_center()
		inst.position = Vector3(-center.x * s, -aabb.position.y * s, -center.z * s)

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

func _process(delta: float) -> void:
	_t += delta
	cam.position.x = _cam_base_pos.x + sin(_t * 0.55) * 0.08
	cam.position.y = _cam_base_pos.y + cos(_t * 0.4) * 0.04
	var hue := fmod(_t * 0.08, 1.0)
	rgb_light.light_color = Color.from_hsv(hue, 0.85, 1.0)

	if GameState.settings["show_fps"]:
		fps_label.text = "FPS: %d" % Engine.get_frames_per_second()
		fps_label.visible = true
	else:
		fps_label.visible = false

	_cursor_timer += delta
	if _cursor_timer >= 0.5:
		_cursor_timer = 0.0
		_cursor_on = not _cursor_on
		if title_label.text.begins_with("PC Simulator"):
			title_label.text = "PC Simulator_" if _cursor_on else "PC Simulator "

	if _flash > 0.0:
		_flash = max(0.0, _flash - delta * 4.5)
		if crt_overlay.material:
			crt_overlay.material.set_shader_parameter("flash_amount", _flash)

func _trigger_flash() -> void:
	_flash = 0.70

func _clear_menu() -> void:
	for c in menu_box.get_children():
		c.queue_free()

func _add_btn(text: String, cb: Callable, color := Color.WHITE) -> void:
	var btn := Button.new()
	btn.text = text
	btn.flat = true
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	btn.custom_minimum_size = Vector2(340, 48)
	btn.add_theme_font_size_override("font_size", 24)
	btn.add_theme_color_override("font_color", color)
	btn.add_theme_color_override("font_hover_color", Color(1.0, 0.55, 0.0))
	btn.pressed.connect(func():
		cb.call()
	)
	menu_box.add_child(btn)

func _enter_room() -> void:
	_clear_menu()
	title_label.text = "Loading...\n[100%]"
	for c in models_3d.get_children():
		c.queue_free()
	await get_tree().create_timer(0.25).timeout
	call_deferred("_do_change_scene")

func _do_change_scene() -> void:
	var err: int = get_tree().change_scene_to_file("res://scenes/Room3D.tscn")
	if err != OK and title_label:
		title_label.text = "Ошибка сцены: " + str(err)

func _show_main_menu() -> void:
	_trigger_flash()
	_clear_menu()
	title_label.text = "PC Simulator_"
	_add_btn("[Старт]", _show_start_menu)
	_add_btn("[Настройки]", _show_settings_menu)
	_add_btn("[Об Игре]", _show_about_menu)
	_add_btn("[Выход]", func(): get_tree().quit())

func _show_start_menu() -> void:
	_trigger_flash()
	_clear_menu()
	title_label.text = "Старт_"
	_add_btn("[Создать новую комнату]", _show_room_setup, Color(0.27, 0.85, 0.27))
	_add_btn("[Пример (Готовый ПК)]", func():
		GameState.setup_example_pc()
		_enter_room()
	, Color(1.0, 0.55, 0.0))
	_add_btn("[Загрузить игру]", func():
		if not GameState.load_game("slot_1"):
			GameState.reset_new_game()
		_enter_room()
	)
	_add_btn("[Вернуться]", _show_main_menu)

func _show_room_setup() -> void:
	_trigger_flash()
	_clear_menu()
	title_label.text = "Настройки комнаты_"

	_add_btn("Комната: < %s >" % GameState.room_config["size"], func():
		var sizes := ["Маленькая", "Средняя", "Большая двухэтажная"]
		var idx := (sizes.find(GameState.room_config["size"]) + 1) % sizes.size()
		GameState.room_config["size"] = sizes[idx]
		_show_room_setup()
	)
	_add_btn("Гравитация: [%s]" % ("ВКЛ" if GameState.room_config["gravity"] else "ВЫКЛ"), func():
		GameState.room_config["gravity"] = not GameState.room_config["gravity"]
		_show_room_setup()
	, Color(0.4, 0.55, 1.0))
	_add_btn("Хардкор (без Blueprint): [%s]" % ("ВКЛ" if GameState.room_config["hardcore"] else "ВЫКЛ"), func():
		GameState.room_config["hardcore"] = not GameState.room_config["hardcore"]
		_show_room_setup()
	, Color(0.4, 0.55, 1.0))
	_add_btn("[Создать]", func():
		GameState.reset_new_game()
		_enter_room()
	, Color(0.27, 0.85, 0.27))
	_add_btn("[Вернуться]", _show_start_menu)

func _show_settings_menu() -> void:
	_trigger_flash()
	_clear_menu()
	title_label.text = "Настройки_"
	_add_btn("Целевой FPS: %d" % GameState.settings["fps"], func():
		GameState.settings["fps"] = 30 if GameState.settings["fps"] == 60 else 60
		Engine.max_fps = GameState.settings["fps"]
		_show_settings_menu()
	)
	_add_btn("Показать FPS: [%s]" % ("✓" if GameState.settings["show_fps"] else " "), func():
		GameState.settings["show_fps"] = not GameState.settings["show_fps"]
		_show_settings_menu()
	)
	_add_btn("[Вернуться]", _show_main_menu)

func _show_about_menu() -> void:
	_trigger_flash()
	_clear_menu()
	title_label.text = "Об Игре_"
	var info := Label.new()
	info.text = "PC Builder Simulator (Godot 4.7)\n\nЗажмите палец на предмете чтобы взять, отпустите над корпусом, матплатой или мусоркой.\nВторым пальцем можно крутить головой!"
	info.add_theme_font_size_override("font_size", 16)
	menu_box.add_child(info)
	_add_btn("[Вернуться]", _show_main_menu)
