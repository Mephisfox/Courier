class_name BattleResolution
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][Execution][Rev: 1] Expose the named settlement entries at progression boundaries
## @GenChain: [Session or Progression] -> (enter the specified production flow) -> [Settled candidate]
## @GenUnit: Return: Synchronous return after the affected rules
## @Invariant: Authority: External settlement entry points | LegalPath: Direct function calls | Never: Look up a named script or maintain a second order


static func opening(run: BattleCandidate) -> void:
	FlowManager_Boundaries.opening(run)


static func cast_skill(run: BattleCandidate) -> void:
	FlowManager_CastSkill.settle(run)


static func round_started(run: BattleCandidate, boundary: BD_Boundary) -> void:
	FlowManager_Boundaries.round_started(run, boundary)


static func round_ended(run: BattleCandidate, boundary: BD_Boundary) -> void:
	FlowManager_Boundaries.round_ended(run, boundary)


static func cycle_ended(run: BattleCandidate, boundary: BD_Boundary) -> void:
	FlowManager_Boundaries.cycle_ended(run, boundary)


static func turn_started(run: BattleCandidate, boundary: BD_Boundary) -> void:
	FlowManager_Boundaries.turn_started(run, boundary)


static func turn_ended(run: BattleCandidate, boundary: BD_Boundary) -> void:
	FlowManager_Boundaries.turn_ended(run, boundary)


static func unit_entered(run: BattleCandidate, boundary: BD_Boundary) -> void:
	FlowManager_Boundaries.unit_entered(run, boundary)
