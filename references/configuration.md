# Configuration Reference

Edit `Resources/pet-config.json` in the generated project.

## App and behavior fields

| Field | Meaning |
|---|---|
| `platform` | `macos` or `windows`; selected by the scaffold script |
| `displayName` | Menu or tray label and macOS `.app` name |
| `bundleIdentifier` | Reverse-DNS identifier used by the macOS bundle |
| `version`, `buildNumber` | Values written to `Info.plist` |
| `minimumMacOS` | Minimum system version; the template targets macOS 13+ |
| `menuIcon` | Short menu-bar emoji or text |
| `characterFile` | Fallback image inside `Resources/` |
| `startupPhrase` | Bubble shown at launch |
| `phrases` | Random click responses |
| `window.width`, `window.height` | Normal pet window size in points |
| `defaultSize` | `small`, `normal`, or `large` |
| `defaultMischiefLevel` | `gentle`, `playful`, or `wild` |
| `enabledScripts` | Built-in safe scene IDs to enable |
| `actions` | Action definitions and their animation resources |

## Action fields

Every action object requires:

- `id`: lowercase resource ID. Frames live in
  `Resources/Actions/Animated/<id>/frame-XX.png`; a static pose lives at
  `Resources/Actions/<id>.png`.
- `title`: menu and accessibility label.
- `role`: behavior mapping.
- `frameDuration`: seconds per frame.
- `loops`: whether the last frame returns to the first.
- `showInMenu`: whether to expose the action under “播放动作”.

Canonical roles must be unique:

| Role | Used for |
|---|---|
| `idle` | Required fallback and stationary scenes |
| `run` | Normal roaming |
| `sneak` | Edge peeking and cautious movement |
| `crawl` | Low movement and window hiding |
| `pounce` | Click, jump, and Boss interactions |
| `sleep` | Pause and nap scenes |
| `custom` | Any number of menu-only actions |

Missing canonical roles fall back to `idle`, so a project is usable from one
image and improves as actions are added.

## Built-in safe scenes

Valid `enabledScripts` values are:

`edgePeek`, `mouseHunt`, `construction`, `iconHeist`, `snackSpill`,
`windowSit`, `windowHide`, `screenSmudge`, `nap`, and `boss`.

Removing an ID disables its automatic selection and menu item. All built-in
effects use drawn substitutes or non-interactive transparent overlays.
