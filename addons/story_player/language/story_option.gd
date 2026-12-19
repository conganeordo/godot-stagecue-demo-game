class_name NovelStoryOption
extends RefCounted
var text := ""
var destination := ""
var condition: NovelBranchExpression
var automatic := false

static func to(caption: String, label: String) -> NovelStoryOption:
	var item := NovelStoryOption.new()
	item.text = caption
	item.destination = label
	return item

func when(guard: NovelBranchExpression) -> NovelStoryOption:
	condition = guard
	return self

func as_default() -> NovelStoryOption:
	automatic = true
	return self

func as_row() -> Array:
	return ["option",text,destination,condition.source() if condition else "",automatic]
