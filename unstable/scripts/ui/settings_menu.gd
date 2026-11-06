class_name SettingsMenu
extends ColorRect
## The settings screen: controls (see and rebind every key), mouse, video and audio.
## It only shows and edits; the Settings autoload holds, applies and saves.
## Opened from the main menu and the pause menu; Back or Esc emits `closed`.

signal closed

@onready var bindings: VBoxContainer = %Bindings
@onready var row_template: HBoxContainer = %BindingRowTemplate
@onready var listening: Label = %Listening
@onready var sensitivity: HSlider = %Sensitivity
@onready var sensitivity_value: Label = %Value
@onready var invert_y: CheckButton = %InvertY
@onready var window_mode: OptionButton = %WindowMode
@onready var vsync: CheckButton = %VSync
@onready var max_fps: OptionButton = %MaxFps
@onready var fov: HSlider = %Fov
@onready var fov_value: Label = %FovValue
@onready var master: HSlider = %Master
@onready var master_value: Label = %MasterValue
@onready var voice: HSlider = %Voice
@onready var voice_value: Label = %VoiceValue
@onready var microphone: OptionButton = %Microphone
@onready var push_to_talk: CheckButton = %PushToTalk

## Waiting for a key for this [action, slot], or empty.
var _waiting: Array = []
## action -> [primary button, secondary button]
var _buttons := {}


func _ready() -> void:
	for a in GameSettings.ACTIONS:
		var row := row_template.duplicate() as HBoxContainer
		row.name = a[0]
		row.visible = true
		(row.get_node("Name") as Label).text = a[1]
		var pair: Array[Button] = [row.get_node("Primary") as Button, row.get_node("Secondary") as Button]
		for slot in 2:
			pair[slot].toggle_mode = true
			pair[slot].pressed.connect(_listen.bind(a[0], slot))
			pair[slot].gui_input.connect(_on_binding_gui_input.bind(a[0], slot))
		_buttons[a[0]] = pair
		bindings.add_child(row)
	for m in GameSettings.WINDOW_MODES:
		window_mode.add_item(m)
	for f in GameSettings.FPS_CAPS:
		max_fps.add_item("No cap" if f == 0 else "%d" % f)


## Show it, with the settings as they are now.
func open() -> void:
	_waiting = []
	listening.text = ""
	_refresh()
	visible = true


func _refresh() -> void:
	for action in _buttons:
		for slot in 2:
			var e := GameSettings.current.binding(action, slot)
			_buttons[action][slot].text = GameSettings.current.event_name(e) if e else "—"
			_buttons[action][slot].set_pressed_no_signal(false)
	sensitivity.set_value_no_signal(GameSettings.current.mouse_sensitivity)
	sensitivity_value.text = "%.2f" % GameSettings.current.mouse_sensitivity
	invert_y.set_pressed_no_signal(GameSettings.current.invert_y)
	window_mode.select(GameSettings.current.window_mode)
	vsync.set_pressed_no_signal(GameSettings.current.vsync)
	max_fps.select(maxi(GameSettings.FPS_CAPS.find(GameSettings.current.max_fps), 0))
	fov.set_value_no_signal(GameSettings.current.fov)
	fov_value.text = "%d°" % roundi(GameSettings.current.fov)
	master.set_value_no_signal(GameSettings.current.master_volume)
	master_value.text = "%d%%" % roundi(GameSettings.current.master_volume * 100.0)
	voice.set_value_no_signal(GameSettings.current.voice_volume)
	voice_value.text = "%d%%" % roundi(GameSettings.current.voice_volume * 100.0)
	push_to_talk.set_pressed_no_signal(CrewVoice.push_to_talk)
	microphone.clear()
	for device in AudioServer.get_input_device_list():
		microphone.add_item(device)
		if device == AudioServer.input_device:
			microphone.select(microphone.item_count - 1)


# --- Rebinding ---------------------------------------------------------------------------

func _listen(action: String, slot: int) -> void:
	_refresh()
	_waiting = [action, slot]
	_buttons[action][slot].text = "press a key"
	_buttons[action][slot].set_pressed_no_signal(true)
	listening.text = "Press a key or mouse button for \"%s\" (Esc cancels)" % _label(action)


## A right-click on a key clears it.
func _on_binding_gui_input(event: InputEvent, action: String, slot: int) -> void:
	if _waiting.is_empty() and event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		GameSettings.current.unbind(action, slot)
		_refresh()
		accept_event()


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if _waiting.is_empty():
		if event.is_action_pressed("pause"):
			_on_back_pressed()
			get_viewport().set_input_as_handled()
		return
	var bound: InputEvent = null
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_ESCAPE:
			_waiting = []
			listening.text = ""
			_refresh()
			get_viewport().set_input_as_handled()
			return
		var k := InputEventKey.new()
		k.physical_keycode = event.physical_keycode
		bound = k
	elif event is InputEventMouseButton and event.pressed:
		var b := InputEventMouseButton.new()
		b.button_index = event.button_index
		bound = b
	if bound:
		GameSettings.current.bind(_waiting[0], _waiting[1], bound)
		_waiting = []
		listening.text = ""
		_refresh()
		get_viewport().set_input_as_handled()


func _label(action: String) -> String:
	for a in GameSettings.ACTIONS:
		if a[0] == action:
			return a[1]
	return action


func _on_reset_keys_pressed() -> void:
	GameSettings.current.reset_keys()
	_refresh()


# --- Everything else ---------------------------------------------------------------------

func _on_sensitivity_changed(v: float) -> void:
	GameSettings.current.mouse_sensitivity = v
	sensitivity_value.text = "%.2f" % v
	GameSettings.current.apply()


func _on_invert_y_toggled(on: bool) -> void:
	GameSettings.current.invert_y = on
	GameSettings.current.apply()


func _on_window_mode_selected(i: int) -> void:
	GameSettings.current.window_mode = i
	GameSettings.current.apply()


func _on_vsync_toggled(on: bool) -> void:
	GameSettings.current.vsync = on
	GameSettings.current.apply()


func _on_max_fps_selected(i: int) -> void:
	GameSettings.current.max_fps = GameSettings.FPS_CAPS[i]
	GameSettings.current.apply()


func _on_fov_changed(v: float) -> void:
	GameSettings.current.fov = v
	fov_value.text = "%d°" % roundi(v)
	GameSettings.current.apply()


func _on_master_changed(v: float) -> void:
	GameSettings.current.master_volume = v
	master_value.text = "%d%%" % roundi(v * 100.0)
	GameSettings.current.apply()


func _on_voice_changed(v: float) -> void:
	GameSettings.current.voice_volume = v
	voice_value.text = "%d%%" % roundi(v * 100.0)
	GameSettings.current.apply()


func _on_microphone_selected(i: int) -> void:
	CrewVoice.set_microphone(AudioServer.get_input_device_list()[i])


func _on_push_to_talk_toggled(on: bool) -> void:
	CrewVoice.set_push_to_talk(on)


func _on_back_pressed() -> void:
	_waiting = []
	visible = false
	closed.emit()
