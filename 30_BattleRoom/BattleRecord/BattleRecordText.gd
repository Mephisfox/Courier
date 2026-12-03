class_name BattleRecordText
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][DiagnosticText][Rev: 2] Name recorded actions, facts and reads for the combat transcript
## @GenChain: [Recorded fields and published names] -> (describe actions, counter changes and settlement reads) -> [Human-readable row]
## @GenUnit: Return: Summary or expandable source fields
## @Invariant: Authority: Diagnostic wording | LegalPath: Describe supplied values | Never: Recalculate combat


const PHASE_LABELS := {"entry": "进场", "combat": "战斗中", "exit": "退场"}
const STATUS_LABELS := {"committed": "已提交", "reserved": "已预约", "rejected": "已拒绝", "rolled_back": "已回滚"}
const DISTRIBUTION_LABELS := {"NONE": "无", "SPLASH": "扩散", "GROUP": "群体", "BOUNCE": "弹射"}
const STAGE_LABELS := {
	"loaded_configuration": "装入定义",
	"round_preparation": "阵营回合准备", "turn_handoff": "行动窗口",
	"round_end": "阵营回合结清", "turn_preparation": "个人回合准备", "turn_end": "个人回合结清",
	"cycle_preparation": "敌我周期开始", "cycle_end": "敌我周期结清",
	"ultimate_insertion": "大招插入回合", "ultimate_counter": "大招计数",
	"enemy_action_selection": "敌方选招", "action_validation": "行动校验",
	"action_start": "付费并开始", "action_effect": "执行行动效果",
	"action_finish": "行动结束", "derived_actions": "额外行动调度",
	"damage_request": "建立伤害请求", "hit_confirmed": "确认命中",
	"damage_inputs": "准备伤害输入", "damage_allocation": "分摊基础伤害",
	"energy_damage_applied": "写入实际精力损失",
	"damage_formula_inputs": "读取伤害公式输入", "damage_calculation": "计算待扣伤害",
	"damage_applied": "写入伤害结果", "after_damage": "交付实际失血", "unit_defeated": "交付阵亡事实",
	"energy_changed": "交付实际精力变化", "health_restored": "交付实际受疗", "power_expiry": "交付 Power 到期",
	"damage_survival": "裁决免死贡献", "resolution_limit": "求解终止保护",
	"damage_finish": "整笔伤害结清", "battle_preparation": "战斗准备",
	"command_prepare": "指令准备", "command_finish": "指令结清",
	"replacement": "补位",
	"target_confirmation": "目标选择", "command_rejection": "拒绝指令", "publication": "发布台面",
	"playback": "演出交接", "result": "本局结果",
	"turn_effects": "回合效果交接",
}
const RECORD_LABELS := {
	"participants": "确定参战单位", "round_started": "阵营回合开始", "round_finished": "阵营回合结束",
	"turn_started": "个人回合开始", "turn_finished": "个人回合结束",
	"turn_energy_recovery": "个人回合精力恢复",
	"enemy_budget_published": "发布下轮敌方耗精上限", "enemy_budget_spent": "记账敌方常规招耗精",
	"turn_scheduled": "发放个人回合",
	"opening_modifier": "应用进场修正", "enemy_skipped": "跳过敌方行动",
	"window_opened": "开放行动窗口", "replacement_reserved": "预约补位", "replacement_rejected": "补位预约未执行",
	"reserve_entered": "替补入场", "replacement_resumed": "补位后恢复推进", "battle_finished": "局内终局",
	"ultimate_checked": "复核大招", "ultimate_reserved": "预约大招", "ultimate_rejected": "预约未兑现",
	"ultimate_inserted": "大招插入", "ultimate_resumed": "大招后恢复推进",
	"playback_opened": "开放演出窗口", "playback_consumed": "关闭演出窗口",
	"damage_inputs_prepared": "攻击侧与援护贡献", "damage_formula_inputs": "承伤者公式输入",
	"damage_calculated": "公式结果与待扣生命",
	"power_changed": "Power 变化",
	"damage_written": "写入实际伤害",
	"energy_damage_written": "扣减精力与增加充能",
	"power_action_marked": "登记 Power 生效的行动", "power_use_consumed": "消耗 Power 次数",
	"power_duration": "更新 Power 持续时间", "power_trigger_marked": "记录 Power 触发身份",
	"damage_allocation_base": "读取分摊前基础量", "damage_share_allocated": "分配份额与消耗层数",
	"damage_share_rejected": "拒绝分摊贡献", "damage_finished": "交回单笔伤害",
	"starting_power_attached": "开局挂载 Power", "skill_effect_started": "读取技能效果",
	"effect_target": "效果分发", "survival_adopted": "采用免死贡献",
	"resolution_limit": "超出结算上限", "effect_splash_neighbors": "读取扩散邻位",
	"formation_changed": "敌方靠拢", "damage_requested": "发出单笔伤害",
	"action_power_attached": "挂载行动 Power",
	"action_power_cleared": "清理行动 Power", "candidate_opened": "打开候选局面", "candidate_ready": "稳定候选局面",
	"action_request_enqueued": "派生行动请求入队", "turn_damage_request_enqueued": "回合伤害请求入队",
	"action_request_taken": "取出派生行动请求", "turn_damage_batch_taken": "取出回合伤害批次",
	"damage_request_skipped": "跳过伤害请求",
}



const OUTCOMES := {"write": "即时写入", "settled": "同步结清", "request": "提交请求",
	"skipped": "跳过", "unchanged": "零变更"}
const REASONS := {"trigger_limit_reached": "已达触发次数上限", "trigger_scope_unavailable": "当前上下文缺少限次身份",
	"not_enough_resources": "资源不足", "actor_defeated": "施放者已阵亡"}
const FACTS := {"action_started": "行动开始", "action_finished": "施放结束", "hit_confirmed": "确认命中",
	"damage_finished": "本笔伤害结清", "unit_defeated": "阵亡", "unit_entered": "替补入场",
	"round_started": "阵营回合开始", "round_ended": "阵营回合结束", "turn_started": "个人回合开始",
	"turn_ended": "个人回合结束", "cycle_started": "周期开始", "cycle_ended": "周期结束",
	"formation_changed": "站位变化", "hit": "命中写入", "resources": "资源写入", "power_changed": "Power 变化"}


static func fact_title(fact: Dictionary, names: Dictionary) -> String:
	var target := str(fact.get("recipient", fact.get("target", "")))
	var unit := str(names.get(target, target))
	match fact.get("kind", ""):
		"ultimate_counter_changed":
			var state := "就绪" if fact.remaining == 0 else ("复位" if fact.before == 0 else "计数")
			return "%s · 大招%s %d → %d" % [unit, state, fact.before, fact.remaining]
		"turn_finished":
			return "%s · 个人回合完成" % names.get(fact.actor, fact.actor)
		"energy_changed":
			var change := "%s精力 %d → %d" % [unit, fact.energy_before, fact.energy]
			if fact.has("charge_before") and fact.has("charge") and fact.charge_before != fact.charge:
				change += "，充能 %d → %d" % [fact.charge_before, fact.charge]
			return change
		"health_lost":
			if not fact.has("hp") or not fact.has("actual_damage"):
				return unit + "失血"
			return "%s失血 %d，剩余生命 %d" % [unit, fact.actual_damage, fact.hp]
		"health_restored":
			return "%s回复生命 %d" % [unit, fact.actual_healing]
	return FACTS.get(fact.get("kind", ""), fact.get("kind", ""))


static func trace_title(row: Dictionary, fact: Dictionary, names: Dictionary) -> String:
	var kind: String = row.kind
	var data: Dictionary = row.details
	var origin: Dictionary = row.get("operation_source", {})
	match kind:
		"ultimate_counter_changed":
			return fact_title(data, names)
		"effect_target":
			var target := str(data.get("requested_target", data.get("target", "")))
			if origin.get("kind") == "reaction":
				return "%s · %s → %s" % [origin.get("reaction_name", "同步响应"), data.get("operation", ""), names.get(target, target)]
			var text := "第 %s 段 · 第 %s 个目标 · %s" % [data.segment, data.target_index, names.get(target, target)]
			return text + (" · 目标已失效" if data.get("reason") == "target_unavailable" else "")
		"event":
			return "#%d  %s" % [fact.fact_sequence, fact_title(fact, names)] if not fact.is_empty() else str(row.event)
		"reaction_conditions", "reaction_ineligible":
			var reason := str(data.get("reason", ""))
			var outcome := "条件通过" if data.get("passed", false) else "条件未通过"
			if kind == "reaction_ineligible":
				outcome = REASONS.get(reason, reason)
			return "%s · %s" % [data.get("reaction_name", data.get("reaction_id", "")), outcome]
		"operation":
			return "%s · %s" % [data.get("operation", ""), OUTCOMES.get(data.get("outcome"), data.get("outcome", ""))]
		"request_checked":
			return "请求复核通过" if data.get("accepted") else "请求复核拒绝 · %s" % data.get("reason", "")
		"skill_effect_started":
			return "效果 %s · %s" % [data.get("effect_index", ""), data.get("operation", "")]
		"action_started":
			var action: Dictionary = data.get("action", {})
			return "%s 施放「%s」" % [names.get(action.get("source", ""), action.get("source", "")), action.get("name", action.get("skill", ""))]
		"ultimate_reserved", "replacement_reserved", "ultimate_inserted", "reserve_entered":
			var request: Dictionary = data.get("request", {})
			var actor := str(data.get("entered_unit", data.get("actor", request.get("actor", request.get("fallen_unit", "")))))
			return ("%s %s" % [names.get(actor, actor), RECORD_LABELS[kind]]).strip_edges()
		"ultimate_resumed", "replacement_resumed":
			var turn := str(data.get("resume_turn_id", ""))
			return "恢复个人回合 %s" % turn.get_file() if not turn.is_empty() else "恢复战斗推进"
		"power_trigger_marked":
			var scope := str(data.get("once_per", ""))
			return "%s · 登记触发（%s）" % [data.get("reaction_name", "响应"), {"action": "本次行动", "damage": "本笔伤害"}.get(scope, scope)]
		"power_use_consumed":
			return "消耗 Power 次数 · %s" % data.get("power_id", origin.get("power_id", ""))
		"round_started":
			return "我方阵营轮开始" if data.get("side") == "ally" else "敌方阵营轮开始"
		"battle_finished":
			return "战斗胜利" if data.get("winner") == "ally" else "战斗结束"
		"turn_started", "turn_ended":
			var actor := str(data.get("actor", ""))
			return "%s · %s" % [names.get(actor, actor), FACTS.get(kind, kind)]
	return RECORD_LABELS.get(kind, STAGE_LABELS.get(row.get("stage", ""), kind))


static func detail(row: Dictionary, fact: Dictionary) -> String:
	var stage := str(row.get("stage", row.get("point", "")))
	var text := "%s\n%s" % [STAGE_LABELS.get(stage, stage), JSON.stringify(row, "  ", false, true)]
	if not fact.is_empty():
		text += "\n已发布事实 %s\n%s" % [fact.fact_sequence, JSON.stringify(fact, "  ", false, true)]
	return text
