class_name BattleTurnState
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][State][Rev: 8] Own scheduled and inserted personal turn identities
## @GenChain: [Faction round schedule or ultimate insertion] -> (enter, record used skills and close) -> [Personal turn eligibility and stable identity]
## @GenUnit: Return: Turn records, skill use and active identity
## @Invariant: Authority: Personal turn identity and skill use | LegalPath: Select eligibility from the existing actor turn | Never: Expose a paused personal identity during system insertion

const PENDING := "pending"
const OPEN := "open"
const FINISH := "finish"
const CLOSED := "closed"
const REGULAR := "regular"
const INSERTED := "inserted"


static func initialize(table: Dictionary) -> void:
	table.merge({"turns": {}, "active_actor": "", "insert_turns": [], "turn_serial": 0})


static func schedule(table: Dictionary, actors: Array) -> void:
	table["turns"] = {}
	table["active_actor"] = ""
	for actor: String in actors:
		schedule_regular(table, actor)


static func schedule_regular(table: Dictionary, actor: String) -> Dictionary:
	var turn := _new_turn(table, actor, REGULAR)
	table["turns"][actor] = turn
	return turn


static func _new_turn(table: Dictionary, actor: String, kind: String) -> Dictionary:
	table["turn_serial"] += 1
	return {"id": "%s/turn/%d" % [table["table_id"], table["turn_serial"]],
		"actor": actor, "kind": kind, "status": PENDING, "used_skills": {}}


static func active(table: Dictionary) -> Dictionary:
	if table.has("replacement_execution"):
		return {}
	var inserted: Array = table["insert_turns"]
	return for_actor(table, table["active_actor"]) if inserted.is_empty() else inserted.back()


static func for_actor(table: Dictionary, actor: String) -> Dictionary:
	return table["turns"].get(actor, {})


static func activate_actor(table: Dictionary, actor: String) -> void:
	table["active_actor"] = actor


static func turn_id(table: Dictionary) -> String:
	return active(table).get("id", "")


static func start_inserted(table: Dictionary, actor: String) -> void:
	table["insert_turns"].append(_new_turn(table, actor, INSERTED))


static func can_choose(table: Dictionary, actor: String, skill: BattleSkill) -> bool:
	var turn := for_actor(table, actor)
	return turn.get("status") == OPEN and skill != null and BattleUnitState.alive(table, actor) \
		and (not skill.immediate or not turn["used_skills"].has(skill.id))


static func can_end(table: Dictionary, actor: String, catalog: BattleCatalog) -> bool:
	var turn := for_actor(table, actor)
	if turn.get("status") != OPEN or not BattleUnitState.alive(table, actor):
		return false
	var defense := catalog.unit(table["units"][actor]["definition"]).equipped_skill("defend")
	return defense != null and turn["used_skills"].has(defense.id)
