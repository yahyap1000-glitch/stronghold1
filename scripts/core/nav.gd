extends Node
## Screen navigation + Android back-button handling + app lifecycle.
##
##  * The OS back request never closes the app directly: the active screen gets the
##    first chance (on_back() returns true when handled). At the main menu a second
##    back press within 2 s is required to exit ("prevent accidental exit").
##  * When the app is paused/backgrounded the save file is flushed.

signal app_paused
signal app_resumed

var main: Control
var current: Control
var _last_back_ms := -10000
var _toast_cb: Callable


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().set_auto_accept_quit(false)
	get_tree().root.close_requested.connect(_on_close_requested)


func register_main(m: Control, toast_cb: Callable) -> void:
	main = m
	_toast_cb = toast_cb


func toast(msg: String) -> void:
	if _toast_cb.is_valid():
		_toast_cb.call(msg)


func go(screen_name: String, args: Dictionary = {}) -> void:
	if main == null:
		return
	if current and is_instance_valid(current):
		current.queue_free()
	current = main.make_screen(screen_name, args)
	main.holder.add_child(current)


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_WM_GO_BACK_REQUEST:
			handle_back()
		NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT:
			Save.save_now()
			app_paused.emit()
		NOTIFICATION_APPLICATION_RESUMED, NOTIFICATION_APPLICATION_FOCUS_IN:
			app_resumed.emit()
		NOTIFICATION_WM_CLOSE_REQUEST:
			_on_close_requested()


func _unhandled_key_input(event: InputEvent) -> void:
	# desktop convenience: Escape behaves like the Android back button
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		handle_back()


func _on_close_requested() -> void:
	Save.save_now()
	get_tree().quit()


func handle_back() -> void:
	if current and is_instance_valid(current) and current.has_method("on_back"):
		if current.on_back():
			return
	var now := Time.get_ticks_msec()
	if now - _last_back_ms < 2000:
		Save.save_now()
		get_tree().quit()
	else:
		_last_back_ms = now
		toast(Loc.t("back_again"))
