extends RefCounted
## @GenDomain: [50_Profile][Profile][Storage][Rev: 2] SaveStore reads and writes alternating save slots
## @GenChain: [Save slots and profile validator] -> (verify envelope and select revision) -> [Readable document and recovery status]
## @GenUnit: Return: Latest readable profile document or explicit recovery status | SafeOverflow: Preserve the other valid slot
## @Invariant: Authority: On-disk save slot encoding and validation | LegalPath: Stage in the inactive slot and validate before rename | Never: Overwrite the latest valid slot while staging a commit
## Alternating slots keep the latest complete save available during a write.

const FORMAT := 2
const LEGACY_FORMAT := 1
const MAX_FILE_BYTES := 1024 * 1024


static func read_latest(directory: String, profile_valid: Callable = Callable()) -> Dictionary:
	var latest := {}
	var invalid := false
	for name in ["save-a.dat", "save-b.dat"]:
		var path := directory.path_join(name)
		if not FileAccess.file_exists(path):
			continue
		var slot := _read_slot(path)
		if slot.is_empty() or (profile_valid.is_valid() and not profile_valid.call(slot["document"]["profile"])):
			invalid = true
		elif int(slot["revision"]) > int(latest.get("revision", 0)):
			latest = slot
	if latest.is_empty():
		return {"status": "unreadable" if invalid else "new"}
	latest["status"] = "recovered" if invalid else "loaded"
	return latest


static func write(directory: String, revision: int, document: Dictionary) -> int:
	var folder := ProjectSettings.globalize_path(directory)
	var error := DirAccess.make_dir_recursive_absolute(folder)
	if error != OK:
		return error
	var slot := "save-a.dat" if revision % 2 == 1 else "save-b.dat"
	var destination := folder.path_join(slot)
	var temporary := destination + ".tmp"
	var payload := var_to_bytes({"revision": revision, "document": document})
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_var({
		"format": FORMAT,
		"revision": revision,
		"payload": payload,
		"digest": _digest(payload),
	})
	file.flush()
	error = file.get_error()
	file.close()
	if error != OK:
		return error
	if int(_read_slot(temporary).get("revision", 0)) != revision:
		return ERR_FILE_CORRUPT
	return DirAccess.rename_absolute(temporary, destination)


static func _read_slot(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() < 8 or file.get_length() > MAX_FILE_BYTES:
		return {}
	var value: Variant = file.get_var(false)
	if not value is Dictionary or value.get("format") not in [FORMAT, LEGACY_FORMAT]:
		return {}
	var payload: Variant = value.get("payload")
	var revision: Variant = value.get("revision")
	if not payload is PackedByteArray or not revision is int or revision < 1:
		return {}
	if _digest(payload) != value.get("digest"):
		return {}
	var decoded: Variant = bytes_to_var(payload)
	if not decoded is Dictionary or decoded.get("revision") != revision:
		return {}
	var document: Variant = decoded.get("document")
	if not document is Dictionary or not document.get("profile") is Dictionary:
		return {}
	return {"revision": revision, "document": document}


static func _digest(payload: PackedByteArray) -> PackedByteArray:
	var context := HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	context.update(payload)
	return context.finish()
