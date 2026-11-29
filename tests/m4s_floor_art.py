"""Check the shipped floor atlas against the raid tiles and native pit cells."""

from pathlib import Path
from xml.etree import ElementTree

from PIL import Image


def test_floor_art():
    gfx = Path(__file__).resolve().parents[1] / "mods/m4s_storm_circuit/resources/gfx/m4s"
    animations = ElementTree.parse(gfx / "dais.anm2")
    with Image.open(gfx / "dais.png") as atlas:
        def pose(name):
            frame = animations.find(f".//Animation[@Name='{name}']//LayerAnimation/Frame")
            x, y, w, h = (int(frame.attrib[key]) for key in ("XCrop", "YCrop", "Width", "Height"))
            return atlas.crop((x, y, x + w, y + h))

        for name, rows in (("Idle", 4), ("Fractured", 3)):
            floor = pose(name)
            w, h = floor.width // 4, floor.height // rows
            if name == "Fractured":
                assert w == h
            # Compare the material inside every tile, clear of emitters and seams.
            def inset(col, row):
                x, y = col * w, row * h
                return floor.crop((x + 14, y + 14, x + w - 14, y + h - 14))

            sample = inset(0, 0)
            assert len(sample.getcolors(maxcolors=w * h)) > 20
            for row in range(rows):
                for col in range(4):
                    assert inset(col, row).tobytes() == sample.tobytes(), (name, col, row)

        for name in ("Split", "Circle"):
            alpha = pose(name).getchannel("A")
            cell = alpha.width // 16
            assert cell * 12 == alpha.height
            for row in range(12):
                for col in range(16):
                    if name == "Split":
                        intact = col < 4 or col >= 12
                    else:
                        intact = (col - 7.5) ** 2 + (row - 5.5) ** 2 <= 6**2
                    x, y = col * cell, row * cell
                    region = alpha.crop((x, y, x + cell, y + cell))
                    expected = 255 if intact else 0
                    assert region.getextrema() == (expected, expected), (name, col, row)


if __name__ == "__main__":
    test_floor_art()
    print("PASS north 4x4, south 4x3, two outer banks and inscribed circular floor art")
