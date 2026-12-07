class_name BattleRecordTimeline
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][RecordTimeline][Rev: 5] Project published inputs into battle items, execution routes and step details
## @GenChain: [Commands, publications and room records] -> (index trace ranges, execution frames and request handoffs) -> [Observer and JSON transcript]
## @GenUnit: Return: Battle items and routes with resolvable raw records, receipts and outcomes
## @Invariant: Authority: Read-only diagnostic projection | LegalPath: Preserve recorded order within each attempt | Never: Publish rolled-back work as a fact

const FORMAT_VERSION := 7
const ITEM_KINDS := ["round_started", "turn_started", "turn_ended", "action_started", "insertion_reserved",
	"replacement_reserved", "insertion_inserted", "reserve_entered", "insertion_resumed", "replacement_resumed",
	"insertion_rejected", "insertion_no_action", "replacement_rejected", "battle_finished"]
const HANDOFFS := ["insertion_reserved", "insertion_inserted", "insertion_resumed", "insertion_rejected",
	"insertion_charge_paid", "insertion_no_action",
	"replacement_reserved", "reserve_entered", "replacement_resumed", "replacement_rejected",
	"action_request_enqueued", "action_request_taken", "request_checked",
	"turn_request_enqueued", "turn_request_rejected", "turn_scheduled"]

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
	var frame_entries := {}
	var frame_returns := {}
	# Prefix reads (admission, payment) belong to the first semantic boundary.
	var start := 0
	for i in trace.size():
		var row: Dictionary = trace[i]
		if row.kind == "route_enter":
			frame_entries[int(row.frame_id)] = i
		elif row.kind == "route_resume":
			frame_returns[int(row.details.child_frame_id)] = i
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
	_by_attempt[attempt] = {"first": first, "last": items.size() - 1, "step": steps.size() - 1,
		"frame_entries": frame_entries, "frame_returns": frame_returns}
	for index: int in _pending_room.get(attempt, []):
		_attach_room(index)
	_pending_room.erase(attempt)


func _input_title(intent: Dictionary) -> String:
	var actor := str(intent.get("actor", ""))
	var labels := {"begin": "战斗开始", "complete_playback": "演出回执", "end_turn": "结束回合",
		"accept_defeat": "接受败北", "replace": "请求补位", "insertion": "申请插入回合", "enemy": "敌方选招", "shot": "选择技能"}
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
			"route_enter", "route_resume", "route_exit", "route_root_end":
				style = "route"
		var counter_receipt: bool = (raw.kind == "insertion_checked" and fields.get("accepted", false)
			and fields.get("request", {}).has("counter_source")) or (raw.kind == "ultimate_counter_changed"
			and not str(fields.get("request_id", "")).is_empty())
		var handoff: bool = raw.kind in HANDOFFS or counter_receipt
		if handoff:
			style = "handoff"
		var row := {"trace_index": index, "sequence": raw.get("sequence", index + 1), "kind": raw.kind,
			"style": style, "title": BattleRecordText.trace_title(raw, fact, _names)}
		if style == "route":
			row.title = BattleRecordText.route_title(raw, str(row.title), _names)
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
			if fields.get("once_per") == "action":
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


## The left-side items split at gameplay boundaries. A task can enter before its
## boundary row and return in a later item, so scope by actual frame ancestry.
func route_for(item: Dictionary) -> Array[Dictionary]:
	var output: Array[Dictionary] = []
	if item.is_empty() or item.step_index < 0:
		return output
	var bounds: Dictionary = _by_attempt.get(item.attempt_id, {})
	if bounds.is_empty():
		return output
	var attempt_rows: Array[Dictionary] = []
	var parents: Dictionary = {}
	var selected_roots: Dictionary = {}
	var anchor_frame := 0
	for item_index in range(bounds.first, bounds.last + 1):
		var owner := items[item_index]
		for stored: Dictionary in owner.rows:
			var raw := raw_record(owner, stored)
			var route := stored.duplicate()
			var frame_id := int(raw.get("frame_id", 0))
			var root_id := int(raw.get("root_id", 0))
			var data: Dictionary = raw.details
			var event := "evidence"
			match raw.kind:
				"route_enter":
					event = "enter"
					parents[frame_id] = int(data.parent_frame_id)
				"route_resume":
					event = "resume"
					route["child_frame_id"] = int(data.child_frame_id)
				"route_exit":
					event = "failure"
					parents[frame_id] = int(data.parent_frame_id)
				"route_root_end":
					event = "exit" if data.status == "settled" else "failure"
			route.merge({"item_id": owner.id, "step_index": owner.step_index, "frame_id": frame_id,
				"root_id": root_id, "event": event, "title": BattleRecordText.route_title(raw, str(stored.title), _names)}, true)
			attempt_rows.append(route)
			if owner.id == item.id and root_id != 0:
				selected_roots[root_id] = true
				if frame_id != 0 and raw.kind == item.kind:
					anchor_frame = frame_id
	if selected_roots.is_empty():
		return output
	for route in attempt_rows:
		var frame_id: int = route.frame_id
		var included: bool = route.item_id == item.id if frame_id == 0 else selected_roots.has(route.root_id)
		if anchor_frame != 0 and frame_id != 0:
			included = _is_within_frame(frame_id, anchor_frame, parents)
			if route.event == "resume" and int(route.child_frame_id) == anchor_frame:
				included = true
		if included:
			route["parent_frame_id"] = int(parents.get(frame_id, 0))
			output.append(route)
	return output


static func _is_within_frame(frame_id: int, anchor: int, parents: Dictionary) -> bool:
	while frame_id != 0:
		if frame_id == anchor:
			return true
		frame_id = int(parents.get(frame_id, 0))
	return false


## Both ends of a handoff share the child's frame identity inside this input.
## A declared continuation only becomes a detail node once it actually resumes.
func detail_nodes(row: Dictionary) -> Array[Dictionary]:
	var nodes: Array[Dictionary] = []
	var owner := item_for(row.item_id)
	var trace: Array = steps[owner.step_index].result.trace
	var raw: Dictionary = trace[row.trace_index]
	var frames: Dictionary = _by_attempt[owner.attempt_id]
	if row.event in ["enter", "resume"]:
		var child: int = raw.frame_id if row.event == "enter" else raw.details.child_frame_id
		var entry_index: int = frames.frame_entries.get(child, -1)
		if entry_index >= 0:
			var entry: Dictionary = trace[entry_index].details
			_append_node(nodes, trace, frames.frame_entries, entry.parent_frame_id, entry.caller_step,
				"交付", entry_index, false)
			_append_node(nodes, trace, frames.frame_entries, child, entry.step,
				"接手", entry_index, row.event == "enter")
		var return_index: int = frames.frame_returns.get(child, -1)
		if return_index >= 0:
			var resumed: Dictionary = trace[return_index]
			_append_node(nodes, trace, frames.frame_entries, resumed.frame_id, resumed.details.step,
				"实际返回", return_index, row.event == "resume")
	else:
		var role := "最后执行" if row.event in ["exit", "failure"] else "所在步骤"
		_append_node(nodes, trace, frames.frame_entries, row.frame_id, raw.get("frame_step", ""),
			role, row.trace_index, true)
	return nodes


func _append_node(nodes: Array[Dictionary], trace: Array, entries: Dictionary, frame_id: int,
		method: String, role: String, record_index: int, current: bool) -> void:
	if method.is_empty() or not entries.has(frame_id):
		return
	var entry: Dictionary = trace[entries[frame_id]].details
	var path := str(entry.get("frame_script", ""))
	# Older traces and anonymous inner scripts can still name the recorded node.
	var script := ResourceLoader.get_cached_ref(path) as Script if not path.is_empty() else null
	while script != null and not script.has_script_method(method):
		script = script.get_base_script()
	nodes.append({"path": script.resource_path if script != null else "", "method": method, "role": role,
		"task": entry.task, "frame_id": frame_id, "record_index": record_index,
		"sequence": trace[record_index].sequence, "current": current})


func route_detail(row: Dictionary, record_index := -1) -> String:
	var owner := item_for(str(row.item_id))
	if owner.is_empty():
		return ""
	var trace: Array = steps[owner.step_index].result.trace
	if record_index < 0:
		record_index = row.trace_index
	var raw: Dictionary = trace[record_index]
	var text := row_detail(owner, raw)
	if raw.kind != "route_resume":
		return text
	var child_id := int(raw.details.child_frame_id)
	# The actual returned receipt is part of the resume record. Child calculation
	# and the parent's immediate receipt writes remain linked to their own records.
	for evidence: Dictionary in trace:
		if int(evidence.get("frame_id", 0)) == child_id and evidence.kind in [
				"damage_written", "energy_damage_written", "damage_share_allocated", "operation"]:
			text += "\n\n子任务记录 #%d\n%s" % [evidence.sequence, row_detail(owner, evidence)]
	for index in range(record_index + 1, trace.size()):
		var next: Dictionary = trace[index]
		if next.get("frame_id", 0) != raw.frame_id or next.get("frame_step", "") != raw.details.step or next.get("dimension") == "route":
			break
		if next.kind in ["energy_damage_written", "turn_energy_recovery", "damage_written"]:
			text += "\n\n恢复步骤记录 #%d\n%s" % [next.sequence, row_detail(owner, next)]
	return text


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
