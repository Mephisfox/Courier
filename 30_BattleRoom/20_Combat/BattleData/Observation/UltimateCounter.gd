class_name UltimateCounter
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][UltimateCounter][Rev: 3] Count actual losses or closed regular turns for a unit's configured insertion
## @GenChain: [Fact or admitted insertion] -> (update the holder's remaining count and record its source) -> [One ready chance or restored threshold]
## @GenUnit: Return: Counter state in the candidate and causally linked presentation facts
## @Invariant: Authority: Remaining count of one unit | LegalPath: Count at the producing step and reset on entering its Turn | Never: Schedule or execute an insertion


static func configure(unit: Dictionary, definition: BattleUnitDefinition) -> void:
	if definition.insertion_mode != "counter":
		unit.erase("ultimate_counter")
	elif unit.get("ultimate_counter", {}).get("skill", "") != definition.counter_skill.id:
		unit["ultimate_counter"] = {"skill": definition.counter_skill.id, "remaining": definition.counter_count, "ready_source": {}}


static func on_turn_finished(run: BattleCandidate, fact: Dictionary) -> void:
	if fact.turn_kind == BattleTurnState.REGULAR:
		_count(run, fact.actor, "own_regular_turn_finished", fact)


static func on_health_lost(run: BattleCandidate, fact: Dictionary) -> void:
	if fact.actual_damage > 0:
		_count(run, fact.recipient, "own_health_lost", fact)


static func _count(run: BattleCandidate, actor: String, condition: String, fact: Dictionary) -> void:
	var counter: Dictionary = run.table.units[actor].get("ultimate_counter", {})
	if counter.is_empty() or counter.remaining == 0:
		return
	var definition := run.catalog.unit(run.table.units[actor].definition)
	if definition.counter_type != condition:
		return
	var source_fact := {"attempt_id": fact.attempt_id, "step": fact.step, "fact_sequence": fact.fact_sequence,
		"kind": fact.kind, "actor": actor}
	counter.remaining -= 1
	if counter.remaining == 0:
		counter.ready_source = source_fact
	_record(run, actor, counter, counter.remaining + 1, source_fact)


static func consume(run: BattleCandidate, request: Dictionary, turn_id: String) -> void:
	var actor: String = request.actor
	var counter: Dictionary = run.table.units[actor].ultimate_counter
	counter.remaining = run.catalog.unit(run.table.units[actor].definition).counter_count
	counter.ready_source = {}
	_record(run, actor, counter, 0, request.counter_source, request.request_id, turn_id)


static func _record(run: BattleCandidate, actor: String, counter: Dictionary, before: int,
		source_fact: Dictionary, request_id := "", entered_turn_id := "") -> void:
	var fields := {"kind": "ultimate_counter_changed", "target": actor, "skill": counter.skill,
		"before": before, "remaining": counter.remaining, "source_fact": source_fact,
		"request_id": request_id, "entered_turn_id": entered_turn_id}
	var fact := run.add_fact(fields, "ultimate_counter")
	run.record("ultimate_counter", fields.kind, fields, "logic", fact.fact_sequence)
