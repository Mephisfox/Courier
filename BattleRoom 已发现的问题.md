# BattleRoom 已发现的问题

基于还原版源码。

- **同一个 Op 有两种配置入口。** 技能直接挂 `change_energy`，回气符要先建 `BattleEventReaction` 再挂它。动词和参数靠字符串、字典填写。[技能](10_Content/Battle/Skills/medic_heal.tres) · [回气符](10_Content/Battle/Powers/return_breath.tres)
- **Power 的能力可以绕过 Op。** 受到援护没有 Op 也会分摊伤害。攻防加值、受疗倍率同样由公式直接读 `values` 生效。[分摊](30_BattleRoom/20_Combat/Resolution/Domains/Allocation/Hook_Allocation.gd#L20) · [攻防](30_BattleRoom/20_Combat/Resolution/Context/Reads/Ctx_ReadAttributes.gd#L20) · [受疗](30_BattleRoom/20_Combat/Resolution/Domains/Healing/Hook_HealingReceived.gd)
- **新增动词要核对多份名单。** 技能准入、失血响应允许的动词、实际执行分派分别列名。[技能准入](30_BattleRoom/20_Combat/Resolution/Validation/Validate_SkillEffect.gd#L9) · [失血响应](30_BattleRoom/20_Combat/Resolution/Flows/30_DealDamage/Flow_DamageFacts.gd#L16) · [执行分派](30_BattleRoom/20_Combat/Resolution/Flows/20_EffectSeries/FlowManager_EffectSeries.gd)
- **配置顺序参与裁决。** 同一技能只交换 `+18` 和 `−20` 的位置，最终精力就从 80 变成 88。现有测试明确要求这两个结果。[顺序断言](tests/silver/test_domain_order.gd#L63)
- **时点有名字，先后仍要追调用链。** 从 `health_lost` 的声明看不出回气符何时能回精。要读伤害 Flow 才知道所有份额已扣精、写完生命，随后才交付失血响应。[事实声明](30_BattleRoom/20_Combat/Resolution/Flows/30_DealDamage/Flow_DamageFacts.gd#L16) · [交付顺序](30_BattleRoom/20_Combat/Resolution/Flows/30_DealDamage/FlowManager_DealDamage.gd#L36)
- **内核点名具体 Power。** 房间准备强制装入力竭，精力归零路径直接取 `catalog.exhaustion` 挂载。只改角色装配无法撤下这个玩法。[装入](30_BattleRoom/10_Preparation/PrepareRoom.gd#L44) · [过零](30_BattleRoom/20_Combat/Resolution/Flows/31_EnergyChange/Flow_EnergyConsequences.gd)
