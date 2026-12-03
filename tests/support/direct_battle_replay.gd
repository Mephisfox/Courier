extends RefCounted
## @GenDomain: [tests][Combat][Replay][Rev: 2] Replay each observed room command against an independent session
## @GenChain: [Actual entry and stamped room inputs] -> (drive the public session API and compare each publication) -> [Direct solve trace or first differing field]
## @GenUnit: Return: Difference, or empty text after equal publications
## @Invariant: Authority: Direct control experiment | LegalPath: Submit the same choices and playback acknowledgements | Never: Copy the room's resulting state into the solver

const Trace := preload("res://tests/support/battle_trace_export.gd")
var session: BattleSession
var compared_steps := 0
var trace: Trace


func _init(entry: BattleEntry, export_trace: bool) -> void:
	session = BattleSession.new(entry.initial, entry.catalog)
	if export_trace:
		trace = Trace.new("direct_session", BattleCatalogReport.describe(entry.catalog))


func compare(command: Dictionary, observed: Dictionary) -> String:
	var publication: BattleUpdate
	var command_id: String = command["command_id"]
	match command["type"]:
		"begin":
			publication = session.begin(command_id)
		"complete_playback":
			publication = session.complete_playback(command["playback_id"], command_id)
		_:
			var intent := _intent(command, session.current_opportunity())
			if intent == null:
				return "unknown command " + str(command["type"])
			intent.command_id = command_id
			if intent.to_dictionary() != command:
				return "window stamp or choice " + command_id
			publication = session.submit(intent)
	var direct := publication.to_dictionary()
	if trace != null:
		trace.record_step(command, direct)
	for key in direct:
		if not observed.has(key) or direct[key] != observed[key]:
			return "%s differs at %s" % [command_id, key]
	if direct.size() != observed.size():
		return "publication keys " + command_id
	compared_steps += 1
	return ""


func _intent(command: Dictionary, window: BattleWindow) -> BattleIntent:
	var source: String = command.get("decision_source", "")
	match command["type"]:
		"shot", "enemy":
			return BattleIntent.action(window, command["actor"], command["skill"], command["selected_target"], source)
		"ultimate":
			return BattleIntent.ultimate(window, command["actor"], command["skill"], command["selected_target"], source)
		"end_turn":
			return BattleIntent.end_turn(window, command["actor"], source)
		"replace":
			return BattleIntent.replacement(window, command["fallen_unit"])
		"accept_defeat":
			return BattleIntent.accept_defeat(window)
	return null
