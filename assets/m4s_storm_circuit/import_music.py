"""Prepare Isaac's intro and loop files from the two local FF14 battle recordings."""

import argparse
import json
from pathlib import Path
import subprocess
from tempfile import TemporaryDirectory


MUSIC = Path(__file__).resolve().parents[2] / "mods/m4s_storm_circuit/resources/music"


def prepare(source: Path, stem: str, destination: Path) -> None:
    probe = subprocess.check_output(
        [
            "ffprobe",
            "-v",
            "error",
            "-select_streams",
            "a:0",
            "-of",
            "json",
            "-show_entries",
            "stream=sample_rate,time_base,duration_ts:stream_tags",
            str(source),
        ]
    )
    stream = json.loads(probe)["streams"][0]
    tags = {name.lower(): value for name, value in stream.get("tags", {}).items()}
    start, end = int(tags.get("loopstart", 0)), int(tags.get("loopend", 0))
    if (
        stream["time_base"] != f"1/{stream['sample_rate']}"
        or not 0 < start < end <= stream["duration_ts"]
    ):
        raise ValueError(
            f"{source}: expected native LoopStart and LoopEnd sample positions"
        )

    for part, first, last in (("intro", 0, start), ("loop", start, end)):
        subprocess.run(
            [
                "ffmpeg",
                "-nostdin",
                "-v",
                "error",
                "-i",
                str(source),
                "-map",
                "0:a:0",
                "-af",
                f"atrim=start_sample={first}:end_sample={last},asetpts=PTS-STARTPTS",
                "-map_metadata",
                "-1",
                "-map_metadata:s:a",
                "-1",
                "-c:a",
                "libvorbis",
                "-q:a",
                "9",
                str(destination / f"{stem}_{part}.ogg"),
            ],
            check=True,
        )


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("give_it_all", type=Path)
    parser.add_argument("a_risky_bet", type=Path)
    args = parser.parse_args()
    MUSIC.mkdir(parents=True, exist_ok=True)
    with TemporaryDirectory(dir=MUSIC, prefix=".import_music-") as tmp:
        staging = Path(tmp)
        prepare(args.give_it_all, "m4s_give_it_all", staging)
        prepare(args.a_risky_bet, "m4s_a_risky_bet", staging)
        for clip in staging.glob("*.ogg"):
            clip.replace(MUSIC / clip.name)


if __name__ == "__main__":
    main()
