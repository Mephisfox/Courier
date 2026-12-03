# BattleRoom Op 的源码对照与验收

[短方案与 Inspector 样例](<BattleRoom Skill、Power 与 Op 短方案.md>) · [实施提示词](<BattleRoom Op 与 Power 配置 Goal Mode Prompt.md>)

## 1．还原版已经能定位的 Resolution 问题

米菈的 `medic_heal.tres` 将两个 Op 挂在 Skill 的 `effects` 上。回气符的 `return_breath.tres` 先建 `BattleEventReaction` 配事件、条件、限次，下面再建 `BattleOperationSpec`。两处的回精最终都走 `Ctx_BindEffect.from_skill/from_response → FlowManager_EffectSeries.execute → FlowManager_EnergyChange.change`。还原版的 Op 是用字符串和 `arguments` 字典描述的通用 Resource。此次将保留的每个动词做成共用子模板，资源和夹具也要实际改存新字段。[Skill](10_Content/Battle/Skills/medic_heal.tres) · [Power](10_Content/Battle/Powers/return_breath.tres) · [OpSpec](10_Content/Battle/Definitions/BattleOperationSpec.gd) · [操作数绑定](30_BattleRoom/20_Combat/Resolution/Context/Binding/Ctx_BindEffect.gd) · [执行入口](30_BattleRoom/20_Combat/Resolution/Flows/20_EffectSeries/FlowManager_EffectSeries.gd)

另一条路径是 `BattlePowerDefinition.values → BattlePowerInstance.make_instance → Ctx_ReadPowerContributions → 领域读点`。定义中的字典被复制到实例，即使 Power 没有一条 Op 也能改变公式。以“受到援护”为例，还原资源只有 `guard_share_percent = 50`，`Hook_Allocation.read` 会直接找到它。删除该旁路后，能交出份额的只有实际挂载的 Share Damage 条目。[旧 Power 定义](10_Content/Battle/Definitions/Power/BattlePowerDefinition.gd) · [实例](30_BattleRoom/20_Combat/BattleData/BattleState/Powers/PowerInstance.gd) · [通用读键](30_BattleRoom/20_Combat/Resolution/Context/Reads/Ctx_ReadPowerContributions.gd) · [旧援护资源](10_Content/Battle/Powers/guard_cover.tres)

同一个动词能否使用也有多个判断点。技能由 `Validate_SkillEffect` 准入，失血事实在 `Flow_DamageFacts.HEALTH_LOST.operations` 里列出允许的动词，真正执行再到 EffectSeries。跨时点则须连读伤害、精力和事实交付三个流程。治理的理由已经成立；这次迁移会留下每一个动词真实经过的判断和交接，供下一轮决定哪些可以合并、哪里应明确掌管顺序。[技能准入](30_BattleRoom/20_Combat/Resolution/Validation/Validate_SkillEffect.gd) · [失血事实允许的动词](30_BattleRoom/20_Combat/Resolution/Flows/30_DealDamage/Flow_DamageFacts.gd) · [伤害编排](30_BattleRoom/20_Combat/Resolution/Flows/30_DealDamage/FlowManager_DealDamage.gd)

## 2．旧字段逐项去向

下表覆盖还原版贡献校验器列出的键和正式资源。Op 名称为 Inspector 示意。凡继续参与结算的能力都由对应 Op 提供。面板项本轮迁完，保持原公式的读值时机、加乘、逐层计算和夹限。[现有开放点声明](30_BattleRoom/20_Combat/Resolution/Validation/Validate_PowerContribution.gd)

| 旧输入与现有读取者 | 配置迁移和验收 |
| --- | --- |
| `attack_bonus` → `Ctx_ReadAttributes.attribute`。攻击域的 `Hook_Attack` 和治疗域的 `Resolve_Healing.attack` 都读实效攻击 | **Modify Attack**，单位为攻击点数。保留条件和层数的影响。用同一个加成各做一次伤害和治疗，再移除重算；任意多次查询都不得写高基础攻击。[实效属性](30_BattleRoom/20_Combat/Resolution/Context/Reads/Ctx_ReadAttributes.gd) · [攻击](30_BattleRoom/20_Combat/Resolution/Domains/Attack/Hook_Attack.gd) · [治疗](30_BattleRoom/20_Combat/Resolution/Domains/Healing/Resolve_Healing.gd) |
| `defense_bonus` → `Hook_DamageTaken.mitigation → Ctx_ReadAttributes.attribute`，由生命公式使用 | **Modify Defense**。对实际承受者读取。删该条后保持同份原始伤害和扣后精力档位，用基础防御重算。[防御读取](30_BattleRoom/20_Combat/Resolution/Domains/HealthLoss/Hook_DamageTaken.gd) · [生命公式](30_BattleRoom/20_Combat/Resolution/Domains/HealthLoss/Resolve_HealthLoss.gd) |
| `healing_received_percent` → `Hook_HealingReceived.multipliers → Resolve_Healing.write` | **Scale Healing Received**。150 表示乘 1.5；缺血足够时治疗 50 实收 75，多层倍率仍按原公式计算后取整并限制在缺额内。[倍率读取](30_BattleRoom/20_Combat/Resolution/Domains/Healing/Hook_HealingReceived.gd) · [现有治疗夹具用例](tests/silver/test_effect_series.gd#L92) |
| `damage_taken_percent` → `Hook_DamageTaken.mitigation → Resolve_HealthLoss.calculate` | **Scale Damage Taken**。易伤和本次 Action 临时承伤倍率仍在此公式逐项计算。例如保留 150% 的易伤，撤下两件专属首次援护减伤。ActionPower 在 Finish 后清理。[易伤](tests/fixtures/combat_rewrite/vulnerability.tres) · [ActionPower 用例](tests/fixtures/combat_rewrite/action_power_two_hits.tres) |
| `guard_share_percent` → `Hook_Allocation.read → Resolve_Allocation` | **Share Damage**。将比例、承受者和采纳耗层移入该条 Op。分配域保留多来源资格、归一和余数裁决。[资格](30_BattleRoom/20_Combat/Resolution/Domains/Allocation/Hook_Allocation.gd) · [取整](30_BattleRoom/20_Combat/Resolution/Domains/Allocation/Resolve_Allocation.gd) |
| `energy_recovery_blocked` → `Hook_EnergyRecovery → Resolve_WriteEnergy` | 随力竭隔离或删除。精力域保留边界夹限；实际变化转充能继续走精力 Flow。房间准备须解除强制装载，过零不再自动施加。[设置](project.godot#L24) · [房间装载](30_BattleRoom/10_Preparation/PrepareRoom.gd#L44) · [过零选取定义](30_BattleRoom/20_Combat/Resolution/Flows/31_EnergyChange/Flow_EnergyConsequences.gd) · [施加调用](30_BattleRoom/20_Combat/Resolution/Flows/31_EnergyChange/FlowManager_EnergyChange.gd) |
| `survive_lethal_priority` → `Hook_DamageTaken.survival → Resolve_HealthLoss.write` | 独立的濒死保命夹具。建议迁为致死裁决 Op，沿用现有候选选择和保留 1 HP 的写法。数值只供这一项裁决选候选，不能用来排列其他 Op。它与暂退的伊莱阵亡套装是两项能力。[保命夹具](tests/fixtures/combat_rewrite/last_stand.tres) · [两个来源的用例](tests/silver/test_damage_rewrite.gd) |
| `skill_2_energy_surcharge` → `SkillActionValidator._payment` | 建议保留已有独立费用用例，改为技能 2 精力加价 Op。预览与支付复核读同一参数，预览不占用。记录实际支付与耗用位置。[费用读取](30_BattleRoom/20_Combat/ActionValidation/SkillActionValidator.gd) · [费用测试](tests/silver/test_skill_configuration.gd) |
| 来件 `tags` 和免疫方 `power_immunity_tags` → `Hook_PowerImmunity.matching → Resolve_InstallPower` | 六份正式 Power 没有有效来件标签。已有中毒／易伤匹配用例中，来件只需专用的身份分类；持有方用“挂载前，阻止匹配分类的 Power”Op 提供免疫。删除免疫 Op 后，同类来件可正常挂载。[匹配读点](30_BattleRoom/20_Combat/Resolution/Domains/PowerLifecycle/Hook_PowerImmunity.gd) · [免疫夹具](tests/fixtures/combat_rewrite/poison_immunity.tres) |

回气符旧资源已有持有者实扣生命、敌我判断、每 Action 一次和回精 +4；实例初挂固定为 1 层，旧响应占机会后直接执行。迁移补上初始 3 层和上限 3、立即扣层、末层移除后兑现已获准的请求。机会归这条 Op，须能跨同一 Action 的后续段识别；重排条目不能重开机会。[触发准入](30_BattleRoom/20_Combat/Resolution/Flows/50_PowerResponses/Flow_ResponseAdmission.gd) · [响应执行](30_BattleRoom/20_Combat/Resolution/Flows/50_PowerResponses/FlowManager_PowerResponses.gd)

还原版强制将 `BattleCatalog.exhaustion` 装入房间，精力过零时自动挂载。两件首次援护减伤 `shield`、`guard_plate` 在阿尔班、罗恩的角色资源中出现。伊莱的 `last_standing` 监听阵亡与入场，靠计数和同一响应内的两个 Op 运转。按最新访谈，这四项以退出正式房间为准；为套装独占的计数沿引用清退。移除专属断言时保留基础精力、补位、入场事实和独立大招计数的验证。播放中的 `presentation` 只供 HUD／动画读取，有无动画均由同一分配结果决定承伤和耗层。[阵亡套装](10_Content/Battle/Powers/last_standing.tres) · [展示读取](30_BattleRoom/View/Playback/BattlePlayback.gd#L94)

## 3．从实际开放点推演

| 本轮涉及的时点 | 进入时已经确定 | 接下来由谁处理 |
| --- | --- | --- |
| CastSkill 的技能执行时 | Action、施放者、原选目标、支付结果 | 绑定每条 Skill Op；解析器安排施放内的动作，各笔及同步响应结清后才继续。单独入队的派生请求由原边界接手。 |
| 攻击、生命、治疗的公式读点 | 攻击源或实际承受者已确定；生命域还拿到了本笔全部份额扣精后的回执 | 匹配活动的面板 Op，在原公式中加值、乘比例、取整。公式读取本身不把加成写回单位基础值。 |
| 接触命中进入分配 | 命中响应已返回；本笔目标、原始生命和精力两笔数额已知 | 每个 Share Damage 提供本实例、施加者和比例。分配域收齐，再判有效来源、出份额。父 Flow 对每份采纳实例扣一层，才转入各份扣精。 |
| 实际失血后 | 所有份额先扣精、再写生命。失血事实已经冻结，持有者实际损失大于 0 | 回气符复核身份、条件和本次 Action，先占机会并扣层，再执行新的一笔 +4。子效果及其同步响应返回后继续交付原伤害的下一事实。 |

**回气符逐击。** 沿还原版 `breaker_hit` 用例取初态 320 HP、24/100 精力、0 充能和 3 层回气符，假定此次已隔离力竭且无其他修正。敌方本击先实扣 24 精力，增加 24 充能；生命公式读扣后精力 0，失血 86。交付这份失血，回气符占用本 Action 的机会，3 → 2 层，发出 +4 并实收 4，另增 4 充能。预期末值为 **234 HP、4 精力、28 充能**。同一 Action 再失血，机会已用。另用只伤生命、精力已满、只剩一层的局面验收：扣层到零移除，仍有请求 +4、实收 0 的操作回执。零实收无须发布 `energy_changed`；零失血则连回气机会也不占。以上数值是迁移预期，本轮未实跑。[伤害交付](30_BattleRoom/20_Combat/Resolution/Flows/30_DealDamage/Flow_DamageFacts.gd) · [还原版过零断言](tests/silver/test_domain_order.gd#L122)

**受到援护逐份。** 50% 与 75% 两个有效来源合计 125%，归一后是 40% 和 60%。原始生命 7 分为 3、4，精力 4 分为 2、2，原目标余份为 0。两路分别取整并按余数补齐。每份采纳实例都耗一层，包括两路取整都为 0 的有效来源；自援护、离场或无效来源保层。非接触跳伤跳过援护，分出的份额不再分摊。删除全部 Share Damage 后仍由分配域产生原目标直接份额。[分配实现](30_BattleRoom/20_Combat/Resolution/Domains/Allocation/Resolve_Allocation.gd) · [分摊断言](tests/silver/test_battle_core.gd#L319)

**顺序的两种验证。** 还原版 `Flow_SkillEffects.indices` 在同阶段取数组下标；Power 响应按优先级、收集次序以及内层数组执行。旧测试在 90/100 精力时交换 +18、−20，末值竟从 80 变 88。它定位了静态数组参与裁决的地方。迁移用米菈“回精＋治疗”、防御“回精＋挂载”和一份多 Op 的面板 Power 换位验证，核对实际写入、耗层和有玩法意义的事实顺序。对有依赖的保留组合（如当次 Action 临时倍率须赶上本击）沿现有读点作局部接线；没有确定玩法的收支先后列入后续讨论，不从原断言选一个数字当规范。资源下标、ID 排序、通用 priority 都不能决定玩法。[施放下标](30_BattleRoom/20_Combat/Resolution/Flows/10_CastSkill/Flow_SkillEffects.gd) · [响应候选](30_BattleRoom/20_Combat/Resolution/Flows/50_PowerResponses/Flow_ResponseParticipants.gd) · [旧顺序用例](tests/silver/test_domain_order.gd#L63)

反方向保持配置不动，临时把 `FlowManager_DealDamage._settle_admitted` 的生命计算提到扣精前。原用例从 60 实扣 24，公式应读 36、失血 57；提前读取会用错档位。保留该变异的失败输出，恢复后复跑通过。这个先后有一个对应的执行位置和可区分的结果。[先扣完全部份额的两个循环](30_BattleRoom/20_Combat/Resolution/Flows/30_DealDamage/FlowManager_DealDamage.gd#L29) · [扣后档位断言](tests/silver/test_domain_order.gd#L111)

## 4．新 Op 的接线、实施次序和交付

以还原版尚无的 **Share Damage** 为本轮真实接入样例。预计增加一个 `BattleOperationSpec` 子脚本和 Godot UID，修改 `guard_cover.tres` 的具名参数与分配点校验，将 `Hook_Allocation.read` 的输入从实例旧键切为该 Op；复用 `Resolve_Allocation` 和 `FlowManager_DealDamage` 的分配及采纳耗层。防御 Skill 通过现有 `apply_power` 挂援护，只有接触伤害进入分配才执行这条 Share Damage。直接在 Skill 和 Power 两端共用一个动词，则由 Change Energy 的两份 +4 配置证明。装载、校验和战报哪些文件确实需要认识动词，交实际 diff 并说明原因。

已有时点可复用现成的输入、裁决和返回位置。若将来开放全新时点，还须找出能产出该数据的 Flow 或领域，明确前后允许哪些读写、子效果返回哪里，并加能区分先后的测试。此轮只报告实际接线开销和重复名单；新增时点的组织方式在下一轮讨论。

1. **记录基线。** 获批后在改源码和资源前保存工作区状态、Godot 导入、Flat GUT 全量和现有房间四路的命令、结果及实录目录。既有失败与本轮新增失败分别注明。
2. **先做一份可审的资源 diff。** `guard_cover.tres` 从旧键 50 迁到 Share Damage 的目标、比例与采纳耗层。若计划用脚本批量改写，先把这一个真实文件的前后差异展示给用户。以后每个脚本、资源、夹具及新增子模板都要能在工作区逐文件核对。
3. **走正常装入与执行路径。** 改共用 OpSpec、Skill 和 Power 定义与实例默认值。同步调整 Catalog 的引用发现、装载合法性、战报与 Inspector/提示文本。撤掉 EventReaction、旧字典副本、专用读键和孤立转发；逐项记录最后的调用者。仍承担读取、运算、写入、生命周期或交付的代码有对应调用与断言就保留。[装载](30_BattleRoom/10_Preparation/Catalog/BattleCatalog.gd) · [校验](30_BattleRoom/10_Preparation/Catalog/BattleCatalogValidation.gd) · [报告](30_BattleRoom/BattleRecord/BattleCatalogReport.gd)
4. **用可区别的结果验收。** 检查 Inspector 保存重载、逐条删 Op、调换配置和临时换序失败。为 Share Damage 给出新增文件、修改文件和每个实际接点。对所有保留面板列出“来源 Op → 读它的函数 → 原公式 → 实际数值 / 移除后数值”。同时覆盖 ActionPower 清理、重施、来源、中毒共享期限和独立大招。
5. **复跑并交实际位置。** Godot 导入、Flat GUT `--all`、正常／跳过／关闭观察窗／直接 Session 四路。既有脚本跑五个场景，逐步核对状态、事实、输入窗口、选项、RNG 和终局交付。实录须能找到实际发生的回气末层实收 0、援护多来源及零份额、面板影响公式；必要时补最小房间场景。观察窗旧断言固定第 16、33 条的位置，按真实 Action 和事实身份定位并保留先后断言。交基线与复跑命令、逐文件 diff（含新增和删除）、变异失败输出、四路 JSON 与对应记录位置。最后把这轮暴露的重复分派和隐式时序带回讨论。[四路入口](tests/verify_battle_room.py#L159) · [观察窗旧断言](tests/battle_room_smoke.gd#L370)
