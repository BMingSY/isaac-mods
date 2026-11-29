"""Draw detachable pixel-art parts and bake their joint hierarchy into native ANM2 tracks."""

from math import sin, cos, radians, tau
import xml.etree.ElementTree as ET
from PIL import Image, ImageDraw

INK = "#17121f"
SHADOW = "#352f47"
PLATE = "#595068"
EDGE = "#b7a6cb"
LIGHT = "#eee2f4"
TEAL = "#6df7e2"
PINK = "#ed64b3"
GRID = 72


def parts():
    images = {}

    def part(name, size):
        im = Image.new("RGBA", size)
        images[name] = im
        return ImageDraw.Draw(im)

    def panel(d, pts, color, stroke=INK):
        d.polygon(pts, fill=color)
        d.line(pts + [pts[0]], fill=stroke, width=2)

    d = part("wing", (62, 57))
    panel(
        d,
        [
            (59, 48),
            (48, 23),
            (33, 9),
            (24, 12),
            (3, 1),
            (9, 20),
            (2, 37),
            (18, 31),
            (21, 46),
            (32, 39),
            (44, 54),
            (48, 44),
        ],
        SHADOW,
    )
    for pts in [
        [(53, 39), (35, 16), (28, 17), (38, 37)],
        [(33, 19), (10, 10), (15, 23), (6, 32), (22, 26)],
        [(28, 23), (24, 37), (34, 31), (42, 45)],
    ]:
        panel(d, pts, "#705983")
    d.line([(56, 46), (44, 25), (32, 15), (8, 6)], EDGE, 3)
    d.line([(52, 42), (41, 27), (29, 20), (17, 25)], TEAL, 2)
    d.line([(23, 13), (13, 13), (8, 7)], "#d6fff1", 1)
    d.ellipse((50, 39, 60, 49), PLATE, outline=INK, width=2)
    d = part("cannon", (58, 26))
    panel(
        d,
        [
            (1, 10),
            (9, 6),
            (15, 3),
            (30, 5),
            (35, 3),
            (51, 5),
            (56, 9),
            (56, 19),
            (50, 22),
            (30, 20),
            (25, 22),
            (15, 19),
            (9, 23),
            (5, 21),
            (6, 16),
            (1, 15),
        ],
        PLATE,
    )
    panel(d, [(9, 9), (17, 5), (37, 7), (35, 12), (17, 13)], EDGE)
    d.rectangle((18, 13, 42, 17), SHADOW)
    d.line((23, 14, 45, 15), TEAL, 2)
    for x in (14, 29, 44):
        d.line([(x, 7), (x - 2, 12), (x, 19)], INK, 2)
        d.line((x + 1, 7, x + 3, 8), LIGHT, 2)
    d.ellipse((47, 5, 57, 21), SHADOW, outline=INK, width=2)
    d.ellipse((50, 8, 55, 18), TEAL)
    d.ellipse((52, 10, 55, 16), "#e9fff6")
    d = part("cable", (42, 16))
    d.line([(4, 10), (13, 6), (23, 5), (37, 10)], INK, 12)
    d.line([(4, 9), (13, 5), (23, 4), (37, 9)], PLATE, 8)
    d.line([(7, 9), (14, 5), (23, 5), (35, 9)], PINK, 3)
    for x, y in ((4, 9), (14, 5), (25, 6), (37, 9)):
        d.ellipse((x - 4, y - 5, x + 3, y + 4), SHADOW, outline=INK)
        d.line((x - 2, y - 3, x + 1, y - 4), EDGE, 2)
    d = part("tip", (41, 25))
    panel(
        d,
        [
            (1, 16),
            (8, 9),
            (19, 7),
            (28, 4),
            (39, 1),
            (33, 13),
            (20, 17),
            (11, 23),
            (5, 22),
        ],
        PLATE,
    )
    panel(d, [(9, 15), (19, 11), (33, 6), (22, 15), (11, 19)], TEAL)
    d.line([(7, 10), (18, 9), (31, 5)], LIGHT, 2)
    d = part("sword", (53, 25))
    panel(
        d,
        [
            (0, 15),
            (9, 11),
            (8, 6),
            (15, 10),
            (50, 1),
            (43, 13),
            (18, 18),
            (15, 23),
            (12, 19),
            (3, 21),
        ],
        "#b84552",
    )
    d.line([(13, 14), (28, 10), (46, 5)], "#ffcd73", 4)
    d.line([(17, 13), (32, 9), (46, 5)], "#fff3ae", 1)
    for phase in (1, 2):
        d = part(f"body{phase}", (51, 53))
        for x in (8, 30):
            panel(
                d,
                [
                    (x + 3, 26),
                    (x + 13, 26),
                    (x + 10, 39),
                    (x + 12, 47),
                    (x + 4, 50),
                    (x - 3, 47),
                    (x + 1, 37),
                ],
                PLATE,
            )
            d.line([(x + 3, 36), (x + 8, 37), (x + 6, 43)], EDGE, 2)
            d.rectangle((x + 1, 46, x + 8, 48), SHADOW)
        panel(
            d,
            [
                (10, 9),
                (18, 4),
                (32, 3),
                (41, 11),
                (37, 23),
                (34, 32),
                (40, 39),
                (29, 36),
                (24, 41),
                (18, 35),
                (10, 39),
                (13, 27),
                (8, 20),
            ],
            PLATE,
        )
        panel(d, [(13, 11), (25, 9), (36, 10), (32, 18), (25, 23), (17, 18)], EDGE)
        d.polygon(
            [(19, 12), (24, 14), (27, 12), (31, 12), (26, 19), (23, 18)],
            fill=TEAL if phase == 1 else PINK,
        )
        for x in (6, 36):
            d.ellipse((x - 3, 10, x + 9, 23), PLATE, outline=INK, width=2)
            d.line((x, 12, x + 5, 12), EDGE, 2)
            d.ellipse((x - 3, 20, x + 5, 30), SHADOW, outline=INK)
        if phase == 2:
            for x in (0, 35):
                panel(
                    d,
                    [(x + 2, 14), (x, 2), (x + 8, 8), (x + 14, 5), (x + 11, 18)],
                    "#55465b",
                )
                d.line((x + 2, 6, x + 6, 13), PINK, 2)
    for phase in (1, 2):
        d = part(f"head{phase}", (45, 42))
        panel(
            d,
            [
                (4, 30),
                (2, 17),
                (8, 7),
                (15, 4),
                (25, 3),
                (35, 8),
                (41, 19),
                (39, 34),
                (32, 28),
                (28, 37),
                (15, 37),
                (11, 31),
                (6, 38),
            ],
            SHADOW,
        )
        d.ellipse((9, 9, 36, 34), "#c99bad", outline=INK, width=2)
        d.polygon(
            [
                (7, 15),
                (12, 7),
                (19, 5),
                (29, 6),
                (37, 12),
                (38, 22),
                (30, 15),
                (28, 21),
                (23, 15),
                (15, 22),
                (18, 14),
                (9, 22),
            ],
            "#45394f",
        )
        d.line([(8, 15), (14, 9), (21, 7)], "#937b9f", 2)
        d.line([(25, 8), (31, 9), (36, 14)], "#82668d", 2)
        for x in (13, 26):
            d.ellipse((x, 21, x + 6, 27), INK)
            d.rectangle((x + 2, 22, x + 4, 24), TEAL if phase == 1 else PINK)
        d.line((20, 30, 25, 30), "#754958", 2)
        for x, sign in ((8, -1), (35, 1)):
            panel(
                d,
                [
                    (x - sign * 2, 13),
                    (x + sign * 6, 7),
                    (x + sign * 8, 1),
                    (x + sign * 3, 3),
                    (x - sign * 3, 9),
                ],
                PLATE,
            )
    return images


def build(out):
    imgs = parts()
    sheet = Image.new("RGBA", (GRID * 4, GRID * 3))
    uv = {}
    for i, (name, im) in enumerate(imgs.items()):
        x, y = i % 4 * GRID, i // 4 * GRID
        sheet.alpha_composite(im, (x, y))
        uv[name] = (x, y, *im.size)
    sheet.save(out / "articulated.png", optimize=True)
    actors = [
        "WingL",
        "WingR",
        "BaseL",
        "TipL",
        "BaseR",
        "TipR",
        "Torso",
        "Head",
        "Weapon",
    ]
    root = ET.Element("AnimatedActor")

    def tag(parent, name, **props):
        return ET.SubElement(parent, name, {k: str(v) for k, v in props.items()})

    tag(root, "Info", CreatedBy="Storm Circuit", Version=6, Fps=30)
    c = tag(root, "Content")
    tag(tag(c, "Spritesheets"), "Spritesheet", Path="articulated.png", Id=0)
    layers = tag(c, "Layers")
    for i, name in enumerate(actors):
        tag(layers, "Layer", Name=name, Id=i, SpritesheetId=0)
    tag(c, "Nulls")
    tag(c, "Events")
    animations = tag(root, "Animations", DefaultAnimation="Idle")
    durations = {
        "Idle": 48,
        "Cast": 28,
        "Strike": 16,
        "Dash": 20,
        "Wings": 32,
        "Cannon": 32,
        "WaterTail": 36,
        "FireTail": 36,
        "SwordII": 28,
        "SweepII": 28,
        "Appear": 40,
        "EmergeII": 136,
    }
    styles = [
        (key, 1)
        for key in ("Appear", "Idle", "Cast", "Strike", "Dash", "Wings", "Cannon")
    ]
    styles += [
        (key, 2)
        for key in (
            "Idle",
            "EmergeII",
            "Cast",
            "Strike",
            "Dash",
            "WaterTail",
            "FireTail",
            "SwordII",
            "SweepII",
        )
    ]
    normal = dict(
        XPosition=0,
        YPosition=0,
        XScale=100,
        YScale=100,
        Rotation=0,
        Visible="true",
        Interpolated="true",
        AlphaTint=255,
        RedTint=255,
        GreenTint=255,
        BlueTint=255,
        RedOffset=0,
        GreenOffset=0,
        BlueOffset=0,
    )
    lengths = {}
    for style, phase in styles:
        name = (
            style + "II"
            if phase == 2 and style in ("Idle", "Cast", "Strike", "Dash")
            else style
        )
        length = durations[style]
        lengths[name] = length
        entrance = style == "EmergeII"
        anim = tag(animations, "Animation", Name=name, FrameNum=length, Loop="false" if entrance else "true")
        root_track = tag(anim, "RootAnimation")
        if entrance:
            # Rise over the far lip, gain scale, then settle into the wall-boss stance.
            for delay, y, scale, alpha in ((24, -40, 58, 0), (44, -32, 73, 185),
                                          (40, -12, 94, 255), (24, 2, 102, 255), (4, 0, 100, 255)):
                tag(root_track, "Frame", **dict(normal, YPosition=y, XScale=scale, YScale=scale,
                                                AlphaTint=alpha), Delay=delay)
        else:
            tag(root_track, "Frame", **normal, Delay=length)
        group = tag(anim, "LayerAnimations")
        tracks = [
            tag(group, "LayerAnimation", LayerId=i, Visible="true")
            for i in range(len(actors))
        ]
        for tick in range(0, length, 4):
            t = tick / length * tau
            pulse = sin(t)
            recoil = max(0, cos(t)) ** 5 if style == "Strike" else 0
            bob = 2 * pulse + (2 * cos(t * 2) if style == "Dash" else 0)
            torso = -6 if style == "Dash" else -3 * recoil
            poses = []
            for mirror in (1, -1):
                sweep = 18 if style == "Wings" else (-19 if style == "Dash" else 0)
                poses.append(
                    (
                        "wing",
                        -mirror * 12,
                        round(-15 + bob),
                        55,
                        46,
                        mirror,
                        mirror * (7 + 6 * pulse + sweep),
                        phase == 1,
                        None,
                    )
                )
            for sign in (-1, 1):
                special = style in ("WaterTail", "FireTail", "SweepII", "Strike")
                lift = 16 if special and sign == 1 else 0
                a = -sign * (46 + 12 * sin(t + sign) + lift)
                if entrance:
                    unfurl = min(1, max(0, (tick / length - 0.14) / 0.72))
                    a = -sign * (100 - 54 * unfurl + 12 * sin(t + sign) * unfurl)
                if style == "Dash":
                    a = -sign * (20 + 6 * pulse)
                x, y = sign * 13, -8 + bob
                poses.append(("cable", x, y, 4, 9, sign, a, phase == 2, None))
                dx = sign * 33 * cos(radians(a))
                dy = sign * 33 * sin(radians(a))
                hue = (
                    (65, 100, 255)
                    if style == "WaterTail"
                    else (255, 116, 55)
                    if style == "FireTail"
                    else None
                )
                poses.append(
                    (
                        "tip",
                        x + dx,
                        y + dy,
                        5,
                        17,
                        sign,
                        a - sign * (16 + 13 * sin(t + 1)),
                        phase == 2,
                        hue,
                    )
                )
            poses += [
                (f"body{phase}", 0, bob, 25, 24, 1, torso, True, None),
                (
                    f"head{phase}",
                    -2 * recoil,
                    bob - 17 + sin(t + 0.6),
                    22,
                    24,
                    1,
                    torso * 0.6 + 2 * pulse,
                    True,
                    None,
                ),
            ]
            aiming = style in ("Cast", "Cannon", "Strike")
            weapon = "sword" if phase == 2 else "cannon"
            poses.append(
                (
                    weapon,
                    10 - 8 * recoil,
                    2 + bob - 4 * recoil,
                    5,
                    15,
                    1,
                    8 - 20 * (aiming or style == "SwordII") + 3 * pulse - 15 * recoil,
                    phase == 1 or style in ("SwordII", "Strike"),
                    None,
                )
            )
            for track, (tex, x, y, px, py, sx, rot, show, color) in zip(tracks, poses):
                u, v, w, h = uv[tex]
                props = dict(
                    normal,
                    XPosition=round(x),
                    YPosition=round(y),
                    XScale=100 * sx,
                    Rotation=round(rot),
                    Visible="true" if show else "false",
                )
                if color:
                    props.update(zip(("RedTint", "GreenTint", "BlueTint"), color))
                tag(
                    track,
                    "Frame",
                    **props,
                    XPivot=px,
                    YPivot=py,
                    XCrop=u,
                    YCrop=v,
                    Width=w,
                    Height=h,
                    Delay=min(4, length - tick),
                )
        tag(anim, "NullAnimations")
        tag(anim, "Triggers")
    ET.indent(root)
    ET.ElementTree(root).write(
        out / "conductor.anm2", encoding="utf-8", xml_declaration=True
    )
    script = out.parents[2] / "scripts" / "rig_poses.lua"
    script.write_text(
        "-- Generated with conductor.anm2 by build_rig.py.\nreturn {\n"
        + "".join(f"    {name} = {length},\n" for name, length in lengths.items())
        + "}\n"
    )
