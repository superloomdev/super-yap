"""Drives the sample's `-capture <scenario>` mode (see scripts/capture-ui.sh).

Stills: build/ui-captures/pill-<scenario>.png (pill + wallpaper, 2x).
Window: build/ui-captures/window-<name>.png (`-window <tab>` mode).
Loops:  resources/indicator-previews/style-<style>.mp4 + -poster.png —
        a seamless 9 s loop of the real pill, cropped to the Style card.

Release (`--release-output DIR --match-app APP`): the website handoff set —
7 window PNGs + 3 original-size style clips from the native sample under
a versioned directory (docs/release-process.md "Website capture handoff").
"""
import argparse
import json
import math
import os
import plistlib
import shutil
import subprocess
import tempfile
import time
from pathlib import Path
from uuid import uuid4

BIN = os.environ["SY_SAMPLE_BIN"]
SHOTS = Path(os.environ.get("SY_CAPTURE_SHOTS", "build/ui-captures"))
PREVIEWS = "resources/indicator-previews"
STILLS = ["live-words", "waveform", "particles", "hover", "working", "pasted",
          "copied", "too-short", "error", "short-error", "no-permission"]
LOOPS = {"live-words": "liveWords", "waveform": "waveform", "particles": "particles"}
WINDOWS = [("overview", "overview", ()),
           ("overview-expanded", "overview", ("-overview-expanded", "-scroll", "0.22")),
           ("settings", "settings", ()),
           ("settings-indicator", "settings", ("-scroll", "0.58")),
           ("history", "history", ()), ("practice", "practice", ()),
           ("onboarding", "onboarding", ())]
LOOP_SECONDS = 9.0
# Style-card crop around the pill centre, in points (16:10 card).
CARD_W, CARD_H = 320, 200
CARD_PX = (384, 240)
LSREGISTER = ("/System/Library/Frameworks/CoreServices.framework/Frameworks/"
              "LaunchServices.framework/Support/lsregister")
DEVNULL = subprocess.DEVNULL


def open_sample(arguments, metadata):
    """Launch the sample and wait for its capture-metadata JSON.

    A unique path per child avoids a shared /tmp file; the sample
    writes the window id or the pill geometry there."""
    metadata.unlink(missing_ok=True)
    process = subprocess.Popen(arguments,
                               env={**os.environ,
                                    "SY_CAPTURE_METADATA": str(metadata)})
    try:
        for _ in range(60):
            if metadata.is_file():
                return process, json.loads(metadata.read_text())
            if process.poll() is not None:
                break
            time.sleep(0.25)
        raise RuntimeError(f"Sample did not publish capture metadata: {arguments[1:]}")
    except BaseException:
        close(process)
        raise


def launch(scenario, metadata, extra=()):
    return open_sample([BIN, "-capture", scenario, *extra], metadata)


def close(process):
    """Always quit the sample, even when a capture failed (a locked
    screen makes screencapture fail and would leave windows behind)."""
    if process.poll() is None:
        process.terminate()
    try:
        process.wait(timeout=5)
    except subprocess.TimeoutExpired:
        process.kill()
        process.wait()


def record(arguments):
    """Run screencapture with a clear error when Screen Recording is
    missing (macOS reports failure instead of granting it)."""
    try:
        subprocess.run(arguments, check=True)
    except subprocess.CalledProcessError as error:
        raise SystemExit(
            f"screencapture failed ({error.returncode}) — grant Screen "
            "Recording to the terminal and run on the unlocked main "
            f"display: {arguments}") from error


def still(scenario, metadata, name=None):
    process, g = launch(scenario, metadata)
    try:
        time.sleep(2.5)
        rect = f"{g['x'] - 40},{g['y'] - 20},{g['w'] + 80},{g['h'] + 40}"
        record(["screencapture", "-x", "-R", rect,
                f"{SHOTS}/{name or 'pill-' + scenario}.png"])
    finally:
        close(process)


def bundle_version(bundle):
    """(marketing, build) from the bundle's Info.plist."""
    with (bundle / "Contents" / "Info.plist").open("rb") as handle:
        info = plistlib.load(handle)
    return info["CFBundleShortVersionString"], info["CFBundleVersion"]


def fresh_bundle(workspace):
    """A copy of the sample under a fresh bundle id — LaunchServices
    caches app icons per bundle id + version, so captures of the app
    icon (onboarding) would otherwise show a stale one."""
    app = Path(BIN).parents[2]
    bundle = workspace / app.name
    shutil.copytree(app, bundle, symlinks=True)
    subprocess.run(["/usr/libexec/PlistBuddy", "-c",
                    "Set :CFBundleIdentifier "
                    f"co.superloom.superyap.capture.{uuid4().hex}",
                    str(bundle / "Contents" / "Info.plist")], check=True)
    subprocess.run(["codesign", "--force", "--deep", "-s", "-", str(bundle)],
                   check=True, stderr=DEVNULL)
    subprocess.run([LSREGISTER, "-f", str(bundle)], check=True)
    return bundle


def window(name, tab, extra, binary, metadata, output, release=False):
    arguments = [binary, "-window", tab, *extra]
    if release:
        arguments.append("-release-capture")
    process, geometry = open_sample(arguments, metadata)
    try:
        time.sleep(3)
        record(["screencapture", "-x", "-t", "png", "-o", "-l",
                str(geometry["window"]), str(output / f"window-{name}.png")])
    finally:
        close(process)


def window_tour(workspace, metadata, output, release=False):
    """Capture every window through a fresh bundle copy so LaunchServices
    resolves the current icon; unregister it afterwards."""
    bundle = fresh_bundle(workspace)
    binary = str(bundle / "Contents" / "MacOS" / Path(BIN).name)
    try:
        for name, tab, extra in WINDOWS:
            window(name, tab, extra, binary, metadata, output, release)
    finally:
        subprocess.run([LSREGISTER, "-u", str(bundle)],
                       check=False, stdout=DEVNULL, stderr=DEVNULL)


def loop(scenario, style, metadata):
    process, g = launch(scenario, metadata)
    try:
        time.sleep(1.0)
        # Centre on the pill (bottom placement, backdrop over the Dock).
        cx, cy = g["x"] + g["w"] / 2, g["y"] + g["h"] / 2
        rect = f"{cx - CARD_W / 2},{cy - CARD_H / 2},{CARD_W},{CARD_H}"
        with tempfile.TemporaryDirectory() as tmp:
            movie = f"{tmp}/raw.mov"
            started = time.time()
            record(["screencapture", "-x", "-v", "-V", "26", "-R", rect, movie])
            # Seek to the first loop boundary after recording began (plus
            # screencapture's ~0.4 s start latency) and keep one period.
            period = g.get("period", LOOP_SECONDS)
            elapsed = started + 0.4 - g["origin"]
            # Skip the first cycle — the session's opening differs from the
            # steady state the loop repeats.
            boundary = max(period, (elapsed // period + 1) * period)
            offset = boundary - elapsed
            scale = f"scale={CARD_PX[0]}:{CARD_PX[1]}:flags=lanczos"
            subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-ss",
                            f"{offset:.3f}", "-t", f"{period}", "-i", movie,
                            "-vf", f"{scale},fps=30",
                            "-an", "-c:v", "libx264", "-pix_fmt", "yuv420p",
                            "-crf", "20", "-movflags", "+faststart",
                            f"{PREVIEWS}/style-{style}.mp4"], check=True)
            # Poster: Live words mid-phrase (both tones), others mid-speech.
            poster_at = "3.4" if style == "liveWords" else "6.6"
            subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-ss", poster_at,
                            "-i", f"{PREVIEWS}/style-{style}.mp4", "-frames:v", "1",
                            f"{PREVIEWS}/style-{style}-poster.png"], check=True)
    finally:
        close(process)


def streamhash(path):
    """Hash of the encoded video stream only (container-independent)."""
    return subprocess.check_output(["ffmpeg", "-v", "error", "-i", str(path),
                                    "-map", "0:v:0", "-c:v", "copy",
                                    "-f", "streamhash", "-"])


def release_loop(scenario, metadata, output, workspace):
    """Original-size clip of the real pill for the website — no scaling,
    no re-encode: the raw .mov is stream-copied into .mp4 unchanged."""
    process, g = launch(scenario, metadata, ("-release-capture",))
    try:
        time.sleep(1.0)
        if g.get("primaryDisplay") != 1:
            raise RuntimeError(
                "Release captures must run on the primary display — move "
                "the run to the main screen.")
        left = math.ceil(g["recordX"])
        top = math.ceil(g["recordY"])
        right = math.floor(g["recordX"] + g["recordWidth"])
        bottom = math.floor(g["recordY"] + g["recordHeight"])
        if right <= left or bottom <= top:
            raise RuntimeError("Release crop is empty — check the sample's geometry.")
        rect = f"{left},{top},{right - left},{bottom - top}"
        movie = workspace / f"{scenario}.mov"
        record(["screencapture", "-x", "-v", "-V", str(int(g["period"])),
                "-R", rect, str(movie)])
    finally:
        close(process)
    clip = output / f"loop-{scenario}.mp4"
    subprocess.run(["ffmpeg", "-nostdin", "-loglevel", "error", "-i", str(movie),
                    "-map", "0:v:0", "-c:v", "copy", "-map_metadata", "-1",
                    "-movflags", "+faststart", str(clip)], check=True)
    if streamhash(movie) != streamhash(clip):
        raise RuntimeError(f"Stream copy changed the encoded stream: {clip}")


def release(output, match_app):
    """The website handoff set into a fresh versioned directory — refuses
    to overwrite, stages atomically, validates all ten artifacts."""
    if not Path(BIN).is_file():
        raise SystemExit(f"Sample binary not found: {BIN}")
    if not match_app.is_dir():
        raise SystemExit(f"--match-app is not an app bundle: {match_app}")
    if output.exists() or output.is_symlink():
        raise SystemExit(f"Refusing to replace existing captures: {output}")
    expected = bundle_version(Path(BIN).parents[2])
    actual = bundle_version(match_app)
    if not all(expected) or not all(actual):
        raise SystemExit("Both bundles must carry a nonempty "
                         "CFBundleShortVersionString and CFBundleVersion.")
    if expected != actual:
        raise SystemExit(f"Sample {expected[0]} ({expected[1]}) does not match "
                         f"app {actual[0]} ({actual[1]}): {match_app}")
    output.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix=".super-yap-capture-",
                                     dir=output.parent) as work:
        workspace = Path(work)
        stage = workspace / "captures"
        stage.mkdir()
        metadata = workspace / "geometry.json"
        window_tour(workspace, metadata, stage, release=True)
        for scenario in LOOPS:
            release_loop(scenario, metadata, stage, workspace)
        names = [f"window-{name}.png" for name, _, _ in WINDOWS]
        names += [f"loop-{scenario}.mp4" for scenario in LOOPS]
        for filename in names:
            path = stage / filename
            if not path.is_file() or path.is_symlink() or path.stat().st_size == 0:
                raise RuntimeError(f"Missing or empty capture: {path}")
        if output.exists() or output.is_symlink():
            raise RuntimeError(f"Refusing to replace existing captures: {output}")
        stage.rename(output)


def dev(only):
    os.makedirs(SHOTS, exist_ok=True)
    os.makedirs(PREVIEWS, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="super-yap-capture-") as tmp:
        workspace = Path(tmp)
        metadata = workspace / "geometry.json"
        for scenario in STILLS:
            if not only or scenario in only or "stills" in only:
                still(scenario, metadata)
        if not only or "windows" in only:
            window_tour(workspace, metadata, SHOTS)
        for scenario, style in LOOPS.items():
            if not only or "loops" in only:
                loop(scenario, style, metadata)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("modes", nargs="*",
                        help="dev captures: stills, windows, loops, or a scenario")
    parser.add_argument("--release-output", type=Path,
                        help="write the versioned website capture set here")
    parser.add_argument("--match-app", type=Path,
                        help="the release .app the sample must match")
    args = parser.parse_args()
    if (args.release_output is not None) != (args.match_app is not None):
        parser.error("--release-output and --match-app must be given together")
    if args.release_output is not None:
        if args.modes:
            parser.error("capture modes cannot be combined with --release-output")
        release(args.release_output, args.match_app)
    else:
        dev(set(args.modes))


if __name__ == "__main__":
    main()
