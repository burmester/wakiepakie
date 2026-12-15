#!/bin/sh
# Bygger Wakiepakie.app. Kör: ./build.sh   (installera: cp -R Wakiepakie.app /Applications/)
set -e
cd "$(dirname "$0")"
rm -rf Wakiepakie.app
mkdir -p Wakiepakie.app/Contents/MacOS
swiftc -O Sources/main.swift -o Wakiepakie.app/Contents/MacOS/Wakiepakie
mkdir -p Wakiepakie.app/Contents/Resources
cp assets/AppIcon.icns Wakiepakie.app/Contents/Resources/AppIcon.icns
cp Info.plist Wakiepakie.app/Contents/Info.plist
codesign --force --sign - Wakiepakie.app
echo "Klar: $(pwd)/Wakiepakie.app"
