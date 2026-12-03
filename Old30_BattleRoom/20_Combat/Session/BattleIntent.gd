class_name BattleIntent
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][Intent][Rev: 4] Carry a choice stamped with the opportunity it answers
## @GenChain: [Opportunity and decision source] -> (capture skill, ultimate, finish or replacement selection) -> [Submission to BattleSession]
## @GenUnit: Return: Typed choice with a trace projection
## @Invariant: Authority: Requested choice and its window identity | LegalPath: Revalidate on submission | Never: Authorize an actor or carry mutable RNG

var kind: String
var side: String
var table_id: String
var step: int
var round_id: String
var turn_id: String
var playback_id: String
var actor: String
var skill: String
var selected_target: String
var fallen_unit: String
var decision_source: String
var command_id: String


static func action(opportunity: BattleWindow, actor_id: String, skill_id: String,
		target_id: String, source: String = "player") -> BattleIntent:
	var intent := BattleIntent.new(opportunity)
	intent.kind = "action"
	intent.actor = actor_id
	intent.turn_id = opportunity.turn_ids.get(actor_id, "")
	intent.skill = skill_id
	intent.selected_target = target_id
	intent.decision_source = source
	return intent


static func ultimate(opportunity: BattleWindow, actor_id: String, skill_id: String,
		target_id: String, source: String = "player") -> BattleIntent:
	var intent := BattleIntent.new(opportunity)
	intent.kind = "ultimate"
	intent.actor = actor_id
	intent.skill = skill_id
	intent.selected_target = target_id
	intent.decision_source = source
	return intent


static func end_turn(opportunity: BattleWindow, actor_id: String,
		source: String = "player") -> BattleIntent:
	var intent := BattleIntent.new(opportunity)
	intent.kind = "end_turn"
	intent.actor = actor_id
	intent.turn_id = opportunity.turn_ids.get(actor_id, "")
	intent.decision_source = source
	return intent


static func replacement(opportunity: BattleWindow, fallen: String) -> BattleIntent:
	var intent := BattleIntent.new(opportunity)
	intent.kind = "replacement"
	intent.fallen_unit = fallen
	intent.decision_source = "player"
	return intent


static func accept_defeat(opportunity: BattleWindow) -> BattleIntent:
	var intent := BattleIntent.new(opportunity)
	intent.kind = "accept_defeat"
	intent.decision_source = "player"
	return intent


func is_insertion() -> bool:
	return kind in ["ultimate", "replacement"]


func _init(opportunity: BattleWindow) -> void:
	table_id = opportunity.table_id
	step = opportunity.step
	round_id = opportunity.round_id
	turn_id = opportunity.turn_id
	playback_id = opportunity.playback_id
	side = opportunity.side


func to_dictionary() -> Dictionary:
	var data := {"table_id": table_id, "step": step, "round_id": round_id, "turn_id": turn_id,
		"playback_id": playback_id, "side": side,
		"decision_source": decision_source, "command_id": command_id}
	match kind:
		"action", "ultimate":
			var type := kind if kind == "ultimate" else ("enemy" if side == "enemy" else "shot")
			data.merge({"type": type, "actor": actor, "skill": skill, "selected_target": selected_target})
		"end_turn":
			data.merge({"type": kind, "actor": actor})
		"replacement":
			data.merge({"type": "replace", "fallen_unit": fallen_unit})
		"accept_defeat":
			data["type"] = kind
	return data
