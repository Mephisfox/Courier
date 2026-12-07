@tool
class_name OpChangeEnergy
extends BattleOperationSpec
## @GenDomain: [10_Content][Combat][Definition][Rev: 1] Configure change_energy operands
## @GenChain: [Skill or mounted Power] -> (bind change_energy at its opening) -> [Effect resolution]
## @GenUnit: Return: Named inputs for change_energy
## @Invariant: Authority: Static change_energy parameters | LegalPath: Resolve through the owning battle rule | Never: Write battle state here

@export_storage var amount := 0
@export_storage var amount_from := "fixed"
var _previous_fixed_amount := 0


func _init() -> void:
	super("change_energy")


func effect_fields(view: InspectorForm, options: Dictionary) -> void:
	if options.amount_from.size() > 1 or amount_from not in options.amount_from:
		view.enum_field("amount_from", options.amount_from, amount_from)
	if amount_from == "fixed":
		view.field("amount", TYPE_INT)
	elif amount != 0:
		view.correct_number("amount", 0, amount)


func edit_operand(field: String, value: Variant) -> void:
	if field == "amount_from" and amount_from != value:
		if amount_from == "fixed":
			_previous_fixed_amount = amount
			amount = 0
		elif value == "fixed" and amount == 0:
			amount = _previous_fixed_amount
	super.edit_operand(field, value)


func operands() -> Dictionary:
	if amount_from == "fixed":
		return {"amount": amount}
	return {"amount": amount_from}
