extends Control
## First scene of the game: shows what the ClientSession is doing
## ("Connecting to the server...", "Joining a lobby...") in the middle of the
## screen. After a failure, Enter tries again; Esc quits (handled by App).

@onready var _status_label: Label = %StatusLabel
@onready var _detail_label: Label = %DetailLabel
@onready var _hint_label: Label = %HintLabel
@onready var _version_label: Label = %VersionLabel


func _ready() -> void:
	_status_label.text = ""
	_detail_label.text = ""
	_hint_label.text = "Esc to quit"
	_version_label.text = GameInfo.get_version_text()
	# On the dedicated server this scene is unloaded right away.
	if App.is_dedicated_server():
		return
	# Deferred so App has added the ClientSession to the tree first.
	_start.call_deferred()


func _start() -> void:
	var session := App.client_session
	session.status_changed.connect(_on_status_changed)
	session.failed.connect(_on_failed)
	session.start()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_accept") and App.client_session.step == ClientSession.Step.FAILED:
		get_viewport().set_input_as_handled()
		_hint_label.text = "Esc to quit"
		App.client_session.start()


func _on_status_changed(status: String, detail: String) -> void:
	_status_label.text = status
	_detail_label.text = detail


func _on_failed(_reason: String) -> void:
	_hint_label.text = "Enter to try again  ·  Esc to quit"
