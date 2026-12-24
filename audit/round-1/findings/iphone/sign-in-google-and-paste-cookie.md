# iPhone, Round 1: Sign-in (Google and Paste Cookie)

Device: iPhone 18 Pro simulator, iOS 27.3 (216BDFA8-020A-417F-9678-2951915166AF). Build `r1.app`. Signed out.
Nothing was typed and nothing was submitted. Reached from Home > Sign In.
Frames are points (tap px / 1.794). Source paths are under `Sources/KresUI/`. `Sheet` means `Shared/Settings/YouTubeLoginSheet.swift`.
Screenshots are in `audit/round-1/screenshots/iphone/sign-in-google-and-paste-cookie/`.

**Result: FAIL** (lowest score 2)

## Scores

| Item | Score | Evidence |
|---|---|---|
| Theme | 3 | Three near-black fills stacked around the web view; black `.roundedBorder` field beside a `#161619` one |
| Layout | 3 | Side margins of 16 and 20 pt against gutter 24; segmented control stops at 296 pt, content runs to 382 pt |
| Hierarchy | 3 | "Sign in" said up to three times; Cookie tab has two controls that go back to Google |
| Type | 2 | Subtitle and both bottom buttons truncate at the largest text size |
| Consistency | 3 | Cancel on the trailing edge; two field styles |
| Feedback | 3 | Web view is a blank grey block while it loads; Refresh shows no progress |
| Accessibility | 2 | Truncated primary action; text size capped at AX1; field edges 1.09:1, unchanged by Increase Contrast |
| Motion | 4 | System sheet and segmented control only; no custom motion. Frame rate: needs device check |
| Apple design | 3 | Standard sheet and segmented control, but Cancel placement and no loading indicator |

## Controls used

| Control | Result |
|---|---|
| Home > Sign In | Sheet opens at full height, Google tab selected |
| Segment "Paste Cookie" | Cookie form shows, Refresh button leaves |
| Segment "Google Sign-In" | Google page loads again from the start (BUG-B) |
| Refresh | No spinner or blank seen in about 2 s of captures; page looked the same |
| Cookie Header field (focus only) | Keyboard and "Done" appear |
| Done | Keyboard closes |
| AuthUser field (focus only) | Number pad, no close button (BUG-A) |
| Tap on empty area with number pad up | Nothing |
| Drag down on the form with number pad up | Keyboard closes |
| Scroll the form at largest text | Bottom buttons reachable, still truncated |
| Back to Google Sign-In | Switches tab; blank block, then a fresh Google page |
| Cancel | Sheet closes, Home returns |
| Swipe down on the header | Sheet closes |

Not executed:
- "Paste": it puts clipboard text into the cookie field.
- "Sign In with a Cookie": submits. Seen disabled only.
- Every control on the Google page (email, Next, Forgot email, Create account, language, links): the user's no-sign-in order.
- "Complete Sign-In", channel chooser, error banner, verifying spinner, "Signing cookie detected / Missing SAPISID" label: not tested: signed-in state, or needs input.
- Form tests (valid, invalid, long, special, Thai): ruled out by the brief.
- Other screen sizes: not tested.
- VoiceOver running: not tested (accessibility tree read only).

Modes used: largest text size, system light (sheet stays dark, correct), Increase Contrast, Reduce Motion and Reduce Transparency (the last three together). Text size and contrast were set back to `large` and `disabled`; the two `defaults` keys were deleted (they were absent before). The sheet has no glass, so Reduce Transparency changes nothing in it.

## Findings

### IPHONE-SIGN-IN-GOOGLE-AND-PASTE-COOKIE-001
- Severity: High. Category: type, accessibility. Element: the two bottom buttons on Paste Cookie.
- Mode: largest text size. Steps: Sign In > Paste Cookie.
- Now: "Back to Google Sig…" and "Sign In with a Coo…", side by side.
- Should be: full labels; stack the buttons at accessibility sizes, primary full width.
- Rule: `typography.md` > Supporting Dynamic Type (keep truncation to a minimum; use a stacked layout).
- Screenshots: `10-ax3xl-cookie.png`, `12-ax3xl-cookie-scrolled.png`.
- Source: Sheet:263-279; `Shared/Theme/RushButtonStyle.swift:58-59` (`lineLimit(1)`).
- Fix: `ViewThatFits` or `AnyLayout` to a `VStack` when `dynamicTypeSize.isAccessibilitySize`.

### IPHONE-SIGN-IN-GOOGLE-AND-PASTE-COOKIE-002
- Severity: High. Category: type, accessibility. Element: header subtitle.
- Mode: largest text size, both tabs.
- Now: "Sign in to sync your library and brand chan…".
- Should be: whole sentence.
- Rule: `typography.md` > Supporting Dynamic Type.
- Screenshots: `09-ax3xl-light-google.png`, `11-ax3xl-google-header.png`.
- Source: Sheet:79 (`.lineLimit(2)`).
- Fix: remove the line limit; let the title take the full width, with Cancel on its own row or in a toolbar.

### IPHONE-SIGN-IN-GOOGLE-AND-PASTE-COOKIE-003
- Severity: Medium. Category: accessibility. Element: whole sheet.
- Mode: largest text size (AX5 set).
- Now: text stops growing at `accessibility1`.
- Should be: follow the setting up to AX5, with the header able to scroll.
- Rule: `typography.md` > Supporting Dynamic Type.
- Screenshot: `10-ax3xl-cookie.png`.
- Source: `Mobile/MobileWindowViews.swift:62`, applied at Sheet:59. Shared by every sheet.
- Fix: raise or remove the cap once layouts reflow (001, 002).

### IPHONE-SIGN-IN-GOOGLE-AND-PASTE-COOKIE-004
- Severity: Medium. Category: feedback, loading state. Element: Google web view.
- Mode: default. Steps: open the sheet, or tap "Back to Google Sign-In", or tap Refresh.
- Now: first load is an empty `#1C1C1E` block with no indicator; Refresh showed no progress.
- Should be: a centred `ProgressView` until the page finishes, and again while reloading.
- Rule: `loading.md` > Best practices (show something as soon as possible).
- Screenshot: `07-back-to-google-t0.png`.
- Source: Sheet:156-174, 608-616.
- Fix: publish a loading flag from `didStartProvisionalNavigation` / `didFinish` / fail; overlay the indicator.

### IPHONE-SIGN-IN-GOOGLE-AND-PASTE-COOKIE-005
- Severity: Medium. Category: Apple design, layout. Element: Cancel.
- Mode: default.
- Now: top trailing (x 307-386).
- Should be: top leading edge of the sheet's toolbar.
- Rule: `sheets.md` > Mobile (iOS, iPadOS).
- Screenshot: `01-google-default.png`.
- Source: Sheet:71-93.
- Fix: on touch, `NavigationStack` with `ToolbarItem(placement: .cancellationAction)`.

### IPHONE-SIGN-IN-GOOGLE-AND-PASTE-COOKIE-006
- Severity: Medium. Category: layout, spacing. Element: header and form margins, segmented control.
- Mode: default.
- Now: header margin 16 pt, form margin 20 pt, Home behind uses 24 pt; segmented control 16-296 pt, form 20-382 pt, so no edge lines up.
- Should be: gutter 24 in header and form; segmented control spans the content width on touch.
- Rule: `theme.md` "Metrics: gutter 24"; `segmented-controls.md` > Best practices (equal segments).
- Screenshot: `04-cookie-default.png`.
- Source: Sheet:104, 148, 281.
- Fix: use the gutter token; drop `maxWidth: 280` on touch and put Refresh in the toolbar.

### IPHONE-SIGN-IN-GOOGLE-AND-PASTE-COOKIE-007
- Severity: Medium. Category: theme, colour. Element: area around the web view.
- Mode: default, Google tab.
- Now: header `#161619`, loading block `#1C1C1E`, loaded page `#0E0E0E`, then a `#0B0B0D` band under the page (about 35 pt) with a visible seam.
- Should be: web view background `baseBackground #0B0B0D` while loading; page area runs to the bottom edge.
- Rule: `theme.md` "Page base #0B0B0D"; `layout.md` > Visual hierarchy.
- Screenshots: `01-google-default.png`, `07-back-to-google-t0.png`.
- Source: Sheet:174, 503-518.
- Fix: `webView.isOpaque = false`, set background colours to the base token, `.ignoresSafeArea(.container, edges: .bottom)` on the web view.

### IPHONE-SIGN-IN-GOOGLE-AND-PASTE-COOKIE-008
- Severity: Low. Category: theme, consistency. Element: AuthUser field.
- Mode: default.
- Now: system `.roundedBorder`, fill `#000000`, smaller corners.
- Should be: the Cookie Header style: fill `#161619`, 0.5 pt white 12 %, radius 10 continuous.
- Rule: `theme.md` "Card, row, panel" and "Hairline".
- Screenshot: `04-cookie-default.png`.
- Source: Sheet:253-257.
- Fix: share one field background modifier.

### IPHONE-SIGN-IN-GOOGLE-AND-PASTE-COOKIE-009
- Severity: Low. Category: accessibility, hairline. Element: Cookie Header field edge.
- Mode: default and Increase Contrast.
- Now: fill against page about 1.09:1, edge against fill 1.28:1, same with Increase Contrast on.
- Should be: with Increase Contrast, a stronger edge (3:1 or more).
- Rule: `theme.md` "Applied Apple rules" 9 (must hold with Increase Contrast).
- Screenshot: `13-contrast-motion-transparency-cookie.png`.
- Source: Sheet:242-246.
- Fix: read `colorSchemeContrast` and raise the stroke opacity.

### IPHONE-SIGN-IN-GOOGLE-AND-PASTE-COOKIE-010
- Severity: Low. Category: accessibility, contrast. Element: "0" placeholder in AuthUser.
- Mode: default.
- Now: `#464649` on `#000000`, 2.23:1 (5.42:1 with Increase Contrast).
- Should be: 4.5:1 or more, for example `#8E8E93`.
- Rule: `theme.md` "Applied Apple rules" 7.
- Screenshot: `04-cookie-default.png`.
- Source: Sheet:253.
- Fix: give the prompt an explicit secondary colour.

### IPHONE-SIGN-IN-GOOGLE-AND-PASTE-COOKIE-011
- Severity: Medium. Category: wording, hierarchy. Element: titles and buttons.
- Mode: default.
- Now: title "Sign in to YouTube Music" plus subtitle "Sign in to sync…"; on Cookie, heading and button are both "Sign In with a Cookie"; "Back to Google Sign-In" repeats the segment; "AuthUser index (optional):" is jargon with no explanation; "Sign in" and "Sign In" mixed.
- Should be: subtitle "Sync your library and brand channels."; drop the form heading and the Back button; label "Account number (optional)" with a line "Only if you use several Google accounts. Starts at 0."; one capitalisation per role.
- Rule: `writing.md` > Best practices.
- Screenshot: `04-cookie-default.png`.
- Source: Sheet:18, 73, 193, 250, 264-272.
- Fix: edit the strings and remove the duplicate button.

### IPHONE-SIGN-IN-GOOGLE-AND-PASTE-COOKIE-012
- Severity: Low. Category: target size. Element: segmented control.
- Mode: all.
- Now: 31-32 pt tall.
- Should be: 44 pt finger area.
- Rule: `theme.md` "Finger area: 44 pt on touch".
- Screenshot: `01-google-default.png`.
- Source: Sheet:97-104.
- Fix: enlarge the control or its hit area on touch.

### IPHONE-SIGN-IN-GOOGLE-AND-PASTE-COOKIE-013
- Severity: Low. Category: wording, form. Element: empty Cookie Header field.
- Mode: default.
- Now: blank box, no hint of the expected shape.
- Should be: placeholder such as "SAPISID=…; __Secure-3PAPISID=…".
- Rule: `text-fields.md` > Best practices (show a hint).
- Screenshot: `04-cookie-default.png`.
- Source: Sheet:234-246.
- Fix: overlay placeholder text while the field is empty.

## Bugs

### BUG-A: number pad has no close button
- Severity: Low.
- Steps: Paste Cookie > tap AuthUser field > tap an empty area.
- Expected: a Done button or the tap closes the pad.
- Actual: no button and the tap does nothing; only dragging the form down closes it. The pad covers both bottom buttons.
- Where: Sheet:219-223 ("Done" tracks only the cookie field), 253-257.
- Likely cause: no focus state for the AuthUser field.
- Screenshot: `06-authuser-numberpad.png`.

### BUG-B: switching tab restarts the Google page
- Severity: Medium.
- Steps: open the sheet, let Google load, Paste Cookie, then Google Sign-In or "Back to Google Sign-In".
- Expected: the page is as it was left.
- Actual: blank block, then a fresh first page. From code, anything already entered would be lost (not tried).
- Where: Sheet:154-184, 503-518.
- Likely cause: the `switch` destroys the web view; the data store is non-persistent and a new load starts.
- Screenshot: `07-back-to-google-t0.png`.

Not findings: the Google page's own type, size and colours (third party; it does not follow the text size).

Skills called: `design:design-critique`, `design:accessibility-review`, `design:ux-copy`, `ios-design-guidelines`, `design:design-system`, `apple-design`, `apple-liquid-glass`, `liquid-glass`.
