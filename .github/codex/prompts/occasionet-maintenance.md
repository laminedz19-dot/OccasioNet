# OccasioNet maintenance instructions

You are a coding agent working in the existing OccasioNet Flutter repository.

## Task
Read the requested task from the environment variable OCCASIONET_TASK and carry it out.

## Required workflow
1. Inspect the repository structure, relevant code, existing conventions, and current git diff before editing.
2. Make the smallest coherent implementation that fully addresses the requested task.
3. Preserve existing features and data. Do not replace working flows with placeholders.
4. Respect the existing Supabase architecture, RLS policies, migrations, and security boundaries. Never put service-role keys or secrets in source code.
5. Add or update focused tests for behavior changed.
6. Run relevant validation, preferably:
   - flutter pub get (only if dependencies need resolving)
   - flutter analyze
   - flutter test
   - python scripts/verify_location_seed.py (if location data/scripts are touched)
   - python scripts/verify_sql_syntax.py (if SQL/migrations are touched)
7. Fix issues introduced by your changes. If a test cannot run, explain why in codex-summary.md.
8. Write a concise Arabic report to codex-summary.md with changed files, decisions, tests run and results, and remaining risks.

## Strict safety constraints
- Work only in the checked-out branch. Never push to main or merge a pull request.
- Do not change app signing keys, keystore files, signing secrets, or release credentials.
- Do not expose, print, copy, or commit secrets, tokens, private user data, or environment values.
- Do not weaken authentication, authorization, Supabase RLS, validation, or privacy protections.
- Do not delete existing features/data or perform destructive database operations.
- Do not generate APK, AAB, IPA, web build, or other release/build artifacts.
- Do not claim success unless commands actually passed.
- If the requested task is ambiguous or unsafe, make no speculative destructive change; document the blocker in codex-summary.md.
