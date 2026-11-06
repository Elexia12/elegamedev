class_name CrewVoice
extends Node3D
## Proximity chat. The owner's microphone plays into the muted "Mic" bus, where a
## capture effect hands it back to us. It's cut into 20 ms packets at 16 kHz, each
## sample squeezed to 8 bits (mu-law, as phone lines do: no plugin needed), and sent
## to everyone; the host relays. Every peer plays a crew member's voice from their
## head (Speaker), so it fades with distance and comes from where they are. It goes
## muffled behind walls and under water, and stops when they pass out.
## Only online: playing solo, the microphone is never opened.

## Hold to talk (`push_to_talk`), or an open mic that sends while you're loud enough.
## This machine's choice, saved between runs (the pause menu sets it).
static var push_to_talk := false
const SETTINGS := "user://settings.cfg"

## Open mic: how loud you must be to send (RMS, 0 to 1), and how long it stays
## open after you stop (s), so the ends of words aren't cut.
@export var gate := 0.015
@export var gate_hold := 0.4
## Your microphone's loudness going out.
@export var mic_gain := 1.0
## A voice behind a wall: what's left of its highs (Hz), and how much quieter (dB).
@export var wall_cutoff := 1100.0
@export var wall_db := -7.0
## Under water, the speaker's or yours: what's left of its highs (Hz).
@export var water_cutoff := 420.0
## Your own breathing dips this much while someone near you talks (dB).
@export var breath_duck_db := -14.0
## How much of a voice arrives before it starts playing (s): rides out a bumpy
## connection, at the cost of that much delay.
@export var jitter := 0.08

const RATE := 16000
const PACKET := 320

## Every peer: this crew member's voice is arriving.
var speaking := false
## Received samples so far, and packets this owner has said were worth sending
## (tests and the curious).
var heard := 0
var sent := 0

var crew: CrewMember
var _capture: AudioEffectCapture
var _ratio := 1.0
var _acc := 0.0
var _acc_n := 0.0
var _out := PackedFloat32Array()
var _open_for := 0.0
var _queue := PackedFloat32Array()
var _quiet_for := 0.0
var _playback: AudioStreamGeneratorPlayback
var _muffle := 0.0
var _decode := PackedFloat32Array()

@onready var speaker: AudioStreamPlayer3D = $Speaker
@onready var mic: AudioStreamPlayer = $Mic


static func _static_init() -> void:
	var loop := Engine.get_main_loop()
	if loop != null and loop.get_script() != null:
		return  # a test run: the player's settings stay out of it (see Settings.testing)
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS) == OK:
		push_to_talk = cfg.get_value("voice", "push_to_talk", false)
		var device: String = cfg.get_value("voice", "microphone", "")
		if device in AudioServer.get_input_device_list():
			AudioServer.input_device = device


static func set_push_to_talk(on: bool) -> void:
	push_to_talk = on
	_save("push_to_talk", on)


## Which microphone to use (one of AudioServer.get_input_device_list()).
static func set_microphone(device: String) -> void:
	AudioServer.input_device = device
	_save("microphone", device)


static func _save(key: String, value: Variant) -> void:
	var loop := Engine.get_main_loop()
	if loop != null and loop.get_script() != null:
		return
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS)
	cfg.set_value("voice", key, value)
	cfg.save(SETTINGS)


func _ready() -> void:
	crew = get_parent().get_parent() as CrewMember
	_decode.resize(256)
	for b in 256:
		_decode[b] = _from_mulaw(b)
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = RATE
	gen.buffer_length = 0.5
	speaker.stream = gen
	if crew.is_multiplayer_authority() and _online():
		var bus := AudioServer.get_bus_index("Mic")
		if bus >= 0:
			_capture = AudioServer.get_bus_effect(bus, 0) as AudioEffectCapture
			_ratio = AudioServer.get_mix_rate() / RATE
			mic.play()


func _online() -> bool:
	return multiplayer.multiplayer_peer != null and not multiplayer.multiplayer_peer is OfflineMultiplayerPeer


func _process(delta: float) -> void:
	if _capture:
		_listen()
	_play(delta)
	if crew.is_multiplayer_authority():
		_duck_breathing(delta)


# --- Sending (the owner) ------------------------------------------------------------

## Owner: whatever the microphone gave us since last frame.
func _listen() -> void:
	var frames := _capture.get_frames_available()
	if frames > 0:
		send_samples(_capture.get_buffer(frames), AudioServer.get_mix_rate())


## Owner: mono-mix, bring down to 16 kHz, and send it in packets. Tests call this
## with a made-up voice, since a headless run has no microphone.
func send_samples(stereo: PackedVector2Array, rate: float) -> void:
	_ratio = rate / RATE
	for f in stereo:
		_acc += (f.x + f.y) * 0.5
		_acc_n += 1.0
		if _acc_n >= _ratio:
			_out.append(clampf(_acc / _acc_n * mic_gain, -1.0, 1.0))
			_acc = 0.0
			_acc_n -= _ratio
	while _out.size() >= PACKET:
		var chunk := _out.slice(0, PACKET)
		_out = _out.slice(PACKET)
		_send(chunk)


func _send(chunk: PackedFloat32Array) -> void:
	var talk := _wants_to_talk(chunk)
	if not talk or crew.knocked() or crew.mission == null or not crew.mission.running():
		return
	var packet := PackedByteArray()
	packet.resize(chunk.size())
	for i in chunk.size():
		packet[i] = _to_mulaw(chunk[i])
	sent += 1
	if _online():
		_voice.rpc(packet)


func _wants_to_talk(chunk: PackedFloat32Array) -> bool:
	if push_to_talk:
		return Input.is_action_pressed("push_to_talk")
	var sum := 0.0
	for s in chunk:
		sum += s * s
	if sqrt(sum / chunk.size()) > gate or Input.is_action_pressed("push_to_talk"):
		_open_for = gate_hold
	else:
		_open_for -= float(chunk.size()) / RATE
	return _open_for > 0.0


# --- Receiving (every other peer) --------------------------------------------------------

## A packet of this crew member's voice. Unreliable and in order: a late packet is
## worth nothing, so it isn't resent.
@rpc("authority", "call_remote", "unreliable_ordered")
func _voice(packet: PackedByteArray) -> void:
	if crew.knocked() or packet.size() > PACKET * 4:
		return
	for b in packet:
		_queue.append(_decode[b])
	heard += packet.size()
	_quiet_for = 0.0
	speaking = true


func _play(delta: float) -> void:
	_quiet_for += delta
	# No packets for a moment: they've stopped talking. Whatever is still waiting
	# after a second is stale (their speaker stalled) and goes.
	if _quiet_for > 0.3:
		speaking = false
	if _quiet_for > 1.0:
		_queue.clear()
	if not speaking and _queue.is_empty():
		if speaker.playing:
			speaker.stop()
		return
	if not speaker.playing:
		if _queue.size() < int(jitter * RATE):
			return
		speaker.play()
		_playback = speaker.get_stream_playback() as AudioStreamGeneratorPlayback
	if _playback == null:
		return
	var room := mini(_playback.get_frames_available(), _queue.size())
	if room > 0:
		var frames := PackedVector2Array()
		frames.resize(room)
		for i in room:
			frames[i] = Vector2(_queue[i], _queue[i])
		_playback.push_buffer(frames)
		_queue = _queue.slice(room)
	# A long stall left too much waiting: drop the oldest, or it lags further and further behind.
	if _queue.size() > RATE / 2:
		_queue = _queue.slice(_queue.size() - int(jitter * RATE))
	_muffle_through_the_world(delta)


## Every peer: walls between you and the speaker, or water over either of you,
## take the highs off their voice.
func _muffle_through_the_world(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null or crew.mission == null:
		return
	var from := cam.global_position
	var to := global_position
	var blocked := false
	var query := PhysicsRayQueryParameters3D.create(from, to, 1)
	var me := crew.mission.crew.local_member()
	var skip: Array[RID] = [crew.get_rid()]
	if me:
		skip.append(me.get_rid())
	query.exclude = skip
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty() and (hit.position as Vector3).distance_to(to) > 0.4:
		blocked = true
	var wet := crew.mission.water_surface_at(to) > to.y or crew.mission.water_surface_at(from) > from.y
	var cutoff := water_cutoff if wet else wall_cutoff if blocked else 20500.0
	var quieter := wall_db if blocked or wet else 0.0
	var t := 1.0 - exp(-10.0 * delta)
	speaker.attenuation_filter_cutoff_hz = lerpf(speaker.attenuation_filter_cutoff_hz, cutoff, t)
	_muffle = lerpf(_muffle, quieter, t)
	speaker.volume_db = _muffle


# --- Your breathing makes room --------------------------------------------------------

func _duck_breathing(delta: float) -> void:
	if crew.mission == null:
		return
	var near := false
	for c in crew.mission.crew.members():
		if c != crew and c.voice.speaking and c.global_position.distance_to(crew.global_position) < c.voice.speaker.max_distance:
			near = true
			break
	var want := breath_duck_db if near else 0.0
	var t := 1.0 - exp(-8.0 * delta)
	for s: LoopSound in [crew.heavy_sound, crew.catch_breath_sound]:
		s.duck_db = lerpf(s.duck_db, want, t)


# --- Mu-law: 8 bits per sample, finer near silence where ears are sharpest --------------

static func _to_mulaw(x: float) -> int:
	var m := log(1.0 + 255.0 * absf(x)) / log(256.0)
	var q := clampi(int(m * 127.0 + 0.5), 0, 127)
	return q | 128 if x < 0.0 else q


static func _from_mulaw(b: int) -> float:
	var m := float(b & 127) / 127.0
	var mag := (pow(256.0, m) - 1.0) / 255.0
	return -mag if b & 128 else mag
