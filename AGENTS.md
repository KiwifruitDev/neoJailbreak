# AGENTS.md

## Project Overview

This project is a Garry's Mod Jailbreak gamemode written in GLua.

```plaintext
C:\Program Files (x86)\Steam\steamapps\common\GarrysMod\garrysmod\addons\jailbreak\gamemodes\jailbreak
```

All Lua code must follow Garry's Mod's GLua dialect and APIs. Do not assume that standard Lua, LuaJIT, or Roblox Luau conventions are interchangeable with GLua.

## Linting Requirements

- Use `glualint` to identify lint errors and warnings.
- The workspace-root `glualint.json` is the authoritative lint configuration.
- Do not modify, replace, or bypass `glualint.json` to make lint results pass.
- Do not disable rules, add unnecessary inline suppressions, or weaken lint settings.
- Fix the underlying cause of each lint issue wherever possible.
- Do not assume a warning is a false positive without investigating it.
- Run GLuaLint again after changes and verify that the issues have actually been resolved.
- Continue until all actionable lint issues are fixed, or document the specific issues that cannot safely be resolved.
- Check for regressions and newly introduced warnings after every significant batch of fixes.

## Autonomous Lint-Fixing Workflow

When asked to fix lint issues:

1. Inspect `glualint.json` and identify the project's enabled rules.
2. Run GLuaLint across the relevant Lua files in the workspace.
3. Collect and categorize all reported errors and warnings.
4. Fix issues across all affected files, not just the currently open file.
5. Preserve existing behavior and make the smallest reasonable changes.
6. Rerun GLuaLint across the same scope.
7. Repeat until clean or until remaining issues require clarification.
8. Summarize the changes, verification results, and any remaining issues.

Prefer batching independent, mechanical fixes together. Investigate warnings that could indicate actual bugs before modifying code.

Do not claim that linting passed unless the command was actually run and its output verified.

## Garry's Mod and GLua Conventions

- Use valid GLua syntax and APIs.
- Respect server, client, and shared execution realms.
- Preserve `AddCSLuaFile`, `include`, `require`, and module-loading behavior.
- Preserve hook names, hook arguments, and hook execution order.
- Preserve network message names, payload types, and send/receive contracts.
- Preserve entity, weapon, gamemode, and scripted object registration.
- Respect Garry's Mod userdata, engine-provided globals, and engine-specific APIs.
- Do not replace GLua APIs with standard Lua equivalents without verifying compatibility.
- Avoid introducing unnecessary global variables.
- Follow existing naming, formatting, and architectural conventions unless the lint configuration explicitly requires otherwise.

## Jailbreak Gameplay Safety

This is a gameplay gamemode. Lint fixes must not unintentionally alter game mechanics.

Pay particular attention to:

- Prisoner and guard roles, teams, and permissions.
- Round lifecycle, initialization, cleanup, and win conditions.
- Player spawning, death, spectating, and respawning.
- Weapons, loadouts, damage handling, and restricted actions.
- Last Request (LR) systems and their participation rules.
- Events, free days, round modifiers, and persistent round settings.
- Player commands, chat commands, and administrative permissions.
- Server-authoritative gameplay decisions and client/server communication.
- Timers, hooks, entity cleanup, and player disconnect handling.

Do not change gameplay logic merely to silence a warning. If a lint fix could change behavior, investigate the surrounding code and make the safest behavior-preserving correction.

## Scope and Change Control

- Work within the existing gamemode workspace.
- Do not modify unrelated projects, dependencies, assets, or configuration files.
- Do not perform broad refactors while fixing lint issues.
- Do not rename public functions, hooks, network messages, files, or identifiers unless required to resolve a verified issue.
- Do not delete code merely because it appears unused; investigate whether it is called dynamically or by the engine.
- Do not invent replacement APIs or assume engine behavior.
- Do not overwrite unrelated user changes.
- Avoid adding new dependencies or scripts when the existing GLuaLint executable is sufficient.

## Verification and Reporting

After fixing issues:

- Run GLuaLint on the entire intended Lua scope.
- Verify that the command exits successfully and inspect its output.
- Check for syntax errors and newly introduced diagnostics.
- Report the number and types of issues fixed when the output supports those counts.
- Identify any remaining warnings, tool failures, or uncertain fixes.
- Clearly distinguish verified results from checks that could not be performed.

The goal is a clean lint run with minimal, safe changes and no intentional gameplay regressions.
