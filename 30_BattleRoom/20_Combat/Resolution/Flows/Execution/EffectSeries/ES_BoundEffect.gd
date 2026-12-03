class_name ES_BoundEffect
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][OperationInput][Rev: 1] Carry one skill or Power operation's bound operands to its issuing Flow
## @GenChain: [Operation, issuing identity and admitted selectors] -> (retain bound operands and source) -> [Execution across one or more visits]
## @GenUnit: Return: Operands valid for this invocation
## @Invariant: Authority: Bound source and target | LegalPath: Read the current caller's named operands | Never: Cache affected units or pre-sample future targets

var spec: BattleOperationSpec
var implementation: Script
var source: String
var target: String
var stage: String
var origin: Dictionary
var amount: int
var skip_reason := ""


func _init(operation: BattleOperationSpec, issuer: String, primary: String, point: String, cause: Dictionary) -> void:
	spec = operation
	source = issuer
	target = primary
	stage = point
	origin = cause


func visits_units() -> bool:
	return implementation != null and implementation.VISITS_UNITS
