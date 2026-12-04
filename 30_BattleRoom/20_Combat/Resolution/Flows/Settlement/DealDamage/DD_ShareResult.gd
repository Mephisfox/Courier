class_name DD_ShareResult
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][RecipientLoss][Rev: 2] Capture the actual recipient loss
## @GenChain: [Allocation, energy and life write] -> (capture result once) -> [Presentation and ECA]
## @GenUnit: Return: Frozen loss fields for one share
## @Invariant: Authority: Actual written life | LegalPath: Produce in the health writer | Never: Re-read a recipient after a nested response

var share: DD_Share
var energy: EC_ActualChange
var fields: Dictionary

func _init(allocation: DD_Share, debit: EC_ActualChange, actual: Dictionary) -> void:
	share = allocation
	energy = debit
	fields = actual
	fields.make_read_only()
