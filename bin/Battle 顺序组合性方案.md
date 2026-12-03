# Battle 顺序组合性方案

本轮采用保序重构。目标是让机制作者只沿阶段和接收方的交接，就能推出规则在当前事件能按什么身份限次、请求何时兑现、接收方读哪一刻的候选局面，以及调用方何时可以继续推进。结清契约写进入口、3G1I、交接词典和用例。事件的限次身份保证由阶段声明，RuleSchema 将必定缺失的身份挡在配置校验阶段。实现以当前代码和复跑基线为准。

## 目录预见

~~~text
D:/Magical/30_RoomBattel/20_Combat/
├─ BattleSession.gd                        [改] 受理 → 开候选 → 等结清 → 推进 → 发布
├─ BattleUpdate.gd
├─ Progression/
│  ├─ Advance.gd                           [接线] 传回补位结清结果，恢复推进
│  ├─ Battle/
│  │  ├─ 10_Prepare.gd
│  │  ├─ 20_Round/
│  │  │  ├─ 10_Prepare.gd                   [改] 建立轮状态后结清轮开始效果
│  │  │  ├─ 20_Turn/
│  │  │  │  ├─ 10_Prepare.gd                [改] 建立回合状态后结清回合开始效果
│  │  │  │  ├─ 20_ActionWindow/
│  │  │  │  └─ 30_Finish.gd                 [改] 结清回合结束效果后扣期限并切换
│  │  │  └─ 30_Finish.gd                    [改] 结清轮结束效果后扣期限并切换
│  │  └─ 30_Finish.gd
│  └─ Replacement/
│     ├─ Offer.gd
│     ├─ Defer.gd
│     └─ Enter.gd                           [改] 写站位 → 发入场事件 → 结清派生
├─ Resolution/
│  ├─ ResolutionContext.gd                   本次候选、身份、总线与追踪
│  ├─ ResolveTurnEffects.gd                 [扩] 派发时点事件 → 结清伤害批次 → 结清派生
│  ├─ Action/
│  │  ├─ ResolveActionChain.gd              [新增] 单项行动结清 → 关闭行动上下文 → 结清派生
│  │  ├─ ActionResolver.gd                   单项行动的阶段入口
│  │  ├─ ActionInstance.gd / ActionPowerInstance.gd
│  │  ├─ 10_Prepare/
│  │  ├─ 20_ResolveEffects/
│  │  ├─ 30_Finish.gd
│  │  └─ ExtraActionScheduler.gd             三处共用的派生请求接收方
│  ├─ Damage/
│  │  ├─ DamageResolver.gd                   单笔伤害的阶段入口
│  │  ├─ DamageInstance.gd
│  │  ├─ 10_Prepare/、20_AllocateShares/、30_Calculate/
│  │  ├─ 40_AdjustPending.gd、50_Apply/
│  │  ├─ 60_DispatchDamageApplied.gd、70_DispatchUnitDefeated.gd
│  │  └─ 80_Finish.gd
│  ├─ RuleInterpreter/
│  │  └─ RuleSchema.gd                      [扩] 索引阶段的限次身份保证，校验 once_per
│  ├─ MessageBus/
│  │  ├─ ResolutionBus.gd
│  │  └─ Requests/                          ActionRequest 与 TurnDamageRequest
│  └─ Operations/
├─ Decision/
├─ State/
├─ Monitor/
└─ View/
~~~

数字前缀继续标记同一父过程的直接时序。供多个阶段调用的结清入口和调度器以职责命名。

## 三个结清入口

| 入口 | 接手时已经成立 | 成功返回时保证 |
| --- | --- | --- |
| ResolveActionChain | Session 已受理选择并建立当前 ActionInstance，敌方预览验证和候选 RNG 写入已完成，常规额度已按原规则处理 | 主行动已付费并执行完，结束回调、单位 Power 计次和 ActionPower 清理已完成，当前行动上下文已关闭，派生队列已结清。敌方排程游标可由会话交推进侧前进 |
| ResolveTurnEffects | Round 或 Turn 阶段已建立时点身份并组好事件，已有的阶段写入和事实记录已经完成 | 该事件已同步返回。已一次摘出本批回合伤害，按入队顺序逐笔结清，最后结清派生请求。结束阶段可以扣期限并更新续接位置 |
| Replacement/Enter | Advance 已复核补位选择，保存的续接位置仍然有效 | 已按选定站位写入后备、清空对应后备与补位数据并记录事实。入场规则全部执行完，派生队列已结清。推进侧可以从原位置恢复 |

新入口接住原来的调用。主行动链将单项行动入口和共享调度器串起来。回合效果入口把同步派发与批次收尾串起来，具体事件名、字段、目标绑定和操作权限由发出阶段声明。补位由 Enter 同步发出 unit_entered，再调用共享调度器。Advance 负责把 Enter 返回的结清错误传给会话，延后补位仍走 Defer 的状态路径。会话原来承接行动和补位的共用派生出队改由这两个入口分别承担。 [现行行动和补位分流](/D:/Magical/30_RoomBattel/20_Combat/BattleSession.gd:89) · [现行回合批次](/D:/Magical/30_RoomBattel/20_Combat/Resolution/ResolveTurnEffects.gd:18) · [现行补位](/D:/Magical/30_RoomBattel/20_Combat/Progression/Replacement/Enter.gd:15)

## 事件的限次身份契约

阶段在原有事件名、字段、目标绑定及操作权限旁声明限次身份保证。按每个已注册事件的实际派发路径核对 round、side_turn、action、damage 的可用性。RuleSchema 索引同一份声明供规则校验和定位。按解释器现行的运行时取键方式判断身份可用性，event.* 的可读字段继续以该阶段的字段契约为准。核对已有的直接伤害测试入口，以及轮开始和轮结束各自的回合身份。 [运行时取键](/D:/Magical/30_RoomBattel/20_Combat/Resolution/RuleInterpreter/RuleInterpreter.gd:118) · [轮和回合身份](/D:/Magical/30_RoomBattel/20_Combat/State/TurnState.gd:32)

| 保证 | 例子 | once_per 配置 |
| --- | --- | --- |
| 必有 | damage_applied 派发时已有本笔 damage_id | 允许按伤害限次 |
| 有条件 | damage_applied 在技能行动内有 action_id，回合 DOT 没有 | 允许按行动限次。阶段契约说明哪些来源提供身份，本次是否具备由解释器判断 |
| 无 | unit_entered 在补位指令内派发，没有所属行动。其申请获准执行时，派生行动才建立自己的 action_id | 在配置校验时报错，并指出事件和缺失的限次身份 |

新增身份校验只拒绝该事件的所有现有来源都缺少指定身份的配置。RuleInterpreter 继续读取本次候选的实际身份、检查 Power 实例并记录运行时拒绝原因。按行动限次的承伤规则仍可加载，在 DOT 上以 trigger_scope_unavailable 跳过。新增事件或来源时，由事件阶段同步更新身份声明及对应的校验或运行用例。迁移前先扫描正式规则和测试配置的 once_per，记录新校验实际影响的配置及触发路径。 [现行配置校验](/D:/Magical/30_RoomBattel/20_Combat/Resolution/RuleInterpreter/RuleSchema.gd:54) · [现行运行限次](/D:/Magical/30_RoomBattel/20_Combat/Resolution/RuleInterpreter/RuleInterpreter.gd:33)

## 交接顺序与失败边界

- RuleInterpreter 决定一个事件内的匹配、限次、条件与规则顺序。Operations 落即时写入、伤害内提议或跨阶段请求。MessageBus 按现有契约同步送达事件、保存请求、分配身份和记录交付。结清入口决定取出时点和返回条件。
- 同步条件和操作读取同一候选局面。请求入队固定来源和选择，接手时重新检查施放者、技能、目标和费用。承伤事件有伤害身份，行动身份取决于来源。事件及请求字段和阶段标签沿用现行契约。
- 单笔技能伤害沿用直接调用。回合伤害一次取出当前批次，逐笔正常结清或记录跳过。各笔处理完毕后才开始取派生行动。派生按动态 FIFO 逐条取出，A 在执行中追加 C 时，已有的 B 仍先于 C。每份候选的 128 条上限跨入口累计，单项复核拒绝也计入。
- 单项请求复核失败记录原因后继续。入口返回结清失败时，Session 阻断后续推进和发布，丢弃候选及其费用、额度、RNG、站位、游标和待处理请求的变更。成功候选在稳定边界发布一次。首领计时在主行动结束响应前更新，敌方游标在派生链后更新。轮和回合结束事件的后果在相应期限变动前结清。 [调度器](/D:/Magical/30_RoomBattel/20_Combat/Resolution/Action/ExtraActionScheduler.gd:21) · [现行发布路径](/D:/Magical/30_RoomBattel/20_Combat/BattleSession.gd:141)

## 验收

1. **先写预测，再跑隔离组合。** 复用后备入场夹具，让满层阵亡套装的后备以 0 充能入场。较早优先级的测试规则先申请一个消耗 100 充能的测试大招，接着现有套装规则补到 100 并消费层数。为申请使用合法的自选目标测试技能和 event.entered_unit，复用入场已经提供的字段。预测顺序为写站位 → 同步入场 → 请求入队 → 补充能 → 取出同一请求 → 复核通过 → 付费并结清大招 → 按原位置恢复推进。对应的对照用例保留申请规则，去掉补充能效果，预测取出后以 not_enough_resources 拒绝，正常恢复且没有大招付费。 [现行后备测试](/D:/Magical/tests/silver/test_battle_core.gd:348) · [阵亡套装](/D:/Magical/10_Content/Battle/Powers/last_standing.tres) · [费用复核](/D:/Magical/30_RoomBattel/20_Combat/Resolution/Action/10_Prepare/10_Validate.gd:57)
2. **从三栏和导出对照。** 通过正常 BattleSession 提交补位，用真实 CombatMonitor 场景选择左栏 1 的入场通信，沿左栏 2 核对 ECA、入队与补充能顺序，在右侧核对选中项的字段和读写。再选接收阶段的取出通信，用同一 request_id 核对复核、独立 action_id 和充能从 100 扣到 0。入场派生沿用真实 turn_id，parent_action_id 为空。用 event_id 和 request_id 对照导出，保留一份可复验的实际追踪。
3. **核对限次契约与实际派发。** 合法的入场规则加上 once_per = "action" 后，RuleSchema 应在配置阶段指出 unit_entered 缺少行动身份。damage_applied 按伤害和按行动两种配置均通过校验。用技能伤害核对行动身份与计次，用开场 DOT 核对 damage_id 存在、action_id 缺失，以及按行动限次被运行时排除。补位派发和获准执行的派生行动分别核对各自身份。 [现有主行动反击用例](/D:/Magical/tests/silver/test_combat_timelines.gd:136) · [现有 DOT 对照](/D:/Magical/tests/silver/test_combat_timelines.gd:222)
4. **守住已有组合。** 复验主行动结束及 ActionPower 清理先于取派生，派生结清先于敌方游标更新。复验两笔开场 DOT 都结清后才取反击，回合或轮结束先结清效果再扣期限，补位后继续原续接点。复验动态 FIFO、跨接手点累计上限、候选回滚和成功一次发布。
5. **按真实入口复跑。** 改前、改后都跑 Godot headless 导入、Flat GUT 全量及房间 opening、finish、sharing。opening 与 finish 各一个进程并共用一个独立新档，sharing 另用新档。核对易伤、ActionPower、援护、补位、退出重开、保存失败重试和回图。双盾沿同一个 share_id 核对实扣和演出。以本轮实际运行结果记录基线和验收。 [复验命令](/D:/Magical/原型开发流程.md:76)

同步维护涉及的 3G1I 脚本头、《Battle 要素交接词典.md》和《原型开发流程.md》。结清顺序以入口真实执行的调用为准，文档负责把入口、接手条件、返回保证、Monitor 分组和复验用例对应起来。
