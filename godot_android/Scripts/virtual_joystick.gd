extends Control

var output := Vector2.ZERO
var _touch_index := -1
var _mouse_active := false
var _knob_position := Vector2.ZERO

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process_input(true)
	_knob_position = size * 0.5
	resized.connect(_on_resized)

func _on_resized() -> void:
	if _touch_index == -1 and not _mouse_active:
		_knob_position = size * 0.5
	queue_redraw()

func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed and _touch_index == -1 and get_global_rect().has_point(event.position):
			_touch_index = event.index
			_update_from_screen(event.position)
			get_viewport().set_input_as_handled()
		elif not event.pressed and event.index == _touch_index:
			_release_stick()
			get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag and event.index == _touch_index:
		_update_from_screen(event.position)
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed and get_global_rect().has_point(event.position):
			_mouse_active = true
			_update_from_screen(event.position)
		elif not event.pressed and _mouse_active:
			_mouse_active = false
			_release_stick()
	elif event is InputEventMouseMotion and _mouse_active:
		_update_from_screen(event.position)

func _update_from_screen(screen_position: Vector2) -> void:
	var center := size * 0.5
	var local_position := screen_position - global_position
	var radius := minf(size.x, size.y) * 0.38
	var offset := local_position - center
	if offset.length() > radius:
		offset = offset.normalized() * radius
	_knob_position = center + offset
	output = Vector2(offset.x / radius, offset.y / radius)
	if output.length() > 1.0:
		output = output.normalized()
	queue_redraw()

func _release_stick() -> void:
	_touch_index = -1
	_mouse_active = false
	output = Vector2.ZERO
	_knob_position = size * 0.5
	queue_redraw()

func _draw() -> void:
	var center := size * 0.5
	var radius := minf(size.x, size.y) * 0.42
	draw_circle(center, radius, Color(0.035, 0.055, 0.09, 0.48))
	draw_arc(center, radius, 0.0, TAU, 64, Color(0.55, 0.72, 0.95, 0.72), 3.0, true)
	draw_circle(_knob_position, radius * 0.43, Color(0.36, 0.58, 0.82, 0.78))
	draw_arc(_knob_position, radius * 0.43, 0.0, TAU, 48, Color(0.82, 0.91, 1.0, 0.9), 2.0, true)
