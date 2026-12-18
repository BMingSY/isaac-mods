# 普通忏悔的 REPENTOGON 联机适配

七个适配包各自安装和发布。房主和客机选择同一款原 Mod、它的前置和对应的适配包，使用普通《忏悔》J835、REPENTOGON 1.0.12e 及带 Mod 状态同步接口的 Isaac LAN。每个适配包都可从创意工坊单独订阅，也可将 ZIP 解压到游戏的 Mod 目录。大地巡旅和东方幻想曲本体沿用各自的独立适配包。[REPENTOGON 1.0.12e](https://github.com/TeamREPENTOGON/REPENTOGON/releases/tag/1.0.12e) · [Isaac LAN 状态接口](https://github.com/BMingSY/isaac-lan/pull/247) · [各适配包的工坊链接](https://github.com/BMingSY/isaac-mods/blob/main/docs/steam-workshop.md#普通忏悔的-isaac-lan-适配包)

七个适配包都声明支持状态同步与帧同步。状态同步时，客机根据房主发来的数据显示角色和房间状态。帧同步需要联机扩展提供 `IsLockstep()`，主客机都使用本地模拟的数据。Ambush Spawn Indicators 的刷怪队列和 Last Judgement 的部分 Boss 死亡效果按模拟帧推进，分房与追帧期间也会执行。进度条图标沿用本机的显示设置。

## 工坊范围

2026-12-04 按 Steamworks 的历史独立订阅人数降序，从《以撒的结合》所有类型条目中筛选当前工坊包能在 J835 上使用、作者要求安装 REPENTOGON 的 Mod。排名包含菜单和界面。检查依据包括工坊依赖、作者说明和原包入口。[Steam 订阅榜](https://steamcommunity.com/workshop/browse/?appid=250900&browsesort=totaluniquesubscribers) · [Steamworks 排序定义](https://partner.steamgames.com/doc/api/ISteamUGC#EUGCQuery)

| 范围内排名 | 原 Mod | 历史订阅人数 | 独立适配目录 | 联机处理 |
| ---: | --- | ---: | --- | --- |
| 1 | [Lazy MattPack](https://steamcommunity.com/sharedfiles/filedetails/?id=3408993906) | 151,698 | [isaac_lan_lazy_mattpack](https://github.com/BMingSY/isaac-mods/tree/main/mods/isaac_lan_lazy_mattpack) | 按角色显示 Tech 5090 的蓄力、Dead Litter 的主动栏变身动画，以及取得被动彼列之书后的主动栏图标。 |
| 2 | [Repentance Plus!](https://steamcommunity.com/sharedfiles/filedetails/?id=2627014611) | 130,039 | [isaac_lan_repentance_plus_mod](https://github.com/BMingSY/isaac-mods/tree/main/mods/isaac_lan_repentance_plus_mod) | 同步 Greed’s Heart、Vault of Havoc 的储敌数以及三种道具的就绪提示。客机的血量栏显示本角色的特殊红心、魂心和覆盖在心上的图案。 |
| 3 | [Animated Pickup Counter](https://steamcommunity.com/sharedfiles/filedetails/?id=3599664675) | 81,080 | 原 Mod 即可 | 根据游戏提供的硬币、炸弹、钥匙数播放本地 HUD 动画。 |
| 4 | [Unique Progress Bar Icon](https://steamcommunity.com/sharedfiles/filedetails/?id=3228200009) | 71,282 | [isaac_lan_unique_progress_bar_icon](https://github.com/BMingSY/isaac-mods/tree/main/mods/isaac_lan_unique_progress_bar_icon) | 使用各自的图标设置显示楼层转场。关闭“显示合作玩家”后，每端保留自己的角色图标。启用后显示队友。支持联机结束后直接退出游戏。 |
| 5 | [Ambush Spawn Indicators](https://steamcommunity.com/sharedfiles/filedetails/?id=3445014938) | 61,343 | [isaac_lan_ambush_spawn_indicators](https://github.com/BMingSY/isaac-mods/tree/main/mods/isaac_lan_ambush_spawn_indicators) | 分房后，各房间独立推进伏击波次。客机按敌人的实际大小显示所在房间的刷怪预警，奖励按钮每次按下只触发一次。 |
| 6 | [Bael](https://steamcommunity.com/sharedfiles/filedetails/?id=3086775418) | 57,577 | [isaac_lan_bael](https://github.com/BMingSY/isaac-mods/tree/main/mods/isaac_lan_bael) | 同步 Bael 的傲慢值、清算阈值和 Surgical Speed。Purple Mask、Cat Boy、Cat Mushroom 和 Cat Pact 按角色分别同步。 |
| 7 | [Fancy Character Menu](https://steamcommunity.com/sharedfiles/filedetails/?id=3610457789) | 55,108 | 原 Mod 即可 | 选人菜单读取本机角色资源与菜单输入。 |
| 8 | [Achievement Portraits](https://steamcommunity.com/sharedfiles/filedetails/?id=3284461968) | 54,184 | 原 Mod 即可 | 拼图读取本机存档的成就解锁记录。 |
| 9 | [Last Judgement](https://steamcommunity.com/sharedfiles/filedetails/?id=3343815332) | 49,324 | [isaac_lan_last_judgement](https://github.com/BMingSY/isaac-mods/tree/main/mods/isaac_lan_last_judgement) | 同步 Mama Plum 和 AIDS 的阶段与死亡事件。分房后，Pinky 的落地弹幕、Haemotoxia 的出场和死亡、Cyabin Goo 的落地判定由房主推进。客机可读取 Topsy Gut 的锚定状态。 |
| 10 | [东方幻想曲：拾遗](https://steamcommunity.com/sharedfiles/filedetails/?id=3387954355) | 49,117 | [isaac_lan_reverie_mgo](https://github.com/BMingSY/isaac-mods/tree/main/mods/isaac_lan_reverie_mgo) | 同步文曲星的挥击与书本充能、西行妖的樱点、廉贞星的房间计数，以及黄瓜电池、赛钱箱、灵梦和芙兰等角色与道具的本局数据。 |

排名较高的 Epiphany Wave 8 和 Passive Skill Trees 当前包分别在注册 `MC_POST_PLAYER_TRIGGER_ROOM_CLEAR` 和 `MC_PRE_UPDATE` 时中断。Library Expanded 4.1 在房间回调使用 J835 缺少的 `ClearInnateItemGroup`。Revelations Ch. 2 的普通忏悔版把 REPENTOGON 列为推荐依赖。这些条目未计入本表。[Epiphany](https://steamcommunity.com/sharedfiles/filedetails/?id=3012430463) · [Passive Skill Trees](https://steamcommunity.com/sharedfiles/filedetails/?id=3305869734) · [Library Expanded](https://steamcommunity.com/sharedfiles/filedetails/?id=2917917616) · [Revelations](https://steamcommunity.com/sharedfiles/filedetails/?id=2880387531)

## 开发验证

从仓库根目录运行 `lua tests/lan_repentogon.lua /path/to/isaac-lan`，检查真实 SDK 和编解码器的身体映射、镜像清除、单机版本边界和回调恢复。双端场景入口为 `tests/lan_repentogon_engine.lua`，可用 Isaac LAN 的 `tools/run_network_engine.py` 加载。两端使用同一组原包和前置，在同房与分房分别读取原 Mod 数据，并核对进程退出码。实机用例针对表中列出的机制。[Isaac LAN 实机工具](https://github.com/BMingSY/isaac-lan/blob/main/tools/run_network_engine.py)
