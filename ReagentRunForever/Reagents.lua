local ADDON, R = ...

-- Every vendor-sold class reagent, with the spells that use it. A reagent is tracked only once the
-- character knows one of its spells, and not when it knows a spell in `replacedBy`: a higher rank
-- that uses a different reagent (Rebirth rank 2 takes Stranglethorn Seed, not Maple Seed). The
-- check is per reagent, so a priest with Prayer of Fortitude rank 1 and Prayer of Spirit tracks
-- both candles.
--
-- Item IDs are checked against Polestar's Codex; the teleport spell IDs against Polestar's travel
-- data. The other spell IDs need confirming in game with /rrf check (see PLAN.md).
--
-- target: how many to top up to by default. The warning level defaults to about a quarter of it.

R.reagents = {
  -- Mage
  { item = 17031, name = "Rune of Teleportation", target = 10,
    spells = { 3561, 3562, 3563, 3565, 3566, 3567 } },
  { item = 17032, name = "Rune of Portals", target = 10,
    spells = { 10059, 11416, 11417, 11418, 11419, 11420 } },
  { item = 17020, name = "Arcane Powder", target = 20,
    spells = { 23028 } }, -- Arcane Brilliance

  -- Mage and priest
  { item = 17056, name = "Light Feather", target = 20,
    spells = { 130, 1706 } }, -- Slow Fall, Levitate

  -- Priest
  { item = 17028, name = "Holy Candle", target = 20,
    spells = { 21562 }, replacedBy = { 21564 } }, -- Prayer of Fortitude rank 1
  { item = 17029, name = "Sacred Candle", target = 20,
    spells = { 21564, 27681, 27683 } }, -- Prayer of Fortitude rank 2, Prayer of Spirit, Prayer of Shadow Protection

  -- Paladin
  { item = 17033, name = "Symbol of Divinity", target = 5,
    spells = { 19752 } }, -- Divine Intervention
  { item = 21177, name = "Symbol of Kings", target = 100,
    spells = { 25782, 25890, 25894, 25895, 25898, 25899 } }, -- the Greater Blessings

  -- Druid
  -- Rebirth ranks 1 to 5, one seed each
  { item = 17034, name = "Maple Seed", target = 5, spells = { 20484 }, replacedBy = { 20739, 20742, 20747, 20748 } },
  { item = 17035, name = "Stranglethorn Seed", target = 5, spells = { 20739 }, replacedBy = { 20742, 20747, 20748 } },
  { item = 17036, name = "Ashwood Seed", target = 5, spells = { 20742 }, replacedBy = { 20747, 20748 } },
  { item = 17037, name = "Hornbeam Seed", target = 5, spells = { 20747 }, replacedBy = { 20748 } },
  { item = 17038, name = "Ironwood Seed", target = 5, spells = { 20748 } },
  -- Gift of the Wild ranks 1 and 2
  { item = 17021, name = "Wild Berries", target = 20, spells = { 21849 }, replacedBy = { 21850 } },
  { item = 17026, name = "Wild Thornroot", target = 20, spells = { 21850 } },

  -- Shaman
  { item = 17030, name = "Ankh", target = 5,
    spells = { 20608 } }, -- Reincarnation
  { item = 17058, name = "Fish Oil", target = 5,
    spells = { 131 } }, -- Water Breathing
  { item = 17057, name = "Shiny Fish Scales", target = 5,
    spells = { 546 } }, -- Water Walking

  -- Rogue
  { item = 5140, name = "Flash Powder", target = 10,
    spells = { 1856 } }, -- Vanish

  -- Warlock
  { item = 5565, name = "Infernal Stone", target = 2,
    spells = { 1122 } }, -- Inferno
  { item = 16583, name = "Demonic Figurine", target = 2,
    spells = { 18540 } }, -- Ritual of Doom
}
