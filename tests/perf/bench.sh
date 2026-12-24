#!/bin/bash
# Engine benchmark (docs/performance.md): builds the Release sample and
# runs `-bench` on synthesized speech through the REAL Parakeet engine
# from the installed model folder. Prints one JSON report per clip.
# Usage: tests/perf/bench.sh [clip.wav ...]   (default: continuous + paused)
set -euo pipefail

cd "$(dirname "$0")/../.."
./scripts/generate.sh >/dev/null
xcodebuild build \
    -project SuperYap.xcodeproj \
    -scheme SuperYapSample \
    -configuration Release \
    -destination platform=macOS \
    -derivedDataPath build/derived \
    CODE_SIGNING_ALLOWED=NO -quiet
BIN="build/derived/Build/Products/Release/Super Yap Sample.app/Contents/MacOS/Super Yap Sample"

CLIPS=("$@")
if [ ${#CLIPS[@]} -eq 0 ]; then
    DIR=build/bench
    mkdir -p "$DIR"
    # Continuous speech (~29 s) and three phrases with 3.5 s pauses.
    say -v Samantha -o "$DIR/speech.aiff" "Meeting notes for Thursday. We agreed to ship the new pill design next week, after one more round of review with the team. Laura will send the release notes before lunch, and Daniel is going to check the glass icon on an older Mac. The live preview felt fast and the words turned white about two seconds after they were spoken. Next, we want to measure memory and energy, because this app should stay invisible when it is not in use. Please also remember to update the contributor notes and the screenshots in the design folder."
    afconvert -f WAVE -d LEI16@16000 -c 1 "$DIR/speech.aiff" "$DIR/speech.wav"
    PARTS=()
    for phrase in "Meeting notes for Thursday. We agreed to ship the new pill design next week." \
                  "Laura will send the release notes before lunch, and Daniel will check the icon." \
                  "Next, we want to measure memory and energy, because this app should stay invisible."; do
        index=${#PARTS[@]}
        say -v Samantha -o "$DIR/p$index.aiff" "$phrase"
        afconvert -f WAVE -d LEI16@16000 -c 1 "$DIR/p$index.aiff" "$DIR/p$index.wav"
        PARTS+=("$DIR/p$index.wav")
    done
    ffmpeg -loglevel error -y -f lavfi -t 3.5 -i anullsrc=r=16000:cl=mono -c:a pcm_s16le "$DIR/gap.wav"
    ffmpeg -loglevel error -y -i "${PARTS[0]}" -i "$DIR/gap.wav" -i "${PARTS[1]}" -i "$DIR/gap.wav" \
        -i "${PARTS[2]}" -i "$DIR/gap.wav" \
        -filter_complex "[0][1][2][3][4][5]concat=n=6:v=0:a=1" -c:a pcm_s16le "$DIR/paused.wav"
    CLIPS=("$DIR/speech.wav" "$DIR/paused.wav")
fi

for clip in "${CLIPS[@]}"; do
    rm -f /tmp/sy-bench.json
    "$BIN" -bench "$clip" >/dev/null 2>&1
    cat /tmp/sy-bench.json
    echo
done
