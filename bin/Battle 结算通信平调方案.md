# Battle 结算通信平调方案

本轮采用**保序重构**。上一轮已经建立 Progression、Decision、Resolution 和 BattleSession 的边界，Flat GUT 与真实房间也有可复验的行为。现在把分散的同步派发和两条跨阶段请求队列收为一个入口，让以后新增 Rule 或 Operation 时有明确的复用路径。每个事件仍从所属阶段发出，每条请求仍在所属边界兑现。

在 Godot 文件树中，沿阶段查**何时交接**，沿 `RuleInterpreter/` 查**规则为何响应**，沿 `Operations/` 查**具体做了什么**，沿 `MessageBus/` 查**交付了什么、谁取走了它**。

## 目标目录

```text
D:\Magical\30_RoomBattel\20_Combat\
├─ BattleSession.gd
├─ BattleUpdate.gd
├─ Decision/
├─ Monitor/
├─ Progression/
│  ├─ Advance.gd
│  ├─ Battle/
│  │  └─ 20_Round/20_Turn/
│  └─ Replacement/
├─ Resolution/
│  ├─ ResolutionContext.gd            持有候选局面、事实、追踪和本次总线
│  ├─ RuleInterpreter/
│  │  ├─ RuleInterpreter.gd           规则匹配、条件和操作执行
│  │  ├─ RuleSchema.gd                 索引阶段契约与配置校验
│  │  └─ RuleContext.gd                读取事件、局面与 Power
│  ├─ MessageBus/
│  │  ├─ ResolutionBus.gd             同步派发与两条请求队列
│  │  └─ Requests/
│  │     ├─ ActionRequest.gd           派生行动与来源
│  │     └─ TurnDamageRequest.gd       回合伤害与来源
│  ├─ Operations/
│  │  ├─ BattleOperations.gd          Rule 和 SkillEffect 共用操作入口
│  │  ├─ RequestAction.gd             生成行动请求
│  │  ├─ RequestDamage.gd             生成回合伤害请求
│  │  └─ RequestDamageShare.gd        向本笔 DamageInstance 提议分摊
│  ├─ Action/
│  │  ├─ 10_Prepare/
│  │  ├─ 20_ResolveEffects/
│  │  ├─ 30_Finish.gd
│  │  └─ ExtraActionScheduler.gd      逐条取出、复核并执行派生行动
│  ├─ Damage/
│  │  ├─ 10_Prepare/
│  │  ├─ 20_AllocateShares/
│  │  ├─ 30_Calculate/
│  │  ├─ 40_AdjustPending.gd
│  │  ├─ 50_Apply/
│  │  ├─ 60_DispatchDamageApplied.gd
│  │  ├─ 70_DispatchUnitDefeated.gd
│  │  └─ 80_Finish.gd
│  └─ ResolveTurnEffects.gd           结清回合伤害批次，再交派生行动
├─ State/
└─ View/
   └─ Playback/
```

数字前缀标记同一父过程的直接时序。调度器、规则解释器、总线和共用入口用纯名称。树中折叠了与本次通信改造关系较小的文件。

## 通信的三条路径

| 交付物 | 发起与接手 | 完成条件 |
| --- | --- | --- |
| 同步规则事件 | 阶段声明事件及契约，调用总线交给规则解释器 | 全部适用规则执行完并返回阶段。同一份事件可写字段上的修改立即可见 |
| 派生行动请求 | `RequestAction` 组装请求交总线。主行动、回合效果、补位入场的现行边界调用同一个调度器 | 调度器按 FIFO 取出，分配派生行动身份并按最新候选复核，执行或记录拒绝 |
| 回合伤害请求 | 起止事件里的 `RequestDamage` 组装请求交总线，`ResolveTurnEffects` 取出当时的伤害批次 | 每笔按入队顺序走完整伤害管线，整批结束后才处理派生行动 |

### MessageBus 和候选局面

一次 `BattleSession.begin()` 或 `submit()` 建立的候选拥有一份 `ResolutionBus`。总线由 `ResolutionContext` 持有，派发时通过参数使用上下文。总线只持有解释器引用、候选内的请求队列和所需计数，避免保留上下文回指。由总线提供同步派发、两种入队、按条取派生请求和一次摘出回合伤害批次的入口。数组由总线独占，调用方可查实际待处理数。消息走这些显式入口，送达与取出都能定位到阶段。

派生行动队列允许消费期间继续追加。已有 A、B，A 执行时追加 C，顺序是 A、B、C。每次候选最多处理 128 条，合法与被拒绝的请求都计入，多个交接点共享同一个计数。上限仍由派生调度器执行。回合伤害按原行为一次摘出批次，批内不插入反击，也不自动递归清下一批。候选失败时请求与候选写入一起丢弃，允许把失败前的实际追踪交给 Monitor。

两种请求各用一个类型。派生行动携带施放者、技能、选定目标和来源事件、规则、Power、可用的父行动与份额身份。回合伤害携带来源、请求目标、生命和精力伤害、来源事件、规则和 Power 身份。入队时分配一个本次提交内唯一的 `request_id`，同一事件同一规则发两条相同请求也能分别追踪。用同一个对象贯穿入队和取出，只在现有追踪和对象转换边界生成必要的值投影。保留原有请求字段与其含义。

### RuleInterpreter 和 Operations

现有同步事件统一走总线公开入口。当前派发点分布在轮与回合起止、补位入场、行动起止以及逐笔伤害的回调。事件 ID 仍由 `ResolutionContext` 分配，总线包住既有的事件建立、记录、规则执行和结束，保留每次派发一条可供 Monitor 分组的事件记录。总线向解释器传递原有的可写事件对象和作用域过滤。锁定前重定向写 `candidate_target`，多条待扣调整累计写 `pending_damage`，阶段在同步调用返回后继续读取。

发出阶段仍声明事件名、可读字段、目标绑定和允许的操作。RuleSchema 索引同一份契约供资源校验和解释器读取。解释器沿用当前的收集顺序、优先级和同优先级顺序，逐条重查 Power 实例、作用域和限频，再按执行时的值判断条件。同一次派发的新增 Power 不进入本次已收集的回调。

`Operations/` 继续供 Rule 与 SkillEffect 使用。即时写入在当前窗口完成。派生行动和回合伤害的操作在入队时完成，后续由调度器或伤害管线复核执行。援护分摊提议只存活到本笔伤害的分摊阶段。逐击伤害沿用 Action 直接调用 Damage，切场、选招提交、发布、播放和退场沿用各自的协议。

### Prepare 和 Finish 的交接

```text
Action 校验 → ActionWindow 扣应扣额度 → Action 付费 → 同步 action_started
  → 逐项 SkillEffect 和逐笔 Damage.Finish
  → Action.Finish：登记技能使用与首领计时 → 同步 action_finished
  → 消费单位 Power、清理 ActionPower → 返回
BattleSession → 派生调度器结清 → 推进侧移动敌方游标 → 稳定窗口或终局

Turn.Prepare / Turn.Finish → 同步派发所属回合事件
  → ResolveTurnEffects 取出回合伤害批次 → 逐笔 Damage.Finish
  → 派生调度器结清 → 推进继续，回合末按原时点扣期限
```

补位先写入站位再派发 `unit_entered`，入场派生链结清后回到原续接位置。行动、轮、回合与伤害的起止继续在原阶段可见。发送事件与阶段收尾完成仍是两个可顺读的时点。
## Monitor 三栏读通信

Monitor 从「左栏 + 显示」改为「左栏 1 + 左栏 2 + 显示」。三个区域依次回答**哪一组通信、这组做了什么、具体读写了什么**。

| 区域 | 内容与联动 |
| --- | --- |
| 左栏 1 · 时序与通信 | 沿现有的轮、回合、行动、伤害、阶段找通信。一个同步事件是一组通信，取出回合伤害批次或派生请求时，在接收方阶段形成对应的交接条目。原有阶段事实仍可从这一栏定位 |
| 左栏 2 · 通信明细 | 选中左栏 1 的通信后，显示这一组的事件送达、规则排除或条件求值、操作结果、请求入队。选中接收方的交接条目后，显示本次取到的请求和相关复核结果 |
| 右侧 · 显示 | 显示左栏 2 当前选中项的事件字段、身份、条件读值、操作前后值、请求内容或拒绝原因。左栏 1 的独立阶段记录可直接在这里查看详情 |

例如，在左栏 1 选择「非命中伤害 → 承伤回调 → 通信 · damage_applied」，左栏 2 会列出 `E 承伤事件`、`C 反击规则的条件`、`A 申请反击` 及实际入队记录。选中 C 后，右侧显示条件读取了谁和什么值。选中入队记录后，右侧显示这份请求及其来源。随后在左栏 1 选择「额外行动调度 → 取出派生请求」，左栏 2 会显示同一份请求及复核，右侧给出拒绝原因或执行结果。

ECA 归到它实际响应的通信条目，同组使用 `event_id`，明细按原始 `sequence` 展示。规则操作的汇总记录可能出现在该操作产生的入队记录之后，通过操作返回的 `request_id` 关联两者。晚一些取出的记录列在接收方阶段，使用同一个 `request_id` 回查。取出时当前事件可能已经结束，分别保留当前身份和来源身份。得到实际行动或伤害身份后，可继续对照已有的事实和 Playback。

Monitor 从 `ResolutionContext` 的同一有序追踪流构建三栏，事件只记一次。左栏 1 切换时更新左栏 2 和详情，原有「最新记录」定位到对应通信组和明细。既有导出字段继续可用，新增通信字段和记录类型。对开场 DOT 的承伤事件，右侧应能看见 `damage_id` 存在、`action_id` 缺失，左栏 2 可查按行动限次的规则以 `trigger_scope_unavailable` 排除。

## 改动范围与迁移顺序

1. 从当前工作区取基线。按《原型开发流程》的命令检查 Godot headless 导入、Flat GUT 全量以及真实房间 `opening`、`finish`、`sharing`。上次通过的 27 项与三条 smoke 是历史证据，本次以实跑为准。 [复验入口](/D:/Magical/原型开发流程.md:76)
2. 将 `Resolution/Rule/` 移为 `Resolution/RuleInterpreter/`，建立 `MessageBus/` 和两类请求。按候选装配总线，把现有规则派发调用、入队和取出一起切到新入口。去掉无需再层层传递的解释器引用，移除旧队列字段及直接访问；现行直接调用链只有一条。保留 Godot 移动脚本的 UID，检查路径引用。
3. `Action`、`Damage`、`ResolveTurnEffects` 和 `Progression` 只做必要接线。`BattleSession` 仍拥有受理、结清和发布，Room、Playback 继续消费原来的发布事实。更新 Monitor 场景、三栏交互及导出、相关测试夹具、受影响脚本的 3G1I 和文档引用。 [文件头约定](/D:/Magical/3G1I.md)
4. 本轮命名收口到 `RuleInterpreter`、`MessageBus`、两种请求及受影响的入口。内容继续使用现行事件 ID、操作 ID 和选择器。成批目录、脚本、类名和运行标识的一致化留到总线验收之后。

## 完成判据

- **单一入口。** 检查活动代码中原有的阶段派发点都走 `ResolutionBus`，派生与回合伤害的请求生产和消费都从总线入口走。援护仍向当前 `DamageInstance` 提议，逐击仍可从 `Action` 直接追到 `Damage`。交付目录、3G1I、交接词典、复验入口一致。 [当前交接词典](</D:/Magical/Battle 要素交接词典.md>)
- **组合用例。** 用隔离的 Flat GUT 用例搭开场两笔 DOT 和承伤反击。第一笔实扣后反击者存活，第二笔击倒他。按行动限次时因缺少 `action_id` 跳过且无派生请求。改按伤害限次后，第一笔能提出请求，两个 `Damage.Finish` 都早于取派生请求，之后按最新局面拒绝该反击。夹具用条件限定只响应第一笔。检查从左栏 1 选择承伤通信后，左栏 2 显示对应的条件、操作或排除，右侧显示实际字段和读写。再沿 `request_id` 对照接收阶段的取出、复核和拒绝，并核对导出。这个用例属于验收夹具，正式内容沿用现行配置。
- **队列测试。** 验证派生链的 A、B、C 动态 FIFO，以及同一候选在多个交接点累计 128 条上限。保留回滚验收，超限后发布局面、步号、额度、费用和 RNG 仍等于提交前，后续候选从空队列开始。保留原有规则排序、重定向、待扣调整、易伤、ActionPower、补位、首领计时及游标顺序断言。
- **复跑真实入口。** Godot headless 导入通过且无项目脚本解析错误，Flat GUT 全量通过。`opening` 和 `finish` 在同一份独立新档分进程执行，`sharing` 用另一份独立新档。用 `sharing` 追踪核对援护、实扣、演出仍对应同一份额。终局重试和回图验证沿用现行流程。
- **交接对照。** 记录一次主行动和一次回合效果的正常入口，从所属阶段、规则事件、操作、请求到实际取出，给出至少一条可核对的路径和追踪。报告与设计的实际差异及仍存在的环境诊断。
