# Pus's Jailbreak features to check against NeoJailbreak

## How to use this checklist

This is a gap checklist based on the feature inventories in
[`neojailbreak/justanotter_jailbreak_changes.md`](./neojailbreak/justanotter_jailbreak_changes.md),
[`neojailbreak/neojailbreak_features.md`](./neojailbreak/neojailbreak_features.md),
and
[`pusjailbreak/Pus-JAILBREAK-FEATURES.md`](./pusjailbreak/Pus-JAILBREAK-FEATURES.md).
An unchecked item means **not described in those NeoJailbreak inventories**;
it does not by itself prove the feature is absent from the current source.
Check the implementation before treating an item as a confirmed gap or
planning a port. Where NeoJailbreak has a related but narrower feature, that
distinction is noted.

## Round flow and maps

- [ ] Fretta gamemode voting, `ba_`/`jb_` map-prefix advertisement, and the
  end-of-map sequence that votes first on a gamemode and then that mode's map.
- [ ] Pus's specific setup, play, between-round, and round-count limits
  (15-second setup, 10-minute total timer, 10-second ended period, 1,000-round
  cap). NeoJailbreak has round timers, but these exact values are not in its
  inventories.
- [ ] Explicitly suppressing an automatic freeday when no warden claims the
  role during setup.
- [ ] The listed Pus per-map round initialization patches for entities, doors,
  team filters, and equipment, plus map-specific round-start merchants,
  weapons, vehicles, named NPCs, and warden actions. NeoJailbreak does have
  map-aware entities and map configuration, but not this documented set.

## Warden, team, and map controls

- [x] A Warden Gun that targets a player and opens that player's controls, using
  a server-selected target and a contextual menu.
- [x] Warden player-target health, pardon/KOS, and resign controls are
  available through NeoJailbreak's contextual Warden Gun menu.
- [ ] Pus's cosmetic face posing and abomination controls.
- [ ] Map-specific warden actions for cells, library, skylight, and armory.
  (NeoJailbreak documents door toggling and configurable zones, not these
  controls.)
- [ ] Guard/prisoner voice-hushing options.
- [ ] A once-per-round TV spawn and a cap on warden-spawned objects.
- [ ] Warden control of item pickup, including the documented server state
  toggle even though it is not exposed in Pus's current Warden menu.
- [ ] The complete Pus team join/switch path: team menu and chat commands,
  map-sensitive guard capacity, restricted-group guard exclusions, and
  operator/moderator force-swap permission.
- [ ] Steam family-sharing detection and application of restricted-group rules
  to detected shared accounts.

## Script days

NeoJailbreak documents a reusable script-day framework and Gang War Day, but
does not list the following Pus variants. Verify each against the source before
considering it missing:

- [ ] Slender
- [ ] Rocket Waltz
- [ ] Gnome
- [ ] Bird Dating RP
- [ ] Turtle Hostage
- [ ] Penguin
- [ ] Laser Warday
- [ ] Free-for-all
- [ ] Spy Party
- [ ] Duck

## Last requests and abilities

NeoJailbreak's inventories mention Last Request state/activation restrictions,
but do not describe these Pus options:

- [ ] Holy War
- [ ] Cat and Mouse
- [ ] Titan Warfare
- [ ] Tournament requests: Boxing, SWAT, No-scope Battle, and Shank, including
  one-opponent-at-a-time rounds and escalating stakes.
- [ ] The ultimate ability handler with rage/cooldown state and its eight
  abilities: Gloom, Rocket, Roar, Phantom, Berserker, Exoskeleton, Skillshot,
  and Counter.

## Combat and progression

- [ ] Killstreak rewards and progression: points per streak, health/speed
  rewards, and point rewards for defeating a streaking player. NeoJailbreak
  documents streak counters and announcements, not these reward mechanics.
- [ ] The additional Pus combat modifiers: regeneration, poison/illness, armor
  regeneration, disguise, knockback, vampire healing, thorns, and
  damage-type bonuses.
- [ ] Pus firearm spread/recoil and aiming modes, plus its modifier-driven
  fists damage/effects and alternate attack timing. NeoJailbreak has weapon
  and fists changes, but its inventories do not describe these mechanics.

## Weapons, equipment, NPCs, and pickups

- [ ] Pus weapon families not listed for NeoJailbreak: 9mm pistol, .357
  revolver, MP7/upgraded MP7, SPAS-12, Superdeagle, Strider gun, crowbar, and
  stun stick. (NeoJailbreak has other custom weapons; this is about these
  specific families.)
- [ ] Pus utility/novelty equipment not listed for NeoJailbreak: C4,
  explosive/flash/smoke grenades, tranquilizer, disguise and nurse kits, pills,
  colored drinks, rocket jumper, suicide bomb, psychokinesis, shoe cannon,
  tin can, hug weapons, and novelty melee weapons.
- [ ] Shady Merchant and Captain Dumbass proximity menus, point-based 9mm
  purchase and MP7 sale/upgrade, prisoner weapon theft/commandeering, and the
  novelty interaction that awards points.
- [ ] Pus-specific burger and shoe pickup interactions and custom grenade
  entities/particle effects. NeoJailbreak does have a hotdog, so the hotdog
  entity itself is an overlap rather than a gap.

## Interface, options, audio, and content

- [ ] Takebreak branding and the Pus refresh across HUD, scoreboard, menus,
  fonts, buttons, and frames.
- [ ] Pus-specific HUD elements: ammo, warden marker, Last Request
  participants, and Franklin's status during Turtle Hostage. NeoJailbreak has
  its own health/armor, round, and spectator presentation.
- [ ] Spectator player labels with team colors and health/armor bars. NeoJailbreak
  documents free-fly and target cycling, but not these spectator overlays.
- [ ] Target identification for disguised players, crimes, named NPCs,
  merchants, food, and weapon pickups.
- [ ] The information/options menu's round logs and aim, crouch, walk, Sobel,
  bloom, and third-person toggles.
- [ ] Player chatter/voice-line commands and the associated expanded
  notifications/voice-panel presentation.
- [ ] Pus's custom sound/particle set and expanded resource distribution for
  HUD, pointer, tutorial, weapons, and other custom content. NeoJailbreak has
  custom sound and Workshop-content documentation, but this specific content
  set is not described.

## Confirmed overlap—not checklist gaps

These Pus features have clear counterparts in the NeoJailbreak inventories and
are recorded here to avoid treating them as wholly missing:

- Guard zones saved per map and edited with physgun handles.
- Warden friendly-fire controls.
- Script-day registration/selection (the available modes differ).
- Warden spawning of ammo boxes, crates, blockades, and hotdogs.
- Warden map markers with coach-style voice cues.
- Killstreak tracking/announcements (Pus adds rewards).
- Weapon pickup/drop and related selection-HUD support.
