-- Account note ledgerMode restores the original booking presentations.
-- Run: test/run.sh test/test_ledger_modes.lua
package.path = "./test/?.lua;" .. package.path
local mm = require("mm_shim")
local env = mm.loadPlugin("amazon-bestellungen.lua")
env.secUsername = "test@example.com"
env.connectShop = function() return mm.HTML("<html><body></body></html>") end
env.getOrderDetails = function(order)
  if type(order) == "table" then
    order.detailsDate = os.time() + 86400
    order.detailsParsed = true
  end
end

local function close(left, right)
  return math.abs(left - right) < 0.0001
end

local function makeCache()
  local purchaseDate=os.time({year=2026,month=10,day=5,hour=12})
  local refundDate=os.time({year=2026,month=10,day=20,hour=12})
  return {
    ["303-1111111-1111111"]={
      orderCode="303-1111111-1111111",
      subAccountKind="business",
      orderPositions={
        {purpose="Item A",amount=2000,qty=1},
        {purpose="Item B",amount=550,qty=1},
      },
      orderSum=2550,
      orderTotal=2550,
      bookingDate=purchaseDate,
      detailsDate=os.time()+86400,
      detailsParsed=true,
      returns={[refundDate]={[550]={["Item B"]={}}}},
    },
    ["303-2222222-2222222"]={
      orderCode="303-2222222-2222222",
      accountNumber="Business",
      subAccountKind="business",
      orderPositions={{purpose="Item C",amount=1999,qty=1}},
      orderSum=1999,
      orderTotal=1999,
      bookingDate=os.time({year=2026,month=9,day=10,hour=12}),
      detailsDate=os.time()+86400,
      detailsParsed=true,
    },
  }
end

local function refresh(mode)
  env.LocalStorage={
    cacheVersion=23,
    loginCounter=1,
    lastLoginCounter=1,
    lastHarvestSince=os.time(),
    lastListHarvestAt=os.time(),
    OrderCache=makeCache(),
  }
  env.rememberDiscoveredSubAccounts({
    {kind="personal",accountNumber="A3PERSONALID01",customerId="A3PERSONALID01",name="Personal"},
    {kind="business",accountNumber="A3BUSINESSID02",customerId="A3BUSINESSID02",name="Business"},
  })
  -- Dual discovery forces list harvest; this suite asserts ledger emit shape only.
  env.scanAllAmazonSubAccounts=function()
    return 0,nil
  end
  return env.RefreshAccount({
    accountNumber="test@example.com",
    owner="test@example.com",
    attributes={ledgerMode=mode=="sub" and "mix" or mode},
  },os.time()-7*86400,function() return nil end)
end

local function sum(transactions)
  local total=0
  for _,transaction in ipairs(transactions) do total=total+transaction.amount end
  return total
end

for _,mode in ipairs({"","normal","NORMAL","unknown"}) do
  local result=refresh(mode)
  assert(close(sum(result.transactions),-39.99),"normal mode total for "..mode)
  for _,transaction in ipairs(result.transactions) do
    assert(transaction.name:find("Gegenbuchung",1,true)==nil,
      "normal mode has no contra bookings")
  end
end

local inverse=refresh("inverse")
assert(close(sum(inverse.transactions),39.99),
  "inverse flips booking signs, got "..tostring(sum(inverse.transactions)))

local function resync(mode,token)
  return env.RefreshAccount({
    accountNumber="test@example.com",
    owner="test@example.com",
    attributes={
      ledgerMode=mode,
      resyncDeletedTransactions=token,
    },
  },os.time()-7*86400,function() return nil end)
end

local mixed=refresh("mix")
assert(close(sum(mixed.transactions),0),"mix offsets emitted transactions")
local contraCount=0
for _,transaction in ipairs(mixed.transactions) do
  if transaction.name=="Amazon Gegenbuchung" then
    contraCount=contraCount+1
    assert(transaction.purpose:find(transaction.endToEndReference,1,true),
      "contra purpose identifies its order")
  end
end
assert(contraCount==3,"mix offsets each order and booking date")

local savedMixCount=0
for _,order in pairs(env.LocalStorage.OrderCache) do
  local entries=env.cachedOrderTransactionsForAccount(order,"test@example.com")
  savedMixCount=savedMixCount+#entries
end
local mixedResync=resync("mix","mix-resync")
assert(#mixedResync.transactions==savedMixCount,
  "mix resync restores all saved order transactions")
assert(close(sum(mixedResync.transactions),0),"mix resync restores balanced order offsets")

local monthly=refresh("monthly")
local monthlyOffsets={}
for _,transaction in ipairs(monthly.transactions) do
  if transaction.name:find("Amazon Monatsausgleich",1,true)==1 then
    monthlyOffsets[transaction.name]=transaction
  end
end
assert(close(sum(monthly.transactions),0),"monthly offsets emitted transactions")
assert(close(monthlyOffsets["Amazon Monatsausgleich 2026-10"].amount,20),
  "monthly October nets purchase and refund")
assert(close(monthlyOffsets["Amazon Monatsausgleich 2026-09"].amount,19.99),
  "monthly September offsets the separate order")
assert(monthlyOffsets["Amazon Monatsausgleich 2026-10"].purpose
    :find("Monatsausgleich 2026-10 (Abruf ",1,true)==1,
  "monthly offset purpose includes its refresh timestamp")

local monthlyResync=resync("monthly","monthly-resync")
assert(#monthlyResync.transactions>0,"monthly resync restores saved order transactions")
for _,transaction in ipairs(monthlyResync.transactions) do
  assert(transaction.name:find("Amazon Monatsausgleich",1,true)~=1,
    "monthly resync does not recreate period offsets")
end

local yearly=refresh("yearly")
assert(close(sum(yearly.transactions),0),"yearly offsets emitted transactions")
local yearOffsets=0
for _,transaction in ipairs(yearly.transactions) do
  if transaction.name=="Amazon Jahresausgleich 2026" then
    yearOffsets=yearOffsets+1
    assert(close(transaction.amount,39.99),"yearly offset amount")
  end
end
assert(yearOffsets==1,"yearly emits one offset per period")

-- MoneyMoney's duplicate check ignores order references and account numbers.
local duplicateDate=os.time({year=2026,month=10,day=5,hour=12})
local duplicateTransactions={
  {name="Item A",purpose="Item A",amount=-20,bookingDate=duplicateDate,
    endToEndReference="303-1111111-1111111",accountNumber="Business"},
  {name="Item A",purpose="Item A",amount=-20,bookingDate=duplicateDate,
    endToEndReference="303-2222222-2222222",accountNumber="Personal"},
}
local duplicateContext={transactions=duplicateTransactions,now=duplicateDate}
env.appendPeriodContraTransactions(duplicateContext,env.ledgerModeProfile("monthly"))
assert(#duplicateContext.transactions==2,
  "period calculation removes purchases MoneyMoney will deduplicate")
assert(close(sum(duplicateContext.transactions),0),
  "period offset balances the transaction MoneyMoney retains")
assert(close(duplicateContext.transactions[2].amount,20),
  "period offset counts the similar purchase only once")

-- Missing period backfill must use MoneyMoney similarity keys, not only
-- identity hashes (order number differs → different identity, same key).
local similarDate=os.time({year=2026,month=8,day=12,hour=12})
local kept={
  name="Item A",purpose="Item A",amount=-20,bookingDate=similarDate,
  endToEndReference="303-4444444-4444444",
}
local similarOtherOrder={
  name="Item A",purpose="Item A",amount=-20,bookingDate=similarDate,
  endToEndReference="303-5555555-5555555",
}
local similarOrder={
  orderCode="303-5555555-5555555",
  accountNumber="test@example.com",
  subAccountKind="personal",
}
env.rememberOrderTransactions(similarOrder,"test@example.com",{similarOtherOrder},1,true)
local savedOrderCache=env.LocalStorage.OrderCache
env.LocalStorage.OrderCache={["303-5555555-5555555"]=similarOrder}
local missingCtx={
  accountNumber="test@example.com",
  transactions={kept},
  now=similarDate,
}
local profile=env.ledgerModeProfile("monthly")
assert(env.appendMissingPeriodContraTransactions(missingCtx,profile)==0,
  "similar stored purchase must not create a second Sammelbuchung")
assert(#missingCtx.transactions==1,
  "missing period backfill must leave only the already-emitted purchase")
env.LocalStorage.OrderCache=savedOrderCache

-- Equal refunds emitted in separate batches need distinct, replayable contras.
local order={}
local code="303-3333333-3333333"
local date=os.time({year=2026,month=10,day=20,hour=12})
for index=1,2 do
  local ctx={accountNumber="test@example.com",transactions={
    {name="Refund "..index,amount=5,bookingDate=date,endToEndReference=code},
  }}
  env.appendOrderContraTransactions(ctx,order,code,1)
  env.rememberOrderTransactions(order,ctx.accountNumber,ctx.transactions,1,false)
end
local replay={}
assert(env.appendCachedOrderTransactions(replay,order,"test@example.com"))
assert(#replay==4,"snapshot retains both equal refund contras")
assert(not env.accountTransactionsEqual(replay[2],replay[4]),"contras have distinct identities")
assert(close(sum(replay),0),"replayed refunds remain balanced")
local purchase={name="Purchase",amount=-10,bookingDate=date,endToEndReference=code}
env.rememberOrderTransactions(order,"test@example.com",{purchase},1,false)
env.rememberOrderTransactions(order,"test@example.com",{purchase},1,false)
assert(#env.cachedOrderTransactionsForAccount(order,"test@example.com")==5,
  "reissued purchases still deduplicate")

env.resetAccountNoteSettings()
assert(env.defaultAccountAttributes().ledgerMode=="normal","default account note")
assert(env.isSupportedAccountAttributeKey("ledgerMode"),"ledgerMode is supported")

-- Switching to mix after a normal import must emit only the missing Gegenbuchung.
local normalBeforeMix=refresh("normal")
assert(close(sum(normalBeforeMix.transactions),-39.99),
  "normal baseline before mix backfill")
local knownAfterNormal={}
for _,transaction in ipairs(normalBeforeMix.transactions) do
  if type(transaction.transactionId)=="string" then
    knownAfterNormal[transaction.transactionId]=true
  end
end
local mixBackfill=env.RefreshAccount({
  accountNumber="test@example.com",
  owner="test@example.com",
  attributes={ledgerMode="mix"},
},os.time()-7*86400,function(id)
  if knownAfterNormal[id] then return id end
  return nil
end)
local backfillContra=0
local backfillPurchase=0
for _,transaction in ipairs(mixBackfill.transactions) do
  if transaction.name=="Amazon Gegenbuchung" then
    backfillContra=backfillContra+1
  else
    backfillPurchase=backfillPurchase+1
  end
end
assert(backfillPurchase==0,
  "mix backfill must not re-emit already known purchases")
assert(backfillContra==3,
  "mix backfill must emit one Gegenbuchung per unbalanced booking date")
assert(close(sum(mixBackfill.transactions),39.99),
  "mix backfill must balance the previously emitted purchases")

-- A second mix refresh must not invent another Gegenbuchung.
local mixAgain=env.RefreshAccount({
  accountNumber="test@example.com",
  owner="test@example.com",
  attributes={ledgerMode="mix"},
},os.time()-7*86400,function() return nil end)
assert(#mixAgain.transactions==0,
  "balanced mix snapshot must stay quiet on later refreshes")

-- A fresh refund in the same mix backfill pass still gets its own Gegenbuchung,
-- and the older purchase remains balanced by the backfill.
local refundDate=os.time({year=2026,month=11,day=1,hour=12})
refresh("normal")
local orderWithNewRefund=env.LocalStorage.OrderCache["303-2222222-2222222"]
orderWithNewRefund.refundTransactions={
  [refundDate]={[500]={}},
}
local mixWithRefund=env.RefreshAccount({
  accountNumber="test@example.com",
  owner="test@example.com",
  attributes={ledgerMode="mix"},
},os.time()-7*86400,function() return nil end)
local refundLines=0
local contraLines=0
for _,transaction in ipairs(mixWithRefund.transactions) do
  if transaction.name=="Amazon Gegenbuchung" then
    contraLines=contraLines+1
  elseif transaction.bookingDate==refundDate then
    refundLines=refundLines+1
  end
end
assert(refundLines==1,"mix backfill pass still emits the new refund")
assert(contraLines>=2,
  "mix backfill plus new refund must emit Gegenbuchungen for both")
-- Already booked purchases stay in MoneyMoney; this batch only sends the new
-- refund (net zero with its Gegenbuchung) plus the missing purchase offsets.
assert(close(sum(mixWithRefund.transactions),39.99),
  "mix backfill with a new refund must offset the prior normal purchases")

-- Switching to monthly after a normal import emits only period offsets.
local normalBeforeMonthly=refresh("normal")
assert(close(sum(normalBeforeMonthly.transactions),-39.99),
  "normal baseline before monthly backfill")
local knownAfterNormalMonthly={}
for _,transaction in ipairs(normalBeforeMonthly.transactions) do
  if type(transaction.transactionId)=="string" then
    knownAfterNormalMonthly[transaction.transactionId]=true
  end
end
local monthlySwitch=env.RefreshAccount({
  accountNumber="test@example.com",
  owner="test@example.com",
  attributes={ledgerMode="monthly"},
},os.time()-7*86400,function(id)
  if knownAfterNormalMonthly[id] then return id end
  return nil
end)
local monthlyOffsets=0
local monthlyPurchases=0
for _,transaction in ipairs(monthlySwitch.transactions) do
  if transaction.name:find("Amazon Monatsausgleich",1,true)==1 then
    monthlyOffsets=monthlyOffsets+1
  else
    monthlyPurchases=monthlyPurchases+1
  end
end
assert(monthlyPurchases==0,
  "monthly backfill must not re-emit already known purchases")
assert(monthlyOffsets==2,
  "monthly backfill must emit one Sammelbuchung per unbalanced month")
assert(close(sum(monthlySwitch.transactions),39.99),
  "monthly backfill must balance the previously emitted purchases")

local monthlyAgain=env.RefreshAccount({
  accountNumber="test@example.com",
  owner="test@example.com",
  attributes={ledgerMode="monthly"},
},os.time()-7*86400,function(id)
  if knownAfterNormalMonthly[id] then return id end
  for _,transaction in ipairs(monthlySwitch.transactions) do
    if transaction.transactionId==id then return id end
  end
  return nil
end)
assert(#monthlyAgain.transactions==0,
  "monthly backfill must stay quiet once period offsets are known")

-- yearly backfill after normal works the same way for the whole year.
refresh("normal")
local yearlySwitch=env.RefreshAccount({
  accountNumber="test@example.com",
  owner="test@example.com",
  attributes={ledgerMode="yearly"},
},os.time()-7*86400,function() return nil end)
local yearOffsets=0
for _,transaction in ipairs(yearlySwitch.transactions) do
  if transaction.name=="Amazon Jahresausgleich 2026" then
    yearOffsets=yearOffsets+1
    assert(close(transaction.amount,39.99),"yearly backfill amount")
  else
    error("yearly backfill must not re-emit purchases")
  end
end
assert(yearOffsets==1,"yearly backfill emits one Jahresausgleich")

-- A new refund during monthly backfill is offset in-batch; history still backfills.
refresh("normal")
local monthlyRefundDate=os.time({year=2026,month=11,day=1,hour=12})
env.LocalStorage.OrderCache["303-2222222-2222222"].refundTransactions={
  [monthlyRefundDate]={[500]={}},
}
local monthlyWithRefund=env.RefreshAccount({
  accountNumber="test@example.com",
  owner="test@example.com",
  attributes={ledgerMode="monthly"},
},os.time()-7*86400,function() return nil end)
local sawRefund=false
local sawMonthly=0
for _,transaction in ipairs(monthlyWithRefund.transactions) do
  if transaction.bookingDate==monthlyRefundDate
      and transaction.name:find("Monatsausgleich",1,true)==nil then
    sawRefund=true
  end
  if transaction.name:find("Amazon Monatsausgleich",1,true)==1 then
    sawMonthly=sawMonthly+1
  end
end
assert(sawRefund,"monthly backfill pass still emits the new refund")
assert(sawMonthly==3,
  "monthly backfill plus refund emits Sep/Oct history and Nov refund period offsets")
assert(close(sum(monthlyWithRefund.transactions),39.99),
  "monthly backfill with refund must net to the prior purchase offset")

local function assertNoLedgerOffsets(transactions, label)
  for _,transaction in ipairs(transactions) do
    assert(transaction.name~="Amazon Gegenbuchung",
      label..": must not emit mix Gegenbuchungen")
    assert(transaction.name:find("Amazon Monatsausgleich",1,true)~=1,
      label..": must not emit Monatsausgleich")
    assert(transaction.name:find("Amazon Jahresausgleich",1,true)~=1,
      label..": must not emit Jahresausgleich")
  end
end

-- Switching back to normal stops new offsets; old ones are left in MoneyMoney.
refresh("mix")
local afterMixToNormal=env.RefreshAccount({
  accountNumber="test@example.com",
  owner="test@example.com",
  attributes={ledgerMode="normal"},
},os.time()-7*86400,function() return nil end)
assert(#afterMixToNormal.transactions==0,
  "mix→normal with no new activity emits nothing")

refresh("monthly")
local afterMonthlyToNormal=env.RefreshAccount({
  accountNumber="test@example.com",
  owner="test@example.com",
  attributes={ledgerMode="normal"},
},os.time()-7*86400,function() return nil end)
assert(#afterMonthlyToNormal.transactions==0,
  "monthly→normal with no new activity emits nothing")

refresh("yearly")
local afterYearlyToNormal=env.RefreshAccount({
  accountNumber="test@example.com",
  owner="test@example.com",
  attributes={ledgerMode="normal"},
},os.time()-7*86400,function() return nil end)
assert(#afterYearlyToNormal.transactions==0,
  "yearly→normal with no new activity emits nothing")

-- New refund after mix→normal is booked without a Gegenbuchung.
local normalRefundDate=os.time({year=2026,month=12,day=1,hour=12})
refresh("mix")
env.LocalStorage.OrderCache["303-2222222-2222222"].refundTransactions={
  [normalRefundDate]={[700]={}},
}
local normalAfterMixRefund=env.RefreshAccount({
  accountNumber="test@example.com",
  owner="test@example.com",
  attributes={ledgerMode="normal"},
},os.time()-7*86400,function() return nil end)
assertNoLedgerOffsets(normalAfterMixRefund.transactions,"mix→normal refund")
local normalRefundCount=0
for _,transaction in ipairs(normalAfterMixRefund.transactions) do
  if transaction.bookingDate==normalRefundDate then
    normalRefundCount=normalRefundCount+1
    assert(close(transaction.amount,7),"normal refund amount after leaving mix")
  end
end
assert(normalRefundCount==1,"mix→normal still emits the new refund")

-- New refund after monthly→normal has no period offset.
refresh("monthly")
env.LocalStorage.OrderCache["303-2222222-2222222"].refundTransactions={
  [normalRefundDate]={[700]={}},
}
local normalAfterMonthlyRefund=env.RefreshAccount({
  accountNumber="test@example.com",
  owner="test@example.com",
  attributes={ledgerMode="normal"},
},os.time()-7*86400,function() return nil end)
assertNoLedgerOffsets(normalAfterMonthlyRefund.transactions,"monthly→normal refund")
assert(#normalAfterMonthlyRefund.transactions==1,
  "monthly→normal emits only the new refund")

-- Resync after leaving mix must not revive stored Gegenbuchungen.
refresh("mix")
local mixResyncToken="leave-mix-resync"
local leaveMixResync=env.RefreshAccount({
  accountNumber="test@example.com",
  owner="test@example.com",
  attributes={
    ledgerMode="normal",
    resyncDeletedTransactions=mixResyncToken,
  },
},os.time()-7*86400,function() return nil end)
assertNoLedgerOffsets(leaveMixResync.transactions,"mix→normal resync")
assert(#leaveMixResync.transactions>0,
  "mix→normal resync still restores non-offset bookings")

-- Three successive monthly runs must not invent Sammelbuchungen for already
-- covered snapshot rows (CodeRabbit: growing amazonPeriodTransactionSet).
do
  local day=os.time({year=2026,month=3,day=10,hour=12})
  local acc="test@example.com"
  local profile=env.ledgerModeProfile("monthly")
  env.LocalStorage.periodContraCovered=nil
  env.LocalStorage.OrderCache={}
  local function countPeriodOffsets(transactions)
    local n=0
    for _,transaction in ipairs(transactions) do
      if env.isPeriodContraTransaction(transaction, profile) then
        n=n+1
      end
    end
    return n
  end
  local function storePurchase(code, amount)
    local tx={
      name="Item "..code,purpose="Item "..code,amount=amount,bookingDate=day,
      endToEndReference=code,
    }
    local order={
      orderCode=code,accountNumber=acc,subAccountKind="personal",
    }
    env.rememberOrderTransactions(order,acc,{tx},1,true)
    env.LocalStorage.OrderCache[code]=order
    return tx
  end
  local txA=storePurchase("303-7000001-0000001",-10)
  local txB=storePurchase("303-7000002-0000002",-5)
  local ctx1={accountNumber=acc,transactions={txA,txB},now=day}
  env.appendPeriodContraTransactions(ctx1,profile)
  assert(countPeriodOffsets(ctx1.transactions)==1,"run1 one period offset")
  assert(env.appendMissingPeriodContraTransactions(ctx1,profile)==0,
    "run1 missing adds nothing after live period offset")

  local txC=storePurchase("303-7000003-0000003",-7)
  local ctx2={accountNumber=acc,transactions={txC},now=day}
  env.appendPeriodContraTransactions(ctx2,profile)
  assert(env.appendMissingPeriodContraTransactions(ctx2,profile)==0,
    "run2 must not rebuild period offset for A+B")
  assert(countPeriodOffsets(ctx2.transactions)==1,"run2 only offsets C")

  local txD=storePurchase("303-7000004-0000004",-3)
  local ctx3={accountNumber=acc,transactions={txD},now=day}
  env.appendPeriodContraTransactions(ctx3,profile)
  assert(env.appendMissingPeriodContraTransactions(ctx3,profile)==0,
    "run3 must not rebuild period offset for A+B+C")
  assert(countPeriodOffsets(ctx3.transactions)==1,"run3 only offsets D")
end

-- mix→monthly/yearly must ignore stored Mix-Gegenbuchungen when backfilling.
local function assertPeriodBackfillAfterMix(mode, namePrefix, expectedOffsets)
  local mixFirst=refresh("mix")
  assert(close(sum(mixFirst.transactions),0),"mix baseline before "..mode.." switch")
  local known={}
  for _,transaction in ipairs(mixFirst.transactions) do
    if type(transaction.transactionId)=="string" then
      known[transaction.transactionId]=true
    end
  end
  local afterMix=env.RefreshAccount({
    accountNumber="test@example.com",
    owner="test@example.com",
    attributes={ledgerMode=mode},
  },os.time()-7*86400,function(id)
    if known[id] then return id end
    return nil
  end)
  local offsets=0
  local other=0
  for _,transaction in ipairs(afterMix.transactions) do
    if transaction.name:find(namePrefix,1,true)==1 then
      offsets=offsets+1
      assert(transaction.amount>0,mode.." backfill after mix must credit the purchases")
    else
      other=other+1
    end
  end
  assert(other==0,"mix→"..mode.." must not re-emit purchases or Mix-Gegenbuchungen")
  assert(offsets==expectedOffsets,
    "mix→"..mode.." must emit "..tostring(expectedOffsets).." Sammelbuchung(en)")
  assert(close(sum(afterMix.transactions),39.99),
    "mix→"..mode.." backfill must balance the underlying purchases")
end
assertPeriodBackfillAfterMix("monthly","Amazon Monatsausgleich",2)
assertPeriodBackfillAfterMix("yearly","Amazon Jahresausgleich",1)

-- monthly↔yearly must not reuse the other mode's periodContraCovered identities.
local function assertPeriodModeSwitch(fromMode, toMode, namePrefix, expectedOffsets)
  local first=refresh(fromMode)
  assert(close(sum(first.transactions),0),fromMode.." baseline before "..toMode.." switch")
  local known={}
  for _,transaction in ipairs(first.transactions) do
    if type(transaction.transactionId)=="string" then
      known[transaction.transactionId]=true
    end
  end
  local switched=env.RefreshAccount({
    accountNumber="test@example.com",
    owner="test@example.com",
    attributes={ledgerMode=toMode},
  },os.time()-7*86400,function(id)
    if known[id] then return id end
    return nil
  end)
  local offsets=0
  local other=0
  for _,transaction in ipairs(switched.transactions) do
    if transaction.name:find(namePrefix,1,true)==1 then
      offsets=offsets+1
      assert(transaction.amount>0,toMode.." after "..fromMode.." must credit purchases")
    else
      other=other+1
    end
  end
  assert(other==0,fromMode.."→"..toMode.." must not re-emit purchases")
  assert(offsets==expectedOffsets,
    fromMode.."→"..toMode.." must emit "..tostring(expectedOffsets).." Sammelbuchung(en)")
  assert(close(sum(switched.transactions),39.99),
    fromMode.."→"..toMode.." backfill must balance the underlying purchases")
  local again=env.RefreshAccount({
    accountNumber="test@example.com",
    owner="test@example.com",
    attributes={ledgerMode=toMode},
  },os.time()-7*86400,function(id)
    if known[id] then return id end
    for _,transaction in ipairs(switched.transactions) do
      if transaction.transactionId==id then return id end
    end
    return nil
  end)
  assert(#again.transactions==0,
    toMode.." stay quiet once "..toMode.." coverage is recorded")
end
assertPeriodModeSwitch("monthly","yearly","Amazon Jahresausgleich",1)
assertPeriodModeSwitch("yearly","monthly","Amazon Monatsausgleich",2)

local function knownIds(transactions, skipMixContra)
  local known={}
  for _,transaction in ipairs(transactions) do
    if type(transaction.transactionId)=="string"
        and not (skipMixContra and env.isMixContraTransaction(transaction)) then
      known[transaction.transactionId]=true
    end
  end
  return known
end

local function countMixContras(transactions)
  local contras=0
  local other=0
  for _,transaction in ipairs(transactions) do
    if env.isMixContraTransaction(transaction) then
      contras=contras+1
    else
      other=other+1
    end
  end
  return contras, other
end

local function refreshMode(mode, known)
  return env.RefreshAccount({
    accountNumber="test@example.com",
    owner="test@example.com",
    attributes={ledgerMode=mode},
  },os.time()-7*86400,function(id)
    if known[id] then return id end
    return nil
  end)
end

-- monthly/yearly→mix: OrderCache has no Mix-Gegenbuchungen yet → catch-up emits them.
local function assertMixBackfillAfterPeriod(fromMode)
  local first=refresh(fromMode)
  assert(close(sum(first.transactions),0),fromMode.." baseline before mix switch")
  local mixAfter=refreshMode("mix", knownIds(first.transactions, false))
  local contras, other=countMixContras(mixAfter.transactions)
  assert(other==0,fromMode.."→mix must not re-emit purchases")
  assert(contras==3,fromMode.."→mix must emit one Gegenbuchung per booking day")
  assert(close(sum(mixAfter.transactions),39.99),
    fromMode.."→mix backfill must balance the underlying purchases")
end
assertMixBackfillAfterPeriod("monthly")
assertMixBackfillAfterPeriod("yearly")

-- monthly→mix with a new refund in the same pass must stay balanced (no double offset).
do
  local monthlyFirst=refresh("monthly")
  assert(close(sum(monthlyFirst.transactions),0),"monthly baseline before mix+refund")
  local known=knownIds(monthlyFirst.transactions, false)
  local refundDate=os.time({year=2026,month=11,day=1,hour=12})
  env.LocalStorage.OrderCache["303-2222222-2222222"].refundTransactions={
    [refundDate]={[500]={}},
  }
  local mixWithRefund=refreshMode("mix", known)
  local refundLines=0
  local refundDayNet=0
  for _,transaction in ipairs(mixWithRefund.transactions) do
    if transaction.bookingDate==refundDate then
      refundLines=refundLines+1
      refundDayNet=refundDayNet+transaction.amount
    end
  end
  assert(refundLines>=2,"monthly→mix with refund emits refund and its Gegenbuchung")
  assert(close(refundDayNet,0),"monthly→mix refund day must net to zero in-batch")
  assert(close(sum(mixWithRefund.transactions),39.99),
    "monthly→mix with refund must only offset prior purchases net")
end

-- mix→period→mix after Mix deleted in MoneyMoney: unknown IDs → re-emit.
local function assertMixBackfillAfterMixViaPeriod(periodMode)
  local mixFirst=refresh("mix")
  assert(close(sum(mixFirst.transactions),0),"mix baseline before "..periodMode)
  local known=knownIds(mixFirst.transactions, true)
  local periodAfterMix=refreshMode(periodMode, known)
  for _,transaction in ipairs(periodAfterMix.transactions) do
    if type(transaction.transactionId)=="string" then
      known[transaction.transactionId]=true
    end
  end
  local mixAgain=refreshMode("mix", known)
  local contras, other=countMixContras(mixAgain.transactions)
  assert(other==0,"mix→"..periodMode.."→mix must not re-emit purchases")
  assert(contras==3,
    "mix→"..periodMode.."→mix must re-emit Gegenbuchungen after period mode")
  assert(close(sum(mixAgain.transactions),39.99),
    "mix→"..periodMode.."→mix backfill must balance purchases")
end
assertMixBackfillAfterMixViaPeriod("monthly")
assertMixBackfillAfterMixViaPeriod("yearly")

-- mix→monthly→mix while Mix still in MoneyMoney: keep known Mix, only new refund.
do
  local mixFirst=refresh("mix")
  assert(close(sum(mixFirst.transactions),0),"mix baseline before kept-ID return")
  local known=knownIds(mixFirst.transactions, false)
  local monthlyAfter=refreshMode("monthly", known)
  for _,transaction in ipairs(monthlyAfter.transactions) do
    if type(transaction.transactionId)=="string" then
      known[transaction.transactionId]=true
    end
  end
  local refundDate=os.time({year=2026,month=11,day=1,hour=12})
  env.LocalStorage.OrderCache["303-2222222-2222222"].refundTransactions={
    [refundDate]={[500]={}},
  }
  local mixKept=refreshMode("mix", known)
  local purchaseDayOffsets=0
  local refundDayNet=0
  for _,transaction in ipairs(mixKept.transactions) do
    if transaction.bookingDate==refundDate then
      refundDayNet=refundDayNet+transaction.amount
    elseif env.isMixContraTransaction(transaction) then
      purchaseDayOffsets=purchaseDayOffsets+1
    end
  end
  assert(purchaseDayOffsets==0,
    "kept Mix IDs must not re-emit purchase-day Gegenbuchungen")
  assert(close(refundDayNet,0),"kept-ID return: refund day nets to zero")
  assert(close(sum(mixKept.transactions),0),
    "kept-ID return emits only the balanced refund pair")
end

-- Stale Mix rows while still on mix (deleted in MoneyMoney) → catch-up without mode detour.
do
  local mixFirst=refresh("mix")
  assert(close(sum(mixFirst.transactions),0),"mix baseline before stale-cache catch-up")
  local mixStale=refreshMode("mix", knownIds(mixFirst.transactions, true))
  local contras, other=countMixContras(mixStale.transactions)
  assert(other==0,"stale mix cache catch-up must not re-emit purchases")
  assert(contras==3,"stale mix cache catch-up must re-emit Gegenbuchungen")
  assert(close(sum(mixStale.transactions),39.99),
    "stale mix cache catch-up must balance purchases")
end

-- Partial purchase delete + Mix delete on one order: do not rebuild Mix from stale snapshot.
do
  local mixFirst=refresh("mix")
  local orderCode="303-1111111-1111111"
  local order=env.LocalStorage.OrderCache[orderCode]
  local stored=env.cachedOrderTransactionsForAccount(order,"test@example.com")
  local known={}
  local skippedPurchase=false
  local mixBefore=0
  for _,transaction in ipairs(stored) do
    if env.isMixContraTransaction(transaction) then
      mixBefore=mixBefore+1
    elseif type(transaction.transactionId)=="string" then
      if not skippedPurchase and transaction.amount<0 then
        skippedPurchase=true
      else
        known[transaction.transactionId]=true
      end
    end
  end
  assert(skippedPurchase and mixBefore>0,"partial-delete fixture needs purchase+Mix")
  for code,other in pairs(env.LocalStorage.OrderCache) do
    if code~=orderCode then
      local entries=env.cachedOrderTransactionsForAccount(other,"test@example.com")
      if type(entries)=="table" then
        for _,transaction in ipairs(entries) do
          if type(transaction.transactionId)=="string" then
            known[transaction.transactionId]=true
          end
        end
      end
    end
  end
  local mixPartial=refreshMode("mix", known)
  local mixAfter=0
  for _,transaction in ipairs(
      env.cachedOrderTransactionsForAccount(order,"test@example.com")) do
    if env.isMixContraTransaction(transaction) then
      mixAfter=mixAfter+1
    end
  end
  assert(mixAfter==mixBefore,
    "partial purchase delete must keep Mix rows until resync")
  for _,transaction in ipairs(mixPartial.transactions) do
    assert(not (env.isMixContraTransaction(transaction)
        and transaction.endToEndReference==orderCode),
      "partial purchase delete must not emit Mix for the incomplete order")
  end
end

-- A real purchase titled like Mix-Gegenbuchung must still enter period sums.
do
  local day=os.time({year=2026,month=4,day=3,hour=12})
  local purchase={
    name="Amazon Gegenbuchung",
    purpose="Echter Artikel",
    amount=-12.5,
    bookingDate=day,
    endToEndReference="303-6666666-6666666",
  }
  assert(env.isMixContraTransaction(purchase)~=true,
    "purchase with Gegenbuchung title must not count as Mix-Gegenbuchung")
  local profile=env.ledgerModeProfile("monthly")
  env.LocalStorage.periodContraCovered=nil
  env.LocalStorage.OrderCache={}
  local order={
    orderCode="303-6666666-6666666",
    accountNumber="test@example.com",
    subAccountKind="personal",
  }
  env.rememberOrderTransactions(order,"test@example.com",{purchase},1,true)
  env.LocalStorage.OrderCache[order.orderCode]=order
  local ctx={accountNumber="test@example.com",transactions={},now=day}
  assert(env.appendMissingPeriodContraTransactions(ctx,profile)==1,
    "titled purchase must still get a Monatsausgleich")
  assert(close(ctx.transactions[1].amount,12.5),
    "period offset must balance the titled purchase")
end

-- Mix Gegenbuchung groups by calendar day (items and summary extras share bookingDate+1).
local function assertMixVoucherContra(bookingDate, label)
  local order={
    orderCode="303-8888888-8888888",
    accountNumber="test@example.com",
    subAccountKind="personal",
    orderPositions={{purpose="Item X",amount=3000,qty=1}},
    orderSum=3000,
    orderTotal=2500,
    bookingDate=bookingDate,
    detailsParsed=true,
    detailsDate=os.time()+86400,
    summaryExtras={{name="Gutschein eingelöst",amount=-500}},
  }
  local ctx={
    transactions={},
    accountNumber="test@example.com",
    divisor=-100,
    contra="order",
    now=os.time(),
  }
  env.LocalStorage.OrderCache={[order.orderCode]=order}
  env.appendOrderToRefresh(ctx,order,order.orderCode)
  local contraCount=0
  local contraAmount=0
  for _,transaction in ipairs(ctx.transactions) do
    if transaction.name=="Amazon Gegenbuchung" then
      contraCount=contraCount+1
      contraAmount=contraAmount+transaction.amount
    end
  end
  assert(contraCount==1,label..": one Gegenbuchung for item+Gutschein")
  assert(close(contraAmount,25),
    label..": Gegenbuchung must net to 25, got "..tostring(contraAmount))
  assert(close(sum(ctx.transactions),0),label..": mix day remains balanced")
end
assertMixVoucherContra(os.time({year=2026,month=6,day=15,hour=12}),"noon voucher")
-- 23:59:59 +1 crosses midnight; extras must still net with positions.
assertMixVoucherContra(os.time({year=2026,month=6,day=15,hour=23,min=59,sec=59}),
  "late-evening voucher")

-- Same-calendar-day refund nets into one Mix-Gegenbuchung.
do
  local day=os.time({year=2026,month=7,day=8,hour=12})
  local refundDate=os.time({year=2026,month=7,day=8,hour=18})
  local order={
    orderCode="303-7777777-7777777",
    accountNumber="test@example.com",
    subAccountKind="personal",
    orderPositions={
      {purpose="Item A",amount=2000,qty=1},
      {purpose="Item B",amount=550,qty=1},
    },
    orderSum=2550,
    orderTotal=2550,
    bookingDate=day,
    detailsParsed=true,
    detailsDate=os.time()+86400,
    returns={[refundDate]={[550]={["Item B"]={}}}},
  }
  local ctx={
    transactions={},
    accountNumber="test@example.com",
    divisor=-100,
    contra="order",
    now=os.time(),
  }
  env.LocalStorage.OrderCache={[order.orderCode]=order}
  env.appendOrderToRefresh(ctx,order,order.orderCode)
  local contraCount=0
  local contraAmount=0
  for _,transaction in ipairs(ctx.transactions) do
    if transaction.name=="Amazon Gegenbuchung" then
      contraCount=contraCount+1
      contraAmount=transaction.amount
    end
  end
  assert(contraCount==1,
    "same-day refund must share one Mix-Gegenbuchung with the purchase")
  assert(close(contraAmount,20),
    "same-day refund must reduce Gegenbuchung to remaining items, got "..tostring(contraAmount))
end

print("test_ledger_modes OK")
