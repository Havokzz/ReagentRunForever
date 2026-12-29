# Changelog

## 1.1.1

- Fixed: the low reagent warning was lost if you did a /reload or logged out in combat before it popped up.

## 1.1.0

- Reagent Economy: with this legacy talent active, nothing is bought, tracked or warned about, since your class spells no longer need vendor reagents. Your settings come back if you remove the talent.
- `/rrf talent` shows whether Reagent Economy is detected.

## 1.0.0

- First release.
- Tops up your class reagents at any vendor that sells them, up to the amount you set. Ask-first and a gold limit are options.
- Warns you with a popup when a reagent runs low. It waits until combat is over.
- With Polestar installed, the popup's Route button opens a guide to the nearest vendor that sells it.
- Only tracks reagents for spells your character knows, and moves on to the new reagent when you learn a higher rank.
- Options page for each reagent's target and warning level: type `/rrf`.
