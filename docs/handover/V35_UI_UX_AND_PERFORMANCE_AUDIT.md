# Auvora Wallet v35 — UI, UX, and performance audit

**Date:** 2026-12-08  
**Device:** Samsung Galaxy Note10+ SM-N975F, Android 12 (API 31), arm64-v8a, serial `RF8MC0GDVJM`  
**Display used:** 1080×2280 at 420 dpi (the panel is 1440×3040 at 560 dpi; Samsung is running the FHD+ override). Top cutout inset is 85 px.  
**Build:** installed `com.auvora.auvora_wallet` versionName `1.0.0-alpha.5`, versionCode `35`, from `E:\AuvoraPortable\Release\GooglePlay\Builds\v35\auvora-wallet-35.apk`  
**Checkout:** `E:\AuvoraPortable\QA\hotfix-audit-enum` at `8c7bc2b`  
**Screenshots:** `E:\AuvoraPortable\QA\DeviceTesting\v35\Note10Plus\Screenshots`  
**No new APK was built. No source was changed. No wallet was created. No recovery phrase, passcode, or customer credential was captured.**

## Judgment

The visual system is already coherent. One lagoon green, white cards, 16 dp corners, and full-width 52 dp buttons show up the same way on Welcome, account, and wallet setup. Light and dark Welcome both look intentional. Repeat launches are quick.

It is not yet a public-release product. The first screen pushes an account that cannot succeed while Railway is offline, and that failure is silent. Legal copy still says the policies are drafts. The installed build still contains sample-portfolio and demo-signature controls behind the wallet shell. Those last two were confirmed in the v35 source and were not opened on the phone, because no wallet exists yet.

## What was measured

| Launch                                                       | Result                                                                                                            |
| ------------------------------------------------------------ | ----------------------------------------------------------------------------------------------------------------- |
| First process start after install                            | `Choreographer` logged `Skipped 51 frames!` once, then Welcome drew. Impeller OpenGLES.                           |
| Cold start 1–3 after that (`am start -W` after `force-stop`) | `LaunchState: COLD`. Activity `TotalTime` 241 ms, 234 ms, 244 ms. No further `Skipped N frames` line.             |
| Return from Home                                             | `LaunchState: HOT`, `TotalTime` 72 ms. No skipped-frame line.                                                     |
| Start while already in front                                 | `TotalTime` 0–2 ms.                                                                                               |
| Idle `dumpsys gfxinfo`                                       | 5 frames, 0% janky, 50th percentile 9 ms, 99th 15 ms. This is the Android compositor, not a Flutter scroll trace. |
| Process memory after launch                                  | TOTAL PSS about 129 MB (`131927` KB). Graphics about 32 MB.                                                       |

The 51 skipped frames are about 0.85 s of missed vsyncs at 60 Hz. They were recorded on the first launch after install, while Impeller brought up the OpenGL pipeline. Three later cold starts did not log another skip. Treat it as a one-time first-open cost on this phone, not as a navigation stutter. A long-list scroll test was not possible: the account form fits this screen, and Home is still locked behind wallet creation.

`StartupTiming` marks exist in `apps/mobile/lib/reliability/startup_timing.dart`, but `debugPrint` runs only in debug mode. This release APK did not emit `[AuvoraStartup]` lines. `ReleaseConfig.clientDiagnosticsEnabled` is true, and the marks are kept for the in-app diagnostics export.

## Screens captured

| File                           | Screen                                |
| ------------------------------ | ------------------------------------- |
| `01-welcome-light.png`         | Welcome, light                        |
| `02-welcome-dark.png`          | Welcome, dark (system night mode)     |
| `03-create-account-form.png`   | Create account, empty                 |
| `04-sign-in-empty.png`         | Sign in, empty                        |
| `05-sign-in-validation.png`    | Sign in, client validation            |
| `06-sign-in-loading.png`       | Full-screen spinner after Sign In     |
| `06b-sign-in-failure.png`      | Same form back, empty, no error       |
| `07-wallet-choice.png`         | Set up your wallet                    |
| `08-create-wallet-explain.png` | Create your wallet, before the phrase |

The import screen was opened. `screencap` wrote a 0-byte file. The accessibility tree showed the title “Import wallet”, the empty-field helper “12 or 24 words, separated by spaces”, and a disabled-style “Import on this device” action. No words were entered. `apps/mobile/lib/ui/import_screen.dart` wraps the screen in `SensitiveScope`, which sets Android `FLAG_SECURE` (`apps/mobile/lib/privacy/sensitive_screen.dart`). The blocked capture is the guard working.

A thin mark on the right edge of several shots is the Samsung Edge panel (`CocktailBarService` in SurfaceFlinger), not an Auvora control.

## Screen notes

**Welcome.** Logo, “Welcome to Auvora”, and the custody sentence are centered. Create Account is the filled button. Sign In is outlined. “Restore or import wallet” is a quiet text button. On this 2280 px-tall canvas the gap between the sentence and the buttons is large (`welcome_screen.dart` uses two `Spacer`s). Nothing collides with the punch hole or the navigation bar. Dark mode keeps the same hierarchy, switches the wordmark to the light asset, and keeps status icons visible (sampled luminance in the status bar reached 0.86).

**Account forms.** Fields, segmented control, and the primary button align to the same horizontal inset. Empty submit shows “Enter a valid email” and “At least 12 characters” in red, under the fields. That part is clear. The app bar on both forms still says “Welcome to Auvora”. The segmented control says “Sign in” / “Create account”; the primary button says “Sign In” / “Create Account”. The terms row is plain text with a checkbox and does not open a document.

**Wallet choice.** Copy correctly separates the account from keys. The footnote uses the word “mnemonic”. Buttons match the rest of the app. A large empty area sits under the footnote.

**Create-wallet explanation.** The page says step “1 / 6” and also lists instructions 1, 2, and 3. The reassurance box says the Terms and Privacy Policy are “drafts on the web companion”. The primary button is pinned to the bottom. “Show my recovery phrase” was not pressed.

## Category 1 — Mobile functionality

### F1. Android Back leaves wallet setup instead of moving to the previous step

**Severity:** High  
**Evidence:** From “Create your wallet”, `KEYCODE_BACK` put the Samsung launcher in front. Bringing Auvora forward returned to the same explanation screen. The in-app arrow at the top left did return to “Set up your wallet”, and a second arrow returned to Welcome. Account screens are real routes, so Back from Sign In correctly returned to Welcome.  
**Source:** `ScreenScaffold` wires Back only to the arrow (`apps/mobile/lib/ui/app_shell.dart`). Create, import, backup, and PIN are stage swaps inside `MainActivity`, not pushed routes. There is no `PopScope` on that shell. `onBack` for the explanation screen is `goWalletChoice` (`create_explain_screen.dart`).  
**Change:** Handle system Back with the same callback as the arrow while a stage is above Welcome. From Welcome, Back may leave the app.  
**Acceptance:** On this phone, Back from “Create your wallet” opens “Set up your wallet”, Back from there opens Welcome, and Back from Welcome leaves the app. The recovery phrase is never shown by the Back key.

### F2. A failed sign-in discards the form and shows no error

**Severity:** High  
**Evidence:** After a disposable `example.com` sign-in, the form was replaced by an unlabeled spinner (`06-sign-in-loading.png`). About 20 seconds later the empty form was back (`06b-sign-in-failure.png`). No snackbar, banner, or inline error was visible. The typed email and password were gone.  
**Source:** `_guard` sets `AccountStatus.authenticating` (`account_controller.dart` around the `_set(status: AccountStatus.authenticating)` call). `AccountScreen._body` then replaces `_AuthForms` with `CircularProgressIndicator`, which disposes the form state. `_submit` shows `account.error` only when `mounted` is still true (`account_screen.dart`). The rebuilt form does not render `account.error`.  
**Change:** Keep the form on screen while the request runs. Show the controller error inline. Keep the email the person typed. Use the existing offline copy in `AuvoraConnectivity.offlineMessage` (“You're offline. Auvora can't be reached right now.”) when the failure is a transport failure.  
**Acceptance:** With the API unreachable, Sign In leaves the email filled, shows that sentence within the timeout, and does not flash a blank page. A second attempt does not require retyping the email.

## Category 2 — UI and UX

### U1. The offline wallet path is the least visible control

**Severity:** High for a non-custodial wallet, and specifically while Railway is down  
**Evidence:** `01-welcome-light.png`, `02-welcome-dark.png`. Create Account and Sign In dominate. “Restore or import wallet” is the only control that reaches “Create a new wallet” without the API.  
**Source:** `welcome_screen.dart`.  
**Change:** Give local wallet creation a peer button, for example “Create a wallet on this phone”, and say that an Auvora account is optional. Keep the custody sentence.  
**Acceptance:** A new user can see, without scrolling, that a wallet can be created with no account. The account actions remain available.

### U2. Account screens are still titled Welcome

**Severity:** Medium  
**Evidence:** `03-create-account-form.png`, `04-sign-in-empty.png`. The bar says “Welcome to Auvora” above “Create your Auvora account” or “Sign in to Auvora”.  
**Source:** `account_screen.dart`, `onboardingMode ? 'Welcome to Auvora'`.  
**Change:** Title the bar “Create account” or “Sign in”.  
**Acceptance:** The bar title matches the form. Welcome remains only the first screen.

### U3. Button capitalization is inconsistent

**Severity:** Low  
**Evidence:** Segment labels are “Sign in” and “Create account”. The filled buttons are “Sign In” and “Create Account”.  
**Change:** Pick one style, sentence case, and use it on both.  
**Acceptance:** The same action uses the same words and casing in the segment and the button.

### U4. Step “1 / 6” sits next to a separate 1–2–3 list

**Severity:** Medium  
**Evidence:** `08-create-wallet-explain.png`.  
**Source:** `onboardingStepCount` is 6 and this stage returns 1 (`wallet_controller.dart`). The numbered rows are instructions inside the stage (`create_explain_screen.dart`), not the six stages.  
**Change:** Either name the six stages in the progress label (“Wallet setup · 1 of 6”) or drop the fraction until the person is moving through backup, confirm, passcode, biometrics, and permissions.  
**Acceptance:** A reader can tell the 1–2–3 list is advice, and the progress indicator is the wizard.

### U5. Public-release wording is still draft and mixed

**Severity:** High for a store listing, Medium for comprehension  
**Evidence:** The explanation box says “Terms and Privacy Policy (drafts on the web companion)”. The wallet-choice footnote says “mnemonic”. The banner above it says “recovery phrase”, which is the better customer word. The terms checkbox does not open the document.  
**Source:** `create_explain_screen.dart`, `wallet_choice_screen.dart`, `account_screen.dart`.  
**Change:** Remove “drafts” only when counsel publishes the documents. Until then, do not ask for acceptance of a draft as if it were final. Link the checkbox to the current document. Say “recovery phrase” everywhere a customer can see it.  
**Acceptance:** No customer screen says “draft” or “mnemonic”. The terms control opens the document that counsel has approved.

### U6. Dark-mode secondary text is brand mint

**Severity:** Low  
**Evidence:** `02-welcome-dark.png`. Body and the tertiary action share the mint used as the dark muted color.  
**Source:** `AetherColors.mutedOnDark` is `#B9F4D7` (`aether_theme.dart`).  
**Contrast, calculated from the tokens:** ink `#102D32` on mist `#F2F6F3` is 13.3:1. Muted `#49605E` on mist is 6.2:1. White on lagoon `#087F75` is 4.9:1. Mint on `#0F1318` is 15.1:1. Headline-on-dark is 16.9:1. These clear WCAG AA for the text sizes in the theme. The issue is tone, not a failed ratio.  
**Change:** Use a neutral gray for secondary text in dark mode, and keep mint for links and selected icons.  
**Acceptance:** Body copy in dark mode is neutral. Lagoon remains the accent. Contrast stays at or above 4.5:1.

### U7. Empty Email and Password fields are missing from the accessibility tree

**Severity:** Medium  
**Evidence:** On the empty sign-in screen, `uiautomator` exposed the titles and buttons and did not expose “Email” or “Password”. After an empty submit, it exposed “Enter a valid email” and “At least 12 characters”.  
**Change:** Give each field a semantics label that is present when the field is empty.  
**Acceptance:** TalkBack announces “Email” and “Password” on the empty form, and announces the error when validation fails.

### What already holds up

Typography is one Material family. `pubspec.yaml` lists `google_fonts`, and `main.dart` comments on it, but `buildAetherTheme` does not load a custom family. The result is consistent Roboto, not a branded face. Buttons share height, radius, and alignment. Spacing inside the forms is even. The logo renders in both themes. Client-side validation copy is specific. The import guard blocks screenshots. These do not need a redesign before the functional fixes.

## Category 3 — Performance

### P1. First launch after install drops frames; later launches do not

**Severity:** Low  
**Evidence:** One `Skipped 51 frames!` line at the first Flutter frame after install. Three later cold starts stayed near 240 ms of activity start time and did not log another skip. Hot resume was 72 ms.  
**Source:** `main.dart` already avoids blocking the first frame on WalletConnect. The skip lines up with Impeller’s first OpenGL context (`Using the Impeller rendering backend (OpenGLES)`).  
**Change:** Do not start a performance rewrite from this single sample. If the first-open pause is still obvious to a person, capture a release trace of that first process only.  
**Acceptance:** Three `force-stop` launches on this Note10+ log no `Skipped` line, and activity `TotalTime` stays under 500 ms. The first launch after a fresh install may still spend under a second compiling the GPU pipeline.

Scroll performance, list jank, and Home frame time are not measured. See category 8.

## Category 4 — Security

### S1. Import capture was blocked

**Severity:** None. This is the intended guard.  
**Evidence:** 0-byte `screencap` while “Import wallet” was showing. No phrase was on screen.  
**Acceptance:** Recovery, import, and verify screens continue to set `FLAG_SECURE`. Future test notes must use the accessibility title only, never a screenshot of words.

### S2. The phrase screen was not opened

No recovery words, private keys, or passcode were displayed or stored. Wallet creation is still the owner’s step. The assistant must not ask for the words.

## Category 5 — Railway outage

### R1. Account sign-in cannot complete, and the app hides that fact

**Severity:** High as a product failure during the outage. The missing message is F2, which is a mobile defect even when the API is healthy.  
**Evidence:** The spinner lasted long enough to match the 20-second client timeout in `AuthApiClient`. The form then reset with no success and no message. The production host in this build is `https://api.auvorawallet.com`. Railway is unpaid and offline. The exact HTTP error was not shown, so this pass does not record a status code.  
**What is not a mobile defect:** Create Account and Sign In needing that host. Local wallet creation does not.  
**Acceptance:** When the host does not connect, the person sees the offline sentence from `auvora_connectivity.dart` and can continue into local wallet setup. When Railway returns, the same form shows a real success or a real credential error.

## Category 6 — Price and RPC providers

Not observed. There is no wallet, so Home and Assets did not run `PriceService` or the chain RPC adapters. No provider failure is claimed from this pass.

## Category 7 — Intentionally disabled or demo behavior

These are in the installed v35 source. They were not on screen today.

| Item                                    | Where                                                                                                                | Why it matters                                                                                      |
| --------------------------------------- | -------------------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------- |
| Live send broadcast                     | `ReleaseConfig.liveBroadcastEnabled = false`                                                                         | Correct for this phase. Do not enable it for this test.                                             |
| “Load sample portfolio”                 | `apps/mobile/lib/ui/home/more_tab.dart`, under “Preview data”, subtitle “For design review only — not live balances” | A release build can show balances that are not the wallet. Remove or hide it before public release. |
| “Demo signature” and “Demo transaction” | `apps/mobile/lib/ui/connections/permission_center_screen.dart`                                                       | Reads as a real connection action. Remove from the customer build.                                  |
| Diagnostics “stale/demo”                | `diagnostics_screen.dart`                                                                                            | Engineering wording on a screen a customer can open.                                                |

**Acceptance:** A release install has no control that loads sample balances or sends a demo signature. Diagnostics copy says “cached” or “unavailable”, not “demo”.

## Category 8 — Still needs a device pass

No wallet was created, on purpose, so the phrase never entered the logs. These remain untested on this phone:

- Creating the disposable wallet, the word quiz, passcode, and optional biometrics
- Home, including the portfolio figure and any banner
- Assets, prices, and icons
- Activity empty state
- Receive for the six networks
- Security Center, Connections, Diagnostics, Settings, appearance controls
- Bottom navigation and screen transitions inside the shell
- Dark mode anywhere except Welcome
- Scrolling a long list
- Restart after a wallet exists

The owner should do the wallet creation. The assistant should not see the words.

1. On Welcome, tap **Restore or import wallet**.
2. Tap **Create a new wallet**.
3. Tap **Show my recovery phrase** only when the phone is private.
4. Write the words on paper. Do not photograph them or type them here.
5. Finish the quiz and set a passcode.
6. Stop on Home and say what the portfolio and any banner say.

Use the in-app arrow rather than the Android Back key until F1 is fixed. Android Back currently leaves the app from those setup stages.

## Suggested order of work

Do this before visual polish and before any new APK:

1. F2 and R1 together: keep the account form up and show the offline error.
2. F1: system Back follows the in-app arrow during setup.
3. U1: make on-device wallet creation obvious on Welcome.
4. Remove sample portfolio and demo connection actions from the release UI (category 7).
5. U5: customer wording, after counsel for the legal lines.
6. Then the category 8 walk on this same phone and this same APK.

No further build is required to fix the test plan. A build is required only after source changes are approved.
