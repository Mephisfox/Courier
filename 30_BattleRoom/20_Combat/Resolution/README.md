# Resolution

Progression 将已获准的施放或战斗边界交给 Resolution。Session 持有候选状态，整次推进成功后一次发布。

**顺序组合性**指开发者拿到一个尚未跑过的 Skill 与 Power 组合，能从配置和所属流程推演出每一步读谁、写谁、按什么单位生效几次，以及子效果结清后从哪里继续。最近的共同父 Flow 编排跨域先后，各 Domain 裁决本域的实际结果。

## Resolution 四层路线图

```mermaid
flowchart TD
    A["① 入口 · BattleResolution<br/>接收已获准的施放或战斗边界"]
    B["② 执行控制 · FlowManager_Execution<br/>持有父子帧与继续位置<br/>在兑现边界取出请求"]
    C["③ 具体结算 · Settlement<br/>编排施放、伤害、资源变化、事实响应与边界<br/>决定何时开放、耗用和结清"]
    D["④ 领域裁决 · Domains<br/>读取当前局面，合算提议，写入实际值"]

    A <-->|"↓ 交入根任务 EX_Frame<br/>↑ RS_Result 携带追加 Turn 请求或失败原因"| B
    B <-->|"↓ 运行子任务或恢复父任务的下一步<br/>↑ 提交子任务及继续位置，或交回完成回执"| C
    C <-->|"↓ 提交本笔输入或提议<br/>↑ 返回实际结果与获采纳的来源"| D
```

## 从一招找到本击的顺序

| 归属 | 生产规则 |
| --- | --- |
| ① 入口 | Progression 将已获准的普通或插入施放交给 `cast_skill`。派生施放由执行层的 FollowUps 复核，以子任务复用同一 `FlowManager_CastSkill.task`。开场走 `opening`，其他边界交 `BD_Boundary`。根任务返回 `RS_Result`，其中的追加 Turn 请求由 Progression 受理。 |
| ② 执行控制 | `settle` 压入子帧。子帧完成时，把回执交给栈顶父帧的 `returned`，只运行父帧此前登记的继续位置。EffectSeries 先逐段，再按本段访问目标。FollowUps 在施放或边界明示的兑现点按入队顺序复核。失败逆序退出活动帧，候选由 Session 丢弃。 |
| ③ 施放 | 支付 → 行动开始响应 → 主体前挂载 → 伤害 → 精力 → 直接充能 → 治疗 → 主体后挂载 → 请求 → 行动完成响应与清理。固定槽在 `Flow_CastOpenings.SLOTS`。挂载前后取自 `OpApplyPower.cast_placement`。 |
| ③ 一击 | 接触响应完成 → 读攻击并收齐援护 → 分配精、血份额并耗采纳实例的层 → 取得所有份额的扣精回执 → 逐份算血 → 登记正失血并交独立计数器 → 逐份开放事实及响应 → 开放整击完成。 |
| ③ 事实响应 | 生产方冻结事实。开放时捕获参与实例并按挂载先后排序；轮到时复核存续、当前条件、机会和层数。获准后占机会、绑定效果、扣层；最后一层也能执行已绑定效果。子效果回到当前响应，随后才取下一参与者。 |
| ③ 开场 | 记录原始入场快照 → 挂载初始 Power → 分别裁决开场两项资源调整 → 兑现到界请求。精力写入受已挂载的否决。依本轮确认，开场配置只建立入场值：−7 精力、+2 充能未夹限时实收分别为 −7、+2，不开放 energy_changed 响应。 |
| ④ 领域裁决 | 分配域收齐有效援护提议，合计超过 100% 时归一，精力与生命份额各自守恒取整。精力域在写入前裁决否决并返回实变。精力变化 Flow 按实变的绝对值请求充能域写入，取得两份回执。生命域读取全部扣精完成后的 `DD_PaidShare`。治疗域接收 `RH_AttackInput`，在实际治疗时读取受疗修正。 |

[根入口](Resolution.gd) · [执行与恢复](Flows/Execution/FlowManager_Execution.gd) · [施放](Flows/Settlement/CastSkill/FlowManager_CastSkill.gd) · [施放槽](Flows/Settlement/CastSkill/Flow_CastOpenings.gd) · [伤害](Flows/Settlement/DealDamage/FlowManager_DealDamage.gd) · [响应](Flows/Settlement/PowerResponse/FlowManager_PowerResponses.gd)

### 两段攻击遇到援护和回气符

敌方用同一个 Action 连续两段接触命中甲。甲持有三层回气符，乙给甲的一层援护分摊 50%。假设两段都使甲实际失血，甲乙存活。

```mermaid
sequenceDiagram
    participant I as ① 入口
    participant X as ② 执行控制
    participant S as ③ 具体结算
    participant D as ④ 领域裁决
    I->>X: 交入已获准的施放
    X->>S: 支付并结清行动开始响应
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
        Note over S: 冻结各份事实，正数失血显式交给独立计数器
        S->>X: 逐份开放事实，每次等待这一份的响应结清
        opt 轮到甲的失血事实，回气符本 Action 尚有机会
            X->>S: 复核回气符，运行其响应
            S->>D: 占本 Action 机会
            Note over S: 绑定 change_energy 的目标与 +4
            S->>D: 扣一层
            S->>X: 发起回精，当前响应等待
            X->>S: 运行精力变化 Flow，结清回精及其同步响应
            S-->>X: 返回实际回执
            Note over X: EffectSeries 收下回执，结清这条 Op
            X-->>S: 回到 response_settled，再取本事实下一位参与者
        end
        X-->>S: 事实响应结清，恢复本击
        S-->>X: 其余事实与整击完成响应结清，继续段和目标
    end
    X-->>S: 恢复施放，结清行动完成响应与 ActionPower 清理
    S->>X: 到兑现边界，取出派生 Action 并逐个复核施放
    X-->>I: 根任务结清，交回 RS_Result
```

第一击中甲乙各承受一份，乙的援护耗尽，甲的回气符扣至两层并请求回 4 精力。第二击重新读取挂载，甲独自承伤。甲再次失血时仍属同一个 Action，回气符保留两层。

[援护配置](../../../10_Content/Battle/Powers/guard_cover.tres) · [回气符配置](../../../10_Content/Battle/Powers/return_breath.tres) · [逐段逐目标执行](Flows/Execution/EffectSeries/FlowManager_EffectSeries.gd) · [精力与充能交接](Flows/Settlement/EnergyChange/FlowManager_EnergyChange.gd)

## 加一条 Op

Skill 和 Power 直接引用 Content 的 `BattleOperationSpec` 子资源。每条独立设置时机、目标、条件、限次与耗层。Power 本体拥有身份、展示、装配寿命及重施。Inspector、Catalog 装载和绑定都查询开放点的实际实现。EffectSeries 只访问段和目标，将已绑定效果交给该实现。

| 类别 | 正式动词 | 由谁处理 |
| --- | --- | --- |
| OpEffect | `deal_damage`、`restore_health`、`change_energy`、`apply_power`、`change_charge`、`request_action`、`request_turn` | 该词的 `OpEffect_*.issue` 返回一个任务。Cast 槽与获准的事实开放点可以引用同一实现。 |
| OpStat | `modify_attack`、`modify_defense`、`modify_damage_taken`、`modify_healing_received` | 相应领域在公式读点合算临时面板贡献，记下采用的来源。 |
| OpOffer | `share_damage`、`nullify_op` | 分配域合算援护份额；精力域收到适用的 `change_energy` 否决即交回实变 0。 |

已有时点新增动词，增加模板和唯一实现，在需要的开放点引用该实现。以直接增减充能为例，施放的 charge 槽和实际失血的事实合同都指向 `OpEffect_ChangeCharge`，两条路径都调用 `Resolve_Charge.change`。新增时点还要在拥有先后关系的最近父流程中决定何时开放、交付何值、允许何种 Op、如何耗用、同步工作返回到哪里。

| 遇到的组合 | 顺序或合算由谁决定 |
| --- | --- |
| 同一 Skill 或 Power 配多条 Op | Skill 依施放槽位执行，Power 依各自开放点的规则参与。Inspector 数组下标标识条目。交换条目保留已定义的玩法顺序。同一开放点若有两条竞争先后的不同派生请求，装载会报歧义。已经先后入队的请求按 FIFO 兑现。 |
| 多个 Power 响应同一事实 | 响应 Flow 在开放时按实例挂载先后取得参与名单。每个获准实例的同步效果结清后，下一位才按当前局面复核。 |
| 多个 Power 对同一笔伤害提交援护 | 分配域先收齐全部有效提议，再统一算出各份。两名援护者各提议 50% 和 75% 时，最终承担 40% 和 60%。 |

同时生效的承伤倍率可在 Inspector 明确选择同一固定乘区 `received_damage`。例如 90% 与 50% 合算为 40%，20 点基础伤害得到 8。旧资源单份倍率仍可读取。两份未归类且取整顺序有歧义的倍率在已知装配处报出冲突。

[Inspector 模板](../../../10_Content/Battle/Definitions/Ops/OpChangeCharge.gd) · [共同绑定](Context/Binding/Ctx_BindEffect.gd) · [开放点索引](Context/Facts/Ctx_OpOpenings.gd) · [实际失血开放点](Flows/Settlement/DealDamage/Flow_DamageFacts.gd) · [充能实现](Flows/Settlement/ChargeChange/OpEffect_ChangeCharge.gd)

## 跨域通信载体

文件名与类型名一致。19 个原有载体保留了生产端与消费端的交接。小范围计算留在本域；跨域先后由最近共同父流程编排。

| 流程 | 交付物 |
| --- | --- |
| 效果与派生 | `ES_BoundEffect` 固定一次效果的操作数与实现；`FU_Request` 携带派生施放的身份、来源与复核输入。 |
| 一击 | `DD_Request` → `DD_HitIdentity` → `DD_Attack` → `DD_Share` → `DD_PaidShare` → `DD_ShareResult`。 |
| 精力、充能、治疗 | `EC_EnergyWrite` 和 `EC_ChargeChange` 组成 `EC_ActualChange`。直接充能共用充能回执。治疗从新增的 `RH_AttackInput` 得到 `RH_ActualHealing`。 |
| Power、事实、边界 | `PL_StartingPower`、`PL_Application`、`PL_DuePower`、`PL_Departure`；`PR_PublishedFact`；`BD_Boundary`、`BD_OpeningValues`。 |
| 新交接 | `CS_AdmittedCast` 表示已复核施放；`EX_Frame` 保留继续位置；`RS_Result` 和 `RS_TurnRequest` 对外交回结清结果与追加 Turn。 |
