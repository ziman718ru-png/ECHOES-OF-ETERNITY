extends Control

var output := Vector2.ZERO
var _touch_index := -1
var _mouse_active := false
var _base_position := Vector2.ZERO
var _knob_position := Vector2.ZERO

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process_input(true)
	_base_position = Vector2(118.0, size.y - 118.0)
	_knob_position = _base_position
	resized.connect(_on_resized)

func _on_resized() -> void:
	if _touch_index == -1 and not _mouse_active:
		_base_position = Vector2(minf(118.0,size.x*0.45),size.y-minf(118.0,size.y*0.3))
		_knob_position = _base_position
	queue_redraw()

func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed and _touch_index == -1 and get_global_rect().has_point(event.position):
			_touch_index = event.index
			_base_position = event.position-global_position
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
			_base_position = event.position-global_position
			_update_from_screen(event.position)
		elif not event.pressed and _mouse_active:
			_release_stick()
	elif event is InputEventMouseMotion and _mouse_active:
		_update_from_screen(event.position)

func _update_from_screen(screen_position: Vector2) -> void:
	var local_position := screen_position-global_position
	var radius := minf(size.x,size.y)*0.20
	var offset := local_position-_base_position
	if offset.length()>radius:
		offset=offset.normalized()*radius
	_knob_position=_base_position+offset
	output=Vector2(offset.x/radius,offset.y/radius)
	if output.length()>1.0:
		output=output.normalized()
	queue_redraw()

func _release_stick() -> void:
	_touch_index=-1
	_mouse_active=false
	output=Vector2.ZERO
	_base_position=Vector2(minf(118.0,size.x*0.45),size.y-minf(118.0,size.y*0.3))
	_knob_position=_base_position
	queue_redraw()

func _draw() -> void:
	var radius := minf(size.x,size.y)*0.20
	var alpha := 0.28 if _touch_index==-1 and not _mouse_active else 0.52
	draw_circle(_base_position,radius,Color(0.035,0.055,0.09,alpha))
	draw_arc(_base_position,radius,0.0,TAU,64,Color(0.72,0.62,0.48,0.66),2.5,true)
	draw_circle(_knob_position,radius*0.42,Color(0.43,0.55,0.65,0.72))
	draw_arc(_knob_position,radius*0.42,0.0,TAU,48,Color(0.94,0.81,0.63,0.92),2.0,true)
