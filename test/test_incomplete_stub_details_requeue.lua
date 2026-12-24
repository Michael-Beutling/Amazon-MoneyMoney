-- Incomplete stubs with a list bookingDate requeue details on list reappearance.
-- Run: test/run.sh test/test_incomplete_stub_details_requeue.lua
package.path = "./test/?.lua;" .. package.path
local mm = require("mm_shim")

local now = os.time()
local day = 24 * 60 * 60
local moneyMoneySince = now - 14 * day
local orderCode = "302-6344665-1160369"
local listBookingDate = os.time({ year = 2026, month = 11, day = 30 })

local env = mm.loadPlugin("amazon-bestellungen.lua", {
  cacheVersion = 23,
  OrderCache = {
    [orderCode] = {
      orderCode = orderCode,
      orderPositions = {},
      orderSum = 0,
      orderTotal = 0,
      bookingDate = listBookingDate,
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
env.secUsername = "test@example.com"
env.applyAccountAttribute("scanFiltersMonths", "6", true)

assert(env.scanWindowExpandedSinceLastHarvest() == false,
  "missing lastHarvestScanMonths must not count as an expanded scan window")

assert(env.isIncrementalMoneyMoneyRefresh(moneyMoneySince, now) == true,
  "with cache and recent since, refresh stays incremental when watermark is absent")

local order = env.LocalStorage.OrderCache[orderCode]
assert(env.scheduleKnownOrderDetailsRefresh(order) == true,
  "incomplete stub with list bookingDate must requeue details")
assert(order.detailsDate == 1,
  "detailsDate must be forced to 1 for incomplete dated stubs")

-- Full return already parsed: do not treat as incomplete.
local returned = {
  orderCode = "302-1111111-1111111",
  bookingDate = listBookingDate,
  detailsDate = now + 7 * day,
  detailsParsed = true,
  orderPositions = {},
  returnedPositions = { { purpose = "Item", amount = 1000, qty = 1 } },
  subAccountKind = "personal",
}
assert(env.orderDetailsNeverCompleted(returned) == false,
  "parsed full return with returnedPositions is complete")
env.LocalStorage.refreshSince = moneyMoneySince
assert(env.scheduleKnownOrderDetailsRefresh(returned) == true,
  "dated completed order still requeues on incremental list sighting")
assert(returned.detailsDate == 1,
  "dated completed order detailsDate must reset on incremental sighting")

order.detailsDate = now + 7 * day
local listStub = {
  orderCode = orderCode,
  bookingDate = listBookingDate,
  detailsDate = 0,
  orderPositions = {},
}
assert(env.upsertOrderInCache(env.LocalStorage.OrderCache, orderCode, listStub, "Persönliches Konto", "personal") == false)
assert(env.LocalStorage.OrderCache[orderCode].detailsDate == 1,
  "upsert with list bookingDate must requeue incomplete known orders")

print("test_incomplete_stub_details_requeue OK")
