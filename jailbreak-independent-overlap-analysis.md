# Independent feature overlap: NeoJailbreak and Pus's Jailbreak

## Scope and method

This comparison uses the feature inventories in
[`neojailbreak/justanotter_jailbreak_changes.md`](./neojailbreak/justanotter_jailbreak_changes.md),
[`neojailbreak/neojailbreak_features.md`](./neojailbreak/neojailbreak_features.md),
and
[`pusjailbreak/Pus-JAILBREAK-FEATURES.md`](./pusjailbreak/Pus-JAILBREAK-FEATURES.md).
For NeoJailbreak, both the Just an Otter changes and the later NeoJailbreak
changes are considered.

The similarities below are evidence of overlapping features, not proof of
independent authorship or implementation. The inventories describe different
projects/lineages, but establishing whether code or ideas were shared would
require checking source history and implementation details. "Same" means the
documented player-facing capability is substantially alike; "partial" means
the feature area overlaps while scope or behavior differs.

## Substantial overlaps

| Feature area | NeoJailbreak | Pus's Jailbreak / Takebreak | Assessment |
| --- | --- | --- | --- |
| Warden-controlled script days | The warden can activate registered script days; Gang War Day is the implemented NeoJailbreak example. | The warden can choose from ten script days, with timing, cooldown, permission, and map restrictions. | **Same system concept, different breadth and modes.** |
| Guard zones | SuperAdmins can place and resize map-configurable guard-only zones with the physgun; zones are saved per map and notify players on entry/exit. | SuperAdmins can define resizable guard-zone volumes with physgun handles, save them per map, and update player state/notices on entry/exit. | **Strong overlap.** The documented capabilities are very close. |
| Guard friendly-fire control | A warden control toggles guard-friendly fire. | Warden controls include switching PvP/friendly-fire rules during play. | **Strong overlap.** |
| Warden-spawned utility objects | Warden controls spawn ammo boxes, crates, blockades, and hotdogs. | Warden controls spawn the same kinds of objects, including ammo boxes, crates, blockades, and hotdogs. | **Strong overlap.** Pus additionally caps spawns and includes other spawnable objects. |
| Warden map markers and voice cues | Pointer/marker actions have coach-style voice cues. | Five marker types (move, attack, investigate, line up, avoid) have corresponding coach cues and expire after two minutes. | **Partial overlap.** Shared marker/cue behavior; Pus documents more marker types and lifecycle detail. |
| Killstreak tracking and presentation | Tracks kills, resets on spawn, displays a counter, and announces streak milestones/deaths. Later NeoJailbreak no longer requires the Pointshop kit to operate the feature. | Tracks and displays streaks, announces them, awards points, and can grant health/speed; killing a streaking player can also reward points. | **Partial overlap.** Tracking and announcements overlap; Pus adds gameplay rewards and modifiers. |
| Weapon pickup/drop | Added weapon pickup/drop controls and related selection HUD support. | Extends pickup/drop rules for its equipment and updates weapon-selection HUD support. | **Strong overlap in capability;** the weapon sets and rules differ. |
| Custom HUD, scoreboard, and audio | Adds team/role-oriented health and armor presentation, round indicators/timers, scoreboard streak information, and custom event/death/win audio. | Adds a rebranded HUD/scoreboard, health/armor/ammo/streak information, spectator indicators, and custom sounds. | **Partial overlap.** Both substantially customize presentation, but the exact displays and UX differ. |
| Map-aware gameplay | NeoJailbreak supports map-configurable zones, dynamically placed Detectives, navmesh-derived intro cameras, and map-specific logic. | Pus includes map-specific entity/door/team/equipment adjustments, round-start objects, and warden controls. | **Partial overlap.** Both adapt behavior to maps, using different documented systems. |

## Related, but not the same feature

- **NPCs and consumables:** NeoJailbreak has a Detective NPC and a hotdog
  entity; Pus has merchant/NPC interactions and edible hotdogs (and burgers).
  A shared NPC or food category does not imply the same interaction, role, or
  implementation.
- **Spectating:** NeoJailbreak adds automatic spectator mode, free-fly,
  roaming/following, and target cycling. Pus documents spectator labels and
  health/armor bars. These are complementary parts of a spectator experience,
  not equivalent feature sets.
- **Round and team rules:** Both games implement guard/prisoner rounds and
  warden rules, but those are core Jailbreak concepts. The inventories do not
  establish that the more specific rules or implementations match.
- **Weapons and combat:** Both projects extend weapons and combat, but the
  documented weapon families, powers, requests, and rules are largely
  project-specific.

## Summary

The clearest independent-looking parallels in the inventories are guard zones,
warden friendly-fire controls, script-day systems, warden-spawned objects,
map-marker cues, killstreak presentation, and weapon pickup/drop. Some of these
are close capability matches; others share only a broad feature area. Pus's
inventory generally describes a wider collection of script days, warden
controls, combat systems, equipment, and presentation features.

