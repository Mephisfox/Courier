# 统一大招与独立计数器验收

2026-12-03，Godot 4.7.2 headless。以大厅、地图、BattleRoom 及结果回写为实房路径。每个房间模式从独立新档进入。直接 Session 从同一战斗入口重放每份外部指令和回执。

本文保留当次验收的实录。后续版本取消了同一预约内的补选，现行规则及回归见[大招目标测试](../tests/silver/test_group_ultimate_target.gd)和[独立计数器测试](../tests/silver/test_ultimate_counter.gd)。

## 正式瓦尔克与罗恩

正式战斗中，瓦尔克自身第 1、2、3 个常规 Turn 分别在第 13、27、39 步完成，剩余次数依次为 2、1、0。第三次来源为 Turn 19，当时待继续行动的是 Turn 20。

| 同一发「震地横扫」 | 正常播放实录定位 |
| --- | --- |
| 来源与就绪 | 第 39 步事实 #2 为瓦尔克的常规 `turn_finished`，事实 #3 记录 1 → 0。 |
| 受理 | 第 39 步 trace #9。请求后缀为 `attempt/39/ultimate/1`。 |
| 施放 | 第 39 步事实 #6，插入 Turn 21，行动 `39/action/1`。一段依次访问阿尔班、米菈、凯德、罗恩。每笔输入为 108% 攻击、18 点精力伤害。本次施放实付精力和充能均为 0，无常规预算记账。 |
| 复位 | 第 39 步事实 #30 记录 0 → 3。`source_fact` 指向第三次回合完成，`request_id` 与施放相同，`successful_action_id` 指向主行动。 |
| 恢复 | 第 40 步 trace #5，结束 Turn 21，恢复插入前的 Turn 20。 |

同一场里，罗恩第 11 步在敌方演出中预约，两侧检查点的充能均为 100。第 12 步进入 Turn 8 后实付 100，剩余 0。两段都按米菈、凯德、罗恩、阿尔班访问，阿尔班的生命从 91 到 101，再到 111。[本场因果索引](</C:/Users/admin/.codex/visualizations/2026/12/03/01a23c1c-582e-7e83-a934-ff06c9c908a6/ultimate-implementation/release/warlk-turns/evidence.json>)

## 实际失血、回滚与 HUD

- 失血对照在第 4 步的「技能 2」第一段，第 6 条事实记录对瓦尔克的正数失血，第 7 条事实记录 1 → 0。第二段仍在同一行动里写入第 12 条失血事实，第 14 条事实标记施放结束。计数大招在该次演出受理，第 5 步回执兑现，第 6 步恢复 Turn 3。[失血因果索引](</C:/Users/admin/.codex/visualizations/2026/12/03/01a23c1c-582e-7e83-a934-ff06c9c908a6/ultimate-implementation/release/health-loss/evidence.json>)
- 故障对照在测试房间的派生技能挂上循环请求。首次回执触发结算上限。回滚后的整张台面与预约时相等，包括剩余 0、来源、队列、RNG 和父回合。修复测试规则后点击「重试回合推进」，复用同一演出回执。该预约成功施放一次，子技能结束在第 5 步事实 #29，复位在 #30。[回滚及重试索引](</C:/Users/admin/.codex/visualizations/2026/12/03/01a23c1c-582e-7e83-a934-ff06c9c908a6/ultimate-implementation/release/health-retry/evidence.json>)
- 同一群攻中，两名受击者依就绪事实先后入队。两种正式观察条件均只指向一个持有者。同一来源完全并列的情况用双就绪检查点验证，按登记顺序先 1 后 2。另验无目标保持 0、补位后自动兑现、Prepare 中主目标阵亡后补选、最后一个目标阵亡后进入终局。 [专项测试](../tests/silver/test_ultimate_counter.gd)
- 真实房间控件验证了敌我血条的计数显示、0 就绪、跳过后的复位与无计数时隐藏。装计数器的我方角色没有手动大招按钮。 [HUD 与配置测试](../tests/silver/test_skill_configuration.gd)

## 四路逐次对照

逐次核对配置、输入、完整提交局面、行动选项、窗口、有序事实、逻辑 trace、精确 RNG 及记录索引。房间模式另核对终局回写与返回地图。比较时仅归一化各进程生成的本场台面 ID。下表每行四路一致，房间均我方胜利。

| 场景 | 每路指令数 | 每路已提交事实数 | 实录 |
| --- | ---: | ---: | --- |
| 正式瓦尔克与罗恩 | 60 | 393 | [直接](</C:/Users/admin/.codex/visualizations/2026/12/03/01a23c1c-582e-7e83-a934-ff06c9c908a6/ultimate-implementation/release/warlk-turns/direct.json>) · [正常](</C:/Users/admin/.codex/visualizations/2026/12/03/01a23c1c-582e-7e83-a934-ff06c9c908a6/ultimate-implementation/release/warlk-turns/normal.json>) · [跳过](</C:/Users/admin/.codex/visualizations/2026/12/03/01a23c1c-582e-7e83-a934-ff06c9c908a6/ultimate-implementation/release/warlk-turns/skip.json>) · [无观察窗](</C:/Users/admin/.codex/visualizations/2026/12/03/01a23c1c-582e-7e83-a934-ff06c9c908a6/ultimate-implementation/release/warlk-turns/without_observer_window.json>) |
| 实际失血 ×2 | 15 | 140 | [直接](</C:/Users/admin/.codex/visualizations/2026/12/03/01a23c1c-582e-7e83-a934-ff06c9c908a6/ultimate-implementation/release/health-loss/direct.json>) · [正常](</C:/Users/admin/.codex/visualizations/2026/12/03/01a23c1c-582e-7e83-a934-ff06c9c908a6/ultimate-implementation/release/health-loss/normal.json>) · [跳过](</C:/Users/admin/.codex/visualizations/2026/12/03/01a23c1c-582e-7e83-a934-ff06c9c908a6/ultimate-implementation/release/health-loss/skip.json>) · [无观察窗](</C:/Users/admin/.codex/visualizations/2026/12/03/01a23c1c-582e-7e83-a934-ff06c9c908a6/ultimate-implementation/release/health-loss/without_observer_window.json>) |
| 实际失血 ×2，派生失败后重试 | 16 | 151 | [直接](</C:/Users/admin/.codex/visualizations/2026/12/03/01a23c1c-582e-7e83-a934-ff06c9c908a6/ultimate-implementation/release/health-retry/direct.json>) · [正常](</C:/Users/admin/.codex/visualizations/2026/12/03/01a23c1c-582e-7e83-a934-ff06c9c908a6/ultimate-implementation/release/health-retry/normal.json>) · [跳过](</C:/Users/admin/.codex/visualizations/2026/12/03/01a23c1c-582e-7e83-a934-ff06c9c908a6/ultimate-implementation/release/health-retry/skip.json>) · [无观察窗](</C:/Users/admin/.codex/visualizations/2026/12/03/01a23c1c-582e-7e83-a934-ff06c9c908a6/ultimate-implementation/release/health-retry/without_observer_window.json>) |
| 演武组合回归 | 21 | 148 | [直接](</C:/Users/admin/.codex/visualizations/2026/12/03/01a23c1c-582e-7e83-a934-ff06c9c908a6/ultimate-implementation/release/composition/direct.json>) · [正常](</C:/Users/admin/.codex/visualizations/2026/12/03/01a23c1c-582e-7e83-a934-ff06c9c908a6/ultimate-implementation/release/composition/normal.json>) · [跳过](</C:/Users/admin/.codex/visualizations/2026/12/03/01a23c1c-582e-7e83-a934-ff06c9c908a6/ultimate-implementation/release/composition/skip.json>) · [无观察窗](</C:/Users/admin/.codex/visualizations/2026/12/03/01a23c1c-582e-7e83-a934-ff06c9c908a6/ultimate-implementation/release/composition/without_observer_window.json>) |
| 米菈普通遭遇回归 | 54 | 344 | [直接](</C:/Users/admin/.codex/visualizations/2026/12/03/01a23c1c-582e-7e83-a934-ff06c9c908a6/ultimate-implementation/release/medic-regular/direct.json>) · [正常](</C:/Users/admin/.codex/visualizations/2026/12/03/01a23c1c-582e-7e83-a934-ff06c9c908a6/ultimate-implementation/release/medic-regular/normal.json>) · [跳过](</C:/Users/admin/.codex/visualizations/2026/12/03/01a23c1c-582e-7e83-a934-ff06c9c908a6/ultimate-implementation/release/medic-regular/skip.json>) · [无观察窗](</C:/Users/admin/.codex/visualizations/2026/12/03/01a23c1c-582e-7e83-a934-ff06c9c908a6/ultimate-implementation/release/medic-regular/without_observer_window.json>) |

## 全量回归与复验

改前 15 套 116 项，115 项通过，唯一失败为「两段群疗 · 100 充能」实际显示为零费。改后 16 套 123 项全部通过，无跳过。[基线](</C:/Users/admin/.codex/visualizations/2026/12/03/01a23c1c-582e-7e83-a934-ff06c9c908a6/ultimate-implementation/baseline.json>) · [最终报告](</C:/Users/admin/.codex/visualizations/2026/12/03/01a23c1c-582e-7e83-a934-ff06c9c908a6/ultimate-implementation/final.json>)

在项目根目录运行，验收脚本会为每种房间模式建立独立存档并导出四路 JSON。

```powershell
$engine = 'F:/Steam/steamapps/common/Godot Engine/godot.windows.opt.tools.64.exe'
$audit = Join-Path $env:TEMP ('magical-ultimate-' + [guid]::NewGuid())
& $engine --headless --path . --script res://addons/flat_gut/cli.gd -- --all
python tests/verify_battle_room.py --godot $engine --output $audit
```
