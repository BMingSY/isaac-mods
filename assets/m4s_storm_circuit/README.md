# Storm Circuit 美术与音频源文件

`forms.png` 是用内置 ImageGen 生成的双形态透明立绘。制作提示如下。

> Use case: illustration-story. One production game asset, a two-slot transparent sprite atlas used for portraits of the two forms of one original lightning raid boss in a grotesque hand-inked indie dungeon roguelike. A wide 2:1 image, two full-body figures, precisely centered in their respective equal left and right halves; strong clear gap and empty margins on all edges, separate silhouettes entirely inside each half, no touching. On the left a fierce small pale humanoid conductor with a jagged charcoal bob, a bulky lavender-violet mechanical storm cannon and articulated swept wings edged in turquoise electricity. On the right the same figure transformed into a heavier twin-tailed electric chimera with two long vivid magenta/cyan insulated cable tails arched up in a fork and visible expressive face. Both face viewer front, three-quarter overhead camera. Black ink outlines, limited low-saturation palette with controlled luminous accents, readable big shapes, chunky retro pixel clusters. Isolated transparent background. No text, ground, shadows in background, panels, grids, logos or typography. Entirely original character and composition.

`build_room.py` 生成原生房间和机制坐标使用的平台尺寸。调整地板时，依次运行该脚本和 `build_art.py`，同步更新深坑边界与两阶段地板贴图。

`build_art.py` 使用 FF14 客户端 `x6r4` 场地的 `flr05_d`、`flr07_d` 纹理铺设地板。北平台四列四排，南平台四列三排，崩落与分裂区域沿以撒的深坑网格裁切。`stage/` 中的放电、火焰、裂纹和发光纹理取自同一副本引用的特效（© SQUARE ENIX）。尸体、分身武器、炮台、塔和极性图标由脚本绘制。`build_rig.py` 从原创像素部件生成九层 ANM2 动画，将双翼、炮、头身和双尾的关节运动写入各自轨道，并生成与动画同步的帧数表。`score.py` 生成五秒备战使用的静音轨，以及倒计时、命中、判定和复活音效。试听用的原创编曲输出到 `demo_music/`。

两首《FINAL FANTASY XIV》原声的前奏与循环段已随 Mod 提供，直接运行仓库的打包脚本即可。重新制作音乐文件时，先安装 FFmpeg，再用导入脚本按录音内的 `LoopStart` 和 `LoopEnd` 采样点切段。两首原声均 © SQUARE ENIX。

```sh
python3 assets/m4s_storm_circuit/import_music.py "M4S - Give it All.ogg" "M4S - A Risky Bet.ogg"
python3 scripts/package_mods.py m4s_storm_circuit
```

技能与状态图标 © SQUARE ENIX。三张主动图取自[官方职业指南](https://na.finalfantasyxiv.com/jobguide/dragoon/)，依次为 Lance Charge、Battle Litany、Sprint。技能状态图使用游戏数据中的 210304、212578、210101、215010、215011 和 215273，战斗状态图使用狡雷对应的蓄雷装置、正负电子、远近与圆环雷、芥末爆弹、火耐和易伤图标，经 [XIVAPI](https://v2.xivapi.com/docs) 读取。原图位于 `icons/`，`build_art.py` 从原图生成道具与状态图集，并绘制强化泪弹及追踪环。
