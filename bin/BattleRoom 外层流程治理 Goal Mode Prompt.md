# BattleRoom 外层流程治理 · Goal Mode Prompt

在 `D:/Magical` 的实施会话中，将下方整段作为 Goal Mode 的目标。配套文档是[外层流程治理方案](<./BattleRoom 外层流程治理方案.md>)。

```text
完成 D:/Magical 的 Godot 4.7 项目 BattleRoom 现有战斗外层治理，贯通生产入口，运行验收并交付证据。以项目根目录《BattleRoom 外层流程治理方案.md》的采访结论和目标目录为准。先读该方案、3G1I.md、bin/BattleRoom 重写目录结构.md 的当前入口，再对照 30_BattleRoom、10_Content 与 tests 的现行实现。

本轮的两个范围决定已经确认。第一，治理现役外层，计数大招、自动受理和独立插入 Action 留到后续机制开发。第二，BattleData/InputRecord.gd 首版只承接一次输入的有序事实和 trace；原指令和提交结果继续通过现有接口交接。保留当前 Resolution 的领域结构与求解顺序，仅调整这次迁移直接涉及的调用和类型引用。

1. 改源码前，按方案运行两场真实遭遇，保存直接 Session、正常播放、跳过、卸载观察窗的基线。记录可复现的既有失败。沿 begin、submit、complete_playback 三个入口，找出 Session 直连开战及插入执行器的位置、常规施放的两段实现，以及选项查询对插入流程的反向依赖。

2. 将 Session、Candidate、Intent、Window、Update 归入 Session/。Session 持有已提交局面，核对输入身份，调用主流程后提交或回滚。InputRecord 在产生事实和 trace 的位置接收当时的因果身份，保持两套序号、原始行索引及演出关联。候选局面、运行栈、待处理请求、失败状态归 Candidate。失败的事实留在此次候选内，trace 可随错误返回。BattleData/BattleState 按 Units、Powers、Progression 归类。提取 InsertionState，供开局初始化、玩家选项、重复预约查询与父窗恢复共用。

3. 外层执行顺序集中在 Progress/。ProgressManager_Progression 管开战、推进与开放窗口。Round 合并 Prepare/Finish 文件，保留 begin_round、finish_round、finish_cycle 三个独立调用与返回。Turn 合并个人回合的 open/finish，追加普通 Turn 的资格与排程仍归 Turn。Action/ 收齐常规受理、资格交接、施放、即时技能后续以及演出窗口。ActionValidation/SkillActionValidator.gd 同时支持选项预览和实际施放复核，核准费用由 Resolution 在施放时实际支付。追踪内核派生及技能加价贡献声明对旧验证器的引用。Decision 的 EnemyActionPattern 吸收敌方抽目标步骤；预览使用 RNG 副本，受理后的 RNG 写入候选，整次失败可回滚。

4. Insertion/ 管何时受理、队列归属和父子窗口恢复。独立大招 Turn 在 Insertion/Turn/，调用公共 Turn 的开闭。保留预约、出队和开 Turn 后各自的复核时点。补位填席并完成入场响应后交还控制权。同一演出 ID 可跨 step 连续受理预约；子窗完成后按捕获的 Turn 身份收尾，再读父窗剩余请求。主流程与插入流程的追加 Turn 受理点要能从实际调用读出。只有 ProgressManager_ 和 Progress_ 作为本轮统一职责前缀。

5. 接通准备房间、场景及无 UI 的直接 Session，迁移受影响的类、UID、资源路径、测试夹具和当前目录导航。去掉迁移后只为旧入口转发的实现。读者应能在新目录分别找到“乙何时轮到”“此刻乙能否放”“谁实际扣费”“子窗回到谁”。遇到历史断言差异，先对照正式内容、双方已确认的玩法与真实输入定位原因。属于迁移回归就修复；确实改变玩法的取舍交给用户裁决。

完成条件：
- 用现有 Session 用例验证父窗预约甲、乙，甲的子窗预约丙。实录可定位甲开始、丙开始并结清、甲结清、乙复核并施放、原常规 Turn 恢复。另验过期回执、预约兑现失败整次回滚、同窗口重试、AI 预览与拒绝保留精确 RNG、追加常规 Turn、补位后 Round 边界只执行一次。若现有断言遗漏受此次拆分影响的读取时点，再补针对性用例。
- 执行 Godot 导入、battle_session 专项及 Flat GUT silver 套件。按方案用 tests/verify_battle_room.py 在独立的改后目录重跑两场四路；再逐场比较改前与改后的 direct.json、原始行索引、请求路径和终局交付。对差异定位到第一笔输入与具体字段，检查运行日志。
- 交付入口迁移摘要、可从新代码独立推演的一条嵌套行动链、实际执行命令、测试结果和证据路径。说明发现的历史问题、尚未验证之处及任何经确认的偏差。以上条件由本次生产代码和本次实录证明。
```
