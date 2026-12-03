class_name BattleRecordTimeline
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][RecordTimeline][Rev: 3] Project published inputs into chronological battle items and ordered settlement evidence
## @GenChain: [Commands, publications and room records] -> (index trace ranges, counter sources and request handoffs) -> [Observer and JSON transcript]
## @GenUnit: Return: Battle items with resolvable raw records, receipts and outcomes
## @Invariant: Authority: Read-only diagnostic projection | LegalPath: Preserve recorded order within each attempt | Never: Publish rolled-back work as a fact

const FORMAT_VERSION := 6
const ITEM_KINDS := ["round_started", "turn_started", "turn_ended", "action_started", "ultimate_reserved",
	"replacement_reserved", "ultimate_inserted", "reserve_entered", "ultimate_resumed", "replacement_resumed",
	"ultimate_rejected", "replacement_rejected", "battle_finished"]
const HANDOFFS := ["ultimate_reserved", "ultimate_inserted", "ultimate_resumed", "ultimate_rejected",
	"replacement_reserved", "reserve_entered", "replacement_resumed", "replacement_rejected",
	"action_request_enqueued", "action_request_taken", "request_checked", "turn_damage_request_enqueued",
	"turn_damage_batch_taken", "turn_request_enqueued", "turn_request_rejected", "turn_scheduled"]

var scenario: String
var configuration: Dictionary
var steps: Array[Dictionary] = []
var room_records: Array[Dictionary] = []
var items: Array[Dictionary] = []
var request_paths: Dictionary = {}
var _by_id: Dictionary = {}
var _by_attempt: Dictionary = {}
var _pending_room: Dictionary = {}
var _names: Dictionary = {}
var _power_names: Dictionary = {}


func _init(scenario_name := "battle_room", loaded_configuration: Dictionary = {}) -> void:
	scenario = scenario_name
	configuration = loaded_configuration


func record_step(intent: Dictionary, result: Dictionary) -> void:
	var step := {"intent": intent, "result": result}
	var state: Dictionary = result.get("state", {})
	if state.has("rng"):
		step["rng_exact"] = str(state.rng)
	for unit: Dictionary in state.get("units", {}).values():
		_names[unit.id] = unit.name
		for power: Dictionary in unit.get("powers", {}).values():
			if power.has("display_name"):
				_power_names[power.definition] = power.display_name
	steps.append(step)
	var trace: Array = result.get("trace", [])
	var status := str(result.get("status", "committed"))
	var failed := status in ["rejected", "rolled_back"]
	if status == "committed" and result.get("kind") == "reservation":
		status = "reserved"
	var attempt := str(result.get("attempt_id", ""))
	var first := items.size()
	var current: Dictionary = {}
	# Prefix reads (admission, payment) belong to the first semantic boundary.
	var start := 0
	for i in trace.size():
		var row: Dictionary = trace[i]
		if failed or row.kind not in ITEM_KINDS:
			continue
		if not current.is_empty():
			_append_rows(current, trace, start, i)
			start = i
		current = _new_item(str(row.kind), BattleRecordText.trace_title(row, {}, _names), status, row, intent, attempt)
	if current.is_empty():
		var title := _input_title(intent)
		if failed:
			title += " · " + str(result.get("error", ""))
		current = _new_item("attempt", title, status, trace.front() if not trace.is_empty() else {}, intent, attempt)
	_append_rows(current, trace, start, trace.size())
	if result.has("window") and not failed:
		current["next_window"] = result.window.get("kind", "")
	_by_attempt[attempt] = {"first": first, "last": items.size() - 1, "step": steps.size() - 1}
	for index: int in _pending_room.get(attempt, []):
		_attach_room(index)
	_pending_room.erase(attempt)


func _input_title(intent: Dictionary) -> String:
	var actor := str(intent.get("actor", ""))
	var labels := {"begin": "战斗开始", "complete_playback": "演出回执", "end_turn": "结束回合",
		"accept_defeat": "接受败北", "replace": "请求补位", "ultimate": "请求大招", "enemy": "敌方选招", "shot": "选择技能"}
	return ("%s %s %s" % [_names.get(actor, actor), labels.get(intent.get("type"), "结算尝试"), intent.get("skill", "")]).strip_edges()


func _new_item(kind: String, title: String, status: String, row: Dictionary, intent: Dictionary, attempt: String) -> Dictionary:
	var item := {"id": "step/%d/%d" % [steps.size(), int(row.get("sequence", 0))],
		"step_index": steps.size() - 1, "attempt_id": attempt, "command_id": intent.get("command_id", row.get("command_id", "")),
		"round_id": row.get("round_id", intent.get("round_id", "")), "turn_id": row.get("turn_id", intent.get("turn_id", "")),
		"actor": row.get("turn_actor", intent.get("actor", "")), "kind": kind, "title": title, "status": status,
		"rows": [], "room_indices": [], "request_ids": []}
	_by_id[item.id] = item
	items.append(item)
	return item


func _append_rows(item: Dictionary, trace: Array, start: int, end: int) -> void:
	var publication: Dictionary = steps[item.step_index].result
	var facts: Array = publication.get("facts", [])
	for index in range(start, end):
		var raw: Dictionary = trace[index]
		var origin: Dictionary = raw.get("operation_source", {})
		var fields: Dictionary = raw.details
		var seq := int(raw.get("fact_sequence", 0))
		var fact := _published(facts, seq, raw.get("event_id", ""))
		var trigger := int(fields.get("trigger_fact_sequence", origin.get("trigger_fact_sequence", 0)))
		var style := "read"
		match raw.kind:
			"effect_target":
				style = "visit" if origin.get("kind") == "skill" else "response"
			"reaction_conditions", "reaction_ineligible", "power_use_consumed", "power_trigger_marked":
				style = "response"
			"event":
				style = "fact" if not fact.is_empty() else "candidate"
			"operation", "request_checked", "resolution_limit", "action_started":
				style = "operation"
		var counter_receipt: bool = (raw.kind == "ultimate_checked" and fields.get("accepted", false)
			and fields.get("request", {}).has("counter_source")) or (raw.kind == "ultimate_counter_changed"
			and not str(fields.get("successful_action_id", "")).is_empty())
		var handoff: bool = raw.kind in HANDOFFS or counter_receipt
		if handoff:
			style = "handoff"
		var row := {"trace_index": index, "sequence": raw.get("sequence", index + 1), "kind": raw.kind,
			"style": style, "title": BattleRecordText.trace_title(raw, fact, _names)}
		if not fact.is_empty():
			row["fact_sequence"] = seq
		var trigger_event := str(raw.get("event_id", "")) if fields.has("trigger_fact_sequence") else str(origin.get("event_id", ""))
		if not _published(facts, trigger, trigger_event).is_empty():
			row["trigger_fact_sequence"] = trigger
		if raw.kind in ["reaction_ineligible", "reaction_conditions"]:
			var power_id := str(fields.get("power_id", ""))
			if not power_id.is_empty():
				row.title = "%s · %s" % [_power_names.get(power_id, power_id), row.title]
		if raw.kind == "reaction_ineligible" and fields.get("reason") == "trigger_limit_reached":
			var power: Dictionary = configuration.get("power_refs", {}).get(fields.get("power_id"), {})
			var rule: Dictionary = power.get("reactions", {}).get(fields.get("reaction_id"), {})
			if rule.get("once_per") == "action":
				row.title += "（每次行动一次）"
		if raw.kind == "effect_target":
			row.merge({"segment": fields.segment, "target_index": fields.target_index,
				"target": fields.get("requested_target", fields.get("target", ""))})
		item.rows.append(row)
		if handoff:
			_link_request(item, str(fields.get("request_id", fields.get("replacement_id", raw.get("request_id", "")))), row)
			for request: Dictionary in fields.get("requests", []):
				_link_request(item, str(request.get("request_id", "")), row)


func _link_request(item: Dictionary, id: String, row: Dictionary) -> void:
	if id.is_empty():
		return
	if id not in item.request_ids:
		item.request_ids.append(id)
	if not request_paths.has(id):
		request_paths[id] = []
	request_paths[id].append({"item_id": item.id, "sequence": row.sequence, "kind": row.kind})


func record_room_records(records: Array) -> void:
	for record: Dictionary in records:
		var index := room_records.size()
		room_records.append(record)
		if record.get("point") == "loaded_configuration":
			configuration = record.detail
		var attempt := str(record.get("attempt_id", ""))
		if not attempt.is_empty():
			if _by_attempt.has(attempt):
				_attach_room(index)
			else:
				if not _pending_room.has(attempt):
					_pending_room[attempt] = []
				_pending_room[attempt].append(index)
			continue
		var phase := str(record.get("phase", "room"))
		var item: Dictionary = items.back() if not items.is_empty() else {}
		if item.get("kind") != "room" or item.get("phase") != phase:
			item = {"id": "room/%d" % index, "step_index": -1, "attempt_id": "", "round_id": "", "turn_id": "",
				"kind": "room", "title": BattleRecordText.PHASE_LABELS.get(phase, "房间记录"), "status": "",
				"phase": phase, "rows": [], "room_indices": [], "request_ids": []}
			_by_id[item.id] = item
			items.append(item)
		item.room_indices.append(index)


func _attach_room(index: int) -> void:
	var room: Dictionary = room_records[index]
	var bounds: Dictionary = _by_attempt[room.attempt_id]
	var target: Dictionary = items[bounds.first] if room.get("point") == "target_confirmation" else items[bounds.last]
	var fact := int(room.get("fact_sequence", 0))
	if fact > 0:
		for i in range(bounds.first, bounds.last + 1):
			if items[i].rows.any(func(row): return row.get("fact_sequence") == fact):
				target = items[i]
				break
	target.room_indices.append(index)


func item_for(id: String) -> Dictionary:
	return _by_id.get(id, {})


func actor_name(id: String) -> String:
	return _names.get(id, id)


func raw_record(item: Dictionary, row: Dictionary) -> Dictionary:
	return steps[item.step_index].result.trace[row.trace_index]


static func _published(facts: Array, seq: int, event_id: String) -> Dictionary:
	if seq < 1 or seq > facts.size():
		return {}
	var fact: Dictionary = facts[seq - 1]
	return fact if fact.get("event_id", "") == event_id else {}


func source_fact(record: Dictionary) -> Dictionary:
	var bounds: Dictionary = _by_attempt.get(record.get("attempt_id", ""), {})
	return {} if bounds.is_empty() else _source_in(steps[bounds.step].result, record)


func _source_in(result: Dictionary, record: Dictionary) -> Dictionary:
	var seq := int(record.get("fact_sequence", record.get("details", {}).get("trigger_fact_sequence",
		record.get("operation_source", {}).get("trigger_fact_sequence", 0))))
	var facts: Array = result.get("facts", [])
	if not record.has("dimension") and seq > 0 and seq <= facts.size():
		return facts[seq - 1]
	return _published(facts, seq, record.get("event_id", ""))


func fact_title(fact: Dictionary) -> String:
	return BattleRecordText.fact_title(fact, _names)


func row_detail(item: Dictionary, raw: Dictionary) -> String:
	var text := BattleRecordText.detail(raw, _source_in(steps[item.step_index].result, raw))
	var fields: Dictionary = raw.details
	var source: Dictionary = fields.get("source_fact", fields.get("request", {}).get("counter_source", {}))
	if not source.is_empty():
		var origin := source_fact(source)
		if not origin.is_empty():
			text += "\n计数来源 · 第 %d 步 #%d · %s\n%s" % [source.step, source.fact_sequence,
				fact_title(origin), JSON.stringify(origin, "  ", false, true)]
	return text


func record_detail(record: Dictionary) -> String:
	return BattleRecordText.detail(record, source_fact(record))


func matches(item: Dictionary, query: String) -> bool:
	if query.is_empty() or str(item.title).containsn(query) or str(item.get("attempt_id", "")).containsn(query):
		return true
	for row: Dictionary in item.rows:
		if str(row.title).containsn(query) or str(raw_record(item, row)).containsn(query):
			return true
	for index: int in item.room_indices:
		if str(room_records[index]).containsn(query):
			return true
	return false


func write(path: String) -> Error:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	var header := JSON.stringify({"format_version": FORMAT_VERSION, "scenario": scenario,
		"configuration": configuration, "request_paths": request_paths}, "", false, true)
	file.store_string(header.trim_suffix("}"))
	_write_rows(file, "steps", steps)
	_write_rows(file, "room_records", room_records)
	_write_rows(file, "items", items)
	file.store_line("}")
	return file.get_error()


static func _write_rows(file: FileAccess, key: String, rows: Array[Dictionary]) -> void:
	file.store_string(",\"" + key + "\":[")
	for i in rows.size():
		if i > 0:
			file.store_string(",")
		file.store_line(JSON.stringify(rows[i], "", false, true))
	file.store_string("]")
