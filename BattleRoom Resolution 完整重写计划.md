# BattleRoom Resolution 完整重写计划

本轮从 `D:\Courier` 当前工作区开工。目标是让开发者拿到一个尚未跑过的 Skill 与 Power 组合，也能从配置、父 Flow 和具名回执推演生效顺序，并能用同一套 Op 扩展两种配置。本文是供批准实施的设计。配套执行文本见[重写 Goal Mode Prompt](<./BattleRoom Resolution 重写 Goal Mode Prompt.md>)。

## 0．发生取舍时，按什么重写

**架构优先。** 先判断一条设计是否使顺序可读、裁决唯一、接入新 Op 的成本更低。即使收益很小、会让许多玩法暂时下线，也采用更好的结构。实施者可以据此缩减正式装配、隔离机制、删除专用分支与锁定旧行为的测试；不以存量功能数量决定新架构。

| 对象 | 如何处置 |
|---|---|
| 已确认玩法 | 依据本轮访谈或玩法记录标明含义。能沿新路线表达就迁入；若迁入需要绕过四层、维护第二份顺序或为相同动词另写一套执行，暂退该玩法。交付时列出玩法、架构收益以及以后从哪个 Op／开放点补回。 |
| 旧实现碰巧产生的行为 | 旧 trace、数组遍历、私有调用次序、测试断言只能证明“过去这样”。直接撤掉妨碍重写的行为和断言。 |
| 架构验收 | 即使某件装备下线，也用尽可能小的配置证明同步返回、统一裁决、Op 可拆除、真实新增 Op 的接入和候选原子性。保持一条从真实房间进入、结清、交回的生产路径。 |

例如某个旧套装只有靠生命公式点名套装 ID 才能继续跑通，就一起撤掉套装装配、特判和绑定它的断言；分配、生命公式和响应仍能用最小配置单独验证。记下以后适合补在哪个点即可，玩法回填由后续内容开发决定。

下文的玩法和数值是核对当前目标的例子。跨版本差异逐项注明来源和决定；只在同一版、相同输入和种子下要求四路求解一致。

## 1．本轮定案与起点

| 议题 | 本轮决定 |
|---|---|
| 正式 Op | **13 个**，其中 7 Effect、4 Stat、2 Offer。`change_charge` 纳入正式清单，是从零新增、同时由 Skill 和 Power 直接使用的实证。 |
| 无效化范围 | `nullify_op` 以指定动词为参数。指定 `change_energy` 时，该持有者**所有结算中的精力写入**都受否决，包括正负配置效果、技能费用、受击扣精、回合恢复及开场调整。建立入场快照与读取数值分别归准备和读取职责。 |
| 有价技能 | 应付精力 20、实际可付 0 时不能施放。精力费用为 0 的技能仍按其他资格、目标和充能费用正常复核。预览、普通施放、插入及派生复核共用支付规则，支付落笔时复核实付。 |
| 施放内挂载 | Skill 的触发统一为 `on_cast`。施放中的 `apply_power` 可显式选「主体前／主体后」，执行器在这两个固定位置受理。Power 的 unit/action 归属只决定实例寿命。 |
| 计数器 | 独立大招计数器继续使用实际失血和已完成常规 Turn 的事实。从生产方显式交付，计数状态在候选中更新。 |
| 实施边界 | 保留已确认的玩法与现成静态配置收益。力竭整套、两份首次援护减伤、阵亡套装继续隔离。中毒的分来源、同源叠层共享期限保留；其延后跳伤随对应 Op 后移。 |

当前 Skill 与 Power 已直接持有 `BattleOperationSpec`，正式 Power 有回气符和受到援护。工作区已有 17 个动词模板；正式资源直接使用伤害、治疗、精力变化、挂载、分摊这 5 个。旧方案中所写“援护从 values 生效”“需要删除 BattleEventReaction”属于上一次还原时的状态。现在的主要问题在执行端和外层交接。[当前 Power 定义](10_Content/Battle/Definitions/Power/BattlePowerDefinition.gd) · [回气符](10_Content/Battle/Powers/return_breath.tres) · [受到援护](10_Content/Battle/Powers/guard_cover.tres)

| 当前调用路径 | 重写后的归属 |
|---|---|
| Inspector 读 CAST_VERBS 和各事实的 operations，三套 Validation 判断准入，EffectSeries 逐动词 match，Catalog 再解释冲突 | 每个开放点的实际接入项同时供编辑、装载和执行使用。Catalog 管可达资源、引用和基础一致性。 |
| Cast 的 settlement_point 从挂载归属猜主体前后，未知类型落入最后一个步骤 | 施放 Flow 显式排固定步骤；无法匹配的接入项给出资源、条目和时点诊断。 |
| 父子结算靠 GDScript 调用栈、局部游标、BattleCandidate 的事件栈与伤害栈共同恢复 | ②统一持有执行位置。③拥有玩法先后及具名数据。候选保有状态、原子性和审计身份。 |
| Resolution 入口返回 void，Progress 在普通推进和插入恢复处读取候选的共享追加 Turn 队列，Session 发布时又从局面求窗口 | Resolution 显式返回本次交付。Progress 负责推进并交回停止结果，Session 提交并发布。 |
| InputRecord 追加事实的信号触发 UltimateCounter 写入 | 事实的生产方交付同一个带身份的事实给计数器；记录、显示和播放消费结果。 |

[施放归类](30_BattleRoom/20_Combat/Resolution/Flows/10_CastSkill/Flow_SkillEffects.gd) · [旧动词分派](30_BattleRoom/20_Combat/Resolution/Flows/20_EffectSeries/FlowManager_EffectSeries.gd) · [目录校验](30_BattleRoom/10_Preparation/Catalog/BattleCatalogValidation.gd) · [候选状态与计数器信号](30_BattleRoom/20_Combat/Session/BattleCandidate.gd)

## 2．四层与外层交接

“1+3”中，顺序组合性是根本性质。引擎中的引擎体现为同输入、同种子、同选择得到同一发布；ECA 体现为在具名事实或读取位置介入；Operation 模式体现为默认规则与可配置动词沿同一结算路线工作。[工程定义](<bin/Battle 要素交接词典.md>) · [原四层与外层路线图](<./BattleRoom Resolution 四层与 Op 分类.md>)

```mermaid
flowchart TB
    A["① 入口<br/>接收已获准的施放或战斗边界"]
    B["② 执行控制<br/>持有当前任务、父任务、具名继续位置<br/>逐段逐目标推进；在兑现边界取延后请求"]
    C["③ 具体结算<br/>编排一招、一击、一笔资源变化或一次响应<br/>声明前提、开放点、耗用和完成条件"]
    D["④ 领域裁决<br/>读取此刻局面，裁决提议和写入，返回实际结果"]
    A -->|交入根任务| B
    B -->|运行或恢复| C
    C -->|发起子任务并指定返回位置| B
    C -->|交付具名输入或请求写入| D
    D -->|交回本笔具名结果| C
    B -->|本次工作结清或失败| A
```

**外层。** World → 准备入场 → Session 接收输入并打开候选 → Progression 推进 → Resolution 结清施放或边界 → 回到原推进位置。Progression 处理自动步骤、追加 Turn 与插入恢复，交回等谁选招、等待最后补位、待演出回执或终局等停止结果。Session 提交局面、RNG、事实及窗口。玩家、AI、正常播放和跳过播放共用生产入口。外层现有目录足够，修改 Session、Progress 的普通与插入调用点，以及准备端的装载校验。失败候选丢弃，其支付、RNG、计数、占次、队列及待办不外泄。

**②和③的边界。** ③决定“现在开放失血，当前事实结束后恢复本击”；②保留遍历到了哪位参与者。嵌套回精返回到当前响应，当前响应结束才取下一位，整份事实结束才恢复原伤害。普通与派生施放共用已复核施放入口。②在③明示的兑现边界按实际入队先后复核派生 Action；追加 Turn 随本次成功结果交外层安排。两段群疗的访问是甲乙、甲乙，扩散在主击和同步响应后找邻位，弹射按每笔完成后的战局及规则 RNG 采样。

## 3．顺序与事实开放点

以下按“本击有援护、产生正数失血、回气条件成立”展开。图中的②在每个子任务返回后恢复对应的父任务与游标。

```mermaid
sequenceDiagram
    participant I as ① 入口
    participant X as ② 执行控制
    participant F as ③ 当前具体结算
    participant D as ④ 相应领域
    I->>X: 交入已获准的施放
    X->>F: Cast 支付并开放行动，推进到当前段和目标
    F->>X: 发起本击；Cast 等待
    X->>F: DealDamage；接触响应结清
    F->>D: 读取攻击，向分配域收齐本击的援护提议
    D-->>F: 全部 DD_Share 和采纳实例
    F->>D: 对每份采纳实例扣层
    loop 每份需要结算的精力
        F->>X: 交付该份扣精；本击等待回执
        X->>F: EnergyChange 请求裁决
        F->>D: 精力写入前否决，按实际变化转充能
        D-->>F: 精力与充能的实际写入
        F-->>X: EC_ActualChange
        X-->>F: 恢复本击，收下这份回执
    end
    F->>D: 收齐后以 DD_PaidShare 逐份计算生命
    D-->>F: DD_ShareResult
    Note over F,D: 结清耗用；冻结正数失血，显式交付独立计数器
    F->>X: 开放失血事实；本击等整份事实完成
    X->>F: 轮到回气符，复核、绑定、占次、扣层
    F->>X: 发起独立 +4；回气符等待
    X->>F: EnergyChange，取得实际回执，结清自身响应
    F-->>X: 子效果完成
    X->>F: 先恢复回气符，再取本事实下一参与者
    X->>F: 事实结清后恢复本击，再恢复原施放
    F->>X: 行动结束与 ActionPower 收尾，允许兑现派生
    X-->>I: 根结算及已到界工作完成；返回 RS_Result
```

**时点的执行规则。** 每个开放点至少能回答五件事：谁在什么前提下开放、哪些字段已经冻结、哪些当前状态可以重读、合法 Op 怎么合算与耗用、同步子任务结清后回到哪里。这些规则写在拥有它的 Flow 或领域的可执行定义里。目录编号、Inspector 数组顺序、展示字段和日志写入顺序均不决定玩法。

| 所属位置 | 进入条件、接入与完成方式 |
|---|---|
| Cast | 复核并足额支付 → 行动开始响应结清 → 主体前挂载 → 施放主体的固定步骤 → 主体后挂载 → 该招已配置的延后申请 → 行动完成响应、限次与 ActionPower 清理 → 授权兑现派生。主体首期按伤害、精力、治疗的已知步骤排列；新增直接充能的建议位置在精力与治疗之间。一个步骤内只执行属于该步的已绑定条目。 |
| 接触命中与伤害分配 | 命中事实的同步响应先结清。读本击有效攻击，再收齐目标上适用的援护提议，排除自援护与无效来源，裁决两路份额并交回获采纳实例。③此时请求④对每份采纳实例扣一层，随后才扣精算血。 |
| 精力与充能 | 同一精力裁决点覆盖全部精力写入。任一适用否决即实际变化 0，回执携带请求量、前后值、原因；按实际精力变化绝对值转充能。独立 `change_charge` 直接增减持有者充能并夹限，使用充能实际回执。它与独立大招次数是两种状态。 |
| 一击中的资源与生命 | ③伤害把每份精力结算交②执行，③精力调用④精力、④充能，返回 `EC_ActualChange`。伤害父任务按份额收齐，构成 `DD_PaidShare`，之后才开始第一份生命计算。此处暂存应交付的事实。独立的回精效果在自己的事实及响应结清后才返回。 |
| 失血、阵亡与整击 | 按份额冻结能量与正数失血事实、结清获采用的耗用。按本击事实顺序交付，逐个等待响应。整击完成开放一次。份额、整击和整招分别带身份，不能互代次数。 |
| 治疗与面板 | ③治疗取本次治疗适用的攻击及来源；④治疗在受疗点读倍率、按缺血量裁决实收；③随后交付治疗事实。每次读攻防使用当时状态。 |
| 挂载与边界 | 开场由③应用入场值及初始挂载。Round Prepare 捕获应计时实例、推进时钟，④实际移除后才以离场快照开放到期响应。个人 Prepare/Finish、轮及周期交接、单位入场分别由自己的③开放已确认的事实，算法复用时仍明确谁在等待。常规 Turn 真正关闭后由 Progress 发布完成事实。 |

**事实的三个时刻。** 事实发生时固定来源、实际量及因果身份；开放该事实时取得符合范围的实例，多个 Power 按简单、确定的实例先后处理；轮到某实例时复核是否还在、实时条件、限次及层数。建议以同一开放点内的挂载先后为可解释顺序，受理时固定候选名单，重施沿用同一实例或生成新实例遵循重施规则。新挂载实例从下一次相应事实开始参与。按事实读取的“本次失血 5”在前一个 Power 治疗后仍为 5，按持有者读取的当前 HP 已反映治疗。到期参与者由离场快照提供身份。回气符先绑定获准效果并占机会、扣层，即使最后一层移除或后续实收为 0，已获准请求仍交付。

**独立大招的可见时刻。** 本击算完所有份额，在登记各份正数失血事实时，按事实身份显式交付独立计数器一次；随后才遍历这批伤害事实上的 Power 响应。保留首次归零的来源。常规 Turn 的计算发生在内核 Turn Finish 成功返回、Progress 将 Turn 标为 CLOSED 之后；插入 Turn 不扣该常规次数。`turn_ended` 是结算中的开放点，`turn_finished` 是实际关闭事实。同一 Action 的两份正数失血能分别计数，回气符最多占一次。就绪只留下待受理信息，Progress 在合法机会复核；主施放和派生成功后才重置。[失血事实批次](30_BattleRoom/20_Combat/Resolution/Flows/30_DealDamage/FlowManager_DealDamage.gd) · [实际关闭 Turn](30_BattleRoom/20_Combat/Progress/Turn/Progress_Turn.gd) · [计数器](30_BattleRoom/20_Combat/BattleData/Observation/UltimateCounter.gd)

**开放点核销。** 开工时逐一核对现有资源引用与入口签名，按下列归属接回可达需求。每个保留点在拥有者处列出具体合法动词、必需／可选的事实字段与身份、可见范围和继续位置；延期点注明随哪个玩法恢复。

| 事实／读点 | 唯一开放位置 |
|---|---|
| `on_cast`、`action_started`、`action_finished` | ③Cast。支付结清才开放开始；主体和同步子效果完成才开放结束；结束响应回到本 Action 收尾。 |
| `hit_confirmed`、`health_lost`、`unit_defeated`、`damage_finished` | ③DealDamage。接触按本击、失血按每份正数实扣、阵亡按实际阵亡、整击按本击一次。 |
| `energy_changed`、`health_restored`、`power_expired` | ③EnergyChange／其伤害或支付父结算、③RestoreHealth、③PowerLifecycle。精力变动回执区分立即交付和父流程指定的延后交付；精力实变 0 不开放变动事实。 |
| `unit_entered`、`round_started/ended`、`cycle_started/ended`、`turn_started/ended` | ③对应 Boundaries。每次由拥有该边界的具体函数明列时钟、事实和兑现点，结束后回到发起它的 Progress 位置。 |
| `read_attack`、`read_defense`、`damage_mitigation`、`healing_received`、`damage_allocation`、精力写入前否决（新点） | ④相关域实际读取或写入处。贡献引用精确实例，采纳结果交给父结算。只在本步允许的动作上消耗。 |

例如 `on_cast` 的充能步骤与 `health_lost` 的同步效果接入都指向同一个 `OpEffect_ChangeCharge`。解析器进入具名步骤后，取得该步接纳的条目并调用绑定实现；Inspector 和 Validator 查询同一绑定的模板、操作数与输入身份。编辑器不得另抄动词名来填下拉框。Skill 与 Power 共用执行端，二者能选择的对象取决于当时可用的身份。

## 4．配置、13 个 Op 与接入成本

Skill、Power 共用一个 OpSpec 父模板及每种动词的子模板。父模板承载时点、目标、条件、限次、耗用、适用的段与分发；子模板只提供自己的参数。每条 Op 独立判断与耗用，本期不设多条共享一次触发的容器。Skill 的 `immediate` 决定外层个人 Turn 是否可继续。Power 本体只持有身份、展示、Power Type、归属、时钟期限、初始／最大层数、重施规则与 Op 列表。Presentation 只驱动展示，Power Type 只供分类匹配。

```text
Skill / 效果规则
  On Cast → Change Energy         目标＝选中角色，变化量＝+4
  On Cast → Apply Power           目标＝选中角色，落点＝主体前／后，Power＝所选资源
回气符 / 单位持有 · 3 层／上限 3 · 按持有者叠层
  Health Lost → Change Energy     目标＝持有者，变化量＝+4
                                 须为敌方 Action 造成的持有者实际失血
                                 每 Action 一次，获准立即扣 1 层
受到援护 / 单位持有 · 1 层 · 同源刷新／异源并存
  Damage Allocation → Share Damage   目标＝施加者，比例＝50%，提议获采纳扣 1 层
无效化示例 / 在场期间
  精力写入前 → Nullify Op          被否决动词＝change_energy
新增正式动词的两份样例
  Skill / On Cast → Change Charge               目标＝选中角色，变化量＝+2
  Power / 持有者实际失血后 → Change Charge      目标＝持有者，变化量＝+2
```

| 类型 | 本轮动词 | 实现位置 |
|---|---|---|
| Effect（7） | `deal_damage`、`restore_health`、`change_energy`、`apply_power`、`change_charge`、`request_action`、`request_turn` | 前五项发起具名结算或单笔写入；后两项提交具名请求。Skill 与事实响应引用同一个实现。 |
| Stat（4） | `modify_attack`、`modify_defense`、`modify_damage_taken`、`modify_healing_received` | 攻击域、生命域的防御与承伤读点、治疗域的受疗读点。旧的两个 `scale_*` 脚本及序列化引用改名，保留倍率语义。 |
| Offer（2） | `share_damage`、`nullify_op` | 分配域收齐份额；精力域在写入前裁决否决。无效化是针对指定动词的提议，本轮落实 `change_energy` 的全来源覆盖。 |

延期的 6 个有模板的动词为 `refill_energy`、`request_damage`、`ensure_charge`、`prevent_power`、`survive_lethal`、`increase_skill_cost`。从正式接入关系和可达生产资源清退；随其延期的夹具与断言隔离或删除，不能留下资源断链。独立计数器、默认精力转充能、受击生命公式以及可独立验证的 Power 生命周期继续有效。未来恢复力竭时再配置“谁在正精力归零后施加”与“实例存在时否决、己方第二次 Round Prepare 先移除再请求回满”，本轮用可装配的无效化实例验证裁决，内核不按 exhaustion ID 走专用分支。

**一份接入定义。** 开放点拥有者在真实执行步骤旁声明它提供的对象／数值、允许的 Op 实现引用或已有接入组、组合与耗用规则、返回方式。编辑器和装载器查询同一项，运行时从该项取得实现；索引只引用这些定义。禁止通过默认最后一项放行陌生动词。一个可共享的已绑定效果可以在两个合法时点进入同一实现，写入仍在唯一的领域函数。只读查询不触发、扣层或推进 RNG。

**顺序和歧义。** 主体前／后仅为 Apply Power 的施放落点，固定顺序由 Cast Flow 拥有。同一 Power 的 Op 换位应得到相同的玩法结果；资源下标仍可用于身份和诊断。跨 Power 的事实响应按已定先后，伤害分摊先收齐，面板按已定义乘区内相加、区间相乘。对于同一步尚无裁决的配置，例如同时 +18／−20 精力、会因逐次取整改变结果的 90%／50% 旧组合、同一 Power 同一事实里竞争先后的两份不同派生请求，装载指出具体条目和缺少的规则。实际先后入队的请求正常 FIFO。旧 Catalog 的全库猜测和旧测试的偶然结果均不足以规定新玩法。

**新增动词的实际演练。** 在主体骨架可用后接入 `change_charge(amount)`，记录单独的逐文件差分：Content 新增 `OpChangeCharge.gd` 与 UID；在充能结算旁新增 `OpEffect_ChangeCharge.gd`；施放主体和失血开放点各引用一次同一实现；复用充能域有符号写入及实收回执。两份最小可达资源分别由 Skill 和 Power 直接加载，演示同额、上限及删除单条后的结果。列出实际动过的文件及原因。新增**已有时点的 Op**只需其模板、实现和合法接入项；新增**全新时点**还要在最近共同父流程加入开放和恢复位置、定义当时已经确定的输入和可改的量、确定同步或延后、必要时新增具名载体，并给一项能区分提前／延后的验证。两种成本分别记账。

**旧资源读入。** 实施建议把缺省挂载落点定义为主体后。逐一核对同时含伤害与挂载的资源；意图明确的在资源中写明前／后，确需同招前置才生效的样例显式存“主体前”。对含义未定的旧组合报告或暂退。Power 在事实点单独施加时，直接随该事实结算。两项倍率改名保留百分比和序列化引用，Inspector 保存重载后再核查真实读取路径。

## 5．由路线推出的目录、文件与通信

下树中同一行的多个名字各代表一个脚本。已有的 19 个双大写字母载体随拥有交接的流程归位，保留文件名与类型名一致、生产者和消费者签名显式声明类型的约定。表中的新名是实施落点建议。[现有通信约定](30_BattleRoom/20_Combat/Resolution/README.md)

```text
Resolution/
├─ Resolution.gd · RS_Result · RS_TurnRequest                         ①
├─ Flows/
│  ├─ Execution/                                                       ②
│  │  ├─ FlowManager_Execution · EX_Frame
│  │  ├─ EffectSeries/ FlowManager_EffectSeries · Flow_EffectTargets · ES_BoundEffect
│  │  └─ FollowUps/ FlowManager_FollowUps · Flow_RecheckSkill · FU_Request
│  └─ Settlement/                                                      ③
│     ├─ CastSkill/ FlowManager_CastSkill · Flow_CastPayment · Flow_ActionFacts · CS_AdmittedCast
│     ├─ DealDamage/ FlowManager_DealDamage · Flow_DamageSettlement · Flow_DamageFacts · OpEffect_DealDamage
│     │              DD_Request · DD_HitIdentity · DD_Attack · DD_Share · DD_PaidShare · DD_ShareResult
│     ├─ EnergyChange/ FlowManager_EnergyChange · OpEffect_ChangeEnergy
│     │                EC_EnergyWrite · EC_ChargeChange · EC_ActualChange
│     ├─ ChargeChange/ OpEffect_ChangeCharge
│     ├─ RestoreHealth/ FlowManager_RestoreHealth · OpEffect_RestoreHealth · RH_AttackInput · RH_ActualHealing
│     ├─ PowerLifecycle/ FlowManager_PowerLifecycle · OpEffect_ApplyPower
│     │                  PL_StartingPower · PL_Application · PL_DuePower · PL_Departure
│     ├─ PowerResponse/ FlowManager_PowerResponse · Flow_ResponseParticipants · PR_PublishedFact
│     ├─ Boundaries/ Flow_Opening · Flow_RoundBoundary · Flow_TurnBoundary · Flow_UnitEntered
│     │              BD_Boundary · BD_OpeningValues
│     └─ Requests/ OpEffect_RequestAction · OpEffect_RequestTurn
├─ Domains/                                                            ④
│  ├─ Attack/ Resolve_Attack · OpStat_ModifyAttack
│  ├─ Allocation/ ResolveManager_Allocation · Resolve_Allocation · OpOffer_ShareDamage
│  ├─ HealthLoss/ ResolveManager_HealthLoss · Resolve_HealthLoss · OpStat_ModifyDefense · OpStat_ModifyDamageTaken
│  ├─ Healing/ Resolve_Healing · OpStat_ModifyHealingReceived
│  ├─ Energy/ Resolve_Energy · OpOffer_NullifyOp
│  ├─ Charge/ Resolve_Charge
│  └─ PowerLifecycle/ Resolve_PowerInstance · Resolve_PowerClock · Resolve_PowerUses
├─ Context/ Binding/ · Reads/ · Facts/ · RuntimeState/
├─ Validation/ Validate_Operation
└─ README.md
```

**交接路径。** 旧 `Resolution.gd` 返回 void，成功与失败、待办分散在候选上。拟增 `RS_Result` 归根入口，返回完成／失败和成功时的外层请求；`RS_TurnRequest` 将已有 actor／request_id／source 字典具名化。②的 `EX_Frame` 明写父任务和继续位置，代替散在 GDScript 调用栈、游标与候选栈间的控制职责。伤害、Power 或资源的实际量留在各自的交付物中。拟增 `CS_AdmittedCast` 表达普通／派生共用的已获准输入，`RH_AttackInput` 表达治疗读取的有效攻击及贡献来源。独立充能沿用充能写入回执 `EC_ChargeChange`；若实施中由直接充能和精力转充能共同拥有它，按两个实际消费者调整位置／名称，并在差分中说明映射。

**目录外沿。** `10_Content/Battle/Definitions/Ops` 保存 Inspector 模板，`30_BattleRoom/10_Preparation/Catalog` 委托解析器做 Op 时点校验。`20_Combat/Progress` 接回请求、关闭 Turn、作出停止决定；`20_Combat/Session` 管候选与发布；`BattleData/Observation/UltimateCounter.gd` 管独立计数及其来源。技能选项、AI、派生与插入复用 `ActionValidation` 的同一只读支付可行性判断。HUD、回放和观察窗只需适配必要的既有发布接口，终局仍通过 ResultDelivery 交给 World。

## 6．分步实施和清退

| 步骤 | 在正常入口上做什么 | 当步交付 |
|---|---|---|
| 0．锁定起点 | 开工第一步记录工作区状态、初始文件和 Git revision，含未跟踪的源码／资源／UID 与已有删除。导入、当前精简套件、四路各采一次基线。 | 基线命令、版本、结果、失败分类、实录路径。 |
| 1．核销行为与旧依赖 | 把将改动的测试和生产调用逐项对应到“已确认玩法／此轮架构性质／历史表现”。只维护能区分本次职责的断言。选定可保留的纯公式、整数分配、时钟和类型；标出旧入口的最后一个调用者。 | 简短的保留、暂退、删除表，含重建路径。过时测试可先删，新建骨架从入口接起。 |
| 2．先穿通一条生产路线 | 在正式入口建立①②③④以及具名返回。先打通一招直接效果、一个响应内子效果和一个能返回 Progress 的边界。采用具名直接调用或等价的显式任务运行与恢复，在父 Flow 即可读出继续位置。 | 普通施放／边界从真实 Session 可达，嵌套能返回原笔。切换一个入口就删除该入口原先的转发，逐步把整个切面交给新内核。 |
| 3．补齐伤害和资源主线 | 穿通作用点、真实支付、分配、各份扣精与算血、面板、治疗、响应及生命周期。全精力否决接到所有结算写路径；费用不足额须在主体开始前拒绝；若支付含多资源，预检与原子写入确保不遗留局部扣款。 | 候选隔离、具名回执、回气符及援护手算例成立。新增或迁移每个 Op 都具有唯一实际落点。 |
| 4．完成闭环 | 切换自动边界、计数器显式交付、派生与追加 Turn、外层停止返回。实施 `change_charge` 的正式接入并保存它自己的 diff。完成模板改名、装载和 Inspector 保存重载。 | 核对新增动词成本；取消计数信号的玩法写入；普通／插入／派生的资格与返回对齐。 |
| 5．删掉已被替代的路径 | 清退 EffectSeries 的按词分派、归属猜时点与默认兜底、Catalog 自释排序、多份 verbs 白名单、Inspector 独立权限、旧读键、共享请求队列偷读和失去职责的转发。Context 保留绑定／条件／记录等工具；领域继续做数学与真实写入。 | 提交逐入口核销表。未切换的旧链不得靠兼容包装藏在新入口下。用 `rg` 查生产引用、旧名字、旧脚本与 UID，手工核对每个保留处。随变更更新 Resolution/BattleRoom README 和相关 3G1I。 |
| 6．验收与交付 | 按下一节集中验收，按“预期架构变更／已退玩法／未解释偏差”区分新旧差异。只针对出现问题的切面定位、修复和复验。 | 开工工作树相对差分、验收结果、实录、未解决取舍与玩法回填入口。 |

**可审阅的资源迁移。** 当前 `guard_cover.tres` 已经有 ShareDamage；代表性前后差异优先用真实要改的 `tests/fixtures/shared_ops/panel.tres`（两个倍率模板改名及引用）或包含“主体前／后”的真实施放资源。若用脚本批量迁移，先只改一个并向用户展示该文件实际 before/after，再批量操作。每个新增、修改、改名、删除和 UID 均可在工作区逐项查阅。现有工作区连同此前修改是起点，禁止用 Git 还原、替换备份或覆盖用户改动来制造干净 diff。

## 7．验收、基线与停止条件

**基线工具的实况。** 当前 `tests/silver` 静态计数为 6 套 18 例；开工按实况重数。`--all` 包含 gold 和 silver。历史四路驱动 `tests/verify_battle_room.py`、`tests/battle_room_smoke.gd` 在此工作区已删除，不能把旧命令当本次已运行证据。开工先准备精简四路采集器，复用生产配置和真实房间入口，沿用同一驱动采前后两版。可只读参考历史驱动的输入回放、四路比较和独立存档；不复活旧外层测试套件。建议采集器与日志、JSON、差分一起存入独立验收目录，最后提供绝对路径。旧测试中对生产私有入口的调用在切换时改走新入口，不能为维持夹具再加旧入口。[Flat GUT CLI](addons/flat_gut/cli.gd) · [剩余解析器测试](tests/silver) · [真实房间准备入口](30_BattleRoom/BattleRoom.gd)

在 `D:\Courier` 的 PowerShell 中可执行以下命令。正式验收目录在运行时确定，每次记录命令、退出码、标准输出与错误。中间只跑本步相关的 suite 或 test。一次收口中某个用例未通过，先按失败信号定位原因。

```powershell
$battleGodot = 'F:\Steam\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe'
& $battleGodot --version
& $battleGodot --headless --path 'D:/Courier' --editor --import --quit
& $battleGodot --headless --path 'D:/Courier' --script res://addons/flat_gut/cli.gd -- --all
& $battleGodot --headless --path 'D:/Courier' --script res://addons/flat_gut/cli.gd -- --suite=domain_order --test=breaker_hit
```

**四路对照。** 正常 Lobby → Map → BattleRoom、同房间跳过演出、卸载观察窗、用相同入场快照和输入直接跑 BattleSession。固定配置、选择、种子和每路独立的 `--save-dir`，保存每步的意图、规则状态、窗口／可选项、事实与因果关系、RNG 及终局；三条房间路线另核 World 交付。逐步驱动到明确终点，只归一化新进程的房间 ID 等运行身份，不能丢掉行动顺序、参与者或数值。覆盖普通战斗、嵌套回气与援护、计数大招与失败重试；可复用历史的四个场景和一项重试输入，不以旧文件能否原样运行决定方案。新增能力的四路证据取自重写版本，不虚构旧版基线。

| 要证明的性质 | 最小能区分结果的检验 |
|---|---|
| Op 可以独立撤下 | Skill 去掉回精后治疗仍在；回气符去掉 `change_energy` 后正常受伤仍在；删一个援护 Op 只失去该实例的份额和耗层，普通分配及其他援护仍在；四项面板逐条去掉并核对基础公式。 |
| 时间提前会被抓住 | 在可审的临时差分中，把“所有份额扣完精力再算血”改成“逐份扣精后立即算血”。多份用例按同一 hit/share 身份断言最后一份扣精回执先于第一份生命计算。单体补一个阈值判别：现有 breaker_hit 从 60 实扣 24 后生命计算读 36；若错误地读 60，结果不同。保留真实失败输出，撤回自己这次变异后跑同一最小用例见绿。 |
| 援护、限次、冻结值 | 50%＋75% 归一成 40%／60%，生命 7 分 3／4，精力 4 分 2／2，各自守恒；双路都舍入为 0 的有效份额也扣层，自援护与无效来源保层。三层回气符受敌方行动正数失血后占一次、扣层、请求 +4；同 Action 下一段不再占，零失血无请求，最后一层、满精或被否决时仍记录本笔请求及实收。先治疗的 Power 不改写“本次失血”的冻结值，后续实时 HP 条件读新局面。 |
| 所有精力写入与支付 | 先核对无否决时的受击扣精、按实值转充能、失血后 +4。预装否决时分别尝试正负 Op、受击扣精、边界自动恢复及其他写精入口；均实变 0、派生充能 0。费用 20 即使余额充足仍无法实付，选项／执行一致并且无主体效果；费用 0 仍可施放。回气符若因失血获准仍扣层，`change_charge` 的直接充能走独立域。 |
| 施放落点与数组换位 | 用同一归属的 Power 配置前／后，对本击是否吃到攻防修正产生可区分结果。仅交换 Inspector 数组顺序时本击数值、事实先后与耗用一致。已定歧义两种排列均在装载时指明；实际先后入队的请求继续 FIFO。 |
| 新增正式 Op | 交 `change_charge` 独立 diff，列两入口、共同模板、唯一实作与充能写点。经 Inspector／装载与真实 Session 跑 Skill 和 Power 两路，核对 +2、负数、夹限及删除该条后的其他行为；确认无需动 EffectSeries 的动词分支。 |
| 四层恢复与原子性 | 两段群疗目标次序；嵌套响应回原 Power 再回伤害；派生 Action 到界复核、追加 Turn 在外层安排；插入成功后回原位置。正数失血按份计数、回气按 Action 限次；失败后 RNG、次数、耗层、请求与待插入均不泄漏，同输入成功重试。 |
| 生命周期与暂退 | 持续时间同名覆盖，叠层到上限，中毒按来源且同源层共享期限，ActionPower 在本 Action 结束清理。现有 `test_dot_lifecycle` 的时钟与已延期跳伤分开，`test_shared_ops` 里分摊和几种延期能力的混合断言分别处理。整套力竭的到期回满留到恢复玩法时。 |

**最终交付。** 给出相对开工工作树的逐文件 patch（含新文件、删除与改名），附工作树变化清单并区分用户原有差异；必要时以开工时的文件副本和 `git diff --no-index` 比较。给出基线／最终导入与精简套件全量结果、变异红绿、四路采集器及运行命令、各路 JSON 与关键事实定位；给出每个 Op 的实际接入点、旧路线的去留和暂退玩法回填点。历史行号、事件条数及私有文件结构只作定位线索。发现真实玩法或架构冲突时可集中采访；可独立的设计与实施工作继续推进。

