-- mm_shim.lua
-- Emulates the MoneyMoney WebBanking host environment well enough to run the
-- parsing functions of amazon-orders.lua against saved HTML pages offline.
--
-- The real host parses HTML with libxml2 (HTML parser + XPath); we wrap xmlua
-- (a libxml2 binding) to mirror the node-set API the plugin relies on:
--   :xpath(q) :text() :attr(n[,v]) :each(fn) :length() :get(n) :children()
-- Form/navigation methods (:submit/:click/:select) are stubbed because offline
-- tests exercise parsing, not live scraping.

local xmlua = require("xmlua")

local M = {}

----------------------------------------------------------------------
-- NodeSet: array-like (result[1] is the first element) AND method-bearing.
-- Every "element" handed to plugin code is itself a single-node NodeSet, so
-- element:text()/:attr()/:xpath() all work uniformly.
----------------------------------------------------------------------
local NodeSet = {}
NodeSet.__index = NodeSet

local function single(node, doc)
  local o = setmetatable({ _nodes = { node }, _doc = doc }, NodeSet)
  o[1] = o
  return o
end

local function wrap(nodes, doc)
  local o = setmetatable({ _nodes = nodes, _doc = doc }, NodeSet)
  for i, n in ipairs(nodes) do
    o[i] = single(n, doc)
  end
  return o
end

-- libxml2 searches `//x` from the document regardless of context node, and
-- `.//x` / `./x` relative to the context node. We run the query from the first
-- node of the set (matching how the plugin always uses single-node contexts).
function NodeSet:xpath(query)
  local ctx = self._nodes[1]
  if ctx == nil then
    return wrap({}, self._doc)
  end
  local ok, res = pcall(function() return ctx:search(query) end)
  if not ok or res == nil then
    return wrap({}, self._doc)
  end
  local nodes = {}
  for _, n in ipairs(res) do nodes[#nodes + 1] = n end
  return wrap(nodes, self._doc)
end

function NodeSet:text()
  local n = self._nodes[1]
  if n == nil then return "" end
  local ok, t = pcall(function() return n:text() end)
  if not ok or t == nil then return "" end
  return t
end

function NodeSet:attr(name, value)
  local n = self._nodes[1]
  if value ~= nil then
    if n ~= nil and n.set_attribute then
      pcall(function() n:set_attribute(name, value) end)
    end
    return self
  end
  if n == nil then return "" end
  local ok, v = pcall(function() return n:get_attribute(name) end)
  if not ok or v == nil then return "" end
  return v
end

function NodeSet:each(fn)
  for i = 1, #self._nodes do
    local cont = fn(i, self[i])
    if cont == false then break end
  end
  return self
end

function NodeSet:length()
  return #self._nodes
end

function NodeSet:get(n)
  return self[n] or wrap({}, self._doc)
end

-- element children (skip text nodes) — matches how the plugin uses :children()
function NodeSet:children()
  return self:xpath("./*")
end

function NodeSet:html()
  local n = self._nodes[1]
  if n == nil then return "" end
  local ok, h = pcall(function() return n:to_html() end)
  if not ok or h == nil then return "" end
  return h
end

-- navigation stubs: error loudly so a test that hits them is obvious
local function navStub(name)
  return function()
    error("mm_shim: NodeSet:" .. name .. "() called — not supported offline")
  end
end
NodeSet.select = navStub("select")
NodeSet.submit = navStub("submit")
NodeSet.click  = navStub("click")

----------------------------------------------------------------------
-- HTML(content) host function
----------------------------------------------------------------------
function M.HTML(content)
  local doc = xmlua.HTML.parse(content or "")
  local root = doc:root()
  if root == nil then
    return wrap({}, doc)
  end
  return single(root, doc)
end

----------------------------------------------------------------------
-- Sandbox: load amazon-orders.lua with host globals stubbed, return its env
-- so tests can call its global functions (getOrdersFromSummary, etc.).
-- By default the plugin sees no `io` (like MoneyMoney's signed build: no config
-- file, no debug log, no RegressionTest). Pass {unsigned=true} to give it the
-- real `io`; it then reads/writes amazon_orders.json in the current directory.
----------------------------------------------------------------------
function M.loadPlugin(path, opts)
  opts = opts or {}
  local env = {}

  local MM = {
    md5 = function(s) return tostring(s) end,
    base64 = function(s) return s end,
    urlencode = function(s) return tostring(s) end,
    toEncoding = function(_, s) return s end,
    printStatus = function() end,
    sleep = function() end,
  }

  local JSONmeta = {}
  JSONmeta.__index = JSONmeta
  function JSONmeta:dictionary() return self._d or {} end
  function JSONmeta:set(d) self._d = d; return self end
  function JSONmeta:json() return "{}" end
  local function JSON(s)
    return setmetatable({ _d = {} }, JSONmeta)
  end

  -- Provide standard library + host stubs; fall back to real _G for the rest.
  local overrides = {
    HTML = M.HTML,
    MM = MM,
    JSON = JSON,
    Connection = function() error("Connection() not available offline") end,
    WebBanking = function() end,
    ProtocolWebBanking = "ProtocolWebBanking",
    AccountTypeOther = "AccountTypeOther",
    LoginFailed = "LoginFailed",
    print = function(...) end,      -- silence plugin's load-time prints
  }
  -- Globals the plugin must see as nil. A nil value in `overrides` would be the
  -- same as no entry and fall through to the real _G, so list them separately.
  local hidden = {
    LocalStorage = true,            -- nil at load => top-level cache block is skipped
    io = not opts.unsigned,         -- nil => behaves like the signed build (no fs)
  }
  setmetatable(env, { __index = function(t, k)
    if hidden[k] then return nil end
    local v = overrides[k]
    if v ~= nil then return v end
    return _G[k]
  end })

  local chunk, err = loadfile(path)
  if not chunk then error("loadfile failed: " .. tostring(err)) end
  setfenv(chunk, env)
  chunk()
  return env
end

-- Order code a saved detail page is about (its orderId component), so tests
-- over test/pages/ need not hard-code personal order numbers.
function M.pageOrderCode(content)
  return M.HTML(content):xpath('//*[@data-component="orderId"]'):text():match("[D%d]%d%d%-%d%d%d%d%d%d%d%-%d%d%d%d%d%d%d")
end

-- FNV-1a (32 bit) as hex, to assert on personal strings (addresses) without
-- putting them into the tests.
function M.hash(str)
  local bit = require("bit")
  local h = 0x811c9dc5
  for i = 1, #str do
    h = bit.tobit(bit.bxor(h, str:byte(i)) * 0x01000193 % 2^32)
  end
  return bit.tohex(h)
end

M.NodeSet = NodeSet
M.wrap = wrap
return M
