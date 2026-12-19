class_name NovelStoryFrontend
extends Control
## Optional host-created front end. Implement render_story; emit semantic
## requests instead of reaching into a particular built-in layout's nodes.
signal advance_requested
@warning_ignore("unused_signal")
signal option_requested(index: int) # Deprecated, deliberately not connected.
signal option_requested_for(choice_id: int,index: int)
signal skip_requested
signal leave_requested
signal auto_requested(enabled: bool)

func render_story(_frame: Dictionary) -> void:
	pass
