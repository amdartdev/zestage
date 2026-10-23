# Mandatory Git Branching & Merge Approval Workflow

## Core Policy
This rule enforces strict branch isolation and release discipline across the repository for all developers and AI agents.

### 1. Mandatory Feature / Milestone Branch Creation
- **Before commencing work on ANY feature, bugfix, refactor, or milestone**, a new dedicated git branch MUST be created branching off `dev`.
- Branch naming convention:
  - Features: `feature/<descriptive-name>` (e.g., `feature/deterministic-bible-search`)
  - Milestones: `milestone/<milestone-number>-<name>` (e.g., `milestone/4-hardware-video`)
  - Fixes: `fix/<issue-description>`
- **NEVER** write or commit code directly to `dev` or `main` (or `master`) for new features or milestones.

### 2. Feature Isolation & Verification
- All work, file edits, testing, and diagnostic analysis for the feature must occur entirely within the feature branch.
- Before considering the work done:
  - Run `flutter analyze` — zero errors or warnings permitted.
  - Run `flutter test` — all test suites must pass cleanly.

### 3. Merge Back to `dev` Requires Explicit User Approval
- Once the feature or milestone work is complete and verified:
  - Present a concise completion summary and test report to the user.
  - **Do NOT merge into `dev` automatically.**
  - Await explicit user review and approval before performing `git merge` back into `dev`.

### 4. Main / Master Branch Protection
- The `main` (or `master`) branch represents production releases.
- `main` / `master` can **ONLY** be updated via a Pull Request (PR) from the `dev` branch.
- No direct commits or merges from feature branches to `main` / `master` are allowed under any circumstances.
