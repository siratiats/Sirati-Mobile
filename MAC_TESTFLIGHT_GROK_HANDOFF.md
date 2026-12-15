# Siratie iOS — Mac M3 TestFlight Build & Publish Handoff (for Grok)

> **Purpose:** Give this file to Grok on the Mac M3 (8 GB RAM) to build, sign, and upload **Siratie** (`com.sirati.sirati`) directly to **App Store Connect / TestFlight** using an App Store Connect API `.p8` key — **without needing an Apple ID logged into Xcode**.

---

## 1. Project & App Store Facts

| Field | Value |
|---|---|
| **GitHub Repo** | `https://github.com/siratiats/Sirati-Mobile.git` (branch: `main`) |
| **App Name** | Siratie |
| **Bundle ID** | `com.sirati.sirati` |
| **Apple App ID** | `6800760606` |
| **Apple Team ID** | `2P83799SYD` |
| **Apple Account Type** | **Individual** — non-holder Admin accounts do not have `Access to Certificates, Identifiers & Profiles` in Xcode UI; sign & upload via **App Store Connect Team API Key (`.p8`)** with `xcodebuild -allowProvisioningUpdates -authenticationKeyPath ...`. |
| **Flutter Version** | `3.44.8` (pinned; matches `pubspec.lock`) |
| **Production API** | `https://siratie.com/api` |
| **Last Shipped Build** | `1.1.0` Build `139` -> **next build number must be `140` or higher** |
| **Mac Specs** | Apple Silicon **M3, 8 GB RAM** (use `-j 2` for tests; close heavy browsers during `xcodebuild archive`) |

---

## 2. Place the `.p8` Key on the Mac (Never Commit `.p8` to Git)

1. In **App Store Connect -> Users and Access -> Integrations -> App Store Connect API -> Team Keys**, note the **Issuer ID** and **Key ID** of the active **Admin** Team Key (e.g., `Codemagic Sirati CI`).
2. Transfer that `.p8` file privately to the Mac (AirDrop / iCloud / USB) and place it at:
   ```bash
   mkdir -p ~/.appstoreconnect/private_keys
   chmod 700 ~/.appstoreconnect/private_keys
   cp /path/to/AuthKey_<KEY_ID>.p8 ~/.appstoreconnect/private_keys/AuthKey_<KEY_ID>.p8
   chmod 600 ~/.appstoreconnect/private_keys/AuthKey_<KEY_ID>.p8
   ```

---

## 3. Copy-Paste Prompt for Grok on the Mac M3

```text
You are on my Mac M3 (8 GB RAM). Help me build and publish the Flutter iOS app "Siratie" (com.sirati.sirati, Apple Team ID 2P83799SYD) to TestFlight using my App Store Connect API .p8 key — WITHOUT requiring an Apple ID login in Xcode (the Apple Developer account is Individual, so Xcode UI signing for non-holder Admin accounts is blocked by Apple; we must use xcodebuild with -allowProvisioningUpdates and -authenticationKeyPath).

Follow these exact steps and stop to report any error clearly:

### Step 1: Sync the repo cleanly (no hooks)
rm -rf .agents .codex .cursor .muse .github/hooks
git fetch origin && git pull origin main

### Step 2: Verify environment
- Confirm Xcode CLI tools (`xcodebuild -version`), Flutter (`flutter --version`, expected 3.44.8), and CocoaPods (`pod --version`).
- Confirm `ios/Runner/GoogleService-Info.plist` exists and `plutil -lint ios/Runner/PrivacyInfo.xcprivacy` passes.
- Ask me for these 4 values if not already exported in the shell:
  1. `ASC_KEY_ID` (10-char Key ID matching `~/.appstoreconnect/private_keys/AuthKey_<KEY_ID>.p8`)
  2. `ASC_ISSUER_ID` (UUID from App Store Connect -> Integrations -> App Store Connect API)
  3. `REVENUECAT_IOS_KEY` (starts with `appl_...`)
  4. `SENTRY_DSN` (optional; leave empty if not set)
- Verify `~/.appstoreconnect/private_keys/AuthKey_${ASC_KEY_ID}.p8` exists and has `chmod 600`.

### Step 3: Install Flutter packages, localization, and CocoaPods
flutter pub get
flutter gen-l10n
(cd ios && pod install --deployment)
flutter analyze

### Step 4: Build Flutter iOS release artifacts (no-codesign first)
Set `BUILD_NUM=140` (must be > 139) and `APP_VERSION=$(grep '^version:' pubspec.yaml | awk '{print $2}' | cut -d+ -f1)`:

flutter build ios --release --no-codesign \
  --build-number="$BUILD_NUM" \
  --dart-define=FLAVOR=prod \
  --dart-define=SIRATI_API_BASE_URL="https://siratie.com/api" \
  --dart-define=SIRATI_APP_VERSION="$APP_VERSION" \
  --dart-define=REVENUECAT_IOS_KEY="$REVENUECAT_IOS_KEY" \
  --dart-define=SIRATI_GOOGLE_SIGN_IN=true \
  --dart-define=SIRATI_APPLE_SIGN_IN=true \
  --dart-define=SENTRY_DSN="${SENTRY_DSN:-}" \
  --dart-define=SENTRY_ENVIRONMENT=production \
  --dart-define=SENTRY_RELEASE="sirati@${APP_VERSION}+${BUILD_NUM}"

### Step 5: Create ExportOptions.plist (temporary, outside git)
cat <<'EOF' > /tmp/SiratiExportOptions.plist
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>method</key>
  <string>app-store-connect</string>
  <key>teamID</key>
  <string>2P83799SYD</string>
  <key>signingStyle</key>
  <string>automatic</string>
  <key>uploadSymbols</key>
  <true/>
</dict>
</plist>
EOF

### Step 6: Archive & Export .ipa using the .p8 App Store Connect API Key (NO Xcode login needed)
ASC_KEY_PATH="$HOME/.appstoreconnect/private_keys/AuthKey_${ASC_KEY_ID}.p8"

xcodebuild -workspace ios/Runner.xcworkspace \
  -scheme Runner \
  -configuration Release \
  -sdk iphoneos \
  -archivePath build/ios/archive/Runner.xcarchive \
  archive \
  -allowProvisioningUpdates \
  -authenticationKeyPath "$ASC_KEY_PATH" \
  -authenticationKeyID "$ASC_KEY_ID" \
  -authenticationKeyIssuerID "$ASC_ISSUER_ID"

xcodebuild -exportArchive \
  -archivePath build/ios/archive/Runner.xcarchive \
  -exportPath build/ios/ipa \
  -exportOptionsPlist /tmp/SiratiExportOptions.plist \
  -allowProvisioningUpdates \
  -authenticationKeyPath "$ASC_KEY_PATH" \
  -authenticationKeyID "$ASC_KEY_ID" \
  -authenticationKeyIssuerID "$ASC_ISSUER_ID"

### Step 7: Upload .ipa to TestFlight
IPA_PATH=$(ls build/ios/ipa/*.ipa | head -n 1)
xcrun altool --upload-app \
  -f "$IPA_PATH" \
  -t ios \
  --apiKey "$ASC_KEY_ID" \
  --apiIssuer "$ASC_ISSUER_ID"

### Step 8: Cleanup & Report
rm -f /tmp/SiratiExportOptions.plist
Never commit any .p8 file, ExportOptions.plist, or secrets to Git. Report the uploaded version, build number, and altool output.
```

---

## 4. Troubleshooting Notes
- **If `xcodebuild archive` reports no valid Distribution Certificate:** Confirm the `.p8` key is a **Team Key** with **Admin** role (created by the Account Holder, e.g., `Codemagic Sirati CI`), not an Individual key.
- **If `xcrun altool` cannot find the key:** Confirm the exact path is `~/.appstoreconnect/private_keys/AuthKey_<ASC_KEY_ID>.p8`.
- **8 GB RAM tip:** Quit Chrome and Simulators before Step 6 (`xcodebuild archive`).
