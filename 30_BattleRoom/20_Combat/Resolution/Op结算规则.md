# Op 结算规则

| 情形 | 裁决 | 源码落点 |
| --- | --- | --- |
| 同一 Power 在同一事实点可同时提出两条不同的派生行动请求 | 装载时报出两个条目和冲突时点。已按玩法先后入队的请求按 FIFO 兑现。 | [装载校验](Validation/Validate_Operation.gd) · [请求出队](Flows/Execution/FlowManager_Execution.gd) |
| 两个 Power 响应同一事实 | 按实例挂载先后。前一个响应结清后，再用当前局面复核下一个。 | [挂载顺序](Flows/Settlement/PowerResponse/Flow_ResponseParticipants.gd) · [复核与恢复](Flows/Settlement/PowerResponse/FlowManager_PowerResponses.gd) |
| 轮到需要单位目标的 Power 响应 | 按此刻的站位和存活情况检查。单体、溅射和弹射从主目标开始；群体检查该阵营有无在场存活成员。无合法目标则跳过本次响应，保留机会和层数。 | [触发裁决](Flows/Settlement/PowerResponse/FlowManager_PowerResponses.gd) · [目标资格](Flows/Execution/EffectSeries/Flow_EffectTargets.gd) |
| 回气符有合法目标，满精导致实收 0 | 占用本 Action 的机会，扣一层，再发出 +4 精力请求。最后一层也发出请求。 | [触发与耗层](Flows/Settlement/PowerResponse/FlowManager_PowerResponses.gd) · [精力实收](Domains/Energy/Resolve_Energy.gd) |
| 待恢复玩法：力竭期间发生精力写入 | 已定规则为正、负精力变化均无效。 | 待随力竭接入精力域。 |
