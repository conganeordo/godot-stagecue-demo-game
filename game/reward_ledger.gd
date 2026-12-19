extends RefCounted
## Host-only save: the receipt *is* the reward. Never store a separate counter.

const REWARDS := {"lantern": "渡口徽章", "chart": "潮汛徽章"}
var path: String
var route := ""
var healthy := true

func _init(file_path: String) -> void:
	path = file_path
	if not FileAccess.file_exists(path):
		return
	var data := ConfigFile.new()
	if data.load(path) != OK or data.get_value("harbor", "schema", 0) != 1:
		healthy = false
		return
	route = str(data.get_value("harbor", "keeper_reward", ""))
	healthy = REWARDS.has(route)
	if not healthy:
		route = ""

func label() -> String:
	return str(REWARDS.get(route, "尚未领取"))

func grant(ending: String) -> String:
	if not REWARDS.has(ending):
		return "宿主不认识这个结局，没有发奖励。"
	if not healthy:
		return "试玩存档读不到，未覆盖原文件，也未发奖励。"
	if not route.is_empty():
		return "已经领过「%s」，重播不会重复发放。" % label()
	if FileAccess.file_exists(path):
		return "另一轮试玩已经保存，请重开游戏查看奖励。"
	var data := ConfigFile.new()
	data.set_value("harbor", "schema", 1)
	data.set_value("harbor", "keeper_reward", ending)
	var temporary := path + "." + str(Time.get_ticks_usec()) + ".new"
	if data.save(temporary) != OK:
		return "奖励没能写入试玩存档。可以再试。"
	var physical_final := ProjectSettings.globalize_path(path)
	if FileAccess.file_exists(path) or DirAccess.rename_absolute(ProjectSettings.globalize_path(temporary), physical_final) != OK:
		return "没有替换任何现有存档，本次未发奖励。"
	route = ending
	return "已领取「%s」。" % label()
