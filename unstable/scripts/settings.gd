class_name GameSettings
extends Node
## The player's settings (autoload "Settings"): key bindings, mouse, video and sound.
## Scripts reach it as `GameSettings.current`: a class name is known everywhere, even
## to scripts a test loads before the autoloads exist (an autoload's name isn't).
## Saved to user://settings.cfg as they change, and applied when the game starts.
## CrewVoice keeps its own voice section in the same file (microphone, push to talk).
##
## Prompts and hints are written with the default keys ("[E] grab", "hold LMB");
## `keys()` swaps in whatever the player bound, so rebinding never leaves the game
## telling you to press the wrong key.

signal changed

const FILE := "user://settings.cfg"
## The actions a player can rebind, in the order the menu lists them.
const ACTIONS := [
	["move_forward", "Move forward"], ["move_back", "Move back"],
	["move_left", "Move left"], ["move_right", "Move right"],
	["sprint", "Sprint"], ["jump", "Jump / swim up"],
	["interact", "Grab / use / let go"], ["remove", "Turn held item / get up"],
	["tool_primary", "Use tool"], ["tool_secondary", "Tool, other way / throw"],
	["tool_1", "Tool 1"], ["tool_2", "Tool 2"], ["tool_3", "Tool 3"],
	["tool_next", "Next tool"], ["tool_prev", "Previous tool"],
	["manifest", "Salvage manifest"], ["push_to_talk", "Push to talk"], ["pause", "Pause menu"],
]
## Keys named in the game's text, and the action each one stands for.
const TOKENS := {
	"[E]": "interact", "[R]": "remove", "[Tab]": "manifest", "[V]": "push_to_talk",
	"[1]": "tool_1", "[2]": "tool_2", "[3]": "tool_3", "[Esc]": "pause",
	"LMB": "tool_primary", "RMB": "tool_secondary",
}
const WINDOW_MODES := ["Windowed", "Fullscreen", "Borderless fullscreen"]
const FPS_CAPS := [0, 60, 120, 144, 165, 240]

## Mouse look speed, as a multiple of the crew member's own `mouse_sensitivity`.
var mouse_sensitivity := 1.0
var invert_y := false
## Field of view, degrees (vertical).
var fov := 80.0
var window_mode := 0
var vsync := true
## 0 = no cap.
var max_fps := 0
## 0..1.
var master_volume := 1.0
var voice_volume := 1.0

## The one running (the autoload).
static var current: GameSettings

## The project's own bindings, to reset to.
var _defaults := {}


func _init() -> void:
	current = self


func _ready() -> void:
	for a in ACTIONS:
		_defaults[a[0]] = InputMap.action_get_events(a[0]).duplicate()
	load_settings()
	apply()


## A test is running (`-s`: a script is the main loop): it neither reads nor writes
## the player's settings, so it runs the same everywhere and changes nothing.
static func testing() -> bool:
	var loop := Engine.get_main_loop()
	return loop != null and loop.get_script() != null


func load_settings() -> void:
	if testing():
		return
	var cfg := ConfigFile.new()
	if cfg.load(FILE) != OK:
		return
	mouse_sensitivity = cfg.get_value("mouse", "sensitivity", mouse_sensitivity)
	invert_y = cfg.get_value("mouse", "invert_y", invert_y)
	fov = cfg.get_value("video", "fov", fov)
	window_mode = cfg.get_value("video", "window_mode", window_mode)
	vsync = cfg.get_value("video", "vsync", vsync)
	max_fps = cfg.get_value("video", "max_fps", max_fps)
	master_volume = cfg.get_value("audio", "master", master_volume)
	voice_volume = cfg.get_value("audio", "voice", voice_volume)
	for a in ACTIONS:
		var saved: Variant = cfg.get_value("input", a[0], null)
		if saved is Array:
			_set_events(a[0], saved)


func save() -> void:
	if testing():
		return
	var cfg := ConfigFile.new()
	cfg.load(FILE)
	cfg.set_value("mouse", "sensitivity", mouse_sensitivity)
	cfg.set_value("mouse", "invert_y", invert_y)
	cfg.set_value("video", "fov", fov)
	cfg.set_value("video", "window_mode", window_mode)
	cfg.set_value("video", "vsync", vsync)
	cfg.set_value("video", "max_fps", max_fps)
	cfg.set_value("audio", "master", master_volume)
	cfg.set_value("audio", "voice", voice_volume)
	for a in ACTIONS:
		cfg.set_value("input", a[0], InputMap.action_get_events(a[0]))
	cfg.save(FILE)


## Put the settings into effect, save them, and tell whoever's listening.
func apply() -> void:
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(master_volume, 0.0001)))
	var voice := AudioServer.get_bus_index("Voice")
	if voice >= 0:
		AudioServer.set_bus_volume_db(voice, linear_to_db(maxf(voice_volume, 0.0001)))
	Engine.max_fps = max_fps
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if vsync else DisplayServer.VSYNC_DISABLED)
		var mode: DisplayServer.WindowMode = [DisplayServer.WINDOW_MODE_WINDOWED, DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN,
			DisplayServer.WINDOW_MODE_FULLSCREEN][clampi(window_mode, 0, 2)]
		if DisplayServer.window_get_mode() != mode:
			DisplayServer.window_set_mode(mode)
	save()
	changed.emit()


# --- Key bindings -------------------------------------------------------------------------

## The action's key in `slot` (0 primary, 1 secondary), or null.
func binding(action: String, slot: int) -> InputEvent:
	var events := InputMap.action_get_events(action)
	return events[slot] if slot < events.size() else null


## Bind `event` to `action` in `slot`. Whatever action had it before gets this one's
## old key there instead (a swap), so no key ever does two things.
func bind(action: String, slot: int, event: InputEvent) -> void:
	var old := binding(action, slot)
	for a in ACTIONS:
		if a[0] == action:
			continue
		var theirs := InputMap.action_get_events(a[0])
		for i in theirs.size():
			if _same(theirs[i], event):
				if old:
					theirs[i] = old
				else:
					theirs.remove_at(i)
				_set_events(a[0], theirs)
				break
	var mine := InputMap.action_get_events(action)
	if slot < mine.size():
		mine[slot] = event
	else:
		mine.append(event)
	_set_events(action, mine)
	apply()


func unbind(action: String, slot: int) -> void:
	var mine := InputMap.action_get_events(action)
	if slot < mine.size():
		mine.remove_at(slot)
		_set_events(action, mine)
		apply()


func reset_keys() -> void:
	for action in _defaults:
		_set_events(action, _defaults[action])
	apply()


func _set_events(action: String, events: Array) -> void:
	InputMap.action_erase_events(action)
	for e: InputEvent in events:
		if e:
			InputMap.action_add_event(action, e)


func _same(a: InputEvent, b: InputEvent) -> bool:
	if a is InputEventKey and b is InputEventKey:
		return _key_of(a) == _key_of(b)
	if a is InputEventMouseButton and b is InputEventMouseButton:
		return a.button_index == b.button_index
	return false


func _key_of(e: InputEventKey) -> int:
	return e.physical_keycode if e.physical_keycode != 0 else e.keycode


## What a key or button is called on screen ("E", "Shift", "LMB", "Wheel up").
func event_name(e: InputEvent) -> String:
	if e is InputEventKey:
		var code := _key_of(e)
		# The key's name on this keyboard's layout (a headless run has no keyboard).
		if e.physical_keycode != 0 and DisplayServer.get_name() != "headless":
			code = DisplayServer.keyboard_get_keycode_from_physical(e.physical_keycode)
		var name := OS.get_keycode_string(code)
		return {"Escape": "Esc"}.get(name, name)
	if e is InputEventMouseButton:
		return {MOUSE_BUTTON_LEFT: "LMB", MOUSE_BUTTON_RIGHT: "RMB", MOUSE_BUTTON_MIDDLE: "MMB",
			MOUSE_BUTTON_WHEEL_UP: "Wheel up", MOUSE_BUTTON_WHEEL_DOWN: "Wheel down",
			MOUSE_BUTTON_XBUTTON1: "Mouse 4", MOUSE_BUTTON_XBUTTON2: "Mouse 5"}.get(e.button_index, "Mouse %d" % e.button_index)
	return "?"


## The key an action is on, for text ("E"), or "unbound".
func key(action: String) -> String:
	var e := binding(action, 0)
	return event_name(e) if e else "unbound"


## `text` with the default keys it names swapped for the ones bound now. (Through
## placeholders, so swapping two keys can't swap them back.)
func keys(text: String) -> String:
	if text == "":
		return text
	var shown := []
	var i := 0
	for token in TOKENS:
		if text.contains(token):
			var bound := key(TOKENS[token])
			shown.append(("[%s]" % bound) if token.begins_with("[") else bound)
			text = text.replace(token, "\u0001%d\u0001" % i)
			i += 1
	var moves := "%s%s%s%s" % [key("move_forward"), key("move_left"), key("move_back"), key("move_right")]
	for pair in [["WASD", moves if moves.length() == 4 else "%s/%s/%s/%s" % [key("move_forward"), key("move_left"), key("move_back"), key("move_right")]],
			["W/S", "%s/%s" % [key("move_forward"), key("move_back")]],
			["A/D", "%s/%s" % [key("move_left"), key("move_right")]]]:
		if text.contains(pair[0]):
			shown.append(pair[1])
			text = text.replace(pair[0], "\u0001%d\u0001" % i)
			i += 1
	for n in shown.size():
		text = text.replace("\u0001%d\u0001" % n, shown[n])
	return text
