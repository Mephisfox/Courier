extends Control
## @GenDomain: [00_App][Navigation][Composition][Rev: 3] GameRoot coordinates prepared pages and committed saves
## @GenChain: [Page request or authorized checkpoint] -> (prepare, persist and publish) -> [Active page and saved revision]
## @GenUnit: Return: Active page or saved revision | SafeOverflow: Retain the previous page and document when preparation or writing fails
## @Invariant: Authority: Active scene and saved document | LegalPath: Persist through SaveStore and publish a prepared page | Never: Let an expired page or transition write the active table

signal page_changed(page_name: String)

const Roster := preload("res://100_Content/roster.gd")
const Catalog := preload("res://100_Content/content_catalog.gd")
const SaveStore := preload("res://50_Profile/save_store.gd")
const BattleState := preload("res://40_Battle/20_State/BattleState.gd")
const PAGES := {
	"lobby": "res://10_Lobby/Lobby.tscn",
	"gacha": "res://20_Gacha/Gacha.tscn",
	"party": "res://30_Party/Party.tscn",
	"battle": "res://40_Battle/10_Scene/Battle.tscn",
}

var save_directory := "user://prototype"
var page_name := ""
var current_page: Control
var last_error := ""
var saving := false

var _document: Dictionary
var _revision := 0
var _transition_id := 0
var _transitioning := false
var _save_worker: Thread
var _pending_page: Control
var _unreadable_save := false

@onready var _host: Control = $SceneHost
@onready var _loading: Panel = $OverlayLayer/LoadingOverlay
@onready var _loading_text: Label = $OverlayLayer/LoadingOverlay/Progress
@onready var _notice: Label = $OverlayLayer/Notice


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--save-dir="):
			save_directory = arg.trim_prefix("--save-dir=")
	var content_error := Catalog.validation_error()
	if not content_error.is_empty():
		_show_error("内容配置无效 · " + content_error)
		return
	var loaded := SaveStore.read_latest(save_directory, Roster.valid_profile)
	_revision = int(loaded.get("revision", 0))
	_document = loaded["document"] if loaded.has("document") else Roster.default_document()
	var recovery := PackedStringArray()
	_unreadable_save = loaded["status"] == "unreadable"
	if _unreadable_save:
		recovery.append("已有存档无法读取，当前可浏览，保存已停用。")
	elif loaded["status"] == "recovered":
		recovery.append("已从可用存档槽恢复。")
	var battle: Variant = _document.get("battle")
	var restored := BattleState.restore(battle) if battle is Dictionary and not battle.is_empty() else {}
	if not battle is Dictionary or (not battle.is_empty() and restored.is_empty()):
		recovery.append("旧战斗检查点无法继续，已保留玩家档案。请重新开战。")
	_document["battle"] = restored
	call_deferred("_open_lobby", " ".join(recovery))


func _open_lobby(notice: String) -> void:
	if await go("lobby") and not notice.is_empty():
		_show_error(notice)


func _exit_tree() -> void:
	_transition_id += 1
	if _save_worker != null and _save_worker.is_started():
		_save_worker.wait_to_finish()
		_save_worker = null
	if is_instance_valid(_pending_page):
		_pending_page.free()
		_pending_page = null


func profile() -> Dictionary:
	return _document["profile"].duplicate(true)


func saved_table() -> Dictionary:
	return _document["battle"].duplicate(true)


func has_battle() -> bool:
	return not _document["battle"].is_empty()


func claim_currency() -> String:
	var next := _document.duplicate(true)
	next["profile"]["currency"] += Catalog.draw_pool().free_currency
	return await _persist(next)


func draw_character() -> Dictionary:
	if int(_document["profile"]["currency"]) < Catalog.draw_pool().cost:
		return {"error": "抽卡币不足"}
	var next := _document.duplicate(true)
	var id := Roster.draw(next["profile"])
	var is_new: bool = not _document["profile"]["owned"].has(id)
	var error := await _persist(next)
	return {"id": id, "new": is_new} if error.is_empty() else {"error": error}


func save_party(draft: Array) -> String:
	if not Roster.valid_party(draft, _document["profile"]["owned"]):
		return "编队需要五名不同的已拥有角色"
	var next := _document.duplicate(true)
	next["profile"]["party"] = draft.duplicate()
	return await _persist(next)


func _commit_shot(table_id: String, step: int, next_table: Dictionary, owner_id: int) -> String:
	if _transitioning or not is_instance_valid(current_page) or current_page.get_instance_id() != owner_id:
		return "该战斗页面已失效"
	var saved: Dictionary = _document["battle"]
	if saved.get("table_id") != table_id or saved.get("step") != step:
		return "这条行动已过期"
	if next_table.get("table_id") != table_id or next_table.get("step") != step + 1 or not BattleState.is_valid(next_table):
		return "无法提交该行动"
	var next := _document.duplicate(true)
	next["battle"] = next_table.duplicate(true)
	return await _persist(next)


func go(destination: String, formation: Array = [], encounter: String = "") -> bool:
	if _transitioning or saving or not PAGES.has(destination):
		return false
	_transitioning = true
	_transition_id += 1
	var request := _transition_id
	var path := _scene_path(destination)
	_loading_text.text = "正在加载…"
	_loading.show()
	_host.process_mode = Node.PROCESS_MODE_DISABLED
	_show_error("")
	var load_error := ResourceLoader.load_threaded_request(path)
	if load_error != OK:
		return _finish_transition(request, "无法加载场景，请重试")
	var packed := await _wait_for_scene(path, request)
	if not _is_current(request):
		return false
	if packed == null:
		return _finish_transition(request, "无法加载场景，请重试")
	var next := _document
	var starts_battle := destination == "battle" and (not has_battle() or not encounter.is_empty() or not formation.is_empty())
	if starts_battle:
		var mode := encounter if not encounter.is_empty() else "regular"
		var party: Array = formation if not formation.is_empty() else _document["profile"]["party"]
		if not Roster.valid_party(party, _document["profile"]["owned"]):
			return _finish_transition(request, "编队需要五名不同的已拥有角色")
		var encounter_error := BattleState.encounter_error(party, mode)
		if not encounter_error.is_empty():
			return _finish_transition(request, encounter_error)
		next = _document.duplicate(true)
		next["profile"]["party"] = party.duplicate()
		next["battle"] = BattleState.new_game(party, mode, "table-%d" % (_revision + 1))
	var instance := packed.instantiate()
	if not instance is Control:
		if instance != null:
			instance.free()
		return _finish_transition(request, "场景初始化失败，请重试")
	var page: Control = instance
	_pending_page = page
	if destination == "battle":
		if not page.has_method("prepare_battle") or page.prepare_battle(self, next["battle"], _commit_shot.bind(page.get_instance_id())) != true:
			return _finish_transition(request, "战斗场景初始化失败，请重试")
	elif page.has_method("setup"):
		page.setup(self)
	else:
		return _finish_transition(request, "场景初始化失败，请重试")
	if starts_battle:
		var error := await _persist(next, request)
		if not _is_current(request):
			return false
		if not error.is_empty():
			return _finish_transition(request, error)
	_pending_page = null
	if current_page != null:
		_host.remove_child(current_page)
		current_page.queue_free()
	current_page = page
	page_name = destination
	_host.add_child(page)
	_finish_transition(request, "")
	page_changed.emit(page_name)
	return true


func _wait_for_scene(path: String, request: int) -> PackedScene:
	await get_tree().process_frame
	var progress := []
	var status := ResourceLoader.load_threaded_get_status(path, progress)
	while status == ResourceLoader.THREAD_LOAD_IN_PROGRESS and _is_current(request):
		if not progress.is_empty():
			_loading_text.text = "正在加载… %d%%" % roundi(float(progress[0]) * 100.0)
		await get_tree().process_frame
		status = ResourceLoader.load_threaded_get_status(path, progress)
	if status == ResourceLoader.THREAD_LOAD_FAILED:
		ResourceLoader.load_threaded_get(path)
		return null
	if not _is_current(request) or status != ResourceLoader.THREAD_LOAD_LOADED:
		return null
	return ResourceLoader.load_threaded_get(path) as PackedScene


func _scene_path(destination: String) -> String:
	return PAGES[destination]


func _persist(next: Dictionary, request: int = -1) -> String:
	if _unreadable_save:
		return "已有存档无法读取，保存已停用"
	if saving or (_transitioning and request != _transition_id):
		return "正在保存，请稍候"
	saving = true
	var revision := _revision + 1
	var worker := Thread.new()
	_save_worker = worker
	var error := worker.start(SaveStore.write.bind(save_directory, revision, next))
	if error == OK:
		while worker.is_alive():
			await get_tree().process_frame
			if _save_worker != worker or not is_inside_tree():
				return "存档会话已关闭"
		error = worker.wait_to_finish() as Error
	_save_worker = null
	saving = false
	if error != OK:
		return "保存失败（%s），可重试" % error_string(error)
	_document = next
	_revision = revision
	return ""


func _is_current(request: int) -> bool:
	return is_inside_tree() and request == _transition_id


func _finish_transition(request: int, error: String) -> bool:
	if not _is_current(request):
		return false
	if is_instance_valid(_pending_page):
		_pending_page.free()
		_pending_page = null
	_transitioning = false
	_loading.hide()
	_host.process_mode = Node.PROCESS_MODE_INHERIT
	_show_error(error)
	return error.is_empty()


func _show_error(error: String) -> void:
	last_error = error
	_notice.text = error
	_notice.visible = not error.is_empty()
