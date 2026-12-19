class_name NovelStoryScenePresenter
extends NovelPresenter

func set_style(_requested_style: String) -> void:
	super.set_style("纯播放" if _requested_style == "纯播放" else "二游剧情")

func show_line(name_text: String, value: String) -> void:
	proceed.icon = NovelActionIcons.symbol("next")
	proceed.tooltip_text = "继续"
	proceed.accessibility_name = "继续"
	super.show_line(name_text, value)

func show_ending(route: String) -> void:
	show_line(route, "本段完")
	words.visible_characters = -1
	proceed.icon = NovelActionIcons.symbol("home")
	proceed.tooltip_text = "回标题"
	proceed.accessibility_name = "回标题"
	proceed.show()
