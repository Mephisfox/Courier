class_name DD_PaidShare
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][DamageReceipt][Rev: 1] Hand life settlement an allocation whose entire debit batch completed
## @GenChain: [Per-share receipts] -> (close all debits for the hit) -> [One life input per participating share]
## @GenUnit: Return: The share's debit and its recipient's remaining energy after all debits
## @Invariant: Authority: Post-debit life input | LegalPath: Produce at the complete batch boundary | Never: Re-read live energy after a response

var share: DD_Share
var debit: EC_ActualChange
var energy_after_all: int


func _init(allocation: DD_Share, actual: EC_ActualChange, remaining_energy: int) -> void:
	share = allocation
	debit = actual
	energy_after_all = remaining_energy
