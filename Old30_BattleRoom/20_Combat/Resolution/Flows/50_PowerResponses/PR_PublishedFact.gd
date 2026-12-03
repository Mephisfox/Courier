class_name PR_PublishedFact
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][Fact][Rev: 1] Carry one recorded fact and its producer declaration to synchronous responses
## @GenChain: [Fact owner and recorder] -> (pair frozen fields with that declaration) -> [Response admission]
## @GenUnit: Return: Published observation
## @Invariant: Authority: One published fact | LegalPath: Read actual committed-to-candidate fields | Never: Dispatch an effect


var contract: Dictionary
var fields: Dictionary


func _init(declaration: Dictionary, published: Dictionary) -> void:
	contract = declaration
	fields = published
