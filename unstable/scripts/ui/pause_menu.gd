extends ColorRect
## Esc menu. The game keeps running underneath: it's online and the facility
## doesn't wait.

signal resume_requested
signal restart_requested
signal leave_requested

@onready var restart_button: Button = %RestartButton
@onready var controls: Label = %Controls
@onready var push_to_talk: CheckButton = %PushToTalk
@onready var microphone: OptionButton = %Microphone


func open(can_restart: bool, controls_hint: String) -> void:
	restart_button.visible = can_restart
	controls.text = controls_hint
	push_to_talk.set_pressed_no_signal(CrewVoice.push_to_talk)
	microphone.clear()
	for device in AudioServer.get_input_device_list():
		microphone.add_item("Mic: " + device)
		if device == AudioServer.input_device:
			microphone.select(microphone.item_count - 1)
	visible = true


## Off: an open mic that sends while you talk. On: only while you hold V.
func _on_push_to_talk_toggled(on: bool) -> void:
	CrewVoice.set_push_to_talk(on)


func _on_microphone_selected(index: int) -> void:
	CrewVoice.set_microphone(AudioServer.get_input_device_list()[index])


func _on_resume_pressed() -> void:
	resume_requested.emit()


func _on_restart_pressed() -> void:
	restart_requested.emit()


func _on_leave_pressed() -> void:
	leave_requested.emit()
