# BattleRoom Resolution 重写 · Goal Mode Prompt

在准备开始实施时，把下面整段发入目标模式。完整范围、访谈决定、目录和验收矩阵见[完整重写计划](<./BattleRoom Resolution 完整重写计划.md>)。

```text
/goal 在 D:\Courier 按根目录《BattleRoom Resolution 完整重写计划.md》实施并验收 BattleRoom/Resolution 重写，交付实际工作区 diff、基线与最终结果、变异验证和真实房间四路实录。以当前工作区为起点。批准生成计划的上一轮只做了设计；本条是开始实施的指令。

先读完整计划、根目录《BattleRoom Resolution 四层与 Op 分类.md》、3G1I.md、Operation 讨论记录.md、战斗玩法讨论记录.md、30_BattleRoom/README.md 和 20_Combat/Resolution 下的 README（位于 30_BattleRoom 内）。旧方案只作历史。已确认项目还原，备份与 Git 还原由用户处理。不要碰 Courier.7z，不覆盖既有工作区修改。

取舍原则：架构优先。少量架构收益也值得暂退大量玩法。已确认玩法注明来源和以后如何接回；旧实现恰好产生的行为、旧断言和旧录制只作观察。允许撤下拖累架构的正式装配、测试和专用逻辑，交代换回了什么结构，保有真实生产入口及能证明架构性质的最小案例。不同版本允许有解释清楚的差异，同一版的四路求解须一致。

实施顺序：
1. 动生产源码和资源前记录 Git revision、工作树与未跟踪文件的初始内容。建立可重复基线：Godot 导入、当前 Flat GUT --all、正常播放/跳过/卸载观察窗/直接 Session 四路。历史 verify_battle_room.py 和 battle_room_smoke.gd 在当前工作区已删除，用独立存档、真实生产入口和精简采集器取证，保存命令、环境、原始输出与绝对路径。先静态核销强制旧实现的断言，保留有区分力的内核用例。开发中只做受影响的定向检查，集中做最终验收。
2. 从真实入口搭四层：①已获准施放或边界，②执行控制运行/恢复父子任务与游标，③具体结算显式持有先决条件、开放点、耗用、返回位置和固定顺序，④领域计算或写入并返回具名结果。按路线推文件。每次切换生产路径就清退被替代的旧链，不能把原调用图套一层新名字。19 个既有双大写前缀载体逐项对照，保留其交接语义和签名。RS_Result、RS_TurnRequest 表明对外交付，EX_Frame 只管继续位置。普通/派生施放共用入口；追加 Turn 交回 Progression，Session 在成功后一次提交。
3. Skill 与 Power 使用同一 OpSpec 和实现。13 个正式 Op 为 deal_damage、restore_health、change_energy、apply_power、change_charge、request_action、request_turn、modify_attack、modify_defense、modify_damage_taken、modify_healing_received、share_damage、nullify_op。OpEffect_/OpStat_/OpOffer_ 放所属流程或领域旁。两个原 scale_* 改 modify_*，Power Type 用于身份匹配，Presentation 用于展示。一条 Op 独立限次和耗用。每个合法时点的接入定义同时供 Inspector、准入、运行时使用；删除多份名单、静默兜底、旧 EffectSeries 动词分派和 Catalog 自行解释冲突的路径。
4. 施放 Op 触发统一 on_cast，apply_power 可显式选主体前/后，由施放 Flow 的两个固定位置执行，归属只管实例寿命。同一 Power 内的数组下标可作身份，不能裁决顺序；不同 Power 同时响应按简单先后。未裁定的同一步混合收支、依赖逐次取整的倍率、竞争先后的两个派生请求，装载指出歧义。已确定的固定乘区规则与实际入队 FIFO 正常使用。
5. 将 nullify_op 对 change_energy 的否决放在精力写入前。所有正负精力变化、技能费用、受击扣精、边界恢复等都受否决。精力费 20、实际付 0，不能施放；精力费 0 的技能仍复核其余条件。实际变化 0 则由此产生的充能为 0。证明支付检查与写入一致，失败不留已扣的其他资源、已占机会或主体效果。change_charge 直接作用充能域，与精力及独立大招次数区分。
6. 按计划核对援护收齐后统一分配、各路守恒、采纳即耗层；所有份额扣精完才算第一份生命。回气符实际失血后占本 Action 机会、扣层、执行已绑定的 +4。冻结事实值、开放时的参与名单和轮到时的实时条件各有固定读点。同步效果结清后先回当前响应，再取下一位。把独立计数器从 InputRecord 的信号写入移到实际失血/常规 Turn 关闭事实的显式交付；保留首次归零来源、机会点受理及主施放和派生成功后的重置。维持持续时间、层数、按来源重施和 ActionPower 收尾的通用机制。六个延期 Op 及暂退套装按计划处理。
7. 在已有骨架上实际增加 change_charge，单列其模板、唯一实现、合法接入与两种资源的真实 diff。用 Skill 和 Power 直接发起同一参数，检查实际值及夹限。若批量迁移资源，先展示一份实际要改的代表性文件 before/after，再批量操作。保留工作区内可逐项审阅的源码、资源、UID 和删除。
8. 收口验收按计划核对删一条 Op 仅失去对应能力、交换关键先后得到真实失败并恢复变绿、正常装载与执行全新 Op 的实际接线。最终各做一次 Godot 导入和 Flat GUT --all，用同一输入和独立存档跑四路，逐步比较状态、事实、选项、RNG、窗口和终局。交基于开工工作树（含未跟踪文件）的实际 patch、旧入口核销表、暂退玩法与回填点、测试日志、关键因果位置和四路实录绝对路径。

遇到真正改变玩法或架构的冲突可以集中采访；已明确的决定直接执行。不要为了让旧断言变绿而恢复旁路。交付时区分已验证、按设计变更、尚未验证及原因。实际完成生产切换、清退和验收后再标记目标完成。
```

