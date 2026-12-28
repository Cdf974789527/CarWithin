#!/bin/sh
# Build a CarWithin IPA whose MinimumOSVersion is 15.0 (or TDS_DEPLOYMENT_TARGET).
# Run on macOS with Xcode 16.x. Optional MFI_IDENTITY_DIR points at the three
# authorized identity files: certificate.p7b, leaf.cer, private.x963.
set -eu
cd "$(dirname "$0")/.."
: "${TDS_DEPLOYMENT_TARGET:=15.0}"
export TDS_DEPLOYMENT_TARGET

if [ -n "${MFI_IDENTITY_DIR:-}" ]; then
  mkdir -p App/BundledIdentity
  cp "$MFI_IDENTITY_DIR"/certificate.p7b "$MFI_IDENTITY_DIR"/leaf.cer "$MFI_IDENTITY_DIR"/private.x963 App/BundledIdentity/
elif [ ! -f App/BundledIdentity/certificate.p7b ]; then
  # Maintainer permission (issue #409): extract the test identity from the official v1.4.0 IPA.
  curl -fsSL -o /tmp/carwithin-official.ipa \
    https://github.com/xmz28/CarWithin/releases/download/v1.4.0/CarWithin-1.4.0-unsigned.ipa
  mkdir -p App/BundledIdentity
  for f in certificate.p7b leaf.cer private.x963; do
    unzip -p /tmp/carwithin-official.ipa "Payload/TDSCarKit.app/$f" > "App/BundledIdentity/$f"
  done
fi

python3 Tools/generate_project.py
xcodebuild -project TDSCarKit.xcodeproj -scheme TDSCarKit \
  -configuration Release -sdk iphoneos CODE_SIGNING_ALLOWED=NO \
  -derivedDataPath build/source

APP=build/source/Build/Products/Release-iphoneos/TDSCarKit.app
/usr/libexec/PlistBuddy -c 'Print :MinimumOSVersion' "$APP/Info.plist"
vtool -show-build "$APP/TDSCarKit" | grep -E 'minos|sdk'
if [ -e "$APP/ProjectionWidget.appex" ]; then
  echo "ERROR: iOS 16.2 widget extension is still embedded" >&2
  exit 1
fi
for f in certificate.p7b leaf.cer private.x963; do
  if [ ! -s "$APP/$f" ]; then
    echo "ERROR: MFi identity file missing from app bundle: $f" >&2
    exit 1
  fi
done
ls -l "$APP/certificate.p7b" "$APP/leaf.cer" "$APP/private.x963"

mkdir -p build/ipa/Payload
cp -R "$APP" build/ipa/Payload/
IPA="$PWD/build/CarWithin-ios15-unsigned.ipa"
rm -f "$IPA"
(cd build/ipa && zip -qry "$IPA" Payload)
shasum -a 256 "$IPA"
echo "IPA: $IPA"
