"""Reagent Run Forever in combat: the whole add-on against game.py and combat.py.

    python tools/test_combat.py [path to another copy's ReagentRunForever.toc]

Nothing it reads is hidden in combat, so this is about its popup (which waits for the fight to end), what's saved,
and actions the game blocks.
"""
import pathlib
import sys

from game import Game, Tests, clean

TOC = pathlib.Path(__file__).resolve().parent.parent / "ReagentRunForever" / "ReagentRunForever.toc"
if len(sys.argv) > 1:
    TOC = pathlib.Path(sys.argv[1])

# A mage who can teleport, with `runes` Runes of Teleportation: 10 is a full stock, below 2 is low.
WORLD = r"""
runes, bought = 10, 0
StaticPopupDialogs = {}
C_SpellBook = { IsSpellKnown = function(id) return id == 3561 end }
C_Item.GetItemCount = function(id) return id == 17031 and runes or 0 end
C_Item.GetItemNameByID = function(id) return "Item" .. id end
function IsLoggedIn() return true end
function GetMerchantNumItems() return 1 end
function GetMerchantItemID() return 17031 end
function GetMerchantItemInfo() return "Rune", 1, 1000, 1, -1, true, true, false end
function GetMerchantItemMaxStack() return 20 end
function BuyMerchantItem(_, n) runes = runes + n; bought = bought + n end
function StaticPopup_Show() end
function GetCoinTextureString(copper) return copper .. "c" end
function StaticPopup_Hide() end
function Popup() local f = rawget(_G, "ReagentRunForeverPopup") return f ~= nil and f:IsShown() end
function Everything()
  EveryEvent(); Tick(5); EveryClick(); Tick(1)
  for _, c in ipairs({ "", "list", "check", "talent", "set teleportation 20 5", "warn", "warn", "auto", "auto",
    "unmute", "floor 0", "route", "help" }) do Command(c) end
  Tick(1)
end
"""
ABSENT = ["ReagentRunForeverCharDB", "Polestar"]
tests = Tests()


def reagents(**how):
    return Game("ReagentRunForever", TOC, absent=ABSENT, setup=WORLD, **how)


CALM = reagents().start()
CALM.lua.execute("Everything()")


@tests.case("out of combat it runs clean, and a low reagent pops up")
def calm():
    assert not CALM.errors(), "\n".join(CALM.errors())
    game = reagents().start()
    game.lua.execute("assert(not Popup(), 'popped up with a full stock')"
                     "runes = 1; Fire('BAG_UPDATE_DELAYED'); assert(Popup(), 'no popup')")


@tests.case("everything it does in combat")
def fight():
    game = reagents().start()
    game.lua.execute("EnterCombat(); runes = 1; Everything(); LeaveCombat(); Tick(1)")
    clean(game)


@tests.case("logging in during a fight, nothing saved yet")
def login():
    game = reagents(combat=True).start()
    game.lua.execute("runes = 1; Everything(); LeaveCombat(); Tick(1)")
    clean(game)


@tests.case("the popup waits for the fight to end")
def waits():
    game = reagents().start()
    game.lua.execute("""
      EnterCombat(); runes = 1; Fire("BAG_UPDATE_DELAYED"); assert(not Popup(), "popped up in combat")
      LeaveCombat(); assert(Popup(), "never popped up")
    """)
    clean(game)


@tests.case("topped up before the fight ends: no popup")
def topped_up():
    game = reagents().start()
    game.lua.execute("""
      EnterCombat(); runes = 1; Fire("BAG_UPDATE_DELAYED"); runes = 10; Fire("BAG_UPDATE_DELAYED")
      LeaveCombat(); assert(not Popup(), "popped up with a full stock")
    """)
    clean(game)


@tests.case("a /reload in combat doesn't lose a warning that was still waiting")
def reload():
    game = reagents().start()
    game.lua.execute("EnterCombat(); runes = 1; Fire('BAG_UPDATE_DELAYED'); Fire('PLAYER_LOGOUT')")
    saved = game.lua.eval("ReagentRunForeverCharDB.warned[17031] and 'true' or 'nil'")
    again = reagents(combat=True).start(
        f"runes = 1; ReagentRunForeverCharDB = {{ warned = {{ [17031] = {saved} }} }}")
    again.lua.execute("Tick(5); LeaveCombat(); assert(Popup(), 'the player was never told')")
    clean(again)


@tests.case("a vendor visit in combat still restocks")
def vendor():
    game = reagents().start()
    game.lua.execute("EnterCombat(); runes = 1; Fire('MERCHANT_SHOW'); RunTimers(); Fire('MERCHANT_CLOSED')")
    game.lua.execute("assert(runes == 10, 'has ' .. runes); LeaveCombat(); assert(not Popup())")
    clean(game)


@tests.case("the options stay shut in combat, and say why")
def options():
    game = reagents().start()
    game.lua.execute("EnterCombat(); Command('')"
                     "assert(table.concat(PRINTED, '\\n'):find('during combat'), 'said nothing')")
    clean(game)


if __name__ == "__main__":
    sys.exit(1 if tests.run() else 0)
