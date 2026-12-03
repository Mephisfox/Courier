# BattleRoom 外层流程治理验收

2026-12-03，Godot 4.7.2.stable.steam.ed1daf0bf。现役外层已切到具名流程。生产目录与方案中的 27 份外层脚本逐一对应。22 份迁移脚本沿用原 UID，3 份旧脚本并入有实际调用者的实现，新增 4 份脚本。Resolution 的两处改动均为运行时验证器改名所需的引用更新。[当前入口导航](<./BattleRoom 重写目录结构.md>) · [方案](<../BattleRoom 外层流程治理方案.md>) · [本次证据包](<../tests/records/BattleRoom 外层流程治理验收.zip>)

## 入口与数据的迁移

| 原有分工 | 当前生产路径 |
|---|---|
| Session 开战直调 Resolution、提交与回执直达插入执行器 | [Session](../30_BattleRoom/20_Combat/Session/BattleSession.gd) 核对身份、建立候选、提交或回滚。[Progression](../30_BattleRoom/20_Combat/Progress/ProgressManager_Progression.gd) 接受三种输入，推进到下一窗口。 |
| 常规受理在 Session，施放与演出在旧 Progression | [RegularAction](../30_BattleRoom/20_Combat/Progress/Action/ProgressManager_RegularAction.gd) 串起受理、施放、个人 Turn 记账与演出。[AdmitSkillAction](../30_BattleRoom/20_Combat/Progress/Action/Progress_AdmitSkillAction.gd) 与插入共用当前行动的资格和费用交接。实际扣精力在 [WriteEnergy](../30_BattleRoom/20_Combat/Resolution/Domains/Energy/Resolve_WriteEnergy.gd)。 |
| Round 和 Turn 各分 Prepare、Finish 两份脚本 | [Round](../30_BattleRoom/20_Combat/Progress/Round/Progress_Round.gd) 保留开轮、结轮、结周期三个入口；[Turn](../30_BattleRoom/20_Combat/Progress/Turn/Progress_Turn.gd) 为常规与插入共用开闭操作，追加普通回合另在 ScheduleRequestedTurns 受理。 |
| 开局、玩家选项依赖插入执行器来初始化或查询预约 | [InsertionState](../30_BattleRoom/20_Combat/BattleData/BattleState/Progression/InsertionState.gd) 管当前演出、预约与捕获的返回身份。[插入流程](../30_BattleRoom/20_Combat/Progress/Insertion/ProgressManager_Insertions.gd) 逐窗兑现。大招进入独立 Turn，补位直接完成入场。 |
| Decision 混合技能资格、提案与输入，敌方抽取目标另有独立类 | 技能预览、普通行动、大招和派生共用 [SkillActionValidator](../30_BattleRoom/20_Combat/ActionValidation/SkillActionValidator.gd)。[EnemyActionPattern](../30_BattleRoom/20_Combat/Decision/EnemyActionPattern.gd) 在 RNG 副本上选取目标。BattleIntent 跟随 Session。 |
| Candidate 同时持有执行身份与两套记录序号 | [Candidate](../30_BattleRoom/20_Combat/Session/BattleCandidate.gd) 在产生事实与 trace 时采集因果身份；[InputRecord](../30_BattleRoom/20_Combat/BattleData/InputRecord.gd) 各自编号并绑定演出身份。输入与提交结果沿用原有交接。 |

## 如何独立推演一条嵌套行动链

在 `nested-sequence.json` 中，甲是 `a:striker`，乙是 `a:medic`，丙是 `a:guard`。以下输入编号从 1 开始，行号使用每次输入自身的 `trace.sequence`。

| 输入 | 可在实录中定位的返回点 |
|---|---|
| 2、3 | 甲、乙依次预约在同一次普通行动的演出上。两份提交共用 playback_id。 |
| 4、5、6 | 第 4 次的第 3、6 行是甲插入、甲开始施放。第 5 次拒绝父窗中乙的重复预约，第 6 次接受甲子窗中的丙。 |
| 7、8 | 第 7 次的第 3、6 行是丙插入、丙开始施放。第 8 次拒绝迟到的甲演出回执，丙仍持有当前窗口。 |
| 9 | 第 3、5 行结束丙的 Turn 并返回甲。第 6、8 行结束甲的插入 Turn 并恢复常规 Turn 身份。第 9、12 行是乙插入并施放。父队列出队复核成功才进入第 9 行对应的执行入口；乙开 Turn 后还会复核一次。 |
| 10 | 第 3、5 行结束乙并返回，第 6 行才结束甲原来的常规 Turn。 |

成功复核沿调用链定位。`_resume_playback` 先处理栈顶捕获的 Turn 与队列，`_try_queued_insertion` 对出队请求检查当前局面，[InsertUltimate.execute](../30_BattleRoom/20_Combat/Progress/Insertion/Turn/Progress_InsertUltimate.gd) 打开个人 Turn 后再次调用 `check_active`。同一请求 ID 贯穿预约、插入和施放。专项还从人为修改结束身份的独立检查点起步，核对错误返回将整个候选回滚。[Session 测试](../tests/silver/test_battle_session.gd)

**新增的时点反例。** 米菈预约时目标存活。开插入 Turn 的 Power 响应造成目标实际阵亡。在 `post-open-recheck.json` 第 3 次输入，第 3 行是获准插入，第 21 行是 `ultimate_rejected`，原因为 `target_ineligible` 且 `after_prepare=true`。第 22、24 行结清该插入 Turn 并恢复父 Turn。大招没有支付充能，也没有产生 action_started。另在隔离副本将复核提前到开 Turn 之前复用旧结果，这条用例确实失败；恢复正式实现后通过。见包内 `negative-control.diff` 和两次结果 JSON。

## 实跑结果

| 验收 | 结果 |
|---|---|
| 改前基线 | 银级 15 套 115/115，1,962 条断言。两场遭遇均完成四路采集。 |
| 改后专项与全套 | battle_session 15/15，371 条断言；银级 15 套 116/116，1,978 条断言，0 跳过。覆盖嵌套 FIFO、过期回执、失败重试与精确 RNG、追加回合、补位后 Round 边界只执行一次。 |
| 工作目录导入与干净副本 | 两次工作目录导入均退出 0。另将项目自有生产代码、内容、插件与测试复制到无 .godot 的新目录，重新导入并跑 Session 专项，15/15。 |
| 练习关 composition | 前后各 21 次输入、148 条提交事实。两版各自四路一致，两版之间逐步发布、结算事项及请求映射一致。 |
| 米菈普通遭遇 medic-regular | 前后各 57 次输入、330 条提交事实，四路及跨版比较一致。两组终局均为 ally 获胜、location_cleared 为真、返回 Map。 |
| 结构 | 包内 structure-audit.json 列出文件、UID 和 Resolution 引用变动。自有生产及测试资源未检出退出的类名和硬路径。 |

四路分别为直接 Session、正常播放、跳过播放、卸载观察窗。跨版本使用完整配置、每次输入与发布（含状态、窗口、选项、事实、trace、精确 RNG）及底层结算事项；沿用驱动对跨进程台面 ID 的归一化。房间观察行随播放模式而异，按原始行索引与请求路径核对。现场日志在改前、改后均报告 Windows 根证书库读取失败，编辑器导入另报告 Steam 安装目录的编辑器设置写入失败。正式验收运行未检出项目脚本解析或运行时错误。

## 复验

在 `D:/Magical` 的 PowerShell 中设置 `$godot` 为 `F:/Steam/steamapps/common/Godot Engine/godot.windows.opt.tools.64.exe`，将 `$proof` 设为证据根目录。以下是本轮使用的入口；改前与改后取不同输出子目录。实际日志与结果按用途命名收在证据包中。

```powershell
& $godot --headless --path . --editor --import --quit
python -B tests/verify_battle_room.py --godot $godot --output (Join-Path $proof 'before')
# 完成源码切换并再次导入后
& $godot --headless --path . --script res://addons/flat_gut/cli.gd -- --suite=battle_session
& $godot --headless --path . --script res://addons/flat_gut/cli.gd -- --tier=silver
python -B tests/verify_battle_room.py --godot $godot --output (Join-Path $proof 'after')
```

专项实录在两个独立运行中各自设置 `MAGICAL_BATTLE_TRACE`，用 `--suite=battle_session --test=nested_ultimate_reservations` 和 `--suite=battle_session --test=queued_ultimate_rechecks` 分别导出。跨版比对执行方案中调用 `compare`、`settlement_items` 和核对 `world_return` 的命令。计数大招、自动受理和独立插入 Action 按采访安排留到下一轮。
