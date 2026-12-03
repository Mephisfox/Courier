class_name BD_Boundary
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][Boundary][Rev: 1] Carry the completed progression transition into its fact and clocks
## @GenChain: [Progression boundary] -> (capture declared fields) -> [Clock, response and request delivery]
## @GenUnit: Return: One boundary observation
## @Invariant: Authority: Data at the progression handoff | LegalPath: Pair each named constructor with its declaration | Never: Advance progression


var contract: Dictionary
var fields: Dictionary


func _init(declaration: Dictionary, observed: Dictionary) -> void:
	contract = declaration
	fields = observed.duplicate(true)
	fields.make_read_only()


static func round_started(round_index: int, side: String, opening: bool) -> BD_Boundary:
	return BD_Boundary.new(Flow_BoundaryFacts.CONTRACTS.round_started, {"round": round_index, "side": side, "opening": opening})


static func round_ended(round_index: int, side: String) -> BD_Boundary:
	return BD_Boundary.new(Flow_BoundaryFacts.CONTRACTS.round_ended, {"round": round_index, "side": side})


static func cycle_started(round_index: int, cycle: int, opening: bool) -> BD_Boundary:
	return BD_Boundary.new(Flow_BoundaryFacts.CONTRACTS.cycle_started, {"round": round_index, "cycle": cycle, "opening": opening})


static func cycle_ended(round_index: int, cycle: int) -> BD_Boundary:
	return BD_Boundary.new(Flow_BoundaryFacts.CONTRACTS.cycle_ended, {"round": round_index, "cycle": cycle})


static func turn_started(round_index: int, side: String, turn_id: String, actor: String, kind: String) -> BD_Boundary:
	return BD_Boundary.new(Flow_BoundaryFacts.CONTRACTS.turn_started, {"round": round_index, "side": side,
		"turn_id": turn_id, "actor": actor, "turn_kind": kind})


static func turn_ended(round_index: int, side: String, turn_id: String, actor: String, kind: String, reason: String) -> BD_Boundary:
	return BD_Boundary.new(Flow_BoundaryFacts.CONTRACTS.turn_ended, {"round": round_index, "side": side,
		"turn_id": turn_id, "actor": actor, "turn_kind": kind, "reason": reason})


static func unit_entered(reserve: String, fallen: String, slot: int, replacement_id: String, resumed_turn: String) -> BD_Boundary:
	return BD_Boundary.new(Flow_BoundaryFacts.CONTRACTS.unit_entered, {"source": reserve, "entered_unit": reserve,
		"displaced_unit": fallen, "slot": slot, "replacement_id": replacement_id, "resume_turn_id": resumed_turn})
