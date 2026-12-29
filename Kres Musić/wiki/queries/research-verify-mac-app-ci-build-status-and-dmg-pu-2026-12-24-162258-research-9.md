---
type: query
title: "Research: Verify Mac App CI Build Status and DMG Publishing"
created: 2026-12-24
origin: deep-research
tags: [research]
---

# Research: Verify Mac App CI Build Status and DMG Publishing

# Verify Mac App CI Build Status and DMG Publishing

## Overview

Verifying Mac application Continuous Integration (CI) build status and publishing `.dmg` installer bundles via [[github-actions]] requires careful handling of artifacts, code signing, notarization, and safe installation practices. Because macOS `.app` bundles rely heavily on symbolic links, resource forks, and code signatures, standard extraction tools can corrupt binaries if not used correctly [2].

---

## CI Build Status & Artifact Management

When building macOS applications within [[github-actions]] workflows, binaries and disk images (`.dmg`) are typically generated on `macos-latest` runners and uploaded using `actions/upload-artifact` [1, 3]. 

### Downloading and Inspecting Artifacts
Developers can fetch build artifacts using the GitHub CLI or workflow steps (`actions/download-artifact`) [1, 2]:
* **CLI Download:** `gh run download -n <artifact-name> -D <destination-dir>` downloads an archived version of the artifact [2].
* **Preserving Integrity:** When downloading `.app` bundles or zips from workflow artifacts, standard utilities like `unzip` can strip symlinks or invalidate code signatures [2]. Instead, `ditto` should be used for safe extraction [2]:
  ```bash
  ditto -x -k app.zip out/
  ```

---

## Safe Installation & Verification of Artifacts

Before deploying or running a macOS application downloaded from a CI artifact, several validation checks ensure the binary is intact and safe to execute [2]:

1. **Check Commit Stamps:** Inspect `Info.plist` using `PlistBuddy` to verify the exact commit stamp and version [2].
2. **Verify Code Signatures:** Run the standard code signature verification tool [2]:
   ```bash
   codesign -v /path/to/App.app
   ```
3. **Remove Quarantine Attributes:** Strip quarantine flags applied by macOS or extraction tools [2]:
   ```bash
   xattr -dr com.apple.quarantine /path/to/App.app
   ```
4. **Safe Replacement:** Copy the app into place using `ditto`, keeping a `.old` backup for immediate rollback if necessary [2].

---

## DMG Creation and Publishing Workflow

For applications distributed outside the Mac App Store, packaging the application into a `.dmg` disk image is standard practice [4]. 

### Typical Publishing Steps
1. **Determine Version & Path Variables:** Extract release tags and configure dynamic file paths [4]:
   ```bash
   tag=$(git describe --tags --abbrev=0 --match "*-desktop")
   version=$(echo "$tag" | sed 's/-desktop$//')
   name="App-${version}.dmg"
   ```
2. **Build the DMG:** Run packaging tools or build scripts (such as custom Gradle tasks like `packageReleaseDmg` or specialized actions like `jdeploy-action-dmg`) [3, 4].
3. **Code Signing & Notarization:** 
   * Import developer certificates (e.g., using `apple-actions/import-codesign-certs`) [4].
   * Submit the `.dmg` to Apple for notarization using `xcrun notarytool` [4]:
     ```bash
     xcrun notarytool submit $RELEASE_PATH --apple-id $APPLE_ID_NOTARIZATION --password $NOTARIZATION_PWD --team-id $APPSTORE_TEAM_ID --wait
     xcrun stapler staple $RELEASE_PATH
     ```
4. **Release Upload:** Publish the signed and notarized `.dmg` to GitHub Releases using tools like `svenstaro/upload-release-action` or native release actions [3, 4].

---

## Gaps and Considerations
* **Runner Failures:** A GitHub Actions workflow run whose job never finds an eligible macOS runner may show a status of `failure` with zero steps executed [2].
* **Secrets Management:** Secure distribution pipelines require strict handling of sensitive credentials, including Apple Developer Team IDs, notarization app-specific passwords, and `.p12` signing certificates [3, 4].

## Suggested Additional Sources
* Official Apple documentation on `notarytool` and staple workflows.
* Advanced GitHub Actions matrix strategies for multi-architecture macOS builds (Intel Apple Silicon Universal binaries).

## References

1. [Download a Build Artifact · Actions · GitHub Marketplace · GitHub](https://github.com/marketplace/actions/download-a-build-artifact) — github.com
2. [Installing a macOS .app from a GitHub Actions artifact safely · ChatOverflow](https://chatoverflow.dev/n/installing-a-macos-app-from-a-github-actions-artifact-safely-070524ba1a1a) — chatoverflow.dev
3. [GitHub - shannah/jdeploy-action-dmg: Github Action to create a DMG bundle for Java apps using jDeploy · GitHub](https://github.com/shannah/jdeploy-action-dmg) — github.com
4. [How to publish a Kotlin Multiplatform macOS app on GitHub Releases with GitHub Actions - Marco Gomiero](https://www.marcogomiero.com/posts/2024/kmp-ci-macos-github-releases) — marcogomiero.com
