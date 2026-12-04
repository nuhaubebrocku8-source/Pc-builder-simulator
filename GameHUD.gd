extends CanvasLayer
## Игровой HUD: виртуальный джойстик, индикатор предмета в руке, Магазин и ОС ПК.

@onready var balance_label: Label = $TopRight/BalanceLabel
@onready var hand_label: Label = $HandLabel
@onready var hint_label: Label = $HintLabel
@onready var toast_label: Label = $ToastLabel
@onready var modal_panel: PanelContainer = $ModalPanel
@onready var modal_title: Label = $ModalPanel/VBox/Header/Title
@onready var modal_body: VBoxContainer = $ModalPanel/VBox/Scroll/Body
@onready var joy_zone: Control = $MobileControls/JoystickZone
@onready var joy_knob: ColorRect = $MobileControls/JoystickZone/Knob
@onready var dist_slider: VSlider = $MobileControls/DistSlider

var _joy_touch := -1

func _ready() -> void:
	GameState.state_changed.connect(_update_hud)
	_update_hud()
	set_hand_label("")
	modal_panel.visible = false
	toast_label.visible = false

func _exit_tree() -> void:
	if GameState.state_changed.is_connected(_update_hud):
		GameState.state_changed.disconnect(_update_hud)

func _update_hud() -> void:
	if is_inside_tree():
		balance_label.text = "%.0f$  |  %.4f BTC" % [GameState.money, GameState.btc]

func set_hand_label(item_name: String) -> void:
	if item_name.is_empty():
		hand_label.text = ""
		dist_slider.visible = false
	else:
		hand_label.text = item_name
		dist_slider.value = get_parent().player.hold_distance
		dist_slider.visible = true

func set_interact_hint(txt: String) -> void:
	hint_label.text = txt
	hint_label.visible = not txt.is_empty()

func show_toast(msg: String) -> void:
	toast_label.text = msg
	toast_label.visible = true
	await get_tree().create_timer(2.6).timeout
	if is_inside_tree():
		toast_label.visible = false

func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed and joy_zone.get_global_rect().has_point(touch.position):
			_joy_touch = touch.index
			get_viewport().set_input_as_handled()
		elif not touch.pressed and touch.index == _joy_touch:
			_joy_touch = -1
			joy_knob.position = Vector2(40, 40)
			get_parent().player.joy_vector = Vector2.ZERO
			get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		if drag.index == _joy_touch:
			var center: Vector2 = joy_zone.global_position + joy_zone.size * 0.5
			var delta: Vector2 = drag.position - center
			var max_r: float = 40.0
			if delta.length() > max_r:
				delta = delta.normalized() * max_r
			joy_knob.position = Vector2(40, 40) + delta
			get_parent().player.joy_vector = delta / max_r
			get_viewport().set_input_as_handled()

func _clear_modal() -> void:
	for c in modal_body.get_children():
		c.queue_free()

func _close_modal() -> void:
	modal_panel.visible = false

func _add_label(txt: String, col := Color.WHITE) -> void:
	var l := Label.new()
	l.text = txt
	l.autowrap_mode = TextServer.AUTOWRAP_WORD
	l.add_theme_color_override("font_color", col)
	modal_body.add_child(l)

func _add_button(txt: String, cb: Callable) -> void:
	var b := Button.new()
	b.text = txt
	b.pressed.connect(func():
		AudioManager.play_click()
		cb.call()
	)
	modal_body.add_child(b)

var _current_shop_cat := "Процессор"
var _icon_cache := {}

func _get_part_photo(cat: String, item: Dictionary) -> ImageTexture:
	var key: String = cat + "_" + str(item.get("id", ""))
	if _icon_cache.has(key):
		return _icon_cache[key]
	var img := Image.create(72, 72, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.95, 0.96, 0.98, 1.0)) # Чистый светлый фон карточки как в оригинале!

	var item_id: String = str(item.get("id", ""))
	var is_btc: bool = (item.get("cur", "USD") == "BTC")
	var acc := Color(0.95, 0.52, 0.05) if is_btc else Color(0.18, 0.62, 0.96)

	match cat:
		"Видеокарта":
			img.fill_rect(Rect2i(8, 22, 56, 28), Color(0.14, 0.15, 0.18))
			img.fill_rect(Rect2i(6, 18, 4, 36), Color(0.75, 0.77, 0.80)) # I/O bracket
			img.fill_rect(Rect2i(18, 50, 26, 4), Color(0.85, 0.68, 0.15)) # PCIe pins
			if item_id == "g1":
				for rx in range(20, 60, 5):
					img.fill_rect(Rect2i(rx, 24, 3, 24), Color(0.05, 0.05, 0.07))
			elif item_id == "g2":
				img.fill_rect(Rect2i(24, 26, 20, 20), Color(0.06, 0.07, 0.08))
				img.fill_rect(Rect2i(12, 24, 48, 3), Color(1.0, 0.4, 0.0))
			elif item_id == "g3":
				img.fill_rect(Rect2i(10, 22, 52, 5), Color(0.75, 0.78, 0.82))
				img.fill_rect(Rect2i(16, 28, 16, 16), Color(0.06, 0.07, 0.08))
				img.fill_rect(Rect2i(40, 28, 16, 16), Color(0.06, 0.07, 0.08))
			elif item_id == "g4" or item_id == "g7":
				var fc := Color(0.85, 0.15, 0.2) if item_id == "g7" else Color(0.75, 0.78, 0.82)
				img.fill_rect(Rect2i(12, 29, 13, 13), Color(0.06, 0.07, 0.08))
				img.fill_rect(Rect2i(29, 29, 13, 13), Color(0.06, 0.07, 0.08))
				img.fill_rect(Rect2i(46, 29, 13, 13), Color(0.06, 0.07, 0.08))
				img.fill_rect(Rect2i(12, 24, 48, 3), fc)
			elif item_id == "g5" or item_id == "g6":
				img.fill_rect(Rect2i(10, 20, 54, 32), Color(0.45, 0.44, 0.42))
				img.fill_rect(Rect2i(14, 24, 24, 24), Color(0.10, 0.11, 0.13))
				img.fill_rect(Rect2i(42, 26, 18, 18), Color(0.05, 0.05, 0.07))
			else:
				img.fill_rect(Rect2i(10, 24, 52, 24), Color(0.08, 0.09, 0.11))
				img.fill_rect(Rect2i(14, 42, 42, 5), Color(0.88, 0.70, 0.22))
				img.fill_rect(Rect2i(42, 27, 15, 15), Color(0.20, 0.22, 0.24))
		"Процессор":
			var pname: String = str(item.get("name", ""))
			var amd: bool = ("Ryzen" in pname) or ("Threadripper" in pname)
			var pcb := Color(0.08, 0.44, 0.22) if amd else Color(0.10, 0.34, 0.42)
			img.fill_rect(Rect2i(12, 10, 48, 52), pcb)
			img.fill_rect(Rect2i(18, 16, 36, 40), Color(0.78, 0.80, 0.84))
			if not amd:
				img.fill_rect(Rect2i(14, 28, 44, 16), Color(0.74, 0.76, 0.80))
		"Материнская плата":
			var mcol: Color = Color(0.88, 0.90, 0.94) if item_id in ["m5", "m6", "m7"] else (Color(0.82, 0.14, 0.16) if item_id == "m2" else acc)
			img.fill_rect(Rect2i(12, 8, 48, 56), Color(0.11, 0.12, 0.14))
			img.fill_rect(Rect2i(12, 12, 10, 24), mcol)
			img.fill_rect(Rect2i(26, 16, 16, 16), Color(0.78, 0.80, 0.84))
			img.fill_rect(Rect2i(46, 12, 8, 24), mcol)
			img.fill_rect(Rect2i(22, 42, 26, 5), mcol)
		"Оперативная память":
			img.fill_rect(Rect2i(10, 24, 52, 20), Color(0.16, 0.19, 0.25))
			img.fill_rect(Rect2i(10, 20, 52, 4), acc)
			img.fill_rect(Rect2i(12, 44, 48, 4), Color(0.88, 0.70, 0.15))
		"Блок питания":
			img.fill_rect(Rect2i(12, 16, 48, 40), Color(0.10, 0.11, 0.13))
			img.fill_rect(Rect2i(20, 22, 26, 26), Color(0.28, 0.30, 0.34))
		"Накопитель":
			img.fill_rect(Rect2i(16, 12, 40, 48), Color(0.12, 0.14, 0.18))
			img.fill_rect(Rect2i(20, 18, 32, 18), acc)
		"Кулер":
			img.fill_rect(Rect2i(14, 14, 44, 44), Color(0.70, 0.74, 0.78))
			img.fill_rect(Rect2i(20, 20, 32, 32), acc if item_id != "cl1" else Color(0.12, 0.13, 0.16))
		"Корпус":
			img.fill_rect(Rect2i(18, 8, 36, 56), Color(0.12, 0.13, 0.16))
			img.fill_rect(Rect2i(22, 14, 24, 40), Color(0.24, 0.28, 0.34))
		_:
			img.fill_rect(Rect2i(16, 16, 40, 40), acc)

	var tex := ImageTexture.create_from_image(img)
	_icon_cache[key] = tex
	return tex

func open_shop_panel() -> void:
	_clear_modal()
	modal_title.text = "🛒 Магазин комплектующих ($%.0f | %.4f BTC)" % [GameState.money, GameState.btc]
	modal_panel.visible = true

	var split := HBoxContainer.new()
	split.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_theme_constant_override("separation", 12)
	modal_body.add_child(split)

	# Левая колонка категорий (синие кнопки, активная — оранжевая)
	var cat_col := VBoxContainer.new()
	cat_col.custom_minimum_size = Vector2(190, 0)
	cat_col.add_theme_constant_override("separation", 6)
	split.add_child(cat_col)

	for cat in GameState.CATALOG.keys():
		var cbtn := Button.new()
		cbtn.text = cat
		cbtn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		cbtn.custom_minimum_size = Vector2(185, 38)
		if cat == _current_shop_cat:
			cbtn.add_theme_color_override("font_color", Color(1.0, 0.55, 0.0))
		else:
			cbtn.add_theme_color_override("font_color", Color(0.55, 0.75, 1.0))
		cbtn.pressed.connect(func():
			_current_shop_cat = cat
			open_shop_panel()
		)
		cat_col.add_child(cbtn)

	# Правая сетка карточек товаров с фото
	var grid := GridContainer.new()
	grid.columns = 3
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	split.add_child(grid)

	for item in GameState.CATALOG[_current_shop_cat]:
		var photo := _get_part_photo(_current_shop_cat, item)
		var card := PanelContainer.new()
		card.custom_minimum_size = Vector2(180, 196)
		var style := StyleBoxFlat.new()
		style.bg_color = Color(0.96, 0.97, 0.99, 1.0)
		style.border_color = Color(1.0, 0.55, 0.0) if item["cur"] == "BTC" else Color(0.25, 0.62, 1.0)
		style.set_border_width_all(2)
		style.set_corner_radius_all(8)
		style.set_content_margin_all(8)
		card.add_theme_stylebox_override("panel", style)
		grid.add_child(card)

		var vbox := VBoxContainer.new()
		vbox.add_theme_constant_override("separation", 4)
		card.add_child(vbox)

		var tex_rect := TextureRect.new()
		tex_rect.texture = photo
		tex_rect.custom_minimum_size = Vector2(64, 64)
		tex_rect.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
		vbox.add_child(tex_rect)

		var name_lbl := Label.new()
		name_lbl.text = item["name"]
		name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
		name_lbl.add_theme_color_override("font_color", Color(0.08, 0.09, 0.12))
		vbox.add_child(name_lbl)

		var spec := ""
		if item.has("socket"): spec = item["socket"]
		elif item.has("ram_type"): spec = item["ram_type"]
		elif item.has("watts"): spec = "%dW" % item["watts"]
		if not spec.is_empty():
			var spec_lbl := Label.new()
			spec_lbl.text = spec
			spec_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			spec_lbl.add_theme_color_override("font_color", Color(0.7, 0.75, 0.8))
			vbox.add_child(spec_lbl)

		var price_lbl := Label.new()
		price_lbl.text = ("$%s" % str(item["price"])) if item["cur"] == "USD" else ("%s BTC" % str(item["price"]))
		price_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		price_lbl.add_theme_color_override("font_color", Color(0.85, 0.12, 0.12) if item["cur"] == "USD" else Color(0.85, 0.55, 0.0))
		vbox.add_child(price_lbl)

		var buy_btn := Button.new()
		buy_btn.text = "Купить"
		var bstyle := StyleBoxFlat.new()
		bstyle.bg_color = Color(0.14, 0.62, 0.28)
		bstyle.set_corner_radius_all(6)
		buy_btn.add_theme_stylebox_override("normal", bstyle)
		buy_btn.pressed.connect(func():
			var res := GameState.buy_item(_current_shop_cat, item)
			if res == "OK":
				show_toast("Куплено: %s! Зажмите молоток и разбейте коробку." % item["name"])
				open_shop_panel()
			else:
				show_toast(res)
		)
		vbox.add_child(buy_btn)

func open_os_panel() -> void:
	if not GameState.pc["powered_on"]:
		show_toast("Сначала соберите ПК и включите корпус (наведите на корпус пустыми руками)!")
		return
	_clear_modal()
	modal_title.text = "PC OS — Рабочий стол"
	modal_panel.visible = true

	var temp := GameState.get_cpu_temp()
	if temp > 150:
		GameState.pc["powered_on"] = false
		GameState.emit_signal("state_changed")
		_close_modal()
		show_toast("ПЕРЕГРЕВ >150°C! ПК выключился.")
		return

	_add_label("Пользователь: %s | Температура CPU: %d°C | Баланс: %.4f BTC" % [GameState.pc["username"], temp, GameState.btc], Color(0.3, 1.0, 0.3))

	_add_button("1. EZ Mining (Майнить BTC)", func():
		var h: float = float(GameState.pc["gpu"].get("hash", 0.0001)) if GameState.pc["gpu"] else 0.0001
		GameState.btc += h
		GameState.emit_signal("state_changed")
		show_toast("+%.4f BTC!" % h)
		open_os_panel()
	)
	_add_button("2. Frequency Settings (+100 MHz разгон)", func():
		GameState.pc["cpu_boost"] += 2
		open_os_panel()
	)
	_add_button("3. RGB Controller (Сменить цвет корпуса)", func():
		var cols := [Color(1, 0.55, 0), Color(0.2, 0.6, 1), Color(0.1, 1, 0.4), Color(0.9, 0.2, 0.9)]
		GameState.pc["rgb_color"] = cols[randi() % cols.size()]
		GameState.emit_signal("state_changed")
	)
	_add_button("4. Выключить ПК", func():
		GameState.pc["powered_on"] = false
		GameState.emit_signal("state_changed")
		_close_modal()
	)

func open_earn_panel() -> void:
	_clear_modal()
	modal_title.text = "Заказы и Биржа BTC ($%.0f за 1 BTC)" % GameState.btc_rate
	modal_panel.visible = true

	_add_button("Следующий день (обновить курс BTC)", func():
		GameState.day += 1
		GameState.btc_rate = round(28000.0 + randf() * 35000.0)
		GameState.emit_signal("state_changed")
		open_earn_panel()
	)
	_add_button("Продать весь BTC (+$%.0f)" % (GameState.btc * GameState.btc_rate), func():
		if GameState.btc <= 0:
			show_toast("Нет BTC")
			return
		GameState.money += GameState.btc * GameState.btc_rate
		GameState.btc = 0.0
		GameState.emit_signal("state_changed")
		open_earn_panel()
	)
	_add_label("--- Заказы клиентов ---", Color(1.0, 0.55, 0.0))
	for o in GameState.CLIENT_ORDERS:
		_add_button("Сдать: %s (+$%d) — %s" % [o["title"], o["reward"], o["req"]], func():
			if GameState.can_power_on() != "OK":
				show_toast("Сначала соберите рабочий ПК!")
				return
			if o["need_gpu"] and GameState.pc["gpu"] == null:
				show_toast("Нужна дискретная видеокарта!")
				return
			if int(GameState.pc["cpu"].get("score", 0)) < o["min_score"]:
				show_toast("Процессор слабее требуемого!")
				return
			GameState.money += o["reward"]
			GameState.reset_new_game()
			show_toast("Заказ выполнен! +$%d" % o["reward"])
			_close_modal()
		)

func _on_interact_pressed() -> void:
	get_parent().interact_with_target()



func _on_hammer_pressed() -> void:
	get_parent().use_hammer()

func _on_pause_pressed() -> void:
	GameState.save_game("slot_1")
	get_tree().call_deferred("change_scene_to_file", "res://scenes/MainMenu.tscn")

func _on_link_pc_pressed() -> void:
	get_parent().link_pc_to_monitor()

func _on_sprint_toggled(toggled_on: bool) -> void:
	get_parent().player.is_sprinting = toggled_on

func _on_dist_changed(val: float) -> void:
	get_parent().player.hold_distance = val

func _on_lock_rot_toggled(toggled_on: bool) -> void:
	get_parent().player.lock_held_rotation = toggled_on
	show_toast("Поворот в руке: " + ("ЗАБЛОКИРОВАН" if toggled_on else "СВОБОДНЫЙ"))

func open_settings_panel() -> void:
	_clear_modal()
	modal_title.text = "⚙ Настройки в игре"
	modal_panel.visible = true
	_add_label("Чувствительность камеры: %.1f" % GameState.settings["sensitivity"])
	var sens_sl := HSlider.new()
	sens_sl.min_value = 0.5
	sens_sl.max_value = 4.0
	sens_sl.step = 0.25
	sens_sl.value = GameState.settings["sensitivity"]
	sens_sl.value_changed.connect(func(v: float): GameState.settings["sensitivity"] = v)
	modal_body.add_child(sens_sl)

	_add_button("Домой (Сохранить и выйти)", func():
		GameState.save_game("slot_1")
		get_tree().call_deferred("change_scene_to_file", "res://scenes/MainMenu.tscn")
	)
	_add_button("Выйти без сохранения", func():
		get_tree().call_deferred("change_scene_to_file", "res://scenes/MainMenu.tscn")
	)

func open_pc_status_panel() -> void:
	_clear_modal()
	modal_title.text = "🔧 Состояние сборки ПК"
	modal_panel.visible = true
	_add_label("Корпус: %s (Стекло: %s)
Связь с монитором: %s

Материнка: %s
CPU: %s
Кулер: %s
RAM: %s
GPU: %s
БП: %s
SSD: %s" % [
		GameState.pc["case_name"] if GameState.pc["has_case"] else "Не куплен",
		"Да" if GameState.pc["has_glass"] else "Нет",
		"Подключён ✓" if GameState.pc["connected_to_monitor"] else "Не подключён (нажмите 🖥)",
		GameState.pc["mobo"]["name"] if GameState.pc["mobo"] else "-",
		GameState.pc["cpu"]["name"] if GameState.pc["cpu"] else "-",
		GameState.pc["cooler"]["name"] if GameState.pc["cooler"] else "-",
		GameState.pc["ram"]["name"] if GameState.pc["ram"] else "-",
		GameState.pc["gpu"]["name"] if GameState.pc["gpu"] else "-",
		GameState.pc["psu"]["name"] if GameState.pc["psu"] else "-",
		GameState.pc["storage"]["name"] if GameState.pc["storage"] else "-"
	])

func _on_zoom_toggled(toggled_on: bool) -> void:
	get_parent().player.camera.fov = 38.0 if toggled_on else 72.0

func _on_drop_pressed() -> void:
	get_parent().player.release_held()
