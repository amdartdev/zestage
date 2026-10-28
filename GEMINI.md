# Repository Instructions & Agent Rules

## Git Branching & Merge Approval Workflow (MANDATORY)

1. **Mandatory Branch Creation**:
   - Before commencing work on **ANY** new feature or milestone, a new dedicated branch MUST be created off `dev` (e.g. `feature/<name>` or `milestone/<number>-<name>`).
   - **Never** develop, edit, or commit directly on `dev` or `main`/`master` for feature/milestone tasks.

2. **Feature Isolation**:
   - Keep all changes, tests, and commits isolated to the feature branch.
   - Run `flutter analyze` and `flutter test` to ensure zero errors and 100% test passing.

3. **Dev Merge Approval Gate**:
   - When feature work is complete and verified, **do NOT merge into `dev` automatically**.
   - Present the changes to the user and request explicit approval before merging to `dev`.

4. **Main Branch Protection**:
   - The `main`/`master` branch can **ONLY** be updated via Pull Request from the `dev` branch.
   - Never merge feature branches directly into `main`/`master`.

## For Unfamiliar Features
1. Don't write from scratch, first search Github for open-source projects, compare approaches before getting started.
