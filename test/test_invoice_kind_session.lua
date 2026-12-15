-- Run: test/run.sh test/test_invoice_kind_session.lua
package.path = "./test/?.lua;" .. package.path
local mm = require("mm_shim")
local env = mm.loadPlugin("amazon-bestellungen.lua")
env.secUsername = "user@example.com"

local personalPage = env.HTML([[
<html><body><div id="nav">orders</div></body></html>]])
env.bindActiveHtml(personalPage)

local order = {
  orderCode = "303-1111111-1111111",
  bookingDate = os.time({year=2026, month=11, day=10, hour=12}),
  orderPositions = { { purpose = "Maus" } },
}
local ctx = env.orderCtxForInvoiceDiscovery(order)
assert(ctx ~= nil, "session kind must backfill missing subAccountKind")
assert(ctx.accountKind == "personal")
assert(order.subAccountKind == "personal")

local spaShell = env.HTML([[
<html><body><div id="ab-your-orders-anticsrf-token">token</div></body></html>]])
env.bindActiveHtml(spaShell)
local bizOrder = {
  orderCode = "303-2222222-2222222",
  bookingDate = os.time({year=2026, month=11, day=11, hour=12}),
  orderPositions = { { purpose = "Tastatur" } },
}
local bizCtx = env.orderCtxForInvoiceDiscovery(bizOrder)
assert(bizCtx ~= nil and bizCtx.accountKind == "business")
assert(bizOrder.subAccountKind == "business")

print("test_invoice_kind_session: OK")
