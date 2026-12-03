# Battle 推进与结算重写方案

本轮在 `D:/Magical` 整体重写战斗房间的运行链。打开目录要能回答三个问题。谁拥有下一次行动机会，玩家或 AI 如何作出选择，选中的行动怎样改变局面。再按一次实际指令，在 Monitor 里核对每段交接的输入、读写和产出。

## 范围与访谈决定

- 纳入 `BattleRoom.gd` 和 `BattleRoom.tscn`。房间负责接线、入场、提交选择、播放和退场。保留场景的正常交互入口和现有布局，按需要调整信号接线。
- 敌方主行动和整条派生链结清后，推进侧才移动敌方排程游标。首领大招计时按原先的首领主行动结算，仍在 `action_finished` 前更新。
- 本轮把选招目标、本击请求目标、锁定目标和实际承伤者作为不同事实表达，迁移相关 Rule、Monitor、Playback 和测试读取。
- 房间结果提交、保存反馈和同一份结果的重试放入 `30_Finish`。World 仍负责提交档案。中途退出丢弃本场局面，重新进入从开局开始。
- `Operations/` 沿用现有目录和配置用法，适配新交接即可。PO、敌方 AI 和阶段事件在各自入口表达。本轮到这些入口和交付为止，统一的触发源管理留待下一轮。我方 AI 只留可替换的决策入口，以测试决策源检验合同。

## 房间与战斗目录

```text
D:/Magical/30_RoomBattel/
├─ BattleRoom.tscn
├─ BattleRoom.gd
├─ 10_Prepare/
│  ├─ BattleInput.gd
│  ├─ BattleCatalog.gd
│  └─ BattleUnit.gd
├─ 20_Combat/
│  ├─ BattleSession.gd                     开局、受理、结清与发布的共享入口
│  ├─ BattleUpdate.gd                      已发布的前后局面、有序事实和追踪
│  ├─ Progression/
│  │  ├─ Advance.gd                       推进到行动、待补位或终局
│  │  ├─ Battle/
│  │  │  ├─ 10_Prepare.gd
│  │  │  ├─ 20_Round/
│  │  │  │  ├─ 10_Prepare.gd                开轮、回精、刷新常规额度
│  │  │  │  ├─ 20_Turn/
│  │  │  │  │  ├─ 10_Prepare.gd            建立阵营回合，结清开场效果
│  │  │  │  │  ├─ 20_ActionWindow/
│  │  │  │  │  │  ├─ ActionWindow.gd       查询机会、扣额度、更新敌方游标
│  │  │  │  │  │  └─ ActionOpportunity.gd 行动资格和窗口身份
│  │  │  │  │  └─ 30_Finish.gd             结清阵营回合末效果和期限
│  │  │  │  └─ 30_Finish.gd                 结清轮末效果和期限
│  │  │  └─ 30_Finish.gd                   写入胜方和局内终局事实
│  │  └─ Replacement/
│  │     ├─ Offer.gd
│  │     ├─ Enter.gd
│  │     └─ Defer.gd
│  ├─ Decision/
│  │  ├─ BattleIntent.gd                   行动、补位或暂缓的选择
│  │  ├─ PlayerOperation/TargetSelection.gd
│  │  └─ EnemyAI/ChooseAction.gd
│  ├─ Resolution/
│  │  ├─ ResolutionContext.gd              本次候选、请求队列、事实和追踪
│  │  ├─ ResolveTurnEffects.gd             结清轮与阵营回合时点效果
│  │  ├─ Action/
│  │  │  ├─ ActionResolver.gd
│  │  │  ├─ ActionInstance.gd
│  │  │  ├─ ActionPowerInstance.gd
│  │  │  ├─ ExtraActionScheduler.gd
│  │  │  ├─ 10_Prepare/
│  │  │  │  ├─ 10_Validate.gd
│  │  │  │  └─ 20_PayAndStart.gd
│  │  │  ├─ 20_ResolveEffects/
│  │  │  │  ├─ ResolveEffects.gd
│  │  │  │  └─ SelectHitTargets.gd
│  │  │  └─ 30_Finish.gd
│  │  ├─ Damage/
│  │  │  ├─ DamageResolver.gd
│  │  │  ├─ DamageInstance.gd
│  │  │  ├─ 10_Prepare/
│  │  │  │  ├─ 10_Request.gd
│  │  │  │  ├─ 20_LockRecipient.gd
│  │  │  │  └─ 30_ConfirmHit.gd
│  │  │  ├─ 20_AllocateShares/
│  │  │  │  ├─ AllocateShares.gd
│  │  │  │  └─ DamageShare.gd
│  │  │  ├─ 30_Calculate/
│  │  │  │  ├─ Calculate.gd
│  │  │  │  └─ ReadDamageTaken.gd
│  │  │  ├─ 40_AdjustPending.gd
│  │  │  ├─ 50_Apply/
│  │  │  │  ├─ Apply.gd
│  │  │  │  └─ DamageResult.gd
│  │  │  ├─ 60_DispatchDamageApplied.gd
│  │  │  ├─ 70_DispatchUnitDefeated.gd
│  │  │  └─ 80_Finish.gd
│  │  ├─ Rule/
│  │  │  ├─ RuleSchema.gd
│  │  │  ├─ RuleContext.gd
│  │  │  └─ RuleInterpreter.gd
│  │  └─ Operations/                       现有登记、执行脚本及共用资源运算
│  ├─ State/
│  │  ├─ BattleState.gd
│  │  ├─ RoundState.gd
│  │  ├─ TurnState.gd
│  │  └─ Unit/
│  │     ├─ UnitState.gd
│  │     └─ Power/
│  │        ├─ PowerInstance.gd
│  │        ├─ Attach.gd
│  │        ├─ Consume.gd
│  │        └─ Tick.gd
│  ├─ View/
│  │  ├─ 战斗场景与控件
│  │  └─ Playback/ShotPlayback.gd
│  └─ Monitor/
│     ├─ CombatMonitor.gd
│     └─ CombatMonitor.tscn
└─ 30_Finish/
   ├─ BattleResult.gd
   └─ DeliverResult.gd                     提交结果、保存反馈和重试
```

编号只给同一父过程直接执行的步骤或子过程，在该层从 `10` 起排序。共享入口、数据对象、调度和按需分支使用职责名称。PO 通过 Godot 控件接收交互，按台面现有行为保留目标记忆和确认。未来的 `Decision/AllyAI` 在接入自动战斗时创建。

## 数据归属与交接

| 入口 | 最终负责的事实 | 交给谁 |
| --- | --- | --- |
| `Progression` | 轮、阵营回合、推进位置、窗口资格、常规额度、敌方排程、补位和局内终局 | 向决策侧交 `ActionOpportunity`，向结算侧交轮、回合和入场时点 |
| `Decision` | PO 的交互和选择记忆，AI 的选招策略和随机提案 | 向 `BattleSession` 交 `BattleIntent` |
| `Resolution` | 已受理的行动、技能费用与效果、伤害、ECA、派生请求和行动级 Power | 向推进侧交结清的候选事实和可继续的局面 |
| `State` | 局面数据及其基础写入操作，单位 Power 实例和身份 | 根据阶段指示更新对应数据 |
| `BattleSession` | 已提交局面、台面与步号校验，稳定边界提交 | 向房间交 `BattleUpdate`，拒绝时交错误及追踪 |
| `BattleRoom` | Godot 场景信号、窗口交互、播放与退场接线 | 向 View 和 Monitor 交发布事实，向 `30_Finish` 交终局 |
| `30_Finish` | 同一份 `BattleResult` 和 World 的交付反馈 | 向 World 提交通关结果，向房间交确认或可重试反馈 |

`BattleSession.begin()` 和 `submit()` 各在对应入口创建一份候选局面。推进、行动、伤害和规则在同一份候选上接续写入。到达行动窗口、待补位或终局才提交一次。拒绝指令、派生链超限或后续阶段明确失败时，丢弃候选，步号、额度、费用和 RNG 仍对应原已提交局面。发布的前后局面、事实和追踪是脱离运行态的视图。`ActionOpportunity` 从稳定局面导出，沿用台面、步号和回合身份。窗口可用性从推进位置和局面推导，所有写入沿一条路径完成。

### 普通指令和敌方排程

```text
稳定窗口 → PO 或 AI → BattleIntent → BattleSession
  → 校验窗口与行动 → ActionWindow 扣应扣的常规额度
  → Action 付技能费用并发 action_started → 效果、伤害、Action.Finish
  → 派生链结清 → ActionWindow 结清排程 → Advance
  → BattleSession 发布 → 房间播放 → 下一次选择或终局交付
```

1. PO 处理预选、改选、确认与房间内目标记忆。记忆按施放者和敌我侧保存，手动改选沿用现有更新行为，只有确认才提交或形成目标确认记录。敌方 AI 从已发布机会选技能和目标。决策来源只用于控制权和追踪。普通、即时、派生属于行动规则。
2. `BattleSession` 受理台面与步号。窗口资格由推进侧提供，技能和目标、限次、费用由行动侧复核。选项查询和受理使用同一组核心资格判断。敌方两次选招共用纯选择函数，预览只读，提交从当前窗口和候选 RNG 重算并复核施放者、技能、目标，通过后才接纳计算出的 RNG。敌方排程者存活但没有合法普通行动时，由推进侧跳过该排程位置并记录原因。房间按已发布窗口决定控制权。
3. 复核通过后，普通我方行动先由窗口扣一次常规额度，再由行动扣技能费用。`action_started` 可读两笔写入。即时行动沿用窗口资格、费用与限次，保留常规额度。派生行动执行前按最新候选复核，有自己的行动 ID，沿触发它的阵营回合执行，保留常规额度与敌方排程位置。
4. 主行动结束前结清全部技能效果和逐笔伤害。`action_finished` 响应及 Power 消费结清后，派生调度器迭代执行请求。敌方主行动的排程位置在整条链后前进一次。首领大招计时在该首领主行动的结束回调前更新，承伤与阵亡回调沿用现行先后。

### 轮、阵营回合和补位

整轮由我方回合和敌方回合组成。开轮、阵营回合起止和轮末都有所属阶段。阶段先建立该时点应成立的状态，直接调用 ECA。相关 DOT 和派生请求由 `ResolveTurnEffects` 结清，控制回到推进侧。回合末与轮末效果先结清，再按相应身份扣期限。

`Replacement` 在完成的行动链或回合效果后判断是否开放补位，保留唯一恢复位置。接受补位先写站位，再派发 `unit_entered` 并结清入场派生效果。暂缓沿用当前规则，之后的玩家窗口可再补位。替补沿用正常额度发放时点。开场 DOT 造成暂停时，补位后恢复同一阵营回合和行动位置。敌方结束 DOT 造成暂停时，继续到轮末。终局优先次序沿用现行判定。

### 伤害、目标和 Power

| 建立的位置 | 字段 | 含义 |
| --- | --- | --- |
| `ActionInstance` | `selected_target` | 出招时选中的单位。技能的群体目标范围独立表达 |
| `Damage/10_Prepare` 的请求 | `requested_target` | 行动、DOT 或其他发起者送来的本笔目标。逐击换目标时可以与选中对象不同 |
| `Damage/10_Prepare` 的锁定 | `locked_target` | 重定向结清后本击锁定的对象，命中确认和分摊从这里接续 |
| `Damage/20_AllocateShares` 与 `50_Apply` | `recipient` | 每份伤害承担者，按 `share_id` 找到同份额的实际损失 |

`DamageInstance` 持有一次请求和锁定结果。分摊阶段为每个接收者生成份额，计算与调整待扣后由 `50_Apply` 写入实扣并形成该份 `DamageResult`。`DamageShare` 持有这个唯一结果，承伤、阵亡、Monitor 和 Playback 从同一结果取值。事件只暴露该时点已成立的事实。Rule 的 `target` 作用域按各事件声明绑定，行动开始和结束指向选招对象，确认命中和分摊提报指向锁定目标，待扣与承伤指向当前份额，阵亡指向实际阵亡者，补位入场指向实际入场者。重定向窗口若需要暴露尚可修改的候选，要与已锁定字段分别表达。RuleSchema 和解释器使用同一份事件契约。迁移阵亡套装等已有内容时同时核对目标、阵营与作用域。命中易伤能影响本笔，承伤挂易伤从下一笔起生效。

单位 Power 挂载、期限和实例修改归 `State/Unit/Power`。ActionPower 随执行中的 `ActionInstance` 存续。伤害阶段决定哪些 Power 值被读取、哪些实例实际参与。分摊、承伤、行动结束和时间边界各自负责发起对应的层数、次数或期限扣减，实例更新复核精确的身份。规则解释负责筛选、条件、优先级、触发计次和调用现有操作。阶段拥有事件字段和操作权限，RuleSchema 作为索引和配置校验入口。

### 房间播放与终局

房间用发布前后局面和有序事实驱动播放。播放中锁定输入，完成或跳过后从已发布的窗口打开玩家选择、提交敌方选择或交付终局。过期播放回调沿现有身份复核。Monitor 使用同一个 `command_id` 关联确认、结算、拒绝或发布和动画，按 `turn_id`、`action_id`、`damage_id`、`share_id` 与 `power_instance_id` 向内追踪。

局内终局先发布和播放，房间再把关卡及胜方交给 `30_Finish`。保存失败保留同一结果和上一版 World 档案，重试这份结果。World 接受后返回地图，首次通关只写入一次。普通行动与中途退出不触发档案写回。

## 内容结构

```text
D:/Magical/10_Content/
├─ Battle/
│  ├─ Definitions/
│  │  ├─ BattleSkill.gd / BattleSkillEffect.gd
│  │  ├─ BattlePowerDefinition.gd / BattleValueDefinition.gd
│  │  ├─ BattleRule.gd / BattleOperationSpec.gd
│  │  └─ BattleEncounter.gd
│  ├─ Encounters/                          demo_opening / guard_demo / regular
│  └─ Shared/
│     ├─ Skills/                           single / flurry / recover / guard / power_hit / power_ultimate
│     └─ Powers/                           guard_cover / shield
├─ Characters/
│  ├─ CharacterDefinition.gd / BattleLoadout.gd
│  ├─ Ally/                                各角色的 character.tres、combat.tres 和已有专属 Skills
│  └─ Enemies/                             各敌人的 enemy.tres、combat.tres 和已有专属 Skills
├─ Equipment/
│  ├─ GuardPlate/Powers/guard_plate.tres
│  └─ LastStanding/Powers/last_standing.tres
├─ Gacha/                                  GachaPool.gd / standard_pool.tres
└─ NewGame/                                NewGameDefaults.gd / defaults.tres
```

角色与装备拥有各自内容，共用资源留在 `Battle/Shared`。技能持有有序的 SkillEffect，Power 持有值和 ECA Rule，SkillEffect 与 Rule 引用 OperationSpec。保留现有角色、装备、遭遇路径及存档引用，按新语义迁移必要字段和测试资源。找援护时，从阿尔班战斗配置进入防御技能，再到 `guard_cover` 的规则提报，最后到 Damage 的分摊与实扣复核。 [防御技能](/D:/Magical/10_Content/Battle/Skills/guard.tres) · [援护 Power](/D:/Magical/10_Content/Battle/Powers/guard_cover.tres)

## 实施与验收

先跑现行导入、Flat GUT 和独立档房间验收，记录实际基线。在工作区完成一套完整切换。按阶段内调用、房间接线、资源迁移、观察验证打通同一条生产路径，交付时由正常入口运行新结构。随实现更新四行文件头、原型开发流程和 Battle 要素交接词典，修正其中已经过时的路径。 [3G1I](/D:/Magical/3G1I.md) · [复验入口](/D:/Magical/原型开发流程.md:73) · [要素交接词典](</D:/Magical/Battle 要素交接词典.md>)

| 验收 | 通过条件 |
| --- | --- |
| 资格、RNG、发布 | 同一机会由 PO 或测试决策源返回同形意图。重复预览纯读。过期、非法及后续失败保留已提交局面。合法指令只发布一次。 |
| 排程与回调 | 验证 `action_started` 可读额度和费用。主敌方结束回调、派生链和游标前进的顺序符合决定。首领计时在原时点可读。即时与派生保留常规额度。 |
| 援护与目标 | 两次攻击逐笔结清，首击援护者倒下时次击重查。两位盾可分别分摊生命和精力，超额按比例缩放，原有取整和消耗语义保持一致。记录能区分选招对象、请求对象、锁定对象、份额接收者。所有实扣先于承伤和阵亡回调。 |
| 易伤与 ActionPower | 命中确认挂易伤能影响本击，承伤挂易伤只影响后续。失败施加不泄漏至下一目标。行动 Power 覆盖整次两连并在派生行动前退出，单位 Power 行动计次与伤害计次分别验收。 |
| DOT 与补位 | DOT 共用实扣、承伤与阵亡，跳过命中及援护。开场 DOT 补位续同一回合且只触发一次。回合尾 DOT 补位后到轮末。开场 DOT 能直接结清至终局。 |
| 生产房间 | `opening` 和 `finish` 在独立的同一份测试档分两进程跑通，`sharing` 使用另一新档。验证大厅、抽卡、编队、地图、目标记忆、实盘分摊、补位、退出重开、保存失败重试、回图和 Monitor/Playback。 |

Godot headless 导入须无项目脚本解析错误。Flat GUT 跑 `--all`，以执行结果报告通过数。用实际房间 smoke 验证演出与存档。默认档案不参与测试。重点补足当前测试覆盖不到的决策替换、失败零提交与敌方游标新时序断言。 [现有战斗核心](/D:/Magical/tests/silver/test_battle_core.gd) · [现有战斗时序](/D:/Magical/tests/silver/test_combat_timelines.gd) · [真实房间测试](/D:/Magical/tests/battle_room_smoke.gd)
