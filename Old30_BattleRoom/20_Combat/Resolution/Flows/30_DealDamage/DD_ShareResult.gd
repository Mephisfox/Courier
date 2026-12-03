class_name DD_ShareResult
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][RecipientLoss][Rev: 1] Capture the actual recipient loss and Power sources affected by the formula
## @GenChain: [Allocation, energy and life write] -> (capture result once) -> [Cost settlement, presentation and ECA]
## @GenUnit: Return: Frozen loss fields and adopted instances for one share
## @Invariant: Authority: Actual written life | LegalPath: Produce in the health writer | Never: Re-read a recipient after a nested response

var share: DD_Share
var energy: EC_ActualChange
var fields: Dictionary
var survival: Dictionary
var uses: Array[Dictionary]

func _init(allocation: DD_Share, debit: EC_ActualChange, actual: Dictionary,
		survival_offer: Dictionary, adopted: Array[Dictionary]) -> void:
	share = allocation
	energy = debit
	fields = actual
	fields.make_read_only()
	survival = survival_offer
	uses = adopted
