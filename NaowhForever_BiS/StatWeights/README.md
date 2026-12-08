# Stat Weights

What each stat is worth to your spec, and so how much stronger an item makes you over what
you wear. Every spec has default weights; players change any of them in its window (the
scales on the BiS List's title bar), and only their changes are kept, for the account. Off by default.

- **Always on, for the BiS List:** its best enchant per slot and the upgrade percent on each
  BiS and on Run Next use these weights (yours where you changed them).
- **On (Upgrades on Tooltips):** a line on the tooltip of gear that is an upgrade for your spec,
  in its name: "Fire: (arrow) +9% upgrade", and under it what the item is weighed against.
  Nothing on gear that is not one, nor on gear you cannot wear (any armor up to your class's heaviest
  at your level counts: a druid's cloth does, mail does not; `Items.ClassCanWear`). A ring or trinket is weighed against the weaker of the two
  you wear, a two-hander against both hands. While you hold a two-hander, a one-hander or an
  off-hand item is weighed with the best item in your bags for the other hand, and the line
  names it: "+4% upgrade (dot) Combat (dot) with Thrash Blade". With the Market's Include Bank on,
  your bank as last seen is searched too: "with Thrash Blade in your bank".
- **On (All Specs on Tooltips):** that line for each of your class's specs, each by its own weights:
  yours first (with its mana line), then every other spec the item is an upgrade for, in the class's
  order. Upgrade Marks and the BiS List stay on your spec.
- **On (Percent of Item Replaced):** every upgrade percent (tooltips, Upgrade Marks, the BiS List, the
  Dungeon Journal, the Market) is the gain over what the item replaced is worth, not over your whole
  character, so the numbers read bigger. Where nothing is worn, it stays the whole-character percent.
- **On (Upgrade Marks):** the arrow and percent on the item itself, no hover needed: quest rewards
  (at the quest giver and in the quest log and map), merchants, the loot window, loot rolls and the
  auction house's browse list. Among two or more reward choices, a gold coin marks the one that
  sells for most.
- **On (Healer Mana):** for a healer, Intellect and Spirit are worked out from your own mana instead
  of typed: Spirit from your regen while casting, Intellect from its mana over the Fight Length you
  pick and from its spell crit. Mana every 5 sec stays your number and prices both.
- **On (Mana Upgrades):** for a healer, a second tooltip line under the upgrade one when gear gives
  you more mana over a fight: "+6% mana", how much more than your mana gives now. It counts mana
  only, in Mana every 5 sec: Spirit's regen while casting, Intellect's 15 mana over the Fight Length.

- **On (Plan for Other Characters):** each character keeps what it wears, its level, class, spec and
  stats when you play it, and a button on the BiS List's, the Stat Weights window's and the Market's
  Upgrades title picks one of your other characters to plan for. The BiS List then shows that
  character's lists, gear and upgrades, the Stat Weights window its class's specs, and the Market's
  Upgrades what beats its gear at its level. The pick lasts while one of those is open.

Your spec is Automatic: the talent tree you spent the most points in (Forever keeps one spec
per class, its three trees as the talent tree's groups, read as its own talent frame reads
them), or the one you pick. Each character keeps its own pick.

The switch and your spec are a card on the BiS List's settings page. The window has a switch
between your class's specs and a sample of the tooltip line (on a spec that is not yours, which spec the
tooltips use instead, and a link to make the one shown yours); on the left only the stats the spec
uses, each a bar (how much it counts next to the others) and a number to type over, percents
and weapon dps under their own title, a changed one marked with its own reset. 0 takes a stat
off; Add a stat puts one on at 0 for your number. On the right, your BiS list's best upgrades
by these weights, so a change shows what it does. Import, Export and Reset are on its title bar. Export copies your changes as a line (`NFSW1:spec:stat=value,...`, only
what differs from the defaults); Import takes one, a WoWSims EP export (Stat Weights, Copy to
Current EP, Export), or a Pawn string from a healer weights addon, which replaces
the spec's weights. An enchant's weapon damage is worth a
point of dps over the weapon's speed, so it has no weight of its own.

Each spec can keep several named weight profiles. The Profile link over the weights picks the one
in use (Default is the weights you had before profiles), makes a new one from the weights shown,
deletes the one in use, copies them as a Pawn scale (Export as a Pawn Scale), and, while the Pawn
addon is loaded, turns any of Pawn's shown scales into a profile (Use a Pawn Scale).

Forever's gear carries hit, crit, haste, expertise, dodge and block as ratings, read as their
percent (10 hit rating is 1%; `PER_PERCENT` in `StatWeights.lua`). Hit and crit are one rating each
for weapons and spells alike, so a hit item counts for Hit % and Spell Hit %, and a crit item
for Crit % and Spell Crit %: a spec weighs the one it uses.

The defaults are simmed on MythicSim's Forever engine (dated in the window's footer), each spec with
Wowhead's raid talents, best-in-slot gear, enchants and race. Healers are priced by what each stat
adds to their healing and mana, fed with the sim's healing per spell; a healer can still import
weights measured from their own fights, or turn on Healer Mana. Arms, Marksmanship and Survival
keep MythicSim's published weights until they are simmed, and Fury keeps its previous hit so it
stays above Arms'. Beast Mastery keeps its previous Attack Power: the sim counts it for melee only,
but an Attack Power item raises ranged attack power too.

The percent is the item's weighted stats minus what you wear there, over what your stats are
worth now (your five stats as the game sums them, the rest from your gear; a weapon's damage
per second counts too, the off hand's at half, a hunter's ranged weapon's instead). Hit counts
only up to the hit cap, your talents' and race's hit included: 8% for attacks (27% with a weapon
in each hand), 17% for spells. The BiS List's Gear Score card shows only the hit that counts. An
estimate: it orders upgrades, it does not promise a number on a meter.

## Layout

```
StatWeights/
  StatWeights.xml      what loads, in order (the addon's BiS.xml includes it)
  Data/Defaults.lua    each spec's default weights, simmed (ns.StatWeightDefaults)
  Data/IntPerCrit.lua  a healer class's Intellect per 1% spell crit, by level (ns.StatWeightIntPerCrit)
  StatWeights.lua      its settings, the stats and the game's keys for them, specs, your talents' spec,
                       your changes and weight profiles (ns.StatWeights)
  Worth.lua            an item's stats and worth, your power, the gain and best gain (SW.Gain, SW.BestGain)
  Healer.lua           Healer Mana: a healer's Intellect and Spirit from its own mana (SW.Healer)
  Plan.lua             Plan for Other Characters: each character's gear, level, spec and stats, its owned
                       items, and who is planned for (SW.PlanFor, SW.PlanMenu, ns.PlanGearFor)
  Sharing.lua          a spec's weights as a line, and back, a simulator's export, and Pawn's scales
                       (SW.Export, SW.Import, SW.ExportPawn, SW.PawnScales, SW.UsePawnScale)
  Tooltip.lua          the tooltip line, installed the first time the module is turned on
  UI/Marks.lua         Upgrade Marks on quest rewards, merchants, loot, rolls and the auction house
  UI/PlanButton.lua    the title bar button that picks who gear is planned for (SW.PlanButton)
  UI/Window.lua        its window: your spec's stats as bars and numbers, your best upgrades, reset, share
  UI/SettingsPage.lua  its card on the BiS List's settings page: the switches, your spec, the fight length
```

## I want to change...

| What | Where |
| --- | --- |
| A spec's default weights | `Data/Defaults.lua` (its role's, then the spec's own) |
| A stat players can weigh | `STATS` and `GAME_KEYS` in `StatWeights.lua`, and its group in `UI/Window.lua` |
| The tooltip line | `Tooltip.lua` |

## Why

- The defaults are for level 60, measured in the spec's anchor at 1: its main stat for a fighter,
  Spell Damage for a caster, Healing for a healer, Stamina for a tank. A percent is worth that many
  anchor points per 1%, and dps a point of a weapon's damage per second (14 attack power's worth).
- `PER_PERCENT` is a rating's points per 1% at 60, as the game's tooltips read them (10 hit rating is
  "1.0%"); the weights are per 1%.
- `HIT_CAP` is the hit that stops misses on a raid boss (level 63) at full weapon skill: 8% for
  attacks, 17% for spells, as Forever's character sheet gives them (build 1.60.1.70938) and
  MythicSim's sim uses; `DUAL_WIELD_HIT_CAP` (27%) is where a second weapon's white swings stop
  missing. Your hit now is the character sheet's (`GetCombatRatingBonus` plus `GetHitModifier`,
  `GetSpellHitModifier`, the numbers MythicSim's export reads as your talents' hit; a hunter's
  ranged, `GetRangedHitModifier`), so set bonuses and enchants fill the cap too and gear past it is worth nothing. Above 8%
  with two weapons hit keeps its full weight to 27%, as the weight was simmed with; a hunter's
  melee weapons don't raise it, and a two-hander for both hands is weighed against 8%.
- Your gear's hit and your talents' are read with your power, while your stats are not secret; a
  gain in combat counts against the hit last read.
- A weapon's damage per second counts whole in the main hand, half in the off hand, and a hunter's
  ranged weapon's only. `SPEED` (2.6) stands in when the game has no weapon speed to give.
- A druid's Feral tree is weighed for damage; a bear picks Feral Tank by hand. Forever keeps one spec
  per class and its three classic trees as the talent tree's groups, which its own talent frame reads
  the same way (`C_Traits`' group display and currency info); read once, and again after a talent
  change or a dual spec switch (`ACTIVE_TALENT_GROUP_CHANGED`, which Forever's own paper doll refreshes
  on, and `ACTIVE_COMBAT_CONFIG_CHANGED`, when the active config ID the read uses moves, in case that
  comes after the switch). A different spec redraws everything weighed by it.
- The spec you weigh by: the one picked on the page, else your talents' (Automatic), else your BiS
  list's, else your class's first.
- Your changes are kept only where they differ from the default (closer than `SAME` is the default).
- An item's stats are read once, at most `CACHE_MAX` items; then the cache starts over, so hovering
  everything stays bounded.
- While the game keeps your stats secret, a gain is measured against your stats' worth and weapon
  speeds from just before; they are forgotten when your gear or level changes, so no gain is shown
  from numbers that no longer hold.
- Under `MIN_GAIN` (half a percent) is no upgrade. A ring or trinket is weighed against the weaker of
  the two you wear, a two-hander against both hands. A weapon is weighed in the off hand only when
  `CanDualWield`. The game files a cloak under cloth; everyone wears one, so its subclass is read as
  0 for the class rules.
- An item for one hand costs you the two-hander you hold, so it is weighed with a partner for the
  other hand: the best in your bags that your class can use, and for a weapon in the off hand only
  when `CanDualWield`. Both hands' best and next best (for when the item hovered is itself the best)
  are found in one pass over your bags, kept per set of weights, and read again only after
  `BAG_UPDATE`, `BAG_UPDATE_DELAYED`, a gear change, a level or learning to dual wield; your bags
  are never read while you hold no two-hander. The bag events are registered on the first such
  pass. A pass that met an item the game had no data for yet listens for `GET_ITEM_INFO_RECEIVED`
  once, so the pass is made again when it arrives. A partner is always an item you have: two new
  items offered together do not pair with each other, and a second copy of the item hovered is not
  its partner. The pair's hit is counted against one cap together (the partner in the off hand sets the
  dual-wield cap). Partners are ranked by their own worth, so when the best adds nothing past the cap
  the next best is tried, and one that adds no more than `SAME` is left off the line.
- The bank can be read only while it is open, so a bank partner comes from the Market's copy of it
  (`Market.Bank.Items`), read only when the Market is loaded and its Include Bank is on; without it
  only your bags count. That copy has item IDs alone, so a random-stat item there is weighed without
  its suffix. A copy of the same item in your bags is named there, not in the bank. The pass is made
  again when the Market looks at the bank again (`Items`' third value counts its looks), as well as
  after the bag events.
- Percent of Item Replaced divides by the worth of what leaves (both hands for a two-hander, the
  two-hander for an item paired with a partner); with nothing worn there is nothing to divide by, so
  the whole-character percent stands. Turning it on or off is a weights change (`SW.Notify`), so every
  list of upgrades is weighed again. `SW.Gain` returns the base it divided by, so `SW.BestGain` picks the
  slot that gains the most worth, not the bigger percent of a smaller base, and the BiS List's Run Next
  adds up whole-character gains (`B.Upgrades.Read`'s second table), never percents of different items.
- The Gear Score card's hit and spell hit rating are counted with `SW.CountHit`: a caster's hit rating
  first, then spell hit rating in what is left under the 17% cap, so the two never count the same
  headroom twice. The BiS List (and the card with it) redraws on `TRAIT_CONFIG_UPDATED` and `ACTIVE_TALENT_GROUP_CHANGED`, since talent hit
  moves the cap's headroom; the card is repainted on every redraw, and the model dressed again only
  when your gear or picks change.
- A spec with a gear set (picked in the Gear Sets window's More menu) is weighed against that set on the
  tooltip, not against what you wear: "+12% upgrade (dot) Holy against Healing". The set's line shows even
  with All Specs on Tooltips off. A set you wear is what you wear, so it changes nothing. The set's
  items stand in for what you wear only while that line is worked out (`Items.PlanFor`, as Plan for Other
  Characters does), and only for your own character; your power is still read from what you wear. Your hit for
  the cap moves by the set's hit less what you wear (`SW.WeighAgainst`). The set
  keeps item IDs, so an item of it that is not worn is weighed without its random suffix. Upgrade Marks and
  the BiS List stay on what you wear. Needs Gear & Trinkets on.
- The comparison tooltips beside an item's (what you wear) have no `GetItem` on this client: those go
  by the ID. An item's own link is read where there is one, for its random stats.
- A profile is a set of changes, as the weights always were: the one in use stays in `statWeights`, so
  everything that reads the weights is unchanged, and the others wait in `statWeightProfiles[spec].saved`
  (the Default's under `""`). Switching parks the one in use there and moves the picked one in. A profile
  with no changes keeps `{}` so it is not lost. Profiles are kept for the account, as the changes are.
- Export as a Pawn Scale writes the weights the tooltips use (Healer Mana's worked-out ones included)
  as a Pawn scale tag, `( Pawn: v1: "<profile or spec>": Class=<class>, Stat=value, ... )`, in Pawn's stat
  names, to three decimals (Pawn reads no exponent) and without a stat at 0. A hunter's weapon dps is
  `RangedDps`, anyone else's `MeleeDps`. Hit and Spell Hit go out summed as `HitRating`, Crit and Spell
  Crit as `CritRating`: Pawn on Forever folds `SpellHitRating` and `SpellCritRating` into those, keeping
  only the larger, where a hit or crit item counts for both of ours. Our own Import reads it back.
- On Forever, Pawn reads hit, crit and haste as their percent ("1%" is 1), as its own Forever scales are
  written, so its rating weights are per 1%, as ours are, and are taken as they are.
- Pawn is read only through its public API, never its code or saved data: `PawnIsReady`,
  `PawnGetAllScalesEx` (its shown scales only) and `PawnGetAllStatValues`, called when the menu opens
  or a scale is picked, while `C_AddOns.IsAddOnLoaded("Pawn")`. Its license allows no derivative
  works, so nothing of it is copied. A scale becomes the profile "Pawn: <scale>" (the name is the same
  in every language, so reading it again updates that profile), each stat through the import's names
  (a spell and a melee version summed), Pawn's unusable marks (negative) and stats we have none of left out.
- A simulator's export is WoWSims' EP export: `( <tool>: v1: "Name": Class=Rogue, Agility=2.1, ... )`.
  A spell and a melee version of a stat count for the one we have, summed; keys we have no stat for
  are left out, and a hunter's weapon is its ranged one.

- The defaults convert the sim's EP (per point) to ours: each over the spec's anchor, a rating times
  its points per 1%. MythicSim's pages give the same ratings per 1% as `PER_PERCENT` (hit, spell
  hit, haste and expertise 10; crit and spell crit 14), and they measure the same at every level
  on Forever, so they do not scale with level.
- A tank's simmed weights are its threat table; the sim does not score survival, so Stamina,
  Armor, Defense, Dodge, Parry and Block keep ours, and the threat stats are scaled to meet them at
  the spec's previous Strength (Agility for the bear).
- Where the simmed build was at the hit cap (hit, spell hit, Mana per 5 sec. or Spirit measured
  zero), the previous weight stays, since a player short of the cap or of mana still gains from
  it. Spell penetration, Mana and Feral Attack Power have no stat here and are left out, and so is
  a negative weight.
- MythicSim's Weapon damage is a point of damage a swing: a weapon's dps weight is it times
  `SPEED` (2.6), two thirds of it for a rogue's two weapons, since the off hand counts half.
- Healer Mana's Spirit is 0.25 mana a second a point under 50 Spirit and 0.125 from 50, as
  measured on Forever, times the share of it you keep while casting
  (`GetManaRegenFromSpirit`'s second value over its first), times 5 for Mana every 5 sec.
  Its Intellect is 15 mana (`MANA_PER_INTELLECT`) spread over the fight, plus 1% spell crit per
  `Data/IntPerCrit.lua`'s Intellect, between its levels in a straight line. Both read only while
  your stats are not secret; in combat the last reading stands. An Intellect or Spirit you set or
  import yourself is never worked out over.
- A healer weights export from before 13 Nov 2026 names its crit rating per point (`SpellCritRating`)
  where every other import is per 1%; its `SpellHaste` key, which no simulator uses, tells it apart,
  and its crit is read times 14. Its newer export uses Pawn's `CritRating` and `HasteRating`, per 1%.
- A caster's import (a spec weighing Spell Crit over Crit, so every healer) reads crit and hit as Spell
  Crit and Spell Hit, the ones it is weighed by and Healer Mana prices Intellect's crit with: a Pawn
  string names them `CritRating` and `HitRating`. A hunter's melee weapon dps is left out.
- Upgrade Marks hook the game's own painters once, on first enable: `QuestInfo_ShowRewards`,
  `SetItemButtonQuality` (the quest and loot buttons, again when an item's data arrives late),
  `MerchantFrameItem_UpdateQuality` and `GroupLootFrame_SetupItemDisplay`. The auction house's
  `AuctionHouseTableCellItemDisplayMixin.UpdateDisplay` is hooked when its addon loads: a cell takes
  the mixin when it is made, so one made before the hook (Upgrade Marks turned on with the auction
  house already opened) is marked only after a reload. An auction row has only its item's ID, so a
  random-stat item there is weighed without its suffix.
- An auction row's icon is 14px, too small for the percent: it sits left of the icon in 10pt
  (`ROW_TEXT_SIZE`), where the price column leaves room, with an 8px arrow (`ROW_UP`) and no shade.
  The name starts 4px right of the icon, so nothing fits on that side.

- Plan for Other Characters writes into the same record per character as QoL's Characters
  (`characters`, by GUID), with its own part under `plan`: class and race IDs, the character's key for
  its spec pick and BiS lists, its talents' spec, whether it can dual wield, its five stats, hit and
  weapon speeds. Stats are read only while they are not secret; the logout reads them once more. The
  weights are the account's already, so they are not copied.
- While another character is picked (`SW.Planned`), every read of the player goes through it: class,
  level, faction, race, dual wield (`SW.Class` and the rest), what is worn (`Items.WornLink`,
  `Items.WornID`) and what is owned (`Items.Owned`, `Items.Kept`: its gear, and its bags, bank and mail
  from Mail & Alts' Alt Item Counts when that kept them). The pick is one for the whole addon, so while
  it is set, tooltips, Upgrade Marks, the BiS marks and the character sheet's spec follow it too (the
  upgrade line names the character); closing the last window with the button picks you again
  (`UI/PlanButton.lua`), except while the BiS List steps aside for the map or the Journal. Healer Mana and Mana Upgrades read
  your own mana, so they are off for another character, and no partner for a two-hander is looked for
  in its bags, which are known only as counts.
- The BiS List's model is yours, so it is left empty for another character.

## Checking

- `lua Tools/regression/test-stat-weights.lua`: the defaults (every spec, its anchor, ranges,
  ratings), your changes and new defaults, weight profiles, Pawn scales out and in, sharing, the gain math, the hit cap, a pair against a two-hander
  and its one read of your bags, the tooltip line and its
  hook only once on, a spec's line against its gear set, the window, Healer Mana, a healer's measured export and Mana Upgrades.
