class_name BattleRecordText
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][DiagnosticText][Rev: 3] Name recorded actions, facts and execution handoffs for the combat transcript
## @GenChain: [Recorded fields and published names] -> (describe actions, actual continuations and settlement reads) -> [Human-readable row]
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
	"turn_insertion": "插入回合", "ultimate_counter": "插入计数",
	"enemy_action_selection": "敌方选招", "action_validation": "行动校验",
	"action_start": "付费并开始", "action_effect": "执行行动效果",
	"action_finish": "行动结束", "derived_actions": "额外行动调度",
	"damage_request": "建立伤害请求", "hit_confirmed": "确认命中",
	"damage_inputs": "准备伤害输入", "damage_allocation": "分摊基础伤害",
	"energy_damage_applied": "写入实际精力损失",
	"damage_formula_inputs": "读取伤害公式输入", "damage_calculation": "计算待扣伤害",
	"damage_applied": "写入伤害结果", "after_damage": "交付实际失血", "unit_defeated": "交付阵亡事实",
	"energy_changed": "交付实际精力变化", "health_restored": "交付实际受疗", "power_expiry": "交付 Power 到期",
	"resolution_limit": "求解终止保护",
	"damage_finish": "整笔伤害结清", "battle_preparation": "战斗准备",
	"command_prepare": "指令准备", "command_finish": "指令结清",
	"execution": "执行交接",
	"replacement": "补位",
	"target_confirmation": "目标选择", "command_rejection": "拒绝指令", "publication": "发布台面",
	"playback": "演出交接", "result": "本局结果",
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
	"insertion_checked": "复核插入资格", "insertion_reserved": "预约插入回合", "insertion_rejected": "预约未兑现",
	"insertion_charge_paid": "支付入场充能", "insertion_no_action": "插入回合无可用行动",
	"insertion_inserted": "开始插入回合", "insertion_resumed": "插入后恢复推进",
	"playback_opened": "开放演出窗口", "playback_consumed": "关闭演出窗口",
	"damage_inputs_prepared": "攻击读数与基础伤害", "damage_formula_inputs": "承伤者公式输入",
	"damage_calculated": "公式结果与待扣生命",
	"power_changed": "Power 变化",
	"damage_written": "写入实际伤害",
	"energy_damage_written": "扣减精力与增加充能",
	"power_use_consumed": "消耗 Power 次数",
	"power_duration": "更新 Power 持续时间", "power_trigger_marked": "记录 Power 触发身份",
	"damage_allocation_base": "分摊基础量与援护提议", "damage_share_allocated": "分配伤害份额",
	"damage_share_rejected": "拒绝分摊贡献", "damage_finished": "交回单笔伤害",
	"starting_power_attached": "开局挂载 Power", "skill_effect_started": "读取技能效果",
	"effect_target": "效果分发",
	"resolution_limit": "超出结算上限", "effect_splash_neighbors": "读取扩散邻位",
	"formation_changed": "敌方靠拢", "damage_requested": "发出单笔伤害",
	"action_power_attached": "挂载行动 Power",
	"action_power_cleared": "清理行动 Power", "candidate_opened": "打开候选局面", "candidate_ready": "稳定候选局面",
	"action_request_enqueued": "派生行动请求入队", "action_request_taken": "取出派生行动请求",
	"damage_request_skipped": "跳过伤害请求",
}



const OUTCOMES := {"write": "即时写入", "settled": "同步结清", "request": "提交请求",
	"skipped": "跳过", "unchanged": "零变更"}
const REASONS := {"trigger_limit_reached": "已达触发次数上限", "trigger_scope_unavailable": "当前上下文缺少限次身份",
	"not_enough_resources": "精力不足", "missing_power_cost": "缺少本人施加的费用 Power",
	"target_ineligible": "没有合法目标", "no_legal_action": "没有可用技能", "actor_defeated": "施放者已阵亡"}
const FACTS := {"action_started": "行动开始", "action_finished": "施放结束", "hit_confirmed": "确认命中",
	"damage_finished": "本笔伤害结清", "unit_defeated": "阵亡", "unit_entered": "替补入场",
	"round_started": "阵营回合开始", "round_ended": "阵营回合结束", "turn_started": "个人回合开始",
	"turn_ended": "个人回合结束", "cycle_started": "周期开始", "cycle_ended": "周期结束",
	"formation_changed": "站位变化", "hit": "命中写入", "resources": "资源写入", "power_changed": "Power 变化"}


const ROUTE_TASK_NAMES := {
	"opening": "开场结算", "round_prepare": "阵营轮准备", "round_ended": "阵营轮结清",
	"cycle_ended": "周期结清", "turn_started": "个人回合准备", "turn_ended": "个人回合结清",
	"unit_entered": "补位入场", "cast_skill": "施放", "cast_body": "施放主体", "effect_series": "效果分发",
	"deal_damage": "本击", "change_energy": "精力变化", "restore_health": "治疗", "change_charge": "充能变化",
	"power_response": "事实响应", "apply_power": "挂载 Power", "follow_ups": "派生施放",
	"starting_powers": "起始 Power", "power_clock": "Power 计时",
	"request_action": "派生行动请求", "request_turn": "追加回合请求",
}
const ROUTE_STEP_NAMES := {
	"pay": "支付费用", "energy_paid": "收取支付回执", "start_action": "开放行动开始",
	"cast_body": "进入施放主体", "open_finish": "开放行动完成", "close_action": "结束行动",
	"finish_cast": "结束施放", "next_slot": "进入下一施放槽", "next_effect": "继续效果",
	"begin": "开始分发", "next_segment": "继续下一段", "next_visit": "继续访问目标",
	"visit_settled": "收取效果回执", "_contact": "确认命中", "_allocate": "分配伤害",
	"_next_debit": "继续扣精", "_receive_debit": "收取扣精回执", "_settle_life": "裁决生命损失",
	"_freeze_shares": "冻结份额事实", "_next_fact": "继续交付事实", "_whole_hit": "开放整击完成",
	"_complete_hit": "结束本击", "_write": "写入资源", "_restore": "结算治疗",
	"open_fact": "接收事实", "next_participant": "继续复核参与者", "response_settled": "收取响应回执",
	"_take_next": "继续复核派生请求", "_prepare_clock": "结算 Prepare 计时", "_start_cycle": "开始周期",
	"_start_round": "开始阵营轮", "_prepare_follow_ups": "兑现 Prepare 派生",
	"_publish_budget": "发布预算", "_finish_response": "开放边界结束",
	"_finish_clock": "结算边界计时", "_finish_follow_ups": "兑现边界派生",
	"_complete": "结清本笔", "_perform_leaf": "执行单步",
	"_respond": "交付边界事实", "_tick": "结算边界计时", "_recover": "回合回精",
	"_record_recovery": "收取回合回精回执", "_follow_ups": "兑现边界派生",
	"_install_starting_powers": "挂载起始 Power", "_apply_values": "应用开场调整",
	"_capture_mounts": "确定起始挂载", "_install_next": "挂载下一项",
	"_record_install": "收取挂载回执", "_tick_next": "继续计时", "finish": "完成当前任务",
}


static func fact_title(fact: Dictionary, names: Dictionary) -> String:
	var target := str(fact.get("recipient", fact.get("target", "")))
	var unit := str(names.get(target, target))
	match fact.get("kind", ""):
		"power_changed", "power_expired":
			var before: Dictionary = fact.get("before", {})
			var after: Dictionary = fact.get("after", {})
			var instance := before if after.is_empty() else after
			var power := str(instance.get("display_name", instance.get("definition", "")))
			if fact.get("reason") == "skill_cost":
				return "%s施放「%s」消耗「%s」" % [unit, fact.get("skill_name", fact.get("skill", "")), power]
			if fact.kind == "power_expired":
				return "%s的「%s」到期" % [unit, power]
			if before.is_empty():
				return "%s获得「%s」" % [unit, power]
			return "%s · %s变化" % [unit, power]
		"ultimate_counter_changed":
			var state := "就绪" if fact.remaining == 0 else ("复位" if fact.before == 0 else "计数")
			return "%s · 插入%s %d → %d" % [unit, state, fact.before, fact.remaining]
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
		"power_changed":
			return fact_title(data, names)
		"insertion_no_action":
			var reason := str(data.get("reason", ""))
			return "%s · %s" % [RECORD_LABELS[kind], REASONS.get(reason, reason)] if not reason.is_empty() else RECORD_LABELS[kind]
		"insertion_charge_paid":
			return "%s 入场 · 充能 %d → %d" % [names.get(data.actor, data.actor), data.before, data.after]
		"effect_target":
			var target := str(data.get("requested_target", data.get("target", "")))
			if origin.get("kind") == "reaction":
				return "%s → %s" % [origin.get("reaction_name", data.get("operation", "")), names.get(target, target)]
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
		"request_checked", "action_checked":
			var label := "请求复核" if kind == "request_checked" else "行动校验"
			var reason := str(data.get("reason", ""))
			return label + "通过" if data.get("accepted") else "%s拒绝 · %s" % [label, REASONS.get(reason, reason)]
		"skill_effect_started":
			return "效果 %s · %s" % [data.get("effect_index", ""), data.get("operation", "")]
		"action_started":
			var action: Dictionary = data.get("action", {})
			return "%s 施放「%s」" % [names.get(action.get("source", ""), action.get("source", "")), action.get("name", action.get("skill", ""))]
		"insertion_reserved", "replacement_reserved", "insertion_inserted", "reserve_entered":
			var request: Dictionary = data.get("request", {})
			var actor := str(data.get("entered_unit", data.get("actor", request.get("actor", request.get("fallen_unit", "")))))
			return ("%s %s" % [names.get(actor, actor), RECORD_LABELS[kind]]).strip_edges()
		"insertion_resumed", "replacement_resumed":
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


static func route_title(raw: Dictionary, fallback: String, names: Dictionary) -> String:
	var data: Dictionary = raw.details
	var task := str(data.get("task", ""))
	var step := str(data.get("step", ""))
	var subject := str(ROUTE_TASK_NAMES.get(task, task))
	var position := str(ROUTE_STEP_NAMES.get(step, step))
	var parent := str(data.get("parent_task", ""))
	var child := str(data.get("child_task", ""))
	match raw.kind:
		"route_enter":
			var caller := "入口" if parent.is_empty() else str(ROUTE_TASK_NAMES.get(parent, parent))
			return "→ %s → %s · %s" % [caller, subject, position]
		"route_resume":
			var returning := str(ROUTE_TASK_NAMES.get(child, child))
			var text := "↩ %s → %s · %s" % [returning, subject, position]
			var receipt: Dictionary = data.get("receipt", {})
			var before: Variant = receipt.get("before")
			var after: Variant = receipt.get("after")
			if before is Dictionary and after is Dictionary and before.has("energy") and after.has("energy"):
				text += " · 精力 %s → %s" % [before.energy, after.energy]
			elif child == "restore_health" and before is int and after is int:
				text += " · 生命 %s → %s" % [before, after]
			return text
		"route_root_end":
			if data.get("status") == "settled":
				return "↩ %s → 入口 · 根任务结清" % subject
			return "× %s · 根任务失败" % subject
		"route_exit":
			return "× %s · %s" % [subject, "失败退出" if data.get("started", true) else "尚未接手即退出"]
		"damage_written":
			var unit := str(names.get(data.get("recipient"), data.get("recipient", "")))
			return "%s · 实际失血 %s · 生命 %s → %s" % [unit, data.get("actual_damage", "?"), data.get("before", {}).get("hp", "?"), data.get("after", {}).get("hp", "?")]
		"energy_damage_written":
			var unit := str(names.get(data.get("recipient"), data.get("recipient", "")))
			return "%s · 扣精回执 · 精力 %s → %s" % [unit, data.get("before", {}).get("energy", "?"), data.get("after", {}).get("energy", "?")]
		"damage_share_allocated":
			var unit := str(names.get(data.get("recipient"), data.get("recipient", "")))
			return "%s · 分配份额 · 生命基数 %s · 扣精 %s" % [unit, data.get("base_damage", "?"), data.get("base_pose_damage", "?")]
		"damage_formula_inputs":
			var unit := str(names.get(data.get("recipient"), data.get("recipient", "")))
			return "%s · 生命公式 · 剩余精力 %s" % [unit, data.get("remaining_energy", "?")]
		"damage_calculated":
			var unit := str(names.get(data.get("recipient"), data.get("recipient", "")))
			return "%s · 待扣生命 %s" % [unit, data.get("pending_damage", "?")]
		"power_use_consumed":
			var holder := str(names.get(data.get("holder"), data.get("holder", "")))
			var power: Dictionary = data.get("before", {})
			return "%s · %s · 层数 %s → %s" % [holder, power.get("display_name", power.get("definition", "")),
				power.get("layers", ""), data.get("after", {}).get("layers", 0)]
	return fallback


static func detail(row: Dictionary, fact: Dictionary) -> String:
	var stage := str(row.get("stage", row.get("point", "")))
	var text := "%s\n%s" % [STAGE_LABELS.get(stage, stage), JSON.stringify(row, "  ", false, true)]
	if not fact.is_empty():
		text += "\n已发布事实 %s\n%s" % [fact.fact_sequence, JSON.stringify(fact, "  ", false, true)]
	return text
