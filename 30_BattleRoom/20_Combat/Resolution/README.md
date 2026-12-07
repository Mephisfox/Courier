# Resolution

Progression 将已获准的施放或战斗边界交给 Resolution。Session 持有候选状态，整次推进成功后一次发布。

**顺序组合性**指开发者拿到一个尚未跑过的 Skill 与 Power 组合，能从配置和所属流程推演出每一步读谁、写谁、按什么单位生效几次，以及子效果结清后从哪里继续。最近的共同父 Flow 编排跨域先后，各 Domain 裁决本域的实际结果。

## Resolution 四层路线图

```mermaid
flowchart TD
    A["① 入口 · BattleResolution<br/>接收已获准的施放或推进交接点的输入"]
    B["② 执行控制 · FlowManager_Execution<br/>持有父子帧与继续位置<br/>到兑现点取出请求"]
    C["③ 具体结算 · Settlement<br/>编排施放、伤害、资源变化与事实响应<br/>结清推进交接点的工作，决定何时开放与耗用"]
    D["④ 领域裁决 · Domains<br/>读取当前局面，合算提议，写入实际值"]

    A <-->|"↓ 交入根任务 EX_Frame<br/>↑ RS_Result 携带追加 Turn 请求或失败原因"| B
    B <-->|"↓ 运行子任务或恢复父任务的下一步<br/>↑ 提交子任务及继续位置，或交回完成回执"| C
    C <-->|"↓ 提交本笔输入或提议<br/>↑ 返回实际结果与获采纳的来源"| D
```

## 从一招找到本击的顺序

| 归属 | 生产规则 |
| --- | --- |
| ① 入口 | Progression 将已获准的普通或插入施放交给 `cast_skill`。派生施放由执行层的 DerivedActions 复核，以子任务复用同一 `FlowManager_CastSkill.task`。开场走 `opening`，其他边界交 `BD_Boundary`。根任务返回 `RS_Result`，其中的追加 Turn 请求由 Progression 受理。 |
| ② 执行控制 | `settle` 压入子帧。子帧完成时，把回执交给栈顶父帧的 `returned`，只运行父帧此前登记的继续位置。EffectSeries 先逐段，再按本段访问目标。DerivedActions 在施放或边界明示的兑现点按入队顺序复核。失败逆序退出活动帧，候选由 Session 丢弃。 |
| ③ 施放 | 准入确认目标、精力和费用 Power 的实例 ID → 复核整笔费用 → 扣精力并按实变回充 → 摘除施放者自施的指定实例 → 若精力实变，结清 `energy_changed` 响应 → 行动开始响应 → 主体前挂载 → 伤害 → 精力 → 直接充能 → 治疗 → 主体后挂载 → 请求 → 行动完成响应与清理。固定槽在 `Flow_CastOpenings.SLOTS`。挂载前后取自 `OpApplyPower.cast_placement`。 |
| ③ 一击 | 接触命中响应结清 → 读攻击并收齐援护 → 分配精、血份额并扣除采纳实例的层 → 收齐全部扣精回执 → 逐份算血。随后按份登记实际精力变化、实际失血，把每份正失血交给独立计数器。所有份额登记完才追加阵亡事实，按登记顺序逐条结清响应，最后开放整击完成。 |
| ③ 事实响应 | 生产方登记并冻结事实。轮到该事实响应时，流程才按挂载先后取参与名单。轮到某条 Op，再复核实例、层数、机会和条件，绑定效果。需要单位目标且此时无合法目标，保留机会和层数。获准后占机会、按配置扣层，执行已绑定的效果。子效果结清后继续名单中的下一条。 |
| ③ 开场 | 记录原始入场快照 → 挂载初始 Power → 分别应用开场精力与充能调整 → 兑现到界请求。开场调整只建立入场值，两项分别夹限，跳过 `energy_changed` 响应。 |
| ③ 周期开始 | Progression 交入我方阵营轮的 Prepare。轮流程先结清本方的 Prepare 计时及到期，再依次开放 `cycle_started`、`round_started`，两次响应结清后才兑现派生请求。敌方 Prepare 直接进入 `round_started`。[轮边界](Flows/Settlement/Boundaries/Flow_RoundBoundary.gd) |
| ④ 领域裁决 | 分配域收齐有效援护提议，合计超过 100% 时归一，精力与生命份额各自守恒取整。精力域按余额与容量写回实际变化。精力变化 Flow 按实变的绝对值请求充能域写入，取得两份回执。生命域读取全部扣精完成后的 `DD_PaidShare`。治疗域接收 `RH_AttackInput`，在实际治疗时读取受疗修正。 |

[根入口](Resolution.gd) · [执行与恢复](Flows/Execution/FlowManager_Execution.gd) · [施放](Flows/Settlement/CastSkill/FlowManager_CastSkill.gd) · [施放槽](Flows/Settlement/CastSkill/Flow_CastOpenings.gd) · [伤害](Flows/Settlement/DealDamage/FlowManager_DealDamage.gd) · [响应](Flows/Settlement/PowerResponse/FlowManager_PowerResponses.gd)

技能通过 `BattleSkill.power_cost` 引用一项单位 Power。U 必须配置该费用，其他技能可按需配置。玩家预览、敌方选招和获准派生的普通技能共用费用判断。正式准入记录具体实例，刷新会更换实例 ID。支付时若只剩刷新后的实例，本次候选失败，已发布的局面和窗口保留。[选招与准入](../ActionValidation/SkillActionValidator.gd) · [费用与身份复核](Flows/Settlement/CastSkill/Flow_CastPayment.gd)

技能支付、末层耗尽、自然到期都按持有者、挂载键和预期实例 ID 摘除一次，取得移除前的快照。技能支付整份实例，登记带本次 Action 和技能的 `power_changed`。末层耗尽登记实际耗层和一次变化。只有自然到期发布 `power_expired`，把到期响应交给刚离场的实例。Action Finish 逐项记录仍挂载的临时 Power，再清空本次 Action 的挂载。[实例摘除](../BattleData/BattleState/Powers/PowerInstance.gd) · [费用与耗层](Domains/PowerLifecycle/Resolve_ConsumePower.gd) · [到期](Domains/PowerLifecycle/Resolve_PowerClock.gd)

### 两段攻击遇到援护和回气符

敌方用同一个 Action 连续两段接触命中甲。甲持有三层回气符，乙给甲的一层援护分摊 50%。假设两段都使甲实际失血，甲乙存活。

```mermaid
sequenceDiagram
    participant I as ① 入口
    participant X as ② 执行控制
    participant S as ③ 具体结算
    participant D as ④ 领域裁决
    I->>X: 交入已获准的施放
    X->>S: 核对整笔费用，完成扣精回充与费用 Power 摘除
    opt 支付产生实际精力变化
        S->>X: 交付 energy_changed，等待同步响应
        X-->>S: 支付响应结清，回到本次施放
    end
    Note over S: 开放并结清行动开始响应
    S->>X: 交出已绑定的伤害 Op，施放等待
    loop 每段访问当前目标
        X->>S: 发起本击，结清接触命中响应
        S->>D: 读攻击，收齐援护提议并分配份额
        D-->>S: 全部份额与获采纳实例
        S->>D: 对获采纳的援护实例扣层
        loop 每份伤害
            S->>X: 本击请求扣精，等待本份回执
            X->>S: 运行精力变化 Flow
            S->>D: 裁决精力写入，再按实变请求充能写入
            D-->>S: 精力与充能的实际写入
            S-->>X: 返回 EC_ActualChange
            X-->>S: 恢复本击，收下这份回执
        end
        S->>D: 全部扣精完成，逐份算血
        D-->>S: 各份实际失血
        Note over S: 按份登记精力实变与失血，正失血交给计数器，最后登记阵亡事实
        S->>X: 按登记顺序逐条交付事实，等待该事实的响应结清
        opt 轮到甲的失血事实，回气符本 Action 尚有机会
            X->>S: 复核回气符，运行其响应
            Note over S: 绑定 change_energy 的目标与 +4，确认甲仍在场且存活
            S->>D: 占本 Action 机会
            S->>D: 扣一层
            S->>X: 发起回精，当前响应等待
            X->>S: 运行精力变化 Flow，结清回精及其同步响应
            S-->>X: 返回实际回执
            Note over X: EffectSeries 收下回执，结清这条 Op
            X-->>S: 回到 response_settled，继续本事实的参与名单
        end
        X-->>S: 事实响应结清，恢复本击
        S-->>X: 其余事实与整击完成响应结清，继续段和目标
    end
    X-->>S: 恢复施放，结清行动完成响应与 ActionPower 清理
    S->>X: 结束当前 Action，交给 DerivedActions 兑现派生请求
    loop 队列中仍有请求
        Note over X: 取队首复核，失效的请求跳过
        opt 通过复核
            X->>S: 运行派生施放
            S-->>X: 派生施放结清，回到同一队列取下一项
        end
    end
    X-->>S: 队列已空，回到原施放的 finish_cast
    S-->>X: 原施放帧完成
    X-->>I: 根任务结清，交回 RS_Result
```

第一击中甲乙各承受一份，乙的援护耗尽，甲的回气符扣至两层并请求回 4 精力。第二击重新读取挂载，甲独自承伤。甲再次失血时仍属同一个 Action，回气符保留两层。

[援护配置](../../../10_Content/Battle/Powers/guard_cover.tres) · [回气符配置](../../../10_Content/Battle/Powers/return_breath.tres) · [逐段逐目标执行](Flows/Execution/EffectSeries/FlowManager_EffectSeries.gd) · [精力与充能交接](Flows/Settlement/EnergyChange/FlowManager_EnergyChange.gd) · [派生请求出队与复核](Flows/Execution/DerivedActions/FlowManager_DerivedActions.gd)

## 加一条 Op

Skill 和 Power 直接引用 Content 的 `BattleOperationSpec` 子资源。每条 Op 只显示该用法已开放的字段。Power 本体拥有身份、展示、挂载期限和重施规则。Inspector 和 Catalog 共用开放约束，运行时绑定在该时点登记的实现。EffectSeries 依次访问段和目标，把已绑定效果交给该实现。[策划字段与四份实例](../../../10_Content/Battle/Definitions/Ops/Op配置词典.md)

| 类别 | 正式动词 | 由谁处理 |
| --- | --- | --- |
| OpEffect | `deal_damage`、`restore_health`、`change_energy`、`apply_power`、`change_charge`、`request_action`、`request_turn` | 该词的 `OpEffect_*.issue` 返回一个任务。Cast 槽与获准的事实开放点可以引用同一实现。 |
| OpStat | `modify_attack`、`modify_defense`、`modify_damage_taken`、`modify_healing_received` | 相应领域在公式读点合算临时面板贡献。读取面板时保留挂载层数。 |
| OpOffer | `share_damage` | 分配域合算援护份额，本击按获采纳的实例扣除配置的层数。 |

已有时点新增动词，增加模板和唯一实现，在需要的开放点引用该实现。以直接增减充能为例，施放的 charge 槽和实际失血的事实合同都指向 `OpEffect_ChangeCharge`，两条路径都调用 `Resolve_Charge.change`。新增时点还要在拥有先后关系的最近父流程中决定何时开放、交付何值、允许何种 Op、如何耗用、同步工作返回到哪里。

给攻击公式增加一个固定加值动词时，在 `Resolve_Attack.OPENING.operations` 按动词名登记实现和允许的 `spending`。攻击读点只接受免费贡献。Inspector 只读显示时点并隐藏费用组，Catalog 拒绝手写的触发耗层。伤害和治疗读攻击时都使用这份声明，逐条取出对应实现的加值，按挂载层数求和。[攻击读点](Domains/Attack/Resolve_Attack.gd) · [加值合算](Context/Reads/Ctx_ReadAttributes.gd)

| 遇到的组合 | 顺序或合算由谁决定 |
| --- | --- |
| 同一 Skill 或 Power 配多条 Op | Skill 依施放槽位执行，Power 依各自开放点的规则参与。Inspector 数组下标标识条目。交换条目保留已定义的玩法顺序。触发、耗层与同点先后见 [Op 结算规则](Op结算规则.md)。 |
| 多个 Power 对同一笔伤害提交援护 | 分配域先收齐全部有效提议，再统一算出各份。两名援护者各提议 50% 和 75% 时，最终承担 40% 和 60%。 |

同时生效的承伤倍率可在 Inspector 明确选择同一固定乘区 `received_damage`。例如 90% 与 50% 合算为 40%，20 点基础伤害得到 8。旧资源单份倍率仍可读取。两份未归类且取整顺序有歧义的倍率在已知装配处报出冲突。

[Inspector 模板](../../../10_Content/Battle/Definitions/Ops/OpChangeCharge.gd) · [共同绑定](Context/Binding/Ctx_BindEffect.gd) · [开放点索引](Context/Facts/Ctx_OpOpenings.gd) · [实际失血开放点](Flows/Settlement/DealDamage/Flow_DamageFacts.gd) · [充能实现](Flows/Settlement/ChargeChange/OpEffect_ChangeCharge.gd)

## 跨域通信载体

沿一笔结算追读时，先在父流程找到交接位置，再按下表的类型名打开同名文件。伤害分配交出 `DD_Share`，全部扣精完成后才构造供生命域读取的 `DD_PaidShare`。

| 流程 | 交付物 |
| --- | --- |
| 效果与派生 | `ES_BoundEffect` 固定一次效果的操作数与实现；`DA_Request` 携带派生施放的身份、来源与复核输入。 |
| 一击 | `DD_Request` → `DD_HitIdentity` → `DD_Attack` → `DD_Share` → `DD_PaidShare` → `DD_ShareResult`。 |
| 精力、充能、治疗 | `EC_EnergyWrite` 和 `EC_ChargeChange` 组成 `EC_ActualChange`。直接充能共用充能回执。治疗读取 `RH_AttackInput`，交回 `RH_ActualHealing`。 |
| Power、事实、边界 | `PL_StartingPower`、`PL_Application`、`PL_DuePower`、`PL_Departure`；`PR_PublishedFact`；`BD_Boundary`、`BD_OpeningValues`。 |
| 根任务与执行控制 | `CS_AdmittedCast` 表示已复核施放，`EX_Frame` 保留继续位置。根任务完成后，`RS_Result` 向 Progression 交回结果及追加回合请求 `RS_TurnRequest`。 |
