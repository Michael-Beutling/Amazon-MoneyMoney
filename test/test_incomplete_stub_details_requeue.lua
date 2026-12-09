-- Incomplete OrderCache stubs reappearing on the list must requeue details
-- even during a non-incremental refresh (e.g. after scan-window watermark seed).
-- Run: test/run.sh test/test_incomplete_stub_details_requeue.lua
package.path = "./test/?.lua;" .. package.path
local mm = require("mm_shim")

local now = os.time()
local day = 24 * 60 * 60
local moneyMoneySince = now - 14 * day
local orderCode = "302-6344665-1160369"

local env = mm.loadPlugin("amazon-bestellungen.lua", {
  cacheVersion = 23,
  OrderCache = {
    [orderCode] = {
      orderCode = orderCode,
      orderPositions = {},
      orderSum = 0,
      orderTotal = 0,
      detailsDate = now + 7 * day,
      detailsUrl = "/your-orders/order-details?orderID=" .. orderCode,
      subAccountKind = "personal",
    },
  },
  lastHarvestSince = moneyMoneySince,
  lastListHarvestAt = now - 60,
  lastHarvestScanMonths = nil,
  loginCounter = 2,
  lastLoginCounter = 2,
})
env.LocalStorage.OrderCache[orderCode].bookingDate = env.invalidDate
env.LocalStorage.OrderCache[orderCode].detailsDate = now + 7 * day
env.LocalStorage.OrderCache[orderCode].orderPositions = {}
env.secUsername = "test@example.com"
env.applyAccountAttribute("scanFiltersMonths", "6", true)

assert(env.scanWindowExpandedSinceLastHarvest() == false,
  "missing lastHarvestScanMonths must not count as an expanded scan window")

assert(env.isIncrementalMoneyMoneyRefresh(moneyMoneySince, now) == true,
  "with cache and recent since, refresh stays incremental when watermark is absent")

local order = env.LocalStorage.OrderCache[orderCode]
assert(env.scheduleKnownOrderDetailsRefresh(order) == true,
  "incomplete stub without positions must requeue details when seen again")
assert(order.detailsDate == 1,
  "detailsDate must be forced to 1 for incomplete stubs")

order.detailsDate = now + 7 * day
assert(env.upsertOrderInCache(env.LocalStorage.OrderCache, orderCode, nil, "Persönliches Konto", "personal") == false)
assert(env.LocalStorage.OrderCache[orderCode].detailsDate == 1,
  "upsert of an incomplete known order must requeue details")

print("test_incomplete_stub_details_requeue OK")
