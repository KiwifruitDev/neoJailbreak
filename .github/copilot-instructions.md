# GitHub Copilot Instructions

## Mandatory Project Instructions

Before making changes, read and follow the workspace-root `AGENTS.md`.

The project is a Garry's Mod Jailbreak gamemode written in GLua. Use the existing `glualint.json` in the workspace root as the authoritative lint configuration.

```plaintext
C:\Program Files (x86)\Steam\steamapps\common\GarrysMod\garrysmod\addons\jailbreak\gamemodes\jailbreak
```

## Automatic Lint Fixing

When asked to fix lint issues, you must:

1. Read `AGENTS.md` and `glualint.json` before editing files.
2. Run `glualint` across the entire workspace's applicable Lua files.
3. Use actual GLuaLint output to identify issues; do not guess which problems exist.
4. Fix all actionable lint errors and warnings across all affected files.
5. Preserve gameplay behavior and existing project architecture.
6. Rerun GLuaLint after making changes.
7. Repeat the fix-and-verify cycle until no actionable diagnostics remain.
8. Report any remaining issues that cannot be safely fixed.

Do not stop after fixing only the first file or a small sample. Do not claim success without actually running the linter and checking its output.

If the linter executable is unavailable or fails to run, explain the problem instead of pretending the project has passed.

## Lint Configuration

- Never modify `glualint.json` merely to eliminate warnings.
- Never disable lint rules or add suppressions just to achieve a clean result.
- Fix underlying issues rather than hiding diagnostics.
- Preserve existing lint severity and configuration.
- Investigate potentially intentional or ambiguous code before changing it.

## GLua Compatibility

- Write valid Garry's Mod GLua, not Roblox Luau.
- Use verified Garry's Mod APIs and engine globals.
- Preserve client, server, and shared execution realms.
- Preserve module-loading behavior, including `include`, `AddCSLuaFile`, and `require`.
- Preserve hook names, network message names, payload formats, and hook argument contracts.
- Do not remove code solely because it appears unused; Garry's Mod may call it dynamically.
- Avoid unnecessary global variables and unrelated refactoring.

## Jailbreak Gameplay Preservation

Lint fixes must not unintentionally change:

- Prisoner and guard roles, teams, and permissions.
- Round starts, round endings, win conditions, and cleanup.
- Spawning, death, spectating, and respawning.
- Last Request systems, eligibility, and participation.
- Weapons, damage, loadouts, and restricted actions.
- Free days, special events, and round modifiers.
- Administrative commands and permission checks.
- Timers, hooks, player disconnect handling, and entity cleanup.
- Server-authoritative decisions and client/server communication.

If a warning involves gameplay logic, investigate its context before changing it. Prefer the smallest behavior-preserving fix.

## Scope Restrictions

- Limit changes to files relevant to the linting task.
- Do not modify unrelated user changes.
- Do not introduce dependencies or unnecessary tooling.
- Do not perform unrelated cleanup, formatting, or refactoring.
- Do not rewrite working systems to satisfy stylistic preferences.

## Verification

After editing:

- Rerun GLuaLint over the same workspace scope.
- Inspect the complete diagnostic output.
- Check for new lint issues and syntax errors.
- Fix regressions introduced by your changes.
- Summarize files changed, issues resolved, and remaining diagnostics.
- Distinguish verified results from checks that could not be performed.
