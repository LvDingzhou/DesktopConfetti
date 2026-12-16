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
tmp=$(mktemp -d)
cp Sources/confetti.swift "$tmp/main.swift"
swiftc -target "$(uname -m)-apple-macosx14.0" -O "$tmp/main.swift" Sources/{Options,Session}.swift -o "$app/Contents/MacOS/confetti"
codesign -fs - "$app/Contents/MacOS/confetti"
swiftc -target "$(uname -m)-apple-macosx14.0" -O Sources/{main,Options,Interactions,Policy,Installer}.swift -o "$app/Contents/MacOS/DesktopConfetti"
codesign -fs - "$app"
codesign --verify --deep --strict "$app"
