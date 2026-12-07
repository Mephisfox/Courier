@tool
class_name Ctx_OpOpenings
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][Openings][Rev: 2] Project real openings into supported authoring choices for a verb and owner
## @GenChain: [Owner, verb and opening] -> (resolve the actual binding and its authored uses) -> [Inspector choices and Catalog constraints]
## @GenUnit: Return: Binding, authoring choices or compatible timings for an existing entry
## @Invariant: Authority: Authored use of an existing binding | LegalPath: Derive available inputs from its owning point | Never: Create a resolver or an ordering rule here

const NamedConditions := preload("res://10_Content/Battle/Definitions/OpConditions.gd")
const Delivery := BattleOperationSpec.Distribution
const LIMIT_IDENTITIES := ["cycle", "round", "turn", "action", "damage"]

## Default bindings need no entry: one recipient, one visit, fixed operands.
## Declare additional authoring choices only at the opening that supports their use.
const GROUP_HEAL := {"delivery": [Delivery.GROUP], "segments": true}
const AUTHORED_USES := {
	"deal_damage": {"on_cast": {"delivery": [Delivery.SPLASH, Delivery.GROUP, Delivery.BOUNCE], "segments": true}},
	"restore_health": {"on_cast": GROUP_HEAL, "energy_changed": GROUP_HEAL},
	"change_energy": {
		"health_lost": {"conditions": ["hostile_caster"], "delivery": [Delivery.GROUP], "amount_field": "actual_damage"},
		"energy_changed": {"amount_field": "actual_energy"},
		"round_ended": {"conditions": ["holder_side"]},
	},
	"change_charge": {"health_lost": {"conditions": ["holder_hp_below"]}},
	"modify_damage_taken": {"damage_mitigation": {"conditions": ["damage_from_applier"]}},
	"apply_power": {
		"on_cast": {"delivery": [Delivery.GROUP]},
		"hit_confirmed": {"conditions": ["requested_unit"]},
		"turn_started": {"conditions": ["actor_is"]},
	},
	"request_action": {"action_finished": {"conditions": ["skill_is"]}},
	"request_turn": {"turn_ended": {"conditions": ["regular_turn"]}},
}

static var FORMULAS: Dictionary:
	get:
		return {
			Resolve_Attack.OPENING.event: Resolve_Attack.OPENING,
			Hook_DamageTaken.DEFENSE.event: Hook_DamageTaken.DEFENSE,
			Hook_DamageTaken.MITIGATION.event: Hook_DamageTaken.MITIGATION,
			Resolve_Healing.OPENING.event: Resolve_Healing.OPENING,
			Hook_DamageAllocation.OPENING.event: Hook_DamageAllocation.OPENING,
		}


static func binding(timing: String, verb: String) -> Dictionary:
	if timing == "on_cast":
		var cast := Flow_CastOpenings.binding(verb)
		return {} if cast == null else {"implementation": cast, "spending": ["none"]}
	var formula: Dictionary = FORMULAS.get(timing, {})
	if not formula.is_empty():
		return formula.operations.get(verb, {})
	var point := Ctx_FactContractIndex.get_contract(timing)
	var effect: Script = point.get("operations", {}).get(verb)
	if effect == null:
		return {}
	return {"implementation": effect, "spending": Ctx_FactContractIndex.spending(point)}


static func timings(verb: String, owner: String, power: BattlePowerDefinition = null) -> PackedStringArray:
	var result := PackedStringArray()
	if owner != "power" and Flow_CastOpenings.binding(verb) != null:
		result.append("on_cast")
	if owner != "skill":
		var points := FORMULAS.values() + Ctx_FactContractIndex.CONTRACTS.values() + Flow_BoundaryFacts.CONTRACTS.values()
		for point: Dictionary in points:
			if point.operations.has(verb) and _owner_allows(point, power):
				result.append(point.event)
	return result


static func targets(timing: String) -> PackedStringArray:
	if timing == "on_cast":
		return PackedStringArray(["action.actor", "action.selected_target"])
	if FORMULAS.has(timing):
		return PackedStringArray([FORMULAS[timing].target])
	var point := Ctx_FactContractIndex.get_contract(timing)
	if point.is_empty():
		return PackedStringArray()
	var result := PackedStringArray(["power.holder", "power.source"])
	if Ctx_FactContractIndex.provides_identity(point, "action"):
		result.append_array(["action.actor", "action.selected_target"])
	for field: String in point.fields:
		var path := "event." + field
		if path in Ctx_ConditionEvaluator.UNIT_REFS:
			result.append(path)
	return result


static func _owner_allows(point: Dictionary, power: BattlePowerDefinition) -> bool:
	if power == null:
		return true
	if point.has("detached_participant"):
		return power.has_duration_clock()
	return point.get("combine", "") != "share" or power.mount_location != "action"


## form is the editor/load contract; binding remains the runtime implementation lookup.
static func form(verb: String, timing: String, owner: String, power: BattlePowerDefinition = null) -> Dictionary:
	var attached := binding(timing, verb)
	if attached.is_empty() or (owner == "skill" and timing != "on_cast") or (owner == "power" and timing == "on_cast"):
		return {}
	var formula: Dictionary = FORMULAS.get(timing, {})
	var implementation: Script = attached.implementation
	var operands := implementation.get_script_constant_map()
	var point := formula if not formula.is_empty() else Ctx_FactContractIndex.get_contract(timing)
	if not _owner_allows(point, power):
		return {}
	var kind := "cast" if timing == "on_cast" else "response"
	if not formula.is_empty():
		kind = "offer" if formula.combine == "share" else "formula"
	var use: Dictionary = AUTHORED_USES.get(verb, {}).get(timing, {})
	var fields: Array = point.get("fields", [])
	var condition_ids := PackedStringArray()
	if use.has("conditions"):
		var available := NamedConditions.choices(fields)
		for id: String in use.conditions:
			if id in available:
				condition_ids.append(id)
	var choices := {
		"form": kind, "scope": PackedStringArray(["field"]), "target": targets(timing),
		"implementation": implementation,
		"operand_ranges": operands.get("OPERAND_RANGES", {}), "operand_choices": operands.get("OPERAND_CHOICES", {}),
		"once_per": PackedStringArray(["none"]), "spend_when": PackedStringArray(attached.spending),
		"spend_max": power.max_layers if power != null else -1,
		"fields": fields, "conditions": not condition_ids.is_empty(), "condition_ids": condition_ids,
		"has_action": timing == "on_cast" or (kind == "response" and Ctx_FactContractIndex.provides_identity(point, "action")),
		"amount_from": PackedStringArray(["fixed"]), "distribution": [Delivery.NONE], "segments": false,
	}
	if kind == "response":
		var scopes := PackedStringArray(Ctx_FactContractIndex.scopes(point))
		if not point.fields.has("source"):
			scopes.erase("source")
		if str(point.target_field).is_empty():
			scopes.erase("target")
		choices.scope = scopes
		var limits := PackedStringArray(["none"])
		for identity: String in LIMIT_IDENTITIES:
			if Ctx_FactContractIndex.provides_identity(point, identity):
				limits.append(identity)
		choices.once_per = limits
	if use.has("amount_field") and use.amount_field in fields:
		choices.amount_from.append("event." + str(use.amount_field))
	if use.has("delivery"):
		for shape: int in use.delivery:
			if implementation.DISTRIBUTION == "series" or (implementation.DISTRIBUTION == "group" and shape == Delivery.GROUP):
				choices.distribution.append(shape)
		choices.segments = use.get("segments", false) and implementation.DISTRIBUTION == "series"
	return choices


static func compatible_timings(spec: BattleOperationSpec, owner: String, power: BattlePowerDefinition = null) -> PackedStringArray:
	var choices := PackedStringArray()
	for timing in timings(spec.op, owner, power):
		var candidate := form(spec.op, timing, owner, power)
		if field_error(spec, candidate, true).is_empty():
			choices.append(timing)
	return choices


## Validation never edits a stored value. A new editor entry may still need its initial target.
static func field_error(spec: BattleOperationSpec, choices: Dictionary, selecting_timing := false) -> String:
	if not is_instance_of(spec, choices.implementation.spec_type):
		return "script 与动词 %s 的解析器不匹配" % spec.op
	for key: String in ["scope", "target", "once_per", "spend_when"]:
		var value: String = spec.get(key)
		if selecting_timing and key == "target" and value.is_empty():
			continue
		# A departed instance has a fixed scope. Entering or leaving its opening
		# replaces that selector explicitly in the Inspector timing setter.
		if selecting_timing and key == "scope":
			if value == "field" and "expired_instance" in choices.scope:
				continue
			if value == "expired_instance" and "field" in choices.scope:
				continue
		if value not in choices[key]:
			return "%s = %s，可选 %s" % [key, value, ", ".join(choices[key])]
	if spec.spend_layers < 0 or (spec.spend_when == "none") != (spec.spend_layers == 0):
		return "spend_layers = %d 与 spend_when = %s 不匹配" % [spec.spend_layers, spec.spend_when]
	if choices.spend_max >= 0 and spec.spend_layers > choices.spend_max:
		return "spend_layers = %d 超过 max_layers = %d" % [spec.spend_layers, choices.spend_max]
	if not choices.conditions and not spec.conditions.is_empty():
		return "conditions：该用法没有开放条件"
	for index in spec.conditions.size():
		var condition := spec.conditions[index]
		var condition_error := NamedConditions.error(condition, choices.fields)
		if not condition_error.is_empty():
			return "conditions[%d]：%s" % [index + 1, condition_error]
		var id := NamedConditions.identify(condition)
		if id not in choices.condition_ids:
			return "conditions[%d]：该用法未开放 %s" % [index + 1, NamedConditions.label(id)]
	if spec.segments < 1 or (not choices.segments and spec.segments != 1):
		return "segments = %d 无效" % spec.segments
	if spec.distribution not in choices.distribution:
		return "distribution = %s 未开放" % spec.distribution
	if spec.bounce_count < 0 or (spec.distribution == Delivery.BOUNCE) != (spec.bounce_count > 0):
		return "bounce_count = %d 与 distribution 不匹配" % spec.bounce_count
	if spec is OpChangeEnergy:
		if spec.amount_from not in choices.amount_from:
			return "amount_from = %s，可选 %s" % [spec.amount_from, ", ".join(choices.amount_from)]
		if spec.amount_from != "fixed" and spec.amount != 0:
			return "amount = %d 与 amount_from = %s 冲突" % [spec.amount, spec.amount_from]
	if spec is OpApplyPower and choices.form != "cast" and spec.cast_placement != "after":
		return "cast_placement = %s 仅适用于 on_cast" % spec.cast_placement
	var power := spec.linked_resource() as BattlePowerDefinition
	if power != null and power.mount_location == "action" and not choices.has_action:
		return "power 引用了需要行动上下文的 Action Power"
	if spec is OpDealDamage and not spec.confirms_hit:
		return "confirms_hit = false 未开放，OpDealDamage 确认接触命中"
	if spec.distribution != Delivery.SPLASH:
		if (spec is OpDealDamage or spec is OpRestoreHealth) and spec.splash_power_percent != 0:
			return "splash_power_percent 仅适用于 Splash"
		if spec is OpDealDamage and spec.splash_pose_damage != 0:
			return "splash_pose_damage 仅适用于 Splash"
	return ""
