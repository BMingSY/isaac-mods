# 普通忏悔的 Isaac LAN 适配包

房主和所有客机使用同一套原 Mod、依赖和适配包。在普通《忏悔》J835 中，从创意工坊订阅对应的适配包，再从 Mods 菜单启用。手动安装时，把 ZIP 解压到游戏的 `mods` 目录。大地巡旅需要 REPENTOGON，东方幻想曲需要 CuerLib。两个适配包都需要支持 `RegisterState` 的 Isaac LAN。[接口说明](https://github.com/BMingSY/isaac-lan/blob/main/docs/mod-api-reference.md) · [各适配包的工坊链接](https://github.com/BMingSY/isaac-mods/blob/main/docs/steam-workshop.md#普通忏悔的-isaac-lan-适配包)

两个适配包都支持状态同步和帧同步。帧同步要求联机扩展提供 `IsLockstep()`。两端按相同输入各自计算资源、蓄力、乞丐替换和虚空剑发放。请保持会影响玩法的原 Mod 设置和解锁条件一致。适配包不会同步本地成就或解锁记录。

下表列出状态同步下房主发送的数据及相关处理。

| 适配包 | 共享数据 | 每具角色身体的数据 |
| --- | --- | --- |
| [明日方舟：大地巡旅](https://github.com/BMingSY/isaac-mods/tree/main/mods/isaac_lan_terra) | 额外资源管理器的八种资源，包括奥术、奇迹和鲜血瘟疫的四个计数 | 本局累积的移速、射速、伤害、射程、弹速、幸运、心容器上限和智力。莫斯提马的延迟道具计数、可露希尔的契约栏与分房选槽，以及血雾、相位、部分近战武器和蕾缪安枪械的蓄力显示。分房时可以蓄满「阿戈尔的波涛」并投掷长矛。普通乞丐和钥匙乞丐是否替换为模组角色由房主决定 |
| [幻想曲：东方的结合](https://github.com/BMingSY/isaac-mods/tree/main/mods/isaac_lan_reverie) | CuerLib 玩法组件的共享本局数据，包括空白书的选项、正邪的血月和传送状态、蓬莱的长子权及彩虹卡牌的效果 | 角色、道具、饰品、卡牌、药丸与挑战组件写入身体存档的数值、标志与嵌套记录，包括里觉的成瘾值、蓬莱的死因及野性狂暴的成长。同步残暴马蹄铁的蓄力条、招客硬币动画、绯想之剑指向及所持主动道具的显示 |

状态同步时，房主通过原 Mod 的数据接口采集，客机按 LAN 身体 ID 读取镜像。莫斯提马的道具交付仍由房主的原始队列处理。幻想曲的虚空剑由房主判定是否发给全队，客机通过背包同步获得道具。里以撒的底座轮换时，客机移除旧底座的副本不会触发发放。成就、解锁、配置和其他 Mod 的命名空间沿用各自的本地存储。含原生对象或超出同步预算的组件记录继续通过原 Mod 的本地接口读取。

在《忏悔》和《忏悔+》中，幻想曲本体适配包支持戎璎花按自己的射击键蓄石、松键投掷，并让客机看到每只精神眼的蓄力条。房主和客机都要启用「幻想曲·东方的结合」适配包。「东方幻想曲：拾遗」适配包用于同名扩展。

## 验证

离线回归直接加载工坊原版脚本和 Isaac LAN 的注册器、编解码器。四个参数依次为含状态接口的 Isaac LAN 源码目录、大地巡旅目录、东方幻想曲目录和 CuerLib 目录。

```sh
lua tests/lan_large_mods.lua "$LAN" "$TERRA" "$REVERIE" "$CUERLIB"
```

双端实机夹具为 `tests/lan_large_mods_engine.lua`。两台隔离的 J835 实例都加载 REPENTOGON、两个原 Mod、CuerLib 和两个适配包后，通过 Isaac LAN 的 `tools/run_network_engine.py` 运行。主客机各自需输出 `LAN_NETWORK LARGE MODS PASS Reverie Terra`。

[契约与血雾用例](https://github.com/BMingSY/isaac-mods/blob/main/tests/lan_terra_hud_engine.lua)通过客机的手柄输入验证分房选槽和蓄力。[武器用例](https://github.com/BMingSY/isaac-mods/blob/main/tests/lan_terra_weapons_engine.lua)核对分房后蕾缪安枪械的蓄力和投掷长矛。

幻想曲的双端战斗用例用两个手柄分别控制觉和戎璎花，检查同房和分房时的投掷方向、松键时机和精神眼蓄力条。[双端战斗用例](https://github.com/BMingSY/isaac-mods/blob/main/tests/lan_reverie_combat_engine.lua)
