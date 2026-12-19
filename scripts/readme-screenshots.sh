#!/bin/sh
# Takes the README screenshots in docs/images with debug bots on a simulator.
# Usage: scripts/readme-screenshots.sh ["simulator name"]   (default: iPhone 17)
# Run from the repo root after the app build in AGENTS.md (it installs .build/app).
# Needs ffmpeg (brew install ffmpeg) to scale and posterize the shots.
set -eu

SIM=${1:-iPhone 17}
APP_ID=io.github.mauwii.pokerchipcase
OUT=docs/images
RAW=$(mktemp -d)
trap 'rm -rf "$RAW"' EXIT

xcrun simctl boot "$SIM" 2>/dev/null || true
xcrun simctl install "$SIM" .build/app/Build/Products/Debug-iphonesimulator/PokerChipCase.app
xcrun simctl status_bar "$SIM" override --time 9:41 --batteryState charged --batteryLevel 100 \
    --wifiBars 3 --cellularMode notSupported

# shot <file> <seconds until the scene is reached> <launch arguments...>
shot() {
    name=$1
    seconds=$2
    shift 2
    file=$OUT/$name.png
    xcrun simctl terminate "$SIM" "$APP_ID" 2>/dev/null || true
    xcrun simctl launch "$SIM" "$APP_ID" -debugTable -playerName Alex -AppleLanguages "(en)" -AppleLocale en_US \
        "$@" >/dev/null
    sleep "$seconds"
    xcrun simctl io "$SIM" screenshot "$RAW/$name.png" >/dev/null 2>&1
    # 600 points wide, 6 bits per channel: keeps each file under 500 KB. 256-color quantizing
    # banded the gradients and turned Neon's blue chip grey; posterizing does neither.
    ffmpeg -loglevel error -y -i "$RAW/$name.png" -vf "scale=600:-1:flags=lanczos,format=rgb24,lutrgb=r='bitand(val,252)':g='bitand(val,252)':b='bitand(val,252)'" "$file"
    echo "$file"
}

digital="-digitalCards YES -fourColorDeck YES"
# shellcheck disable=SC2086 # $digital is several launch arguments on purpose.
{
    shot lobby 12 -debugStop lobby -theme felt -appearance light
    shot settings 15 -debugStop turn -theme felt -appearance light -fourColorDeck YES -debugSettings
    shot table 35 -debugStop flop -theme felt -appearance light $digital
    shot showdown 75 -debugStop showdown -theme ruby -appearance light -digitalCards NO
    shot payout 80 -debugStop payout -theme royal -appearance dark $digital
    shot list 35 -debugStop flop -theme neon -appearance dark -seatLayout list $digital \
        -UIPreferredContentSizeCategoryName UICTContentSizeCategoryXXXL
}
