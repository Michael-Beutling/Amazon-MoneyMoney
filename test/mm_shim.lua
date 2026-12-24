-- mm_shim.lua
-- Emulates the MoneyMoney WebBanking host environment well enough to run the
-- parsing functions of amazon-bestellungen.lua against saved HTML pages offline.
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

local function formUrlEncode(value)
  return (tostring(value or ""):gsub("[^%w%-%.%_%~]", function(ch)
    return string.format("%%%02X", string.byte(ch))
  end))
end

--- MoneyMoney elements:submit: successful controls only.
-- Disabled inputs and inputs without a name are not request parameters.
function NodeSet:submit()
  local form = self._nodes[1]
  if form == nil then
    return nil
  end
  local method = "GET"
  local okMethod, rawMethod = pcall(function() return form:get_attribute("method") end)
  if okMethod and type(rawMethod) == "string" and rawMethod ~= "" then
    method = rawMethod:upper()
  end
  local action = ""
  local okAction, rawAction = pcall(function() return form:get_attribute("action") end)
  if okAction and type(rawAction) == "string" then
    action = rawAction
  end
  local controls = {}
  local okSearch, found = pcall(function() return form:search(".//input|.//textarea|.//select") end)
  if okSearch and found ~= nil then
    for _, node in ipairs(found) do
      local function attr(name)
        local ok, value = pcall(function() return node:get_attribute(name) end)
        if not ok or value == nil then
          return ""
        end
        return value
      end
      if attr("disabled") == "" then
        local name = attr("name")
        local inputType = attr("type"):lower()
        local skipped = name == ""
          or inputType == "submit"
          or inputType == "button"
          or inputType == "image"
          or inputType == "reset"
          or ((inputType == "checkbox" or inputType == "radio") and attr("checked") == "")
        if not skipped then
          controls[#controls + 1] = formUrlEncode(name) .. "=" .. formUrlEncode(attr("value"))
        end
      end
    end
  end
  local body = table.concat(controls, "&")
  if method == "GET" then
    return method, action
  end
  return method, action, body, "application/x-www-form-urlencoded"
end

-- navigation stubs: error loudly so a test that hits them is obvious
local function navStub(name)
  return function()
    error("mm_shim: NodeSet:" .. name .. "() called — not supported offline")
  end
end
NodeSet.select = navStub("select")
NodeSet.click  = navStub("click")

----------------------------------------------------------------------
-- HTML(content) host function
----------------------------------------------------------------------
function M.HTML(content, charset)
  local options = nil
  if charset ~= nil then
    options = { encoding = charset }
  end
  local doc = xmlua.HTML.parse(content or "", options)
  local root = doc:root()
  if root == nil then
    return wrap({}, doc)
  end
  return single(root, doc)
end

----------------------------------------------------------------------
-- Sandbox: load amazon-bestellungen.lua with host globals stubbed, return its env
-- so tests can call its global functions (getOrdersFromSummary, etc.).
----------------------------------------------------------------------
function M.loadPlugin(path, localStorage, hostOverrides)
  local env = {}
  hostOverrides=type(hostOverrides)=='table' and hostOverrides or {}

  local MM = {
    md5 = hostOverrides.md5 or function(s) return tostring(s) end,
    base64 = function(s) return s end,
    urlencode = function(s) return tostring(s) end,
    toEncoding = function(_, s) return s end,
    printStatus = function() end,
    sleep = function() end,
  }

  local function defaultPDF(pdfBytes)
    return {
      text = function()
        if type(pdfBytes) ~= "string" or pdfBytes:sub(1, 5) ~= "%PDF-" then
          return ""
        end
        local tmp = os.tmpname() .. ".pdf"
        local f = assert(io.open(tmp, "wb"))
        f:write(pdfBytes)
        f:close()
        local h = io.popen('command -v pdftotext >/dev/null && pdftotext -layout "' .. tmp .. '" - 2>/dev/null')
        local text = h and h:read("*a") or ""
        if h then h:close() end
        os.remove(tmp)
        if type(text) == "string" and text:gsub("%s", "") ~= "" then
          return text
        end
        -- Fallback without poppler: synthetic fixtures store text as PDF literals.
        local parts = {}
        for lit in pdfBytes:gmatch("%(([^\\)]-)%)") do
          if lit:match("%S") then
            table.insert(parts, lit)
          end
        end
        return table.concat(parts, "\n")
      end,
    }
  end

  local JSONmeta = {}
  JSONmeta.__index = JSONmeta
  function JSONmeta:dictionary() return self._d or {} end
  function JSONmeta:set(d) self._d = d; return self end
  function JSONmeta:json() return "{}" end
  local function JSON(s)
    local d = {}
    if type(s) == "string" then
      if s:match("^%s*<") then
        error("JSON: HTML content")
      end
      -- Minimal object parser for offline tests (flat objects: strings, booleans, numbers).
      for k, v in s:gmatch('"([^"]+)"%s*:%s*"([^"]*)"') do
        d[k] = v
      end
      for k, v in s:gmatch('"([^"]+)"%s*:%s*(true|false)') do
        if d[k] == nil then
          d[k] = (v == "true")
        end
      end
      for k, v in s:gmatch('"([^"]+)"%s*:%s*(%-?%d+%.?%d*)') do
        if d[k] == nil then
          d[k] = tonumber(v)
        end
      end
    end
    return setmetatable({ _d = d }, JSONmeta)
  end

  -- Provide standard library + host stubs; fall back to real _G for the rest.
  local overrides = {
    HTML = M.HTML,
    MM = MM,
    JSON = JSON,
    PDF = hostOverrides.PDF or defaultPDF,
    LocalStorage = localStorage,    -- optional storage enables load-time migration tests
    Connection = function() error("Connection() not available offline") end,
    WebBanking = function() end,
    ProtocolWebBanking = "ProtocolWebBanking",
    AccountTypeOther = "AccountTypeOther",
    LoginFailed = "LoginFailed",
    io = nil,                       -- nil => behaves like signed build (no fs)
    print = function(...) end,      -- silence plugin's load-time prints
  }
  setmetatable(env, { __index = function(t, k)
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

M.NodeSet = NodeSet
M.wrap = wrap
return M
