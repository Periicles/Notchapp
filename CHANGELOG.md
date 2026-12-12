# Changelog

All notable changes to NotchBar are documented here.

The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and
NotchBar adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added

- **Join from the notification.** When an event has a meeting link, the
  notification announcing its start carries a Join button. Notifications also
  show while NotchBar's own settings are open, where macOS used to hold them
  back.
- **The menu-bar countdown also counts down to the next event.** With nothing
  running, it shows the wait before the next event of the day (`in 12 min`),
  rounded down like the panel's so the two always agree, and `now` in its last
  minute. Turn off "Also count down to the next event" to keep the icon alone
  between events.
- **Today's agenda in the menu-bar window**, above the settings: the rest of
  the day across the tracked calendars, with a Join button on every event that
  has a meeting link — no need to hover the notch to join. Off by default: turn
  on "Show today's agenda" in Settings.
- **Choose how early notifications arrive**: 1, 5, 10 or 15 minutes before an
  event starts or ends, in Settings. Five minutes is still the default.

### Fixed

- **The panel's Join button no longer covers the next event.** It sat over the
  middle of the elapsed / remaining row, right where `→ <title> <time>` shows;
  it now sits in the ear left of the notch, facing the settings button, and
  shrinks to its icon when a wide notch leaves too little room.

## [0.5.0] - 2026-12-04

### Added

- **An end-of-event warning.** The running event's colour turns orange for its
  last five minutes and red for the last one.
- **Join works with more meeting links**: Whereby, Jitsi, FaceTime, Slack
  huddles, Zoom webinars, and invitations whose link Outlook wrapped in a Safe
  Link.

### Changed

- **Invitations you declined no longer show.** They drive neither the panel, the
  countdown nor the notifications. Unanswered and tentative ones are unchanged.

### Fixed

- **A tracked calendar could be unticked for good.** Whenever the calendar store
  changed while a calendar was missing from it — an account resyncing, for
  instance — the app dropped it from the saved selection. The selection is now
  kept, and the calendar is tracked again when it returns. While none of the
  tracked calendars exists, the panel asks to pick one.
- **A failing "Launch at login" could flip the switch back and forth without
  end.** The switch now shows what macOS reports, and Settings says so when the
  login item still awaits approval.
- **"Today" and "tomorrow" were wrong near midnight around a clock change**,
  where a day does not last 24 hours.
- **Pending notifications were wiped and rewritten every 30 seconds.** They are
  now left alone until the plan changes, and turning the toggle off while a
  rewrite was in flight no longer leaves some of them pending.
- **The calendar permission prompt was in English on a French system.**

## [0.4.1] - 2026-11-12

### Changed

- **The resting progress line now follows the notch's contour.** Instead of a flat
  line under the notch, progress runs down its left side, round the lower corners
  and up its right side. macOS only exposes the notch's bounding box, so the
  corner radii and side inset (`NotchPanelMetrics`) are calibrated by eye.
- **Neon look for the progress bars.** The filled part of the resting line and of
  the open panel's bar now has rounded ends (line only), a glow in the event's
  colour, and the bar a bright tip marking the current position. The resting line
  is 4pt thick instead of 3.
- **Stricter lint, layered tests and a coverage gate.** SwiftLint now fails on
  warnings and covers the tests; the suite is split into unit, integration and
  end-to-end layers (the latter render the real views and check the pixels), and
  CI enforces 80% line coverage and checks that the built app starts.

### Fixed

- **The physical notch cut the panel's title and the progress line.** The open
  panel's content started at a fixed 28pt from the top of the window — above the
  lower edge of the notch (32pt on a 14" MacBook Pro, 38pt on a 16"), whose
  cut-out displays nothing — so a title running under it lost its top. The
  progress line drawn under the closed notch ignored the 2pt the window pokes
  above the screen and sat partly inside the notch. The content now starts below
  the screen's real notch height (read from `safeAreaInsets.top`, so it follows
  the chosen resolution), and the window grows by what the notch takes rather
  than squeezing the layout.

## [0.4.0] - 2026-09-21

### Added

- **Check for Updates** in Settings. A `.dmg` install had no way to learn that a
  newer version existed; the button now asks GitHub where `releases/latest`
  redirects and, when that tag is newer than the running version, links to its
  release page. The check runs only when pressed — NotchBar still makes no
  network request on its own — which is why the app now carries the
  `com.apple.security.network.client` entitlement.
- **A progress line under the notch** (off by default). It fills with the
  running event's — or the break's — progress, in the event's colour. Anything
  drawn at rest slides with the desktop during an interactive Space switch,
  which no window setting prevents, so it is opt-in.
- **Breaks.** Between two tracked events of the same day, up to 2 hours apart,
  the panel shows a grey `Break` with its own progress bar and the time left —
  also in the menu-bar countdown — instead of a plain "next event" line.
- **All-day events are named in every waiting state**, not only when the day is
  otherwise empty: `All day: <title>` sits under the message.
- **What comes next.** While an event or a break runs, the metrics row names the
  next tracked event later today (`→ Maths 14:00`).

### Changed

- **Events days away name their day** — `Next: Conf — Tue 9:00`, or `tomorrow
  9:00` — instead of the `DD:HH:MM:SS` countdown, which was hard to read and
  redrew every second.

### Fixed

- **The notification toggle could be on while macOS blocked every
  notification**, with nothing said. macOS records a refusal for good and never
  prompts again, so an app that only ever asks leaves the switch promising
  something that cannot happen. Settings now states it and offers a button to
  the Notifications pane; the exact system answer is logged.

- **The panel could name the wrong next event for hours.** The list of
  calendars was read at launch and then only on a calendar-store notification,
  while the 30-second poll reused it as-is. An account still syncing when
  NotchBar starts left that list short, so the app kept polling events of
  calendars it could not see and showed whatever came next among the rest.
  The list is now re-read on every refresh; the calendar selection is still
  only pruned on a store change, so a calendar missing for one cycle is never
  unselected. Each refresh and each state change now logs what was seen, so a
  wrong-event report is diagnosable after the fact.

- **Overlapping events**: the panel showed whichever running event started
  first and gave no hint of the others. It now shows the one ending first, with
  a `+N` for the rest.
- **A day with only all-day events said "No event today".** The empty state
  now names them (`All day: Holiday`). They still never take over the panel.
- **Panel times ignored the locale** the rest of the snapshot was built with.

## [0.3.3] - 2026-08-31

### Fixed

- **The settings gear covered the event's end time.** The orb is a top-trailing
  overlay, so it painted over the in-progress layout's time range, which nothing
  inset out of its way — 24pt of a 109pt `14:00 - 15:00` disappeared under it.
  The orb is smaller (32pt → 26pt) and the title row now insets itself by a
  clearance derived from the orb's own size, so the two cannot drift apart again.

- **The documented Homebrew install no longer worked.** `--no-quarantine` was
  removed from Homebrew 6, so `brew install --cask --no-quarantine notchbar`
  fails outright with `Error: invalid option`. Homebrew now quarantines every
  cask unconditionally, which an ad-hoc signed app cannot survive: README and
  the landing page document `xattr -dr com.apple.quarantine` as the step that
  replaces the flag, and no longer claim the Homebrew route is prompt-free.
  The step repeats on every `brew upgrade` — Homebrew carries an unquarantined
  app forward only while its signing identity holds, and an ad-hoc signature is
  designated by a `cdhash` that each build changes.

## [0.3.2] - 2026-08-31

### Fixed

- **The automatic cask bump crashed on every release.** The job runs on Linux
  while the script is developed on macOS, and `mktemp -t <prefix>` — valid for
  BSD, which appends the random suffix itself — is rejected by GNU mktemp. CI
  now rehearses the real rewrite on Linux on every pull request.

## [0.3.1] - 2026-08-31

### Changed

- **Publishing a release now bumps the Homebrew cask on its own.** A `bump-cask`
  job hashes the released `.dmg`, opens a pull request on `Periicles/homebrew-tap`
  and turns on auto-merge, so it lands as soon as the tap's `brew test-bot` is
  green. `brew upgrade --cask notchbar` no longer waits on a manual bump.
- README documents how to update an existing install, per install route.

## [0.3.0] - 2026-08-15

### Added

- **Menu-bar countdown** (on by default): the time left on the running event
  shows next to the menu-bar icon — `23 min`, then `1h00` past the hour. It is
  the first NotchBar surface VoiceOver can reach; the panel is hover-only.
- **Event notifications** (off by default): a notification 5 minutes before a
  tracked event starts and 5 minutes before it ends. Turning the toggle on is
  what asks macOS for permission.

### Fixed

- **The packaged app crashed at launch on any machine but the one that built
  it.** SwiftPM's `Bundle.module` looks for the resource bundle beside
  `Bundle.main`'s bundle URL — the `.app` itself, not `Contents/Resources`
  where it is packaged — and otherwise falls back to the absolute `.build`
  path baked in at compile time. Localized strings resolved by accident on the
  developer's machine and trapped everywhere else. Present since localization
  shipped in 0.2.0, so **0.2.0's `.dmg` is affected**. Resources now resolve
  from the app bundle, and `package.sh` fails if they are missing.
- The notch's settings menu opened as an *inactive* window: switches rendered
  grey instead of accent-coloured and the translucent material sampled whatever
  sat behind the notch, so it read as a broken dark theme until the first click
  recoloured everything. The panel is a non-activating panel that cannot become
  key, so opening the menu now brings the app forward.
- Settings rows now put the label flush left and the control flush right, and
  the calendar checkboxes clear the scroller instead of sitting under it.
- An event that started more than 8 hours ago and is still running was invisible
  to the fetch predicate, so the panel showed the next event instead of the
  current one. The look-back is now 24 hours.
- The panel could show a stale state between polls: the manager kept only the
  current and next event, resolved at fetch time, so once one event ended and
  the one after next began, neither was the right answer. The whole fetched
  window is kept now.
- The `EKEventStoreChanged` observer was registered block-based and its token
  discarded, so `removeObserver(self)` never unregistered it.
- The 30s calendar poll ran on behind a sleeping display. It pauses on screen
  sleep and catches up with one refresh on wake.

### Changed

- SwiftLint is pinned in CI. `brew install swiftlint` tracked latest, so a new
  default rule could turn CI — and a release build — red with no code change.
- `MeetingLinkDetector`'s link scan ran on every 1s panel tick; it now runs once
  per calendar fetch.

## [0.2.0] - 2026-07-13

### Added

- Release workflow triggered by a `v*` tag, with the version injected from the
  tag at build time.
- French localization, following the system language.
- **Join** button when a meeting link is detected (Zoom, Meet, Teams, Webex).
- Multiple tracked calendars, with migration from the single-calendar setting.
- Reduce Motion support: the panel crossfades in place and the progress bar's
  shimmer freezes.
- `os.Logger` categories (calendar, panel, preferences). Event titles are never
  logged.
- Quit button in the settings panel.

### Fixed

- Calendar access recovers after launch: granting it in System Settings no
  longer needs a restart, and revoking it while running is detected.
- Write-only calendar access is reported as insufficient instead of being
  treated as granted — it cannot read events.
- `NSCalendarsFullAccessUsageDescription` added; macOS 14+ requires it for
  `requestFullAccessToEvents()`.
- The notch renders nothing at rest, so it no longer slides with the desktop
  during a Space switch.

## [0.1.0] - 2026-07-04

First public pre-release.

### Added

- Hover-expanded notch panel with live progress on the current calendar event.
- Calendar selection, launch at login, `.dmg` packaging and a landing page.

[Unreleased]: https://github.com/Periicles/Notchapp/compare/v0.5.0...HEAD
[0.5.0]: https://github.com/Periicles/Notchapp/compare/v0.4.1...v0.5.0
[0.4.1]: https://github.com/Periicles/Notchapp/compare/v0.4.0...v0.4.1
[0.4.0]: https://github.com/Periicles/Notchapp/compare/v0.3.3...v0.4.0
[0.3.3]: https://github.com/Periicles/Notchapp/compare/v0.3.2...v0.3.3
[0.3.2]: https://github.com/Periicles/Notchapp/compare/v0.3.1...v0.3.2
[0.3.1]: https://github.com/Periicles/Notchapp/compare/v0.3.0...v0.3.1
[0.3.0]: https://github.com/Periicles/Notchapp/compare/v0.2.0...v0.3.0
[0.2.0]: https://github.com/Periicles/Notchapp/compare/v0.1.0...v0.2.0
[0.1.0]: https://github.com/Periicles/Notchapp/releases/tag/v0.1.0
