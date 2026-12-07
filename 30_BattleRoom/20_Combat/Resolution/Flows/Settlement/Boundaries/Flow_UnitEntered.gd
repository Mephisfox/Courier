class_name Flow_UnitEntered
extends EX_Frame
## @GenDomain: [30_BattleRoom][Combat][EntryBoundary][Rev: 1] Settle a unit entry and its due derived actions
## @GenChain: [Replacement already seated] -> (await entry responses, then due casts) -> [Resume the original progression]
## @GenUnit: Return: Completed entry
## @Invariant: Authority: Entry response and derived delivery order | LegalPath: Finish entry children before returning | Never: Schedule the replacement turn

var run: BattleCandidate
var boundary: BD_Boundary


static func task(candidate: BattleCandidate, entered: BD_Boundary) -> EX_Frame:
	var unit_entry := Flow_UnitEntered.new()
	unit_entry.run = candidate
	unit_entry.boundary = entered
	return unit_entry.start(&"unit_entered", unit_entry._respond)


func _respond() -> void:
	call_child(FlowManager_Boundaries.response(run, boundary), _follow_ups)


func _follow_ups() -> void:
	call_child(FlowManager_DerivedActions.task(run), finish)
