-- Passkey-Login (#45): eine versteckte Fehlerbox (aok-hidden) ist kein Fehler, die
-- Passkey-Seite führt zum Passwort-Link, fehlt er oder kehrt die Seite wieder, gibt es
-- eine klare Meldung statt Abbruch mit "Passkey-Fehler" oder Schleife.
-- Run: ./test/run.sh test/test_login_passkey_password_fallback.lua
---@diagnostic disable: duplicate-set-field
package.path = "./test/?.lua;" .. package.path
local mm = require("mm_shim")

local claimHtml = [[<html><body>
<form id="ap_login_form" name="signIn" method="post" action="https://www.amazon.de/ax/claim">
  <input type="hidden" name="appAction" value="SIGNIN_CLAIM_COLLECT"/>
  <input type="text" id="ap_email_login" name="email" value=""/>
  <input type="password" id="auth-credential-autofill-hint" name="password" value=""/>
</form></body></html>]]

local hiddenErrorBox = [[<div id="passkey-error-alert" class="a-section aok-hidden">]]
  .. [[<div id="auth-error-message-box" class="a-box a-alert a-alert-error"><h4>Passkey-Fehler</h4>]]
  .. [[<p>Ein Fehler ist aufgetreten.</p></div></div>]]

local passwordLink = [[<a href="/ax/claim/auth?arb=X&amp;selectedChallengeType=password">Gib dein Passwort ein.</a>]]

-- Passkey-Seite wie im Issue beschrieben; Passwort-Link optional.
local function passkeyHtml(withLink)
  return "<html><body>" .. hiddenErrorBox .. [[
<h1>Deinen Passkey verwenden</h1>
<form id="unified-passkey-form" method="post" action="/ax/claim/auth"><input type="hidden" name="arb" value="X"/></form>
]] .. (withLink and passwordLink or "") .. "</body></html>"
end

local pwHtml = [[<html><body><form name="signIn" method="post" action="https://www.amazon.de/ap/signin">
  <input type="hidden" name="appAction" value="SIGNIN_PASSWORD_ASSERT"/>
  <input type="password" id="ap_password" name="password" value=""/></form></body></html>]]

local loggedInHtml = [[<html><body><form action="/gp/css/order-history"><select name="timeFilter">]]
  .. [[<option value="last30">30</option></select></form><span class="nav-shortened-name">Ada</span></body></html>]]

-- Plugin mit festgelegter Folge von Formular-Antworten; GETs werden mitgeschrieben.
local function newLogin(responses)
  local env = mm.loadPlugin("amazon-bestellungen.lua", { loginCounter = 0 })
  env.MM = setmetatable({ printStatus = function() end }, { __index = env.MM })
  env.print = function() end
  local gets = {}
  env.connectShop = function(_, url)
    gets[#gets + 1] = tostring(url)
    if tostring(url):find("selectedChallengeType=password", 1, true) then
      return mm.HTML(pwHtml)
    end
    return mm.HTML(claimHtml)
  end
  env.connectShopForm = function(form)
    form:submit()
    local nextPage = table.remove(responses, 1)
    assert(nextPage ~= nil, "unexpected extra form submit")
    return nextPage
  end
  env.discoverAmazonSubAccounts = function()
    return {}, nil
  end
  return env, gets
end

local function login(env)
  return env.InitializeSession2(env.ProtocolWebBanking, "Amazon", 1,
    { "user@example.com", "secret-pw" }, true)
end

local function passwordGets(gets)
  local n = 0
  for _, url in ipairs(gets) do
    if url:find("selectedChallengeType=password", 1, true) then
      n = n + 1
    end
  end
  return n
end

-- 1) Versteckte Fehlerbox + Passwort-Link: Login über die Passwortseite gelingt.
do
  local env, gets = newLogin({ mm.HTML(passkeyHtml(true)), mm.HTML(loggedInHtml) })
  assert(env.amazonAuthAlertText(mm.HTML(passkeyHtml(true))) == "",
    "hidden aok-hidden error box must not count as alert")
  local res = login(env)
  assert(res == nil, "login via password link expected, got: " .. tostring(res))
  assert(passwordGets(gets) == 1, "password link must be opened once")
end

-- 2) Sichtbare Fehlerbox bleibt ein Fehler.
do
  local visible = mm.HTML([[<html><body><div id="auth-error-message-box" class="a-box a-alert a-alert-error">]]
    .. [[<h4>Ein Problem ist aufgetreten</h4><p>Ihr Passwort ist falsch.</p></div></body></html>]])
  local env = newLogin({})
  local text = env.amazonAuthAlertText(visible)
  assert(text:find("Ihr Passwort ist falsch.", 1, true), "visible alert expected, got: [" .. text .. "]")
end

-- 3) Passkey-Seite ohne Passwort-Link: klare Meldung, kein "Passkey-Fehler".
do
  local env, gets = newLogin({ mm.HTML(passkeyHtml(false)) })
  local res = login(env)
  assert(type(res) == "string" and res:find("Passwort-Link", 1, true),
    "clear message about missing password link expected, got: " .. tostring(res))
  assert(not res:find("Passkey-Fehler", 1, true), "hidden box text must not leak: " .. res)
  assert(passwordGets(gets) == 0)
end

-- 4) Passkey-Seite erscheint erneut: Einmal-Schutz statt Schleife.
do
  local env, gets = newLogin({ mm.HTML(passkeyHtml(true)), mm.HTML(passkeyHtml(true)), mm.HTML(loggedInHtml) })
  local res = login(env)
  assert(type(res) == "string" and res:find("erneut", 1, true),
    "loop guard message expected, got: " .. tostring(res))
  assert(passwordGets(gets) == 1, "password link must be opened only once, got " .. passwordGets(gets))
end

-- 5) GET des Passwort-Links liefert direkt wieder die Passkey-Seite: Einmal-Schutz greift.
do
  local env, gets = newLogin({ mm.HTML(passkeyHtml(true)) })
  local baseGet = env.connectShop
  env.connectShop = function(method, url)
    local page = baseGet(method, url)
    if tostring(url):find("selectedChallengeType=password", 1, true) then
      return mm.HTML(passkeyHtml(true))
    end
    return page
  end
  local res = login(env)
  assert(type(res) == "string" and res:find("erneut", 1, true),
    "loop guard message expected, got: " .. tostring(res))
  assert(passwordGets(gets) == 1, "password link must be opened only once, got " .. passwordGets(gets))
end

-- 6) Auch display:none (mit und ohne Leerzeichen) versteckt die Fehlerbox.
do
  local env = newLogin({})
  local byAncestor = mm.HTML([[<html><body><div style="display: none">]]
    .. [[<div id="auth-error-message-box">STYLE-FEHLER</div></div></body></html>]])
  assert(env.amazonAuthAlertText(byAncestor) == "",
    "display:none on ancestor must not count as alert")
  local bySelf = mm.HTML([[<html><body><div id="auth-error-message-box" style="display:none">FEHLER</div></body></html>]])
  assert(env.amazonAuthAlertText(bySelf) == "",
    "display:none on the box itself must not count as alert")
end

-- 7) Passwortseite mit restlichem Passkey-Formular: signIn-Formular hat Vorrang,
-- der Passwort-Link wird nicht geöffnet und der Login läuft direkt weiter.
do
  local pwWithPasskeyForm = "<html><body>" .. hiddenErrorBox
    .. [[<form id="unified-passkey-form" method="post" action="/ax/claim/auth"></form>]]
    .. [[<form name="signIn" method="post" action="https://www.amazon.de/ap/signin">]]
    .. [[<input type="hidden" name="appAction" value="SIGNIN_PASSWORD_ASSERT"/>]]
    .. [[<input type="password" id="ap_password" name="password" value=""/></form>]]
    .. passwordLink .. "</body></html>"
  local env, gets = newLogin({ mm.HTML(pwWithPasskeyForm), mm.HTML(loggedInHtml) })
  local isPasskey = env.amazonPasskeyPasswordLink(mm.HTML(pwWithPasskeyForm))
  assert(not isPasskey, "page with signIn form must not count as passkey page")
  local res = login(env)
  assert(res == nil, "login via present signIn form expected, got: " .. tostring(res))
  assert(passwordGets(gets) == 0, "password link must not be opened when signIn form is present")
end

-- 8) Passkey-Seite ohne hinterlegtes Passwort: klare Meldung, kein GET des Links.
do
  local env, gets = newLogin({ mm.HTML(passkeyHtml(true)) })
  local res = env.InitializeSession2(env.ProtocolWebBanking, "Amazon", 1,
    { "user@example.com", "" }, true)
  assert(type(res) == "string" and res:find("kein Passwort", 1, true),
    "clear message about missing password expected, got: " .. tostring(res))
  assert(passwordGets(gets) == 0, "password link must not be opened without a password")
end

-- 9) Erzwungener Neu-Login (connectShopWithCheck) landet auf der Passkey-Seite:
-- Wechsel zur Passwort-Seite und Anmeldung wie im Login.
do
  local env = mm.loadPlugin("amazon-bestellungen.lua", { loginCounter = 0 })
  env.MM = setmetatable({ printStatus = function() end }, { __index = env.MM })
  env.print = function() end
  env.HTML = mm.HTML
  env.rememberShopCredentials("user@example.com", "secret-pw")
  local detailsCalls = 0
  env.connectShopRaw = function(_, url)
    if tostring(url):find("selectedChallengeType=password", 1, true) then
      return pwHtml, "utf-8"
    end
    detailsCalls = detailsCalls + 1
    if detailsCalls == 1 then
      return passkeyHtml(true), "utf-8"
    end
    return loggedInHtml, "utf-8"
  end
  local submits = 0
  env.connectShopForm = function(form)
    form:submit()
    submits = submits + 1
    return mm.HTML(loggedInHtml)
  end
  local page = env.connectShopWithCheck("GET",
    "https://www.amazon.de/gp/your-account/order-details?orderID=1")
  assert(page ~= nil and page:xpath('//span[@class="nav-shortened-name"]'):text() == "Ada",
    "forced re-login via password page expected")
  assert(submits == 1, "password form must be submitted once, got " .. submits)
end

-- 10) Erzwungener Neu-Login ohne Passwort (Cookie-only): Passkey-Seite unverändert zurück.
do
  local env = mm.loadPlugin("amazon-bestellungen.lua", { loginCounter = 0 })
  env.MM = setmetatable({ printStatus = function() end }, { __index = env.MM })
  env.print = function() end
  env.HTML = mm.HTML
  env.connectShopRaw = function()
    return passkeyHtml(true), "utf-8"
  end
  env.connectShopForm = function()
    error("must not submit any form in cookie-only session")
  end
  local page = env.connectShopWithCheck("GET",
    "https://www.amazon.de/gp/your-account/order-details?orderID=1")
  assert(page ~= nil and page:xpath('//form[@id="unified-passkey-form"]'):length() == 1,
    "cookie-only session must return the passkey page unchanged")
end

print("test_login_passkey_password_fallback OK")
