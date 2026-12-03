extends RefCounted
## @GenDomain: [tests][Combat][ObserverProbe][Rev: 2] Inspect a settlement step through the observer's field pane
## @GenChain: [Published result and matching trace] -> (select its history item and step) -> [Selected title and original fields]
## @GenUnit: Return: Observer, occurrence or rendered document
## @Invariant: Authority: Test navigation | LegalPath: Read the same trace referenced by the selected item | Never: Generate combat records

static func open(result: Dictionary) -> ObserverWindow:
	var observer := preload("res://30_BattleRoom/View/ObserverWindow/ObserverWindow.tscn").instantiate() as ObserverWindow
	(Engine.get_main_loop() as SceneTree).root.add_child(observer)
	observer.add_update({}, result)
	observer.open()
	return observer


static func find(observer: ObserverWindow, predicate: Callable) -> Dictionary:
	for item: Dictionary in observer.timeline_records.items:
		for row: Dictionary in item.rows:
			var raw := observer.timeline_records.raw_record(item, row)
			if predicate.call(raw):
				return {"item": item, "row": row, "raw": raw}
	return {}


static func reveal(observer: ObserverWindow, found: Dictionary) -> String:
	observer._select_item(found.item.id)
	var pane: RichTextLabel = observer.get_node("%Details")
	if found.row.style == "read" and not observer._expanded.has("reads"):
		pane.meta_clicked.emit("reads")
	pane.meta_clicked.emit(found.row)
	return observer.get_node("%FieldTitle").text + "\n" + observer.get_node("%RawFields").get_parsed_text()
