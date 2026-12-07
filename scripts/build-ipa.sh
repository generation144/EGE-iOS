#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."
distribution="${IPA_DISTRIBUTION:-unsigned}"
output="$PWD/build/ipa"
mkdir -p "$output"
scratch="$(mktemp -d)"
keychain=""
installed_profile=""
legacy_profile=""
cleanup() {
  if [[ -n "$legacy_profile" ]]; then rm -f "$legacy_profile"; fi
  if [[ -n "$installed_profile" ]]; then rm -f "$installed_profile"; fi
  if [[ -n "$keychain" ]]; then security delete-keychain "$keychain" || true; fi
  rm -rf "$scratch"
}
trap cleanup EXIT

common=(-project EGE.xcodeproj -scheme EGE -configuration Release
        -sdk iphoneos -destination 'generic/platform=iOS'
        -derivedDataPath "$scratch/DerivedData")

case "$distribution" in
  unsigned)
    xcodebuild "${common[@]}" CODE_SIGNING_ALLOWED=NO build
    mkdir "$scratch/Payload"
    cp -R "$scratch/DerivedData/Build/Products/Release-iphoneos/EGE.app" "$scratch/Payload/"
    (cd "$scratch" && /usr/bin/zip -qr "EGE-unsigned.ipa" Payload)
    result="$output/EGE-unsigned.ipa"
    mv "$scratch/EGE-unsigned.ipa" "$result"
    ;;
  development|ad-hoc)
    : "${IOS_SIGNING_P12_BASE64:?Missing IOS_SIGNING_P12_BASE64}"
    : "${IOS_SIGNING_P12_PASSWORD:?Missing IOS_SIGNING_P12_PASSWORD}"
    : "${IOS_PROFILE_BASE64:?Missing IOS_PROFILE_BASE64}"

    printf '%s' "$IOS_SIGNING_P12_BASE64" | /usr/bin/base64 -D > "$scratch/Certificate.p12"
    printf '%s' "$IOS_PROFILE_BASE64" | /usr/bin/base64 -D > "$scratch/Profile.mobileprovision"
    security cms -D -i "$scratch/Profile.mobileprovision" > "$scratch/Profile.plist"
    plist="/usr/libexec/PlistBuddy"
    get_profile() { "$plist" -c "Print $1" "$scratch/Profile.plist"; }

    team="$(get_profile ':TeamIdentifier:0')"
    uuid="$(get_profile ':UUID')"
    profile_app="$(get_profile ':Entitlements:application-identifier')"
    bundle_id="${profile_app#*.}"
    if [[ "$bundle_id" == "$profile_app" || "$bundle_id" == *'*'* || "$bundle_id" != *.* ]]; then
      echo "::error::Use a provisioning profile for an explicit app identifier."
      exit 1
    fi
    if ! get_profile ':ProvisionedDevices:0' >/dev/null 2>&1; then
      echo "::error::The provisioning profile must include eligible iPhones."
      exit 1
    fi

    debug_profile="$(get_profile ':Entitlements:get-task-allow')"
    if [[ "$distribution" == development && "$debug_profile" == true ]]; then
      identity="Apple Development"
      method="debugging"
    elif [[ "$distribution" == ad-hoc && "$debug_profile" == false ]]; then
      identity="Apple Distribution"
      method="release-testing"
    else
      echo "::error::The provisioning profile does not match the selected distribution."
      exit 1
    fi

    keychain="$scratch/signing.keychain-db"
    keychain_password="$(openssl rand -hex 24)"
    security create-keychain -p "$keychain_password" "$keychain"
    security set-keychain-settings -lut 3600 "$keychain"
    security unlock-keychain -p "$keychain_password" "$keychain"
    security import "$scratch/Certificate.p12" -k "$keychain" -P "$IOS_SIGNING_P12_PASSWORD" -T /usr/bin/codesign
    security set-key-partition-list -S apple-tool:,apple: -s -k "$keychain_password" "$keychain" >/dev/null
    security list-keychains -d user -s "$keychain" "$HOME/Library/Keychains/login.keychain-db"

    # Xcode 16 uses the first directory. The second keeps the profile available to older tools.
    xcode_profile_dir="$HOME/Library/Developer/Xcode/UserData/Provisioning Profiles"
    legacy_profile_dir="$HOME/Library/MobileDevice/Provisioning Profiles"
    mkdir -p "$xcode_profile_dir" "$legacy_profile_dir"
    installed_profile="$xcode_profile_dir/$uuid.mobileprovision"
    cp "$scratch/Profile.mobileprovision" "$installed_profile"
    ln -s "$installed_profile" "$legacy_profile_dir/$uuid.mobileprovision"
    legacy_profile="$legacy_profile_dir/$uuid.mobileprovision"

    xcodebuild "${common[@]}" -archivePath "$scratch/EGE.xcarchive" \
      CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM="$team" PROVISIONING_PROFILE_SPECIFIER="$uuid" \
      CODE_SIGN_IDENTITY="$identity" PRODUCT_BUNDLE_IDENTIFIER="$bundle_id" archive

    python3 - "$scratch/ExportOptions.plist" "$method" "$team" "$bundle_id" "$uuid" "$identity" <<'PYTHON'
import plistlib
import sys

path, method, team, bundle_id, profile, identity = sys.argv[1:]
with open(path, "wb") as file:
    plistlib.dump({
        "method": method,
        "destination": "export",
        "teamID": team,
        "signingStyle": "manual",
        "signingCertificate": identity,
        "provisioningProfiles": {bundle_id: profile},
    }, file)
PYTHON

    xcodebuild -exportArchive -archivePath "$scratch/EGE.xcarchive" \
      -exportPath "$scratch/export" -exportOptionsPlist "$scratch/ExportOptions.plist"
    shopt -s nullglob
    packages=("$scratch"/export/*.ipa)
    if [[ ${#packages[@]} -ne 1 ]]; then
      echo "::error::Expected exactly one exported IPA."
      exit 1
    fi
    result="$output/EGE-$distribution.ipa"
    cp "${packages[0]}" "$result"
    ;;
  *)
    echo "::error::Unsupported distribution: $distribution"
    exit 1
    ;;
esac

unzip -tq "$result"
unzip -p "$result" Payload/EGE.app/Info.plist > "$scratch/result.plist"
/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$scratch/result.plist"
if [[ "$distribution" != unsigned ]]; then
  unzip -oq "$result" -d "$scratch/verify"
  codesign --verify --deep --strict "$scratch/verify/Payload/EGE.app"
fi
