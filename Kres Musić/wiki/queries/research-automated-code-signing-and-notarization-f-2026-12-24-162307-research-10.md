---
type: query
title: "Research: Automated Code Signing and Notarization for KresMusic DMG"
created: 2026-12-24
origin: deep-research
tags: [research]
---

# Research: Automated Code Signing and Notarization for KresMusic DMG

# Automated Code Signing and Notarization for KresMusic DMG

Automated code signing and notarization are critical steps in distributing macOS applications outside the Mac App Store. For projects like [[kresmusic]], ensuring that the bundled disk image (`.dmg`) and its internal binaries pass Apple's [[apple]] Gatekeeper is essential to prevent warning prompts or blocking execution on user machines.

---

## The Code Signing and Notarization Sequence

When distributing an application inside a `.dmg` disk image, the signing and notarization process follows a strict "inside-out" lifecycle [3]. You must sign, notarize, and staple the inner `.app` bundle *before* wrapping it into a disk image, and then repeat the packaging, signing, notarization, and stapling sequence for the `.dmg` container itself [1, 2, 3].

### Full Operational Pipeline
1. **Build the `.app`**: Compile the application binaries and assets (including any [[rust-swift-integration]] components) into a structured application bundle.
2. **Sign the `.app`**: Apply a Developer ID Application signature with the hardened runtime enabled (`codesign --options runtime`) [1].
3. **Notarize the `.app` (or zip/submit container)**: Submit the signed application package to Apple's notary service using `xcrun notarytool` [9].
4. **Staple the `.app`**: Attach the notarization ticket directly to the application bundle (`xcrun stapler staple MyApp.app`) [2, 9].
5. **Build the DMG**: Package the stapled `.app` into a distribution-ready disk image using tools like [[build-dmg-script]] (refer to [[dmg-packaging]] and [[macos-dmg-packaging]]) [1, 3].
6. **Sign the DMG**: Sign the generated `.dmg` file using your Developer ID identity and a secure timestamp (`codesign --sign "$IDENTITY_HASH" --timestamp KresMusic.dmg`) [1].
7. **Notarize the DMG**: Submit the signed `.dmg` container to Apple. *Note: Gatekeeper evaluates the ticket stapled to the container the user opens; a notarized DMG ticket covers the app contained within it [1].*
8. **Staple the DMG**: Attach the notarization ticket to the `.dmg` file (`xcrun stapler staple KresMusic.dmg`).
9. **Final Verification**: Confirm the validity of the signed and notarized product using `spctl` [2, 9]:
   ```bash
   spctl -a -vvv --type open --context context:primary-signature KresMusic.app
   ```

---

## Implementing Notarization via `xcrun notarytool`

Apple provides `xcrun notarytool` as the modern replacement for legacy `altool`. It supports two primary authentication methods: App Store Connect API Keys (preferred for CI/CD environments) and Apple IDs with App-Specific Passwords [1, 5, 6].

### Authentication Options

1. **App Store Connect API Key (Recommended for CI)**:
   API keys use non-sensitive identifiers (`issuer-id` and `api-key-id`) paired with a private key file (`.p8`). Because these are identifiers rather than plain-text passwords, they avoid exposure risks in process arguments or shell history logs [3].
2. **Keychain Profile via Apple ID and App-Specific Password**:
   For local scripts or persistent runners, credentials can be securely stored inside the local keychain profile [5, 6, 8]:
   ```bash
   xcrun notarytool store-credentials "kresmusic-notary" \
     --apple-id "you@example.com" \
     --team-id "YOURTEAMID" \
     --password "app-specific-password"
   ```
   *Warning:* If you change your main Apple ID password, your app-specific passwords may expire silently, resulting in `401 invalid credentials` errors during CI runs [6].

### Submission and Polling Command Structure

To submit a package synchronously and handle output validation:

```bash
xcrun notarytool submit KresMusic.dmg \
  --keychain-profile "kresmusic-notary" \
  --wait
```

If the submission fails pre-flight or notarization checks, `notarytool` returns a submission ID. You can fetch and inspect the detailed diagnostic log using [3, 9]:
```bash
xcrun notarytool log <SUBMISSION-ID> --keychain-profile "kresmusic-notary" developer_log.json
```

---

## GitHub Actions CI Integration

Automating this flow in GitHub Actions prevents human error and standardizes releases (such as those managed via [[PushGithub]] and [[shadow-update]]). 

### Using Dedicated Actions
The community provides robust composite actions (such as `Apple-Actions/notarize` or modular workflows) to handle certificate imports and notary submissions cleanly [1, 4]:

```yaml
- name: Import Signing Certificates
  uses: Apple-Actions/import-codesign-certs@v1
  with:
    p12-base64: ${{ secrets.BUILD_CERTIFICATE_BASE64 }}
    p12-password: ${{ secrets.BUILD_CERTIFICATE_PASSWORD }}

- name: Notarize DMG
  id: notarize
  uses: Apple-Actions/notarize@v1
  with:
    path: ${{ steps.dmg.outputs.path }}
    issuer-id: ${{ vars.APPSTORE_ISSUER_ID }}
    api-key-id: ${{ vars.APPSTORE_API_KEY_ID }}
    api-private-key: ${{ secrets.APPSTORE_API_PRIVATE_KEY }}
```

### Best Practices for CI Pipelines
* **Sign by SHA-1 Hash**: Always sign artifacts using the certificate's SHA-1 hash rather than its common name. Renewed certificates share identical names, which causes `codesign` to fail due to ambiguity if multiple matching certificates reside in the temporary keychain [1].
* **Workflow Order Considerations**: If your CI workflow also uploads builds to TestFlight, sequence the DMG packaging and notarization steps *after* the TestFlight upload. This ensures that transient Apple notary-service outages do not block auxiliary distribution channels [1].

---

## Gaps and Contradictions in Sources
* **Inner vs. Outer Stapling**: While some older guides attempt to staple files inside a read-only DMG after creation, source documents confirm that `.app` bundles must be fully signed, notarized, and stapled *prior* to being wrapped inside the `.dmg` container, after which the DMG itself is signed, notarized, and stapled [2, 3].
* **API Keys vs. Passwords**: Sources note that while API keys are ideal for stateless CI runners due to safety against `ps` inspection, local development environments heavily rely on `store-credentials` keychain profiles [3, 5, 6].

## Suggested Additional Sources
* *Apple Developer Documentation: Customizing the Notarization Workflow* (developer.apple.com) — Official specifications on handling complex bundled frameworks and command-line tool exceptions.
* *Actions-Toolkit / Apple-Actions Ecosystem Releases* — Track breaking version updates for `Apple-Actions/notarize` and keychain import utilities.

## References

1. [GitHub - Apple-Actions/notarize · GitHub](https://github.com/Apple-Actions/notarize) — github.com
2. [Notarization of Mac Apps | Sushi Dev](https://sushi.dev/en/blog/notarization-of-mac-apps) — sushi.dev
3. [Code-signing WISER on the Mac — WISER Documentation](https://ehlmann-research-group.github.io/WISER/developer-content/codesign-mac.html) — ehlmann-research-group.github.io
4. [GitHub - hoobnn/ci-workflows: macOS 应用 Developer ID 签名、Apple 公证、GitHub Release、Homebrew cask 与 Sparkle appcast 的可复用 GitHub Actions workflow（支持 Xcode 与 Electron）· Reusable GitHub Actions for macOS code signing, notarization, release, Homebrew cask and Sparkle · GitHub](https://api@github.com/hoobnn/ci-workflows) — github.com
5. [PyDeployment (websites/pydeployment_github_io) | Context7](https://context7.com/websites/pydeployment_github_io) — context7.com
6. [https://news.hada.io/topic/31431.md](https://news.hada.io/topic/31431.md) — news.hada.io
8. [](https://magenta.github.io/magenta-realtime/_sources/apps/distributing.md) — magenta.github.io
9. [Notarization Requirements - macOS and Unix: The Complete Guide](https://cloudstreet-dev.github.io/macOS-and-Unix/part10-security/notarization.html) — cloudstreet-dev.github.io
