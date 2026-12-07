class_name ObserverWindow
extends PopupPanel
## @GenDomain: [30_BattleRoom][Combat][ObserverWindow][Rev: 25] Present combat history and inspect the source nodes of a selected step
## @GenChain: [Recorded steps and room observations] -> (buffer in arrival order, index when visible or exporting) -> [Route, transcript, evidence and JSON export]
## @GenUnit: Return: Synchronized route selection and independently scrollable evidence
## @Invariant: Authority: Display and navigation | LegalPath: Read the same projection that is exported | Never: Issue a combat command

const INK := Color("#e5eaf1")
const MUTED := Color("#a2acb9")
const ACCENT := Color("#9ed3c2")
const RESPONSE := Color("#e6c693")
const FAILED := Color("#ffac9e")
const RETURNED := Color("#e9a85c")
const INDEX_MIN_WIDTH := 1320

var timeline_records := BattleRecordTimeline.new()
var _pending_records: Array[Dictionary] = []
var _leaves: Dictionary = {}
var _listed := 0
var _round_key := ""
var _turn_key := ""
var _round_item: TreeItem
var _turn_item: TreeItem
var _selected := ""
var _expanded: Dictionary = {}
var _dirty := false
var _paragraphs: Dictionary = {}
var _shown_room_count := -1
var _shown_link_count := -1
var _route_items: Dictionary = {}
var _route_sequence := -1
var _node_role := ""


func _ready() -> void:
	%Timeline.create_item()
	_clear_fields()
	%SaveDialog.current_file = "战斗实录.json"
	visibility_changed.connect(_visibility_changed)
	size_changed.connect(_update_index_visibility)
	_update_index_visibility()


func open() -> void:
	var area := Vector2i(get_parent().get_viewport().get_visible_rect().size * 0.92)
	popup_centered(area.min(Vector2i(2240, 1180)))
	_sync()
	if _selected.is_empty():
		_select_latest()


func _visibility_changed() -> void:
	if visible:
		_schedule_refresh()


func add_update(intent: Dictionary, result: Dictionary) -> void:
	_pending_records.append({"intent": intent, "result": result})
	_schedule_refresh()


func add_records(records: Array) -> void:
	_pending_records.append({"room_records": records.duplicate()})
	_schedule_refresh()


func _index_pending_records() -> void:
	# Room records can arrive on either side of their command publication.
	for pending in _pending_records:
		if pending.has("result"):
			timeline_records.record_step(pending.intent, pending.result)
		else:
			timeline_records.record_room_records(pending.room_records)
	_pending_records.clear()


func _schedule_refresh() -> void:
	if visible and not _dirty:
		_dirty = true
		_sync.call_deferred()


func _sync() -> void:
	_dirty = false
	if not visible:
		return
	_index_pending_records()
	var tree: Tree = %Timeline
	while _listed < timeline_records.items.size():
		var item: Dictionary = timeline_records.items[_listed]
		var parent: TreeItem = tree.get_root()
		if item.kind == "room":
			_round_item = null
		else:
			parent = _group_for(item, tree)
		var leaf := tree.create_item(parent)
		var failed: bool = item.status in ["rejected", "rolled_back"]
		var status := "%s · " % BattleRecordText.STATUS_LABELS[item.status] if failed else ""
		leaf.set_text(0, status + item.title)
		if failed:
			leaf.set_custom_color(0, FAILED)
		leaf.set_metadata(0, item.id)
		_leaves[item.id] = leaf
		_listed += 1
	%Latest.disabled = _listed == 0
	if not %Filter.text.is_empty():
		_filter_timeline(%Filter.text)
	var selected := timeline_records.item_for(_selected)
	if not selected.is_empty() and (selected.room_indices.size() != _shown_room_count or _link_count(selected) != _shown_link_count):
		_render(true)


func _group_for(item: Dictionary, tree: Tree) -> TreeItem:
	var round_id := str(item.round_id)
	if round_id != _round_key or _round_item == null:
		_round_key = round_id
		_turn_key = ""
		_turn_item = null
		_round_item = tree.create_item(tree.get_root())
		_round_item.set_text(0, "阵营轮 " + round_id.get_file() if not round_id.is_empty() else "开场")
		_round_item.set_selectable(0, false)
	var turn := str(item.turn_id)
	if turn != _turn_key:
		_turn_key = turn
		_turn_item = null
		if not turn.is_empty():
			_turn_item = tree.create_item(_round_item)
			_turn_item.set_text(0, "个人回合 %s  %s" % [turn.get_file(), timeline_records.actor_name(item.get("actor", ""))])
			_turn_item.set_selectable(0, false)
	return _turn_item if _turn_item != null else _round_item


func _filter_timeline(value: String) -> void:
	var selected_visible := true
	for group in %Timeline.get_root().get_children():
		group.visible = _filter_group(group, value.strip_edges())
	if _leaves.has(_selected):
		selected_visible = _leaves[_selected].visible
	if not selected_visible:
		%Timeline.deselect_all()
		_selected = ""
		_expanded.clear()
		_route_sequence = -1
		_clear_fields()
		_render(false)


func _filter_group(group: TreeItem, query: String) -> bool:
	var key: Variant = group.get_metadata(0)
	if key != null:
		return timeline_records.matches(timeline_records.item_for(key), query)
	var any := false
	for child in group.get_children():
		child.visible = _filter_group(child, query)
		any = any or child.visible
	return any


func _select_item(id: String) -> void:
	if not _leaves.has(id):
		return
	var leaf: TreeItem = _leaves[id]
	if not leaf.visible:
		%Filter.clear()
		_filter_timeline("")
	var parent := leaf.get_parent()
	while parent != null:
		parent.collapsed = false
		parent = parent.get_parent()
	leaf.select(0)
	%Timeline.scroll_to_item(leaf)
	_show_selection()


func _select_latest() -> void:
	if _listed > 0:
		_select_item(timeline_records.items[_listed - 1].id)


func _show_selection() -> void:
	var leaf: TreeItem = %Timeline.get_selected()
	if leaf == null or leaf.get_metadata(0) == null:
		return
	var id: String = leaf.get_metadata(0)
	if _selected != id:
		_selected = id
		_expanded.clear()
		_route_sequence = -1
		_clear_fields()
	_render(false)


func _render(preserve_scroll: bool) -> void:
	var pane: RichTextLabel = %Details
	var scroll := pane.get_v_scroll_bar()
	var offset := scroll.value if preserve_scroll else 0.0
	pane.clear()
	_paragraphs.clear()
	var item := timeline_records.item_for(_selected)
	var route: Array[Dictionary] = []
	if not item.is_empty() and %RouteMode.button_pressed and item.step_index >= 0:
		route = timeline_records.route_for(item)
	%Route.visible = not route.is_empty()
	%Details.visible = route.is_empty()
	_render_route(route, item, preserve_scroll)
	_update_index_visibility()
	if item.is_empty():
		%DetailTitle.text = "选择一项战斗经过"
		return
	_shown_room_count = item.room_indices.size()
	_shown_link_count = _link_count(item)
	%DetailTitle.text = item.title
	if %Route.visible:
		return
	if item.step_index >= 0:
		var step: Dictionary = timeline_records.steps[item.step_index]
		_line("%s  ·  第 %d 次输入" % [BattleRecordText.STATUS_LABELS.get(item.status, item.status), item.step_index + 1],
			FAILED if item.status in ["rejected", "rolled_back"] else MUTED)
		if item.status in ["rejected", "rolled_back"]:
			_line("以下为本次尝试的候选记录", FAILED)
		_render_rows(item)
		if item.has("next_window"):
			var windows := {"action": "行动选择", "playback": "演出回执", "last_chance": "最后补位", "terminal": "终局"}
			_line("交回窗口 · %s" % windows.get(item.next_window, item.next_window), ACCENT)
		_render_handoffs(item)
		var facts: Array = step.result.get("facts", [])
		if not facts.is_empty():
			_line("本次提交的全部事实（%d）" % facts.size(), MUTED, "facts")
			if _expanded.has("facts"):
				for fact: Dictionary in facts:
					var fact_title := "#%d  %s" % [fact.fact_sequence, timeline_records.fact_title(fact)]
					_line(fact_title, INK, {"title": fact_title, "fact": fact})
	if not item.room_indices.is_empty():
		if item.kind != "room":
			_line("房间与演出（%d）" % item.room_indices.size(), MUTED, "room")
		if item.kind == "room" or _expanded.has("room"):
			for index: int in item.room_indices:
				var record: Dictionary = timeline_records.room_records[index]
				var record_title := str(record.get("title", record.get("point", "房间记录")))
				_line(record_title, INK, {"title": record_title, "observation": record})
	pane.get_v_scroll_bar().set_deferred("value", offset)


func _render_rows(item: Dictionary) -> void:
	var reads_open := _expanded.has("reads")
	if item.rows.any(func(row): return row.style == "read"):
		_line("收起计算与过程记录" if reads_open else "展开计算与过程记录", MUTED, "reads")
	for row: Dictionary in item.rows:
		if row.style != "route" and (row.style != "read" or reads_open):
			_render_row(row)


func _route_mode_changed(enabled: bool) -> void:
	%RouteMode.text = "结算路线" if enabled else "逐条实录"
	_clear_fields()
	_render(false)


func _index_toggled(_enabled: bool) -> void:
	_update_index_visibility()


func _update_index_visibility() -> void:
	var fits := size.x >= INDEX_MIN_WIDTH
	%IndexToggle.disabled = not fits or not %Route.visible
	%IndexPanel.visible = fits and %Route.visible and %IndexToggle.button_pressed


func _render_route(rows: Array[Dictionary], item: Dictionary, preserve: bool) -> void:
	var tree: Tree = %Route
	var collapsed: Dictionary = {}
	if preserve:
		for seq: int in _route_items:
			collapsed[seq] = _route_items[seq].collapsed
	tree.clear()
	_route_items.clear()
	if rows.is_empty():
		return
	var root := tree.create_item()
	var status := tree.create_item(root)
	status.set_text(0, "%s · 第 %d 次输入" % [BattleRecordText.STATUS_LABELS.get(item.status, item.status), item.step_index + 1])
	status.set_selectable(0, false)
	status.set_custom_color(0, FAILED if item.status in ["rejected", "rolled_back"] else MUTED)
	var frames: Dictionary = {}
	var depths: Dictionary = {}
	for row in rows:
		var event: String = row.event
		var frame_id: int = row.frame_id
		var parent_id: int = row.parent_frame_id if event == "enter" else frame_id
		if event == "failure" and not frames.has(frame_id):
			parent_id = row.parent_frame_id
		var parent: TreeItem = frames.get(parent_id, root)
		var step := tree.create_item(parent)
		step.set_text(0, row.title)
		step.set_tooltip_text(0, row.title)
		step.set_text_overrun_behavior(0, TextServer.OVERRUN_TRIM_ELLIPSIS)
		step.set_metadata(0, row)
		var tint := INK
		match event:
			"enter":
				tint = ACCENT
				frames[frame_id] = step
				var depth: int = depths.get(parent_id, -1) + 1
				depths[frame_id] = depth
				step.collapsed = collapsed.get(row.sequence, depth >= 3)
			"resume", "exit":
				tint = RETURNED
			"failure":
				tint = FAILED
			_:
				tint = RESPONSE if row.style == "response" else MUTED if row.style == "read" else INK
		step.set_custom_color(0, tint)
		_route_items[row.sequence] = step
	_render_route_handoffs(root, item, rows)
	if _route_sequence != -1:
		_focus_route(_route_sequence)


func _render_route_handoffs(root: TreeItem, item: Dictionary, rows: Array[Dictionary]) -> void:
	var requests: Dictionary = {}
	for row in rows:
		var linked := timeline_records.item_for(row.item_id)
		for id: String in linked.request_ids:
			requests[id] = true
	for id: String in item.request_ids:
		requests[id] = true
	var group: TreeItem = null
	for id: String in requests:
		var path: Array = timeline_records.request_paths[id]
		if path.size() < 2:
			continue
		if group == null:
			group = %Route.create_item(root)
			group.set_text(0, "请求入队与兑现")
			group.set_selectable(0, false)
		for endpoint: Dictionary in path:
			var linked := timeline_records.item_for(endpoint.item_id)
			var entry: TreeItem = %Route.create_item(group)
			entry.set_text(0, "↗ 第 %d 次输入 · %s · %s" % [linked.step_index + 1, linked.title,
				BattleRecordText.RECORD_LABELS.get(endpoint.kind, endpoint.kind)])
			entry.set_tooltip_text(0, entry.get_text(0))
			entry.set_custom_color(0, ACCENT)
			entry.set_metadata(0, {"jump": endpoint})


func _route_item_selected() -> void:
	var step: TreeItem = %Route.get_selected()
	if step == null:
		return
	var row: Variant = step.get_metadata(0)
	if not row is Dictionary:
		return
	if row.has("jump"):
		_jump_to_record.call_deferred(row.jump.item_id, row.jump.sequence)
		return
	if _route_sequence != row.sequence:
		_node_role = ""
	_route_sequence = row.sequence
	%FieldTitle.text = row.title
	_render_nodes(row)


func _render_nodes(row: Dictionary) -> void:
	var tree: Tree = %NodeIndex
	tree.clear()
	var nodes := timeline_records.detail_nodes(row)
	if nodes.is_empty():
		_node_role = ""
		%RawFields.text = timeline_records.route_detail(row)
		%RawFields.scroll_to_line(0)
		return
	var root := tree.create_item()
	var group: TreeItem = null
	var selected: TreeItem = null
	var previous_group := ""
	for node in nodes:
		var path: String = node.path
		var group_name: String = path if not path.is_empty() else node.task
		if group == null or group_name != previous_group:
			group = tree.create_item(root)
			group.set_text(0, path.get_file() if not path.is_empty() else BattleRecordText.ROUTE_TASK_NAMES.get(node.task, node.task))
			group.set_text_overrun_behavior(0, TextServer.OVERRUN_TRIM_ELLIPSIS)
			group.set_custom_color(0, ACCENT)
			group.set_tooltip_text(0, group_name)
			group.set_selectable(0, false)
			previous_group = group_name
		var leaf := tree.create_item(group)
		var caption := "%s()  ·  %s" % [node.method, BattleRecordText.ROUTE_STEP_NAMES.get(node.method, node.role)]
		leaf.set_text(0, caption)
		leaf.set_text_overrun_behavior(0, TextServer.OVERRUN_TRIM_ELLIPSIS)
		leaf.set_tooltip_text(0, "%s · %s" % [node.role, caption])
		leaf.set_metadata(0, node)
		if node.role == _node_role or (selected == null and node.current):
			selected = leaf
	if selected != null:
		selected.select(0)
		tree.scroll_to_item(selected)
		_node_selected()


func _node_selected() -> void:
	var leaf: TreeItem = %NodeIndex.get_selected()
	if leaf == null:
		return
	var node: Dictionary = leaf.get_metadata(0)
	var row: Dictionary = %Route.get_selected().get_metadata(0)
	_node_role = node.role
	var file := str(node.path).get_file()
	var location := "%s · %s()" % [file if not file.is_empty() else node.task, node.method]
	%RawFields.text = "%s · %s\n%s\n帧 #%d · 原始记录 #%d\n\n%s" % [node.role,
		BattleRecordText.ROUTE_STEP_NAMES.get(node.method, node.method), location, node.frame_id, node.sequence,
		timeline_records.route_detail(row, node.record_index)]
	%RawFields.scroll_to_line(0)


func _focus_route(sequence: int) -> bool:
	if not _route_items.has(sequence):
		return false
	var step: TreeItem = _route_items[sequence]
	var parent := step.get_parent()
	while parent != null:
		parent.collapsed = false
		parent = parent.get_parent()
	step.select(0)
	%Route.scroll_to_item(step)
	_route_item_selected()
	return true


func _render_row(row: Dictionary) -> void:
	_paragraphs[row.sequence] = %Details.get_paragraph_count() - 1
	var row_title := str(row.title)
	var tint := INK
	if row.style == "visit":
		%Details.newline()
		tint = ACCENT
	elif row.has("trigger_fact_sequence"):
		row_title = "    ↳ #%d  %s" % [row.trigger_fact_sequence, row_title]
		tint = RESPONSE
	_line(row_title, tint, row)


func _link_count(item: Dictionary) -> int:
	var count := 0
	for id: String in item.request_ids:
		count += timeline_records.request_paths[id].size()
	return count


func _render_handoffs(item: Dictionary) -> void:
	for request: String in item.request_ids:
		var path: Array = timeline_records.request_paths[request]
		if path.size() < 2:
			continue
		for endpoint: Dictionary in path:
			var linked := timeline_records.item_for(endpoint.item_id)
			var linked_title := str(linked.title)
			if linked.status in ["rejected", "rolled_back"]:
				linked_title = "%s · %s" % [BattleRecordText.STATUS_LABELS[linked.status], linked_title]
			_line("↗ 第 %d 次输入 · %s · %s" % [linked.step_index + 1, linked_title,
				BattleRecordText.RECORD_LABELS.get(endpoint.kind, endpoint.kind)], ACCENT, "goto/%s|%d" % [linked.id, endpoint.sequence])


func _line(value: String, tint: Color, key: Variant = null) -> void:
	var pane: RichTextLabel = %Details
	pane.push_color(tint)
	if key != null:
		pane.push_meta(key, RichTextLabel.META_UNDERLINE_ON_HOVER)
	pane.add_text(value)
	if key != null:
		pane.pop()
	pane.pop()
	pane.newline()


func _detail_clicked(meta: Variant) -> void:
	if meta is Dictionary:
		_show_fields(meta)
		return
	var key := str(meta)
	if key.begins_with("goto/"):
		var parts := key.trim_prefix("goto/").split("|")
		if parts.size() == 2:
			_jump_to_record(parts[0], parts[1].to_int())
		else:
			_select_item(parts[0])
		return
	if not _expanded.erase(key):
		_expanded[key] = true
	_render(true)


func _jump_to_record(item_id: String, sequence: int) -> void:
	_select_item(item_id)
	if %Route.visible and _focus_route(sequence):
		return
	%RouteMode.set_pressed_no_signal(false)
	%RouteMode.text = "逐条实录"
	_expanded["reads"] = true
	_render(false)
	if _paragraphs.has(sequence):
		%Details.scroll_to_paragraph.call_deferred(_paragraphs[sequence])


func _clear_fields() -> void:
	_node_role = ""
	%NodeIndex.clear()
	%FieldTitle.text = "点选步骤查看字段"
	%RawFields.text = ""


func _show_fields(selection: Dictionary) -> void:
	%FieldTitle.text = selection.title
	if selection.has("trace_index"):
		var item := timeline_records.item_for(_selected)
		var raw := timeline_records.raw_record(item, selection)
		%RawFields.text = timeline_records.row_detail(item, raw)
	elif selection.has("observation"):
		%RawFields.text = timeline_records.record_detail(selection.observation)
	else:
		%RawFields.text = JSON.stringify(selection.fact, "  ", false, true)
	%RawFields.scroll_to_line(0)


func _export_requested() -> void:
	%SaveDialog.popup_centered_ratio(0.75)


func _export_to(path: String) -> void:
	_index_pending_records()
	var error := timeline_records.write(path)
	if error != OK:
		%ExportError.dialog_text = "导出失败（%s）" % error_string(error)
		%ExportError.popup_centered()
