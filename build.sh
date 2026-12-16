#!/bin/bash
set -eu
cd "$(dirname "$0")"
app="${1:-build/DesktopConfetti.app}"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp Resources/Info.plist "$app/Contents/"
cp Resources/Party.icns Sources/*.swift "$app/Contents/Resources/"
cp Resources/Interaction.md Resources/LocalInteraction.md "$app/Contents/Resources/"
mkdir -p "$app/Contents/Resources/desktop-confetti/agents"
cp skills/desktop-confetti/SKILL.md "$app/Contents/Resources/desktop-confetti/"
cp skills/desktop-confetti/agents/openai.yaml "$app/Contents/Resources/desktop-confetti/agents/"
if [[ -n "${VERSION:-}" ]]; then
    /usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $VERSION" "$app/Contents/Info.plist"
    /usr/libexec/PlistBuddy -c "Set :CFBundleVersion ${GITHUB_RUN_NUMBER:-1}" "$app/Contents/Info.plist"
fi
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
target="$(uname -m)-apple-macosx14.0"
xcrun clang++ -target "$target" -O2 -std=c++17 -c core/confetti.cpp -o "$tmp/confetti.o"
flags=(-target "$target" -O -import-objc-header core/confetti.h "$tmp/confetti.o" -lc++)
if [[ "${TEST:-0}" == 1 ]]; then
    xcrun clang++ -target "$target" -std=c++17 -Icore Tests/core.cpp "$tmp/confetti.o" -o "$tmp/core-test"
    "$tmp/core-test"
fi
cp Sources/confetti.swift "$tmp/main.swift"
swiftc "${flags[@]}" "$tmp/main.swift" Sources/{Options,Session}.swift -o "$app/Contents/MacOS/confetti"
codesign -fs - "$app/Contents/MacOS/confetti"
swiftc "${flags[@]}" Sources/{main,Options,Interactions,Policy,Installer}.swift -o "$app/Contents/MacOS/DesktopConfetti"
codesign -fs - "$app"
codesign --verify --deep --strict "$app"
if [[ "${TEST:-0}" == 1 ]]; then
    swiftc "${flags[@]}" Tests/main.swift Sources/{Policy,Options,Installer}.swift -o "$tmp/test"
    "$tmp/test"
fi
