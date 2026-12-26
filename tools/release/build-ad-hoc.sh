#!/bin/bash
# Builds the release tag that is checked out, signs it for registered iPhones and writes
# the .ipa and its manifest.plist to build/ad-hoc. It uploads nothing.
# See docs/development.md, "Building for registered iPhones (ad hoc)".
set -euo pipefail

cd "$(dirname "$0")/../.."

fail() {
  echo "error: $*" >&2
  exit 1
}

if [ -f .env.ad-hoc ]; then
  # shellcheck disable=SC1091
  . ./.env.ad-hoc
fi

for name in AD_HOC_TEAM_ID AD_HOC_BUNDLE_ID AD_HOC_APP_PROFILE AD_HOC_LIVE_ACTIVITY_PROFILE AD_HOC_URL; do
  [ -n "${!name:-}" ] || fail "$name is not set"
done
[[ $AD_HOC_TEAM_ID =~ ^[A-Z0-9]{10}$ ]] || fail "AD_HOC_TEAM_ID has ten capital letters and digits"
[[ $AD_HOC_BUNDLE_ID =~ ^[A-Za-z0-9.-]+$ ]] || fail "AD_HOC_BUNDLE_ID is not a bundle identifier"
# The names end up in YAML and XML.
for profile in "$AD_HOC_APP_PROFILE" "$AD_HOC_LIVE_ACTIVITY_PROFILE"; do
  [[ $profile =~ ^[A-Za-z0-9\ ._-]+$ ]] || fail "unsupported character in the profile name $profile"
done
# iOS installs over HTTPS only.
[[ $AD_HOC_URL =~ ^https://[A-Za-z0-9./_-]+$ ]] || fail "AD_HOC_URL is not a plain https address"

[ -z "$(git status --porcelain)" ] || fail "there are uncommitted changes"
tag=$(git describe --tags --exact-match --match 'v[0-9]*' 2>/dev/null) || fail "check out a release tag first"
display_version=${tag#v}
version=${display_version%%-*} # Apple only accepts X.Y.Z.
[ "$(git rev-parse --is-shallow-repository)" = false ] || fail "the build number needs the full history"
build=$(git rev-list --count HEAD)

out=build/ad-hoc
rm -rf "$out"
mkdir -p "$out"

# XcodeGen resolves the paths of a spec from its directory, so it has to be in App/.
spec=App/ad-hoc.yml
trap 'rm -f "$spec"' EXIT
signing() {
  cat <<EOF
  $1:
    settings:
      base:
        PRODUCT_BUNDLE_IDENTIFIER: "$2"
        DEVELOPMENT_TEAM: "$AD_HOC_TEAM_ID"
        CODE_SIGN_STYLE: Manual
        CODE_SIGN_IDENTITY: Apple Distribution
        PROVISIONING_PROFILE_SPECIFIER: "$3"
EOF
}
{
  echo "include: project.yml"
  echo "targets:"
  signing JustAnotherGymApp "$AD_HOC_BUNDLE_ID" "$AD_HOC_APP_PROFILE"
  signing RestTimerLiveActivityExtension "$AD_HOC_BUNDLE_ID.RestTimerLiveActivity" "$AD_HOC_LIVE_ACTIVITY_PROFILE"
} > "$spec"

xcodegen generate --spec "$spec"
xcodebuild \
  -project App/JustAnotherGymApp.xcodeproj \
  -scheme JustAnotherGymApp \
  -configuration Release \
  -destination 'generic/platform=iOS' \
  -archivePath "$out/JustAnotherGymApp.xcarchive" \
  "MARKETING_VERSION=$version" \
  "APP_DISPLAY_VERSION=$display_version" \
  "CURRENT_PROJECT_VERSION=$build" \
  archive

plist='<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">'

cat > "$out/ExportOptions.plist" <<EOF
$plist
<dict>
  <key>method</key><string>release-testing</string>
  <key>teamID</key><string>$AD_HOC_TEAM_ID</string>
  <key>signingStyle</key><string>manual</string>
  <key>signingCertificate</key><string>Apple Distribution</string>
  <key>provisioningProfiles</key>
  <dict>
    <key>$AD_HOC_BUNDLE_ID</key><string>$AD_HOC_APP_PROFILE</string>
    <key>$AD_HOC_BUNDLE_ID.RestTimerLiveActivity</key><string>$AD_HOC_LIVE_ACTIVITY_PROFILE</string>
  </dict>
</dict>
</plist>
EOF
xcodebuild -exportArchive \
  -archivePath "$out/JustAnotherGymApp.xcarchive" \
  -exportOptionsPlist "$out/ExportOptions.plist" \
  -exportPath "$out/export"

# The version in the name keeps a cached older file from being installed.
ipa="JustAnotherGymApp-$display_version-$build.ipa"
mv "$out/export/JustAnotherGymApp.ipa" "$out/$ipa"

cat > "$out/manifest.plist" <<EOF
$plist
<dict>
  <key>items</key>
  <array>
    <dict>
      <key>assets</key>
      <array>
        <dict>
          <key>kind</key><string>software-package</string>
          <key>url</key><string>${AD_HOC_URL%/}/$ipa</string>
        </dict>
      </array>
      <key>metadata</key>
      <dict>
        <key>bundle-identifier</key><string>$AD_HOC_BUNDLE_ID</string>
        <key>bundle-version</key><string>$version</string>
        <key>kind</key><string>software</string>
        <key>title</key><string>JAGA</string>
      </dict>
    </dict>
  </array>
</dict>
</plist>
EOF

rm -rf "$out/export" "$out/ExportOptions.plist"
echo "Upload $out/$ipa and $out/manifest.plist to ${AD_HOC_URL%/}/, then open on the iPhone:"
echo "itms-services://?action=download-manifest&url=${AD_HOC_URL%/}/manifest.plist"
