#!/usr/bin/env bash
set -euo pipefail

echo "=== 0. Privacy & Offline Guard (No Networking or Third-Party SDKs) ==="
FORBIDDEN_PATTERN='URLSession|URLRequest|NSURLConnection|CFNetwork|import Network|Alamofire|Firebase|Mixpanel|Amplitude|Fitbit'
if grep -rnE "${FORBIDDEN_PATTERN}" FitnessApp/ Packages/FitnessCore/Sources/; then
  echo "ERROR: Forbidden networking API or third-party SDK found!"
  exit 1
fi

echo "=== 1. Swift Package Build & Type Check ==="
swift build --package-path Packages/FitnessCore

echo "=== 2. Swift Package Tests ==="
swift test --package-path Packages/FitnessCore

echo "=== 3. iOS Simulator Build ==="
xcodebuild \
  -project FitnessApp.xcodeproj \
  -scheme FitnessApp \
  -destination 'generic/platform=iOS Simulator' \
  CODE_SIGNING_ALLOWED=NO \
  build | tail -n 20

BOOTED_ID="$(xcrun simctl list devices booted | sed -n 's/.*(\([A-F0-9-]\{36\}\)) (Booted).*/\1/p' | head -n 1 || true)"
if [ -n "${BOOTED_ID}" ]; then
  echo "=== 4. App Unit Tests (FitnessAppTests on Simulator ${BOOTED_ID}) ==="
  xcodebuild \
    -project FitnessApp.xcodeproj \
    -scheme FitnessApp \
    -destination "id=${BOOTED_ID}" \
    -only-testing:FitnessAppTests \
    CODE_SIGNING_ALLOWED=NO \
    test | tail -n 20
fi

echo "=== ALL CHECKS PASSED ==="
