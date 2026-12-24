package.path = "./test/?.lua;" .. package.path
local mm = require("mm_shim")
local env = mm.loadPlugin("amazon-bestellungen.lua")
local attr = [[{&quot;activate&quot;:&quot;onclick&quot;,&quot;position&quot;:&quot;triggerBottom&quot;,&quot;url&quot;:&quot;/your-orders/invoice/popover?orderId=302-6344665-1160369&amp;relatedRequestId=RE1JGH6BYG5ZV6Q6ASB2&amp;ref_=fed_invoice_ajax&quot;,&quot;closeButtonLabel&quot;:&quot;&quot;}]]
local decoded = env.extractInvoicePopoverUrlFromAttr(attr)
assert(decoded ~= nil, "encoded data-a-popover url")
assert(decoded:find("relatedRequestId=RE1JGH6BYG5ZV6Q6ASB2", 1, true), decoded)
assert(decoded:find("orderId=302-6344665-1160369", 1, true))
assert(not decoded:find("&amp;", 1, true))

local html = '<html><body><span class="a-declarative" data-a-popover="' .. attr .. '">'
  .. '<a href="javascript:void(0)">Rechnung</a></span></body></html>'
local urls = env.collectInvoicePopoverUrlsFromListHtml(mm.HTML(html))
assert(#urls == 1, "business-style void href + data-a-popover")
assert(urls[1]:find("relatedRequestId=", 1, true))
print("test_invoice_popover_attr: OK")
