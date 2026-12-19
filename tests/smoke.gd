extends SceneTree

const Harbor := preload("res://scenes/harbor.tscn")
var host: Variant
var checks := 0
var failures := 0
var nonce := ""
var save_names: Array[String] = []

func _initialize() -> void:
	_run.call_deferred()

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func _run() -> void:
	nonce = "%s-%s" % [OS.get_process_id(), Time.get_ticks_usec()]
	var path_a := "user://harbor-test-" + nonce + "-a.cfg"
	var path_b := "user://harbor-test-" + nonce + "-b.cfg"
	save_names.assign([path_a, path_b])
	await _open(path_a)
	_tap(KEY_E)
	check(not host.conversation.active, "E far from NPC cannot open a story")
	await _walk_to_keeper()
	_tap(KEY_E)
	check(host.conversation.active and host.conversation.player.visible, "Approach plus E opens real player")
	var started_generation: int = host.conversation.generation
	_key(KEY_E, true, true)
	_key(KEY_E, false)
	check(host.conversation.generation == started_generation, "Held/repeated E does not start twice")
	var start: Vector2 = host.position_on_pier
	_key(KEY_A, true)
	await create_timer(0.12).timeout
	_key(KEY_A, false)
	check(host.position_on_pier == start, "World movement is locked while the player owns input")
	_tap(KEY_ESCAPE)
	await process_frame
	check(not host.conversation.active and host.ledger.route.is_empty() and not FileAccess.file_exists(path_a), "Escape cancels without saving or awarding")
	await _expect_move_left()
	await _walk_to_keeper()
	_tap(KEY_E)
	host.conversation.player.presentation.words.visible_characters = -1
	_tap(KEY_ENTER)
	check(host.conversation.player.story.mode == "choice", "Second cancel fixture has an active choice")
	_tap(KEY_ESCAPE)
	await process_frame
	check(not host.conversation.active and not FileAccess.file_exists(path_a), "Esc from focused options leaves without selecting or rewarding")
	await _select(0, true)
	check(host.ledger.route == "lantern" and host.ledger.label() == "渡口徽章", "Choosing lantern awards the right badge once")
	check(FileAccess.file_exists(path_a) and host.inventory.text.contains("/  1"), "Inventory is changed and receipt saved")
	await _capture("Harbor-Reward-Received")
	check(not host.conversation.active and not host.conversation.player.visible, "Completing gives the world input back")
	await _expect_move_left()
	await _walk_to_keeper()
	await _select(1, false)
	check(host.ledger.route == "lantern" and host.toast.text.contains("已经领过"), "Replaying a different ending does not award twice")
	_tap(KEY_E)
	check(host.conversation.active, "Immediate reopen works after replay")
	_tap(KEY_ESCAPE)
	_tap(KEY_E)
	await process_frame
	check(host.conversation.active and host.conversation.player.story != null, "Late deferred cleanup cannot kill an immediate reopen")
	_tap(KEY_ESCAPE)
	await process_frame
	check(host.ledger.route == "lantern", "Cancelling after earning does not clear or duplicate an existing reward")
	await _open(path_a)
	check(host.ledger.route == "lantern" and host.inventory.text.contains("渡口徽章"), "A restarted host reads the same badge")
	await _expect_move_left()

	await _open(path_b)
	await _walk_to_keeper()
	await _select(1, false)
	check(host.ledger.route == "chart" and host.ledger.label() == "潮汛徽章", "A new save can earn the branch-two badge")
	host.conversation.story_path = "res://tests/not-a-story.stage"
	_tap(KEY_E)
	check(not host.conversation.active and host.toast.text.contains("没有找到"), "Missing-file fallback preserves movement")
	host.conversation.story_path = "res://tests/invalid.stage"
	_tap(KEY_E)
	await process_frame
	check(not host.conversation.active and host.toast.text.contains("无法播放") and host.ledger.route == "chart", "An invalid script unlocks input without touching the reward")
	await _expect_move_left()

	host.queue_free()
	await process_frame
	for save in save_names:
		if FileAccess.file_exists(save):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(save))
	print("Harbor host demo: %d checks / %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _open(save_path: String) -> void:
	if is_instance_valid(host):
		host.queue_free()
		await process_frame
	host = Harbor.instantiate()
	host.save_path = save_path
	root.add_child(host)
	await process_frame

func _walk_to_keeper() -> void:
	var tries := 0
	_key(KEY_D, true)
	while not host.near_keeper and tries < 210:
		await process_frame
		tries += 1
	_key(KEY_D, false)
	check(host.near_keeper, "The actual movement key walks into the NPC interaction radius")

func _expect_move_left() -> void:
	var x: float = host.position_on_pier.x
	_key(KEY_A, true)
	await create_timer(0.13).timeout
	_key(KEY_A, false)
	check(host.position_on_pier.x < x - 10.0, "New movement keypress moves the character after return/reopen")

func _select(index: int, capture_choices: bool) -> void:
	_tap(KEY_E)
	check(host.conversation.active, "NPC conversation starts on E")
	var player: NovelPlayer = host.conversation.player
	player.presentation.words.visible_characters = -1
	_tap(KEY_ENTER)
	await process_frame
	check(player.story.mode == "choice" and player.story.options.size() == 2, "Actual Enter input opens both story choices")
	if capture_choices:
		await _capture("Harbor-Story-Choice")
	var selected: Button = player.presentation.actions.get_child(index)
	selected.grab_focus()
	_tap(KEY_ENTER)
	await process_frame
	check(player.story.mode == "line", "Actual Enter accepts the focused choice")
	player.presentation.words.visible_characters = -1
	_tap(KEY_ENTER)
	await process_frame

func _capture(file_name: String) -> void:
	var output := OS.get_environment("STAGECUE_CAPTURE_DIR")
	if output.is_empty() or DisplayServer.get_name() == "headless":
		return
	await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	check(image.save_png(output.path_join(file_name + ".png")) == OK, "Captured the actual Vulkan frame")

func _tap(key: Key) -> void:
	_key(key, true)
	_key(key, false)

func _key(key: Key, down: bool, repeat: bool = false) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.pressed = down
	event.echo = repeat
	root.push_input(event, true)
