# BattleRoom 重写目录结构

## 当前房间入口

| 从玩法提问 | 生产入口 |
|---|---|
| 地图如何建立本场局面 | [PrepareRoom](../30_BattleRoom/10_Preparation/PrepareRoom.gd) 校验本场装配和编队，交出 BattleEntry。[BuildInitialState](../30_BattleRoom/10_Preparation/BuildInitialState.gd) 初始化单位、Round、Turn 与预约状态。 |
| 玩家输入、演出回执和失败重试走哪里 | [BattleSession](../30_BattleRoom/20_Combat/Session/BattleSession.gd) 核对窗口身份，在候选上运行流程，成功提交并返回 Update。一个演出窗口可以跨多个 step 接受预约。 |
| 接下来轮到谁 | [主流程](../30_BattleRoom/20_Combat/Progress/ProgressManager_Progression.gd) 决定开战、推进与下一窗口。[Round](../30_BattleRoom/20_Combat/Progress/Round/Progress_Round.gd) 提供三个独立边界，[Turn](../30_BattleRoom/20_Combat/Progress/Turn/Progress_Turn.gd) 开闭个人机会，[追加 Turn](../30_BattleRoom/20_Combat/Progress/Turn/Progress_ScheduleRequestedTurns.gd) 接受结算内的请求。 |
| 选了技能之后谁判断、谁支付 | [常规行动](../30_BattleRoom/20_Combat/Progress/Action/ProgressManager_RegularAction.gd) 在[受理步骤](../30_BattleRoom/20_Combat/Progress/Action/Progress_AdmitSkillAction.gd) 绑定当前行动。[技能验证器](../30_BattleRoom/20_Combat/ActionValidation/SkillActionValidator.gd) 按当前局面复核并给出费用，[Resolution 施放流程](../30_BattleRoom/20_Combat/Resolution/Flows/10_CastSkill/FlowManager_CastSkill.gd) 实际支付。 |
| 玩家能选什么，敌人会选什么 | [玩家选项](../30_BattleRoom/20_Combat/Decision/PlayerActionOptions.gd) 读个人 Turn 与已有预约；[敌方选项](../30_BattleRoom/20_Combat/Decision/EnemyActionOptions.gd) 读技能与预算，[EnemyActionPattern](../30_BattleRoom/20_Combat/Decision/EnemyActionPattern.gd) 用 RNG 副本形成提案。 |
| 预约何时兑现，子窗如何返回 | [插入流程](../30_BattleRoom/20_Combat/Progress/Insertion/ProgressManager_Insertions.gd) 按本窗 FIFO 兑现请求。[大招](../30_BattleRoom/20_Combat/Progress/Insertion/Turn/Progress_InsertUltimate.gd) 开独立 Turn 后再次复核；[补位](../30_BattleRoom/20_Combat/Progress/Insertion/Progress_EnterReplacement.gd) 换上角色并结清入场效果。父窗持有余下请求和待结束的个人 Turn 身份。 |
| 下次输入继承什么，实录读什么 | [InsertionState](../30_BattleRoom/20_Combat/BattleData/BattleState/Progression/InsertionState.gd) 管演出窗口的预约与保存位置；[Candidate](../30_BattleRoom/20_Combat/Session/BattleCandidate.gd) 管本次求解作用域，[InputRecord](../30_BattleRoom/20_Combat/BattleData/InputRecord.gd) 在写入时登记有序事实与 trace。 |
| 演出、终局怎样交付 | [Room](../30_BattleRoom/BattleRoom.gd) 连接 [Playback](../30_BattleRoom/View/Playback/BattlePlayback.gd) 与 Session 的演出完成入口。[FinishBattle](../30_BattleRoom/20_Combat/Progress/Progress_FinishBattle.gd) 判定胜负，[ResultDelivery](../30_BattleRoom/30_ResultDelivery/BattleResultDelivery.gd) 将结果交回 World。 |
| 怎样对照一场实录 | [Diagnostics](../30_BattleRoom/Diagnostics/BattleRecordTimeline.gd) 以每步的事实、原始行与请求身份组织记录。[四路验收](../tests/verify_battle_room.py) 在两场真实遭遇核对直接 Session、正常播放、跳过与卸载观察窗。 |

[外层流程治理方案](<../BattleRoom 外层流程治理方案.md>) · [本轮实施与验收](<./BattleRoom 外层流程治理验收.md>) · [上轮外围治理实录](<../tests/records/BattleRoom 外围治理验收.zip>)

## 当前结算入口

战斗结算从 [Resolution.gd](../30_BattleRoom/20_Combat/Resolution/Resolution.gd) 的具名函数进入。按要改的行为选择目录。

| 要查的位置 | 打开哪里 |
|---|---|
| 支付、技能时点、逐段逐目标、子效果返回 | [施放](../30_BattleRoom/20_Combat/Resolution/Flows/10_CastSkill/FlowManager_CastSkill.gd) · [效果展开](../30_BattleRoom/20_Combat/Resolution/Flows/20_EffectSeries/FlowManager_EffectSeries.gd) |
| 攻击、分配、扣精、生命与实例消耗的相对顺序 | [一笔伤害](../30_BattleRoom/20_Combat/Resolution/Flows/30_DealDamage/FlowManager_DealDamage.gd) · [精力与充能](../30_BattleRoom/20_Combat/Resolution/Flows/31_EnergyChange/FlowManager_EnergyChange.gd) |
| 实际失血、治疗或扣精怎么算 | `Domains/` 下的[生命裁决](../30_BattleRoom/20_Combat/Resolution/Domains/HealthLoss/ResolveManager_HealthLoss.gd) · [治疗](../30_BattleRoom/20_Combat/Resolution/Domains/Healing/ResolveManager_Healing.gd) · [精力](../30_BattleRoom/20_Combat/Resolution/Domains/Energy/ResolveManager_Energy.gd) |
| 哪些响应、何时开窗、什么时候兑现实例或请求 | [Power 响应](../30_BattleRoom/20_Combat/Resolution/Flows/50_PowerResponses/FlowManager_PowerResponses.gd) · [自动边界](../30_BattleRoom/20_Combat/Resolution/Flows/60_Boundaries/FlowManager_Boundaries.gd) · [派生复核](../30_BattleRoom/20_Combat/Resolution/Flows/70_FollowUps/FlowManager_FollowUps.gd) |
| 配置动词怎样变成这次执行的参数 | `Context/Binding` 负责运行时绑定，`Validation` 负责装载期检查。 |
| 本次求解保存什么、此刻读到什么、已经发生什么 | `Context/RuntimeState` 保存行动、待办和预算，`Context/Reads` 读取条件、面板与贡献，`Context/Facts` 查询生产者的声明并登记事实。 |

`FlowManager_`、`ResolveManager_` 的入口函数直接执行通信顺序。读取局面、判断、公式和写入看同域的实现。Flows 子目录的双字母文件定义交接值，例如一击的 `DD_Request` 和结清所有精力扣减后交给生命裁决的 `DD_PaidShare`。[实际结构、迁移去向和实录](<./BattleRoom 领域函数内核验收.md>)

### Context

`Ctx_` 统一用于上下文脚本的文件名和类名。

```text
Resolution/Context/
├─ Binding/
│  ├─ Ctx_BindEffect.gd
│  ├─ Ctx_BindDamageRequest.gd
│  └─ Ctx_SubmitRequest.gd
├─ RuntimeState/
│  ├─ Ctx_ActionInstance.gd
│  ├─ Ctx_RequestQueues.gd
│  └─ Ctx_ResolutionLimits.gd
├─ Reads/
│  ├─ Ctx_ConditionEvaluator.gd
│  ├─ Ctx_ReadAttributes.gd
│  └─ Ctx_ReadPowerContributions.gd
└─ Facts/
   ├─ Ctx_FactContractIndex.gd
   └─ Ctx_FactRecorder.gd
```

## 前版归档

下文保存前一次解析器重写的目录快照，含已退役的执行入口。

World 把已保存的构筑交给房间。玩家或 AI 在 Progression 开放的窗口选 Skill，结算产生下一份局面和事实。Power 可以改变管线的公式输入，可以在事实成立后同步行动，也可以申请稍后施放。三者对调用方何时继续有不同的承诺。

## 从目录定位机制

| 作者想表达什么 | 第一处看哪里 | 顺序与返回 |
| --- | --- | --- |
| 一招支付、提前挂载、执行多段、清理临时 Power | `Flows/UseSkill` | 唯一施放入口依次调用 `10_Prepare → 20_Effects → 30_Finish`。初始施放和派生施放复用相同顺序。 |
| 两段群体治疗；每笔之后可能响应 | `Flows/ResolveEffectSeries.gd` | 段是外层，目标是内层。前笔全部返回，下一笔才读取当时的台面。分发候选由 `Pipelines/TargetDistribution.gd` 在规定位置取样。 |
| 回合自动伤害、整招后才兑现追击 | `Flows/SettleBeforeAdvance.gd` | 先完成初始施放或自动边界工作，再进入 `20_FollowUpSkills` 复核和排空派生施放。有些 Progression 边界包含数项自动工作，在自己的收尾点才排空。 |
| 改公式或改变一次实写 | `Pipelines` → 相应领域，`Operations/Contributions` | 找领域声明的开放点，看它读哪些参与者，如何合算、采用与消耗。Hook 读取实例及来源。 |
| 新增内容作者可配置的动作 | `Operations` | 分清对象如何绑定、请求还是立即生效、以个人／一笔／一组为单位；新增词必须能经正常装载和所属管线使用。 |
| 挂在谁身上、对哪一次事实响应 | `Bus/Facts` → `Hook` → `Flows/PowerResponses` | 定位生产者声明、可用身份及操作，寻找实例，按优先级复核与限次。跨阶段复用的 PowerResponses 不占用某个施放阶段编号。 |
| 希望另一个角色稍后行动 | `Bus/Requests` → 结算外层或 `Progression/RequestedTurns` | 自动追击复核后进入 UseSkill；申请新的 Turn 由 Progression 决定是否发放新机会。Power 不能在两击间创建互动窗口。 |
| 新增一种敌大计数条件 | `Observer/UltimateCounters.gd` 与事实生产者 | 匹配实际参与者，折算到台面的实例进度，记录首次就绪事实。 |
| 决定一批就绪大招归哪个窗口 | `Progression/Insertion/ReadyUltimates.gd`、`Progression/BattleLoop.gd` | 按就绪先后绑定整批，再兑现队首。子窗口结束才继续父窗口 FIFO。 |
| 看结果如何回到玩家眼前 | `BattleSession`、`View/ObserverWindow`、`View/Playback`、`30_FinishRoom` | 逻辑只发布已提交事实、台面和窗口；诊断还能看到失败原因。正常播放或跳过最终向原窗口报告完成。 |

## 实际目录

下树列出房间正式目录、脚本和场景；Godot 的 UID 和美术资产省略。编号仅标同一父流程直接调用的有序阶段。

```text
30_BattleRoom/
├─ 10_PrepareRoom/
│  ├─ BattleCatalog.gd
│  ├─ BattleEntry.gd
│  ├─ BattleUnitDefinition.gd
│  ├─ BuildInitialState.gd
│  └─ PrepareRoom.gd
├─ 20_Combat/
│  ├─ Decision/
│  │  ├─ EnemyAI/
│  │  │  └─ ChooseAction.gd
│  │  ├─ PlayerOperation/
│  │  │  ├─ PlayerActionOptions.gd
│  │  │  └─ TargetSelection.gd
│  │  ├─ BattleIntent.gd
│  │  ├─ ChooseBattleTarget.gd
│  │  └─ EnemyActionOptions.gd
│  ├─ Observer/
│  │  └─ UltimateCounters.gd
│  ├─ Progression/
│  │  ├─ Battle/
│  │  │  ├─ FinishBattle.gd
│  │  │  └─ PrepareBattle.gd
│  │  ├─ Insertion/
│  │  │  ├─ EnterReplacement.gd
│  │  │  ├─ InsertUltimate.gd
│  │  │  └─ ReadyUltimates.gd
│  │  ├─ RequestedTurns/
│  │  │  └─ ScheduleRequestedTurns.gd
│  │  ├─ Round/
│  │  │  ├─ FinishRound.gd
│  │  │  └─ PrepareRound.gd
│  │  ├─ Turn/
│  │  │  ├─ FinishTurn.gd
│  │  │  └─ PrepareTurn.gd
│  │  ├─ BattleLoop.gd
│  │  └─ BattleWindow.gd
│  ├─ Resolution/
│  │  ├─ Bus/
│  │  │  ├─ Facts/
│  │  │  │  ├─ DeliverFact.gd
│  │  │  │  └─ FactContractIndex.gd
│  │  │  └─ Requests/
│  │  │     ├─ FollowUpSkillRequest.gd
│  │  │     └─ PendingRequests.gd
│  │  ├─ Flows/
│  │  │  ├─ 10_InitialSettlement/
│  │  │  │  └─ SettleBoundary.gd
│  │  │  ├─ 20_FollowUpSkills/
│  │  │  │  └─ ResolveRequestedSkills.gd
│  │  │  ├─ PowerResponses/
│  │  │  │  ├─ ResolvePowerResponses.gd
│  │  │  │  └─ ResponseSchema.gd
│  │  │  ├─ UseSkill/
│  │  │  │  ├─ 10_Prepare/
│  │  │  │  │  └─ PrepareSkillUse.gd
│  │  │  │  ├─ 20_Effects/
│  │  │  │  │  └─ ResolveSkillEffects.gd
│  │  │  │  ├─ 30_Finish/
│  │  │  │  │  └─ FinishSkillUse.gd
│  │  │  │  ├─ ActionInstance.gd
│  │  │  │  └─ UseSkill.gd
│  │  │  ├─ ResolveEffectSeries.gd
│  │  │  └─ SettleBeforeAdvance.gd
│  │  ├─ Hook/
│  │  │  ├─ BattleHook.gd
│  │  │  ├─ ReadPowerContributions.gd
│  │  │  ├─ ResponseParticipants.gd
│  │  │  └─ Selectors.gd
│  │  ├─ Operations/
│  │  │  ├─ Contributions/
│  │  │  │  └─ ContributionVocabulary.gd
│  │  │  ├─ Effects/
│  │  │  │  └─ SeriesEffects.gd
│  │  │  ├─ Requests/
│  │  │  │  └─ RequestEffects.gd
│  │  │  └─ BattleOperations.gd
│  │  ├─ Pipelines/
│  │  │  ├─ Damage/
│  │  │  │  ├─ AllocateDamage.gd
│  │  │  │  ├─ CommitDamage.gd
│  │  │  │  ├─ DamageFormula.gd
│  │  │  │  ├─ DamageInstance.gd
│  │  │  │  ├─ DamageRequest.gd
│  │  │  │  ├─ DamageShare.gd
│  │  │  │  └─ ResolveDamage.gd
│  │  │  ├─ Energy/
│  │  │  │  ├─ ChangeUnitEnergy.gd
│  │  │  │  └─ SettleEnergyGroup.gd
│  │  │  ├─ Healing/
│  │  │  │  └─ ResolveHealing.gd
│  │  │  ├─ PowerLifecycle/
│  │  │  │  ├─ ActionPowers.gd
│  │  │  │  ├─ ApplyPower.gd
│  │  │  │  ├─ AttachUnitPower.gd
│  │  │  │  ├─ ChangePowerCount.gd
│  │  │  │  ├─ ConsumeUnitPower.gd
│  │  │  │  └─ TickUnitPowers.gd
│  │  │  ├─ Charge.gd
│  │  │  ├─ SkillEligibility.gd
│  │  │  └─ TargetDistribution.gd
│  │  └─ ResolutionLimits.gd
│  ├─ State/
│  │  ├─ Power/
│  │  │  └─ PowerInstance.gd
│  │  ├─ Unit/
│  │  │  └─ UnitState.gd
│  │  ├─ EnemyRoundBudget.gd
│  │  ├─ Formation.gd
│  │  ├─ RoundState.gd
│  │  └─ TurnState.gd
│  ├─ BattleCandidate.gd
│  ├─ BattleSession.gd
│  └─ BattleUpdate.gd
├─ 30_FinishRoom/
│  ├─ BattleResult.gd
│  └─ DeliverResult.gd
├─ View/
│  ├─ ObserverWindow/
│  │  ├─ ObserverWindow.gd
│  │  └─ ObserverWindow.tscn
│  ├─ Playback/
│  │  └─ BattlePlayback.gd
│  ├─ BattleActionButton.tscn
│  ├─ BattleCrewCard.gd
│  ├─ BattleCrewCard.tscn
│  ├─ BattleEnemyMeters.gd
│  ├─ BattleEnemyMeters.tscn
│  ├─ BattleEnergyBar.gd
│  ├─ BattleEnergyBar.tscn
│  ├─ BattleHistory.gd
│  ├─ BattleStatus.gd
│  ├─ BattleStatus.tscn
│  ├─ BattleUnitView.gd
│  ├─ BattleUnitView.tscn
│  ├─ BattleView.gd
│  └─ BattleView.tscn
├─ BattleRoom.gd
└─ BattleRoom.tscn
```

## 与设计预见的差异

- `SettleBeforeAdvance` 提供「发起施放」和「自动边界」两种入口。`10_InitialSettlement` 只放真正需要统一的回合事实、阶段伤害与期限处理。追击接收器直接调用通用 UseSkill，继续取同一 FIFO，避免嵌套排空。
- 一个 `ResolveEffectSeries.gd` 负责全部段和笔的返回；`TargetDistribution.gd` 负责活人、邻位和 RNG 取样。项目没有为伤害、治疗各自维护一套循环。基础 `apply_power` 与 `balance_energy` 等词直接绑定具名管线，同一读写语义无需每词再造一个转发类。
- `Operations/Contributions` 索引领域拥有者公开的贡献。直接作用、公式募集、延后请求的语义分属不同入口。新增内容可以补词、补领域和公开时点；目录名称与词数均可随这些真实区别调整。
- 时钟与到期归 `Pipelines/PowerLifecycle`。资源耗尽挂载默认力竭的规则归 Energy，阻回精和到期回满由真实 Power 配置。只读条件、实例募集归 Hook，实例响应排序归 `Flows/PowerResponses`。
- `Observer/UltimateCounters.gd` 同时拥有观察入口和首种观察规则。BuildInitialState 按角色装配建立 `table.ultimate_counters`，随候选提交。单次事实沿用 Bus 的有序发布与因果字段，跨步进度沿用现有台面。
- `ReadyUltimates` 受理同窗的一批待发，`InsertUltimate` 复用双方施放与恢复。目标抽样在 `Decision/ChooseBattleTarget.gd`，供普通 AI 和自动预约共同使用。观察窗在 View 内按发布身份回查，就绪事实由没有场景节点的 Session 一样生成。
- 房间内的等待由 Progression 发放，场景输入与可选的观察层放在求解器外。候选对象负责工作副本和因果身份；录制驱动与对照工具在 `tests`，未参与房间装配。

[现行交接词典](<./Battle 要素交接词典.md>) · [完整验收与复现](<./BattleRoom 配置推演与验收.md>) · [原始实施方案](<./BattleRoom 解析器重写方案.md>)
