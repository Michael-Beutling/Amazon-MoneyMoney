-- Combined details: skip empty sub-account sessions; still fetch kind-less leftovers.
-- Run: test/run.sh test/test_combined_details_session_skip.lua
package.path = "./test/?.lua;" .. package.path
local mm = require("mm_shim")

local now = os.time()
local day = 24 * 60 * 60

local env = mm.loadPlugin("amazon-bestellungen.lua", {
  cacheVersion = 23,
  OrderCache = {
    ["303-business-due"] = {
      orderCode = "303-business-due",
      orderPositions = {},
      orderSum = 0,
      orderTotal = 0,
      bookingDate = now - day,
      detailsDate = 0,
      detailsUrl = "/your-orders/order-details?orderID=303-business-due",
      subAccountKind = "business",
    },
    ["303-kindless-due"] = {
      orderCode = "303-kindless-due",
      orderPositions = {},
      orderSum = 0,
      orderTotal = 0,
      bookingDate = now - day,
      detailsDate = 0,
      detailsUrl = "/your-orders/order-details?orderID=303-kindless-due",
    },
  },
  loginCounter = 2,
  lastLoginCounter = 2,
})
env.secUsername = "test@example.com"
env.rememberDiscoveredSubAccounts({
  {
    kind = "personal",
    label = "Persönliches Konto",
    customerName = "Persönliches Konto",
    accountNumber = "A3PERSONALID01",
  },
  {
    kind = "business",
    label = "Example GmbH",
    businessName = "Example GmbH",
    accountNumber = "A3BUSINESSID02",
  },
})

env.connectShop = function()
  return mm.HTML("<html><body></body></html>")
end
env.orderBlacklist = {}

local sessionKinds = {}
env.ensureAmazonSubAccountSession = function(kind)
  sessionKinds[#sessionKinds + 1] = kind
  return nil
end

local detailsFetched = {}
env.getOrderDetails = function(order)
  detailsFetched[#detailsFetched + 1] = order.orderCode
  order.detailsDate = now + day
  order.detailsParsed = true
  order.orderPositions = { { purpose = "Item", amount = 1000, qty = 1 } }
  order.orderSum = 1000
  order.orderTotal = 1000
  return true
end

local state = env.fetchPendingOrderDetails("test@example.com", now)
assert(type(state) == "table")
assert(state.pendingAtStart == 2, "business + kind-less must be pending, got " .. tostring(state.pendingAtStart))
assert(#sessionKinds == 1 and sessionKinds[1] == "business",
  "empty personal queue must not switch sessions before business details")
assert(#detailsFetched == 2, "business and kind-less details must both fetch, got " .. #detailsFetched)

local fetched = {}
for _, code in ipairs(detailsFetched) do
  fetched[code] = true
end
assert(fetched["303-business-due"] == true, "business order details must be fetched")
assert(fetched["303-kindless-due"] == true, "kind-less leftover must be fetched after discovery loop")

print("test_combined_details_session_skip OK")
