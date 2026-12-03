class_name BattleResultDelivery
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][Delivery][Rev: 1] Submit one finished battle to World and retain its feedback
## @GenChain: [Battle location and published winner] -> (retain result and call World on each eligible attempt) -> [Accepted or retryable delivery]
## @GenUnit: Return: Result and save feedback | SafeOverflow: Retry the same BattleResult
## @Invariant: Authority: Room result delivery | LegalPath: Form a single result and submit until World accepts it | Never: Submit a running battle or submit again after acceptance

var result: BattleResult
var accepted := false
var feedback := ""

var _location_id: String
var _commit_result: Callable


func _init(location_id: String, commit_result: Callable) -> void:
	_location_id = location_id
	_commit_result = commit_result


func prepare(winner: String) -> void:
	if result == null:
		result = BattleResult.new(_location_id, winner)


func submit() -> void:
	if result == null or accepted:
		return
	feedback = _commit_result.call(result)
	accepted = feedback.is_empty()
	if accepted:
		feedback = "通关记录已确认。" if result.winner == "ally" else "本场未通关。"
