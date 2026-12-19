class_name NovelPortraitAdapter
extends Control
## Mount this root in a registered PackedScene. The player manages placement,
## visibility and brightness; a trusted host wraps its own animation backend.

func set_portrait_pose(_pose: String, _instant: bool) -> void:
	pass

func play_portrait_clip(_clip: String, _loop: bool, _instant: bool) -> void:
	pass

func stop_portrait_clip() -> void:
	pass

func portrait_focus_changed(_level: float) -> void:
	pass

func set_portrait_reduce_motion(_reduced: bool) -> void:
	pass

func release_portrait() -> void:
	stop_portrait_clip()
