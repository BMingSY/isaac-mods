"""Compile the illustrated atlas and the original pixel stage into Isaac ANM2 assets."""

from pathlib import Path
import xml.etree.ElementTree as ET
from PIL import Image, ImageChops, ImageDraw, ImageOps
from build_rig import build as build_rig
from build_room import COLS, ROWS, NORTH_ROWS, RAID_COLS, SOUTH_ROWS, TILE_PIXELS

Here = Path(__file__).resolve().parent
out = Here.parents[1] / "mods/m4s_storm_circuit/resources/gfx/m4s"
ink, metal, violet, cyan, gold = "#191426", "#514b65", "#a473cf", "#69e2dd", "#f3ba72"


def actor(name, sheet, animations):
    root = ET.Element("AnimatedActor")

    def add(parent, tag, **attrs):
        return ET.SubElement(parent, tag, {k: str(v) for k, v in attrs.items()})

    add(root, "Info", CreatedBy="Storm Circuit", Version=6, Fps=30)
    c = add(root, "Content")
    add(add(c, "Spritesheets"), "Spritesheet", Path=sheet + ".png", Id=0)
    add(add(c, "Layers"), "Layer", Name="Body", Id=0, SpritesheetId=0)
    add(c, "Nulls")
    add(c, "Events")
    animations.setdefault("Idle", next(iter(animations.values())))
    animations_xml = add(root, "Animations", DefaultAnimation="Idle")
    base = dict(
        XPosition=0,
        YPosition=0,
        XScale=100,
        YScale=100,
        Visible="true",
        RedTint=255,
        GreenTint=255,
        BlueTint=255,
        AlphaTint=255,
        RedOffset=0,
        GreenOffset=0,
        BlueOffset=0,
        Rotation=0,
        Interpolated="false",
    )
    for key, frames in animations.items():
        duration = sum(f[-1] for f in frames)
        anim = add(
            animations_xml, "Animation", Name=key, FrameNum=duration, Loop="true"
        )
        add(add(anim, "RootAnimation"), "Frame", **base, Delay=duration)
        layer = add(
            add(anim, "LayerAnimations"), "LayerAnimation", LayerId=0, Visible="true"
        )
        for x, y, w, h, px, py, dx, dy, sx, sy, angle, delay in frames:
            props = dict(
                base,
                XPosition=dx,
                YPosition=dy,
                XScale=sx,
                YScale=sy,
                Rotation=angle,
                Interpolated="true",
            )
            add(
                layer,
                "Frame",
                **props,
                XPivot=px,
                YPivot=py,
                XCrop=x,
                YCrop=y,
                Width=w,
                Height=h,
                Delay=delay,
            )
        add(anim, "NullAnimations")
        add(anim, "Triggers")
    ET.indent(root, space="    ")
    ET.ElementTree(root).write(
        out / (name + ".anm2"), encoding="utf-8", xml_declaration=True
    )


def tile(x, y, w, h, px=None, py=None):
    return (
        x,
        y,
        w,
        h,
        w // 2 if px is None else px,
        h // 2 if py is None else py,
        0,
        0,
        100,
        100,
        0,
        1,
    )


forms = Image.open(Here / "forms.png").convert("RGBA")
sprites = Image.new("RGBA", (256, 128))
for form in range(2):
    cut = forms.crop(
        (form * forms.width // 2, 0, (form + 1) * forms.width // 2, forms.height)
    )
    cut.thumbnail((122, 122), Image.Resampling.LANCZOS)
    sprites.alpha_composite(
        cut, (128 * form + (128 - cut.width) // 2, 125 - cut.height)
    )
sprites.save(out / "forms.png", optimize=True)
build_rig(out)
actor(
    "portraits",
    "forms",
    {"Wing": [tile(0, 0, 128, 128)], "Tail": [tile(128, 0, 128, 128)]},
)

width, height = COLS * TILE_PIXELS, ROWS * TILE_PIXELS
floor = Image.new("RGBA", (width, height * 2))
for phase, tile_rows in enumerate((NORTH_ROWS, SOUTH_ROWS)):
    # One texture covers one original raid tile. Native pit cells only cut the finished deck.
    material = "x6r4_a1_flr07_d" if phase else "x6r4_a1_flr05_d"
    tile_art = Image.open(Here / "stage" / (material + ".png")).convert("RGBA").resize(
        (width // RAID_COLS, height // tile_rows), Image.Resampling.LANCZOS
    )
    board = Image.new("RGBA", (width, height))
    for row in range(tile_rows):
        for col in range(RAID_COLS):
            board.alpha_composite(tile_art, (col * tile_art.width, row * tile_art.height))
    if phase:
        glow = Image.open(Here / "stage/glow001at.png").convert("L").resize((17, 13))
        emitter = ImageOps.colorize(glow, "#70252f", "#ff9c71").convert("RGBA")
        emitter.putalpha(glow)
        for x in (width // 4, 3 * width // 4):
            board.alpha_composite(emitter, (x - 8, height // 2 - 6))
    floor.alpha_composite(board, (0, phase * height))
# Cut the stage sprite away above real pit cells so the native abyss remains visible.
atlas = Image.new("RGBA", (width, height * 6))
atlas.alpha_composite(floor, (0, 0))
poses = {
    "Idle": [tile(0, 0, width, height)],
    "Fractured": [tile(0, height, width, height)],
}
for i, (name, lo, hi, phase) in enumerate(
    (
        ("West", 0, COLS // 4, 0),
        ("East", COLS * 3 // 4, COLS, 0),
        ("Split", COLS // RAID_COLS, COLS - COLS // RAID_COLS, 1),
    ),
    2,
):
    platform = floor.crop((0, phase * height, width, (phase + 1) * height))
    draw = ImageDraw.Draw(platform)
    if name == "Split":
        draw.rectangle(
            (lo * TILE_PIXELS, 0, hi * TILE_PIXELS - 1, height - 1), fill=(0, 0, 0, 0)
        )
        edges = [lo * TILE_PIXELS - 1, hi * TILE_PIXELS]
    else:
        left, right = (
            (hi * TILE_PIXELS, width) if name == "West" else (0, lo * TILE_PIXELS)
        )
        draw.rectangle((left, 0, right - 1, height - 1), fill=(0, 0, 0, 0))
        edges = [hi * TILE_PIXELS - 1 if name == "West" else lo * TILE_PIXELS]
    fissures = Image.open(Here / "stage/crack10_h1_bc1.png").convert("L").resize((56, 78))
    for x in edges:
        # Fractures stay on the surviving side of the cut; the abyss stays transparent.
        left = x - 23 if platform.getpixel((max(0, x - 1), height // 2))[3] else x
        for y in range(0, height, 78):
            patch = Image.new("RGBA", (24, 78), (221, 163, 167) if phase else (151, 205, 231))
            patch.putalpha(fissures.crop((0, 0, 24, 78)))
            platform.alpha_composite(patch, (left, y))
        for y in range(0, height, 8):
            draw.line((x, y, x, y + 4), fill=gold if phase else cyan, width=1 if phase else 2)
    atlas.alpha_composite(platform, (0, i * height))
    poses[name] = [tile(0, i * height, width, height)]
circle = floor.crop((0, height, width, 2 * height))
draw = ImageDraw.Draw(circle)
for row in range(ROWS):
    for col in range(COLS):
        if (2 * col + 1 - COLS) ** 2 + (2 * row + 1 - ROWS) ** 2 > ROWS**2:
            x, y = col * TILE_PIXELS, row * TILE_PIXELS
            draw.rectangle((x, y, x + TILE_PIXELS - 1, y + TILE_PIXELS - 1), fill=(0, 0, 0, 0))
atlas.alpha_composite(circle, (0, 5 * height))
poses["Circle"] = [tile(0, 5 * height, width, height)]
atlas.save(out / "dais.png", optimize=True)
actor("dais", "dais", poses)

names = [
    "Corpse",
    "Tower",
    "Cannon",
    "Clone",
    "Spark",
    "Plus",
    "Minus",
    "Near",
    "Far",
    "Sword",
    "Wing",
    "Water",
    "Fire",
    "Fault",
]
effect_frames = 8
icons = Image.new("RGBA", (32 * (len(names) + 2 * effect_frames), 32))
for i, n in enumerate(names):
    im = Image.new("RGBA", (32, 32))
    d = ImageDraw.Draw(im)
    if n == "Corpse":
        d.ellipse((2, 19, 30, 28), fill="#241a2ae0")
        d.polygon(
            [(3, 24), (10, 17), (22, 18), (29, 24), (17, 26)],
            fill="#5d4566",
            outline=ink,
        )
        d.ellipse((4, 10, 19, 22), fill="#9990ad", outline=ink, width=2)
        for x in (7, 13):
            d.line((x, 15, x + 3, 18), fill=ink)
            d.line((x + 3, 15, x, 18), fill=ink)
    elif n == "Tower":
        d.ellipse((2, 19, 30, 29), fill=metal, outline=cyan, width=2)
        d.polygon(
            [(8, 22), (11, 7), (16, 2), (21, 7), (24, 22), (16, 26)],
            fill=ink,
            outline=cyan,
            width=2,
        )
        d.polygon([(16, 4), (20, 10), (16, 16), (12, 10)], fill=gold)
    elif n == "Cannon":
        d.ellipse((4, 16, 28, 28), fill=metal, outline=ink, width=2)
        d.polygon(
            [(7, 20), (18, 14), (24, 3), (28, 3), (30, 9), (22, 20), (14, 24)],
            fill=violet,
            outline=ink,
            width=2,
        )
        d.ellipse((22, 3, 30, 10), outline=cyan, width=2)
    elif n == "Clone":
        d.polygon(
            [
                (16, 4),
                (22, 10),
                (19, 17),
                (27, 12),
                (30, 6),
                (28, 22),
                (20, 25),
                (16, 29),
                (12, 25),
                (4, 22),
                (2, 6),
                (11, 16),
                (10, 10),
            ],
            fill=metal,
            outline=violet,
            width=2,
        )
        d.line((12, 12, 19, 12), fill=cyan, width=2)
    elif n == "Spark":
        d.polygon(
            [(19, 1), (8, 18), (15, 17), (11, 31), (25, 12), (18, 13)],
            fill=gold,
            outline=ink,
            width=2,
        )
    elif n in ("Water", "Fire"):
        liquid = n == "Water"
        d.polygon(
            [
                (16, 1),
                (21, 12),
                (27, 17),
                (27, 23),
                (22, 28),
                (12, 30),
                (5, 24),
                (5, 18),
                (12, 10),
            ],
            fill=cyan if liquid else "#ff773e",
            outline=ink,
            width=2,
        )
        d.line([(9, 22), (12, 25), (16, 25)], fill="#eaffee", width=2)
    elif n in ("Near", "Far"):
        for side in (-1, 1):
            tip = 16 + side * (2 if n == "Near" else 13)
            base = 16 + side * (11 if n == "Near" else 4)
            d.polygon(
                [(tip, 16), (base, 7), (base, 25)],
                fill=gold if n == "Near" else violet,
                outline=ink,
                width=2,
            )
    elif n == "Wing":
        d.polygon(
            [
                (2, 3),
                (16, 11),
                (29, 24),
                (23, 27),
                (17, 19),
                (10, 22),
                (11, 15),
                (4, 16),
            ],
            fill=violet,
            outline=ink,
            width=2,
        )
        d.line([(4, 6), (16, 14), (25, 24)], fill=cyan, width=2)
    elif n == "Sword":
        d.polygon(
            [
                (4, 25),
                (11, 18),
                (8, 13),
                (14, 16),
                (27, 2),
                (29, 5),
                (20, 20),
                (22, 24),
                (15, 22),
                (8, 29),
            ],
            fill=gold,
            outline=ink,
            width=2,
        )
    elif n == "Fault":
        d.polygon(
            [(16, 2), (30, 16), (16, 30), (2, 16)],
            fill="#542639",
            outline="#ff8270",
            width=2,
        )
        d.line((11, 11, 21, 21), fill="#fff1d9", width=3)
        d.line((21, 11, 11, 21), fill="#fff1d9", width=3)
    else:
        d.ellipse(
            (4, 4, 28, 28), fill=ink, outline=cyan if n == "Minus" else gold, width=2
        )
        d.line((9, 16, 23, 16), fill="white", width=3)
        if n == "Plus":
            d.line((16, 9, 16, 23), fill="white", width=3)
    icons.alpha_composite(im, (32 * i, 0))
signal_poses = {n: [tile(i * 32, 0, 32, 32)] for i, n in enumerate(names)}
bolts = Image.open(Here / "stage/bolt015_h1.png").convert("RGB")
fire = Image.open(Here / "stage/fire001bt.png").convert("RGB")
radial = Image.open(Here / "stage/glow001at.png").convert("L").resize((32, 32))
# XIV's additive masks have a black background. Convert brightness to sprite alpha.
for name in ("LightningImpact", "BombFlash"):
    frames = []
    for i in range(effect_frames):
        if name == "LightningImpact":
            slot = (0, 1, 2, 4, 5, 7, 3, 6)[i]
            x, y = (slot % 4) * 64, (slot // 4) * 64
            source = bolts.crop((x, y, x + 64, y + 64)).resize((32, 32), Image.Resampling.LANCZOS)
            mask = source.getchannel("B")
            frame = ImageOps.colorize(mask, "#748cfc", "#e8ffff").convert("RGBA")
        else:
            source = ImageChops.offset(fire, i * 4, -i * 6).resize((32, 32), Image.Resampling.LANCZOS)
            mask = ImageChops.multiply(source.getchannel("R"), radial.point(lambda a: min(255, 4 * a)))
            frame = ImageOps.colorize(source.convert("L"), "#e84318", "#ffedb3").convert("RGBA")
        frame.putalpha(mask)
        col = len(names) + i + (effect_frames if name == "BombFlash" else 0)
        icons.alpha_composite(frame, (32 * col, 0))
        frames.append(tile(32 * col, 0, 32, 32))
    signal_poses[name] = frames
icons.save(out / "signals.png", optimize=True)
actor("signals", "signals", signal_poses)
Image.new("RGBA", (1, 1), "white").save(out / "pixel.png")
actor("pixel", "pixel", {"Idle": [tile(0, 0, 1, 1, 0, 0)]})

# Action icons have a square frame, status icons retain the game's arrow silhouettes.
collectibles = out.parent / "items/collectibles"
collectibles.mkdir(parents=True, exist_ok=True)
for key in ("lance", "litany", "sprint"):
    with Image.open(Here / "icons" / (key + ".png")) as action:
        # Isaac scales the whole 32px tile in the hand, Schoolbag and pocket HUD.
        # Keep its native center/charge bars and leave six clear pixels on each side.
        icon = action.convert("RGBA").resize((20, 20), Image.Resampling.LANCZOS)
        tile_image = Image.new("RGBA", (32, 32))
        tile_image.alpha_composite(icon, (6, 6))
        tile_image.save(
            collectibles / ("m4s_storm_circuit_" + key + ".png"), optimize=True
        )


status_names = (
    "lance_up", "litany_up", "sprint_up", "weak", "brink", "grace",
    "Fork", "Vulnerable", "Bomb", "Resist", "Burn", "Charge", "Plus", "Minus",
    "Far", "Near", "Circle", "Donut", "Collider", "MagicVulnerable", "DamageDown", "Bleed",
)
status_sheet = Image.new("RGBA", (24 * len(status_names), 32))
for i, key in enumerate(status_names):
    with Image.open(Here / "icons" / (key + ".png")) as status:
        status_sheet.alpha_composite(status.convert("RGBA"), (i * 24, 0))
status_sheet.save(out / "statuses.png", optimize=True)
actor(
    "statuses",
    "statuses",
    {key: [tile(i * 24, 0, 24, 32)] for i, key in enumerate(status_names)},
)

# Default orientation is rightward. The center of the diamond is the collision point.
charged = Image.new("RGBA", (28, 16))
draw = ImageDraw.Draw(charged)
draw.line(
    [(1, 10), (7, 6), (6, 10), (14, 6), (13, 9), (20, 8)], fill="#254a93", width=3
)
draw.line([(2, 10), (7, 7), (6, 10), (15, 6), (13, 9), (21, 8)], fill="#83eaff")
draw.polygon([(20, 1), (27, 8), (20, 15), (13, 8)], fill="#2973d3", outline="#232544")
draw.polygon([(20, 3), (24, 8), (20, 12), (16, 8)], fill="#9bf4ff")
draw.polygon([(20, 4), (22, 8), (20, 10), (18, 8)], fill="white")
charged.save(out / "fulminant.png", optimize=True)
tear_frame = [tile(0, 0, 28, 16, 20, 8)]
actor("fulminant", "fulminant", {"Bolt": tear_frame})
ring = Image.new("RGBA", (20, 20))
d = ImageDraw.Draw(ring)
d.ellipse((2, 2, 17, 17), outline="#6d2435", width=2)
for start in range(0, 360, 90):
    d.arc((3, 3, 16, 16), start + 7, start + 75, fill="#ffba71", width=2)
ring.save(out / "ordnance.png", optimize=True)
actor("ordnance", "ordnance", {"Ring": [tile(0, 0, 20, 20)]})

# A recessed, animated aether gate in the preparation room.
from math import cos, pi, sin
gate = Image.new("RGBA", (64 * 12, 60))
for frame in range(12):
    cell = Image.new("RGBA", (64, 60))
    d = ImageDraw.Draw(cell)
    d.ellipse((2, 32, 61, 55), fill="#191526", outline="#665570", width=2)
    d.ellipse((6, 29, 57, 52), fill="#302344", outline="#d69a72", width=2)
    d.ellipse((11, 31, 52, 49), fill="#17263e", outline="#65d9da", width=2)
    for j in range(3):
        x = 32 + int(15 * cos((frame / 12 + j / 3) * 2 * pi))
        y = 39 + int(5 * sin((frame / 12 + j / 3) * 2 * pi))
        d.line([(x - 3, y), (x + 2, y - 7), (x, y - 9), (x + 4, y - 16)], fill="#adffed", width=2)
    for j in range(4):
        d.arc((7, 28, 56, 52), j*90+frame*6, j*90+frame*6+35, fill="#efffe9", width=2)
    gate.alpha_composite(cell, (frame * 64, 0))
gate.save(out / "gate.png", optimize=True)
actor("gate", "gate", {"Idle": [(*tile(i * 64, 0, 64, 60, 32, 40)[:-1], 3) for i in range(12)]})
