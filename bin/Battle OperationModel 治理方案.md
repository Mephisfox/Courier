# Battle OperationModel 治理方案

## 目标与范围

把新版 1＋3、技能效果顺序、阶段事件、Operation 的执行和交付，以及相关的历史遗留放进一次迁移。验收看开发者能否从内容和目录推演两个机制的叠加，再用三栏 Monitor 对照真实读写和接手顺序。

- **根本性质 · 顺序组合性**。每个交接点说明接手前成立的事实、读写何时可见、请求在哪复核、返回后调用方可依赖什么。
- **引擎中的引擎**。Room 接受 World 的入场快照与结果交付接口。Session 在独立战斗局面中受理选择、推动结算至稳定边界、发布一次结果。Progression 决定下一时点及行动机会，玩家和 AI 交付选择。
- **ECA 解释器**。阶段声明事件契约并同步发出事件。解释器按实际持有者、条件和限次匹配事件响应，然后按序调用 Operation。Power 和 ActionPower 提供响应、公式贡献及实例身份。
- **Operation 模式**。内容用 Operation 配置一项可执行行为，每项操作说明所需输入、写入对象和返回保证。技能效果与事件响应共用操作定义，交付时点由相应流程决定。

本轮也重做遭遇启动、首领选招和计时。正式内容、测试夹具和调用者一次切到新格式。以新档验收，旧开发档可作废，无须做存档数据迁移。保留本轮未指定要调整的战斗行为，按当前源码和改前实跑建立基线。

## 两条调用路径

```text
Session 持有本次候选局面
├─ 受理选择 → 单项行动 → 技能 effects 按配置顺序执行 ─┐
└─ 推进或结算阶段 → 发事件 → MessageBus → ECA ─────┴─→ Operation
   ├─ 即时写入或提交本窗口提议，当前阶段接手
   ├─ 同步调用子结算，等结果返回再继续
   └─ 提交跨阶段请求，接收方到边界取出并复核
```

| 所有者 | 决定的事项 |
| --- | --- |
| Session、Progression | Session 受理并提交候选。Progression 决定轮、阵营回合、补位、行动机会和终局续接。 |
| 技能效果执行阶段 | 固定 `effects` 顺序。执行到某项效果才解析它的目标，结束后再取下一项。保留原选目标与逐击请求目标的区别。 |
| 阶段与 ECA 解释器 | 阶段决定哪些事实已成立、哪些字段及权限开放。解释器收集、排序、复核并逐条求值。 |
| Operation | 持有这项操作的参数、引用和实现。一次调用返回实际读取、状态写入、子结算结果、已提交请求或具体的跳过原因。 |
| MessageBus 与接收入口 | 总线同步送达、保留请求和记录交付。行动链、轮或回合边界、补位各自拥有取出时点与结清保证。 |

## 内容资源和 Operation 入口

1. **技能直接配置有序操作。** `BattleSkill.effects` 直接持有 `BattleOperationSpec` 列表，移除只有 `spec` 字段的 `BattleSkillEffect`。`DealDamage` 进入操作登记，由行动侧供给同步逐笔结算能力，拆除 `ResolveEffects` 里的 `damage` 旁路。每击走完 `Damage.Finish`，再按更新后的候选选下一击。群攻逐笔检查，团队挂载在执行到该效果时读取存活站位。后续效果可继续读取原选目标。 [现行效果分支](/D:/Magical/30_RoomBattel/20_Combat/Resolution/Action/20_ResolveEffects/ResolveEffects.gd:14)
2. **Power 直接配置事件响应。** 用带稳定本地 ID 的 `EventReaction` 表达事件、作用域、条件、优先级、限次与操作序列。移除 `BattleRule` 分组及 Catalog 的平行规则列表。以 Power 定义 ID 加响应 ID 定位配置，限次记录归实际 Power 实例。保留优先级和同优先级的持有者、Power、响应列表收集顺序。同次派发先收集候选，逐条执行前复核，后条能读前条写入，新挂 Power 从后续派发参加收集。使用 `power.holder`、`power.holder_side` 表达原 `rule.owner`、`rule.owner_side`，明确与 `power.source` 的区别。 [阵亡套装现行配置](/D:/Magical/10_Content/Battle/Powers/last_standing.tres:27) · [现行收集](/D:/Magical/30_RoomBattel/20_Combat/Resolution/RuleInterpreter/RuleInterpreter.gd:97)
3. **每种操作有一份定义。** 将分散在 `BattleOperationSpec`、Catalog、技能校验和 RuleSchema 的固有参数及引用类型收归操作登记和对应实现。Catalog 顺着资源引用装入可达内容并校验本场解析结果。技能目标模式、事件白名单、作用域和身份要求由各调用场合声明。条件和操作共用选择器读值，条件判定留在 ECA。通用站位资格回到单位查询，操作执行只需要发起方、可用上下文和来源标识。先查 Godot 的脚本依赖，给 `DealDamage` 的同步伤害能力由调用方提供，避免 `Operations → Damage → MessageBus/ECA → Operations` 的预加载环。 [现行参数转换](/D:/Magical/10_Content/Battle/Definitions/BattleOperationSpec.gd:13) · [Catalog 引用收集](/D:/Magical/30_RoomBattel/10_Prepare/BattleCatalog.gd:102)
4. **按交付去向区分实现。** `ApplyPower`、回精和改计数即时写候选。重定向、待扣缩放和援护提议由本笔伤害窗口接手。援护在派发返回后复核、分摊并扣层。`DealDamage` 同步等待单笔结清。回合伤害请求走总线批次，额外行动走动态 FIFO。首笔 DOT 中申请的反击等整批结清后才按最新候选复核。行动链在当前行动结束并清理 ActionPower 后取派生，补位在入场响应返回后取派生。 [分摊](/D:/Magical/30_RoomBattel/20_Combat/Resolution/Damage/20_AllocateShares/AllocateShares.gd:17) · [回合结清](/D:/Magical/30_RoomBattel/20_Combat/Resolution/ResolveTurnEffects.gd:18) · [当前派生调度](/D:/Magical/30_RoomBattel/20_Combat/Resolution/Action/ExtraActionScheduler.gd:21)

## 事件契约、追踪与历史遗留

- **阶段持有单一事件契约。** 字段、目标绑定、允许操作及其作用域、轮／阵营回合／行动／伤害身份保证，集中在所属阶段的声明。索引和运行派发使用同一份声明。加载时同时检查操作参数和阶段提供的身份。`round_started` 中挂单位 Power 合法，挂 ActionPower 在加载时给出明确错误。`damage_applied` 可挂 ActionPower，实际有行动上下文才执行。回合 DOT 上记录缺失原因，其他合法操作继续按原顺序执行。保留 `once_per` 的必有、有条件、缺失语义。 [现行时点索引](/D:/Magical/30_RoomBattel/20_Combat/Resolution/RuleInterpreter/RuleSchema.gd:10) · [当前挂载](/D:/Magical/30_RoomBattel/20_Combat/Resolution/Operations/ApplyPower.gd:8)
- **在发起处捕获来源并传到底。** 技能调用用行动身份和效果序号，事件调用用事件身份、Power 定义与实例、响应 ID 和操作序号。直接伤害携带效果归属，两项独立伤害效果即使各自从第一击计数，Monitor 仍能分别追到。额外行动、DOT 和援护各用真实请求或窗口身份关联，保留 `event_id`、`request_id`、`action_id`、`damage_id` 和 `share_id` 的现有分工。取出、复核、实扣、发布与播放引用发起时捕获的来源。技能与响应共用操作读写记录，标清即时写入、同步结清、已提交请求、跳过或零变更。 [现行技能效果追踪](/D:/Magical/30_RoomBattel/20_Combat/Resolution/Action/20_ResolveEffects/ResolveEffects.gd:14) · [现行总线记录](/D:/Magical/30_RoomBattel/20_Combat/Resolution/MessageBus/ResolutionBus.gd:15) · [三栏 Monitor](/D:/Magical/30_RoomBattel/20_Combat/Monitor/CombatMonitor.gd:95)
- **底层数值写入和演出各归其主。** 将轮恢复、付费、治疗和实扣共用的资源算术移到单位状态附近，状态运算返回实际变化，由调用方记录事实。承伤倍率的读取、顺序、乘算和舍入放在伤害计算，Power 配置保留数值键和范围。`ChangeCount` 统一交付计数变化和来源，撤掉内容的 `record` 特判和操作内事件表。从事实派生盾位减伤、阵亡套装叠层及大招就绪提示，保留旧演出的对象、数值和顺序。检查 `Heal`、`ChangeEnergy` 的技能特有记录并沿同一交付方式处理。 [资源运算](/D:/Magical/30_RoomBattel/20_Combat/Resolution/Operations/ResourceOperations.gd:9) · [计数特判](/D:/Magical/30_RoomBattel/20_Combat/Resolution/Operations/ChangeCount.gd:8) · [Playback](/D:/Magical/30_RoomBattel/20_Combat/View/Playback/ShotPlayback.gd:95)

## 遭遇启动、首领选招和计时

| 入口 | 接手与交付 |
| --- | --- |
| 遭遇资源 | 声明敌方站位、出手顺序、随机种子、可选的初值覆盖和首轮选招。援护演示把低生命盾位、开场技能和目标偏好集中在自己的遭遇资源。双盾测试遭遇复用同样的配置方式。 |
| `10_Prepare` | 一次校验遭遇、编队、局外修正和本场依赖。构造初始单位与站位，应用初值覆盖、绑定开场候选、初始化计时及 RNG，再把准备好的快照交给 Session。初始 HP 被首帧和参与者记录读到。开战阶段再记录参与者、应用局外精力／充能修正、挂开局 Power，进入第一轮。 |
| 敌方选招 | 普通敌人默认技能 1。瓦尔克的行为配置归角色，声明计时大招周期及平时技能顺序。选择依次尝试已到时且合法的大招、遭遇为该演员声明且此时合法的首轮技能、角色配置的常规技能。当前瓦尔克的常规顺序是技能 2、技能 1。用同一只读函数做可用性判断、预览和提交复核，保留选招及目标原因。 |
| 行动结束与推进 | 计时归实际敌方单位，按该单位已结清的主行动更新。大招重置周期，其他主行动减一至零，发生在 `action_finished` 派发前。派生、拒绝和跳过时计时无变化。敌方排程游标等整条行动链结清后才推进。View 和 Playback 按单位身份读取发布的数据和事实。 |

开场生命覆盖只作用于配置命中的首发单位，数值上限为最大生命，属于初值。开场初始目标优先用在初始站位且未被排除的指定对象，否则按站位选首位可用候选。选招时用这份已绑定的候选，仍合法则直接选择，失效则从此时合法目标按当前种子规则选取。Session 在提交复核通过后才写入候选 RNG，结算失败则一起丢弃。计时归零代表下次选招可以优先尝试大招，费用和目标仍需合法。普通遭遇、演示遭遇和测试遭遇复用相同入口，首领演员由配置寻址。 [现行初值与绑定](/D:/Magical/30_RoomBattel/20_Combat/State/BattleState.gd:77) · [现行选招](/D:/Magical/30_RoomBattel/20_Combat/Decision/EnemyAI/ChooseAction.gd:19) · [计时更新](/D:/Magical/30_RoomBattel/20_Combat/Resolution/Action/30_Finish.gd:26)

## 目录预见

两棵树展示查找路径。实施可合并薄文件、调整命名、补充或缩减文件夹。用真实职责、依赖方向和案例推演决定落点。编号用于同一父过程直接执行的时序。

### 10_Content

内容侧一起重组类型、资源归属和可配置入口。类型集中在战斗定义区，实例配置随角色、装备、遭遇或共享能力。两个入口在 Godot Inspector 里都能直接展开。技能展示有序的 `effects`，Power 展示 `values` 和带名称的 `reactions`，每条响应展开自己的条件和有序操作。OperationSpec 留在调用它的资源内，共用定义通过引用接入本场 Catalog。

```text
D:/Magical/10_Content/
├─ Battle/
│  ├─ Definitions/
│  │  ├─ BattleSkill.gd
│  │  ├─ BattleOperationSpec.gd
│  │  ├─ BattleEnemyPolicy.gd
│  │  ├─ Power/
│  │  │  ├─ BattlePowerDefinition.gd
│  │  │  ├─ BattleEventReaction.gd
│  │  │  └─ BattleValueDefinition.gd
│  │  └─ Encounter/
│  │     ├─ BattleEncounter.gd
│  │     └─ BattleEncounterSetup.gd
│  ├─ Shared/
│  │  ├─ Skills/              防御、两连、通用攻击与回精
│  │  └─ Powers/              guard_cover.tres、shield.tres
│  └─ Encounters/
│     ├─ regular.tres
│     └─ GuardDemo/
│        ├─ guard_demo.tres
│        └─ Skills/demo_opening.tres
├─ Characters/
│  ├─ CharacterDefinition.gd / BattleLoadout.gd
│  ├─ Ally/<角色>/             身份、战斗配置、专属技能或 Power
│  └─ Enemies/<敌人>/          身份、战斗配置、专属技能及使用到的行为配置
│     └─ 瓦尔克/              enemy.tres、combat.tres、enemy_policy.tres、Skills/
├─ Equipment/
│  ├─ GuardPlate/Powers/guard_plate.tres
│  └─ LastStanding/Powers/last_standing.tres
├─ Gacha/
└─ NewGame/
```

- 防御技能引用共享的「受到援护」Power。盾位共用被动继续从各自 `combat.tres` 引用。护卫甲和阵亡套装归装备，阵亡套装在资源内并列展示两条通过计数接续的响应。清理相关资源内沿用旧层级的 `rule_*` 引用标签。 [防御配置](/D:/Magical/10_Content/Battle/Skills/guard.tres:3) · [阿尔班战斗配置](/D:/Magical/10_Content/Characters/Ally/阿尔班/combat.tres:3) · [阵亡套装](/D:/Magical/10_Content/Battle/Powers/last_standing.tres:27)
- 瓦尔克的战斗配置引用同目录行为资源。打开遭遇能看到站位、出手顺序及开场覆盖，打开瓦尔克能看到常规选招和大招周期。普通与演示遭遇共用瓦尔克的行为，演示的两连技能归该遭遇。 [瓦尔克战斗配置](/D:/Magical/10_Content/Characters/Enemies/瓦尔克/combat.tres) · [当前援护演示](/D:/Magical/10_Content/Battle/Encounters/guard_demo.tres:15)

### 战斗房间

```text
D:/Magical/30_BattleRoom/      当前目录名为 30_RoomBattel
├─ BattleRoom.gd / BattleRoom.tscn
├─ 10_Prepare/              BattleInput、BattleCatalog、PrepareEncounter
├─ 20_Combat/
│  ├─ BattleSession.gd / BattleUpdate.gd
│  ├─ Decision/             PlayerOperation、敌方选招与目标策略
│  ├─ Progression/          Battle → Round → Turn → ActionWindow、Replacement
│  ├─ Resolution/
│  │  ├─ ResolutionContext.gd
│  │  ├─ ResolvePhaseEffects.gd / ResolveEntryEffects.gd
│  │  ├─ Action/            行动链、付费、效果顺序、Finish、派生调度
│  │  ├─ Damage/            准备、分摊、计算、调整、实扣、承伤、阵亡、Finish
│  │  ├─ ReactionInterpreter/  匹配、限次、条件、配置校验
│  │  ├─ MessageBus/        事件契约索引、同步派发、回合伤害及派生请求
│  │  └─ Operations/        登记、DealDamage、StateWrites、DamageWindow、Requests
│  ├─ State/                局面、轮、回合、单位资源、Power 和敌方计时
│  ├─ Monitor/              时序与通信 → 通信明细 → 实际字段与读写
│  └─ View/Playback/        发布事实的表现
└─ 30_Finish/               终局结果交付与失败重试
```

## 迁移与验收

1. **记录改前基线和推演。** 用正式内容及现有夹具跑 Godot headless 导入、Flat GUT 全量和真实房间 `opening`、`finish`、`sharing`。`opening` 和 `finish` 分进程共用一份独立新档，`sharing` 用另一份。保存实际日志与关键追踪，再开始实现。 [现行命令](/D:/Magical/原型开发流程.md:81)
2. **一次切换 `10_Content` 和运行入口。** 迁移正式技能、Power、角色战斗配置、敌方行为和遭遇布局，并同步迁移测试 `.tres`、构造器、测试对 Catalog 的查询和实际显示的追踪。搬移脚本时带同名 `.gd.uid`，保留原资源 UID，更新地图、项目设置、场景、脚本和测试的显式路径。扫描现行内容、运行代码和测试中的旧类型与旧资源引用，检查 Godot 导入日志中的解析、资源路径和 UID 诊断。按新契约更新《Battle 要素交接词典》《原型开发流程》及受影响脚本的 3G1I。追踪格式发生不兼容变化时升级导出格式版本，并更新文档示例和相关断言。 [追踪导出](/D:/Magical/tests/support/battle_trace_export.gd:7) · [地图引用](/D:/Magical/20_World/40_Map/Map.tscn:23)
3. **先推演，后对照三栏 Monitor。** 每例标明配置入口、发出时点、Operation、接手阶段、读写身份和预测结果。保留实际追踪供复核。

   | 验收案例 | 要看到的顺序 |
   | --- | --- |
   | 两连后挂易伤 | 两笔 `Damage.Finish` 都早于挂载。原选目标仍活才挂给它，第二击改目标也保留原选目标身份。对照命中挂载可进本击公式、承伤挂载从后续伤害生效。双独立伤害效果能各自追到所属效果。 |
   | 回合 DOT 接反击 | 按行动限次时，DOT 具备伤害身份，缺少行动身份，响应明确跳过。按伤害限次时，首笔入队，整批 DOT 结清后按同一请求 ID 复核，第二笔击倒反击者则拒绝。成功的派生行动另有自己的行动身份。 |
   | 援护两连与双盾 | 提议在本笔结清，按份额复核、分摊、扣层、计算、实扣。全部份额实扣先于承伤回调。第二击按最新资格重新计算。沿同一 `share_id` 对照配置来源、实际损失和演出。 |

4. **核对新边界和现有回归。** 覆盖轮开始拒绝 ActionPower、承伤按实际行动上下文处理、同优先级前写后读、ActionPower 覆盖整次两连且先于派生清理、补位先申请后补充能、动态 FIFO、跨入口累计 128 条上限、失败回滚及成功一次发布。核对普通敌人与首领、开场指定目标及失效回退、初值覆盖、计时归零和重置、派生不推进计时、RNG 预览与拒绝回滚、计时早于行动结束回调且游标晚于派生。用真实房间复验退出重开、终战保存失败重试和回图。 [DOT 组合](/D:/Magical/tests/silver/test_combat_timelines.gd:222) · [两连后挂载](/D:/Magical/tests/silver/test_combat_timelines.gd:524) · [补位组合](/D:/Magical/tests/silver/test_battle_core.gd:548)

交付实际目录和入口、改前与改后的结果、三组推演及对应追踪、方案偏差与剩余诊断。
