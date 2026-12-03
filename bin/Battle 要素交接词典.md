# Battle 要素交接词典

角色带着面板、技能与 Power 入场。一次选择改变局面，也改变双方下一次能选什么。沿下面的交接可以区分“选了谁”“这一笔写到谁”“谁能继续输入”。[实际目录](<./BattleRoom 重写目录结构.md>)

## 1+3 的工程位置

| 性质或抽象 | 在工程中怎样认出它 |
| --- | --- |
| 顺序组合性 | 一招付费一次；每条效果按段进入，每段按目标逐笔返回。父 Flow 组合跨域步骤，各 Resolve 组织本域子步骤。实际失血、整笔伤害、整次施放有不同身份与交付次数。 |
| 引擎中的引擎 | 给 Session 同样的入场快照、规则种子、外部选择和播放完成输入，获得同一组发布。Godot 控件、动画速度与可选观察窗 均在求解边界外。 |
| ECA 解释器 | 阶段决定何时公开事实以及哪些字段成立。Power 在这个开放点声明范围、条件、限次与操作。响应中的下一笔可以读到刚完成的写入。 |
| Operation 模式 | 可配置动词绑定到具名的对象和执行单位。`Flows` 持有跨领域顺序，`Domains` 裁决本域的实际读写。可配置部分和默认规则沿同一条解析链工作。 |

## 从编队到下一选择

| 交接 | 输入、写入与继续条件 |
| --- | --- |
| World → PrepareRoom → BattleRoom | 地图交付关卡、遭遇路径、已保存编队和局外修正。Catalog 沿技能、Power 和引用资源装载可达定义。BuildInitialState 配置我方四席一待机、敌方一至三席、行动顺序和种子。本场 ID 隔离不同入场的旧指令。 |
| BattleSession.begin → Progression | `FlowManager_Boundaries.opening` 将初值、局外修正和开局 Power 落入候选。Progression 推进阵营 Round、个人 Turn，开放普通选招、插入预约、全灭补位或终局。 |
| Window → Decision → Session.submit | 普通意图带台面、步号、阵营、轮与个人回合；演出中预约绑定本次 playback ID。敌方按配置顺序选可负担的一招，用 RNG 副本预览目标。提交时复核费用、资格与目标，成功才提交 RNG。 |
| Progression → Resolution → Progression | 普通技能、插入大招、自动派生共享 `FlowManager_CastSkill.use`。从已接纳的费用取得实际支付回执，按开放时点展开效果，交付行动完成、耗用实例和清除临时 Power。关闭行动后外层再取派生请求。 |
| Session → Room → World | 稳定边界一次提交台面、规则 RNG、事实、可选项与窗口。失败保留诊断，整个候选丢弃。World 接受终局结果后持久化通关；保存失败时房间保有同一结果供重试。 |

[真实地图入口](../20_World/40_Map/Map.gd) · [装载](../30_BattleRoom/10_Preparation/PrepareRoom.gd) · [Session](../30_BattleRoom/20_Combat/Session/BattleSession.gd) · [窗口与推进](../30_BattleRoom/20_Combat/Progress/ProgressManager_Progression.gd) · [资格](../30_BattleRoom/20_Combat/ActionValidation/SkillActionValidator.gd) · [结果](../30_BattleRoom/30_ResultDelivery/BattleResultDelivery.gd)

## 四种连接

| 调用方 | 交给谁、约定何时返回 |
| --- | --- |
| 执行效果 | Skill 的已付费施放或 Power 的获准响应 → `Context/Binding` 绑定 → 逐段逐目标的 EffectSeries → 单笔 Flow 或完整 Resolve。本笔写入与其同步响应全部完成，外层才继续下一笔。 |
| 募集贡献 | 各领域在公式位置用 Hook 读取面板、挂载与条件，取得值及精确实例。规则拥有者决定如何计算、采用并扣除实例。只读预览与募集本身无消耗。 |
| 交付事实 | 领域返回实际结果 → 父 Flow 明确记录事实 → 在 FlowManager 明确调用的开放点进入 PowerResponses。同步响应全部返回后继续。Turn 关闭完成仅发布，Turn 收尾效果有自己的开放点。 |
| 提出请求 | 已绑定的请求由相应接收方在约定的边界取出。阶段伤害归本次边界批次，派生施放归结算外层，额外常规 Turn 归 Progression。提出申请立即返回，到兑现边界重新核对最新局面。 |

[施放顺序](../30_BattleRoom/20_Combat/Resolution/Flows/10_CastSkill/FlowManager_CastSkill.gd) · [开放点索引](../30_BattleRoom/20_Combat/Resolution/Context/Facts/Ctx_FactContractIndex.gd) · [响应顺序](../30_BattleRoom/20_Combat/Resolution/Flows/50_PowerResponses/FlowManager_PowerResponses.gd) · [派生复核](../30_BattleRoom/20_Combat/Resolution/Flows/70_FollowUps/FlowManager_FollowUps.gd) · [Turn 复核](../30_BattleRoom/20_Combat/Progress/Turn/Progress_ScheduleRequestedTurns.gd)

## 施放、段、笔与身份

- 角色的 `skills` 引用携带的 Skill。四种现役类别映射四个槽。技能 1／2 在常规 Turn 付精力，防御无类别费用。玩家大招由玩家提交，经插入 Turn 付充能。敌方使用常规 AI 和回合预算。
- Skill 的 `target` 规定选招允许的主目标。效果各自声明作用对象、`segments`、主目标外分发 `distribution`。`action.actor`、`action.selected_target` 来自当前施放。`power.source`、`power.holder` 来自挂载。`event.recipient` 来自实际结算，`caster_side` 来自活动施放。独立回合效果没有施放身份。
- `apply_power.application` 指定主体效果前、主体效果前且只在本次行动有效，或主体效果后挂载。阶段内按配置次序执行。追加 Turn 的申请排在主体效果及后置挂载之后。
- 群体在段首读存活同阵营席，先主目标，再依席位。每笔重新检查资格。扩散先结清主笔，随后查询当时邻位。弹射每次在前一笔及响应结束后取样。仅一个候选时不推进规则 RNG。

[操作配置](../10_Content/Battle/Definitions/BattleOperationSpec.gd) · [按段按笔](../30_BattleRoom/20_Combat/Resolution/Flows/20_EffectSeries/FlowManager_EffectSeries.gd) · [目标取样](../30_BattleRoom/20_Combat/Resolution/Flows/20_EffectSeries/Flow_EffectTargets.gd) · [完整精力变动](../30_BattleRoom/20_Combat/Resolution/Flows/31_EnergyChange/FlowManager_EnergyChange.gd)

## 一笔伤害

1. 绑定伤害来源、本笔请求目标、原施放主目标及笔编号。可确认接触的伤害先交付 `hit_confirmed`。
2. 读取攻击侧面板与贡献，计算伤害基数，按本笔规则取得实际承受者及分配量。写各份精力与充能。
3. 读取每人的**扣后精力**、防御与伤害倍率，计算待扣生命。致死时募集免死候选，较高优先值先采用，同值依挂载顺序。相关实际写入及实例耗用结束后才开放伤后响应。
4. 有精力实变交付 `energy_changed`，正数失血交付 `health_lost`，死亡交付 `unit_defeated`。`damage_finished` 每笔交付一次，携带完整份额。演出的 `hit` 保存实际资源及零损命中，可以展示未触发受伤响应的一击。

[伤害主顺序](../30_BattleRoom/20_Combat/Resolution/Flows/30_DealDamage/FlowManager_DealDamage.gd) · [精力读写](../30_BattleRoom/20_Combat/Resolution/Flows/31_EnergyChange/FlowManager_EnergyChange.gd)

## Power、回合自动效果与因果

- 整组实写先按书写顺序登记事实，再逐事实打开响应。每个事实在进入响应时固定自己的候选，再按响应优先值从低到高，同优先依募集顺序。轮到实例时复核其身份、范围、条件与限次。成立后先登记限次，再执行内容。后一个响应可以看到前一个响应的写入。到期响应可用精确的到期实例。
- 中毒读取 `turn_started`，要求常规 Turn 且持有者为本次行动者，用 `power.source` 与层数申请阶段伤害。该批处理完才推进个人准备入口捕获的时钟。替换后的新实例拥有自己的期限。
- 一个入场响应申请耗精力的普通追击，后续响应补够精力。外层取申请时复核，使用回精后的局面。若目标离场或费用不足则记录拒绝。追加 Turn 在推进边界复核，只有 Progression 能发放选择。
- 玩法限次按具体 Power 实例及其 cycle／round／turn／action／damage 身份。同步响应和派生共用一次候选的终止保护。异常可沿 cause、parent、request 和实例 ID 查到闭环，重试从上一已提交窗口开始。

[中毒配置](../tests/fixtures/energy_power/poison.tres) · [边界批次](../30_BattleRoom/20_Combat/Resolution/Flows/60_Boundaries/FlowManager_Boundaries.gd) · [到期时钟](../30_BattleRoom/20_Combat/Resolution/Flows/45_PowerLifecycle/FlowManager_PowerLifecycle.gd) · [候选与父因果](../30_BattleRoom/20_Combat/Session/BattleCandidate.gd)

## 核对一次交付

从装载记录的资源路径找到 `effect_index` 或 `reaction_id`。用同一个 `attempt_id`、`action_id`、`damage_id` 和 `fact_sequence` 在发布、观察窗与播放中对照。支付、扣精、生命裁决及触发耗用各自记录实际数值和因果身份，延后施放可沿父事实及请求身份追踪。播放完成使控制返回 Progression，跳过改变演出经过的行数。独立 Session 在同一窗口接收相同指令。[预测与实录](<./BattleRoom 领域函数内核验收.md>)
