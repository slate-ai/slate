# Release Guide for Slate Contributors

This guide explains how to create releases for Slate that work with our GitHub-based automatic update system.

## Overview

Slate uses GitHub Releases for automatic updates. When you create a release with the proper assets and format, the app will automatically detect and offer updates to users.

## Prerequisites

- Xcode 15.2+ with macOS 15.0+ deployment target
- Valid Apple Developer account (for code signing)
- Admin access to the repository

## Creating a Release

### 1. Prepare the Build

```bash
# Clean previous builds
xcodebuild clean -scheme Slate -configuration Release

# Build and archive the app
xcodebuild -scheme Slate -configuration Release archive \
    -archivePath "./build/slate.xcarchive" \
    -destination "generic/platform=macOS"
```

### 2. Export the App

Create an export options plist file (`export-options.plist`):

```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>method</key>
    <string>mac-application</string>
    <key>teamID</key>
    <string>YOUR_TEAM_ID</string>
    <key>signingStyle</key>
    <string>automatic</string>
    <key>destination</key>
    <string>export</string>
</dict>
</plist>
```

Export the archive:

```bash
# Export the signed app
xcodebuild -exportArchive \
    -archivePath "./build/slate.xcarchive" \
    -exportPath "./build/export" \
    -exportOptionsPlist "./export-options.plist"
```

### 3. Create Release Assets

You need to create two files for each release:

#### Create ZIP file (for automatic updates)
```bash
cd build/export
zip -r "slate-${VERSION}.zip" Slate.app/
```

#### Create DMG file (for manual downloads)
```bash
# Method 1: Using create-dmg (recommended)
# Install: brew install create-dmg
create-dmg \
    --volname "Slate ${VERSION}" \
    --volicon "Slate.app/Contents/Resources/AppIcon.icns" \
    --window-pos 200 120 \
    --window-size 800 450 \
    --icon-size 100 \
    --icon "Slate.app" 200 190 \
    --hide-extension "Slate.app" \
    --app-drop-link 600 185 \
    "slate-${VERSION}.dmg" \
    "Slate.app"

# Method 2: Manual DMG creation
hdiutil create -size 200m -fs HFS+ -volname "Slate ${VERSION}" slate-temp.dmg
hdiutil attach slate-temp.dmg -mountpoint /Volumes/slate-temp
cp -R Slate.app /Volumes/slate-temp/
hdiutil detach /Volumes/slate-temp
hdiutil convert slate-temp.dmg -format UDZO -o "slate-${VERSION}.dmg"
rm slate-temp.dmg
```

### 4. Update Version Information

Before creating the release, ensure your app version is updated:

**In `slate/Info.plist`:**
```xml
<key>CFBundleShortVersionString</key>
<string>1.0.4</string>
<key>CFBundleVersion</key>
<string>1.0.4</string>
```

**Commit the version change:**
```bash
git add slate/Info.plist
git commit -m "Bump version to ${VERSION}"
git push origin main
```

### 5. Create GitHub Release

#### Via GitHub CLI (recommended)
```bash
# Install GitHub CLI: brew install gh
# Authenticate: gh auth login

# Create the release
gh release create "v${VERSION}" \
    "slate-${VERSION}.zip" \
    "slate-${VERSION}.dmg" \
    --title "Slate v${VERSION}" \
    --notes-file RELEASE_NOTES.md \
    --latest
```

#### Via GitHub Web Interface
1. Go to [Releases](https://github.com/Slate-AI/slate-app/releases)
2. Click **"Create a new release"**
3. Fill in the details:
   - **Tag version**: `v1.0.4` (must include 'v' prefix)
   - **Release title**: `Slate v1.0.4`
   - **Description**: See release notes format below
4. **Upload files**:
   - `slate-1.0.4.zip`
   - `slate-1.0.4.dmg`
5. Click **"Publish release"**

## Release Notes Format

Your release notes should follow this format for proper system requirement parsing:

```markdown
## What's New in v1.0.4

### ✨ New Features
- Added dark mode toggle in settings
- Improved AI chat performance
- New keyboard shortcuts for tab management

### 🐛 Bug Fixes
- Fixed crash when opening multiple tabs
- Resolved memory leak in web view
- Fixed update check notifications

### 🔧 Improvements
- Faster app startup time
- Better error handling for network requests
- Updated dependencies

## System Requirements

Requires macOS 15.0 or later

## Installation

Download the DMG file, drag Slate to your Applications folder, and launch!

For automatic updates, the app will notify you when new versions are available.
```

## Important Notes

### File Naming Convention
- ZIP file: `slate-{version}.zip` (e.g., `slate-1.0.4.zip`)
- DMG file: `slate-{version}.dmg` (e.g., `slate-1.0.4.dmg`)

The update system automatically detects these patterns.

### System Requirements
Include system requirements in your release notes using one of these formats:
- `Requires macOS 15.0 or later`
- `Minimum macOS: 15.0`
- `macOS 15.0+`

The app will automatically parse and enforce these requirements.

### Version Tags
- Always use `v` prefix for tags (e.g., `v1.0.4`)
- Use semantic versioning (MAJOR.MINOR.PATCH)
- Keep the tag consistent with `CFBundleShortVersionString`

## Testing the Release

After creating a release, verify it works:

```bash
# Test the GitHub API endpoint
curl "https://api.github.com/repos/Slate-AI/slate-app/releases/latest" | jq '.'

# Verify the response contains:
# - Correct version number
# - Both .zip and .dmg download URLs
# - Proper release notes
```

## Troubleshooting

### Common Issues

**Build fails with signing errors:**
- Ensure you have a valid Apple Developer account
- Check that your signing certificate is valid
- Update your provisioning profiles

**DMG creation fails:**
- Install create-dmg: `brew install create-dmg`
- Ensure you have enough disk space
- Check file permissions on the built app

**Update system doesn't detect release:**
- Verify the tag starts with 'v' (e.g., `v1.0.4`)
- Ensure both .zip and .dmg files are uploaded
- Check that the version in Info.plist matches the tag

**GitHub API rate limit:**
- The app uses authenticated requests to avoid rate limits
- For testing, wait a few minutes between API calls

## Security Notes

- All releases should be signed with a valid Apple Developer certificate
- DMG files should be notarized for macOS Gatekeeper compatibility
- Never include sensitive information in release notes or assets
- Verify checksums of uploaded files match your built binaries

## Automation (Future)

Consider setting up GitHub Actions to automate the release process:
- Automated building and signing
- Asset creation (ZIP/DMG)
- Release creation with proper formatting
- Automatic version bumping

See the `.github/workflows/` directory for example automation scripts.

## Getting Help

- **Issues with builds**: Check Xcode build logs and ensure all dependencies are resolved
- **Signing problems**: Verify your Apple Developer account and certificates
- **Release questions**: Open an issue or ask in discussions
- **Update system bugs**: Check the UpdatesController.swift logs for debugging info

## Configuration

The update system can be configured in `slate/Config.plist`:

```xml
<key>Updates</key>
<dict>
    <key>GitHubRepo</key>
    <string>Slate-AI/slate-app</string>
</dict>
```

Change the `GitHubRepo` value if the repository moves or forks.