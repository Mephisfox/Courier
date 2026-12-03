# Battle 敌方大招与 Observer 治理方案

> 历史版本。当前生产结算入口与复验方法见[领域函数内核验收](<./BattleRoom 领域函数内核验收.md>)。本文记录当时的决策和实现。


2026-12-02 · 采访定稿，已实施。实际目录、定向结果与逐步实录见[验收记录](<./Battle 敌方大招与 Observer 验收记录.md>)。以下保留实施前的设计约定。任务原文见 [Goal Mode Prompt](<./Battle 敌方大招与 Observer 治理 Goal Mode Prompt.md>)。

## 一、从配置者看到的技能开始

**双方大招都开启施放者的插入 Turn。** 我方由玩家决定何时按下，兑现时支付充能。敌方由已装备的大招观察自身战斗事实，计满后在允许的窗口自动施放这招，资源费用为零。进入大招请求之后，两方共用窗口、预约、复核、施放和恢复。上一轮实现和测试过的“在自己的常规 Turn 放大招”由本次玩法裁决退役。

| Skill 类别 | 该类别要填的参数 | 谁发起，使用哪个 Turn |
| --- | --- | --- |
| 技能 1 | 精力消耗，可为 0 | 玩家或常规敌方 AI 选招，在自己的常规 Turn 使用 |
| 技能 2 | 精力消耗，可为 0 | 同上。技能 2 的动态加价仍在求解时募集 |
| 我方大招 | 充能消耗 | PlayerOperation 提交，使用插入 Turn |
| 敌方大招 | 计数器类型、次数（正整数） | 计数达标提出一次待发，使用插入 Turn |
| 防御 | 无类别专属参数 | 在自己的常规 Turn 使用，回精等效果由 Operations 配置 |

保留共同的技能身份、名称、主目标资格和效果。常规技的 `immediate` 只决定常规 Turn 的后续出手。两类大招的 Turn 归属由类别唯一确定，移除可编辑的 `cast_mode` 和大招资源上无效的 `immediate` 配置。预约目标失效沿用已有目标规则，瓦尔克已配置的阵亡目标补选仍生效。它与观察什么、累计几次分别由目标规则和计数器负责。

**五种类别映射四个槽**，即技能 1、技能 2、大招、防御。角色装配继续只引用 Skill。双方大招映射同一个槽，装载时按阵营检验可装备的类别。保持当前我方四槽和敌方可少装的规则。瓦尔克的配置读起来就是“敌方大招 · 自身常规 Turn 完成 · 3 次”，无需再去 EnemyPolicy、角色或遭遇寻找周期、观察器绑定和完成动作。

Godot Inspector 随类别切换实际可编辑的字段，切换、保存、重载后只保留有效值。装载入口对非当前类别的有效载荷、未知类型、越界费用、非正次数、重复槽和阵营错配给出带资源身份的错误。中性默认值可按序列化方式统一处理。预览、费用提示、选招、提交复核与扣款使用同一套类别语义。对照用例包括零精力技能 2、带动态加价的技能 2，以及通过效果回精的防御。[技能定义](./10_Content/Battle/Definitions/BattleSkill.gd) · [装配校验](./30_BattleRoom/10_PrepareRoom/BattleCatalog.gd) · [资格和费用](./30_BattleRoom/20_Combat/Resolution/Pipelines/SkillEligibility.gd)

## 二、计数器观察哪一次读写

| 用户确认的类型 | 唯一计数单位 | 可以事先推演的结果 |
| --- | --- | --- |
| 自身常规 Turn 完成 | `turn_finished`，完成者等于持有者，`turn_kind == regular`。在 Turn 收尾效果、回精及派生结清、状态关闭后交付 | 自身三次常规 Finish 计三次。合法追加的常规 Turn 也计一次。自身插入 Turn、他人 Turn、阵营 Round、同一 Turn 的 `turn_ended` 均计零次 |
| 自身受到实际失血 | 每一份 `health_lost`，`recipient` 等于持有者且 `actual_damage > 0`，每份加 1 | 同一招两段分别实扣 6 和 2，计两次。一次掉 80 血计一次。仅扣精、实际扣血为零或另一人失血均为零。中毒经过同一管线导致自身实扣，也计一次 |

失血事实已在实际生命写入之后产生，伤害管线按承受者发布结果，再处理同步 Power 响应。沿用这条事实，避免从 `hit`、`damage_finished`、HUD 数字或回合末血差再算一次。Turn 的情况相反，已有 `turn_finished` 完成记录，但正式声明的 Power 时点是较早的 `turn_ended`。应把现有完成记录接入可观察事实的正式交付，用同一条记录服务各消费者。开放给 Observer 读取，不会自动开放一个可配置的 Power 响应时点。[伤害交付](./30_BattleRoom/20_Combat/Resolution/Pipelines/Damage/ResolveDamage.gd) · [Turn 收尾](./30_BattleRoom/20_Combat/Progression/Turn/FinishTurn.gd) · [事实交付](./30_BattleRoom/20_Combat/Resolution/Bus/Facts/DeliverFact.gd)

**计满保持就绪，只保留一次待发，成功施放后清零。** 以次数 2 为例，实扣三次的进度是 `0 → 1 → 2 → 2`。第一次达到 2 的来源事实给这次待发身份。等待、预约和施放中的新命中都不会再攒一发。主技能、收尾及其派生技能链成功返回时消费这一份就绪，进度回到 0。随后发生的新事实可开始下一轮。当前 `action_finished` 早于 Power 清理及派生结清，不能作为此次消费的凭据。记录主施放的 actor、skill、action、插入 turn 和对应待发身份，具体成功点可沿用现有插入执行器等待整条链返回的位置。[技能收尾](./30_BattleRoom/20_Combat/Resolution/Flows/UseSkill/30_Finish/FinishSkillUse.gd) · [派生结清](./30_BattleRoom/20_Combat/Resolution/Flows/SettleBeforeAdvance.gd) · [插入 Turn](./30_BattleRoom/20_Combat/Progression/Insertion/InsertUltimate.gd)

## 三、Observer 放在求解器里的位置

这里的动机是让玩家能看懂“刚才哪一件事让敌人现在要开大”，并让脱离房间场景的 Session 在同一时点得出同一结果。完整链路如下。

```text
Turn / Pipeline 实际写入 → Bus 交付具名事实 → Observer 更新本场实例进度
                                          └ 达标留下一个待发身份
PlayerOperation 提交我方意图 ──┐
Progression 接受就绪的敌方请求 ─┴→ 共用大招插入 → UseSkill 及派生结清 → 恢复推进
Session 提交候选 → BattleUpdate → HUD / Playback / 观察窗
```

| 1+3 | 在这条链上能核对什么 |
| --- | --- |
| 顺序组合性 | 一份实际失血先于对应计数变化，计满先于预约，预约先于执行，主技能及派生成功先于清零。第一击计满，整招的其余段和同步响应照常完成 |
| 引擎中的引擎 | 只有 Progression 能决定何时插入。Session 在既定输入及演出边界回执下独立求解，视图的开关和播放速度不参与裁决 |
| ECA 解释器 | 生产者给出事件及实际参与者，Observer 按所属实例和条件累计，允许的结果是更新进度和留下待发。Power 在各自已开放的时点继续执行自己的响应 |
| Operation 模式 | Skill 用 Operations 表达施放后的效果。计数器说明何时提出施放，成为大招后调用同一条效果链。新增可配置效果归 Operations，新增计数类型归 Observer 及其所需的生产者事实 |

**事实由写入者交付，Observer 按事实读取。** 在候选中公布不可变事实时折算一次，保留批次原顺序。以实际交付为入口，匹配的两个事实类型才触发本次规则工作。发布计数变化时带上来源事实、实例、技能、前后值及阈值。未来若需要“由克制造成的失血”，由实际裁决克制的生产者把已采用的结果交给失血事实，或附稳定的因果引用。无需在 Observer 重跑公式。首版只实现上述两种类型。

**Draft 与 State 按寿命区分。** Turn 完成、单次失血及本次计数变化属于有序事实，交付时已经确定，可以随 BattleUpdate 导出。跨步有效的进度、首次就绪身份及已预约请求属于候选战斗状态，随 Session 一次提交或回滚。实例键用本场单位身份和装备的技能，同一 Skill 资源可供多个实例独立计数。阈值和类型来自 Skill。就绪由饱和进度确定，预约归既有插入队列。同一事实可供多个消费者读取，单个计数器只消费一次。事实序号须连同所属提交身份回查。重绘、打开观察窗、重看播放或重复提交已消费的演出回执都不会累计。首版沿用事实和候选状态即可表达这两种寿命。[候选与因果记录](./30_BattleRoom/20_Combat/BattleCandidate.gd) · [Session 提交](./30_BattleRoom/20_Combat/BattleSession.gd) · [Flat Study 的当期产物](</D:/Flat_Study/00_ECS/60_SystemDraft/README.md>)

## 四、从待发到插入的执行约定

1. **达到阈值。** Observer 在该候选内留下唯一待发和来源，只写自己的进度。原技能、同批事实、同步 Power 和已获准的派生按原顺序结清。Power 响应、Observer 和演出都无权在第一击与第二击间打开选择。
2. **到达既定窗口。** Progression 在开放可插入的行动或演出窗口时受理待发，并在发布该窗口给外部输入前处理当时可受理的自动请求。行动空档可直接插入。演出中的请求进入该窗口的 FIFO，播完或跳过时兑现。终局、最后补位选择及未开放插入的中间阶段遵守原有窗口权限。普通敌方选招、预算及常规回合仍走自己的 Decision 链。
3. **决定先后与目标。** 已确认的同窗预约保持 FIFO，含补位。子窗口结清后继续父窗口。工程默认按首次就绪事实的提交顺序取自动请求，同一事实并列时按固定席位顺序。每个获接纳的请求独立编号，能连接来源事实、预约窗口、兑现结果及恢复位置。同一候选可能产生多份请求，单用 attempt ID 加固定后缀会撞号。目标由共用资格规则提供，自动请求以房间的确定性 RNG 选定合法主目标。预览与无目标扫描不消耗 RNG。正式受理目标时推进一次，执行时复核。瓦尔克的预约主目标阵亡且仍有合法目标时，沿用其补选规则。
4. **暂不可放。** 无目标、施放者暂失资格或预约兑现前失格时保留就绪。已失效的预约出队并记录原因，继续处理其他请求。下个有意义的合法窗口可以重试。同一待发在同一未变化窗口最多尝试一次。区分外部重复提交、内部正常失格与求解错误。工程默认，若插入 Turn 的 Prepare 已合法执行，而 Prepare 中的 Power 又使施放条件失效，则保留已经发生的 Prepare 事实，按该插入 Turn 的收尾约定关闭、恢复上层并继续 FIFO。该请求无技能支付、无成功事实、无计数重置。真正的求解错误回滚整个候选，已有提交仍可用。
5. **成功与回滚。** 每份获准的请求只施放一次。我方在实际施放时支付充能一次。敌方校验该技能的一份就绪，精力、充能和常规预算均不因大招费用扣减。共同的主技能及派生结清后，敌方消费对应就绪。插入 Turn 仍按既定演出、允许的子预约和 Finish 顺序退出，接回被暂停的位置。因果、计数、队列和 RNG 都服从候选的原子提交。终局停止受理该局待发。
6. **核对所有入口。** 常规选招、外部伪造的敌方大招指令及 Power 的 `request_action` 都不能直接执行这两类大招。当前 `derived` 会略过装配与施放模式检查，应在派生引用装载及兑现复核两处挡住，普通派生技能继续使用现有路径。只要正式流程已定义，在房间、脚本驱动和回放中就不应再有第二个能代替计数器提交大招的入口。[窗口与 FIFO](./30_BattleRoom/20_Combat/Progression/BattleLoop.gd) · [回合与预约状态](./30_BattleRoom/20_Combat/State/TurnState.gd) · [派生执行器](./30_BattleRoom/20_Combat/Resolution/Flows/20_FollowUpSkills/ResolveRequestedSkills.gd)

**同窗排序的可执行样例。** 工程默认在同一稳定窗口先收齐当时可接纳的自动请求，按序绑定到该窗口，再启动队首。设行动空档出现两份待发 A、B，它们都属于父窗口。A 插入后，玩家在 A 的演出里新预约 C，则施放顺序为 A、C、B。C 结清后返回 A，A 的插入 Turn 结束后才轮到 B。B 届时重查目标和施放资格。这个约定使 A 开出演出窗口的瞬间不会改变 B 的归属。

## 五、目录预见及旧链退役

以下只列涉及的分支。文件名是定位建议，施工者可按真实调用合并或改名。

```text
10_Content/
  Battle/Definitions/               BattleSkill.gd 定义五类及对应参数，BattleEnemyPolicy.gd 管常规选招
  Characters/Enemies/瓦尔克/Skills/  boss_ultimate.tres 直接配置类型和次数
30_BattleRoom/
  10_PrepareRoom/                   校验技能与槽，按已装配技能建立本场计数实例
  20_Combat/
    Observer/                       从这里查“哪些事实可观察，如何计一次”
      ObserveBattleFact.gd          已声明事实的交付入口，按事实类型定位实例
      UltimateCounter.gd            两种匹配规则、累计、就绪与成功消费
    State/                          跨步保存实例进度和就绪来源，既有 Turn 状态保存插入预约
    Decision/PlayerOperation/       提交玩家的大招与目标
    Decision/EnemyAI/               普通技能决策，已有选目标逻辑可供自动请求复用
    Progression/Turn/               声明并交付 Turn 已完成事实
    Progression/Insertion/          接纳就绪、排队、复核、执行及恢复，双方共用
    Resolution/Bus/Facts/           正式事实的身份、顺序及交付
    Resolution/Pipelines/           实扣生命、施放资格和费用
    Resolution/Flows/               双方共用技能、同步响应和派生结清链
    BattleSession.gd                受理外部输入，推进并提交候选
  View/
    ObserverWindow/                 可选观察窗的场景和脚本，接收 BattleUpdate 与房间诊断
    Playback/                       按已发布顺序表现实际变化
    BattleEnemyMeters.gd            从已发布进度显示剩余次数及就绪
```

首个规则很小，若 Observer 入口只是转发一行，可将其与计数规则合在同一文件。可发现的职责是观察入口、跨步状态、插入受理、观察窗。保留这四处的读写边界即可。无需新建 Godot Autoload、逐帧轮询、通用订阅 DSL、第二套 Bus 或完整的 SystemDraft 框架。

| 当前绕路 | 施工动作与核对办法 |
| --- | --- |
| `BattleSkill.cast_mode`、装配按类别数量算槽、菜单按模式分流 | 更新正式 Skill、角色装配读取、我方菜单、tooltip、费用、AI 常规选择和 catalog.describe。改一份真实资源后，Inspector、槽位、合法性和实际支付一起变 |
| `enemy_policy.ultimate_period` → BuildInitialState 写单位 timer → FinishTurn 专门减时 → InsertUltimate 专门重置 | 把瓦尔克的 3 迁入 Skill，两种计数来源走 Observer。移除旧字段、专用事件与摘要。保留 EnemyPolicy 的 `skill_order`、`regular_energy_budget` 及 Power 自己的层数、次数、期限 |
| EnemyActionOptions / ChooseAction 查零 → BattleRoom 在发布后轮询 → Session 再验 AI 大招 | 删除 `_propose_enemy_ultimates`、`next_enemy_ultimate_intent` 及对应 preview、信任旧 `decision_source` 的通路。普通 AI 选招继续可用。直接 Session 只接收真实外部输入及规定回执，自动大招在求解过程中出现一次 |
| `boss_timer` 在 Playback、HUD 和 Monitor 分别识别。实录把自动大招录成外部命令 | 更新投影、录制、直接 Session 回放与比较器。用正式计数变化和已提交状态呈现。区分触发事实、内部请求、技能结果和外部指令 |
| 顶层 `Monitor/CombatMonitor` 和场景引用 | 用 `View/ObserverWindow/` 承接有用的时间线、因果回查和失败诊断，接收交互/演出附加记录并标明来源。移除旧节点、类、转发接口、测试路径和无用资源。观察窗关闭或完全不实例化均可打完整局 |

正式资源审计起点为 14 个 Skill、11 份装配。重点迁移 `power_ultimate`、`medic_ultimate`、`group_restore` 的 100 充能及瓦尔克大招。旧专项里有“敌大扣 100 精力”“耗 80 精力的防御用于测预算”“常规模式大招可用”三处需按新玩法更换断言或夹具。预算专项改用合法的付费普通技能，继续检验动态预算。文档在施工验收后更新现行段落，历史实录按版本保留。[瓦尔克大招](./10_Content/Characters/Enemies/瓦尔克/Skills/boss_ultimate.tres) · [旧 AI 策略](./10_Content/Characters/Enemies/瓦尔克/enemy_policy.tres) · [技能专项](./tests/silver/test_skill_configuration.gd) · [预算专项](./tests/silver/test_enemy_round_budget.gd)

## 六、实施顺序与定向验收

1. **先让瓦尔克在真实房间开出一次大招。** 用瓦尔克的“常规 Turn 完成 ×3”贯通 Skill → 正式事实 → 计数 → 共用插入 → HUD。从真实入口替换旧链，同步让米菈保留“预约不扣费、实际施放扣 100、原 Turn 可恢复”。由房间和直接 Session 各自求解并记录。
2. **只换配置做反例。** 用可装载的对照资源把同一招改成“自身受到实际失血 ×2”，保持效果和 AI 策略相同。两段实扣后只待发一次。第一击已满时仍先走完第二击。换回 Turn 类型，再受同样两击应计零次。让两份敌人装配引用同一份 Skill，验证按战斗实例隔离、同窗排序和请求身份。测试从资源装载进入生产链，避免直接改 timer 或强塞 ready 绕过观察。
3. **验证插入边界。** 覆盖暂时无目标后恢复、同窗多预约含补位、预约目标阵亡后按规则补选、插入 Prepare 后失格仍能推进、重复演出回执、派生绕路、失败候选回滚。核对付款、成功次数、清零、等待期间额外失血、RNG、挂起与恢复的 Turn ID。额外常规 Turn 有效、插入 Turn 无效分别用真实完成事实验证。
4. **观察与求解对照。** 同一入场配置、种子、外部选择和逻辑窗口回执，在直接 Session、正常播放、跳过播放、无观察窗房间各自运行。逐步比对计数、因果、待发/预约、施放、资源、合法选项、窗口、精确 RNG 和终局。为受控的短场景确实造出一次大招成功，导出由来源事实贯通到恢复原 Turn 的记录。自动大招不得出现在外部输入流。动画与被拒尝试的诊断保留其各自来源。[现有直接回放](./tests/support/direct_battle_replay.gd) · [四路比较器](./tests/compare_battle_runs.py)
5. **清理后交付。** 运行 Godot 4.7 导入、受影响的 Flat GUT 定向套件及上述实房对照。本轮只做定向验证。搜索旧名字及旧语义，清理正式入口、测试、场景、废弃脚手架与兼容壳。同步 3G1I、Operation 讨论记录、现行目录及核验说明。交付实际运行命令、日志路径、通过/失败/跳过数、已退役断言及目录微调依据。留给配置者一组未共同跑过的合法变体和复验入口，区分实施自验与用户亲验。

**用非 100 充能识别写死的显示。** 现有三份正式我方大招都是 100 费，Playback 也在达到充能上限时显示“大招就绪”。复制米菈大招并将费用改成 60，在施放者、目标和窗口均合法时，从 59 充到 60，核对选项、HUD 和演出的就绪提示。预约后仍有 60，实际施放后扣到 0。充能槽的容量仍是 100。[当前演出判断](./30_BattleRoom/View/Playback/BattlePlayback.gd)

**判定完成的例子。** 配置者只看“自身实际失血 ×2”和共用插入规则，就能预报“第一招只有精力损失，计 0。第二招两次扣血，计满。其演出期间只有一份预约。兑现才开敌方插入 Turn。成功后清零，回来继续原推进”。换成“自身常规 Turn 完成 ×2”，同一串伤害将不再使敌方开大。两次预报都应能用正常房间的实际记录逐条核对。
