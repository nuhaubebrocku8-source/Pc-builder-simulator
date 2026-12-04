extends CharacterBody3D
## Контроллер игрока:
## - Плавное удержание без отлёта при отпускании (обнуление скорости при release_held)
## - Мультитач: один палец держит предмет, второй крутит головой

const SPEED := 4.5
const SPRINT_SPEED := 7.6
const MAX_HOLD_LAG := 2.4

@onready var camera: Camera3D = $Camera3D
@onready var raycast: RayCast3D = $Camera3D/RayCast3D

var joy_vector := Vector2.ZERO
var is_sprinting := false
var lock_held_rotation := false
var _yaw := 0.0
var _pitch := -0.12

var _grab_touch_idx := -1
var _look_touch_idx := -1
var _look_start_pos := Vector2.ZERO
var _look_moved := false

var _last_mouse_pos := Vector2.ZERO
var _mouse_down := false
var _rmb_rotating := false

var held_body: RigidBody3D = null
var hold_distance: float = 1.35
var _hold_screen_pos := Vector2.ZERO
var _hold_start_pos := Vector2.ZERO
var _hold_rel_basis := Basis.IDENTITY
var _saved_lock_rot := false

var _saved_lin_damp: float = 0.8
var _saved_ang_damp: float = 2.5

signal target_changed(label_text: String)
signal hand_changed(item_name: String)
signal tap_static_object(collider: Object)
signal dropped_held_body(body: RigidBody3D)

func _ready() -> void:
	camera.current = true
	collision_layer = 2
	collision_mask = 1

func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= 9.8 * delta

	var input_dir := Vector2.ZERO
	input_dir.x = Input.get_axis("move_left", "move_right") + joy_vector.x
	input_dir.y = Input.get_axis("move_forward", "move_back") + joy_vector.y
	if input_dir.length() > 1.0:
		input_dir = input_dir.normalized()

	var spd: float = SPRINT_SPEED if is_sprinting else SPEED
	var direction := (transform.basis * Vector3(input_dir.x, 0, input_dir.y)).normalized()
	if direction:
		velocity.x = direction.x * spd
		velocity.z = direction.z * spd
	else:
		velocity.x = move_toward(velocity.x, 0, spd)
		velocity.z = move_toward(velocity.z, 0, spd)

	move_and_slide()

	if is_holding():
		var ray_dir: Vector3 = camera.project_ray_normal(_hold_screen_pos)
		var target_pos: Vector3 = camera.project_ray_origin(_hold_screen_pos) + ray_dir * hold_distance
		var diff: Vector3 = target_pos - held_body.global_position
		var dist: float = diff.length()
		if dist > MAX_HOLD_LAG:
			release_held()
		else:
			# Настоящий PD-регулятор силой: мягко тянет предмет, идеально упирается в стол и стены без дрожи!
			var m: float = held_body.mass
			var spring_force: Vector3 = diff * (m * 72.0) - held_body.linear_velocity * (m * 14.5)
			held_body.apply_central_force(spring_force)
			if lock_held_rotation:
				held_body.angular_velocity = Vector3.ZERO
			elif not _rmb_rotating:
				# Предмет плавно поворачивается вместе с камерой!
				var target_basis: Basis = (camera.global_transform.basis * _hold_rel_basis).orthonormalized()
				var cur_q := held_body.global_transform.basis.get_rotation_quaternion()
				var tgt_q := target_basis.get_rotation_quaternion()
				var diff_q := tgt_q * cur_q.inverse()
				if diff_q.w < 0.0:
					diff_q = -diff_q
				var ang: float = diff_q.get_angle()
				if ang > 0.01:
					held_body.angular_velocity = diff_q.get_axis() * (ang * 12.0)
				else:
					held_body.angular_velocity = Vector3.ZERO
			else:
				_hold_rel_basis = camera.global_transform.basis.inverse() * held_body.global_transform.basis

	if raycast.is_colliding():
		var col: Object = raycast.get_collider()
		if col and col.has_meta("interact_label"):
			emit_signal("target_changed", str(col.get_meta("interact_label")))
			return
	emit_signal("target_changed", "")

func _unhandled_input(event: InputEvent) -> void:
	var view_w: float = max(640.0, get_viewport().get_visible_rect().size.x)
	var sens: float = float(GameState.settings["sensitivity"]) * (1.8 / view_w)

	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed:
			if _grab_touch_idx == -1 and _try_grab_at(touch.position):
				_grab_touch_idx = touch.index
				_hold_screen_pos = touch.position
				_hold_start_pos = touch.position
			elif _look_touch_idx == -1:
				_look_touch_idx = touch.index
				_look_start_pos = touch.position
				_look_moved = false
		else:
			if touch.index == _grab_touch_idx:
				var was_tap: bool = touch.position.distance_to(_hold_start_pos) < 12.0
				var b := held_body
				if is_holding():
					release_held()
				if was_tap and b and str(b.get_meta("item_kind", "")) == "pc_case":
					emit_signal("tap_static_object", b)
				_grab_touch_idx = -1
			elif touch.index == _look_touch_idx:
				if not _look_moved:
					_try_tap_static_at(touch.position)
				_look_touch_idx = -1

	elif event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		if drag.index == _grab_touch_idx and is_holding():
			_hold_screen_pos = drag.position
		elif drag.index == _look_touch_idx:
			if drag.position.distance_to(_look_start_pos) > 12.0:
				_look_moved = true
			_rotate_camera(drag.relative, sens)

	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_mouse_down = true
				_look_moved = false
				_last_mouse_pos = mb.position
				_hold_screen_pos = mb.position
				_hold_start_pos = mb.position
				_try_grab_at(mb.position)
			else:
				var was_tap: bool = mb.position.distance_to(_hold_start_pos) < 8.0
				var b := held_body
				if is_holding():
					release_held()
					if was_tap and b and str(b.get_meta("item_kind", "")) == "pc_case":
						emit_signal("tap_static_object", b)
				elif not _look_moved:
					_try_tap_static_at(mb.position)
				_mouse_down = false
		elif mb.button_index == MOUSE_BUTTON_RIGHT:
			_rmb_rotating = mb.pressed and is_holding()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed and is_holding():
			hold_distance = clamp(hold_distance - 0.15, 0.55, 2.6)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed and is_holding():
			hold_distance = clamp(hold_distance + 0.15, 0.55, 2.6)

	elif event is InputEventMouseMotion:
		var motion := event as InputEventMouseMotion
		if _rmb_rotating and is_holding():
			held_body.rotate_y(motion.relative.x * 0.01)
			held_body.rotate_x(motion.relative.y * 0.01)
		elif _mouse_down:
			if motion.position.distance_to(_last_mouse_pos) > 8.0:
				_look_moved = true
			if is_holding():
				_hold_screen_pos = motion.position
			else:
				_rotate_camera(motion.relative, sens)

func _rotate_camera(rel: Vector2, sens: float) -> void:
	_yaw -= rel.x * sens
	_pitch = clamp(_pitch - rel.y * sens, -1.25, 1.25)
	rotation.y = _yaw
	camera.rotation.x = _pitch

func _raycast_at(screen_pos: Vector2) -> Dictionary:
	var from: Vector3 = camera.project_ray_origin(screen_pos)
	var to: Vector3 = from + camera.project_ray_normal(screen_pos) * 5.2
	var space := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(from, to)
	query.exclude = [self]
	return space.intersect_ray(query)

func _try_grab_at(screen_pos: Vector2) -> bool:
	var hit := _raycast_at(screen_pos)
	if hit.is_empty():
		return false
	var col = hit["collider"]
	if col is RigidBody3D and col.has_meta("movable") and bool(col.get_meta("movable")):
		pick_up(col as RigidBody3D)
		return true
	return false

func _try_tap_static_at(screen_pos: Vector2) -> void:
	var hit := _raycast_at(screen_pos)
	if not hit.is_empty():
		emit_signal("tap_static_object", hit["collider"])

func is_holding() -> bool:
	return held_body != null and is_instance_valid(held_body)

func pick_up(body: RigidBody3D) -> void:
	if is_holding() or body == null:
		return
	held_body = body
	hold_distance = clamp(camera.global_position.distance_to(body.global_position), 0.85, 2.0)

	_saved_lin_damp = body.linear_damp
	_saved_ang_damp = body.angular_damp
	_saved_lock_rot = body.lock_rotation
	body.lock_rotation = false
	_hold_rel_basis = camera.global_transform.basis.inverse() * body.global_transform.basis

	body.freeze = false
	body.gravity_scale = 0.0
	body.linear_damp = 10.0
	body.angular_damp = 10.0
	body.collision_layer = 4
	body.collision_mask = 1 | 4
	body.add_collision_exception_with(self)

	emit_signal("hand_changed", str(body.get_meta("item_name", "Предмет")))

func release_held() -> void:
	if not is_holding():
		return
	var b := held_body
	held_body = null
	_rmb_rotating = false

	# ОБНУЛЯЕМ скорость при отпускании — предмет плавно падает вниз и НЕ отлетает!
	b.linear_velocity = Vector3.ZERO
	b.angular_velocity = Vector3.ZERO
	b.remove_collision_exception_with(self)
	b.gravity_scale = 1.0 if GameState.room_config["gravity"] else 0.0
	b.linear_damp = _saved_lin_damp
	b.angular_damp = _saved_ang_damp
	b.lock_rotation = _saved_lock_rot
	b.collision_layer = 1
	b.collision_mask = 1 | 2 | 4
	emit_signal("hand_changed", "")
	emit_signal("dropped_held_body", b)
