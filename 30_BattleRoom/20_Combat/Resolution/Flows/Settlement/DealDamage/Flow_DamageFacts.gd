class_name Flow_DamageFacts
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][DamageFacts][Rev: 1] Declare hit openings and record each unit of actual delivery
## @GenChain: [Settled identity and committed writes] -> (record contact, actual losses, defeats and whole-hit total) -> [Immutable Power response inputs]
## @GenUnit: Return: Published facts with provenance and presentation values
## @Invariant: Authority: Hit fact semantics | LegalPath: Use recorded receipts and preserve their causal identities | Never: Dispatch a response or infer earlier loss from later HP

const IDENTITIES := {"required": ["round", "cycle", "damage"], "conditional": ["turn", "action"]}
const RECIPIENT_FIELDS := DD_HitIdentity.REQUEST_FIELDS + DD_Share.EVENT_FIELDS + DD_Share.RESULT_FIELDS
const RECIPIENT_SCOPES := ["source", "target", "field", "field_and_reserve"]
static var HIT_CONFIRMED: Dictionary:
	get:
		return {
			"event": "hit_confirmed", "stage": "hit_confirmed", "target_field": "requested_target",
			"fields": DD_HitIdentity.REQUEST_FIELDS, "delivery_unit": "contact_damage",
			"scopes": RECIPIENT_SCOPES, "operations": {"apply_power": OpEffect_ApplyPower}, "identities": IDENTITIES,
		}
static var HEALTH_LOST: Dictionary:
	get:
		return {
			"event": "health_lost", "stage": "after_damage", "target_field": "recipient",
			"fields": RECIPIENT_FIELDS, "delivery_unit": "recipient_hp_loss", "scopes": RECIPIENT_SCOPES,
			"operations": {"change_energy": OpEffect_ChangeEnergy, "request_action": OpEffect_RequestAction, "apply_power": OpEffect_ApplyPower, "restore_health": OpEffect_RestoreHealth, "deal_damage": OpEffect_DealDamage, "change_charge": OpEffect_ChangeCharge}, "identities": IDENTITIES,
		}
static var UNIT_DEFEATED: Dictionary:
	get:
		return {
			"event": "unit_defeated", "stage": "unit_defeated", "target_field": "defeated_unit",
			"fields": RECIPIENT_FIELDS + ["defeated_unit"], "delivery_unit": "defeat", "scopes": RECIPIENT_SCOPES,
			"operations": {"request_action": OpEffect_RequestAction}, "identities": IDENTITIES,
		}
static var DAMAGE_FINISHED: Dictionary:
	get:
		return {
			"event": "damage_finished", "stage": "damage_finish", "target_field": "",
			"fields": DD_HitIdentity.REQUEST_FIELDS + ["shares", "share_count", "actual_damage", "actual_pose_damage"],
			"delivery_unit": "damage", "scopes": ["source", "field", "field_and_reserve"],
			"operations": {"change_energy": OpEffect_ChangeEnergy, "request_action": OpEffect_RequestAction, "apply_power": OpEffect_ApplyPower, "restore_health": OpEffect_RestoreHealth, "deal_damage": OpEffect_DealDamage}, "identities": IDENTITIES,
		}

static func contact(run: BattleCandidate, damage: DD_HitIdentity) -> PR_PublishedFact:
	if not damage.request.confirms_hit:
		return null
	return Ctx_FactRecorder.publish(run, HIT_CONFIRMED, damage.request_fields())

static func record_hit(run: BattleCandidate, result: DD_ShareResult) -> void:
	var fields := result.fields
	run.add_fact(fields.merged({"kind": "hit", "hit": fields.index}), "damage_applied")

static func health_lost(run: BattleCandidate, result: DD_ShareResult) -> PR_PublishedFact:
	if result.fields.actual_damage <= 0:
		return null
	return Ctx_FactRecorder.publish(run, HEALTH_LOST, result.fields)

static func defeats(losses: Array[DD_ShareResult]) -> Array[Dictionary]:
	var defeated: Array[Dictionary] = []
	for loss in losses:
		if loss.fields.defeated:
			defeated.append(loss.fields.merged({"defeated_unit": loss.share.recipient}))
	return defeated

static func whole(damage: DD_HitIdentity, losses: Array[DD_ShareResult]) -> Dictionary:
	var shares: Array[Dictionary] = []
	var total_hp := 0
	var total_energy := 0
	for loss in losses:
		shares.append(loss.fields)
		total_hp += int(loss.fields.actual_damage)
		total_energy += int(loss.fields.actual_pose_damage)
	return damage.request_fields().merged({"shares": shares, "share_count": shares.size(),
		"actual_damage": total_hp, "actual_pose_damage": total_energy})

static func finish(run: BattleCandidate, total: Dictionary, defeated: Array[Dictionary]) -> void:
	run.record("damage_finish", "damage_finished", total)
	if defeated.any(func(loss: Dictionary) -> bool: return loss.recipient_side == "enemy"):
		var formation := {"kind": "formation_changed", "enemy_seats": BattleFormation.living(run.table, "enemy")}
		run.add_fact(formation, "damage_finish")
		run.record("damage_finish", "formation_changed", formation)
