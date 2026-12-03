# BattleRoom 词典

外层战斗推进在 [20_Combat/Progress/](./20_Combat/Progress/)。`ProgressManager_` 编排推进顺序，`Progress_` 实现轮、回合、行动和插入的具体步骤。技能施放和战斗边界内部的结算顺序见 [Resolution](./20_Combat/Resolution/README.md)。

## BattleRoom 外层路线图

```mermaid
flowchart TD
    World["World 交付遭遇与编队"] --> Prep["准备入场局面，建立 Session"]
    Prep --> Input["开战／玩家或 AI 提交选择／演出完成回执"]
    Input --> Session["Session 建立本次候选局面，校验输入"]
    Session -->|输入有效| P["Progression 从当前推进位置接手"]

    P -->|已选择技能，资格复核通过| R[["Resolution<br/>结清一次施放或一个战斗边界"]]
    P -->|开战、周期或轮边界、Turn 开始或结束、单位入场| R
    R -->|根结算成功，交回 RS_Result| H["Progression 在原交接点继续<br/>处理本次结果及追加 Turn 请求"]

    P -->|认负，或在演出窗口登记预约| H
    H --> D{"Progression 决定下一步"}

    D -->|仍有自动步骤| P
    D -->|大招可立即执行，或演出回执后预约复核通过| Insert["保留原 Turn，开启插入 Turn<br/>Prepare 边界结清后复核施放"]
    Insert -->|已获准的插入施放| R
    H -->|插入 Turn 的 Finish 边界已结清| Resume["关闭并弹出插入 Turn<br/>恢复先前记住的位置"]
    Resume --> D

    D -->|到达窗口或终局| Stop["交回明确的停止结果<br/>选招／最后补位／等待演出回执／战斗结束"]
    Stop --> Publish["Session 提交候选，发布局面、事实与停止结果"]
    Publish -->|下一次选择或演出回执| Input
    Publish -->|战斗结束| Result["房间交付结果给 World"]
```

一次输入可以穿过多次内核结算。派生 Action 在 Resolution 内兑现，追加 Turn 随成功的 `RS_Result` 交给 Progression 安排。Progression 走到下一窗口或终局才交回 Session。观察窗只读取房间记录。[推进和停止位置](./20_Combat/Progress/ProgressManager_Progression.gd) · [提交与失败回滚](./20_Combat/Session/BattleSession.gd) · [终局交付](./30_ResultDelivery/BattleResultDelivery.gd)

图中展开成功路径。输入过期或候选结算失败时，Session 保留上次发布的状态与窗口。成功的插入施放先开放自己的演出窗口，收到回执并处理完该窗口的预约后才结束插入 Turn。若 Prepare 后施放复核未通过，则直接走该 Turn 的 Finish 边界并恢复原位置。[插入施放与收尾](./20_Combat/Progress/Insertion/Turn/Progress_InsertUltimate.gd) · [演出回执与预约队列](./20_Combat/Progress/Insertion/ProgressManager_Insertions.gd)

## 词条

| 词条 | 定义 |
| --- | --- |
| 周期（Cycle）／阵营轮（Round） | 我方一轮、敌方一轮构成一个周期。每个阵营轮安排本方角色的常规个人回合。 |
| 个人回合（Turn） | 一名角色从 Prepare 到 Finish 的一次行动机会。即时技能结清后可继续选招，切回角色时沿用原回合。 |
| 追加常规回合 | 同一阵营轮内，为已结束个人回合的在场存活角色再开一个常规 Turn。重新选招，完整走 Prepare 和 Finish，照常推进按个人回合计的 Buff 时长。 |
| 插入回合（插入额外回合） | 在允许的时点暂停当前推进，施放者开启独立 Turn 执行已选大招。结清后回到插入处，进出均不推进按常规 Turn 计的 Buff 时长。 |
| 后置额外回合（后置插入回合，待定） | 当前回合结清后再进入，沿用常规选招和结束规则，可与同阵营尚未结束的常规 Turn 来回切换。 |
| 推进（Progression）／窗口（Window） | 推进流程安排轮、回合与插入。窗口标明当前允许的输入，如选招、预约插入或确认演出完成。 |
| 技能（Skill）／技能动作 | Skill 定义一招的费用、可选主目标和效果组合。角色实际施放这招一次，就是一次技能动作。 |
| 动作（Action） | 一次出手的计数单位。现行玩法中，一次技能执行计一个动作，多段和多目标均归入同一动作。 |
| 战斗规则（Power） | 可挂载的内容规则，本体定义期限、重施与身份，每条 Op 在声明的时点执行效果、参与公式或提交提议。 |
| 解析原子（Operation） | Skill 与 Power 共用的效果配置单位，在允许的时点用一个动词指定作用对象和参数。一条 Operation 可展开为多段、多笔。 |
| 解析器（Resolution） | 接收技能施放或开轮、结回合等战斗边界，按确定顺序读取当前局面与 Power、写入结果、交付事实。同步响应结清后继续原流程。 |
| 顺序组合性 | 给定一组 Skill 和 Power，能从配置和流程推演谁先读写、按什么单位生效几次，以及子效果结清后从哪里继续。[两段攻击遇到援护和回气符](./20_Combat/Resolution/README.md#两段攻击遇到援护和回气符) |
| 段／笔 | 一段按分发规则访问目标，对一个目标发起一次结算称为一笔。两段群疗，甲为主目标且甲乙始终合法时，顺序为「甲乙、甲乙」。每笔及其同步响应结清后才处理下一笔。 |
| 事实（Fact） | 结算中已经成立的结果。「确认命中」「实际失血」「本笔伤害完成」是三个不同的事实，各有自己的交付时点。 |
| 公式开放点（Hook）／同步响应（Response） | 领域在公式计算处通过 Hook 读取适用贡献及其来源。流程在响应开放点交付事实，逐个复核 Power，获准的子效果全部返回后才继续。 |
| 请求（Request） | 提出请求后原流程即可继续。接收方到约定边界按当时局面复核，例如派生施放复核费用与目标，追加 Turn 由 Progression 受理。 |
| 大招（ultimate） | 敌我共用装配槽和插入 Turn。玩家预约的大招在施放时付充能。计数大招免费，主技能及派生结清后恢复计数。 |
| 独立计数器 | 伤害 Flow 显式交付每份正数失血，Progress 在常规 Turn 实际关闭时交付完成事实。计数首次归零留下来源。Progress 在机会点复核，主施放和派生成功结清后重置。 |
| 观察（Observation）／观察窗（ObserverWindow） | 战斗事实随结算产生，房间另记输入、发布与播放经过。观察窗只读展示这些记录，关闭后求解结果相同。 |
