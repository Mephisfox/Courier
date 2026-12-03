# Battle OperationModel 验收记录

## 改前推演

### 两连后挂易伤

从两连夹具的技能 `effects` 进入。第一项交两笔伤害给 Damage，每笔依次锁定承伤者、确认命中、计算、实扣、派发回调并 Finish。第二击重新读存活目标。两笔都返回后，第二项才尝试对仍存活的原选目标挂易伤，即使第二击改了请求目标。用 `action_id`、效果序号、`damage_id` 和目标字段核对。若同一技能有两个独立的伤害效果，击次都可从 1 开始，效果序号应能区分。命中确认的响应先挂载再计算，本击能读到。承伤响应在实扣后挂载，从后续伤害开始参与计算。 [现行两连夹具](/D:/Magical/tests/fixtures/combat_rewrite/two_hits_then_apply.tres)

### 回合 DOT 接反击

回合开始事件由 DOT Power 提交回合伤害请求，结算按批次交给 Damage。DOT 跳过命中确认，实扣后派发承伤。反击响应按行动限次时因缺 `action_id` 跳过。改为按伤害限次时，首笔有 `damage_id`，可提交反击请求。第二笔若击倒申请人，整批结束后应以同一 `request_id` 取出并按新局面拒绝。核对事件、响应、入队、批次结束和复核的先后，以及来源 Power 实例。 [现行 DOT 夹具](/D:/Magical/tests/silver/test_combat_timelines.gd:222)

### 援护两连与双盾

从阿尔班的防御槽沿共享防御的挂载操作找到「受到援护」。首笔接触命中后的响应提出分摊，伤害窗口复核每个来源和层数，按有效比例分摊并扣层。随后逐接收者计算和实扣，所有实扣完成后才派发承伤与阵亡。第二击重新检查资格，首击已消费的层数和首击阵亡的盾位均无法再分摊。沿每笔 `damage_id` 和各份 `share_id` 核对提议来源、实扣与播放。双盾各一份 50% 和 75% 的提议应按 40% 和 60% 实际分摊。 [防御入口](/D:/Magical/10_Content/Characters/Ally/阿尔班/combat.tres) · [双盾遭遇](/D:/Magical/tests/fixtures/guard_sharing/double_guard_encounter.tres)

## 迁移后的入口

```text
D:/Magical/
├─ 10_Content/
│  ├─ Battle/
│  │  ├─ Definitions/                Skill、OperationSpec、EnemyPolicy、Power/、Encounter/
│  │  ├─ Shared/                     Skills/、Powers/
│  │  └─ Encounters/                 regular.tres、GuardDemo/guard_demo.tres、GuardDemo/Skills/
│  ├─ Characters/                    Ally/、Enemies/，各自的资料、战斗配置与专属技能
│  ├─ Equipment/                     GuardPlate/Powers/、LastStanding/Powers/
│  ├─ Gacha/
│  └─ NewGame/
└─ 30_RoomBattel/
   ├─ BattleRoom.gd / BattleRoom.tscn
   ├─ 10_Prepare/                    BattleInput、BattleCatalog、PrepareEncounter
   ├─ 20_Combat/
   │  ├─ BattleSession.gd / BattleUpdate.gd
   │  ├─ Decision/
   │  ├─ Progression/                Battle → Round → Turn → ActionWindow、Replacement
   │  ├─ Resolution/
   │  │  ├─ Action/                  ResolveActionChain、ActionResolver、ResolveEffects
   │  │  ├─ Damage/                  DamageResolver、各阶段与 Damage.Finish
   │  │  ├─ MessageBus/              EventContracts、同步派发、回合伤害与行动请求
   │  │  ├─ ReactionInterpreter/     匹配、逐条复核、求值及校验
   │  │  ├─ Operations/              登记、DealDamage、StateWrites、DamageWindow、Requests
   │  │  └─ ResolveTurnEffects.gd / ResolutionContext.gd / Selectors.gd
   │  ├─ State/                       局面、轮、回合、UnitResources 和单位 Power
   │  ├─ Monitor/
   │  └─ View/Playback/
   └─ 30_Finish/                     BattleResult、DeliverResult
```

技能的 `effects` 直接配置 OperationSpec，Power 的 `reactions` 直接配置 EventReaction，分别由技能阶段和事件契约确定准入。同步逐击操作登记名沿用 `damage`，处理器为 `DealDamage.gd`。补位的入场结清入口仍在 `Replacement/Enter.gd`，房间继续使用 `30_RoomBattel` 路径。 [操作登记](/D:/Magical/30_RoomBattel/20_Combat/Resolution/Operations/BattleOperations.gd) · [交接词典](</D:/Magical/Battle 要素交接词典.md>)

## 改前与改后实跑

| 验收 | 改前 | 改后 |
| --- | --- | --- |
| Godot headless 导入 | 退出码 0 | 退出码 0，项目脚本、资源引用及 UID 无导入诊断 |
| Flat GUT 全量 | 37/37 | 43/43 |
| `opening` | 通过 | 通过，含房间首帧、目标确认、援护两连及退出 |
| `finish` | 通过 | 通过，含重开、补位、首次保存失败后重试及回地图 |
| `sharing` | 通过 | 通过，含真实三栏 Monitor 和演出 |

`opening` 与 `finish` 分进程使用同一份独立新档，`sharing` 使用另一个新档。改后日志改用工作区的 `--log-file`，运行日志写入成功。Godot 仍报告 Windows 根证书读取失败，导入退出时仍报告 Steam 安装目录中的编辑器设置无法写入。活跃工程脚本、资源和场景的显式引用路径及已声明 UID 均核对通过。 [改前导入](/C:/Users/admin/.codex/visualizations/2026/11/30/01a229ea-a3eb-73e1-856a-90003d75b84b/operation-model/before/import.log) · [改前全量](/C:/Users/admin/.codex/visualizations/2026/11/30/01a229ea-a3eb-73e1-856a-90003d75b84b/operation-model/before/flat-gut.log) · [改后导入](/C:/Users/admin/.codex/visualizations/2026/11/30/01a229ea-a3eb-73e1-856a-90003d75b84b/operation-model/after/import.log) · [改后全量](/C:/Users/admin/.codex/visualizations/2026/11/30/01a229ea-a3eb-73e1-856a-90003d75b84b/operation-model/after/flat-gut.log) · [开局](/C:/Users/admin/.codex/visualizations/2026/11/30/01a229ea-a3eb-73e1-856a-90003d75b84b/operation-model/after/opening.log) · [终战](/C:/Users/admin/.codex/visualizations/2026/11/30/01a229ea-a3eb-73e1-856a-90003d75b84b/operation-model/after/finish.log) · [双盾房间](/C:/Users/admin/.codex/visualizations/2026/11/30/01a229ea-a3eb-73e1-856a-90003d75b84b/operation-model/after/sharing.log)

## 三栏 Monitor 对照

- **两连后挂易伤。** 原选目标存活时，序号 21、36 结清两笔伤害，序号 40 写入易伤。原目标首击阵亡时，第二笔改打 `e:left`，仍以 `e:boss` 为原选目标，序号 41 的挂载显示跳过。两项独立直伤的两笔记录都为第 1 击，`effect_index` 分别为 1、2。实际 Monitor 左栏可打开结清和单个操作，中栏可选中操作，右栏显示原目标、效果序号和结果。命中时挂载的三击为 15、15、15，实扣后挂载为 10、15、15。 [两连追踪](/C:/Users/admin/.codex/visualizations/2026/11/30/01a229ea-a3eb-73e1-856a-90003d75b84b/operation-model/after/vulnerability-after-two-hits.json) · [施加时点追踪](/C:/Users/admin/.codex/visualizations/2026/11/30/01a229ea-a3eb-73e1-856a-90003d75b84b/operation-model/after/vulnerability-timing.json)
- **回合 DOT 接反击。** 按行动限次，首笔 `damage_applied` 的中栏记录 `trigger_scope_unavailable`，没有派生入队。按伤害限次，序号 47 入队，两笔 DOT 分别在 49 和 63 结清。序号 64 取出同一 `request_id`，序号 65 因 `actor_defeated` 拒绝。Monitor 可从原承伤事件读到条件和入队，从接收处分栏查看同一请求、来源和拒绝原因。 [DOT 追踪](/C:/Users/admin/.codex/visualizations/2026/11/30/01a229ea-a3eb-73e1-856a-90003d75b84b/operation-model/after/dot-counteraction.json)
- **援护两连与双盾。** 首笔接受 50% 和 75% 两份提议，实际按 40% 和 60% 分配。阿尔班分得基础生命 40、精力 3，待扣生命依次为 13、11、8，实扣生命 7。罗恩实扣生命 40、精力 4。首笔所有实扣先于承伤回调，两份「受到援护」各扣一层，第二击由莉薇娅承担。同一 `share_id` 在 Monitor 内串起提议、分摊、计算、写入和播放，播放记录保留提议的 Power 定义、实例与响应身份。 [真实房间追踪](/C:/Users/admin/.codex/visualizations/2026/11/30/01a229ea-a3eb-73e1-856a-90003d75b84b/operation-model/after/sharing.json)

全量用例还验证了同优先级前写后读、轮开始拒绝 ActionPower、承伤按实际行动上下文挂载、ActionPower 覆盖两击并在派生前清理、补位先申请后补充能、动态 FIFO、跨入口 128 条上限及回滚、成功后一次发布。敌方覆盖首发绑定和失效随机回退、受理前 RNG 只读、拒绝回滚、就绪且合法的大招优先、常规回退及大招重置。主行动更新自身计时后才派发结束事件，整个派生链结清后才推进敌方游标。 [响应契约](/D:/Magical/tests/silver/test_reaction_contract.gd) · [行动与时序](/D:/Magical/tests/silver/test_combat_timelines.gd) · [敌方与回滚](/D:/Magical/tests/silver/test_battle_session.gd) · [补位追踪](/C:/Users/admin/.codex/visualizations/2026/11/30/01a229ea-a3eb-73e1-856a-90003d75b84b/operation-model/after/reserve-entry.json)
