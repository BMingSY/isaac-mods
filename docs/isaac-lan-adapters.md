# 普通忏悔的 Isaac LAN 适配包

房主和所有客机使用同一套原 Mod、依赖和适配包。在普通《忏悔》J835 中，从创意工坊订阅对应的适配包，再从 Mods 菜单启用。手动安装时，把 ZIP 解压到游戏的 `mods` 目录。大地巡旅需要 REPENTOGON，东方幻想曲需要 CuerLib。两个适配包都需要支持 `RegisterState` 的 Isaac LAN。[接口说明](https://github.com/BMingSY/isaac-lan/blob/main/docs/mod-api-reference.md) · [各适配包的工坊链接](https://github.com/BMingSY/isaac-mods/blob/main/docs/steam-workshop.md#普通忏悔的-isaac-lan-适配包)

| 适配包 | 共享数据 | 每具角色身体的数据 |
| --- | --- | --- |
| [明日方舟：大地巡旅](https://github.com/BMingSY/isaac-mods/tree/main/mods/isaac_lan_terra) | 额外资源管理器的八种资源，包括奥术、奇迹和鲜血瘟疫的四个计数 | 本局累积的移速、射速、伤害、射程、弹速、幸运、心容器上限和智力。莫斯提马 HUD 显示各身体分别还需等待一至四层的道具数量 |
| [幻想曲：东方的结合](https://github.com/BMingSY/isaac-mods/tree/main/mods/isaac_lan_reverie) | 正邪的血月、传送和豆子状态，蓬莱的长子权，以及小石块、啼日之翼、迷幻烟斗、女仆装、毗沙门天的宝塔和彩虹卡牌的本局状态 | 里觉的成瘾值、璎花的投掷计数、蓬莱的复活与死因，以及迷幻烟斗、探宝棒、彩虹卡牌、野性狂暴和狼眼的角色状态 |

房主通过原 Mod 的数据接口采集，客机按 LAN 身体 ID 读取镜像。莫斯提马的道具交付仍由房主的原始队列处理。幻想曲的适配只包装该 Mod 的 CuerLib 组件。成就、解锁、配置和其他 Mod 的命名空间沿用各自的本地存储。新增玩法里单独存在实体、临时特效或自定义房间中的状态，需要按其实际访问方式另行接入。

## 验证

离线回归直接加载工坊原版脚本和 Isaac LAN 的注册器、编解码器。四个参数依次为含状态接口的 Isaac LAN 源码目录、大地巡旅目录、东方幻想曲目录和 CuerLib 目录。

```sh
lua tests/lan_large_mods.lua "$LAN" "$TERRA" "$REVERIE" "$CUERLIB"
```

双端实机夹具为 `tests/lan_large_mods_engine.lua`。两台隔离的 J835 实例都加载 REPENTOGON、两个原 Mod、CuerLib 和两个适配包后，通过 Isaac LAN 的 `tools/run_network_engine.py` 运行。主客机各自需输出 `LAN_NETWORK LARGE MODS PASS Reverie Terra`。
