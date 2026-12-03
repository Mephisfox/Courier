class_name Progress_FinishBattle
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][Progress_FinishBattle][Rev: 3] Determine and record the local battle result
## @GenChain: [Candidate after an action chain or boundary] -> (evaluate surviving sides and replacement) -> [Stable battle result or continued combat]
## @GenUnit: Return: Whether the candidate is terminal, with winner fact when newly decided
## @Invariant: Authority: Local battle winner and terminal fact | LegalPath: Evaluate after in-scope effects settle or accept the last chance decision | Never: Skip the last choice while the reserve is available

const STAGE := "result"


static func run_if_decided(run: BattleCandidate) -> bool:
	var table := run.table
	if table["phase"] == "finished":
		return true
	if BattleFormation.living(table, "enemy").is_empty():
		_finish(run, "ally")
		return true
	if table["reserve"].is_empty() and BattleFormation.living(table, "ally").is_empty():
		_finish(run, "enemy")
		return true
	return false


static func accept_defeat(run: BattleCandidate) -> void:
	_finish(run, "enemy")


static func _finish(run: BattleCandidate, winner: String) -> void:
	run.table["winner"] = winner
	BattleRoundState.finish_battle(run.table)
	run.add_fact({"kind": "finish", "winner": winner}, STAGE)
	run.record(STAGE, "battle_finished", {"winner": winner})
