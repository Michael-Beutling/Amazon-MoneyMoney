-- MoneyMoney HTML documents often lack :text() on the root; unloadable detection
-- must use :html() fallback and must not crash on loadable retail details.
-- Run: test/run.sh test/test_invoice_order_details_text.lua
package.path = "./test/?.lua;" .. package.path
local mm = require("mm_shim")
local env = mm.loadPlugin("amazon-bestellungen.lua")

local function docWithoutText(htmlBody)
  local real = mm.HTML(htmlBody)
  return {
    xpath = function(_, q)
      return real:xpath(q)
    end,
    html = function()
      return real:html()
    end,
    -- intentionally no :text() — mirrors MoneyMoney HTML document root
  }
end

local unloadable = docWithoutText([[
<html><body><div id="orderDetails">
  <div class="a-box a-alert"><h4>Wir können deine Bestelldetails nicht laden</h4></div>
</div></body></html>]])
assert(env.orderDetailsNodeText(unloadable):find("Bestelldetails nicht laden", 1, true))
assert(env.isUnloadableOrderDetailsPage(unloadable) == true,
  "text needle via :html() must detect unloadable")

local withId = docWithoutText([[
<html><body><div id="errorbanner"><h4>Fehler</h4></div></body></html>]])
assert(env.isUnloadableOrderDetailsPage(withId) == true, "id=errorbanner must be unloadable")

local loadable = docWithoutText([[
<html><body><div id="orderDetails">
  <span>Bestellung 303-7600829-0140338</span>
</div></body></html>]])
assert(env.isUnloadableOrderDetailsPage(loadable) == false,
  "loadable details must not raise and must not be unloadable")
assert(env.orderDetailsTextContainsAny(loadable, { "Bestelldetails nicht laden" }) == false)

print("test_invoice_order_details_text: OK")
