# Contributing to Zestage

Thank you for helping make **Zestage** faster, cleaner, and more reliable for church media teams and live presenters! Please follow the workflow and standards below before opening a Pull Request or Issue.

---

## 1. Branching & Pull Request Workflow

Zestage enforces strict branch isolation so `master` always remains release-ready:

1. **Always branch off `dev`** — never commit directly to `dev` or `master`.
2. Use a clear branch name:
   - Features: `feature/<short-description>`
   - Bug fixes: `fix/<short-description>`
   - Documentation: `docs/<short-description>`
3. **Target `dev` when opening your Pull Request.** `master` is updated strictly via release Pull Requests from `dev`.
4. Keep PRs focused on a single concern (avoid mixing unrelated refactors with bug fixes).

---

## 2. Local Development Setup

### Prerequisites
- Flutter SDK (Dart `3.13+`)
- Windows 10/11 with Visual Studio Build Tools (for Windows desktop builds)

```bash
flutter pub get
flutter run -d windows
```

### Editing End-User Documentation (`website/`)
The end-user docs site is built with [Jaspr](https://jaspr.site) (`jaspr_content`):

```bash
cd website
dart pub get
dart pub global activate jaspr_cli
dart pub global run jaspr_cli:jaspr serve   # live local preview
dart pub global run jaspr_cli:jaspr build   # verify static site build
dart analyze
```

---

## 3. Quality & Verification Checklist

Every Pull Request must pass all checks before review:

- [ ] `flutter analyze` passes with **0 errors and 0 warnings**.
- [ ] `flutter test` passes **100%** (add unit or widget tests for new behavior or bug fixes).
- [ ] UI changes render cleanly without RenderFlex overflows at `1440×900`, `1150×768`, and `900×720` in both **Dark** and **Light** themes.
- [ ] Live-safety guarantees are preserved: no blocking dialogs, watermarks, or regressions on Projector, OBS `/overlay`, NDI, or `/stage` outputs.
- [ ] Follow [docs/CODING_CONVENTIONS.md](./docs/CODING_CONVENTIONS.md) and Zestage's low-spec ("4 GB laptop") performance targets.

---

## 4. Reporting Bugs & Requesting Features

Please use the structured GitHub Issue Forms when opening an issue:
- **Bug Report:** Include your Zestage version, OS, output setup (Projector / OBS / NDI / Stage Monitor / Deckboard), exact reproduction steps, and screenshots/logs.
- **Feature Request:** Describe the live-service or booth problem you are solving before proposing an implementation.

---

## 5. License & Contributions

By submitting a Pull Request or patch to this repository, you agree that your contribution is licensed under the terms of the [Zestage License](./LICENSE).
