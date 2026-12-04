class_name Flow_EffectTargets
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][Targeting][Rev: 3] Check current target availability and sample one segment a visit at a time
## @GenChain: [Bound primary, segment and live formation] -> (take a segment snapshot or sample after the previous visit) -> [One visit or exhaustion]
## @GenUnit: Return: Recipient, availability, sampling evidence and role at this instant
## @Invariant: Authority: Target distribution and live eligibility | LegalPath: Read bounce and splash after the previous visit | Never: Precompute the remaining segments

class Visit:
	var recipient: String
	var index: int
	var flank: bool
	var available: bool
	var sample: Dictionary

var _effect: ES_BoundEffect
var _segment_members: Array = []
var _index := 0
var _finished := false


static func segment_count(effect: ES_BoundEffect) -> int:
	return effect.spec.segments


static func has_unit_target(table: Dictionary, effect: ES_BoundEffect) -> bool:
	if effect.spec.distribution == BattleOperationSpec.Distribution.GROUP:
		return not group(table, effect.target).is_empty()
	return _unit_available(table, effect.target)


static func _unit_available(table: Dictionary, recipient: String) -> bool:
	return BattleFormation.seated(table, recipient) and BattleUnitState.alive(table, recipient)


func _init(run: BattleCandidate, effect: ES_BoundEffect) -> void:
	_effect = effect
	if effect.spec.distribution == BattleOperationSpec.Distribution.GROUP:
		_segment_members = group(run.table, effect.target)


func next(run: BattleCandidate) -> Visit:
	if _finished:
		return null
	var sample := _next_sample(run)
	if sample.is_empty():
		return null
	_index += 1
	var visit := Visit.new()
	visit.index = _index
	visit.recipient = sample.target
	visit.flank = sample.role == "flank"
	visit.sample = sample
	visit.available = true
	if _effect.visits_units():
		visit.available = _unit_available(run.table, visit.recipient)
	if not visit.available and _effect.spec.distribution != BattleOperationSpec.Distribution.GROUP:
		_finished = true
	return visit


func _next_sample(run: BattleCandidate) -> Dictionary:
	var primary := _effect.target
	var distribution := _effect.spec.distribution
	if distribution == BattleOperationSpec.Distribution.GROUP:
		if _index >= _segment_members.size():
			return {}
		var member: String = _segment_members[_index]
		return {"target": member, "role": "main" if member == primary else "other", "candidates": _segment_members}
	if _index == 0:
		return {"target": primary, "role": "main", "candidates": [primary]}
	if distribution == BattleOperationSpec.Distribution.SPLASH:
		if _index == 1:
			_segment_members = splash(run, primary, _effect.stage)
		if _index <= _segment_members.size():
			return {"target": _segment_members[_index - 1], "role": "flank", "candidates": _segment_members}
	if distribution == BattleOperationSpec.Distribution.BOUNCE and _index <= _effect.spec.bounce_count:
		return bounce(run.table, primary)
	return {}


static func group(table: Dictionary, anchor: String) -> Array:
	if not table["units"].has(anchor):
		return []
	var members := BattleFormation.living(table, table["units"][anchor]["side"])
	if anchor in members:
		members.erase(anchor)
		members.push_front(anchor)
	return members


static func splash(run: BattleCandidate, anchor: String, stage: String) -> Array:
	var side: String = run.table["units"][anchor]["side"]
	var neighbors := BattleFormation.splash_neighbors(run.table, anchor)
	var seats := BattleFormation.living(run.table, side)
	if side == "ally":
		seats = run.table["allies"].map(func(id: String) -> String: return id if id in seats else "")
	run.record(stage, "effect_splash_neighbors", {"primary_target": anchor, "side": side, "seats": seats, "neighbors": neighbors})
	return neighbors


static func bounce(table: Dictionary, anchor: String) -> Dictionary:
	var candidates := BattleFormation.living(table, table["units"][anchor]["side"])
	var before: int = table["rng"]
	var selected := str(candidates[0]) if not candidates.is_empty() else ""
	if candidates.size() > 1:
		var rng := RandomNumberGenerator.new()
		rng.state = before
		selected = candidates[rng.randi_range(0, candidates.size() - 1)]
		table["rng"] = rng.state
	return {"target": selected, "candidates": candidates, "rng_before": before, "rng_after": table["rng"], "role": "bounce"}
