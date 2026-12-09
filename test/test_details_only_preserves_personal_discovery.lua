-- Combined personal+business: warm lastListHarvestAt must not skip list harvest.
-- Otherwise RefreshAccount stays on the Business session and never scrapes private orders.
-- Run: test/run.sh test/test_details_only_preserves_personal_discovery.lua
package.path = "./test/?.lua;" .. package.path
local mm = require("mm_shim")

local now = os.time()
local day = 24 * 60 * 60
local moneyMoneySince = now - 14 * day

local env = mm.loadPlugin("amazon-bestellungen.lua", {
  cacheVersion = 23,
  OrderCache = {
    ["303-1111111-2222222"] = {
      orderCode = "303-1111111-2222222",
      bookingDate = now - day,
      orderTotal = 1,
      subAccountKind = "business",
    },
  },
  lastHarvestSince = moneyMoneySince,
  lastListHarvestAt = now - 60,
  loginCounter = 2,
  lastLoginCounter = 2,
  discoveredSubAccounts = {
    {
      kind = "personal",
      label = "Persönliches Konto",
      accountNumber = "A1PERSONALID0001",
      customerId = "A1PERSONALID0001",
      customerName = "Max Mustermann",
    },
    {
      kind = "business",
      label = "Biz",
      accountNumber = "A1BUSINESSID0001",
      customerId = "A1BUSINESSID0001",
      businessName = "Altanis GmbH",
    },
  },
})
env.secUsername = "test@example.com"

assert(env.canReuseDiscoveredSubAccountsWithoutSwitcher() == true)
assert(env.isIncrementalMoneyMoneyRefresh(moneyMoneySince, now) == true)
assert(env.listHarvestDueForPeriodicRescan(env.LocalStorage.lastListHarvestAt, now) ~= true,
  "fixture keeps wall-clock list scan warm")

assert(env.incrementalListHarvestNeeded(moneyMoneySince, now) == true,
  "dual personal+business must keep list harvest for private order discovery")
assert(env.shouldRunAccountHarvest(moneyMoneySince, now) == true,
  "warm lastListHarvestAt must not details-only-skip combined personal discovery")

-- RefreshAccount outcome: combined must still run sub-account list harvest (not skip).
local scanCalls = 0
env.connectShop = function()
  return mm.HTML([[
<html><body><span class="abnav-accountfor">Konto für Altanis GmbH</span>
<div id="ab-your-orders-anticsrf-token"></div></body></html>
]])
end
env.scanAllAmazonSubAccounts = function()
  scanCalls = scanCalls + 1
  return 0, nil
end
env.LocalStorage.subAccountScan = {
  phase = "done",
  incomplete = false,
  loginCounter = 2,
  harvestSince = moneyMoneySince,
  totalNew = 0,
}
local result = env.RefreshAccount(
  { accountNumber = "test@example.com", owner = "test@example.com" },
  moneyMoneySince)
assert(type(result) == "table")
assert(scanCalls == 1,
  "combined RefreshAccount must harvest sub-account lists so private orders can enter OrderCache")

print("test_details_only_preserves_personal_discovery OK")
