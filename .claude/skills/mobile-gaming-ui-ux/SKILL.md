---
name: mobile-gaming-ui-ux
version: 1
description: Design and review the UI/UX of a mobile game (Flutter, phone/tablet, PWA). Use whenever building or changing a screen, HUD, on-screen controls, menus, onboarding, rewards/gamification feedback, login or install flows, or when a screen feels cramped, confusing, hard to tap, or "not like a game". Covers thumb zones, touch targets, safe areas, HUD layering, feedback/juice, onboarding, progression UX, accessibility, performance-aware UI and PWA install UX.
---

# Mobile gaming UI/UX

A mobile game is played one-handed or two-thumbed, on a small bright screen, in short sessions, often outdoors and with poor network. Every rule below follows from that.

## 1. Ergonomics first: thumbs, not cursors

- **Thumb zones (landscape, two hands)**: bottom-left = movement (stick / steering / pedals), bottom-right = primary actions (brake, accelerate, blinkers, horn). Top corners = rarely used things (pause, settings, minimap). Centre = the world; keep it clear.
- **Portrait (one hand)**: primary actions in the bottom third, navigation in a bottom bar, destructive/rare actions at the top.
- **Touch targets**: minimum **48×48 logical px** (Material) / 44 pt (Apple); game controls held continuously should be **72–96 px**. Keep **≥ 8 px** between targets. The *hit area* can be larger than the drawn icon — wrap in `SizedBox`/`Padding` with `HitTestBehavior.opaque`.
- **Hold vs tap**: pedals, brake, steering = hold (`Listener` onPointerDown/Up, not `onTap`, so they react on touch-down with zero delay). Menus = tap. Never require double-tap or long-press for anything essential.
- **Multitouch**: controls must work simultaneously (steer + accelerate). Use `Listener`/raw pointers per control; a single `GestureDetector` over the whole screen will steal the second finger.
- **Dead zones and sensitivity**: virtual sticks need a 10–15 % dead zone and should re-centre under the thumb where it lands (floating stick) rather than at a fixed point.

## 2. Safe areas and screen shapes

- Wrap every HUD in `SafeArea` (notch, punch-hole, home indicator, rounded corners). On web, `viewport-fit=cover` in `index.html` + `SafeArea` gives the same result in an installed PWA on iOS.
- Test 3 aspect ratios: 16:9 phone, 20:9 tall phone, 4:3 tablet. Anchor HUD elements to corners/edges (`Align`, `Positioned`), never to absolute coordinates.
- Scale with `MediaQuery.sizeOf(context).shortestSide` (e.g. `shortestSide < 600` = phone layout), not with width alone.
- Respect the system text scale up to ~1.3× (`MediaQuery.textScalerOf`) — clamp beyond that in the HUD only, not in menus.

## 3. HUD: show less, show it better

- **Three layers**: world (3D) → diegetic/near-world cues (arrows on the road, highlights) → screen HUD (speed, timer, score) → modal (pause, results). Only one modal at a time.
- **Glanceable in < 0.5 s**: one big number per widget (speed, time, score), icon + number rather than labels, high contrast on a translucent dark pill (`Colors.black.withValues(alpha: .45)`, radius 12–16).
- **Critical info near the action**: warnings (red light, STOP, collision) appear centre-top briefly with colour + icon + short text + haptic; they fade by themselves (1.5–3 s) — never an "OK" button during gameplay.
- **Colour semantics, consistent everywhere**: green = success/allowed, amber = warning, red = fault/danger, blue = info/navigation, gold = reward. Never rely on colour alone (add an icon or shape) — ~8 % of men are colour-blind.
- Hide HUD elements that are irrelevant right now (e.g. blinkers on the code quiz). Progressive disclosure beats a crowded screen.

## 4. Feedback and "juice"

Every input gets feedback within **100 ms**, in at least two channels:

| Event | Visual | Haptic | Audio |
|---|---|---|---|
| Button press | scale 0.92–0.95 + highlight | `HapticFeedback.selectionClick()` | soft click |
| Correct answer / success | green flash, +XP float-up | `lightImpact()` | positive chime |
| Fault / error | red flash or shake (6–8 px, 300 ms) | `mediumImpact()` | buzz |
| Elimination / crash | screen shake + vignette | `heavyImpact()` | strong hit |
| Level up / badge | full-screen celebration, confetti, 1.5–2.5 s, skippable | `heavyImpact()` | fanfare |

- Animations: 150–250 ms for UI, `Curves.easeOutCubic` in, `easeInCubic` out; rewards can overshoot (`Curves.elasticOut`, `easeOutBack`).
- Numbers that change (XP, score, coins) **count up** (`TweenAnimationBuilder<int>`), they don't jump.
- Haptics and sound must be toggleable in settings and respect device silent mode; haptics are a no-op on most web browsers, so never use them as the only signal.

## 5. Onboarding: play in under 30 seconds

- Let the player **act before reading**: first screen → one clear primary button ("Jouer" / "Commencer"). Login is optional or deferred ("Continuer sans compte" visible, not hidden).
- Teach in context, one mechanic at a time, with a pointing hand/ghost finger over the real control, then let them do it. No wall of text, no 6-page tutorial.
- First session must end with a win (first badge, first level-up).
- Ask for permissions (notifications, location, install PWA) only **after** the player has seen value, with a sentence saying why.

## 6. Navigation and menus

- Max **2 taps** from home to playing. The primary CTA is the biggest, most saturated element on the screen.
- Back always works (Android back button / browser back / swipe) and never loses progress without a confirm dialog.
- Pause is instant and always reachable during play (top corner, 48 px+); pausing on app backgrounding is automatic (`AppLifecycleState.paused`).
- Cards for modes/levels: illustration or icon, title, one-line description, progress/lock state. Locked content shows *how* to unlock it.

## 7. Progression, rewards and retention (ethical)

- Make progress visible everywhere: XP bar, level name, stars per level, streak flame. A player should always know "what's next" and "how far".
- Reward cadence: small reward every action (XP), medium every session (daily challenge, badge), big every few days (level up, rank).
- Daily streaks: forgive one missed day (freeze) — punishing streaks cause churn.
- Leaderboards: show the player's own rank and the few around them, not only the top 10.
- No dark patterns: no fake timers, no guilt-trip copy, no hidden costs. For an educational game, rewards must reinforce *correct* behaviour (e.g. a full stop at a STOP), never speed or risk.

## 8. Text, language and readability

- Body ≥ 14 sp, HUD numbers ≥ 20 sp, titles 22–32 sp; bold for numbers. Max ~40 characters per line in dialogs.
- Short, active, friendly copy ("Bravo ! +20 XP", "Freine avant le STOP"). Explain faults in one sentence with what to do next.
- Every string goes through the app's translation helper (here `AppState.instance.tr('fr', 'en')`); design layouts for the longer language (French is ~20 % longer than English).
- Dark theme by default for games: background `#0B0F1A`-ish, not pure black; text at ≥ 4.5:1 contrast (WCAG AA), HUD on bright sky ≥ 7:1 with a backdrop.

## 9. Accessibility

- `Semantics(label: …, button: true)` on icon-only buttons; tooltips on desktop/web.
- Options: larger controls, left-handed layout (mirror controls), reduced motion (skip shakes/confetti — check `MediaQuery.disableAnimationsOf`), subtitles for voice/audio cues, colour-blind safe palette.
- Never require fast reflexes for core learning content; allow pausing anywhere.

## 10. Performance is UX

- Target 60 fps; a dropped frame on a button press feels like a broken button. Keep HUD widgets cheap: `RepaintBoundary` around HUD and around the 3D view, avoid `BackdropFilter`/blur over the 3D canvas on mobile and web (very costly), avoid rebuilding the whole tree every frame — use `ValueListenableBuilder`/`ListenableBuilder` scoped to the widget that changes.
- Show a loading screen with progress and a tip for anything > 1 s (3D scene, city map). Never a blank screen.
- Offline-first: the game must start and play without network; online features (login, leaderboard) degrade gracefully with a clear, non-blocking message.

## 11. Login and account UX (games)

- Social sign-in first ("Continuer avec Google"), e-mail second, guest third — all on one screen, no forced account.
- Keep guest progress and merge it into the account on first login (never lose progress).
- Show the busy state on the pressed button (spinner inside it), disable double taps, and translate auth errors into one human sentence.
- In an installed iOS PWA, popups are unreliable: use redirect sign-in there.

## 12. PWA install UX (web → Android / iOS / desktop)

- Don't show the install banner on the first seconds; show it after the first completed activity or on the home screen, dismissible, and remember the dismissal.
- **Android / desktop Chrome / Edge**: capture `beforeinstallprompt`, show your own "Installer l'app" button, call `prompt()` on tap.
- **iOS Safari** has no install prompt: show a short instruction with the Share icon → "Sur l'écran d'accueil". Only on iOS Safari, only when not already standalone (`navigator.standalone` / `display-mode: standalone`).
- Manifest: `display_override: ["fullscreen"]` + `display: "standalone"` (iOS ignores fullscreen), `orientation` set to what the game supports, maskable icons, `theme_color` = top bar colour, `apple-touch-icon` 180×180.
- Hide install UI when already running standalone.

## Review checklist

Before calling a screen done, check:

1. All tappable things ≥ 48 px, game controls ≥ 72 px, spaced ≥ 8 px.
2. Works with two thumbs at once (multitouch) and react on touch-down.
3. Inside `SafeArea`; tested on 16:9, 20:9, 4:3 and in portrait/landscape as supported.
4. Every action has visual + haptic/audio feedback within 100 ms.
5. One primary CTA per screen; ≤ 2 taps to play.
6. Text translated (fr/en), readable (contrast, size), no clipping in French.
7. Works offline / as guest; errors are one friendly sentence.
8. 60 fps held on a mid-range Android phone and in the web build.
