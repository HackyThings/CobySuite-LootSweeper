-------------------------------------------------------------------------------
-- CobysLootSweeper Settings Window
--
-- The suite's standard settings window (CobySuite.UI.CreateSettingsWindow),
-- the suite's standard size (680 x 480), built from the suite's styled rows:
-- categories Protection (then the suite's version check, its Updates
-- section), At the vendor, Auction house, Runs and Your lists; a Guide button
-- beside Defaults; staged edits that Apply writes through Config.Set, Undo
-- Edits, and Defaults. Built at load, so opening
-- it never creates frames in combat; the controls are painted from config on
-- every show, and a ConfigChanged event repaints an open window.
-------------------------------------------------------------------------------

local Config = CobysLootSweeper.Config
local Opt = Config.Options
local U = CobySuite_CobysLootSweeper.Utilities
local UI = CobySuite_CobysLootSweeper.UI

local ICONS = {
  shield = "Interface\\Icons\\INV_Shield_06", helm = "Interface\\Icons\\INV_Helmet_03",
  coin = "Interface\\Icons\\INV_Misc_Coin_02", bag = "Interface\\Icons\\INV_Misc_Bag_10",
  gold = "Interface\\Icons\\INV_Misc_Coin_17",
  scales = "Interface\\Icons\\INV_Misc_Note_01", map = "Interface\\Icons\\INV_Misc_Map_01",
}

local function HasAuctionator() return CobysLootSweeper.Prices.Installed("Auctionator") end
local function HasTSM() return CobysLootSweeper.Prices.Installed("TSM") end

-------------------------------------------------------------------------------
-- Categories
-------------------------------------------------------------------------------
local function BuildProtection(panel)
  panel:Section("What stays safe", { icon = ICONS.shield })
  panel:Bullets{ items = {
    { title = "Your items stay yours", icon = ICONS.shield, lines = {
      "Only proven run loot is sold. A mixed stack is never sold, even partly.",
      "Quest items, unopened loot and your saved equipment sets stay protected.",
    } },
    { title = "Useful unlocks stay Protected", icon = ICONS.helm, lines = {
      "Mounts, pets, toys and looks you haven't collected, recipes you can still learn, housing decor and anima stay protected.",
      "Not Protected releases the displayed copies. Use Protection Rules undoes it.",
      "Trade goods and unbound BoE items go to Sellables, even without an AH price.",
    } },
  } }
  CobySuite_CobysLootSweeper.VersionCheck.AddSettingsRows(panel, Opt.VERSION_CHECK)
end

local function BuildVendor(panel)
  panel:Section("The Loot Sweeper button", { icon = ICONS.coin })
  panel:Checkbox{
    key = Opt.SHOW_AT_MERCHANT, label = "Show the Loot Sweeper button on vendors",
    description = "It sits on the vendor window's edge while loot waits, and shimmers when there is loot you haven't looked at.",
  }
  panel:Section("Selling", { icon = ICONS.bag })
  panel:Checkbox{
    key = Opt.STOP_AFTER_12, label = "Pause every 12 sales",
    description = "The vendor's buyback only holds your last 12 sales; a pause lets you look before going on.",
  }
  panel:Checkbox{
    key = Opt.SKIP_TRADE_QUESTION, label = "Sell group-tradeable loot without the game's extra prompt",
    description = "Selling it gives up the time left to trade it to your group. Loot Sweeper answers only for the items it sells.",
  }
  panel:Checkbox{
    key = Opt.BULK_CONFIRM, label = "Ask before a bulk sale",
    description = "Bulk sell shows what it will sell either way; this adds one last question with the count and the gold.",
  }
end

local function BuildAuction(panel)
  panel:Section("Price sources", { icon = ICONS.gold })
  panel:StatusTiles{ columns = 2, options = {
    { title = "Auctionator", icon = ICONS.gold,
      state = function() return HasAuctionator() and "ok" or "off" end,
      description = function()
        return HasAuctionator() and "Found. Prices for the items it has seen." or "Not installed."
      end,
      tooltip = "Auctionator's prices count only for items it has seen; scan at the auction house to keep them fresh." },
    { title = "TSM", icon = ICONS.scales,
      state = function() return HasTSM() and "ok" or "off" end,
      description = function()
        return HasTSM() and "Found. Market estimates for Sellables." or "Not installed."
      end,
      tooltip = "TSM supplies market estimates. Loot Sweeper never lists auctions itself." },
  } }
  panel:Note{
    visibleWhen = function() return not HasAuctionator() and not HasTSM() end,
    text = "Without a price addon, Sellables still lists trade goods and BoE items; their AH prices are blank.",
  }
  panel:Section("At the auction house", { icon = ICONS.bag })
  panel:Checkbox{
    key = Opt.SHOW_AT_AUCTION_HOUSE, label = "Open beside the auction house when Sellables has items",
    description = "The window opens on Sellables.",
  }
end

local function BuildRuns(panel)
  panel:Section("Tracking", { icon = ICONS.map })
  panel:Note{ text = "Runs start by themselves in dungeons and raids from past expansions. Anywhere else, press Start Run in the window or type /ls start." }
  panel:Checkbox{
    key = Opt.ANNOUNCE, label = "Say in chat when a run starts and ends",
    description = "The end line sums up what is waiting.",
  }
  -- Current content asks in chat; this adds the toast with its buttons (Task #252)
  panel:Checkbox{
    key = Opt.OFFER_TOAST, label = "Ask with a notice in this season's dungeons, raids and delves",
    description = "Off: a chat line asks, and its [Track this run] link opens the choices. On: a notice near the top of the screen asks too, with the choices on it.",
    tooltip = "Loot Sweeper doesn't track this season's content until you say yes, so it asks first. Old dungeons and raids start by themselves and never ask.",
  }
end

local window = UI.CreateSettingsWindow({
  name    = "CobysLootSweeperOptionsWindow",
  title   = U.WrapColor(CobysLootSweeper.BRAND_COLOR, "Coby's Loot Sweeper") .. " Settings",
  icon    = CobysLootSweeper.ICON,
  config  = Config,
  size    = "standard",
  persist = {
    svTable = function() return COBYS_LOOT_SWEEPER_WINDOW_STATE end,
    key = "options",
  },
  watch   = { bus = CobysLootSweeper.EventBus, event = CobysLootSweeper.Events.ConfigChanged },
  message = function(text) CobysLootSweeper.Utilities.Message(text) end,
  footerButtons = {
    {
      text = "Guide", width = 80,
      tooltip = "Open the feature guide: how runs, selling and Sellables work.",
      onClick = function() if CobysLootSweeper.Guide then CobysLootSweeper.Guide.Toggle() end end,
    },
  },
  categories = {
    { key = "protection", label = "Protection", build = BuildProtection },
    { key = "vendor", label = "At the vendor", build = BuildVendor },
    { key = "auction", label = "Auction house", build = BuildAuction },
    { key = "runs", label = "Runs", build = BuildRuns },
    {
      -- The lists live in Prefs, staged as edits (UI/KeptLists.lua)
      key = "lists", label = "Your lists",
      config = function() return CobysLootSweeper.KeptLists.Config end,
      build = function(panel) CobysLootSweeper.KeptLists.Build(panel) end,
    },
  },
})

-- For the staged-value scenes (Verify) and the Screens suite (stage, look, then undo)
Config._test = { window = window }

-------------------------------------------------------------------------------
-- Public API
-------------------------------------------------------------------------------
function Config.ToggleSettings()
  window:Toggle()
end

-- OpenSettings(categoryKey): opens the window, on that category when given
function Config.OpenSettings(categoryKey)
  window:Open()
  if type(categoryKey) == "string" then window:SelectCategory(categoryKey) end
end
