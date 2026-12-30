#!/bin/bash
set -euo pipefail
device=$(xcrun simctl list devices available -j | python3 -c '
import json,sys
all_devices = json.load(sys.stdin)["devices"]
phones = [d for runtime,devices in all_devices.items() if "iOS-" in runtime
          for d in devices if d["name"].startswith("iPhone")]
if not phones:
    sys.exit("No iOS simulator available")
print(next((d for d in phones if d["name"]=="iPhone 17"), phones[-1])["udid"])
')
xcodebuild test -project PoseStore.xcodeproj -scheme PoseStore \
  -derivedDataPath DerivedData -destination "platform=iOS Simulator,id=$device" \
  -parallel-testing-enabled NO -only-testing:PoseStoreUITests
