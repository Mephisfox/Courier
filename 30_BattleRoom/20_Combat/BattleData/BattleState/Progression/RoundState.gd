class_name BattleRoundState
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][State][Rev: 2] Own the current faction round and its next boundary
## @GenChain: [Battle entry or handoff] -> (open the next faction round) -> [Round identity and progression point]
## @GenUnit: Return: Round identity, acting side and complete cycle number
## @Invariant: Authority: Faction round clock | LegalPath: Increment on faction Prepare | Never: Increment on a personal or inserted turn

enum Point { ROUND_PREPARE, TURNS, ROUND_FINISH, CYCLE_FINISH, HANDOFF, BATTLE_FINISHED }


static func initialize(table: Dictionary) -> void:
	table.merge({"round": 0, "round_id": "", "phase": "preparation", "advance_point": Point.ROUND_PREPARE})


static func begin_round(table: Dictionary) -> void:
	table["round"] += 1
	table["round_id"] = id_for(table, table["round"])
	table["phase"] = "player" if is_ally_round(table) else "enemy"
	table["advance_point"] = Point.TURNS


static func id_for(table: Dictionary, round_number: int) -> String:
	return "%s/round/%d" % [table["table_id"], round_number]


static func is_ally_round(table: Dictionary) -> bool:
	return int(table["round"]) % 2 == 1


static func side(table: Dictionary) -> String:
	return "ally" if is_ally_round(table) else "enemy"


static func cycle(table: Dictionary) -> int:
	return ceili(float(table["round"]) / 2.0)


static func finish_battle(table: Dictionary) -> void:
	table["phase"] = "finished"
	table["advance_point"] = Point.BATTLE_FINISHED
