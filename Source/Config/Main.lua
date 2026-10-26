local Config = CobysLootSweeper.Config

---------------------------------------------------------------------------
-- Shared config base via CobySuite.Config.New
---------------------------------------------------------------------------
local base = CobySuite_CobysLootSweeper.Config.New({
  savedVariable = "COBYS_LOOT_SWEEPER_CONFIG",
  options = {
    SHOW_AT_MERCHANT = "showAtMerchant",           -- the Loot Sweeper button on the vendor window
    SHOW_AT_AUCTION_HOUSE = "showAtAuctionHouse",  -- open it beside the auction house when Sellables has items
    ANNOUNCE = "announce",                         -- a chat line when a run starts and ends
    STOP_AFTER_12 = "stopAfter12",                 -- pause selling after every 12 sales
    SKIP_TRADE_QUESTION = "skipTradeQuestion",     -- answer the game's "you could still trade this" for our sales
    BULK_CONFIRM = "bulkConfirm",                  -- ask before a bulk sale
    OFFER_TOAST = "offerToast",                    -- current content's Track this run? asks in a toast, not only in chat
    VERSION_CHECK = "versionCheck",                -- share the version with guild and group, a chat line when a newer one is out
  },
  defaults = {
    ["showAtMerchant"] = true,
    ["showAtAuctionHouse"] = true,
    ["announce"] = true,
    ["stopAfter12"] = false,
    ["skipTradeQuestion"] = true,
    ["bulkConfirm"] = true,
    ["offerToast"] = false,
    ["versionCheck"] = true,
  },
  -- Set refuses a failing value and InitializeData puts the default back for
  -- a failing saved one (a hand-edited or damaged file)
  validate = {
    ["showAtMerchant"] = { type = "boolean" },
    ["showAtAuctionHouse"] = { type = "boolean" },
    ["announce"] = { type = "boolean" },
    ["stopAfter12"] = { type = "boolean" },
    ["skipTradeQuestion"] = { type = "boolean" },
    ["bulkConfirm"] = { type = "boolean" },
    ["offerToast"] = { type = "boolean" },
    ["versionCheck"] = { type = "boolean" },
  },
  debug = CobysLootSweeper.Debug,
  bus = CobysLootSweeper.EventBus,
  event = CobysLootSweeper.Events.ConfigChanged,
  ensureTables = { "COBYS_LOOT_SWEEPER_WINDOW_STATE" },
})

-- Install onto CobysLootSweeper.Config namespace
Config.Options       = base.Options
Config.Defaults      = base.Defaults
Config.IsValidOption = base.IsValidOption
Config.CheckValue    = base.CheckValue
Config.Get           = base.Get
Config.Set           = base.Set
Config.Reset         = base.Reset

---------------------------------------------------------------------------
-- InitializeData: wraps base with addon-specific SavedVariable init
---------------------------------------------------------------------------
function Config.InitializeData()
  base.InitializeData()

  CobysLootSweeper.Debug.Log("CONFIG", "Config initialized")
end
