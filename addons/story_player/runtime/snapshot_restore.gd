class_name NovelSnapshotRestore
extends RefCounted
## Validates, migrates and normalizes a restoration request without
## replacing the active story. The player applies the approved transaction.

static func prepare(source: String, info: Dictionary, data: Dictionary, read_archive: Dictionary,
		migrate: Callable, still_current: Callable, valid_cast: Callable) -> Dictionary:
	var schema: Variant = data.get("version")
	if (schema != 1 and schema != 2) or not data.get("stage") is Dictionary or not data.get("story") is Dictionary:
		return {}
	var probe := NovelStorySession.new()
	probe.code = NovelStageScript.compile(source)
	if not probe.code.errors.is_empty():
		return {}
	var digest := NovelStorySnapshot.fingerprint(probe.code)
	var file_key := NovelStorySnapshot.file_key(info,digest)
	var input := data.duplicate(true)
	var did_migrate := false
	if not NovelStorySnapshot.expected(input,source,digest,info):
		if not migrate.is_valid():
			return {}
		var result: Variant = migrate.call(input.duplicate(true),{"story_id":str(info.get("id","")),
			"revision":str(info.get("revision","1")),"semantic":digest,"labels":probe.code.labels.keys()})
		if not still_current.call():
			return {}
		input = NovelStorySnapshot.migrated(result,probe.code)
		if input.is_empty():
			return {}
		did_migrate = true
	elif input.version == 1 and input.story.get("read") is Dictionary:
		NovelStorySnapshot.upgrade_read_marks(input.story.read,str(info.get("id",source.sha256_text())),file_key,probe.code)
	data = input
	probe.file_id = file_key
	probe.read_lines = read_archive.duplicate(true)
	if not probe.restore(data.story):
		return {}
	if data.stage.has("cast") and not valid_cast.call(data.stage.cast):
		return {}
	return {"probe":probe, "semantic":digest, "file_key":file_key, "data":data, "did_migrate":did_migrate}
