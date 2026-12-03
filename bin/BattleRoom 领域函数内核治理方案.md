# BattleRoom 领域函数内核治理方案

> 实施结果见[领域函数内核验收](<./BattleRoom 领域函数内核验收.md>)。本方案中的“现有”指实施前的执行树基线。

本轮施工目标是把玩家或 AI 的选择、当前局面和已有 Power，变成开发者能从入口函数推演、能用实际读写复核的一次求解。开发者可以回答三个具体问题：哪一份文件决定跨域先后，哪个函数决定一次领域写入，子响应结束后从哪里继续。施工提示见[配套 Goal Mode Prompt](<./BattleRoom 领域函数内核治理 Goal Mode Prompt.md>)。

## 1. 施工边界与设计依据

| 1+3 | 在工程里的落点 |
|---|---|
| 顺序组合性 | Manager 入口函数的调用顺序实际生效。跨域组合归最近的共同父 Flow，本域阶段组合归该域。有第二段、第二个目标或子响应时，读者能找到读取局面的时刻和控制权返回点。 |
| 引擎中的引擎 | World 提供入场配置，Session 隔离候选、提交结果，Progression 开放选择窗口。解析内核用普通 GDScript 同步运行，同一输入可在无 View 的 Session 复现。 |
| ECA | Flow 在具名位置开放已成立的事实。Power 以该事实和当前局面判断资格，获准后执行配置效果。公式贡献由所属域在计算点读取。 |
| Operation 模式 | Skill 与 Power 配置同一套动词、操作对象、参数与已开放时点。默认规则与配置效果进入同一条生产主链。增补新词以作者要表达的行为为依据。 |

采访已确认拼写为 **`FlowManager_` 和 `ResolveManager_`**。两类 Manager 只管通信拓扑。顺序用入口函数与关键读写记录核对。本轮以架构为验收对象；正式内容乃至已确认玩法可以暂撤。实施者记录撤下的能力、配置去向和验证同一架构性质的替代案例。旧实录可出题，旧实现恰好形成的顺序没有兼容优先权。敌方大招计数、主动 Observer／公共 Draft、Round／Turn／Action 待办重设计另议；现有只读观察窗可用于比对。

## 2. 顺序、规则和通信各归哪里

| 位置 | 它拥有的工作 | 人打开文件能看到什么 |
|---|---|---|
| `Resolution.gd` | Session／Progression 可调用的具名结算入口 | 施放、开轮、收 Turn、补位等入口各自直接转交的 Flow。 |
| `FlowManager_` | Flow 的通信拓扑 | 何时调用业务步骤、子 Flow 或完整领域入口，把哪次返回值交给谁，在哪里结清同步响应、处理失败和继续。 |
| `ResolveManager_` | 一个领域内部的通信拓扑 | 依次调用哪些 Hook 和本域步骤，如何把读取结果交给公式、把裁决交给写入、向调用方返回实际值。 |
| `Flow_` | 属于流程的具体工作 | 如从配置和当前席位取得本段目标、捕获本次响应者、复核一条延后施放。流程所需的业务判定与实例操作在这里实现。 |
| `Resolve_` | 属于一个领域的具体规则 | 如从精力上限算出实际变动并写入、根据扣后精力计算失血、消耗已采纳的 Power 次数。域内私有函数和局部值由实现自行组织。 |
| `Hook_` | 一个具体、可配置的读取位置 | 读哪些适用贡献、按什么单位和来源交回；贡献是否被采纳、何时实际消耗由相应裁决与写入负责。 |
| `Op_` / `Validate_` | 解释一条配置动词／内容装载时检查这条配置 | Skill 或 Power 实际拥有的操作数、时点允许的词与字段。出队时复核目标属于运行期的 `Flow_`。 |
| `DD_` 等双大写字母缩写 | 某条 Flow 所有的跨域通信值，放在该 Flow 目录 | 每种载体可指出生产者、接收者、单位、可用时刻和必要身份。交付值由接收方读取，域内暂存留局部。 |

例如“精力减到零是否触发力竭”是业务判定，交给具体规则产生判定结果；“判定成立后，何时将已绑定的力竭定义交给 Power 域”是 FlowManager 的边。Manager 可把上一站返回的判定用于分支，夹逼数值、筛目标、评估 Power 条件、改角色状态等操作必须在对应实现中可定位。仅有一次本域写入且没有内部编排需求时，父 Flow 可以直接调用该域完整的 `Resolve_` 入口。无需制造等长的 Manager／步骤对、空基类或空目录。

**两种自然命名的目录。** `RuntimeState/` 放 `ActionInstance`（一次行动的身份、已接纳支付、行动 Power）、`PendingRequests`（一批跨边界兑现的请求）、`ResolutionLimits`（一次候选共用的终止预算）。`SharedRules/` 放 `Selectors`、`PowerContributionReader`、`FactContractIndex`、`FactRecorder`，对应配置取值、读取挂载贡献、查询生产者声明、记录已成立事实。记录器与候选的事实编号/冻结职责若能完全合并，保留一个实现即可。SharedRules 中的事实记录、读取和索引均无权启动下一条规则。

**交接以函数签名落地。** 例如 `DD_Request` 从绑定处交给一笔伤害 Flow；`EC_ActualChange` 从精力 Flow 返回给支付者、受击或交付处，包含请求量、实扣／实回及相应扣后值；`FU_Request` 从 Power 申请处交给待办及兑现方。事实经多个领域交给同一个响应入口时，可在响应 Flow 下共用 `PR_PublishedFact`，携带事实身份、该时点声明与已冻结的实际字段，避免各域复制同一份事实结构。域可以引用 Flow 目录下的交接值类型，调用其他域的权力仍属父 Flow。写入方返回实际结果，消费者从签名取得，缺少前置产物时显式失败。身份、成功零变化、合法跳过和求解失败要能区分。

已提交的战局仍由 Session 管理。一次调用的临时量、候选的可回滚状态与用于交接的值具有不同寿命。领域写入可操作候选内自己负责的状态，向上交回实际变化。传递整个可变 `frame`、再从候选全局槽偷读“上一笔结果”，会让跨域依赖重新消失。事实可供多个 Flow 读取；公布事实和开放响应在调用处分别可见。

## 3. 从接口看一次真正的执行

**判断一段代码归谁，先看它是否需要解释上下文。** Manager 可以传递候选、调用作用域和具名的结果；由哪位角色、哪些 Power、哪个数值决定接下来还有没有工作，由具体步骤计算。Manager 只认“下一项已给出／结束／失败”等交接结果，按约定调用并等子流程返回。回合、存活、席位、费用、层数、触发资格和 RNG 的业务含义均在实现中。这样能把顺序写在运行入口，又能独立修改选择下一项的规则。

**两段群疗。** 以下为入口结构示意，`取…` 代表向具体步骤取一个结果。实施使用普通同步 GDScript；调用失败沿候选退出。游标是本次调用的局部对象，嵌套进入时各自持有。

```text
FlowManager_EffectSeries
  每次向 Flow_EffectSegments 取下一段
    每次向 Flow_EffectTargets 取本段下一笔
      调用对应单笔 Flow，等待该笔以及获准的同步响应返回
    本段目标用尽，回到取段处
```

`Flow_EffectTargets` 读取局面并实现取样策略。群体可以在段首确定席位，再于每笔前复核；弹射需要看到前一笔及其响应后的局面才选下一位。Manager 入口不会出现 `alive`、席位筛选、RNG 调用或某个技能 ID。对甲乙都合法的两段群疗，可由入口预报「甲乙、甲乙」。不要在进入 Manager 前就展开整招未来的目标。这个例子同时适用于 Skill 和 Power 发起的同类效果。

**一笔涉及精力和生命的伤害。** `Op_DealDamage` 绑定实际操作数得到 `DD_Request`。`FlowManager_DealDamage` 将请求交给攻击和分配领域，取得本笔分配；再把各承受者的精力请求交给 `FlowManager_EnergyChange`，收齐实际回执后，才逐份调用 `ResolveManager_HealthLoss`。生命域取得本份的扣后精力、观察本域 Hook、裁决并写回实际失血。伤害 Flow 在具名交付点记录事实、调用 Power 响应；同步子调用全部返回后，控制权回到本笔，再回效果展开。即使将来撤下援护，一个承受者的这条顺序仍可验证。

精力 Flow 内部也有两级：精力域裁决实际增减 → 由规则从实际变动得出本次充能请求 → 充能域裁决实际写入 → Flow 汇合结果。支付者可以先记账再开放响应，单笔受击可以在约定交付点再开放响应。它们复用同一次结算回执。把公式、阈值、充能换算或“只有受击才……”塞入 Manager，将失去这条分工。[现有边界交点](./30_BattleRoom/20_Combat/Resolution/Flows/Domains/Damage/SettleShareEnergy.gd) · [现有精力回执](./30_BattleRoom/20_Combat/Resolution/Flows/Domains/Energy/FinishEnergyChange.gd)

**ECA 的反馈边。** `FlowManager_PowerResponses` 显式连接捕获、排序、逐实例复核、占用触发资格、执行配置效果及返回；具体条件、排序键、次数和来源由 `Flow_` 或相应领域写入实现。Operation 绑定保留 Skill 施放者、Power 持有者与事件承受者各自的身份。针对内容动词的有限分派放在效果入口的一个可查位置，分支直接调用相应函数。公式 Hook 只回交贡献和来源。派生施放申请先提交 `FU_Request`，稍后由外层按边界复核；追加 Turn 交 Progression。Power 可以同步引发新效果；新的玩家／AI 选择仍由 Progression 在既定窗口开放。

解决运行时重入和解决 GDScript 装载依赖是两件事。实际调用可以回到同一个效果入口；每笔的作用域、父因果和候选预算须在进入、失败与返回时正确恢复。载体只依赖所需数据类型；事实声明由生产者所有、索引只引用声明，避免以互相静态初始化的 Manager、Catalog、Validator 形成脚本装载环。以编辑器导入和嵌套机制实跑分别检验。不得用总线、`call(名字)`、通用 Callable 表或给候选加 `resolve_rule` 后门来消解依赖。

## 4. 预见目录

以下列出可据以定位实现的主干。`Flows/` 下的编号用于浏览，运行顺序由入口函数执行。子树数量允许随领域拆合。

```text
30_BattleRoom/20_Combat/Resolution/
├─ Resolution.gd
├─ Flows/
│  ├─ 10_UseSkill/        FlowManager_CastSkill.gd, Flow_AccountForPayment.gd
│  ├─ 20_EffectSeries/    FlowManager_EffectSeries.gd, Flow_EffectSegments.gd, Flow_EffectTargets.gd
│  ├─ 30_DealDamage/      FlowManager_DealDamage.gd, DD_Request.gd, DD_ShareResult.gd
│  ├─ 35_Resources/       FlowManager_EnergyChange.gd, EC_ActualChange.gd
│  ├─ 40_Healing/         FlowManager_RestoreHealth.gd
│  ├─ 45_PowerLifecycle/  FlowManager_PowerLifecycle.gd
│  ├─ 50_PowerResponses/  FlowManager_PowerResponses.gd, Flow_ResponseParticipants.gd
│  ├─ 60_Boundaries/      FlowManager_Boundaries.gd
│  └─ 70_FollowUps/       FlowManager_FollowUps.gd, Flow_RecheckSkill.gd, FU_Request.gd
├─ Pipelines/
│  ├─ Attack/             ResolveManager_Attack.gd, Resolve_ScaleAttack.gd, Hook_Attack.gd
│  ├─ Allocation/         启用分配规则时放本域裁决
│  ├─ Energy/             ResolveManager_Energy.gd, Resolve_WriteEnergy.gd, Hook_EnergyRecovery.gd
│  ├─ Charge/             Resolve_Charge.gd
│  ├─ HealthLoss/         ResolveManager_HealthLoss.gd, Resolve_HealthLoss.gd, Hook_DamageTaken.gd
│  ├─ Healing/            ResolveManager_Healing.gd, Resolve_Healing.gd, Hook_HealingReceived.gd
│  └─ PowerLifecycle/     ResolveManager_PowerLifecycle.gd, Resolve_InstallPower.gd, Hook_PowerImmunity.gd
├─ Operations/            Op_DealDamage.gd, Op_RestoreHealth.gd, Op_ApplyPower.gd, …
├─ Validation/            Validate_SkillEffect.gd, Validate_PowerResponse.gd, …
├─ RuntimeState/          ActionInstance.gd, PendingRequests.gd, ResolutionLimits.gd
└─ SharedRules/           Selectors.gd, PowerContributionReader.gd, FactContractIndex.gd, FactRecorder.gd
```

允许调整编号、缩写、目录位置、步骤合并和文件数，以实际功能和寿命说明原因。简单的业务步骤可并入同职责的 `Flow_` 或 `Resolve_`；从其他模块共用一段实现也不自动赋予它跨域调度权。应能从目录区分谁连接步骤、谁解释局面、谁拥有写入、谁交付数据。

## 5. 生产切换与历史清理

只读基线有 103 份 `.gd`、9 份执行场景和 29 个具名入口。下面按现有场景根下的入口逐项给出业务去向；一个具名入口可以收成新实现中的一次函数调用。施工时在同一清单标记“迁入位置／撤下能力及原因”，包括生产、测试、装载方和读者。[现行执行树交接与历史证据](<./BattleRoom 结算执行树验收.md>)

| 原模块 | 现有入口 | 迁移方向 |
|---|---|---|
| SkillUse | `settle_skill`、`use_skill`、`skill_effects` | CastSkill 的支付、开放时点和行动收尾；整招返回后兑现派生。 |
| EffectSeries | `effect_series` | Skill 和 Power 共用逐段逐目标展开。 |
| PowerResponses | `power_responses` | 在生产者选定的位置进入同步响应 Flow。 |
| FollowUps | `follow_ups` | 出队、当场复核、兑现、返回。 |
| Boundaries | `battle_opening`、`cycle_started`、`round_started`、`turn_started`、`turn_ended`、`round_ended`、`cycle_ended`、`unit_entered`、`settle_clock_boundary` | Progression 调相应边界函数；时钟、自动效果和事务内同步响应按各自拓扑执行。 |
| Damage | `settle_hit` | 一笔伤害及其同步交付。 |
| EnergyAndCharge | `change_energy`、`settle_energy_change`、`deliver_energy`、`change_charge`、`resolve_charge` | 区分资源写入、依实值转充能、事实交付和父级开放响应。 |
| Healing | `restore_health` | 恢复裁决与后续响应。 |
| PowerLifecycle | `starting_powers`、`apply_power`、`change_power_count`、`tick_powers`、`mark_action_uses`、`finish_power_uses`、`retire_action_powers` | 装配与时钟的编排归 Flow，挂载、扣次和过期写入归相应领域。 |

1. **先穿通一条生产链。** 从 Session 接入一招能支付、改变实际资源、引起同步响应的技能，并接一条无当前技能的自动边界。用正常装入的 Content 或明确标识的最小测试内容。可使用米菈现有技能 2 的 20 点支付、18 点回精请求与 63% 治疗系数，核对已截断的实际值。拆分现有 `BattleOperations` 的校验、身份绑定和动态分派。每切换一个入口，同步替换该入口调用者。避免两个长期共存的解释器。[米菈技能资源](../10_Content/Battle/Skills/medic_heal.tres) · [当前动词绑定与分派](./30_BattleRoom/20_Combat/Resolution/Operations/BattleOperations.gd)
2. **接通 ECA、跨域和所有活跃入口。** 让真实房间、直接 Session、玩家／AI、自动边界和同步反应走同一份 Manager 函数。补齐派生请求、玩家插入 Turn 的返回、失败零提交、同窗口重试；选择暂撤机制时同时处理配置、校验、记录和测试引用，保证最小正式进出房间路径可运行。两段群疗与嵌套响应分别检验通用展开和恢复父调用。
3. **清掉资源地址和旧执行协议。** `BattleResolution.gd` 的九条 `MODULE_PATHS`、动态加载、场景注册和节点校验随切换退役。移除 `BattleRuleNode`、`CallRule`、只验证节点的 `SkillEffectTimings`、Session 的场景注入与释放、Candidate 的字符串调度、等价包装壳、孤立脚本和随之失效的 UID／夹具。领域代码用项目脚本的具名类型和函数；内核内的 `preload`、按资源地址 `load`、节点地址、别名入口表均应清零。力竭若保留，让内容装配侧提供共享规则所需的 Power 引用，准备房间可验证，内核只收已解析定义；一并移除 PrepareRoom 从 `BattleApplyDepletion.DEFINITION` 反取资源的依赖。来源追踪可以保存内容身份或路径作为只读证据。UI、World 正常使用的场景和内容资源不属于本轮执行内核。[现有内核装载](./30_BattleRoom/20_Combat/Resolution/BattleResolution.gd) · [当前力竭引用](./30_BattleRoom/20_Combat/Resolution/Flows/Domains/Energy/ApplyDepletion.gd) · [准备房间的反向依赖](./30_BattleRoom/10_PrepareRoom/PrepareRoom.gd)
4. **交接实际结果。** 更新现行目录索引、战斗入口说明、Operation 状态和所改脚本的 3G1I；旧方案与实录标明版本。将只测场景形状的检查连同其专用 fixture 退役，把其中真正检验支付、重入、回滚和内容推演的用例接到正式入口。保留预见与最终结构的具体偏差及原因。[3G1I](./3G1I.md) · [现行边界检查](./tests/check_resolution_boundaries.py) · [混有玩法验题的执行树测试](./tests/silver/test_execution_tree.gd)

## 6. 验收与完成证据

| 验题 | 能区分真治理与改名的证据 |
|---|---|
| 通信拓扑可读 | 对一条未共同跑过的组合，开发者能从 Content、Manager 与具名交接值预测下一次读取、写入、响应次数和返回点。抽查 Manager 函数体能定位实际消费者；凡涉及解释战局的逻辑能指到对应步骤。 |
| 顺序可执行 | 选实际可表达的先回精再耗精与反序，使用相同起点、同一生产结算器。若沿用旧样例，90/100 精力、0 充能，回 18 再耗 20 得 80/30，反序得 88/38。跨域反例用同一笔的扣后精力影响生命裁决，记录能区分读扣前和读扣后。允许临时交换真实调用验证敏感性并恢复；测试不携带第二份顺序表。 |
| 展开、Hook 与 ECA | 一例多段治疗、一例多段效果触发同步子效果、一例没有行动身份的自动边界。记录段／目标、写入前后与实际值、被采纳的贡献来源、事实身份、父子因果与实际消耗。可在关键返回点加记录，不打印所有函数的进入／退出。另以同类请求验证提交与稍后兑现的时机。 |
| 事务与终止 | 同一候选的嵌套、出队共用预算。设计一次在局面、次数或 RNG 已改变后的失败，验证无提交、已预约／待办无泄漏；同一窗口合法重试与新 Session 的对应状态、窗口和 RNG 一致。 |
| 依赖及死结构 | 改写边界检查为检查实际存在的 Manager、函数调用与类型依赖；载体类型引用和跨域执行调用分开判断。给检查器一条合法边和一条违规的域到域调用，验证后者会报具体文件。扫描 Resolution 无执行场景／硬编码装载／旧调度，同时检查外围活跃引用、悬空 UID、旧文档入口和失效测试。 |
| 真实交付 | 一次完整 World → Room → Map。对同版、同配置、同种子和同输入，跑直接 Session、正常演出、跳过、卸载只读观察窗四路。核对每次提交的状态、事实次序、窗口、合法选项、精确 RNG 和胜负交回。保留运行记录及复现命令，独立推演留给用户实际验证。 |

施工时先做 Godot 4.7 的项目导入与脚本加载，再运行实际受影响的定向套件。现有入口示例（在项目根目录运行，`$godot` 为本机 Godot 可执行文件，输出目录用全新路径）。

```powershell
& $godot --headless --path . --editor --import --quit
& $godot --headless --path . --script res://addons/flat_gut/cli.gd -- --suite=effect_series
python -B tests/check_resolution_boundaries.py
./tests/run_resolution_acceptance.ps1 -Godot $godot -OutputDirectory $newEvidenceDirectory
```

`test_response_rewrite.gd`、`test_battle_session.gd`、`test_dot_lifecycle.gd` 和 `test_battle_core.gd` 有可复用的真实反例。按最终启用的机制更新测试与烟测驱动。四路一致证明当前版本内部确定性；跨版本按已选架构性质及明确保留的玩法对照，历史整份 trace 仅供定位。最终分别交付已验证项、实际撤项与替代证据、尚未验证项。[四路运行脚本](./tests/run_resolution_acceptance.ps1) · [逐步比较器](./tests/compare_battle_runs.py)
