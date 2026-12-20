extends Control

signal escape_pressed
signal fullscreen_pressed

func _unhandled_input(event: InputEvent) -> void:
    if not event is InputEventKey or not event.pressed or event.echo:
        return
    if event.keycode == KEY_ESCAPE:
        escape_pressed.emit()
        get_viewport().set_input_as_handled()
    elif event.keycode == KEY_F11:
        fullscreen_pressed.emit()
        get_viewport().set_input_as_handled()
