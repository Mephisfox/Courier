# Battle 精力与 Power 治理方案

> 范围已批准。玩法口径来自《战斗玩法讨论记录》和本轮访谈，以下保留治理范围和实施前基线。实施基线为上轮 Flat GUT 59/59、真实房间 opening／sharing／finish 和已有导出。

## 1. 这轮要解决的四件事

| 问题 | 现行实现 | 改完后的归属 |
| --- | --- | --- |
| 精力上限、扣精和恢复 | 台面与费用校验写死 40，HUD 写死四格，双方在我方开场一起回 10 | Content 给上限和单位。运行中的精力只经 `UnitResources` 写入，常规个人 Finish 恢复一单位 |
| 力竭和耗能预览 | 归零只有空精减伤。敌方 AI 从有目标且付得起的技能里选招 | 力竭是带期限的单位 Power。敌方预算由我方 Round Prepare 发布，由敌方常规技能支付时记账 |
| Power 重施和消耗 | 每种 Power 都带来源键，重施都尝试加层，部分回调从来源和定义反推键 | Content 独立配置是否按来源、是否叠层。挂载键负责归并，实例 ID 负责精确写回 |
| Buff 和 DoT 时钟 | `turn` 期限只在常规 Finish 推进，回合事件可请求一笔固定倍率的生命伤害 | Buff 在常规 Finish 计时，DoT 在持有者常规 Prepare 按来源逐笔跳伤后计时 |

最先落地两处收口。把回合恢复搬到个人 Finish 后，删除双方开场回精循环。让 `ChangePowerCount` 和回调沿已挂载的键及实例 ID 找回当时的 Power，删除反推键的分支。扩散、阵亡站位和 Operation 流程重写留给下一轮。 [现行 Round Prepare](<D:/Magical/30_BattleRoom/20_Combat/Progression/Round/PrepareRound.gd:41>) · [现行挂载](<D:/Magical/30_BattleRoom/20_Combat/State/Power/AttachUnitPower.gd:18>) · [现行计数写回](<D:/Magical/30_BattleRoom/20_Combat/Resolution/Operations/Power/ChangePowerCount.gd:13>)

## 2. 精力

### 配置、扣精、充能

- `BattleLoadout` → `BattleCatalog`／`BattleUnitDefinition` → `UnitState`。默认上限 40、单位 10。配置校验正整数及单位不超过上限。HUD 用上限和单位生成格子，允许末格容量较小，例如 95／40 显示 40、40、15。技能费用逐招配置，移除 Catalog 对 40 的上限。费用能否实付由当下资格决定。
- `UnitResources` 收口运行中的支付、受击、技能、Power 与基础回精。一次写入返回请求值、实变值、前后精力和充能及拦截原因，调用方沿现有结算事实记录结果。计算大招充能沿用 `abs(实际精力变化)` 和充能上限。准备台面和局外开局修正按单位上限初始化，开局充能独立配置。提案将以零精力开局视为初始快照，运行中首次从正数降到 0 才挂力竭。
- 常规个人 Finish 先结清现有结束事件，再推进该持有者的 Buff 期限，然后给仍存活在场的角色回复一个单位并推进现有敌方计时。追加常规 Turn 走同一条链。插入 Turn 不走基础回精与常规期限。预约大招照旧先于被挂起的原 Finish。
- 每笔伤害仍先完成所有份额的扣精和充能，再读各实际承伤者的剩余精力算生命。提案延续旧三档倍率，高于半条为 1/3，有精力且至多半条为 2/3，零精力为 1。把固定阈值 20 换成各自上限的一半，40／10 单位在旧阈值的结果一致。 [资源写入](<D:/Magical/30_BattleRoom/20_Combat/State/Unit/UnitResources.gd:9>) · [三档公式](<D:/Magical/30_BattleRoom/20_Combat/Resolution/Operations/Damage/40_CalculateDamage/CalculateDamage.gd:19>) · [个人 Finish](<D:/Magical/30_BattleRoom/20_Combat/Progression/Turn/FinishTurn.gd:24>)

### 力竭

1. 支付或受击把精力从正数扣到 0 时，在同一候选结算中挂基础力竭。若当下仍有一条技能链，动作照常结清。力竭存于 `exhaustion.tres` 对应的单位 Power，`remaining_duration = 2` 同时就是倒数。
2. 活跃时，`UnitResources` 一律拦正向精力写入，基础恢复、治疗附带回精和 Power 都走同一判定。治疗的生命部分、正常的独立充能和 0 费技能照常结算。
3. 从下一次持有者所属阵营 Round Prepare 起，每次减 1。先处理该阵营在这次 Prepare 入口已持有的力竭，再跑本次开场响应与个人 Prepare。本次开场中新挂的力竭从下次算。倒数归零时先移除，再经同一资源写入回满。40 上限从 0 回 40 请求增加 40 充能，最终到账受充能上限约束。
4. `State/Power/Exhaustion.gd` 集中查询回精封锁、归零挂载、倒数到期，回满由 `PrepareRound` 发起。准备房间时登记系统 Power，供 Catalog 校验和 Monitor 查看。首版只做基础力竭，后续有变体再由实际规则决定共用字段。 [力竭玩法](<D:/Magical/战斗玩法讨论记录.md:55>) · [房间 Content 入口](<D:/Magical/30_BattleRoom/10_PrepareRoom/PrepareRoom.gd:9>)

### 敌方耗能预算

- 首版在 `BattleEnemyPolicy` 配一个固定常规预算。无 Policy 的免费招敌人发布 0。先迁移有付费招的现役配置和测试夹具，维持各自已确认的技能费用。用 80 和 40 构造验收夹具，生产 Boss 的精力上限和技能平衡值留到内容调参。
- 我方 Round Prepare 确定每名在场敌人的下轮预算，建议在阵营开场响应结清后、常规个人 Prepare 前发布。候选台面对每名敌人保存目标敌方 `round_id`、`limit`、`spent`。格里姆预算为 0 仍可用免费招。瓦尔克显示 80 时，被压到 25 精只会改变他付得起的招，已发布的 80 仍是支出上限。
- `EnemyActionOptions` 沿 `ActionEligibility` 读取同一份最终费用和合法目标。提交时按同一条件复核，`最终费用 ≤ min(剩余预算, 当前精力)`。开场招、常规即时技能和追加常规 Turn 共享预算。只有通过资格并实际支付的敌方常规招增加 `spent`。插入大招和响应链派生技能走自身资格。继续用现有 Attack Pattern、预览接口和候选 RNG。没有合法常规招时沿现有推进结束该 Turn。
- HUD 在我方窗口从已提交快照读数字，显示「下轮耗精上限」。Monitor 沿 `BattleUpdate` 查发布值、最终费用、实际支付和拒绝原因。预算、精力、Power 和记账跟着同一次候选提交或回滚。演出完成及跳过沿现在的快照交付，Monitor 挂载与否均走同一路径。 [预算玩法](<D:/Magical/战斗玩法讨论记录.md:51>) · [敌方选招](<D:/Magical/30_BattleRoom/20_Combat/Decision/EnemyActionOptions.gd:22>) · [费用与资格](<D:/Magical/30_BattleRoom/20_Combat/Resolution/Action/ActionEligibility.gd:28>) · [支付](<D:/Magical/30_BattleRoom/20_Combat/Resolution/Action/10_PrepareAction/PayAndStartAction.gd:19>)

## 3. Power

### 挂载、刷新与使用

| Content 机制 | 是否按来源分开 | 同键重施 |
| --- | --- | --- |
| 普通 Buff，默认 | 否 | 覆盖，采用新施加的配置 |
| 双盾援护 | 是 | 同一个盾卫刷新自己的援护 |
| 本轮访谈中的中毒 | 是 | 同来源累加至层数上限，并刷新该来源共享的期限 |

- 挂载键由 `PowerInstance` 统一生成。单位用持有者的 Power 表，ActionPower 用行动范围，并以持有者隔开。保存和传递实际键及实例 ID。覆盖和叠层刷新都会产生新实例。已经读过的旧贡献、旧回调及已排期的旧期限写回只能认原实例。
- `layers` 决定叠层强度，援护用一层表示一次分摊。`count` 给内容的专属计数，`remaining_uses` 给实际参与公式或支付的消耗，`remaining_duration` 给到期，`once_per` 给事件反应的身份限次。普通覆盖重置层、期限、使用次数和自定义计数，叠层累加层并刷新期限。迁移前逐个查用到非默认计数与层数的配置，按实际行为补测试。
- **触发限次是工程提案。** 同一个挂载键还在场时，覆盖或叠层继承它的 `once_per` 触发记录。新的期限与使用次数归新实例。这维持当前同键刷新时的口径，沿用现行事件提供的 Round、Turn、Action 和 Damage 等身份。显式移除后再挂是新挂载。验收覆盖同一 Turn 内的刷新、同阵营追加的常规 Turn，以及旧回调遇到新实例。若以后有玩法要求让刷新重开限次，再按具体局面决定。
- **消耗规则已确认。** 参与实际份额分摊的有效援护照扣 1 层，哪怕分到的两种伤害都取整成 0。公式类限次沿用现行实扣判定，只要参与对应结算且精力或生命实扣大于 0，就可耗掉本笔的次数。纯精伤可消耗参与公式的限次防御或易伤。两项都实扣 0 时，公式类限次保留。同一实例同一笔伤害最多结算一次伤害级消耗。逐份待扣事件内另行配置的条件继续按其事件契约运行。 [逐份及整笔用量](<D:/Magical/30_BattleRoom/20_Combat/Resolution/Operations/Damage/70_ResolveDamageReactions/DispatchDamageShareApplied.gd:29>) · [现行刷新保护测试](<D:/Magical/tests/silver/test_combat_timelines.gd:44>) · [援护零份额测试](<D:/Magical/tests/silver/test_battle_core.gd:404>)

### 准备与结束时钟

- 常规 `FinishTurn` 推限时 Buff。持有者 Finish 前施加的 1 回合 Buff 在本次 Finish 到期，该 Finish 后施加的到下次 Finish。预约大招如果在该 Finish 前兑现，仍可读到 Buff。现有 `turn` 持续枚举迁为显式个人 Finish 时钟。保留已有内容使用的其他时钟。
- 常规 `PrepareTurn` 推 DoT。提案在入口按现有 Power 挂载顺序取得本次应跳伤的实例快照。每种 DoT 的每个来源各生成一笔既有非接触生命伤害请求，倍率是该来源当前层数乘每层倍率。请求结算时用各自的实效攻击力，分别走伤后响应和整笔结清。无精伤，沿用当前精力档位减伤，跳过接触和援护。阿尔班 100 攻一层 10%，罗恩 200 攻一层 10%，得到原始生命伤害 10 和 20 两笔。
- 复用 `SettleBoundaryEffects` 的伤害批次及派生交付。提案让本次 DoT 请求先进入同一个批次，保留 `turn_started` 事件的同步读写，再按队列顺序结清。每个 DoT 的伤害结清后只扣对应旧实例的期限，归零移除。本次 Prepare 新挂的 DoT 从下次开始。若跳伤已入队后旧实例被刷新，该笔仍按队列结算，旧期限写回跳过新实例。目标已阵亡时沿该队列的现有资格跳过后续伤害。批次结清后再交付派生行动。已有通过 `request_damage` 配置的阶段伤害继续走其原有入口。
- 插入 Turn 有自己的阶段与身份，常规 Buff、DoT 和力竭时钟均只由上述指定的常规阶段推进。追加常规 Turn 会照常推进个人 Prepare 和 Finish。 [Prepare 现役入口](<D:/Magical/30_BattleRoom/20_Combat/Progression/Turn/PrepareTurn.gd:24>) · [阶段伤害批次](<D:/Magical/30_BattleRoom/20_Combat/Progression/SettleBoundaryEffects.gd:20>) · [非接触生命伤害](<D:/Magical/30_BattleRoom/20_Combat/Resolution/Operations/Damage/DamageRequest.gd:48>)

## 4. 文件夹结构预见

顶层保持现有分工。目录上最有意义的一处是把单位 Power 的挂载、消费和时钟从 `State/Unit/Power` 移到已有的 `State/Power`，与实例定义相邻。树只列涉及路径。脚本移动时连同 `.gd.uid`，同步引用、测试与文档，删除迁空的旧目录。

```text
10_Content/
├─ Characters/
│  ├─ BattleLoadout.gd                            [改]
│  └─ Enemies/…                                   [迁移受影响的 Policy 与战斗配置]
└─ Battle/
   ├─ Definitions/
   │  ├─ BattleEnemyPolicy.gd                      [改]
   │  └─ Power/BattlePowerDefinition.gd             [改]
   └─ Shared/Powers/
      ├─ exhaustion.tres                         [新增]
      └─ guard_cover.tres                         [改]

30_BattleRoom/
├─ 10_PrepareRoom/
│  ├─ PrepareRoom.gd / BuildInitialState.gd        [改]
│  └─ BattleCatalog.gd / BattleUnitDefinition.gd   [改]
└─ 20_Combat/
   ├─ State/
   │  ├─ BattleState.gd / RoundState.gd             [改]
   │  ├─ EnemyRoundBudget.gd                       [新增]
   │  ├─ Unit/{UnitState,UnitResources}.gd         [改]
   │  └─ Power/
   │     ├─ PowerInstance.gd                       [改]
   │     ├─ AttachUnitPower.gd                      [移动并改]
   │     ├─ ConsumeUnitPower.gd                     [移动并改]
   │     ├─ TickUnitPowers.gd                       [移动并改]
   │     └─ Exhaustion.gd                          [新增]
   ├─ Progression/
   │  ├─ Battle/PrepareBattle.gd                    [改]
   │  ├─ Round/PrepareRound.gd                      [改]
   │  ├─ Turn/{PrepareTurn,FinishTurn}.gd            [改]
   │  └─ SettleBoundaryEffects.gd                   [改]
   ├─ Decision/EnemyActionOptions.gd               [改]
   ├─ Resolution/
   │  ├─ Action/{ActionEligibility,ActionPowers}.gd [改]
   │  ├─ Action/10_PrepareAction/PayAndStartAction.gd [改]
   │  ├─ Hook/ReadPowerContributions.gd             [改]
   │  ├─ ReactionInterpreter/ReactionInterpreter.gd [改]
   │  └─ Operations/
   │     ├─ UnitResources/{ChangeEnergy,Heal}.gd     [改]
   │     ├─ Power/ChangePowerCount.gd                [改]
   │     └─ Damage/
   │        ├─ ApplyDamage.gd                      [改，接入资源写入]
   │        └─ 40_CalculateDamage/CalculateDamage.gd [改，读取单位精力档位]
   ├─ View/{BattleEnergyBar,BattleCrewCard,BattleEnemyMeters}.gd/.tscn [改]
   └─ Monitor/CombatMonitor.gd                    [改]

tests/
├─ silver/                                        [迁移断言，补足新边界]
├─ fixtures/                                      [新增或复用真实房间配置]
└─ battle_room_smoke.gd                            [扩展实跑用例]
```

## 5. 实施顺序与验收

| 顺序 | 需要看到的结果 |
| --- | --- |
| 1. 精力配置与单一写入 | 40／10 仍显示四格，Boss 可配置大上限与 40 单位，80 费技能能通过加载。实际变化决定充能。只有存活在场角色的常规 Finish 回单位值。米菈开大链保留「先 Finish 的队友仍差 1 点」的断言，夹具起始 39／99 调到 29／89 后仍由米菈补最后一点 |
| 2. Power 挂载与消费 | 默认同种覆盖，同定义的双盾按两个来源各留一份。同键刷新保留已有事件限次，旧贡献和旧回调不消耗新实例。保护纯精伤实扣耗次、双零公式限次保留、援护零份照扣 |
| 3. 力竭与 Buff、DoT 时钟 | 支付和受击都能挂力竭。己方 Round 内归零跨两个完整敌方 Round，敌方 Round 内归零跨其余出手加下个完整敌方 Round。第二次己方 Prepare 先解再回满并计充能。两来源中毒有两笔结清，同来源叠层刷新。验插入大招能读取 Finish 将到期的 Buff，追加常规 Turn 照常计时 |
| 4. 预算与交付 | 同一个 80 上限用一招 80 或追加常规 Turn 打两招 40。受压后保持发布值，资格可退到低费或免费招。费用 Power 改变实付时，选项与提交一致。大招独立，错误提交、失败重试和重复演出信号不多记一次 |

真实房间至少留两条用户可从 Content 自行推演并对照的链。第一条用可配上限与单位的 Boss，核对 Round 发布 80、敌方连动两次各付 40、阶段回精与预算余额。第二条用按来源叠层的 DoT 与盾卫，核对双盾后一名承伤者力竭、回精封锁、解力竭回满与充能，然后看两来源各自的 Prepare 跳伤。若单房间夹具难以保持这条链清楚，可拆出独立的力竭和叠毒实跑。每条记录带 Content 路径、请求／伤害或 Power 实例 ID、实际读写和交付结果。

复跑 Flat GUT 全套及真实房间 opening／sharing／finish。原双盾 50%+75% 对照 40%／60% 和原始、实扣分账。另用同一 `guard_cover` 定义做两来源用例。复验补位、终局保存失败重试、回图，以及有无 Monitor、正常播放与跳过的交付一致。记录结果，说明旧断言中因新规则主动改了哪一条，尤其是个人 Finish 回精和固定四格。同步《战斗玩法讨论记录》中已确认的两维叠加与访谈结果，以及《原型开发流程》《Battle 要素交接词典》的正式入口。 [上轮验收](<D:/Magical/Battle 回合与技能重写方案.md:194>) · [Flat GUT、房间及导出命令](<D:/Magical/原型开发流程.md:89>) · [米菈验收用例](<D:/Magical/tests/silver/test_battle_session.gd:225>)

## 实施验收

- **全量 Flat GUT 76/76。** 新用例覆盖精力支付与实扣触发力竭、两次所属阵营 Prepare、DoT 入队后刷新、同定义双盾、纯精伤公式耗次、插入大招与 Buff 期限，以及预算的费用贡献、回滚与额外 Turn。 [全量结果](<C:/Users/admin/.codex/visualizations/2026/12/01/01a22f5d-8e21-75a1-a991-19ebfffdf328/governance-flat-gut.json>)
- **预算实录。** 夹具配置 120 精力上限、40 每格、80 耗精上限。HUD 显示三格和 80 预算。两次常规 Turn 各付 40，Monitor 显示同一个目标敌方 Round 的累计 40、80。每次 Finish 回 40，下一次我方选招时新预算为 80，已用额为 0。生产瓦尔克的预算配置为 20，对应现役最高常规技能费用。 [夹具](<D:/Magical/tests/fixtures/enemy_budget/combat.tres>) · [预算实录](<C:/Users/admin/.codex/visualizations/2026/12/01/01a22f5d-8e21-75a1-a991-19ebfffdf328/enemy-budget-room.json>)
- **力竭与叠毒实录。** 双盾把 50 精伤按 40%／60% 拆成 20 和 30。阿尔班从 20 扣到 0，挂力竭。下一次我方 Prepare 倒数为 1，防御与常规 Finish 的回精被拦。再下一次我方 Prepare 移除力竭并回满 40，充能从 40 到 80。凯德和莉薇娅分别用 54、86 攻击力结算中毒。第一轮原始生命伤害为 5、9，第二轮叠到两层后为 11、17，各有独立的伤害及 Power 身份。 [遭遇配置](<D:/Magical/tests/fixtures/energy_power/encounter.tres>) · [中毒配置](<D:/Magical/tests/fixtures/energy_power/poison.tres>) · [力竭与叠毒实录](<C:/Users/admin/.codex/visualizations/2026/12/01/01a22f5d-8e21-75a1-a991-19ebfffdf328/governance-power-room.json>)
- **旧房间复验。** opening、sharing、finish 均通过。看过 Monitor、移除 Monitor、跳过演出三种开大分支的已提交台面、窗口、事实和历史一致。终局同档重开后补位取胜，保存失败重试成功并回到已通关地图。sharing 保留阿尔班实扣 7、罗恩实扣 40 的链路。 [开局](<C:/Users/admin/.codex/visualizations/2026/12/01/01a22f5d-8e21-75a1-a991-19ebfffdf328/governance-historical-1796123653823-opening.json>) · [双盾](<C:/Users/admin/.codex/visualizations/2026/12/01/01a22f5d-8e21-75a1-a991-19ebfffdf328/governance-sharing-room.json>) · [终局](<C:/Users/admin/.codex/visualizations/2026/12/01/01a22f5d-8e21-75a1-a991-19ebfffdf328/governance-historical-1796123653823-finish.json>)
- **断言迁移。** 米菈用例起始从 39 精力／99 充能调到 29／89，队友 Finish 后仍由米菈补最后一点。双盾旧用例把开场精力各降 10，维护先防御、再 Finish、最后受击时的原有精力档位。周期到期测试按被测定义取记录，避免把下一阵营力竭倒数误算成周期到期。固定 40 上限、固定四格、开场双方回精循环、旧 Power 目录与键反推已移除。

## Goal Mode prompt

```text
在 D:\Magical 落地用户已经批准的《Battle 精力与 Power 治理方案.md》，直到现役房间可验收。先读该方案、《战斗玩法讨论记录.md》《Battle 要素交接词典.md》《原型开发流程.md》的战斗章节，以及《3G1I.md》。用 30_BattleRoom、10_Content、tests 确认现行入口与断言。已确认玩法以方案里的访谈及用户后续拍板为准。遇到会改变玩法或迁移范围的分歧，用具体战斗局面提问，并继续其他独立工作。

按方案通过 Content→Catalog→候选台面→HUD 落地单位精力上限、单位和逐招费用。收口支付、技能回精、受击和基础回精，移除旧的开场双方回 10、固定 40 限制及固定四格。按现行实际精力变动计算充能。实现力竭的归零挂载、回精封锁、己方 Round Prepare 两次倒数、先解后回满及充能。个人 Finish 恢复一个单位。全份扣精及充能先结清，再读各承伤者精力算生命。

按已批准的目录预见移动 State/Unit/Power 的脚本及 UID 到 State/Power。Power 的按来源区分与叠层分别配置，同键覆盖及刷新用实际挂载键和实例 ID 完成，删除反推键。验证刷新、使用次数、专属计数、期限与事件限次各自的边界。纯精伤实扣可消耗参与公式的限次 Power，有效援护接受零份额并扣层。限时 Buff 在常规个人 Finish 计时，DoT 在常规个人 Prepare 按来源各用当下实效攻击力结一笔、跳伤后推进该实例期限。复用现有阶段队列、非接触生命伤害通路和大招插入时序。站位、目标模型和 Operation 阶段重写留到独立治理。

我方 Round Prepare 发布下一敌方 Round 的常规技能耗能上限。常规和开场 AI 选项与提交沿用同一最终费用和预算判定，支付随候选提交记账，追加常规 Turn 共用预算。敌人 HUD 显示上限，大招沿用独立计时。Monitor 用现有 BattleUpdate 查来源、计数、预算、拒绝与实写，正常播放、跳过及无 Monitor 在已提交台面和窗口上一致。

运行 Flat GUT 全套和真实房间 opening、sharing、finish，保留终局保存失败重试和回图。按方案补足力竭双入口、倒数与满精充能、同定义双盾、纯精伤和零份额、分来源叠毒、插入大招与 Buff 到期、预算多招共用及重试。用至少两条新的 Content 配置→真实房间→Monitor 导出链供用户独立核对。更新仍有效的玩法与入口文档，交付测试结果、实录路径、移除的旧链路及有意改变的断言。实际通过后再标记 Goal 完成。
```
