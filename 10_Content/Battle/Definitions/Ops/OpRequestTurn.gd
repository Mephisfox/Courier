@tool
class_name OpRequestTurn
extends BattleOperationSpec
## @GenDomain: [10_Content][Combat][Definition][Rev: 1] Configure request_turn operands
## @GenChain: [Skill or mounted Power] -> (bind request_turn at its opening) -> [Effect resolution]
## @GenUnit: Return: Named inputs for request_turn
## @Invariant: Authority: Static request_turn parameters | LegalPath: Resolve through the owning battle rule | Never: Write battle state here


func _init() -> void:
	super("request_turn")
