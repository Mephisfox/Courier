class_name PL_CountChange
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][Receipt][Rev: 1] Retain one Power count modification
## @GenChain: [Exact mount and requested delta] -> (capture before, after and maximum) -> [Effect audit]
## @GenUnit: Return: Clamped count result or stale identity reason
## @Invariant: Authority: Counter receipt | LegalPath: Report the values actually used | Never: Read a refreshed mount

var before: int
var after: int
var maximum: int
var reason: String


func _init(previous: int, current: int, limit: int, explanation := "") -> void:
	before = previous
	after = current
	maximum = limit
	reason = explanation


func fields() -> Dictionary:
	if not reason.is_empty():
		return {"reason": reason}
	var reads := {"power.count": before, "max_count": maximum}
	if after == before:
		return {"outcome": "unchanged", "reads": reads}
	return {"outcome": "write", "reads": reads, "changes": {"power.count": {"before": before, "after": after}}}
