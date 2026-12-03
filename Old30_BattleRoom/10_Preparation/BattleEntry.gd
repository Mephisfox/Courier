class_name BattleEntry
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][RoomEntry][Rev: 1] Carry one prepared battle into the room
## @GenChain: [Selected location, loaded catalog and initial snapshot] -> (deliver the prepared entry) -> [Room and new session]
## @GenUnit: Return: Initial table, relevant definitions and their opening inputs
## @Invariant: Authority: Prepared room inputs | LegalPath: Set the initial table in room preparation | Never: Store the live battle table here

var location_id: String
var catalog: BattleCatalog
var party: Array
var modifiers: Dictionary
var initial: Dictionary


func _init(location: String, content: BattleCatalog, party_ids: Array, opening_modifiers: Dictionary) -> void:
	location_id = location
	catalog = content
	party = party_ids
	modifiers = opening_modifiers
