extends RefCounted
## @GenDomain: [40_Battle][Combat][Session][Rev: 2] BattleSession owns the committed table and its command window
## @GenChain: [Stamped intent] -> (validate, resolve and commit) -> [Published table and chronological facts]
## @GenUnit: Return: Committed shot and replay facts | SafeOverflow: Preserve the previous table and reject stale or failed work
## @Invariant: Authority: Published table and command eligibility | LegalPath: Publish only after the writer accepts the checkpoint | Never: Accept a caller-provided candidate table

const Resolver := preload("res://40_Battle/30_Resolution/BattleResolver.gd")
const SkillDef := preload("res://100_Content/skill_def.gd")

var _table: Dictionary
var _write_checkpoint: Callable
var _submitting := false


func _init(initial_table: Dictionary, write_checkpoint: Callable = Callable()) -> void:
	_table = initial_table.duplicate(true)
	_write_checkpoint = write_checkpoint


func checkpoint() -> Dictionary:
	return _table.duplicate(true)


func table_id() -> String:
	return _table["table_id"]


func step() -> int:
	return _table["step"]


func eligible_actors() -> Array:
	return Resolver.eligible_actors(_table)


func skill_for(actor: String, slot: String) -> SkillDef:
	return Resolver.skill_for(_table, actor, slot)


func targets_for(actor: String, skill_id: String) -> Array:
	return Resolver.targets_for(_table, actor, skill_id)


func replacement_choices() -> Array:
	return Resolver.replacement_choices(_table)


func shot_intent(actor: String, skill_id: String, target: String) -> Dictionary:
	return _stamp({"type": "shot", "actor": actor, "skill": skill_id, "target": target})


func replacement_intent(target: String = "") -> Dictionary:
	return _stamp({"type": "skip_replacement"} if target.is_empty() else {"type": "replace", "target": target})


func next_enemy_intent() -> Dictionary:
	var intent := Resolver.enemy_intent(_table)
	return intent if intent.is_empty() else _stamp(intent)


func prepare(intent: Dictionary) -> Dictionary:
	if intent.get("table_id") != table_id() or intent.get("step") != step():
		return {"error": "该行动已过期"}
	return Resolver.resolve(_table, intent)


func submit(intent: Dictionary) -> Dictionary:
	if _submitting:
		return {"error": "正在提交这一杆，请稍候"}
	if not _write_checkpoint.is_valid():
		return {"error": "战斗检查点不可写"}
	var result := prepare(intent)
	if result.has("error"):
		return result
	_submitting = true
	var previous := _table
	var next: Dictionary = result["state"]
	var error: String = await _write_checkpoint.call(table_id(), step(), next)
	_submitting = false
	if not error.is_empty():
		return {"error": error, "retry": true}
	_table = next
	return {"previous": previous.duplicate(true), "state": checkpoint(), "facts": result["facts"]}


func _stamp(intent: Dictionary) -> Dictionary:
	intent["table_id"] = table_id()
	intent["step"] = step()
	return intent
