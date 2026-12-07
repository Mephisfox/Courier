# BattleRoom 词典

外层战斗推进在 [20_Combat/Progress/](./Progress/)。`ProgressManager_` 编排推进顺序，`Progress_` 实现轮、回合、行动和插入的具体步骤。技能施放和战斗边界内部的结算顺序见 [Resolution](./Resolution/README.md)。

## BattleRoom 外层路线图

Prepare 每场运行一次，将本场 Catalog 和初始局面封装成 `BattleEntry`，由地图交给房间。Combat 从这份输入推进到终局；图中每次交入 Resolution，都可以展开为解析器的四层路线。终局交付复用同一份 `BattleResult` 提交给 World，保存失败时可重试。[准备路线图](../10_Preparation/README.md) · [解析器路线图](./Resolution/README.md) · [终局交付](../30_ResultDelivery/BattleResultDelivery.gd)

```mermaid
---
config:
  themeCSS: |
    /* Mermaid 按闭合顺序绘制三个框：opt、内圈、外圈。 */
    g:has(.loopLine) ~ g .loopLine { stroke: #E58A24 !important; stroke-dasharray: 6 4 !important; }
---
sequenceDiagram
    participant Room as 房间
    participant S as Session
    participant P as Progression
    participant R as Resolution

    Note over Room,S: 战前准备完成，地图交付 BattleEntry
    Room->>S: 用 initial 与 catalog 创建本场 Session
    loop 外圈 · 每收到一次输入
        Room->>S: 开战、提交选择或确认演出完成
        S->>P: 输入有效，交入本次候选局面

        loop 内圈 · 仍有可以自动推进的步骤
            P->>P: 推进当前步骤
            opt 本步需要结算已获准的施放或已到达推进交接点
                P->>R: 交入本次结算
                R-->>P: 结清后回到原调用点，交回结果与追加 Turn 请求
            end
        end

        P-->>S: 到达选招、最后补位、演出窗口或终局
        S-->>Room: 提交候选，发布局面、事实与窗口
    end
    Note over Room: 收到终局窗口后，向 World 提交 BattleResult
```

一次输入可以穿过多次内核结算。派生 Action 在 Resolution 内兑现，追加 Turn 随成功的 `RS_Result` 交给 Progression 安排。Progression 走到下一窗口或终局才交回 Session。观察窗只读取房间记录。[推进和停止位置](./Progress/ProgressManager_Progression.gd) · [提交与失败回滚](./Session/BattleSession.gd) · [终局交付](../30_ResultDelivery/BattleResultDelivery.gd)

输入过期或候选结算失败时，Session 保留上次发布的状态与窗口。

### 演出回执后从哪里继续

充能型角色只预约本人。本人常规 Turn 开放时，短按走常规，长按 350 毫秒提交入场申请；本人在等 Finish、回合已结束或处于敌方 Round 时，单击提交。空档立即处理，演出期间排队。计数器首次归零也提交入场请求，保留本次就绪来源。各请求按进入队列的先后处理。[入场队列](Progress/Insertion/ProgressManager_Insertions.gd)

```mermaid
flowchart TD
    Handoff["行动空档或已收到演出回执"] --> Next{"还有待处理请求？"}
    Next -->|无| Resume["恢复暂停的常规 Turn 或原推进位置"]
    Next -->|有| Check["取队首，复核当前入场资格"]
    Check -->|资格失效或补位已结清| Next
    Check -->|获准| Enter["创建独立 Turn，扣满槽或重置计数<br/>施加配装的入场 Power，再结清 Prepare"]
    Enter -->|我方充能| Input["发布本人的选招窗口，等待玩家选择 S1、S2、D 或已装备的 U"]
    Input -->|补位结清，刷新当前选项| Input
    Enter -->|计数器| Boss["检查固定技能的全部费用和合法目标"]
    Boss -->|缺费或无目标| Finish["结清本次插入 Turn 的 Finish"]
    Input -->|行动合法| Cast["按技能费用结算一次出手与派生，等待其演出回执"]
    Boss -->|选定目标并通过准入| Cast
    Cast --> Finish
    Finish --> Next
```

敌方 Round 中，米菈的插入选招窗口由玩家控制。米菈可以立即用 U 支付本人标记，也可以选 S2 治疗队友并按实际耗精回充，把标记留到常规 Turn 使用。选防御也会用完本次主动出手。插入 Turn 正在等选招或播放演出时，新插入申请追加到队尾。例如原本依次预约甲、乙，甲行动时又预约丙，则甲先 Finish，随后依次处理乙、丙。每次进场只消费一次资格。终局按战斗结果交付。[选招与结束](Progress/Insertion/Turn/Progress_InsertedTurn.gd) · [窗口发布](Progress/ProgressManager_Progression.gd)

充能角色和瓦尔克共用「插入回合标记」定义。各自在正式入场时给自己挂一份。保留标记时，本人每次常规 Finish 扣 1，第二次自然到期。提前再次入场会刷新为 2，仍为一层。[插入回合标记](../../10_Content/Battle/Powers/inserted_turn.tres)

瓦尔克进场时恢复计数并获得标记。Prepare 结清后，若付得起「震地横扫」且有合法目标，才按当前 RNG 选目标。准入通过后，瓦尔克支付本人标记，再开放行动开始响应。若缺费或无合法目标，该 Turn 直接 Finish，保留已恢复的计数和剩余资源，选目标的 RNG 不前移。[震地横扫](../../10_Content/Battle/Skills/boss_ultimate.tres) · [插入选招与 Finish](Progress/Insertion/Turn/Progress_InsertedTurn.gd)

### 谁决定当前出哪一招

| 入口 | 技能和目标的来源 |
| --- | --- |
| 玩家常规或充能插入 Turn | 玩家从本人已装备的主动槽中选择，再指定合法主目标。鼠标 U 按钮在未装备时隐藏，缺费或缺目标时置灰。 |
| 普通敌方 Turn | 按配装的常规优先级取首个有合法目标、付得起费用且符合本轮精力预算的技能，再选目标。装备了 U 的敌人可以把 U 列入优先级。瓦尔克的常规优先级为 S2、S1。 |
| 计数器插入 Turn | 固定技能来自本单位的 `counter_skill` 配置。本次就绪来源和 Turn 身份授权这次固定技。 |

三个入口共用目标与费用判定，正式准入绑定要支付的实例。角色可以不装 U，进入本场 Catalog 的每个 U 都要配置单位 Power 费用。U 使用者支付身上由本人施加的整份指定实例，占用当前的一次主动出手。派生请求只能引用允许派生的普通技能。[玩家选项](Decision/PlayerActionOptions.gd) · [敌方策略候选](Decision/EnemyActionOptions.gd) · [施放准入](ActionValidation/SkillActionValidator.gd) · [施放和支付](Resolution/README.md)

## 词条

| 词条 | 定义 |
| --- | --- |
| 周期（Cycle）／阵营轮（Round） | 我方一轮、敌方一轮构成一个周期。每个阵营轮安排本方角色的常规个人回合。 |
| 个人回合（Turn） | 一名角色从 Prepare 到 Finish 的一次行动机会。常规 Turn 内即时技能结清后可继续选招，切回角色时沿用原回合。 |
| 追加常规回合 | 推进到本阵营轮的个人回合阶段，才可为本轮已有排期、且该 Turn 已关闭的在场存活角色追加常规 Turn。角色重新选招，完整走 Prepare 和 Finish，照常推进按个人回合计的 Buff 时长。[追加资格](./Progress/Turn/Progress_ScheduleRequestedTurns.gd) |
| 插入回合（插入额外回合） | 暂停当前推进，入场时消费资格。Prepare 后我方在独立 Turn 内选一招，计数器角色自动执行固定技，派生照常。结清后回到插入处，进出均不推进按常规 Turn 计的 Buff 时长。 |
| 后置额外回合（后置插入回合，待定） | 当前回合结清后再进入，沿用常规选招和结束规则，可与同阵营尚未结束的常规 Turn 来回切换。 |
| 推进（Progression）／窗口（Window） | 推进流程安排轮、回合与插入。窗口标明当前允许的输入，如选招、预约插入或确认演出完成。 |
| 技能（Skill）／技能动作 | Skill 定义一招的费用、可选主目标和效果组合。角色实际施放这招一次，就是一次技能动作。 |
| 动作（Action） | 一次出手的计数单位。现行玩法中，一次技能执行计一个动作，多段和多目标均归入同一动作。 |
| 战斗规则（Power） | 可挂载的内容规则，本体定义期限、重施与身份，每条 Op 在声明的时点执行效果、参与公式或提交提议。 |
| 解析原子（Operation） | Skill 与 Power 共用的效果配置单位，在允许的时点用一个动词指定作用对象和参数。一条 Operation 可展开为多段、多笔。 |
| 解析器（Resolution） | 接收技能施放或开轮、结回合等战斗边界，按确定顺序读取当前局面与 Power、写入结果、交付事实。同步响应结清后继续原流程。 |
| 顺序组合性 | 给定一组 Skill 和 Power，能从配置和流程推演谁先读写、按什么单位生效几次，以及子效果结清后从哪里继续。[两段攻击遇到援护和回气符](./Resolution/README.md#两段攻击遇到援护和回气符) |
| 段／笔 | 一段按分发规则访问目标，对一个目标发起一次结算称为一笔。两段群疗，甲为主目标且甲乙始终合法时，顺序为「甲乙、甲乙」。每笔及其同步响应结清后才处理下一笔。 |
| 事实（Fact） | 结算中已经成立的结果。「确认命中」「实际失血」「本笔伤害完成」是三个不同的事实，各有自己的交付时点。 |
| 公式开放点（Hook）／同步响应（Response） | 领域在公式计算处通过 Hook 读取适用贡献及其来源。流程在响应开放点交付事实，逐个复核 Power，获准的子效果全部返回后才继续。 |
| 请求（Request） | 提出请求后原流程即可继续。接收方到约定边界按当时局面复核，例如派生施放复核费用与目标，追加 Turn 由 Progression 受理。 |
| 插入资格 | 单位配置选无、充能或计数器。充能型按个人上限蓄满，进入自己的插入 Turn 时扣满槽，技能精力按实际施放支付。计数型凭本次归零来源入场并重置。 |
| 独立计数器 | 伤害 Flow 显式交付每份正数失血，Progress 在常规 Turn 实际关闭时交付完成事实。计数首次归零留下来源。Progress 取队首复核并在入场时恢复配置计数。Prepare 后固定技能无合法目标或付不起技能费用时直接 Finish。 |
| 观察（Observation）／观察窗（ObserverWindow） | 战斗事实随结算产生，房间另记输入、发布与播放经过。关窗时按收到的顺序暂存实录，开窗或导出时再整理。左栏选战斗经过，中栏选结算路线中的一步，也可切回逐条实录。最右栏按脚本列出当前步骤的节点，点选调用、接手或实际返回的位置，在第三栏查看对应记录。 |
