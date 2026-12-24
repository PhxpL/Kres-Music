# iPhone, Round 1: Sign-in: Google and Paste Cookie

Result: **FAIL** (lowest score 2). Audited signed out on `KresAudit small2` (375 x 667 pt) and `KresAudit large2`.
Nothing was typed or pasted, and no sign-in was submitted.
Source: `Y` = `Sources/KresUI/Shared/Settings/YouTubeLoginSheet.swift`.
Screenshots: `audit/round-1/screenshots/iphone/sign-in-google-and-paste-cookie/`.
Frames were read from the accessibility tree of the small phone in pixels and divided by 2.
Colours were sampled from the PNG files; contrast is the WCAG ratio.

## Checklist

| Item | Score | Evidence |
|---|---|---|
| Theme match | 3 | Page `#0B0B0D` and header `#161619` are right; the AuthUser field is `#000000` and the loading page `#1C1C1E` |
| Layout | 3 | Header margin 16 pt, form margin 20 pt, theme gutter 24 pt; Cancel is on the trailing side |
| Hierarchy | 4 | Title, method switch, content and one accent button read in that order |
| Typography | 3 | Text styles are used, but the cookie instructions are caption size (12 pt) |
| Consistency | 3 | One method has three names; the two form buttons draw text at different sizes on the small phone |
| Feedback | 2 | The Google page is blank while it loads, with no indicator; load failures have no handler |
| States | 3 | Selected, focused and disabled are clear; loading is missing |
| Usability | 3 | Privacy opens inside the sheet with no way back |
| Accessibility | 3 | Body text is 6.28:1, but field edges are 1.27:1 and 1.66:1, and titles have no heading trait |
| Responsive | 3 | Works on both sizes; on the small phone largest text cuts both button labels and the subtitle |
| Copy | 3 | "AuthUser index" is unexplained and nothing says what a cookie gives access to |
| Motion and performance | 4 | Sheet, Cancel and drag to close work, also with Reduce Motion; frame rate `needs device check` |
| Liquid Glass and Apple design | 4 | Content is solid, no glass on glass seen; native segmented control and sheet |

## Controls

| Control | Result |
|---|---|
| Google Sign-In / Paste Cookie switch | Works both ways on the small phone; Google to Paste Cookie on the large |
| Cancel | Closes the sheet and returns to Home |
| Refresh | Loads the Google sign-in page again, also from the Privacy page |
| Google page: Privacy link | Opens inside the sheet, no way back (finding 001) |
| Cookie Header field | Focus only: keyboard opens, Done appears; nothing typed |
| Done | Closes the keyboard and disappears |
| AuthUser index field | Focus only: number pad opens, field scrolls above it; dragging the form down closes the pad |
| Back to Google Sign-In | Returns to the Google method |
| Gesture: drag the sheet down | Closes the sheet |
| Gesture: swipe from the left edge on the Privacy page | Nothing happens (finding 001) |

Not executed: Paste (it would fill the cookie field); Sign In with a Cookie (disabled, and submitting is forbidden);
Complete Sign-In, the channel list and Continue with Current (need an account); Google's Next, Forgot email?,
Create account, language, Help and Terms (outside the audit or the same route as Privacy).

## Findings

### IPHONE-SIGN-IN-GOOGLE-AND-PASTE-COOKIE-001: No way back from pages opened inside the Google sheet
- Severity: Medium. Category: usability. Element: web view.
- Size/mode/state: small, default. Steps: open Sign In, tap Privacy at the bottom, swipe from the left edge.
- Now: the Privacy Policy replaces the sign-in page; there is no Back button and the edge swipe does nothing. Only Refresh returns, by starting again.
- Should be: a Back button in the header while `canGoBack` is true, and the edge swipe enabled.
- Rule: Apple `web-views.md`, Best practices, "Support forward and back navigation when appropriate".
- Screenshot: `03-small-privacy-link.png`. Source: Y:511-518, Y:620-630.
- Fix: set `allowsBackForwardNavigationGestures = true`, publish `canGoBack`, and show a `.rushIcon` `chevron.backward` button beside Refresh.

### IPHONE-SIGN-IN-GOOGLE-AND-PASTE-COOKIE-002: Blank page while Google loads
- Severity: High. Category: feedback. Element: web view.
- Size/mode/state: small, loading. Steps: tap Sign In on Home and look at once.
- Now: the whole area under the header is empty `#1C1C1E`, with no indicator; that grey is not a theme surface.
- Should be: `#0B0B0D` (`baseBackground`) with a centred `ProgressView` until the page is shown.
- Rule: `theme.md`, Brand identity, "Page base"; `ios-design-guidelines` rule 8.8 "Show Waiting States Immediately".
- Screenshot: `01-small-loading.png` (loaded page: `02-small-google.png`). Source: Y:156-174, Y:511.
- Fix: publish `isLoading` from the navigation delegate, overlay the indicator, and set the web view's `isOpaque = false` with a `baseBackground` colour.

### IPHONE-SIGN-IN-GOOGLE-AND-PASTE-COOKIE-003: Largest text cuts the button labels and the subtitle
- Severity: Medium. Category: responsive, accessibility. Element: form buttons, header subtitle.
- Size/mode/state: small, accessibility-extra-extra-extra-large (the sheet limits itself to accessibility1).
- Steps: set the text size, open Paste Cookie, scroll to the end.
- Now: "Back to Google S…", "Sign In with a Co…" and "Sign in to sync your library and brand c…". At the default size "Back to Google Sign-In" is already drawn smaller than its neighbour.
- Should be: full labels at the same size, buttons stacked at full width when they do not fit side by side; subtitle without a line limit.
- Rule: `ios-design-guidelines` rule 3.2 "Support Dynamic Type Including Accessibility Sizes".
- Screenshot: `09-small-cookie-ax5-bottom.png`, `07-small-google-ax5.png`, `04-small-cookie.png`. Source: Y:79, Y:263-279; `Sources/KresUI/Shared/Theme/RushButtonStyle.swift:51-52`.
- Fix: wrap the row in `ViewThatFits` with a `VStack` fallback and remove `.lineLimit(2)` on touch.

### IPHONE-SIGN-IN-GOOGLE-AND-PASTE-COOKIE-004: Input fields are hard to see and do not match
- Severity: Medium. Category: accessibility, theme. Element: Cookie Header and AuthUser fields.
- Size/mode/state: small, default and Increase Contrast. Steps: open Paste Cookie.
- Now: the cookie field edge is `#242427` on `#0B0B0D`, 1.27:1, and the same with Increase Contrast. The AuthUser field is filled `#000000`, its edge `#333333` is 1.66:1 and its placeholder "0" `#464649` is 2.23:1.
- Should be: both fields filled `elevatedSurface` `#161619`, edge at least `strongHairline` and 3:1 with Increase Contrast; placeholder `#8E8E93`.
- Rule: `theme.md`, Brand identity "Card, row, panel" and Apple rules 7 and 9; WCAG 1.4.11.
- Screenshot: `04-small-cookie.png`, `10-small-cookie-contrast.png`. Source: Y:242-246, Y:253-257.
- Fix: one shared field style for both, reading `colorSchemeContrast`; drop `.roundedBorder`.

### IPHONE-SIGN-IN-GOOGLE-AND-PASTE-COOKIE-005: Cookie form wording leaves out what matters
- Severity: Medium. Category: copy. Element: Paste Cookie form.
- Size/mode/state: all. Steps: open Paste Cookie.
- Now: "AuthUser index (optional):" has no explanation. Nothing says that a cookie gives access to the account. The method is called "Paste Cookie", then "Sign In with a Cookie" as both heading and button.
- Should be: label "Account number (optional)" with the help line "Use 0 for the first Google account in that browser, 1 for the second."; a line "This cookie gives access to your account. Never share it."; one name for the method.
- Rule: `design:ux-copy` principles Clear and Consistent; Apple `text-fields.md`, Best practices (hint and label).
- Screenshot: `04-small-cookie.png`. Source: Y:11, Y:193-199, Y:250, Y:272.
- Fix: change the strings and their translations.

### IPHONE-SIGN-IN-GOOGLE-AND-PASTE-COOKIE-006: Titles are not headings for VoiceOver
- Severity: Low. Category: accessibility. Element: "Sign in to YouTube Music", "Sign In with a Cookie".
- Size/mode/state: all. Steps: read the accessibility tree.
- Now: both are plain StaticText; "Song mixes" on Home has the Header trait.
- Should be: both with the header trait.
- Rule: WCAG 1.3.1; Apple `voiceover.md`.
- Screenshot: `04-small-cookie.png`. Source: Y:73-75, Y:193-195.
- Fix: `.accessibilityAddTraits(.isHeader)`.

### IPHONE-SIGN-IN-GOOGLE-AND-PASTE-COOKIE-007: Cancel is on the trailing side
- Severity: Low. Category: Apple design. Element: Cancel.
- Size/mode/state: all. Steps: open the sheet.
- Now: Cancel starts at x 279.5 pt and ends at 359 pt of 375 pt.
- Should be: on the leading edge of the top bar on touch.
- Rule: Apple `sheets.md`, Mobile (iOS, iPadOS), "the Cancel button belongs on the leading edge of the top toolbar".
- Screenshot: `02-small-google.png`. Source: Y:71-93.
- Fix: on touch, put Cancel first in the row or use `.cancellationAction`.

### IPHONE-SIGN-IN-GOOGLE-AND-PASTE-COOKIE-008: Margins, corners and instruction size are off the standard
- Severity: Low. Category: layout, typography. Element: header, form, cookie field.
- Size/mode/state: all. Steps: open Paste Cookie and compare the left edges.
- Now: header text starts at 16 pt and form text at 20 pt, so the edges step by 4 pt; the field corner is 10 without `.continuous`; instructions are `.caption`, 12 pt.
- Should be: 24 pt (`pageGutter`) for both; 10 `.continuous`; instructions `.subheadline`.
- Rule: `theme.md`, "Metrics", "Drift measured before Round 1" (Corners) and Apple rule 6.
- Screenshot: `04-small-cookie.png`. Source: Y:148, Y:281, Y:200, Y:242-244.
- Fix: use the token for both paddings, `style: .continuous` on fill and stroke, and the larger text style.

## Bugs

### Bug 1: Load failures of the Google page are never reported
- Severity: High. Found by reading the code; not reproduced, because the simulator shares this Mac's network.
- Steps: open Sign In with no connection.
- Expected: a message and a way to retry. Actual by the code: no handler runs, so no app message appears.
- Source: Y:608-616. Likely cause: `didFailProvisionalNavigation` and `didFail` are not implemented.

### Bug 2: Switching the method restarts Google sign-in
- Severity: Medium. Steps: on the Google page tap Paste Cookie, then Back to Google Sign-In.
- Expected: the Google page as it was left. Actual: the page is loaded again from the start (the tree held no web content about 1 s after the return). By the code, a sign-in half done is lost; that part was not tested.
- Source: Y:154-184, Y:507. Likely cause: `switch mode` removes the web view and its non-persistent data store.

### Bug 3: "Finishing sign-in…" can stay when nothing is finishing
- Severity: Low. Found by reading the code; not reproduced.
- Steps: reach music.youtube.com in the sheet without being signed in, then tap Refresh.
- Expected: the first subtitle returns. Actual by the code: the text is set when the page is ready and is not reset when it is not.
- Source: Y:159-164, Y:117-119. Likely cause: no `else` branch and no reset in Refresh.

## Modes and limits

- Increase Contrast: secondary text rises from 6.28:1 to 8.23:1; field edges do not change (finding 004).
- Reduce Motion and Reduce Transparency: set together through the simulator's accessibility defaults, on the small phone. The form looked the same, as it has no glass. The settings' effect on the system was not checked separately.
- System light mode was on for all screenshots but `14-large-cookie-ax5-dark.png`; the sheet stays dark in both.
- All settings were put back.
- not tested: signed-in state, channel choice, error banner, cookie detected and missing labels, form input.
- not tested: pressed states, spoken VoiceOver output. Frame rate: `needs device check`.

Skills called: `design:design-critique`, `design:accessibility-review`, `design:ux-copy`, `ios-design-guidelines`, `apple-liquid-glass`.
