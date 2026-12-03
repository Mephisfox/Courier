# Battle 目标与站位治理方案

> 已实施。下文保留访谈结论、实施前对照、目录变动和实际验收。基线为上一轮 Flat GUT 76/76 和真实房间实录。 [基线验收](<D:/Magical/Battle 精力与 Power 治理方案.md:132>) · [玩法记录](<D:/Magical/战斗玩法讨论记录.md:29>)

## 1. 已确认的规则

| 局面 | 结算 |
| --- | --- |
| 单体两连，首段只击倒援护者 | 第二段仍打原主目标。每段独立读取当前援护 |
| 单体两连，首段击倒原主目标 | 停止单体余段。技能后续效果继续执行，各自复核自己的目标 |
| 扩散选 A，A 的援护者 B 在主击阵亡，敌方为 A、B、C | 主击结清后，侧击打靠拢到 A 旁边的 C |
| 扩散选 B，主击击倒 B，敌方原为 A、B、C、D | 以 B 的旧位置为界，侧击打 A、C |
| 群体 | 先打确认的主目标，其余合法目标各打一笔。瓦尔克兑现预约时，主目标已阵亡且还有合法目标，重选主目标后继续群攻 |
| 弹射 | 第一发指定主目标，之后每发读当下的存活合法目标。允许连续命中同一人，只剩一人时余下各发都打该人 |
| 敌方阵亡、我方阵亡与补位 | 敌方存活者按原顺序靠拢。我方留固定空位，空位隔断扩散。唯一替补填入玩家点击的阵亡位置。补位可延后，全灭保留最后一次选择 |

命中前改向原先只有测试夹具使用。实施中删除了专用事件、可写窗口、操作、解析字段和演出分支。经资格校验的本笔目标直接进入 `hit_confirmed`，作为援护读取和扩散主击定位的依据。伤害运行态只存这一份目标和阵营，测试选择器迁到 `event.requested_target`。 [命中确认](<D:/Magical/30_BattleRoom/20_Combat/Resolution/Operations/Damage/10_PrepareDamage/ConfirmDamageHit.gd:10>)

## 2. 从配置推到每一笔伤害

### 主目标与形态

`BattleSkill.target` 管主目标资格。四种攻击形态统一使用 `OPPONENT`，防御照样可选自己或存活队友。提案在 `BattleSkill` 增加一个 `damage_shape` 枚举，默认 `SINGLE`。伤害效果读取所属技能的形态，各自配置主击生命倍率与精力伤害。单体、弹射用 `hit_count`，扩散额外明配侧击生命倍率及精力伤害，侧击精力伤害可以配置为 0。群体由合法目标数决定伤害笔数。这样大招复核和伤害展开读的是同一项配置。 [现行技能定义](<D:/Magical/10_Content/Battle/Definitions/BattleSkill.gd:8>) · [现行选项与提交校验](<D:/Magical/30_BattleRoom/20_Combat/Resolution/Action/ActionEligibility.gd:28>)

旧 `ALL_OPPONENTS` 经资格返回 `['']`，UI 自动确认，伤害效果另认 `action.opponents` 扫一遍。瓦尔克大招及群攻伤害夹具已迁成正常主目标加 `GROUP`，移除了枚举、空串哨兵、`action.opponents` 和自动确认分支。`action.living_allies` 仍承载独立的队友 Power 效果。DoT 批次里的反击夹具换成合法的自身技能，继续断言「入队后因施放者倒下被拒绝」。 [现行选招资格](<D:/Magical/30_BattleRoom/20_Combat/Resolution/Action/ActionEligibility.gd:68>) · [现行目标 UI](<D:/Magical/30_BattleRoom/20_Combat/Decision/PlayerOperation/TargetSelection.gd:25>) · [瓦尔克大招](<D:/Magical/10_Content/Characters/Enemies/瓦尔克/Skills/boss_ultimate.tres:8>) · [DoT 夹具](<D:/Magical/tests/silver/test_combat_timelines.gd:317>)

候选结算中保留三个不同层级的 ID。`selected_target` 是本次执行技能的主目标，`requested_target` 是形态为这一笔发出的目标，`recipient` 是其中一份实际承伤者。后续 `action.selected_target` 效果仍指向该次执行的主目标，原目标失效时由效果自己的资格判定跳过。援护只改变份额，不改主目标和本笔目标。 [现行伤害入口](<D:/Magical/30_BattleRoom/20_Combat/Resolution/Operations/Damage/10_PrepareDamage/OpenDamageInstance.gd:13>) · [援护分配](<D:/Magical/30_BattleRoom/20_Combat/Resolution/Operations/Damage/20_AllocateDamageShares/AllocateDamageShares.gd:35>)

### 每笔的取样与顺序

`SkillDamageEffect` 负责把一项技能伤害展开成多笔请求，每笔结清后才继续。`DealDamage` 只接收已经指定目标的一笔，继续交付逐份待扣、实扣、阵亡和整笔结清。派生行动沿现有边界在技能链外兑现。

- **单体**每段提交前复核同一个主目标。删掉 `SelectHitTargets.next_single` 的首位替补逻辑。主目标失效后，结束这个伤害效果并返回下一项配置。
- **扩散**先结清主击与它的伤后响应，再在同一个时点读取两侧邻位。按目标方原有席位顺序打两侧，发出前复核该侧目标仍在场存活。提案中侧击造成的新阵亡会影响下一次取样，已确定的另一侧在失效时直接跳过。
- **群体**在此伤害效果开始时取合法目标 ID，主目标排首位，其余按目标方席位顺序。发出每笔前复核存活。某人先作为援护者承伤、仍存活且本身属于群体目标时，轮到他照样发起独立一笔。
- **弹射**每发结清才读取下一发候选。多于一人时用候选台面的 RNG 抽一次，只有一人时直接选，无合法目标时结束。抽取记录包含候选顺序、结果和对应段序。AI 预览和演出只读，随机状态随候选提交或回滚。

群攻预约的特例放在现有插入资格复核中。提案对群攻大招的预约统一处理，留在本次预约的 FIFO 位置。从最新合法选项取同一阵营席位顺序中的第一个目标，发起这次执行；正常预约仍沿用已确认目标。若插入 Prepare 改变资格，正式支付前沿同一规则再校验。实际选定的主目标才进 Action，预约原目标和改选结果在记录中关联同一个 `request_id`。没有合法目标或施放者、费用等条件失效时，走已有拒绝及回滚链。重选按席位取值是实现提案，已经确认的是「有合法目标就继续群攻」。 [预约兑现](<D:/Magical/30_BattleRoom/20_Combat/Progression/Advance.gd:153>) · [插入 Prepare 与复核](<D:/Magical/30_BattleRoom/20_Combat/Progression/Insertion/InsertUltimate.gd:31>) · [现行 AI 随机预览](<D:/Magical/30_BattleRoom/20_Combat/Decision/EnemyAI/ChooseAction.gd:38>)

## 3. 阵亡、站位与视图

**一份顺序。** `State/Formation.gd` 接管单位是否在席、按席位列存活者、邻位查询和我方补位写槽。沿用 `allies` 的固定槽和 `enemies` 的原始顺序。敌方当下站位由原始顺序过滤存活者得到。扩散从主击目标的原始位置向两边各找第一名存活敌人，主目标已阵亡也可定位。我方只查两边紧邻的固定槽，阵亡槽直接判空。单位表保留阵亡者资料，继续供伤害记录和 DoT 来源查询。阵营排程沿当前遭遇顺序执行。 [站位查询](<D:/Magical/30_BattleRoom/20_Combat/State/Formation.gd:9>) · [补位](<D:/Magical/30_BattleRoom/20_Combat/Progression/Insertion/EnterReplacement.gd:24>)

**一条交付链。** 逻辑在单笔结清后即可取靠拢后的站位。该笔使敌方减员时，在 `FinishDamage` 派发整笔结清后、清理当前伤害上下文前，发布一次带伤害 ID 和可见敌方 ID 的站位变化，随同一个 `BattleUpdate` 交付。播放先显示致命一击和阵亡，再应用这条变化，然后显示后续侧击。界面点击先读播放帧上实际点中的 ID，再按当前发布的选项复核同一 ID。键盘按屏幕顺序遍历同一份可见列表。补位沿现行事实写固定槽，入场事件看到已经上场的替补。播放完毕与跳过都从最终台面投影。 [整笔结清](<D:/Magical/30_BattleRoom/20_Combat/Resolution/Operations/Damage/80_FinishDamage/FinishDamage.gd:19>) · [现行播放顺序](<D:/Magical/30_BattleRoom/20_Combat/View/Playback/BattlePlayback.gd:66>) · [点击索引缺口](<D:/Magical/30_BattleRoom/20_Combat/View/BattleView.gd:191>)

**显示跟随单位。** 我方席位顺序在画面从右向左，敌方从左向右。敌方靠拢时，现有中间槽比两边槽宽，实施时让 Boss 卡片尺寸随单位，槽只负责位置。布局和测试先覆盖现役三敌人房间，旧 B 边界的四敌例在逻辑层验证。 [场景槽位](<D:/Magical/30_BattleRoom/20_Combat/View/BattleView.tscn:81>) · [遭遇人数校验](<D:/Magical/30_BattleRoom/10_PrepareRoom/BattleCatalog.gd:290>)

**Monitor 使用同一发布。** 一次展开读目标时记录形态、段序、本次候选和选择，值从求解中已经得出的结果取。能按 Action、伤害 ID 和份额 ID 查主目标、本笔目标、实际承伤者；扩散多查主击后的站位和左右取样；重选查预约和最终执行；补位查阵亡位、入场与回到的 Turn。Monitor 从现有 `BattleUpdate` 消费记录，向配置者交付同一条读写顺序。 [现行 Monitor 入口](<D:/Magical/30_BattleRoom/20_Combat/Monitor/CombatMonitor.gd:87>)

## 4. 文件夹结构预见

目录上只增加一个站位脚本，把技能伤害展开移到技能效果阶段并移除旧目标选择脚本。操作注册仍调用同一个伤害效果入口。移动时带 `.gd.uid`，以 [3G1I](<D:/Magical/3G1I.md>) 更新受影响的职责和交接说明。

```text
D:/Magical/
├─ 10_Content/
│  ├─ Battle/Definitions/BattleSkill.gd                [主目标资格与伤害形态]
│  └─ Characters/Enemies/瓦尔克/Skills/
│     └─ boss_ultimate.tres                           [迁为有主目标的群攻]
├─ 30_BattleRoom/
│  ├─ 10_PrepareRoom/BattleCatalog.gd                  [随技能效果校验迁移]
│  ├─ BattleRoom.gd                                   [日志显示真实主目标]
│  └─ 20_Combat/
│     ├─ State/
│     │  ├─ Formation.gd                             [新增，站位查询与补位写槽]
│     │  └─ Unit/UnitState.gd                        [保留单位数据与生命查询]
│     ├─ Decision/PlayerOperation/TargetSelection.gd  [移除群攻自动确认]
│     ├─ Progression/{Advance,Insertion/EnterReplacement,Insertion/InsertUltimate}.gd
│     ├─ Resolution/
│     │  ├─ Action/
│     │  │  ├─ ActionEligibility.gd
│     │  │  └─ 20_ResolveSkillEffects/
│     │  │     ├─ ResolveSkillEffects.gd
│     │  │     └─ SkillDamageEffect.gd                [从 Operations/Damage 移入]
│     │  ├─ Operations/
│     │  │  ├─ BattleOperations.gd
│     │  │  └─ Damage/
│     │  │     ├─ SelectHitTargets.gd                 [删除，职责并入上面两处]
│     │  │     ├─ DealDamage.gd / DamageInstance.gd    [单笔伤害目标]
│     │  │     ├─ 10_PrepareDamage/                   [删除改向窗口、操作及锁定转手]
│     │  │     └─ 80_FinishDamage/FinishDamage.gd      [交付敌方站位变化]
│     │  ├─ ReactionInterpreter/EventContractIndex.gd  [移除退役事件]
│     │  └─ Hook/Selectors.gd                         [移除退役目标字段]
│     ├─ View/{BattleView.gd,BattleView.tscn,Playback/BattlePlayback.gd}
│     └─ Monitor/CombatMonitor.gd
└─ tests/                                             [迁移旧断言，补形态及房间用例]
```

## 5. 实施顺序与验收

1. **先删两条旧目标通路。** 迁群攻哨兵，撤改向事件和 `target_resolved` 改向事实，停止单体回退到首位。双盾场景仍得到同样的伤害笔数、份额和 Power 层数。用同一段上的 `hit_confirmed` 和 `damage_finished` 校验主击绑定及次数，把原来专门要求发生改向或重复字段相等的断言移除。瓦尔克原大招 108% 生命倍率、18 精力伤害按每笔保留，验收时明确原来按席位直扫、现在主目标先结算的差异。 [两连与援护断言](<D:/Magical/tests/silver/test_battle_core.gd:289>) · [群攻逐笔分摊断言](<D:/Magical/tests/silver/test_battle_core.gd:622>)
2. **站位和形态一起验证。** 两连首段杀主目标时只发一笔，后置原目标易伤不泄漏，独立的后续效果还能执行。扩散验证主击经援护打倒邻位、主击打倒中心和我方空位隔断。群攻验证主目标优先、每个活目标各一笔以及援护者可再作为后续目标。弹射验证重复命中、单剩一人、每发更新候选及无目标收口。插入测试让早一份预约先击倒原主目标，下一份群攻在原 FIFO 位置重选并只付一次，在完全无目标时保留拒绝和回滚。 [后置易伤用例](<D:/Magical/tests/silver/test_combat_timelines.gd:608>)
3. **测试随机和发布边界。** 在一次候选弹射已经改变 RNG 后制造失败，确认重试得到同样候选和抽取结果。真实房间用正常播放、跳过、移除 Monitor 三条路径核对已提交台面、目标窗口和插入顺序。检查左敌阵亡后，第三槽移到第二槽的单位可以被正确点击，致命一击和后续命中各自闪在正确的人身上。
4. **留两条可从配置独立推演的房间实录。** 第一条配置扩散与敌方援护，在一笔主击中击倒 A 的邻位援护者 B，让同一发侧击改打 C。第二条配置敌方扩散和我方替补，展示空位隔断一次侧击，玩家选择补位后，同样的攻击能扫到该位置。导出 Content 路径、主目标、本笔目标、实际承伤者、逐笔站位和对应记录 ID。四敌旧 B 边界通过独立 Flat GUT 用例验证。
5. **复跑整套。** Flat GUT 全量、真实房间开局、双盾、大招、可延后补位、全灭最后一次补位、终局保存失败重试和回图。对照上一轮保留的援护比例、实扣与耗层、精力先扣和 DoT 来源。交付主动改掉的旧断言，以及配置与实录链接。实施后同步交接词典和原型流程。 [测试和实录命令](<D:/Magical/原型开发流程.md:89>)

## 实施验收

- **Flat GUT 83/83。** 退役命中前改向的专用用例。两连断言由「主目标阵亡后接着打首位」改为「主目标阵亡后余段停止」，后置易伤仍按原目标复核。新增六个形态用例和两个群攻预约用例，覆盖旧 B 边界、主目标先打、弹射重复、抽取失败回滚与重试，以及群攻重选后只付款一次、全无目标时取消且保持充能。 [全量结果](<C:/Users/admin/.codex/visualizations/2026/12/01/01a22f5d-8e21-75a1-a991-19ebfffdf328/target-formation-flat-gut.json>) · [形态用例](<D:/Magical/tests/silver/test_damage_shapes.gd>) · [预约用例](<D:/Magical/tests/silver/test_group_ultimate_target.gd>)
- **扩散与敌方靠拢。** 隔离配置让莉薇娅以 86 攻击、主击 100%／侧击 50% 打格里姆。瓦尔克在 `hit_confirmed` 挂 50% 援护。两份原始生命各 43，格里姆实扣 14，瓦尔克从 1 HP 到 0。主击整笔结清并发布格里姆、塔克两席后，侧击以 43 原始生命打塔克，实扣 14。验证了致命闪烁留在旧席、侧击闪烁展示新席、点击第二格实际选中塔克。三条演出路径的逐步台面、窗口、事实及选项完全一致。 [扩散配置](<D:/Magical/tests/fixtures/formation/splash.tres>) · [援护配置](<D:/Magical/tests/fixtures/formation/covering_boss.tres>) · [正常演出](<C:/Users/admin/.codex/visualizations/2026/12/01/01a22f5d-8e21-75a1-a991-19ebfffdf328/formation-enemy_gap-normal.json>) · [跳过](<C:/Users/admin/.codex/visualizations/2026/12/01/01a22f5d-8e21-75a1-a991-19ebfffdf328/formation-enemy_gap-skip.json>) · [移除 Monitor](<C:/Users/admin/.codex/visualizations/2026/12/01/01a22f5d-8e21-75a1-a991-19ebfffdf328/formation-enemy_gap-without_monitor.json>)
- **我方空位与补位。** 瓦尔克击倒第二席凯德。格里姆对第一席米菈的扩散只结一笔，实扣 11。玩家在该次演出点第二席预约伊莱，入场后塔克对米菈的同形态扩散结两笔，米菈实扣 10，伊莱实扣 5。Monitor 可沿侧击的伤害 ID 查整笔结清。另以四名首发全灭的夹具验证最后一次补位可以点选并接续战斗。 [空位遭遇](<D:/Magical/tests/fixtures/formation/ally_gap.tres>) · [空位实录](<C:/Users/admin/.codex/visualizations/2026/12/01/01a22f5d-8e21-75a1-a991-19ebfffdf328/formation-ally_gap-normal.json>) · [全灭补位实录](<C:/Users/admin/.codex/visualizations/2026/12/01/01a22f5d-8e21-75a1-a991-19ebfffdf328/formation-last_chance-normal.json>)
- **原房间回归。** 开局含大招和补位预约顺序及演出路径一致性。双盾仍为 50%／75% 归一成 40%／60%，阿尔班实扣 7 生命、3 精力，罗恩实扣 40 生命、4 精力。两来源叠毒仍为 5、9、11、17 原始生命伤害，第二次所属阵营 Prepare 回满精力并加 40 充能。敌方预算仍可两次各付 40。终局实录包含瓦尔克主目标优先的群攻、补位、保存重试和回图。 [开局](<C:/Users/admin/.codex/visualizations/2026/12/01/01a22f5d-8e21-75a1-a991-19ebfffdf328/target-regression-opening.json>) · [双盾](<C:/Users/admin/.codex/visualizations/2026/12/01/01a22f5d-8e21-75a1-a991-19ebfffdf328/target-regression-sharing.json>) · [力竭与叠毒](<C:/Users/admin/.codex/visualizations/2026/12/01/01a22f5d-8e21-75a1-a991-19ebfffdf328/target-regression-power.json>) · [敌方预算](<C:/Users/admin/.codex/visualizations/2026/12/01/01a22f5d-8e21-75a1-a991-19ebfffdf328/target-regression-enemy-budget.json>) · [终局](<C:/Users/admin/.codex/visualizations/2026/12/01/01a22f5d-8e21-75a1-a991-19ebfffdf328/target-regression-finish.json>)

## Goal Mode prompt

```text
在 D:\Magical 落地用户已批准的《Battle 目标与站位治理方案.md》，直到真实房间可验收。读取该方案、《战斗玩法讨论记录.md》《Battle 要素交接词典.md》《原型开发流程.md》的战斗章节和《3G1I.md》。用现役源码、Content、Flat GUT 和房间实录核对数据链。用具体战斗局面询问会改变玩法或批准范围的新分歧，同时推进独立工作。

按批准范围收口主目标资格、技能形态与单笔伤害交付。迁移瓦尔克及测试的群攻空目标通路。单体主目标阵亡后停余段，扩散在主击和伤后响应结清后按当前站位取邻位，群体主目标先打，弹射逐发重读候选且可重复。群攻预约兑现时原主目标已阵亡且还有合法目标，沿原预约位置重选。按批准范围退役测试专用的命中前改向，保留命中确认及逐份、阵亡和整笔 ECA 边界。用 Action 主目标、本笔目标、实际承伤者对应不同的目标读取。

用现有双方有序阵容投影敌方自动靠拢和我方固定空位，通过同一个站位入口服务取目标、补位与显示。让已确认的敌方站位变化随 BattleUpdate 交付。按演出帧绑定点击 ID 并按发布窗口复核。Monitor 读取同一次发布中的事实和结算记录，核对正常播放、跳过和无 Monitor 的结果。

完成方案列出的迁移与验收。运行 Flat GUT 全量，给出至少两条可从 Content 反推的真实房间及 Monitor 记录，复验开局、双盾、大招、补位、保存失败重试与回图。说明删掉的旧路径、改掉的历史断言、实际测试结果及日志路径。同步交接文档，全部达到批准的验收条件后结束 Goal。
```
