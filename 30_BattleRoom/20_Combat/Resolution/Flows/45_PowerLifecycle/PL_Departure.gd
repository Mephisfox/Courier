class_name PL_Departure
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][Receipt][Rev: 1] Capture an expired mount before expiry responses
## @GenChain: [Duration write] -> (retain detached mount, clock and terminal duration) -> [Expiry fact]
## @GenUnit: Return: Detached expiry fields
## @Invariant: Authority: Exact departed instance | LegalPath: Copy from the removal write | Never: Look up the departed mount by holder

var before: Dictionary
var remaining_duration: int


func _init(previous: Dictionary, remaining: int) -> void:
	before = previous
	remaining_duration = remaining


func fields() -> Dictionary:
	var fact := BattlePowerInstance.change_fact(before, {})
	fact.erase("kind")
	fact.clock = before.duration_clock
	fact.departure_changes = {"remaining_duration": remaining_duration}
	return fact
