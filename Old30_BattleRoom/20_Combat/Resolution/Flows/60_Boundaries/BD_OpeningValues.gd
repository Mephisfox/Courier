class_name BD_OpeningValues
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][Boundary][Rev: 1] Bind the prepared resource adjustments for one party member
## @GenChain: [Validated entry modifiers] -> (identify recipient and independent deltas) -> [Opening resource writes]
## @GenUnit: Return: Two signed starting adjustments
## @Invariant: Authority: Opening inputs | LegalPath: Take deltas from the prepared party | Never: Apply live resource consequences


var recipient: String
var energy_delta: int
var charge_delta: int
var authored: Dictionary


func _init(holder: String, values: Dictionary) -> void:
	recipient = holder
	energy_delta = values.get("opening_energy_delta", 0)
	charge_delta = values.get("opening_charge_delta", 0)
	authored = values.duplicate()
	authored.make_read_only()
