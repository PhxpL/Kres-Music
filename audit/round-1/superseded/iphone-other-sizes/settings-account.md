# iPhone, Round 1: Settings: Account

Result: **NOT PASSED** (lowest score 3). Signed out only. Build `r1.app`.
Devices: small 375 x 667 pt (2x), large 440 x 956 pt (3x). Frames below are in points, converted from the accessibility tree.
Screenshots: `audit/round-1/screenshots/iphone/settings-account/`. `SC` = `Sources/KresUI/Shared/Settings/`.

## Checklist

| Item | Score | Evidence |
|---|---|---|
| Theme match | 4 | Page `#0B0B0D`, cards white 6 % (`#1A1A1C`), 0.5 pt hairlines. White on the accent is not the better-reading choice (006). |
| Layout | 3 | The icon rail and its margins take 72 of 375 pt (001). Cards, 14 pt insets and gaps are even. |
| Hierarchy | 4 | Title, account card, then groups; one accent action. The title scrolls away and nothing replaces it (001). |
| Typography | 4 | Text styles, smallest text seen is footnote. Rail symbols are a fixed 14 pt (005). |
| Consistency | 3 | Cookie sign-in exists in two places (008); one subtitle has a full stop and two do not (010). |
| Feedback | 4 | Press lightens the fill (54 to 79 of 255) and shrinks the button. Page changes show at once. |
| States | 3 | Normal, pressed, selected, disabled and focused seen. A filled field has no visible name (003). |
| Usability | 3 | Icons without names (001); Cancel in Import or Sign-In does not return to Settings (002). |
| Accessibility | 3 | Labels, traits and 44 pt targets are right. Placeholder 2.44:1 (004); subtitles and card edges ignore Increase Contrast (005). |
| Responsive | 3 | Nothing is cut at the largest text, but a 138 pt column makes a 9-line row (007). The number pad covers a focused field (009). |
| Copy | 3 | "Cookie Header", "AuthUser" and "Brand Page ID" are not explained (003). |
| Motion and performance | 3 | Show/Hide has its own curve and still moves with Reduce Motion (011). Frame rate: needs device check. |
| Liquid Glass and Apple design | 3 | Glass only on the rail, and solid with Reduce Transparency. Content is cut in a straight line below Done (012). |

## Controls used (13)

| Control | Result |
|---|---|
| Rail: Account, General, Appearance, Playback, Lyrics, Privacy, Connections, Network (8) | All tapped, small phone. Resulting page read for General, Connections and Account; the other five taps were sent without reading the page. 44 x 44 pt each. |
| Done | Closes Settings, both phones. 67 x 44 pt. |
| Sign In with Google | Settings closes, sign-in sheet opens. Closed with Cancel, nothing typed; lands on Home. |
| Import… | Settings closes, Import sheet opens. Closed with Cancel, nothing typed; lands on Home. |
| Show / Hide | Opens and closes the cookie form. Also held for 6 s to see the pressed state. |
| AuthUser field | Focused only, nothing typed. Number pad opens; a scroll closes it. |

Gestures: scrolling works; a swipe down closes Settings.

Not executed: Cookie Header and Brand Page ID (not focused), cookie Sign In (seen disabled, never pressed), all by the no-sign-in rule.
Not tested: signed-in state (channel rows, Add Account, Sign Out All, Liked Music, Sync Now, "Checking…", success and error text).
Not tested: VoiceOver speech itself; only the accessibility tree was read.

Modes, small phone: largest text, Increase Contrast, Reduce Motion with Reduce Transparency, system light and dark (same pixels, largest difference 1 of 255), song colour. Large phone: largest text, Increase Contrast, light. Reduce Motion, Reduce Transparency, dark and song colour were not repeated on the large phone. All settings were put back.

## Findings

### IPHONE-SETTINGS-ACCOUNT-001: page rail has icons without names
- Severity: medium. Category: layout, usability. Element: page rail. Both sizes, all modes.
- Steps: open Settings, look for a page such as Connections.
- Now: 8 bare symbols in a 52 pt rail with 10 pt margins, 72 of 375 pt (19 %). On the large phone the last button ends at 444 pt and the rail runs on to about 911 pt, empty. When the page scrolls, its title leaves too, so no text says where you are.
- Should be: every page has its visible name, and the content gets the full width less the 24 pt gutter. The current page name stays visible.
- Rule: `theme.md` "no side strip on touch"; Apple Sidebars, Mobile ("Consider using a tab bar first").
- Screenshots: `small-default.png`, `small-cookie-open.png`, `large-default.png`. Source: `SC/SettingsView.swift:155-186, 209-235`.
- Fix: on a narrow screen show a list of named pages that opens each page with a Back button. This changes the layout, so it **needs the user's decision** first.

### IPHONE-SETTINGS-ACCOUNT-002: Cancel does not return to Settings
- Severity: medium. Category: usability. Elements: Import…, Sign In with Google. Small phone.
- Steps: Settings, Account, Import…, Cancel. The same with Sign In with Google, Cancel.
- Now: Settings is closed first; after Cancel the person is on Home and must open the menu and Settings again (2 taps).
- Should be: Cancel returns to Settings: Account.
- Rule: Apple Modality, Best practices (people need to remember the context they were in before a modal view).
- Screenshots: `small-import.png`, `small-after-import-cancel.png`. Source: `SC/SettingsPages.swift:25-28, 85-88`; `Sources/KresUI/Mobile/MobileWindowViews.swift:7-11, 123`.
- Fix: on touch, reopen Settings when a sheet started there is cancelled, or push Import and Sign-In inside the Settings sheet.

### IPHONE-SETTINGS-ACCOUNT-003: cookie form fields have no visible names or help
- Severity: medium. Category: copy, states. Element: the three fields. Both sizes.
- Steps: Advanced, Show.
- Now: the second field shows only `0`. Its name, "AuthUser (default 0)", is a placeholder that the starting value hides. "Cookie Header" and "Brand Page ID" are unexplained, and nothing says where to find them.
- Should be: a label above each field that stays when it is filled, for example "Cookie", "Google account number" with "0 is the first account in your browser", and "Brand channel ID (optional)".
- Rule: Apple Text fields, best practices ("include a separate label"); Entering data ("Be clear about the data you need").
- Screenshots: `small-cookie-open.png`, `large-cookie-open.png`. Source: `SC/SettingsPages.swift:159-163`; `SC/SettingsComponents.swift:170-191`.
- Fix: draw `title` as a `.kres(12)` label above the box in `SettingsField` on touch, and reword.

### IPHONE-SETTINGS-ACCOUNT-004: placeholder text is too faint
- Severity: medium. Category: accessibility. Elements: Cookie Header, Brand Page ID.
- Steps: Advanced, Show.
- Now: `#545458` on `#141416`, 2.44:1. With Increase Contrast it becomes `#8A8A90`, 5.36:1, so only the normal setting fails.
- Should be: at least 4.5:1, for example `#8E8E93` (`secondaryText`).
- Rule: `theme.md` Apple rule 7; Apple Accessibility, Vision (colour contrast).
- Screenshot: `small-cookie-open.png`. Source: `SC/SettingsComponents.swift:173-175`.
- Fix: give the field a `prompt:` with `RushTheme.secondaryText`. With 003 done, the placeholder may go.

### IPHONE-SETTINGS-ACCOUNT-005: subtitles and card edges ignore Increase Contrast; rail symbols ignore text size
- Severity: medium. Category: accessibility. Elements: cards, secondary text, rail symbols.
- Steps: turn on Increase Contrast; separately, set the largest text size.
- Now: with Increase Contrast the glass rail turns darker and the field placeholders get lighter, but subtitles stay `#A8A8A9` (7.31:1) and card edges stay `#353537`, 0.5 pt. Rail symbols stay 14 pt at the largest text while page text grows, and the code has no large content viewer.
- Should be: with Increase Contrast, clearly stronger subtitles and card edges (for example white 80 % and 1 pt `strongHairline` or more). Symbols that scale, or a large content viewer on a long press.
- Rule: `theme.md` Apple rule 9; Apple Accessibility, Vision ("Support larger text sizes", text or icons).
- Screenshots: `small-contrast.png`, `large-contrast.png`, `small-ax5.png`. Source: `SC/SettingsComponents.swift:19, 36, 85`; `Sources/KresUI/Shared/Theme/RushTheme.swift:142-149`; `SC/SettingsView.swift:216-217`.
- Fix: read `colorSchemeContrast` in `rushElevatedCard` and the settings text; add `accessibilityShowsLargeContentViewer` to rail rows.

### IPHONE-SETTINGS-ACCOUNT-006: white on the accent reads worse than black
- Severity: low. Category: colour. Element: Sign In with Google label, 13 pt semibold.
- Steps: open the page with no song, then with a song whose cover is brown.
- Now: white on `#E2455A` 4.01:1; white on `#9F702A` 4.35:1. The app's own dark label (black 86 %) would give 4.72:1 and about 4.37:1. The code keeps white down to 2.6:1, and always uses white when the song colour is off.
- Should be: at least 4.5:1 for this size, or the better of white and black as the theme says.
- Rule: `theme.md` "Text on accent: white or black, whichever reads better", and Apple rule 7. The label is semibold, not bold, so the 3:1 allowance is not clearly met.
- Screenshots: `small-default.png`, `small-song-accent.png`. Source: `Sources/KresUI/Shared/Theme/ArtworkPalette.swift:15-19`; `Sources/KresUI/State/AppState.swift:90`.
- Fix: compare both ratios, or darken the fill until white reaches 4.5:1. It affects every accent button, so decide it once for the app.

### IPHONE-SETTINGS-ACCOUNT-007: narrow text column at the largest text size
- Severity: low. Category: responsive. Element: "Sign In with a Cookie" row. Worst on the small phone, largest text (the sheet stops at accessibility 1).
- Steps: set the largest text, scroll to Advanced.
- Now: the text gets 138 pt beside the Show button and runs to 9 lines, 308 pt tall. The Import row above does move its button below. On the large phone the Import row is the squeezed one, with 8 lines.
- Should be: button below the text, as in the Import row.
- Rule: Apple Accessibility, Vision ("Support larger text sizes").
- Screenshots: `small-ax5-cookie-row.png`, `large-ax5.png`. Source: `Sources/KresUI/Shared/Theme/TouchDesign.swift:94-101`; `SC/SettingsComponents.swift:55`.
- Fix: scale `minimumText` (130) with the text size, or always stack at accessibility sizes.

### IPHONE-SETTINGS-ACCOUNT-008: cookie sign-in is in two places
- Severity: low. Category: consistency. Element: Advanced group.
- Steps: compare Advanced, Show with Sign In with Google, which has a "Paste Cookie" tab.
- Now: two entries with two names, "Sign In with a Cookie" and "Paste Cookie".
- Should be: one form and one name.
- Rule: Apple Settings, Best practices ("Minimize the number of settings you offer").
- Screenshot: `small-default.png` (the tab was seen in the live sheet, not saved). Source: `SC/SettingsPages.swift:140-182`; `SC/YouTubeLoginSheet.swift`.
- Fix: let the Advanced row open the sign-in sheet on its cookie tab. This also removes 003, 004, 009 and 011 from this page.

### IPHONE-SETTINGS-ACCOUNT-009: number pad covers the focused field
- Severity: low. Category: layout. Element: AuthUser field. Both sizes.
- Steps: Advanced, Show, tap the field with `0`.
- Now: about 10 pt of the 44 pt box is under the keyboard (small: box ends at 442 pt, keyboard starts at 432 pt).
- Should be: the whole box visible with at least 8 pt below it.
- Rule: Apple Virtual keyboards, Mobile ("Use the keyboard layout guide").
- Screenshot: `small-authuser-focus.png`. Source: `SC/SettingsView.swift:121-137`; `SC/SettingsComponents.swift:178-190`.
- Fix: scroll the focused field's box into view, not only its text line.

### IPHONE-SETTINGS-ACCOUNT-010: full stops differ between subtitles
- Severity: low. Category: copy. Element: the three subtitles.
- Steps: open the page.
- Now: "Sign in to sync your library and brand channels." has a full stop; the Import and Cookie subtitles do not.
- Should be: one style on the page.
- Rule: `design:ux-copy`, "Consistent".
- Screenshot: `small-default.png`. Source: `SC/SettingsPages.swift:24, 64, 152`.
- Fix: end all three with a full stop, as the update text in General does.

### IPHONE-SETTINGS-ACCOUNT-011: Show/Hide ignores Reduce Motion and the shared springs
- Severity: low. Category: motion. Element: Show / Hide.
- Steps: turn on Reduce Motion, reopen the app, tap Show while recording.
- Now: `.easeInOut(duration: 0.18)` always. In the recording the card still changed over about 0.17 s with Reduce Motion on.
- Should be: `RushMotion.ui(reduceMotion:)` normally, and a plain fade or no movement with Reduce Motion.
- Rule: `theme.md` Motion row and Apple rules 8 and 9.
- Screenshot: none, measured from a recording that was not kept. Source: `SC/SettingsPages.swift:154`.
- Fix: read both Reduce Motion values and pass `nil` or a fade when either is on.

### IPHONE-SETTINGS-ACCOUNT-012: content is cut in a straight line below Done
- Severity: medium. Category: Liquid Glass, layout. Element: top of the scroll area. Both sizes.
- Steps: Advanced, Show, scroll up.
- Now: cards, text and the accent button end at a hard edge exactly at the bottom of Done (76 pt on the small phone), with an empty band beside it.
- Should be: content passes under a floating Done button with the system scroll edge effect.
- Rule: `theme.md` Apple rule 4; Apple Scroll views, Scroll edge effects.
- Screenshots: `small-authuser-focus.png`, `small-cookie-open.png`, `small-ax5-form.png`. Source: `SC/SettingsView.swift:111-137`.
- Fix: put Done in `safeAreaBar(edge: .top)`, or in a navigation bar with the page title, which also solves the lost title in 001.

### IPHONE-SETTINGS-ACCOUNT-013: selected tile corner is not concentric
- Severity: low. Category: corners. Element: selected page in the rail.
- Steps: open Settings.
- Now: radius 9 inside a radius 18 panel with 6 pt padding.
- Should be: 12 (18 minus 6), continuous.
- Rule: `theme.md` Apple rule 5 and "nested = outer minus padding".
- Screenshot: `small-default.png`. Source: `SC/SettingsView.swift:177, 181, 229`.
- Fix: use 12 when the rail is narrow.

## Bugs

None found in the signed-out state.

## Skills called

Skills called: `design:design-critique`, `design:accessibility-review`, `design:ux-copy`, `ios-design-guidelines`, `apple-liquid-glass`.
