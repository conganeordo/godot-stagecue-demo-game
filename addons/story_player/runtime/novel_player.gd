class_name NovelPlayer
extends Control

signal finished(result: Dictionary)
signal exit_requested(reason: String)
signal host_action_requested(id: String)
signal playback_error(message: String)
## Author diagnostic: a required choice or its default was unavailable.
signal skip_blocked(reason: String, line: int)

const SKIP_DISABLED := "disabled"
const SKIP_FINISH := "finish_with_defaults"
const SKIP_CHOICE := "stop_at_choice"
const SKIP_POLICIES := [SKIP_DISABLED, SKIP_FINISH, SKIP_CHOICE]
@export_enum("disabled","finish_with_defaults","stop_at_choice") var default_skip_policy: String = SKIP_CHOICE

@export var presenter_scene: PackedScene = preload("res://addons/story_player/novel_presenter.tscn")
@export var toolbar_config: NovelToolbarConfig = preload("res://addons/story_player/default_novel_toolbar.tres")

var story: NovelStorySession
var presentation: NovelPresenter
var custom_frontend: NovelStoryFrontend
var _last_frontend_frame := {}
var _choice_serial := 0
var _visible_choice_issue := ""
var classic_presenter: NovelPresenter
var scene_presenter: NovelStoryScenePresenter
var host_paused := false:
	set(value):
		host_paused = value
		if sound:
			sound.set_paused(value)
		if chrome:
			_refresh_skip()
@export_range(0.0,3.0,0.05) var music_fade_seconds := 0.55:
	set(value):
		music_fade_seconds = clampf(value,0.0,3.0)
		if sound:
			sound.music_fade_seconds = music_fade_seconds
var _next_voice := ""
var content_source := ""
var content_info := {}
var speaker_names: Dictionary = {}
@export var host_menu_entries: Array[Dictionary] = []
var classic_style_index := 0
var classic_speed := 1.0
var sound: NovelAudio
var backdrop: TextureRect
var _background: NovelVisualBlend
var director: NovelStageDirector
var _scenery := {}
var _filters := {}
var _portrait_adapters := {}
@export var compose_over_host := false:
	set(value):
		compose_over_host = value
		if director:
			director.set_overlay(value)
var cast_stage: NovelCastStage
# Compatibility accessor for the pre-cast player.
var portrait: TextureRect:
	get: return cast_stage.visual_for(NovelCastStage.LEGACY) if cast_stage else null
@export var reduce_stage_motion := false:
	set(value):
		reduce_stage_motion = value
		if value and _background:
			_background.snap()
		if cast_stage:
			cast_stage.reduce_motion = value
			if value:
				cast_stage.snap()
		if value and director:
			director.snap()
		if story and not story.history.is_empty() and presentation:
			var line: Dictionary = story.history.back()
			if line.get("rich",false):
				var visible_chars := presentation.words.visible_characters
				_tagged = NovelStageText.parse(line.text,value)
				presentation.words.text = _tagged.bbcode
				presentation.words.visible_characters = visible_chars
var chrome: NovelChrome
var auto_enabled := false
var catalog: Dictionary
var matte_flags := {}
var style_index := 0
const STYLES := ["日式", "极简", "Metro", "二游剧情", "纯播放"]
const SCENE_MODE := 3
const PURE_MODE := 4
var confirm: ConfirmationDialog
var history_box: AcceptDialog
var history_text: RichTextLabel
var _dialogs: NovelReadingDialogs
var last_result := {}
var speed := 1.0
var _clock := NovelPlaybackClock.new()
var timer: float:
	get: return _clock.timer
	set(value): _clock.timer = value
var typing: float:
	get: return _clock.typing
	set(value): _clock.typing = value
var _tagged := {}
var _pause_cursor: int:
	get: return _clock.pause_cursor
	set(value): _clock.pause_cursor = value
var _pause_seconds: float:
	get: return _clock.pause_seconds
	set(value): _clock.pause_seconds = value
var loading_skip := false
var _session_epoch := 0
var _semantic_key := ""
var _host_events := NovelHostEvents.new()
var _confirm_epoch := -1
var read_archive: Dictionary = {}
var stage := {"bg":"none","actor":"none","music":"none","cg":"none","filter":"none","camera":[1.0,0.0,0.0]}

func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Microsoft YaHei UI", "Microsoft YaHei", "Noto Sans CJK SC", "PingFang SC", "Yu Gothic UI", "Malgun Gothic", "Noto Sans CJK JP", "Noto Sans CJK KR", "sans-serif"])
	var local_theme := Theme.new()
	local_theme.default_font = font
	local_theme.default_font_size = 17
	theme = local_theme
	sound = NovelAudio.new()
	sound.music_fade_seconds = music_fade_seconds
	add_child(sound)
	sound.set_paused(host_paused)
	director = NovelStageDirector.new()
	add_child(director)
	director.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	backdrop = _image()
	backdrop.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	backdrop.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_background = NovelVisualBlend.new()
	_background.front = backdrop
	director.world.add_child(_background)
	director.install_tint(Color("#06132230"))
	director.set_overlay(compose_over_host)
	cast_stage = NovelCastStage.new()
	cast_stage.reduce_motion = reduce_stage_motion
	cast_stage.resolve = _portrait_art
	director.world.add_child(cast_stage)
	cast_stage.set_anchors_and_offsets_preset(PRESET_FULL_RECT)

	classic_presenter = presenter_scene.instantiate() as NovelPresenter
	_mount_presenter(classic_presenter)
	scene_presenter = preload("res://addons/story_player/story_scene_presenter.tscn").instantiate() as NovelStoryScenePresenter
	_mount_presenter(scene_presenter)
	presentation = classic_presenter
	_dialogs = NovelReadingDialogs.new()
	add_child(_dialogs)
	confirm = _dialogs.confirm
	history_box = _dialogs.history_box
	history_text = _dialogs.history_text
	confirm.confirmed.connect(_confirm_skip)
	confirm.canceled.connect(func() -> void: _confirm_epoch = -1)
	chrome = NovelChrome.new()
	chrome.toolbar_config = toolbar_config
	chrome.host_items = host_menu_entries
	add_child(chrome)
	chrome.action.connect(_handle_action)
	_refresh_transport()
	presentation.hide()

func _image() -> TextureRect:
	var rect := TextureRect.new()
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	director.world.add_child(rect)
	return rect

func _mount_presenter(candidate: NovelPresenter) -> void:
	add_child(candidate)
	candidate.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	candidate.hide()
	candidate.continued.connect(_continue)
	candidate.selected.connect(func(i: int) -> void:
		if candidate == presentation and story and not chrome.overlay_open() and not host_paused:
			story.choose(i)
	)

func _select_presenter(next: int) -> void:
	var old_view := presentation
	var shown := presentation.words.visible_characters
	presentation.hide()
	if style_index < SCENE_MODE and next >= SCENE_MODE:
		classic_speed = speed
		speed = 1.0
	elif style_index >= SCENE_MODE and next < SCENE_MODE:
		speed = classic_speed
	style_index = next
	presentation = scene_presenter if next >= SCENE_MODE else classic_presenter
	presentation.set_style(STYLES[next])
	chrome.set_style(STYLES[next])
	_refresh_transport()
	if story:
		presentation.show()
		if old_view != presentation:
			if not story.history.is_empty():
				var line: Dictionary = story.history.back()
				_show_line(speaker_names.get(line.speaker,line.speaker),line.text,line.get("rich",false))
				presentation.words.visible_characters = shown
			if story.mode == "choice":
				_render_choice(story.options)
			elif style_index == PURE_MODE or story.mode != "line":
				presentation.proceed.hide()
		if style_index == PURE_MODE:
			presentation.proceed.hide()
		_refresh_skip()
	_sync_frontend_visibility()
	_publish_frontend()

## The player owns this view after installation; passing null returns to
## the built-in presenter without rebuilding the running story.
func install_frontend(view: NovelStoryFrontend) -> bool:
	if view and view.get_parent() != null and view != custom_frontend:
		return false
	if view == custom_frontend:
		return true
	if is_instance_valid(custom_frontend):
		remove_child(custom_frontend)
		custom_frontend.queue_free()
	custom_frontend = view
	_choice_serial += 1 # A different front end cannot accept old UI requests.
	_last_frontend_frame = {}
	if is_instance_valid(view):
		add_child(view)
		view.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		view.advance_requested.connect(advance)
		view.option_requested_for.connect(func(choice_id: int,index: int) -> void:
			if custom_frontend == view and choice_id >= 0:
				select_choice(index,choice_id)
		)
		view.skip_requested.connect(func() -> void: skip())
		view.leave_requested.connect(func() -> void: exit_requested.emit("frontend"))
		view.auto_requested.connect(set_playback_auto)
	_sync_frontend_visibility()
	_publish_frontend()
	return true

func install_frontend_scene(scene: PackedScene) -> bool:
	if not scene:
		return install_frontend(null)
	var node := scene.instantiate()
	if not node is NovelStoryFrontend:
		node.queue_free()
		return false
	return install_frontend(node)

func set_playback_auto(enabled: bool) -> void:
	_set_auto(enabled)
	_publish_frontend()

func _sync_frontend_visibility() -> void:
	var built_in := not is_instance_valid(custom_frontend)
	chrome.visible = built_in
	if presentation:
		presentation.visible = built_in and story != null

func _publish_frontend() -> void:
	if not is_instance_valid(custom_frontend):
		return
	var line: Dictionary = story.history.back() if story and not story.history.is_empty() else {}
	var speaker_id := str(line.get("speaker",""))
	var current_mode: String = story.mode if story else "idle"
	var frame := {
		"epoch":_session_epoch, "phase":current_mode, "title":str(content_info.get("title","")) if story else "",
		"speaker_id":speaker_id, "speaker":speaker_names.get(speaker_id,speaker_id), "text":str(_tagged.get("plain",line.get("text",""))) if story else "",
		"markup":str(_tagged.get("bbcode","")) if story else "",
		"visible_characters":presentation.words.visible_characters if story else -1,
		"choices":story.options.duplicate(true) if current_mode == "choice" else [],
		"choice_id":current_choice_id(), "choice_issue":story.choice_issue if current_mode == "choice" else "",
		"can_skip":_skip_denial().is_empty(), "auto":auto_enabled,"rate":speed,"paused":host_paused,
		"result":last_result.duplicate(true) if current_mode == "ended" else {}
	}
	if frame != _last_frontend_frame:
		_last_frontend_frame = frame
		custom_frontend.render_story(frame.duplicate(true))

func _handle_action(command: String) -> void:
	if style_index == PURE_MODE:
		return
	if style_index == SCENE_MODE and command not in ["auto","skip"]:
		return
	if command.begins_with("host_"):
		for entry: Dictionary in host_menu_entries:
			var allowed := str(entry.get("id",""))
			if command == "host_" + allowed and allowed.is_valid_identifier():
				host_action_requested.emit(allowed)
				return
		return
	match command:
		"history": _show_history()
		"more","menu": chrome.set_menu_open(not chrome.tray.visible)
		"close": chrome.set_menu_open(false)
		"auto": _set_auto(not auto_enabled)
		"speed": chrome.open_speed()
		"speed_1","speed_15","speed_2":
			_set_speed(NovelChrome.RATE_PICKS[command])
			chrome.close_speed()
		"speed_back": chrome.close_speed()
		"style":
			classic_style_index = (style_index + 1) % SCENE_MODE
			_select_presenter(classic_style_index)
		"skip":
			var denied := _skip_denial()
			if denied == "choice" and style_index < SCENE_MODE:
				chrome.set_menu_open(false)
				_notice("这里需要你做选择，跳过不会替你选。")
				return
			if not denied.is_empty():
				return
			chrome.set_menu_open(false)
			_ask_skip()

func set_presentation(mode: int) -> void:
	if mode >= 0 and mode < STYLES.size():
		_select_presenter(mode)

func setup_assets(items: Dictionary, names: Dictionary = {}) -> void:
	catalog = items.duplicate(true)
	speaker_names = names.duplicate(true)
	matte_flags.clear()

func configure_audio(themes: Dictionary, cues: Dictionary, voices: Dictionary = {}) -> void:
	sound.configure(themes,cues,voices)

## Affects only this instance's timeline and audio, not the host's scene tree.
func set_playback_paused(paused: bool) -> void:
	host_paused = paused

func show_idle_preview(asset_id: String = "none") -> void:
	_show_background(asset_id, true)

func _retire_story(reason: String = "replace") -> void:
	_host_events.retire(self,_session_epoch,story,reason)
	if story:
		var was_active := story.mode not in ["idle","ended","failed","cancelled"]
		story.read_lines = story.read_lines.duplicate(true)
		if was_active:
			story.cancel()
	_session_epoch += 1
	_choice_serial += 1
	_visible_choice_issue = ""
	_confirm_epoch = -1
	story = null
	confirm.hide()
	history_box.hide()
	_background.clear()
	director.clear()
	cast_stage.clear()
	cast_stage.show()
	classic_presenter.cancel_reveal()
	scene_presenter.cancel_reveal()

func stop() -> void:
	_retire_story("stop")
	_next_voice = ""
	sound.reset()
	presentation.hide()
	chrome.show_cover()
	_sync_frontend_visibility()
	_publish_frontend()

func start_content(source: String, info: Dictionary = {}) -> bool:
	return _start_program(source,info,NovelStageScript.compile(source))

func start_builder(builder: NovelStoryBuilder, info: Dictionary = {}) -> bool:
	if builder == null:
		return false
	var program := builder.build()
	return _start_program(program.source,info,program,builder.event_bindings(),builder.hooks())

func _start_program(source: String, info: Dictionary, program: Dictionary, bindings: Dictionary = {}, hooks: Dictionary = {}) -> bool:
	if not _valid_skip_policy(info):
		playback_error.emit("Unknown skip policy")
		return false
	if not program.errors.is_empty():
		playback_error.emit(str(program.errors))
		return false
	_prepare_content(source,info)
	_host_events.bind_session(bindings,hooks)
	_semantic_key = NovelStorySnapshot.fingerprint(program)
	var session := story
	return session.start(program,NovelStorySnapshot.file_key(info,_semantic_key),_lifecycle.bind("opened",{}))

## Start structured [op, arg, ...] lines with the same semantics as text.
func start_steps(steps: Array, info: Dictionary = {}) -> bool:
	var program := NovelStoryCompiler.compile_steps(steps)
	return _start_program(program.source,info,program)

func restore_steps(steps: Array, info: Dictionary, data: Dictionary, migrate: Callable = Callable()) -> bool:
	return restore_content(NovelStoryCompiler.encode_steps(steps),info,data,migrate)

func start_stage_steps(steps: Array, info: Dictionary = {}) -> bool:
	var program := NovelStageScript.compile_steps(steps)
	return _start_program(program.source,info,program)

func restore_stage_steps(steps: Array, info: Dictionary, data: Dictionary, migrate: Callable = Callable()) -> bool:
	var program := NovelStageScript.compile_steps(steps)
	return program.errors.is_empty() and restore_content(program.source,info,data,migrate)

func _prepare_content(source: String, info: Dictionary, reason: String = "replace") -> void:
	loading_skip = false
	_retire_story(reason)
	content_source = source
	content_info = info.duplicate(true)
	last_result = {}
	timer = 0.0
	_next_voice = ""
	sound.reset()
	sound.suspend_voice(false)
	stage = {"bg":"none","actor":"none","music":"none","cg":"none","filter":"none","camera":[1.0,0.0,0.0]}
	chrome.show_story(str(content_info.get("title","")))
	presentation.show()
	presentation.show_line("", "")
	_tagged = {}
	_pause_cursor = 0
	_pause_seconds = 0.0
	story = NovelStorySession.new()
	_sync_frontend_visibility()
	story.read_lines = read_archive
	var epoch := _session_epoch
	story.event.connect(func(op: String,args: Array) -> void:
		if _session_epoch == epoch:
			_display(op,args)
	)
	story.finished.connect(func(result: Dictionary) -> void:
		if _session_epoch == epoch:
			_finish(result)
	)
	story.failed.connect(func(message: String) -> void:
		if _session_epoch == epoch:
			_failure(message)
	)
	_refresh_skip()

func export_snapshot() -> Dictionary:
	if not story:
		return {}
	var data := story.checkpoint()
	if data.is_empty():
		return {}
	var scene := stage.duplicate(true)
	scene.cast = cast_stage.export_state()
	return {"version":2,"source":content_source.sha256_text(),"semantic":_semantic_key,
		"story_id":str(content_info.get("id","")),"revision":str(content_info.get("revision","1")),
		"checkpoint":NovelStorySnapshot.checkpoint_name(story.code,story.pc),"story":data,"stage":scene}

func restore_content(source: String, info: Dictionary, data: Dictionary, migrate: Callable = Callable()) -> bool:
	return _restore_program(source,info,data,{}, {},migrate)

func restore_builder(builder: NovelStoryBuilder, info: Dictionary, data: Dictionary, migrate: Callable = Callable()) -> bool:
	if builder == null:
		return false
	var program := builder.build()
	return program.errors.is_empty() and _restore_program(program.source,info,data,builder.event_bindings(),builder.hooks(),migrate)

func _restore_program(source: String, info: Dictionary, data: Dictionary, bindings: Dictionary = {}, hooks: Dictionary = {}, migrate: Callable = Callable()) -> bool:
	if not _valid_skip_policy(info):
		return false
	var epoch := _session_epoch
	var request := NovelSnapshotRestore.prepare(source,info,data,read_archive,migrate,
		func() -> bool: return _session_epoch == epoch,cast_stage.valid_state)
	if request.is_empty():
		return false
	var probe: NovelStorySession = request.probe
	var digest: String = request.semantic
	var file_key: String = request.file_key
	var did_migrate: bool = request.did_migrate
	data = request.data
	_prepare_content(source,info,"restore")
	_host_events.bind_session(bindings,hooks)
	_semantic_key = digest
	story.file_id = file_key
	story.code = probe.code
	var was_skipping := loading_skip
	loading_skip = true
	for op: String in ["bg", "music"]:
		var id: Variant = data.stage.get(op)
		if id is String and (id == "none" or (op == "music" and sound.has_music(id)) or (op == "bg" and _has_background(id))):
			_display(op, [id])
	for op: String in ["cg","filter"]:
		var id: Variant = data.stage.get(op)
		if id is String and (id == "none" or (op == "cg" and _has_background(id)) or (op == "filter" and _filters.has(id))):
			_display(op,[id])
	var shot: Variant = data.stage.get("camera")
	if shot is Array and shot.size() == 3 and NovelStoryCompiler._valid("camera",shot + [0.0]):
		_display("camera",shot + [0.0])
	var legacy_id: Variant = data.stage.get("actor","none")
	if data.stage.has("cast"):
		cast_stage.restore_state(data.stage.cast)
		stage.actor = legacy_id if legacy_id is String else "none"
	elif legacy_id is String and (legacy_id == "none" or catalog.has(legacy_id)):
		_display("actor", [legacy_id])
	story.restore(data.story)
	presentation.words.visible_characters = -1
	presentation.cancel_reveal()
	loading_skip = was_skipping
	_lifecycle("restored",{"migrated":did_migrate,"checkpoint":NovelStorySnapshot.checkpoint_name(probe.code,probe.pc)})
	_publish_frontend()
	return true

## Configure normalized slots, brightness and duration. Custom slot keys must be
## available before restoring a snapshot made with them.
func configure_cast(slots: Dictionary = {}, dim: float = 0.42, off: float = 0.06, seconds: float = 0.22) -> bool:
	if not is_finite(dim) or not is_finite(off) or not is_finite(seconds) or off < 0.0 or dim < off or dim > 1.0 or seconds < 0.0 or seconds > 3.0:
		return false
	if not cast_stage.configure_slots(slots):
		return false
	cast_stage.dim_level = dim
	cast_stage.off_level = off
	cast_stage.transition_seconds = seconds
	cast_stage.set_speaker(cast_stage.speaking, true, speed)
	return true

func show_actor(key: String, asset_id: String, slot: String = "center", speaker_id: String = "") -> bool:
	return key != NovelCastStage.LEGACY and cast_stage.show_actor(key, asset_id, slot, key if speaker_id.is_empty() else speaker_id, _instant_cast(), speed)

func move_actor(key: String, slot: String) -> bool:
	return cast_stage.change_actor(key,"slot",slot,_instant_cast(),speed)

func pose_actor(key: String, asset_id: String) -> bool:
	return cast_stage.change_actor(key,"asset",asset_id,_instant_cast(),speed)

## Replace the instance framing overrides; an empty dictionary restores the catalog defaults.
func frame_actor(key: String, framing: Dictionary) -> bool:
	return cast_stage.change_actor(key,"framing",framing,_instant_cast(),speed)

func remove_actor(key: String) -> bool:
	return key != NovelCastStage.LEGACY and cast_stage.remove_actor(key,_instant_cast(),speed)

func set_actor_visible(key: String, visible: bool) -> bool:
	return cast_stage.change_actor(key,"visible",visible,_instant_cast(),speed)

func set_actor_light(key: String, light: String) -> bool:
	return cast_stage.change_actor(key,"light",light,_instant_cast(),speed)

## Manual focus accepts zero or more instance keys; auto clears overrides.
func set_cast_focus(mode: String = "auto", keys: Array = []) -> bool:
	return cast_stage.set_focus(mode,keys,_instant_cast(),speed)

func _instant_cast() -> bool:
	return loading_skip or reduce_stage_motion

func register_portrait_adapter(id: String, scene: PackedScene, framing: Dictionary = {}, source_aspect: float = 0.67) -> bool:
	if id.is_empty() or id == "none" or not scene or not NovelPortraitFraming.valid(framing) or not is_finite(source_aspect) or source_aspect < 0.1 or source_aspect > 10.0:
		return false
	_portrait_adapters[id] = {"adapter":scene,"framing":framing.duplicate(true),"source_aspect":source_aspect,"complete_body":true}
	return true

func pose_live(id: String, pose_name: String) -> bool:
	return cast_stage.live_pose(id,pose_name,_instant_cast())

func animate_portrait(id: String, clip: String, loop: bool = false) -> bool:
	return cast_stage.animate(id,clip,loop,_instant_cast())

func _portrait_art(id: String) -> Dictionary:
	if _portrait_adapters.has(id):
		return _portrait_adapters[id]
	var entry: Dictionary = catalog.get(id, {})
	if entry.is_empty():
		return {}
	var texture := resolve_texture(id,entry)
	return {"texture":texture,"matte":matte_flags.get(id,bool(entry.get("matte",false))),"framing":entry.get("framing",{}),"source_bounds":entry.get("source_bounds",[]),"complete_body":bool(entry.get("complete_body",false))}

## Explicit, local registration; imported text sees nothing unless the
## game opts an exact event ID into external scripts.
func register_host_event(id: String, callback: Callable, expose_to_scripts: bool = false, run_on_skip: bool = false) -> bool:
	return _host_events.register(id,callback,expose_to_scripts,run_on_skip)

func unregister_host_event(id: String) -> void:
	_host_events.unregister(id)

func read_story_variable(id: String, fallback: Variant = null) -> Variant:
	return story.flags.get(id,fallback) if story else fallback

func set_story_variable(id: String, value: Variant, expected_epoch: int = -1) -> bool:
	if not story or story.mode in ["ended","failed","cancelled"] or (expected_epoch >= 0 and expected_epoch != _session_epoch):
		return false
	if not NovelStageExpression.identifier(id) or not NovelStoryCompiler._scalar(value) or not NovelStoryCompiler.safe_story_value(value):
		return false
	if not story.flags.has(id) or story.flags[id] != value:
		story.flags[id] = value
		story.refresh_choice()
	return true

func _lifecycle(name: String, details: Dictionary) -> void:
	_host_events.lifecycle(self,_session_epoch,story,name,details)

func _invoke_host_event(id: String, data: Dictionary) -> void:
	_host_events.invoke(self,_session_epoch,story,id,data)

func advance() -> void:
	_continue()

func current_choice_id() -> int:
	return _choice_serial if story and story.mode == "choice" else -1

## Omit the ID only for immediate, synchronous calls against the current
## options. Any delayed/UI call must carry the ID it was rendered with.
func select_choice(index: int, expected_choice_id: int = -1) -> bool:
	if not story or story.mode != "choice" or host_paused or index < 0 or index >= story.options.size():
		return false
	if expected_choice_id != -1 and expected_choice_id != _choice_serial:
		return false
	_choice_serial += 1
	story.choose(index)
	return true

func register_background_scene(id: String, scene: PackedScene, interactive: bool = false) -> bool:
	if id.is_empty() or id == "none" or not scene:
		return false
	_scenery[id] = {"scene":scene,"interactive":interactive}
	return true

func register_filter(id: String, material: ShaderMaterial) -> bool:
	if id.is_empty() or id == "none" or not material:
		return false
	_filters[id] = material
	return true

func _has_background(id: String) -> bool:
	return id == "none" or _scenery.has(id) or catalog.has(id)

func _display(op: String, args: Array) -> void:
	if op == "bg":
		if stage.cg != "none":
			if _has_background(args[0]):
				stage.bg = args[0]
		elif _show_background(args[0],_instant_cast()):
			stage.bg = args[0]
		return
	if op in ["cg","filter","camera","shake","flash"]:
		_stage_effect(op,args)
		return
	if op == "music" and not sound.has_music(args[0]):
		return # A missing audio resource must not interrupt a valid soundtrack.
	if stage.has(op):
		stage[op] = args[0]
	match op:
		"host_event":
			_invoke_host_event(args[0],args[1])
		"actor":
			if args[0] == "none":
				cast_stage.remove_actor(NovelCastStage.LEGACY,_instant_cast(),speed)
			else:
				cast_stage.show_actor(NovelCastStage.LEGACY,args[0],"_legacy","",_instant_cast(),speed)
		"show","pose","move","frame","exit","visible","light","focus","pose_live","animate":
			if not _cast_instruction(op,args):
				push_warning("Ignored stage command %s for %s" % [op,str(args[0])])
		"music":
			# Apply only final BGM when a skip hits a stop; transient tracks
			# on the traversed route must not play or briefly fade in.
			if not story.skipping:
				sound.music(args[0])
		"sfx":
			if not loading_skip:
				sound.cue(args[0])
		"voice":
			if not loading_skip:
				_next_voice = "" if args[0] == "none" else args[0]
		"say":
			if not loading_skip and not _next_voice.is_empty():
				sound.voice(_next_voice)
			else:
				sound.stop_voice()
			_next_voice = ""
			cast_stage.set_speaker(args[0],_instant_cast(),speed)
			_show_line(speaker_names.get(args[0], args[0]),args[1],args.size() > 2 and args[2])
			_pause_cursor = 0
			_pause_seconds = 0.0
			typing = 0.0
			timer = 0.0
			presentation.words.visible_characters = 0
			_refresh_skip()
			if style_index >= SCENE_MODE:
				presentation.proceed.hide()
		"choice","choice_refresh":
			_choice_serial += 1
			_next_voice = ""
			sound.stop_voice()
			_render_choice(args)
			_refresh_skip()
			if not loading_skip:
				if op == "choice":
					_lifecycle("choice",{"options":args,"choice_id":current_choice_id()})
				_publish_frontend()
		"wait":
			sound.stop_voice()
			presentation.clear_choices()
			presentation.proceed.hide()
			_refresh_skip()

func _cast_instruction(op: String, args: Array) -> bool:
	match op:
		"show": return show_actor(args[0],args[1],args[2],args[3])
		"pose": return pose_actor(args[0],args[1])
		"move": return move_actor(args[0],args[1])
		"frame": return frame_actor(args[0],args[1])
		"exit": return remove_actor(args[0])
		"visible": return set_actor_visible(args[0],args[1])
		"light": return set_actor_light(args[0],args[1])
		"focus": return set_cast_focus(args[0],args[1])
		"pose_live": return pose_live(args[0],args[1])
		"animate": return animate_portrait(args[0],args[1],args[2])
		_: return false

func _stage_effect(op: String, args: Array) -> void:
	match op:
		"cg":
			var id: String = args[0]
			if _show_background(stage.bg if id == "none" else id,_instant_cast()):
				stage.cg = id
				cast_stage.visible = id == "none"
		"filter":
			if args[0] == "none" or _filters.has(args[0]):
				stage.filter = args[0]
				director.set_filter(_filters.get(args[0]))
		"camera":
			stage.camera = args.slice(0,3)
			director.camera(args[0],args[1],args[2],args[3] / speed,_instant_cast())
		"shake":
			if not _instant_cast():
				director.shake(args[0],args[1] / speed)
		"flash":
			if not _instant_cast():
				director.flash(args[0],args[1] / speed,args[2])

func _show_background(id: String, instant: bool) -> bool:
	if id == "none":
		_background.clear()
		director.clear_scene()
		return true
	if _scenery.has(id):
		if not director.show_scene(id,_scenery[id].scene,_scenery[id].interactive):
			push_warning("Background scene needs a Control or Node2D root: " + id)
			return false
		_background.clear()
		return true
	var entry: Dictionary = catalog.get(id, {})
	var texture := resolve_texture(id,entry) if not entry.is_empty() else null
	if texture == null:
		push_warning("Unknown background: " + id)
		return false
	director.clear_scene()
	_background.present(texture,null,instant,0.42 / speed)
	return true

func _render_choice(args: Array) -> void:
	var was_blocked := not _visible_choice_issue.is_empty()
	_visible_choice_issue = story.choice_issue
	if not _visible_choice_issue.is_empty():
		presentation.show_line("", "当前没有可用选项，等待游戏更新。")
	elif was_blocked:
		var line: Dictionary = story.history.back() if not story.history.is_empty() else {}
		var speaker_id := str(line.get("speaker",""))
		_show_line(speaker_names.get(speaker_id,speaker_id),str(line.get("text","")),line.get("rich",false))
	presentation.words.visible_characters = -1
	presentation.show_options(args)

func _show_line(speaker: String, text: String, rich: bool) -> void:
	_tagged = NovelStageText.parse(text,reduce_stage_motion) if rich else {}
	if rich:
		presentation.show_tagged_line(speaker,_tagged)
	else:
		presentation.show_line(speaker,text)

func _process(delta: float) -> void:
	_publish_frontend()
	var overlay := confirm.visible or history_box.visible or chrome.overlay_open()
	sound.suspend_voice(overlay)
	if not story or overlay or host_paused:
		return
	story.tick(delta * speed)
	if story.mode != "line":
		return
	var action := _clock.step(presentation.words,_tagged.get("pauses",[]),delta*speed,auto_enabled and not sound.voice_active())
	if action == NovelPlaybackClock.REVEALED and style_index == SCENE_MODE:
		presentation.proceed.show()
	elif action == NovelPlaybackClock.AUTO_ADVANCE:
		story.advance()

func _unhandled_input(event: InputEvent) -> void:
	if is_instance_valid(custom_frontend):
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		if story and story.mode == "line" and not confirm.visible and not history_box.visible and not chrome.overlay_open() and not host_paused:
			_continue()
			get_viewport().set_input_as_handled()

func _unhandled_key_input(event: InputEvent) -> void:
	if is_instance_valid(custom_frontend):
		return
	if event.is_action_pressed("ui_cancel") and not confirm.visible and not history_box.visible and story and not host_paused:
		if style_index >= SCENE_MODE:
			exit_requested.emit("escape")
		elif chrome.speed_tray.visible:
			chrome.close_speed()
		else:
			_handle_action("more")
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo and (event.keycode == KEY_SPACE or event.keycode == KEY_ENTER):
		if not confirm.visible and not history_box.visible and not chrome.overlay_open() and not host_paused and story and story.mode == "line":
			_continue()
			get_viewport().set_input_as_handled()

func _continue() -> void:
	if not story or chrome.overlay_open() or host_paused:
		return
	if story.mode == "ended":
		exit_requested.emit("finished")
		return
	if story.mode != "line":
		return
	if presentation.words.visible_characters >= 0:
		presentation.words.visible_characters = -1
		if style_index == SCENE_MODE:
			presentation.proceed.show()
	else:
		sound.stop_voice()
		story.advance()

func _cycle_speed() -> void:
	_set_speed(1.5 if speed == 1.0 else (2.0 if speed == 1.5 else 1.0))

func _set_auto(value: bool) -> void:
	auto_enabled = value
	timer = 0.0
	_refresh_transport()

func _set_speed(value: float) -> void:
	speed = value
	_refresh_transport()

func _refresh_transport() -> void:
	chrome.refresh_transport(speed, auto_enabled, STYLES[style_index])

func _valid_skip_policy(info: Dictionary) -> bool:
	return info.get("skip_policy",default_skip_policy) in SKIP_POLICIES

func current_skip_policy() -> String:
	return str(content_info.get("skip_policy",default_skip_policy))

func _skip_denial() -> String:
	if current_skip_policy() == SKIP_DISABLED:
		return "disabled"
	if not story or story.mode not in ["line","wait","choice"]:
		return "inactive"
	if host_paused:
		return "paused"
	if story.skipping:
		return "busy"
	if story.mode == "choice":
		if not story.choice_issue.is_empty():
			return "choice_blocked"
		if current_skip_policy() != SKIP_FINISH:
			return "choice"
		if story.choice_default.is_empty():
			return "missing_default"
		if story.default_choice_index() < 0:
			return "unavailable_default"
	return ""

func _skip_message(reason: String) -> String:
	match reason:
		"disabled": return "本段不允许跳过"
		"choice": return "请先选择回应"
		"choice_blocked": return "当前没有可用选项"
		"missing_default": return "此处没有默认选项，请手动选择"
		"unavailable_default": return "默认选项当前不可用，请手动选择"
		_: return "当前不能跳过"

func _refresh_skip() -> void:
	var denied := _skip_denial()
	var caption := "跳过本段（采用默认选项）" if current_skip_policy() == SKIP_FINISH else "跳到下个选项"
	chrome.set_story_skip(denied.is_empty(),_skip_message(denied),caption,denied == "choice")

func _ask_skip() -> void:
	if not _skip_denial().is_empty():
		return
	var finish_with_defaults := current_skip_policy() == SKIP_FINISH
	_confirm_epoch = _session_epoch
	_dialogs.show_skip(finish_with_defaults,str(content_info.get("synopsis","")).strip_edges())

func _confirm_skip() -> void:
	var epoch := _confirm_epoch
	_confirm_epoch = -1
	if epoch != _session_epoch:
		return
	var result := skip()
	if result in ["missing_default","unavailable_default"]:
		_show_skip_notice.call_deferred(epoch,_skip_message(result))

func _show_skip_notice(epoch: int, note: String) -> void:
	if epoch == _session_epoch:
		_notice(note)

## Programmatic skip obeys the same content policy as the built-in controls.
## Returns finished, choice, missing_default, unavailable_default, disabled,
## paused, busy, inactive or failed. A host owns its custom confirmations.
func skip() -> String:
	var denied := _skip_denial()
	if not denied.is_empty():
		_report_default_block(denied)
		return denied
	var original := story
	var previous := loading_skip
	loading_skip = true
	_next_voice = ""
	sound.stop_transients()
	director.stop_transients()
	var result := original.skip_to_boundary(current_skip_policy() == SKIP_FINISH)
	# A host can synchronously mount a new story in response to finished.
	if story == original:
		if story.mode == "choice":
			if not story.history.is_empty():
				var line: Dictionary = story.history.back()
				_display("say",[line.speaker,line.text,line.get("rich",false)])
			_display("choice",story.options)
			sound.music(stage.music)
		_background.snap()
		director.snap()
		cast_stage.snap()
		presentation.words.visible_characters = -1
		presentation.cancel_reveal()
		loading_skip = previous
		_refresh_skip()
		_report_default_block(result)
		if story == original and story.mode == "choice":
			_lifecycle("choice",{"options":story.options,"choice_id":current_choice_id()})
		_publish_frontend()
	return result

func _report_default_block(reason: String) -> void:
	if reason in ["missing_default","unavailable_default","choice_blocked"] and story and story.mode == "choice":
		skip_blocked.emit(reason, int(story.code.steps[story.pc].line))

func _show_history() -> void:
	if story:
		_dialogs.show_history(story.history,speaker_names)

func _finish(result: Dictionary) -> void:
	last_result = result
	_next_voice = ""
	sound.stop_voice()
	sound.music("none")
	if result.get("skipped",false) and not story.history.is_empty():
		var line: Dictionary = story.history.back()
		_display("say",[line.speaker,line.text,line.get("rich",false)])
		presentation.words.visible_characters = -1
	presentation.proceed.hide()
	chrome.set_story_skip(false, "本段已结束")
	_lifecycle("finished",{"result":result})
	_publish_frontend()
	finished.emit(result.duplicate(true))

func _failure(message: String) -> void:
	_next_voice = ""
	sound.stop_transients()
	sound.music("none")
	presentation.show_line("剧本错误", message)
	presentation.words.visible_characters = -1
	presentation.proceed.hide()
	_refresh_skip()
	playback_error.emit(message)



func _notice(message: String) -> void:
	_dialogs.show_notice(message)


## Hosts can pass a Texture2D directly. Applications may override this to
## supply their own streaming/resource policy, outside player behavior.
func resolve_texture(_id: String, entry: Dictionary) -> Texture2D:
	var texture: Variant = entry.get("texture")
	if texture is Texture2D:
		return texture
	var path := str(entry.get("path",""))
	if path.begins_with("res://") and ResourceLoader.exists(path, "Texture2D"):
		return load(path) as Texture2D
	return null