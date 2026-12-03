# Battle 回合与技能重写方案

> 已批准范围按讨论记录与后续拍板实施。本文记录运行链、迁移点和验收口径。完整验收结果以实际运行记录为准。 [战斗玩法讨论记录](<D:/Magical/战斗玩法讨论记录.md>) · [3G1I](<D:/Magical/3G1I.md>)

## 重写范围

阵营 Round 容纳个人 Turn。一次技能结清时，会话发布已发生的事实和演出窗口，推进器在演出完成后兑现预约，再接回原进度。旧的跨敌我轮号、阵营 Turn、行动额度和敌方游标见「旧结构的退出点」。 [推进](<D:/Magical/30_BattleRoom/20_Combat/Progression/Advance.gd>) · [会话](<D:/Magical/30_BattleRoom/20_Combat/BattleSession.gd>) · [房间播放交接](<D:/Magical/30_BattleRoom/BattleRoom.gd>)

`Resolution` 顶层沿用 `Action`、`Hook`、`Operations`、`ReactionInterpreter`、`EventWindow`、`MessageBus`。四种技能共用一个技能求解入口，技能效果和 ECA 继续调用同一套 `BattleOperations`。这一轮涉及 `Resolution` 的改动集中在执行身份、技能收尾和精力先于生命的写入边界。Operation 目标字段全面合并、Power 消耗语义、充能效率词条各自按具体机制另议。 [要素交接词典](<D:/Magical/Battle 要素交接词典.md>) · [BattleOperations](<D:/Magical/30_BattleRoom/20_Combat/Resolution/Operations/BattleOperations.gd>)

左侧 Round / Turn 历史和 Monitor 随发布接口一起迁移。前者让玩家按出手顺序回看，后者追查每次尝试、结算与演出的对应关系。Monitor 的归组和文案在展示层适配新回合身份。

参考 boardgame.io 的统一结束入口和过期事件校验，用同一个路径关闭个人 Turn，并按窗口身份接收结束信号。参考 Sismic 的结清边界，先消费当前阶段的工作，再按已写入的结果推进。项目内由一个 `Advance` 选择下一阶段，Round、Turn 和技能各自执行自己的阶段。 [boardgame.io flow](<D:/Magical/ref_boardgame/src/core/flow.ts:534>) · [boardgame.io events](<D:/Magical/ref_boardgame/src/plugins/events/events.ts:143>) · [Sismic interpreter](<D:/Magical/ref_sysmic/sismic/interpreter/default.py:314>)

## 状态和职责

| 位置 | 持有或决定的事实 | 交给谁 |
| --- | --- | --- |
| `RoundState` | 当前阵营 Round 的身份、阵营和阶段。双方各完成一个 Round 记一完整 Cycle | `Advance`、窗口投影、阶段时钟 |
| `TurnState` | 已登记常规 Turn 的身份、角色、阶段和已用即时技能集合，当前插入 Turn 和演出续接 | Turn 阶段、选招资格和事件 |
| `Progression` | 当前可处理的输入、演出后下一阶段、补位及插入完成后的恢复点 | 会话写入候选状态并发布；玩家和 AI 从发布的窗口读取资格 |
| `BattleSession` | 持有已发布台面，受理并检查指令，建立候选，成功才提交状态、事实和窗口。跨演出的窗口、预约和恢复点跟随已发布状态 | `BattleRoom`、下一次提交 |
| `BattleCandidate` 与 `MessageBus` | 候选内活跃的技能、伤害、事件、普通派生请求及有序事实 | 结清后返给会话。每次候选新建总线 |
| `Decision`、`BattleRoom` 与 `Playback` | 玩家选招和 AI 策略产生意图，房间呈现已发布事实并交回带身份的演出完成信号 | 会话按同一套准入复核玩家与 AI。角色卡选中状态只留在视图 |
| 左侧历史与 `Monitor` | 左侧历史保留已提交的出手顺序。Monitor 按尝试、事件和实际读写提供检查入口 | 都从房间接收会话发布结果。Monitor 也接收房间交互和演出观察记录 |

同一个 `turn_id` 贯穿该 Turn 的 Prepare、技能和 Finish。`round_id` 表示此刻的阵营 Round，`turn_id` 表示技能在哪个个人回合执行，`parent_action_id` / `event_id` 记录由哪一击或事件发起，恢复点单独记录下一阶段和需要恢复的 Turn。例：敌方 A 等待 Finish 时，我方 B 插入大招。`round_id` 仍是敌方 Round，B 的大招和这次大招触发的反击归 B 的插入回合，A 的 `turn_id` 用于恢复。反击者仍有自己的 `actor` 和 `action_id`。只有阵营或开局阶段的事件可以只有对应阶段身份。事件按真正发出阶段声明可用身份，`once_per` 据此去重。

## 发布、左侧历史与 Monitor

### 一个发布出口

- 会话统一通过 `BattleUpdate` 交付。每次结果都带尝试身份、结果状态和 `trace`，用于查决策、实际读写、请求与拒因。成功结果还带已提交台面、窗口和有序 `facts`，包括用于显示的阵营边界、个人回合边界、技能和伤害事实。Monitor 和导出可以查询两类结果，历史与 Playback 从成功结果取各自需要的事实。已提交的 `player_options` 继续负责当前选招资格。
- 会话为每次提交分配独立的 `attempt_id`，早期拒绝也有身份。`command_id` 保留用于关联输入，`step` 只计已提交的台面更新。候选失败时可以继续用同一个 `step` 重试，每次尝试的诊断记录仍能单独定位。Monitor 在尝试内用行动、伤害、事件和请求身份归组。查跨提交的真实 Turn 或预约时，按稳定的业务身份显式关联。回滚记录标明尝试已失败，让「候选里写过」和「台面已提交」都能查到。
- `BattleCandidate` 统一从产生事实或追踪的时点取身份，为 `facts` 和 `trace` 组装关联字段。取当时的 `round_id`、实际执行的 `turn_id`、`action_id` 及相关事件、伤害、份额或请求身份。播放记录通过 `attempt_id` 和事实在本次发布中的顺序定位原事实，并带演出窗口身份。预约、接回和演出完成跨提交时保留对应窗口身份。房间交完成信号给会话，Monitor 接收观察记录。各调用方按自己的时点交实际读写和结果，删除 `BattleView` 中手工拼写的关联字段清单。

[现有发布数据](<D:/Magical/30_BattleRoom/20_Combat/BattleUpdate.gd>) · [候选的两个记录入口](<D:/Magical/30_BattleRoom/20_Combat/BattleCandidate.gd:108>) · [动画字段转发](<D:/Magical/30_BattleRoom/20_Combat/View/BattleView.gd:320>)

### 左侧历史和诊断视图

- 左侧按实际执行顺序追加最近的条目，阵营 Round 用细分隔线。技能行显示「角色头像＋技能图标」，插入大招保留其真实 Turn 身份，用闪电标记并且只出现一条大招记录。个人 Finish 用小标记记在实际发生的位置。点开条目可看角色、个人 Turn 和目标。A 防御 → B 出手 → A 再出手时，第 1、3 条关联同一个 Turn，仍显示为三条连续的执行记录。普通选招、切换焦点和预约拒绝等交互只进诊断。跳过演出和正常播完的最终历史条目及顺序相同。
- Monitor 的时序主视图按记录顺序追加，用阵营 Round、执行 Turn、施放者和插入标记定位。事件、请求、各伤害份额和某次尝试的全量记录通过明细或筛选查阅，保留现有三栏能查到的实际读写。原 Turn 回来时继续在当前位置显示，按 Turn 查阅仍能找齐相关记录。失败后重试按尝试标记分开，保留拒绝、回滚原因和成功后的已提交结果。
- 房间用 `command_resolved` 交付会话结果，用 `records_observed` 交付交互和演出观察。Monitor 和房间测试导出都从房间订阅。导出用 `attempt_id` 关联尝试，用 `round_id`、`turn_id`、`action_id`、`damage_id` 和 `share_id` 定位结算，用 `attempt_id` 和 `fact_sequence` 对照演出与已发布事实。

[现有 Monitor 时序树](<D:/Magical/30_BattleRoom/20_Combat/Monitor/CombatMonitor.gd:170>) · [失败轨迹接线](<D:/Magical/30_BattleRoom/BattleRoom.gd:110>) · [现有导出接线](<D:/Magical/tests/battle_room_smoke.gd:356>)

## 推进链

### 阵营 Round 与个人 Turn

1. `Round Prepare` 建立本方阵营 Round，登记在场角色的常规 Turn，并结清阶段规则。我方按站位依次完成当前登记的个人 Prepare，再开放选招。可在仍开放的个人 Turn 间自由切换。敌方按遭遇既定顺序逐个 Prepare、选招、Finish。
2. 每个即时技能在同一个常规 Turn 内成功使用一次，按 `skill_id` 记账。非即时技能结清后停止选招，等演出及预约结清后进入 Finish。`request_turn` 为同方 Round 内已结束当前回合的在场存活角色追加常规 Turn，玩家选招，个人时钟照常推进。当前隔离用例通过配置验证 `request_turn`。米菈的现有 `medic_heal` 只配置治疗和回精。后置额外 Turn 的发放与配置仍在「回合-06」讨论。
3. 防御可对自己和在场队友使用。防御演出结束后若 Turn 仍开放，按钮换成「结束回合」。主动结束走同一个 `FinishTurn`。常规个人 Finish 结清阶段效果并推进持有者的个人 Buff 时钟。插入 Turn 同样有边界事件，`turn_kind` 标明类型，个人 Buff 时钟保持原值。
4. 本方已进入及已排定的个人 Turn 结清后，`Round Finish` 执行阵营阶段效果，再交棒。旧「双方走完一圈」仍可作为已有回精、旧 Power 或夹具的显式周期，按各自语义决定迁移。它的值从阵营交棒位置导出，无需再套一层流程。

### 技能与演出

1. 选招提交带窗口和 Turn 身份。会话校验时点，使用当前候选的角色、技能、目标和费用。正常技能、大招和普通派生共用 `ResolveAction` 的 Prepare → 效果结算 → 技能 Finish。技能 Finish 处理技能作用域内事件、消耗与清理。`ResolveActionChain` 关闭主技能上下文，成功才取普通派生队列，按现有 FIFO 复核并结清。
2. Progression 读取完成结果，登记即时技能的使用，或为非即时技能记下个人 Finish 待办。将本次技能和普通派生已经成立的事实发布，停在有独立身份的演出窗口。多段在同一次技能执行全部结清，窗口落在整条技能链之后。
3. 演出只负责呈现。可预约资格来自已发布台面，所以米菈刚补到 100 充能的角色可立即提交预约，即使资源条还在播放变化。窗口内普通选招和主动结束暂停，开放按时点允许的预约。播完、跳过、无演出统一提交一次完成信号。完成信号核对台面及演出窗口身份，预约更新步号时该身份保持稳定，重复或上一窗口的信号无效。
4. 完成信号关闭本次窗口，封定本窗的预约顺序并逐条复核。插入大招有自己的演出窗口，该窗仍可预约大招。嵌套插入先结清自身预约和 Turn Finish，再接回上层待兑现队列或原进度。恢复时按最新台面执行尚未完成的阶段。若续接结算失败，会话保留最后已发布的台面和待执行阶段，房间可重试。

### 敌我共用的大招插入

- 普通选招窗口内可确认大招并直接启动插入。技能结清后的演出窗口内，双方可提交预约，播完或跳过后兑现。敌方计时或玩家充能只决定就绪条件，两方都走同一预约、复核和执行入口。AI 在普通敌招确定之前重读最新可用窗口，已过期的敌招选择从新局面重算。
- 预约记录窗口、施放者、技能和已确认目标。兑现时复核存活、目标、费用和就绪状态，然后以新的插入 `turn_id` 进入 Prepare、执行大招和普通派生、等待演出、结清本窗预约、执行 Finish 并退出。瓦尔克在自己的常规 Finish 倒数，大招技能链成功后重置。历史把每次插入显示为一条大招记录，起止及恢复身份可查。
- 预约被拒或单次插入求解失败时，记录拒因并保留前招已提交的状态，再继续其余预约或原进度。普通技能失败同样保留上一发布的资源、随机数和资格。终局事件一旦发布便关闭预约和普通窗口。

### 系统补位

有阵亡站位和待机第五人时，双方的行动窗口及演出窗口均带 `replacement_choices`。玩家点站位才提出补位，每战只入场一次。静止窗口立即执行，演出中与大招一起按预约顺序兑现。玩家可让战斗继续，稍后再选。全灭且仍可补位时，保留补位或接受败北的最后选择。写入站位后派发 `unit_entered`，入场和派生结清后以 `resume_turn_id` 标识续接位置。系统入场使用 `replacement_id`，此时 `turn_id` 为空，普通派生仍可取得自己的 `action_id`。 [补位讨论](<D:/Magical/战斗玩法讨论记录.md>) · [入场](<D:/Magical/30_BattleRoom/20_Combat/Progression/Insertion/EnterReplacement.gd>)

### 两条应能从配置推出来的链

| 局面 | 配置、持有、写入与交付 | 预期记录 |
| --- | --- | --- |
| 米菈技能 2 回精后，已结束回合的队友开大 | 技能 `medic_heal` 付 20 精力，向已选队友请求回精 18。`Heal` 写入队友的单位资源。`39 精力 / 99 充能` 实际到账 `40 / 100`。会话发布后开放预约，播完后为该队友建插入 Turn。退出后接回米菈待执行的 Finish | 回精请求 18、实际 +1，队友自己的插入 `turn_id`，米菈 Finish 一次。队友已关闭的常规 Turn 保持关闭 |
| 两连后的施放者预约自身大招 | 同一个常规 Turn 中，非即时两连先结清两笔伤害和附带效果，旧 Buff 尚在。演出期间预约，插入的大招读取该 Buff，插入退出后原 Turn Finish 才按个人时钟扣除或移除 | 两笔伤害均先于预约兑现；大招的公式读取包含该 Buff 实例；插入 Turn 关闭后再出现原 Turn Finish 与到期记录 |

[米菈技能配置](<D:/Magical/10_Content/Battle/Skills/medic_heal.tres>) · [资源写入](<D:/Magical/30_BattleRoom/20_Combat/State/Unit/UnitResources.gd>) · [两连和插大用例](<D:/Magical/tests/silver/test_battle_session.gd:155>)

## 精力、伤害和事件迁移

- 费用、回精、受击精伤共享 `UnitResources.change_energy` 的限幅和按实际变化绝对值加充能。开局精力和充能独立读取。第二个完整 Cycle 起，在我方 Round Prepare 中执行全场回精 `+10`。 [回精阶段](<D:/Magical/30_BattleRoom/20_Combat/Progression/Round/PrepareRound.gd>)
- 锁定与分摊 → 写完各份实际精伤及充能 → 每名承伤者统一读取扣后档位 → 算生命并逐份派发待扣 → 写完各份生命 → 逐份实扣后 → 阵亡与整笔结清。单体、多段和群攻均用同一套份额分摊生命和精力。待扣生命事件公开 `recipient_energy` 和 `recipient_charge`。沿 `damage_id` 和 `share_id` 核对实际精伤、待扣和实际生命损失。 [伤害链](<D:/Magical/30_BattleRoom/20_Combat/Resolution/Operations/Damage/DealDamage.gd>) · [双份同一承伤者用例](<D:/Magical/tests/silver/test_reaction_contract.gd>)
- 一次两连或群攻里，逐笔请求、锁定和逐份承伤仍各有用途。技能选择的目标用于技能上下文和后续效果；伤害本笔目标用于本次请求；本笔锁定目标固定分摊入口；各份的实际承伤者供减伤、扣减、触发和日志读取。先让两连与双盾的记录在新 Turn 身份下走通，再据具体机制判断重复投影。
- DoT 跳伤只读当时档位、扣生命。生命份额统一从「实效攻击力 × `power_percent`」取整后分出。瓦尔克大招配置 108%，实效攻击力为 73 时得到原始生命伤害 79。旧 `flat_damage` 字段已退出。 [瓦尔克大招](<D:/Magical/10_Content/Characters/Enemies/瓦尔克/Skills/boss_ultimate.tres>)
- 按旧 `round` 或 `side_turn` 配置的事件、`once_per` 和持续时钟逐项迁移。旧 `round` 要明确是否要双方走完一圈；旧 `side_turn` 多数对应新阵营 Round。只有明确按角色计的规则改用个人常规 Turn。`EventContractIndex` 汇总各阶段发出的契约，开场/阵营事件和技能事件各自声明能提供的身份。保留既有 `SettleBoundaryEffects` 的「同一批回合伤害结清后再取普通派生」语义。

[现行伤害流水](<D:/Magical/30_BattleRoom/20_Combat/Resolution/Operations/Damage/DealDamage.gd:13>) · [现行伤害实写](<D:/Magical/30_BattleRoom/20_Combat/Resolution/Operations/Damage/ApplyDamage.gd:22>) · [瓦尔克大招配置](<D:/Magical/10_Content/Characters/Enemies/瓦尔克/Skills/boss_ultimate.tres:10>) · [阶段效果批次](<D:/Magical/30_BattleRoom/20_Combat/Progression/SettleBoundaryEffects.gd:20>)

## 旧结构的退出点

| 旧调用点 | 旧行为 | 切换后的链与验证 |
| --- | --- | --- |
| `Advance.settle_main_action` → `ActionWindow.begin_main_action` → `BattleRoundState.spend_regular`。`ApplyDamage` 在阵亡时撤账 | 玩家非即时技能预扣一次，阵亡移出可出手列表。`allowance_before` 被转发至 `PayAndStartAction` 的日志 | `TurnState` 以开放、待 Finish 和关闭表示资格。技能结清才标记，用候选保证失败回滚。删 `action_uses`、`allowance_before`、`action_spent` 及伤害模块撤销额度的调用。测试结算失败、阵亡、受援与演出续接 |
| `guard.tres.use_limit="round"` → 技能资格及 `FinishAction` → `unit.skill_used_in_round` | 防御按敌我整轮限制，限次写在单位的另一张账上 | 同一 Turn 逐招限次，共用已用记录。删守卫旧配置、`BattleSkill.use_limit`、单位旧账和日志事件。三即时盾卫可各用一次，后置或追加常规 Turn 可按新 Turn 再用 |
| `BattleCatalog` 校验零费非即时独立技能 | 保证以前的额度总有可消耗方式，会拒绝三即时角色 | Catalog 校验技能与引用。防御可选自己，完成防御后可主动结束 |
| `FinishAction` 读 `action.kind == "enemy"` 推瓦尔克计时；`EnemyActionOptions` 把大招纳入普通选招 | 普通敌招结束倒数，大招作为普通敌招结束并重置 | 常规个人 Finish 倒数，插入大招技能链成功后重置。验证到期时点、跨阵营兑现和原普通 Turn |
| `ActionRequest/ActionInstance` 的 `shot`、`enemy`、`derived` 分流 | AI 需要复核选择和随机数写入；普通派生有独立授予许可、因果与费用 | 在准入保留实际来源差异，进入 `ResolveAction` 后共用三阶段。清理结算里仅为了判断来源而复制的分支。测试响应反击、队列顺序、拒因、费用和 RNG 回滚 |
| `BattleRoom._can_submit` 一律拦播放期间输入；`_playback_finished` 路由旧的已推进窗口 | 普通行动串行，旧播放回调按步号对齐 | 分开当前可预约输入与普通选招，由 `BattleSession` 按发布窗口准入。播放完成变成推进输入。验证加约后信号有效、跳过等价、重复信号无效 |
| `ResolveActionChain`、`DrainExtraActions`、`SettleBoundaryEffects` | 关闭主技能后才取普通派生；阶段伤害先按快照整批处理 | 保留三个入口的顺序，在首批切换后按调用结果重新评估 `ResolveActionChain` 能否并入上游。普通派生执行成功继续使用独立 `action_id` 和因果字段，无须为每个请求开个人 Turn |
| `CombatMonitor._record_group` 按旧阵营 `turn_id` 决定时间树位置；失败轨迹按候选步号生成的身份归组 | 同一旧阵营时段、行动、伤害和事件可聚在一起查看 | 时序按接收顺序显出实际回合，明细按身份定位。按尝试隔离失败记录，验证 `A → B → A` 和同一步失败后重试 |
| `BattleCandidate.record` / `add_fact`、`BattleView._record_playback`、`BattleRoom._playback_record` 重复投影；测试导出借 `Monitor.records_added` 取原始记录 | 给逻辑、出手、动画和导出补对应的关联字段 | 候选统一生成关联字段，播放引用原事实，房间提供观察出口。移除重复拷贝和 Monitor 导出中转。比较有无 Monitor 时的台面、窗口及事实顺序 |

[技能门槛](<D:/Magical/30_BattleRoom/10_PrepareRoom/BattleCatalog.gd:234>) · [防御](<D:/Magical/10_Content/Battle/Skills/guard.tres:25>) · [技能 Finish](<D:/Magical/30_BattleRoom/20_Combat/Resolution/Action/30_FinishAction/FinishAction.gd:19>) · [主技能与普通派生的交接](<D:/Magical/30_BattleRoom/20_Combat/Resolution/Action/ResolveActionChain.gd:17>)

## 文件夹结构

下方是当前目录，标记记录回合重写和后续目录治理的改动。`[移动]` 指现有文件换到新的目录。

```text
D:/Magical/30_BattleRoom/
├─ BattleRoom.gd                                     [重写] 窗口输入、演出完成、结果与观察记录交付
├─ 10_PrepareRoom/
│  ├─ BattleCatalog.gd                               [重写] 技能配置校验与事件契约索引
│  └─ BuildInitialState.gd                           [重写] 初始化阵营、个人回合和演出窗口
├─ 20_Combat/
│  ├─ BattleSession.gd                               [重写] 尝试身份、准入、候选、提交、过期校验
│  ├─ BattleCandidate.gd                             [重写] 事实和追踪共用关联字段
│  ├─ BattleUpdate.gd                                [重写] 提交结果、尝试身份、有序事实、窗口和追踪
│  ├─ State/
│  │  ├─ BattleState.gd                              [保留] 已发布台面与候选复制
│  │  ├─ RoundState.gd                               [重写] 阵营阶段与本段回合名单
│  │  ├─ TurnState.gd                                [重写] 每个 Turn 的身份、阶段和用招记录
│  │  └─ Unit/
│  │     ├─ UnitResources.gd                         [保留] 资源算术
│  │     ├─ UnitState.gd                             [重写] 退出单位整轮技能账
│  │     └─ Power/TickUnitPowers.gd                  [重写] 由对应时钟拥有者触发
│  ├─ Progression/
│  │  ├─ Advance.gd                                 [重写] 从下一个待办推进到已发布窗口
│  │  ├─ BattleWindow.gd                            [重写] 窗口身份、普通出手及预约资格投影
│  │  ├─ SettleBoundaryEffects.gd                    [移动] Round 与 Turn 共用的阶段效果
│  │  ├─ Battle/
│  │  │  ├─ PrepareBattle.gd                         [移动] 开场阶段及其效果
│  │  │  └─ FinishBattle.gd                          [移动] 确定终局与事件交付
│  │  ├─ Round/
│  │  │  ├─ PrepareRound.gd                          [移动] 阵营开始，登记本方 Turn
│  │  │  └─ FinishRound.gd                           [移动] 阵营 Finish 与交棒
│  │  ├─ Turn/
│  │  │  ├─ PrepareTurn.gd                           [移动] 个人 Prepare 与进入
│  │  │  └─ FinishTurn.gd                            [移动] 个人 Finish 与关闭
│  │  └─ Insertion/
│  │     ├─ InsertUltimate.gd                        [移动] 大招插入 Turn 与退出
│  │     └─ EnterReplacement.gd                      [移动] 可选补位和入场结清
│  ├─ Decision/
│  │  ├─ BattleIntent.gd                             [重写] 出技、结束、预约、演出完成、补位
│  │  ├─ PlayerOperation/                           [保留] 读取合法技能和目标
│  │  ├─ EnemyActionOptions.gd                       [重写] 普通技能选择与大招就绪分开
│  │  └─ EnemyAI/ChooseAction.gd                     [重写] 普通出手和大招分别交意图
│  ├─ Resolution/
│  │  ├─ Action/
│  │  │  ├─ ActionRequest.gd / ActionInstance.gd     [重写] 保留因果，显式带执行身份
│  │  │  ├─ ActionEligibility.gd                    [重写] 共用角色、技能、目标和费用校验
│  │  │  ├─ ResolveActionChain.gd / DrainExtraActions.gd [保留] 主技能收口与普通派生顺序
│  │  │  ├─ ResolveAction.gd                         [重写] 统一执行入口，退出额度参数
│  │  │  ├─ 10_PrepareAction/PayAndStartAction.gd      [重写] 扣费与发布技能开始
│  │  │  ├─ 20_ResolveSkillEffects/ResolveSkillEffects.gd [保留] 执行技能效果
│  │  │  └─ 30_FinishAction/FinishAction.gd           [重写] 技能收尾，退出防御旧账和敌方计时
│  │  ├─ Hook/                                      [保留] 同步读值与 Power 贡献
│  │  ├─ Operations/
│  │  │  ├─ BattleOperations.gd                      [保留] 技能和 ECA 的共同操作入口
│  │  │  ├─ UnitResources/                           [保留] 资源写入和事实
│  │  │  └─ Damage/
│  │  │     ├─ DealDamage.gd                         [重写] 调整扣精与生命公式的顺序
│  │  │     ├─ ApplyDamage.gd                        [移动] 两处写入共用
│  │  │     └─ 30_ReadDamageFormulaInputs/           [重写] 读取实际扣后值
│  │  ├─ ReactionInterpreter/                        [重写] Schema、Index 与按阶段取身份
│  │  ├─ EventWindow.gd                             [保留] 单次阶段通信
│  │  └─ MessageBus.gd                              [保留] 候选内请求
│  ├─ View/BattleView.gd / BattleView.tscn            [重写] 选人、技能资格、预约反馈、左栏挂载
│  ├─ View/BattleHistory.gd                          [新增] 从已提交事实投影左侧历史
│  ├─ View/Playback/BattlePlayback.gd                [重写] 带窗口和原事实引用报告演出
│  └─ Monitor/CombatMonitor.gd                       [重写] 时序、尝试隔离和事件明细
└─ 30_FinishRoom/DeliverResult.gd                      [保留] 保存重试与回图交付

D:/Magical/10_Content/
├─ Battle/Definitions/BattleSkill.gd                  [重写] 去掉旧整轮用招字段
├─ Battle/Definitions/BattleEnemyPolicy.gd             [重写] 大招资格与已定计时配置
├─ Battle/Definitions/Power/                          [重写] 事件去重与持续时钟契约
├─ Battle/Shared/Skills/guard.tres                    [重写] 去掉旧整轮限次
└─ Characters/Enemies/瓦尔克/
   ├─ enemy_policy.tres                               [重写] 迁明确的计时阶段
   └─ Skills/boss_ultimate.tres                       [重写] 按实效攻击力计算 108% 生命伤害

D:/Magical/tests/
├─ silver/test_battle_session.gd                      [重写] 准入、预约、失败回滚和发布
├─ silver/test_combat_timelines.gd                    [重写] Round/Turn 与两连、派生、补位时序
├─ silver/test_battle_core.gd                         [重写] 更新身份和伤害断言
├─ battle_room_smoke.gd                               [重写] 真实输入、左栏、Monitor 和终局交付
└─ support/battle_trace_export.gd                     [重写] 从房间接发布与观察记录
```

`Battle`、`Round`、`Turn` 和 `Insertion` 是 `Progression` 下的同级目录。`BattleWindow.gd` 投影窗口，`Advance.gd` 负责预约顺序和演出后的续接。精力与生命写入共用 `Damage/ApplyDamage.gd`，由 `DealDamage.gd` 分别在读取生命公式前和待扣响应后调用。

## 实施顺序与验收

1. **贯通发布出口。** 会话为每次提交或拒绝分配尝试身份，候选统一关联事实与追踪。会话用例核对米菈回精后队友插大，以及两连后的大招读取待到期 Buff。房间用例核对历史、Monitor 和演出引用。
2. **切换整个回合入口。** 迁移三即时盾卫、同阵营角色来回切换、主动结束、敌方既定顺序、阵营交棒和补位恢复。同一次切换更新 Catalog、UI、AI、左侧历史、Monitor 和测试导出，撤掉旧额度、旧时序归组和重复的播放字段。首轮默认玩法要能通过新链路正常通关。房间重新进入沿用当前重开行为，World 的清关交付继续用同一已发布结果重试。
3. **迁内容时钟和伤害。** 核对瓦尔克常规计时、周期回精、个人 Buff 到期、精力先于生命与 DoT。双盾分摊、零实扣、反击 FIFO、阶段伤害批次和补位后的续接，均用测试核对原断言保护的玩法。
4. **复验。** Flat GUT 通过 59/59，覆盖全灭后补位和接受败北两种选择。真实房间 `opening`、`sharing`、`finish` 均通过，覆盖开局、双盾、敌方演出预约补位、跨轮后再补位、终局保存重试及回图。凯德的同一大招在有 Monitor 正常播放、无 Monitor 正常播放、无 Monitor 跳过三种情况下，台面、窗口、有序事实和历史逐项一致。双盾用例保留阿尔班实扣 7 生命、3 精力和罗恩实扣 40 生命、4 精力，并核对同一步号下的失败与成功重提各有独立尝试。

两条会话验收样例分别从米菈回精和追加常规回合推演。第一条核对已结束回合的莉薇娅实际回精 1 点，从 99 充能到 100，预约后以独立回合开大并接回米菈的 Finish。第二条用测试技能发出 `request_turn`，核对莉薇娅在同一阵营 Round 获得新常规 Turn，两次常规 Finish 各推进一次 Buff 时长。样例给出配置信息、JSON 步骤和可复核的身份。

[Flat GUT 汇总](C:/Users/admin/.codex/visualizations/2026/12/01/01a22f5d-8e21-75a1-a991-19ebfffdf328/flat-gut-optional-replacement.json) · [开局与演出预约](C:/Users/admin/.codex/visualizations/2026/12/01/01a22f5d-8e21-75a1-a991-19ebfffdf328/battle-room-optional-opening.json) · [双盾与继续战斗](C:/Users/admin/.codex/visualizations/2026/12/01/01a22f5d-8e21-75a1-a991-19ebfffdf328/battle-room-optional-sharing.json) · [终局保存与回图](C:/Users/admin/.codex/visualizations/2026/12/01/01a22f5d-8e21-75a1-a991-19ebfffdf328/battle-room-optional-finish.log) · [两条会话验收样例](<C:/Users/admin/.codex/visualizations/2026/12/01/01a22f5d-8e21-75a1-a991-19ebfffdf328/battle-session-examples/战斗会话验收样例.md>)

| 发布与展示的验收局面 | 要核对的结果 |
| --- | --- |
| A 防御，切到 B 出手，切回 A，再由 A 主动结束 | 左栏与 Monitor 时序都按实际先后排列。A 的两招和 Finish 关联同一个 Turn，Prepare、Finish 各一次。当前资格来自正式窗口与选项。 |
| 敌方 A 的技能结清，演出中我方 B 预约大招。分别播完和跳过 | 两次都显示 `A 技能 → B 插入大招 → A Finish`。左栏大招只有一条，Monitor 能沿原事实回查其独立 Turn 和播放记录。重复或过期完成信号只产生诊断结果。普通选招暂停，失效预约保留前招结果且原进度继续。 |
| 两次尝试从同一已提交步开始，第一次已产生行动、伤害和事件记录才失败，第二次成功 | 回滚尝试在 Monitor 可见并有明确状态，成功尝试的事件、请求与各份伤害独立归组。左栏只追加成功提交的事实，最终资源和 RNG 符合回滚预期。 |
| 同一组输入分别挂载与不挂载 Monitor | 已提交台面、下一窗口、有序事实和左侧历史一致。测试导出从房间收记录，两次都能对照事实和播放引用。 |
| 敌方技能击倒一名首发，玩家已有大招预约，然后再点补位 | 大招先执行，再补位，然后接回敌方 Finish。若玩家继续等待，存活角色照常行动。 |

[Flat GUT 与房间复验命令](<D:/Magical/原型开发流程.md:89>) · [现行补位请求与记录](<D:/Magical/原型开发流程.md:178>) · [双盾夹具](<D:/Magical/tests/fixtures/guard_sharing/double_guard_encounter.tres>)

## 待校正的决策

| 具体局面 | 当前口径 |
| --- | --- |
| 有一张卡想授予后置额外回合，并保留 Buff 时长 | 「回合-06」仍为待定。再动奶的已定规则授予常规个人 Turn |

## Goal Mode prompt

```text
在 D:\Magical 落地《Battle 回合与技能重写方案.md》中已批准的范围，直到可在真实战斗房间验收。先读该方案、《战斗玩法讨论记录.md》和《3G1I.md》，用 30_BattleRoom、10_Content 和 tests 核对现役入口。玩法取决于讨论记录的「已定」和用户后续拍板。遇到会改变玩法的待定项，用具体战斗局面提问，并继续其余可独立实施的工作。

以现役会话和房间入口切换整条路径。落实阵营 Round、个人 Turn、即时技能逐招限次、统一个人 Finish、敌我对等的大招预约与插入回合。用米菈回精后队友插大及两连后本人预约大招验证真实时点。演出播完或跳过后兑现预约，再接回原进度。按方案撤掉旧行动额度、防御整轮限次、重复字段和旧推进入口，逐项迁移受影响的内容、AI、ECA 与测试。保持普通派生、伤害事件、补位和终局交付的顺序契约。按已确认规则迁精力、生命和伤害时钟。

通过 BattleUpdate 发布有序事实、窗口和诊断追踪。给每次尝试独立身份，统一事实与追踪的关联字段，播放引用原事实和窗口。加极简左侧 Round / Turn 历史，按实际顺序记已提交技能和个人 Finish，插入大招独占一条。治理 Monitor 的时序树、失败重试串档和手工字段转发，保留事件、伤害份额、Power 和请求明细。将测试导出接到房间的观察出口。验证有无 Monitor 时台面、窗口、有序事实和左侧历史一致。

完成条件是全跑 Flat GUT，并在真实房间复验开局、角色切回与主动结束、跨阵营插入、正常播放和跳过、同一步失败后重试、双盾、补位、终局保存失败重试及回图。核对两条用户尚未一起演示的配置与实际导出，交付测试结果、记录路径、已删除的旧链路和已确认的行为差异。以实际通过的验收判断完成。
```
