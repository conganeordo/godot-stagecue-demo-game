extends Control
## An ordinary host scene wrapping the public StageCue signals.
## No world state, player inventory or save data lives here.

signal opened
signal returned(reason: String, detail: String)

const KEEPER_STORY := "res://stories/keeper.stage"
var story_path := KEEPER_STORY
var active := false
var generation := 0
@onready var player: NovelPlayer = $StoryPlayer

func _ready() -> void:
	player.set_presentation(NovelPlayer.PURE_MODE)
	player.compose_over_host = true
	player.hide()
	player.finished.connect(func(result: Dictionary) -> void: _leave("finished", str(result.get("route", ""))))
	player.exit_requested.connect(func(_reason: String) -> void: _leave("cancelled"))
	player.playback_error.connect(func(message: String) -> void: _leave("failed", message))

func begin() -> void:
	if active:
		return
	var story := FileAccess.open(story_path, FileAccess.READ)
	if not story:
		returned.emit("missing", "")
		return
	generation += 1
	active = true
	player.show()
	opened.emit()
	# A compile failure can emit playback_error before start_content returns.
	var started := player.start_content(story.get_as_text(), {"id": "harbor.keeper", "skip_policy": "disabled"})
	if not started and active:
		_leave("failed")

func _leave(reason: String, detail: String = "") -> void:
	if not active:
		return
	active = false
	player.hide()
	# Don't stop a new story that has been opened within this input frame.
	_retire.call_deferred(generation)
	returned.emit(reason, detail)

func _retire(previous: int) -> void:
	if previous == generation and not active:
		player.stop()
