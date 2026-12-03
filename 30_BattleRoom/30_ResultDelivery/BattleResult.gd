class_name BattleResult
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][Result][Rev: 1] BattleResult carries the terminal outcome to World
## @GenChain: [Location ID and winner] -> (derive the applicable clear) -> [World level progress]
## @GenUnit: Return: Level ID to clear on a victory
## @Invariant: Authority: Room outcome | LegalPath: World applies the result to its saved state | Never: Write a save or alter the finished table

var location_id: String
var winner: String


func _init(battle_location: String, battle_winner: String) -> void:
	location_id = battle_location
	winner = battle_winner


func cleared_location() -> String:
	return location_id if winner == "ally" else ""
