#!/bin/bash
set -euo pipefail

xcodebuild -project PoseStore.xcodeproj -scheme PoseStore -configuration Release \
  -derivedDataPath DerivedData -destination 'generic/platform=iOS' \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO build

app="DerivedData/Build/Products/Release-iphoneos/PoseStore.app"
test -x "$app/PoseStore"
for cue in tap success warning; do test -s "$app/pose-$cue.wav"; done
test -s "$app/PoseIntro.mp4"
plutil -lint "$app/Info.plist"
mkdir -p output
stage="$(mktemp -d)"
mkdir "$stage/Payload"
ditto "$app" "$stage/Payload/PoseStore.app"
ditto -c -k --norsrc --keepParent "$stage/Payload" output/PoseStore.ipa
unzip -tq output/PoseStore.ipa
unzip -Z1 output/PoseStore.ipa | grep -Fx 'Payload/PoseStore.app/Info.plist'
(cd output && shasum -a 256 PoseStore.ipa > PoseStore.ipa.sha256 && cat PoseStore.ipa.sha256)
