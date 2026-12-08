-- Unit-Tests für ausgewählte Pure-Logik in "Presidential Bank.lua".
-- Diese Tests stubben die nötigen MoneyMoney-Globals, damit keine echten HTTP-Requests passieren.

function WebBanking(_) end

ProtocolWebBanking = "WebBanking"
LoginFailed = "LoginFailed"

-- MoneyMoney-Typen (numerische Values sind im Extension-Code nur für Gleichheit relevant).
AccountTypeGiro = 1
AccountTypeSavings = 2
AccountTypeCreditCard = 3
AccountTypeLoan = 4
AccountTypeSecurities = 5

local presidentialResponses = {}
function Connection()
  return {
    request = function()
      return table.remove(presidentialResponses, 1)
    end,
    getCookies = function()
      return ""
    end,
  }
end

MM = {
  printStatus = function() end,
  urlencode = function(value)
    return tostring(value)
  end,
}

local function assertEq(actual, expected, label)
  if actual == expected then
    print("OK    " .. label .. " = " .. tostring(actual))
  else
    print("FAIL  " .. label .. ": expected=" .. tostring(expected) .. ", actual=" .. tostring(actual))
    os.exit(1)
  end
end

local function assertTrue(value, label)
  assertEq(value == true, true, label)
end

local function assertNear(actual, expected, eps, label)
  eps = eps or 0.001
  if math.abs((actual or 0) - expected) < eps then
    print("OK    " .. label .. " = " .. tostring(actual))
  else
    print("FAIL  " .. label .. ": expected~" .. tostring(expected) .. ", actual=" .. tostring(actual))
    os.exit(1)
  end
end

-- Load extension (defines globals we test)
dofile("Presidential Bank.lua")

do
  local oldConnection = Connection()
  LocalStorage = {
    connection = oldConnection,
    connectionAccountKey = "user@example.com"
  }
  _G.resetStaleSessionForFreshLogin(LocalStorage, "user@example.com")
  assert(LocalStorage.connection ~= oldConnection,
    "stale session must use a fresh connection for credential login")
  assert(LocalStorage.connectionAccountKey == "user@example.com",
    "fresh login must preserve the account key")
end

-- normalizeWhitespace
assertEq(normalizeWhitespace("  a   b  "), "a b", "normalizeWhitespace.compress")
assertEq(normalizeWhitespace("   "), "", "normalizeWhitespace.trim-empty")

-- parseTransactionDescription: Pattern 1 (prefix + ENTITY / NAME - DETAILS)
do
  local name, purpose = parseTransactionDescription("Withdrawal / Empfänger - Details  ")
  assertEq(name, "Empfänger", "parseTransactionDescription.pattern1.name")
  assertEq(purpose, "Withdrawal - Details", "parseTransactionDescription.pattern1.purpose")
end

-- parseTransactionDescription: Pattern 2 (prefix / NAME - DETAILS)
do
  local name, purpose = parseTransactionDescription("Deposit / Name - Details")
  assertEq(name, "Name", "parseTransactionDescription.pattern2.name")
  assertEq(purpose, "Deposit - Details", "parseTransactionDescription.pattern2.purpose")
end

-- parseTransactionDescription: Pattern 3 (Before / After - no mandatory dash in first slash)
do
  local name, purpose = parseTransactionDescription("Prefix / Name - Details")
  assertEq(name, "Name", "parseTransactionDescription.pattern3.name")
  assertEq(purpose, "Prefix - Details", "parseTransactionDescription.pattern3.purpose")
end

-- parseTransactionDescription: fallback (simple description)
do
  local name, purpose = parseTransactionDescription("Just a plain string")
  assertEq(name, "", "parseTransactionDescription.fallback.name")
  assertEq(purpose, "Just a plain string", "parseTransactionDescription.fallback.purpose")
end

-- extractAccountNumber
do
  local v1 = extractAccountNumber("123")
  assertEq(v1, "123", "extractAccountNumber.string")

  local v2 = extractAccountNumber({ hostValue = "HOST-1", displayValue = "DISP-1" })
  assertEq(v2, "HOST-1", "extractAccountNumber.table.hostValue")

  local v3 = extractAccountNumber({ displayValue = "DISP-2" })
  assertEq(v3, "DISP-2", "extractAccountNumber.table.displayValue")

  local v4 = extractAccountNumber(nil)
  assertEq(v4, nil, "extractAccountNumber.nil")
end

-- buildWebsiteAccountLabel
do
  local fullAccount = "12345678"
  local maskSuffix = "*5678"
  local nickname = "Checking"

  local websiteLabel = buildWebsiteAccountLabel(
    { nickname = nickname },
    "unknown",
    nickname .. " " .. maskSuffix
  )
  assertEq(websiteLabel, nickname .. " " .. maskSuffix, "buildWebsiteAccountLabel.fromApi")

  local fromFull = buildWebsiteAccountLabel(
    { nickname = nickname },
    fullAccount,
    maskSuffix
  )
  assertEq(fromFull, nickname .. " " .. maskSuffix, "buildWebsiteAccountLabel.neverExposesFullNumber")

  local fallback = buildWebsiteAccountLabel(
    { nickname = nickname },
    nil,
    maskSuffix
  )
  assertEq(fallback, nickname .. " " .. maskSuffix, "buildWebsiteAccountLabel.fallbackToWebsiteLabel")

  local maskedOnly = buildWebsiteAccountLabel({}, fullAccount, nil)
  assertEq(maskedOnly, maskSuffix, "buildWebsiteAccountLabel.maskedOnly")
end

-- parseAccounts
do
  local fullAccount = "12345678"
  local maskSuffix = "*5678"
  local nickname = "Checking"

  local accounts = parseAccounts({
    {
      id = "D0",
      nickname = nickname,
      accountNumber = fullAccount,
      accountType = "checking"
    }
  })
  assertEq(#accounts, 1, "parseAccounts.count")
  assertEq(accounts[1].accountNumber, nickname .. " " .. maskSuffix, "parseAccounts.accountNumber.maskedOnly")
  assertEq(accounts[1]._internalId, "D0", "parseAccounts.internalId")
  assertEq(accounts[1].attributes[1], "statements", "parseAccounts.statementsAttribute")

  local maskedAccounts = parseAccounts({
    {
      id = "D1",
      nickname = nickname,
      accountNumber = { displayValue = maskSuffix },
      displayAccountNumber = maskSuffix,
      accountType = "checking"
    }
  })
  assertEq(maskedAccounts[1].accountNumber, nickname .. " " .. maskSuffix, "parseAccounts.accountNumber.websiteFallback")

  local availableBalanceAccounts = parseAccounts({
    {
      id = "D2",
      nickname = nickname,
      accountNumber = fullAccount,
      accountType = "checking",
      balance = "invalid",
      availableBalance = "42.50",
    }
  })
  assertEq(availableBalanceAccounts[1]._balance, 42.5,
    "parseAccounts.usesValidAvailableBalance")

  local missingNumberOk = pcall(parseAccounts, {
    {id = "D3", nickname = nickname, accountType = "checking"}
  })
  assertEq(missingNumberOk, false, "parseAccounts.rejectsMissingNumber")

  local missingNameOk = pcall(parseAccounts, {
    {id = "D4", accountNumber = fullAccount, accountType = "checking"}
  })
  assertEq(missingNameOk, false, "parseAccounts.rejectsMissingName")

  local unknownTypeOk = pcall(parseAccounts, {
    {id = "D5", nickname = nickname, accountNumber = fullAccount, accountType = "unknown"}
  })
  assertEq(unknownTypeOk, false, "parseAccounts.rejectsUnknownType")
end

assertEq(
  _G.classifyLoginRedirectError({targetView = "consumer_login"}),
  "Anmeldeserver meldet eine ungültige Login-Weiterleitung.",
  "classifyLoginRedirectError.consumerLogin")

-- mapAccountType
do
  assertEq(mapAccountType("checking"), AccountTypeGiro, "mapAccountType.checking")
  assertEq(mapAccountType("savings"), AccountTypeSavings, "mapAccountType.savings")
  assertEq(mapAccountType("credit"), AccountTypeCreditCard, "mapAccountType.credit")
  assertEq(mapAccountType("loan"), AccountTypeLoan, "mapAccountType.loan")
  assertEq(mapAccountType("investment"), AccountTypeSecurities, "mapAccountType.investment")
  assertEq(mapAccountType("unknown-type"), nil, "mapAccountType.unknown")
end

-- isValidAccountId
do
  assertEq(isValidAccountId("0"), false, "isValidAccountId.zero")
  assertEq(isValidAccountId("PLACEHOLDER"), false, "isValidAccountId.placeholder")
  assertEq(isValidAccountId("0000000000"), false, "isValidAccountId.all-zeros")
  assertEq(isValidAccountId("987654321"), true, "isValidAccountId.valid")
end

-- parseDate: YYYY-MM-DD + US MM/DD/YYYY
do
  local ymd = os.time({ year = 2026, month = 1, day = 1 })
  local parsed = parseDate("2026-01-01")
  assertEq(parsed, ymd, "parseDate.ymd")

  local mdY = os.time({ year = 1970, month = 1, day = 1 })
  local parsed2 = parseDate("1/1/1970")
  assertEq(parsed2, mdY, "parseDate.mdy")
  assertEq(parseDate("2026-02-31"), nil, "parseDate.rejectsInvalidCalendarDay")
end

-- SCDI-Statement parser contracts
do
  local form = parseScdiStatementForm([[
    <form action="/scdi/Statement/statement" method="post">
      <input name="AccountNumber" value="55008429">
      <input name="__RequestVerificationToken" value="token-1">
    </form>
  ]])
  assertEq(form.action, "/scdi/Statement/statement", "scdiForm.action")
  assertEq(form.accountNumber, "55008429", "scdiForm.accountNumber")
  assertEq(form.requestVerificationToken, "token-1", "scdiForm.token")

  assertEq(
    buildScdiStatementPostData("55008429", 8, 2026, "token-1"),
    "AccountNumber=55008429&drMonth=8&drYear=2026&__RequestVerificationToken=token-1",
    "scdiPostData")

  local statements = parseScdiStatementResults([[
    <a href="/scdi/Statement/download?id=abc">August 2026 Statement</a>
  ]], "https://secure2.presidential.com/scdi/Statement/statement")
  assertEq(#statements, 1, "scdiResults.count")
  assertEq(statements[1].name, "August 2026 Statement", "scdiResults.name")
  assertEq(statements[1].periodEnd, "2026-08-31", "scdiResults.periodEnd")
  assertEq(statements[1].formats, "PDF", "scdiResults.format")
  assertTrue(isPdfResponse("%PDF-1.7", "application/pdf"), "pdfResponse.valid")
  assertTrue(not isPdfResponse("<html>", "text/html"), "pdfResponse.html")
end

-- extractCookieValue
do
  local c = "SESSION_TOKEN=AAA; rftoken=BBB; other=CCC"
  assertEq(extractCookieValue(c, "rftoken"), "BBB", "extractCookieValue.rftoken")
  assertEq(extractCookieValue(c, "missing"), nil, "extractCookieValue.missing=nil")
  assertEq(extractCookieValue(nil, "rftoken"), nil, "extractCookieValue.nil.cookies")
end

-- extractCsrfTokenFromCookies
do
  local c = "CSRFToken=XYZ; SESSION_TOKEN=AAA"
  assertEq(extractCsrfTokenFromCookies(c), "XYZ", "extractCsrfTokenFromCookies.ok")
  assertEq(extractCsrfTokenFromCookies("nope=1"), nil, "extractCsrfTokenFromCookies.none=nil")
end

-- withCookieHeader / mergeSessionCookie / applyResponseCookies
do
  mergeSessionCookie("SESSION_TOKEN", "AAA")
  mergeSessionCookie("CSRFToken", "XYZ")
  local h = withCookieHeader({})
  assertEq(h["Cookie"], "SESSION_TOKEN=AAA; CSRFToken=XYZ", "withCookieHeader.Cookie")

  mergeSessionCookie("rftoken", "RF-99")
  h = withCookieHeader({})
  assertEq(extractCookieValue(h["Cookie"], "rftoken"), "RF-99", "mergeSessionCookie.rftoken")

  mergeSessionCookie("rftoken", "RF-NEW")
  h = withCookieHeader({})
  assertEq(extractCookieValue(h["Cookie"], "rftoken"), "RF-NEW", "mergeSessionCookie.update")

  mergeSessionCookie("rftoken", "token%2Fwith%25percent")
  h = withCookieHeader({})
  assertEq(
    extractCookieValue(h["Cookie"], "rftoken"),
    "token%2Fwith%25percent",
    "mergeSessionCookie.preservesPercentCaptures")

  mergeSessionCookie("MAF_IB_testdevice", "trust-token")
  assertEq(hasPrivateDeviceCookie(), true, "hasPrivateDeviceCookie.mafIb")
  assertEq(hasPrivateDeviceCookieInMap({ MAF_IB_abc = "x" }), true, "hasPrivateDeviceCookieInMap.mafIb")
  assertEq(hasPrivateDeviceCookie("SESSION_TOKEN=1"), false, "hasPrivateDeviceCookie.withoutMaf")

  assertEq(isSessionScopedCookieName("SESSION_TOKEN"), true, "isSessionScopedCookieName.session")
  assertEq(isSessionScopedCookieName("MAF_IB_testdevice"), false, "isSessionScopedCookieName.mafKept")
  local staleStorage = {
    connectionAccountKey = "user1",
    connectionsByAccount = {
      ["user1"] = {
        sessionCookies = {
          SESSION_TOKEN = "DEAD",
          CSRFToken = "X",
          MAF_IB_testdevice = "trust-token",
        },
        rftoken = "RF",
        csrfToken = "X",
        deviceRegisteredPrivate = true,
        loginComplete = true,
      },
    },
    presidentialSessionCookies = {
      SESSION_TOKEN = "DEAD",
      MAF_IB_testdevice = "trust-token",
    },
    presidentialDevicePrivate = true,
    presidentialLoginComplete = true,
  }
  clearStaleSessionTokens(staleStorage, "user1")
  assertEq(
    staleStorage.connectionsByAccount["user1"].sessionCookies.MAF_IB_testdevice,
    "trust-token",
    "clearStaleSessionTokens.keepsMaf")
  assertEq(
    staleStorage.connectionsByAccount["user1"].sessionCookies.SESSION_TOKEN,
    nil,
    "clearStaleSessionTokens.dropsSessionToken")
  assertEq(
    staleStorage.connectionsByAccount["user1"].deviceRegisteredPrivate,
    true,
    "clearStaleSessionTokens.keepsPrivateFlag")
  assertEq(
    staleStorage.presidentialLoginComplete,
    nil,
    "clearStaleSessionTokens.clearsLoginComplete")

  applyResponseCookies({ { name = "Set-Cookie", value = "rftoken=FROM-HEADER; Path=/" } })
  h = withCookieHeader({})
  assertEq(extractCookieValue(h["Cookie"], "rftoken"), "FROM-HEADER", "applyResponseCookies.setCookieEntry")
end

-- buildEmptyMultipartRequest: Boundary in Content-Type und Body muessen zusammenpassen.
do
  local body, contentType = buildEmptyMultipartRequest()
  local boundary = contentType:match("boundary=(.+)$")
  assertEq(boundary, "----geckoformboundary7b1f0c2d9e4a4f6b8c3d2e1f0a9b8c7d", "emptyMultipart.boundaryInContentType")
  assertEq(body, "--" .. boundary .. "--\r\n", "emptyMultipart.body")
end

-- loginRedirectRequiresMfa: only skip TOTP on clear success; MFA redirect stays MFA
do
  assertEq(
    loginRedirectRequiresMfa({ targetView = "mfa" }, '{"targetView":"mfa"}'),
    true,
    "loginRedirectRequiresMfa.mfaView")
  assertEq(
    loginRedirectRequiresMfa(
      { targetView = "redirect", targetData = "nxg-olb/mfa" },
      '{"targetData":"nxg-olb/mfa","targetView":"redirect"}'),
    true,
    "loginRedirectRequiresMfa.redirectToMfa")
  assertEq(
    loginRedirectRequiresMfa({ targetView = "redirect" }, '{"targetView":"redirect"}'),
    true,
    "loginRedirectRequiresMfa.bareRedirectRequiresMfa")
  assertEq(
    loginRedirectRequiresMfa({ targetView = "success" }, '{"targetView":"success"}'),
    false,
    "loginRedirectRequiresMfa.successView")
  assertEq(
    loginRedirectRequiresMfa(
      { targetView = "redirect", resultURL = "/dbank/live/app/postLogin" },
      '{"targetView":"redirect","resultURL":"/dbank/live/app/postLogin"}'),
    false,
    "loginRedirectRequiresMfa.resultURL")
  assertEq(
    loginRedirectRequiresMfa(
      { targetView = "redirect", resultURL = "/dbank/live/app/mfa" },
      "{}"),
    true,
    "loginRedirectRequiresMfa.resultUrlMfa")
  assertEq(
    loginRedirectRequiresMfa({ mfaRequired = false }, "{}"),
    false,
    "loginRedirectRequiresMfa.mfaRequiredFalse")
end

-- mfaLSO / Private Device cookie wiring for post-restart MFA skip
do
  clearInMemorySessionCookies()
  connection = Connection()
  mergeSessionCookie("MAF_IB_zzz", "trust-value-99")
  assertEq(getMfaLsoQueryValue(), "trust-value-99", "getMfaLsoQueryValue.fromMaf")
  assertEq(
    buildLoginRedirectUrl("trust-value-99"),
    "https://www.presidentialpcbanking.com/auth-olb/live/v1/login/redirect?mfaLSO=trust-value-99",
    "buildLoginRedirectUrl.withLso")
  assertEq(
    buildLoginRedirectUrl(""),
    "https://www.presidentialpcbanking.com/auth-olb/live/v1/login/redirect?mfaLSO=",
    "buildLoginRedirectUrl.emptyLso")

  clearInMemorySessionCookies()
  connection = Connection()
  local storage = {
    connectionAccountKey = "user1",
    connectionsByAccount = {
      ["user1"] = {
        sessionCookies = { MAF_IB_zzz = "restored-token", SESSION_TOKEN = "dead" },
        deviceRegisteredPrivate = true,
      },
    },
  }
  assertEq(ensurePrivateDeviceCookiesApplied(storage, "user1"), true, "ensurePrivateDeviceCookiesApplied.ok")
  assertEq(hasPrivateDeviceCookie(), true, "ensurePrivateDeviceCookiesApplied.hasCookie")
  assertEq(getMfaLsoQueryValue(), "restored-token", "ensurePrivateDeviceCookiesApplied.mfaLso")
end

-- EndSession / persist must never leave Connection userdata in LocalStorage
do
  clearInMemorySessionCookies()
  connection = Connection()
  mergeSessionCookie("MAF_IB_persist", "keep-me")
  mergeSessionCookie("SESSION_TOKEN", "sess")
  LocalStorage = { connectionAccountKey = "user1" }
  persistSessionState(LocalStorage)
  assertEq(
    LocalStorage.connectionsByAccount["user1"].connection,
    nil,
    "persistSessionState.neverStoresConnection")
  assertEq(LocalStorage.connection, nil, "persistSessionState.clearsTopConnection")
  assertEq(
    LocalStorage.connectionsByAccount["user1"].sessionCookies.MAF_IB_persist,
    "keep-me",
    "persistSessionState.keepsMafCookies")
  assertEq(
    LocalStorage.presidentialPrivateDeviceCookies.MAF_IB_persist,
    "keep-me",
    "persistSessionState.dedicatedPrivateSlot")
  assertEq(
    getPersistedSessionSnapshot(LocalStorage, "user1").sessionCookies.MAF_IB_persist,
    "keep-me",
    "persistSessionState.snapshotStillWorks")
end

-- Dedicated private-device slot restores mfaLSO after simulated MM restart
do
  clearInMemorySessionCookies()
  connection = Connection()
  local storage = {
    connectionAccountKey = "user1",
    presidentialPrivateDeviceCookies = { MAF_IB_zzz = "dedicated-token" },
    presidentialPrivateDeviceAccountKey = "user1",
  }
  assertEq(ensurePrivateDeviceCookiesApplied(storage, "user1"), true, "dedicatedSlot.ensure")
  assertEq(getMfaLsoQueryValue(), "dedicated-token", "dedicatedSlot.mfaLso")
  assertEq(
    diagnosePersistedPrivateDevice(storage, "user1"):match("dedicated=true") ~= nil,
    true,
    "dedicatedSlot.diagnose")

  -- Account-Key-Mismatch darf Private-Device nicht blockieren (Log dedicated=true/privateCount=0)
  clearInMemorySessionCookies()
  connection = Connection()
  local mismatched = {
    presidentialPrivateDeviceCookies = { MAF_IB_zzz = "mismatch-token" },
    presidentialPrivateDeviceAccountKey = "old-user",
  }
  assertEq(
    ensurePrivateDeviceCookiesApplied(mismatched, "new-user"),
    true,
    "dedicatedSlot.keyMismatch.ensure")
  assertEq(getMfaLsoQueryValue(), "mismatch-token", "dedicatedSlot.keyMismatch.mfaLso")

  -- Shareview-Muster: flacher Cookie-Header-String
  clearInMemorySessionCookies()
  connection = Connection()
  local withHeader = {
    presidentialPrivateDeviceCookieHeader = "MAF_IB_hdr=header-token",
  }
  assertEq(
    ensurePrivateDeviceCookiesApplied(withHeader, "any"),
    true,
    "dedicatedSlot.header.ensure")
  assertEq(getMfaLsoQueryValue(), "header-token", "dedicatedSlot.header.mfaLso")

  clearInMemorySessionCookies()
  connection = Connection()
  mergeSessionCookie("MAF_IB_persist2", "hdr-save")
  local persistStore = { connectionAccountKey = "user1" }
  persistSessionState(persistStore)
  assertEq(
    type(persistStore.presidentialPrivateDeviceCookieHeader) == "string"
      and persistStore.presidentialPrivateDeviceCookieHeader:match("MAF_IB_persist2=hdr%-save") ~= nil,
    true,
    "persistSessionState.writesCookieHeader")
end

-- MFA im Browser-Ablauf (nxg-ui/v1/authentication): Methoden, Anforderung, Verifizierung.
do
  local originalJson = JSON
  local jsonByText = {}
  JSON = function(value)
    if jsonByText[value] then
      return { dictionary = function() return jsonByText[value] end }
    end
    return { dictionary = function() return nil end }
  end

  -- Die Erweiterung haelt "connection" als modulweite lokale Variable; sie wird
  -- nur ueber Connection() (Global) neu gesetzt. Daher Connection() ersetzen und
  -- ueber resetStaleSessionForFreshLogin installieren.
  local originalConnection = Connection
  local recorded = {}
  local queue = {}
  Connection = function()
    return {
      request = function(_, method, url, body, _, headers)
        table.insert(recorded, { method = method, url = url, body = body, headers = headers })
        return table.remove(queue, 1)
      end,
      getCookies = function()
        return ""
      end,
    }
  end
  local function useRecordingConnection(responses)
    recorded = {}
    queue = responses
    LocalStorage = {}
    _G.resetStaleSessionForFreshLogin(LocalStorage, "mfa-test@example.invalid")
  end

  local methods = extractMfaMethods({
    validatedTotpToken = { id = "totp-1" },
    validatedPhoneNumbers = { { number = "+49 1", SMS_id = "sms-1", voice_id = "voice-1" } },
    validatedEmail = { id = "email-1", address = "a@example.invalid" },
  })
  assertEq(#methods, 4, "mfaMethods.count")
  assertEq(methods[1].protocol .. ":" .. methods[1].id .. ":" .. methods[1].type, "TOTP:totp-1:totp", "mfaMethods.totp")
  assertEq(methods[2].protocol .. ":" .. methods[2].id, "SMS:sms-1", "mfaMethods.sms")
  assertEq(methods[3].protocol .. ":" .. methods[3].id, "VOICE:voice-1", "mfaMethods.voice")
  assertEq(methods[4].protocol .. ":" .. methods[4].id, "EMAIL:email-1", "mfaMethods.email")
  assertEq(#extractMfaMethods({}), 0, "mfaMethods.none")
  local noNumber, noNumberError = extractMfaMethods({ validatedPhoneNumbers = { { SMS_id = "sms-1" } } })
  assertEq(noNumber, nil, "mfaMethods.phoneNumberMissing.methods")
  assertEq(noNumberError, "Telefonnummer fehlt in der MFA-Konfiguration.", "mfaMethods.phoneNumberMissing.error")
  local badPhone, badPhoneError = extractMfaMethods({ validatedPhoneNumbers = { "+49 1" } })
  assertEq(badPhone, nil, "mfaMethods.phoneNotTable.methods")
  assertEq(badPhoneError, "Ungültiger Telefoneintrag in der MFA-Konfiguration.", "mfaMethods.phoneNotTable.error")
  local noAddress, noAddressError = extractMfaMethods({ validatedEmail = { id = "email-1" } })
  assertEq(noAddress, nil, "mfaMethods.emailAddressMissing.methods")
  assertEq(noAddressError, "E-Mail-Adresse fehlt in der MFA-Konfiguration.", "mfaMethods.emailAddressMissing.error")

  jsonByText["MFA-GET"] = {
    validatedTotpToken = { id = "totp-1" },
    validatedPhoneNumbers = { { number = "+49 1", SMS_id = "sms-1", voice_id = "voice-1" } },
    validatedEmail = { id = "email-1", address = "a@example.invalid" },
  }
  jsonByText["MFA-REQ-OK"] = { status = "VERIFICATION_REQUIRED" }
  jsonByText["MFA-REQ-BAD"] = { status = "SOMETHING" }
  useRecordingConnection({ "MFA-REQ-OK" })
  assertEq(requestMfaVerification(methods[1]), nil, "requestMfa.ok")
  assertEq(recorded[1].url, "https://www.presidentialpcbanking.com/nxg-olb-bff/live/nxg-ui/v1/authentication/mfa", "requestMfa.url")
  assertEq(recorded[1].body, '{"protocol":"TOTP","id":"totp-1"}', "requestMfa.body")
  assertEq(recorded[1].headers["channel"], "web", "requestMfa.channelHeader")

  useRecordingConnection({ "MFA-REQ-BAD" })
  local requestError = requestMfaVerification(methods[1])
  assertEq(
    type(requestError) == "string" and requestError:find("SOMETHING", 1, true) ~= nil,
    true,
    "requestMfa.unexpectedStatus.reported")

  jsonByText["MFA-VERIFY-WRONG"] = { status = "WRONG_CODE" }
  jsonByText["MFA-VERIFY-OK"] = { status = "AUTHENTICATED" }

  useRecordingConnection({ "MFA-GET", "MFA-REQ-OK", "MFA-VERIFY-WRONG", "MFA-VERIFY-OK" })
  mergeSessionCookie("SESSION_TOKEN", "sess-test")
  local challenge = getMfaConfig()
  assertEq(type(challenge) == "table" and challenge.title, "Two-Factor Authentication", "mfaFlow.selectionChallenge")
  assertEq(recorded[1].url, "https://www.presidentialpcbanking.com/nxg-olb-bff/live/nxg-ui/v1/authentication/mfa", "mfaFlow.getUrl")
  assertEq(recorded[1].method, "GET", "mfaFlow.getMethod")

  local selectionResult = handleMethodSelection("1")
  assertEq(type(selectionResult) == "table" and selectionResult.label, "TOTP Code", "mfaFlow.totpCodeChallenge")
  assertEq(recorded[2].body, '{"protocol":"TOTP","id":"totp-1"}', "mfaFlow.requestBody")

  assertEq(
    verifyMfaCode("12a")
      .challenge:find("Invalid code (digits only)", 1, true) ~= nil,
    true,
    "mfaFlow.nonDigitsRetry")
  assertEq(#recorded, 2, "mfaFlow.nonDigitsNoRequest")

  local wrongResult = verifyMfaCode("123456")
  assertEq(
    wrongResult.challenge:find("Status WRONG_CODE", 1, true) ~= nil,
    true,
    "mfaFlow.wrongStatusRetry")
  assertEq(
    recorded[3].body,
    '{"oneTimePasscode":"123456","privateDevice":true,"protocol":"TOTP","id":"totp-1"}',
    "mfaFlow.verifyBody")

  local originalFinalize = finalizeLogin
  local finalizeInput
  finalizeLogin = function(response)
    finalizeInput = response
    return "FINALIZED-MFA"
  end
  assertEq(verifyMfaCode("654321"), "FINALIZED-MFA", "mfaFlow.authenticatedFinalizes")
  assertEq(finalizeInput, "MFA-VERIFY-OK", "mfaFlow.authenticatedFinalizeInput")
  finalizeLogin = originalFinalize

  -- Nicht ganzzahlige Auswahl wird abgelehnt, ohne eine Anfrage zu senden.
  useRecordingConnection({ "MFA-GET" })
  mergeSessionCookie("SESSION_TOKEN", "sess-test")
  getMfaConfig()
  local recordedBeforeFraction = #recorded
  local fractionResult = handleMethodSelection("1.5")
  assertEq(
    type(fractionResult) == "table" and fractionResult.challenge:find("Invalid selection", 1, true) ~= nil,
    true,
    "mfaFlow.fractionalSelection.rejected")
  assertEq(#recorded, recordedBeforeFraction, "mfaFlow.fractionalSelection.noRequest")
  EndSession()
  Connection = originalConnection
  resetStaleSessionForFreshLogin({}, "post-mfa-test")

  -- E-Mail-Abfrage nach MFA: activateOlbSession bricht mit klarer Meldung ab.
  local originalUpdate = performLoginUpdate
  performLoginUpdate = function()
    return '{"targetData":"/app/emailPrompt","targetView":"redirect"}'
  end
  assertEq(activateOlbSession("x", "ref"), EMAIL_PROMPT_MESSAGE, "activateOlbSession.emailPrompt")
  performLoginUpdate = originalUpdate

  JSON = originalJson
  Connection = originalConnection
end

-- extractPostLoginUrl / extractRftokenFromText
do
  function JSON(str)
    if str == "direct" then
      return { dictionary = function() return { resultURL = "/app/postLogin" } end }
    end
    if str == "nested" then
      return { dictionary = function() return { result = "inner" } end }
    end
    if str == "inner" then
      return { dictionary = function() return { success = "success", resultURL = "/app/postLogin" } end }
    end
    if str == "token" then
      return { dictionary = function() return { rftoken = "RF-123" } end }
    end
    if str == "absOk" then
      return { dictionary = function()
        return { resultURL = "https://www.presidentialpcbanking.com/dbank/live/app/postLogin" }
      end }
    end
    if str == "absEvil" then
      return { dictionary = function()
        return { resultURL = "https://evil.example/phish" }
      end }
    end
    if str == "absHttp" then
      return { dictionary = function()
        return { resultURL = "http://www.presidentialpcbanking.com/dbank/live/app/postLogin" }
      end }
    end
    if str == "absBadPath" then
      return { dictionary = function()
        return { resultURL = "https://www.presidentialpcbanking.com/evil" }
      end }
    end
    if str == "unknownRel" then
      return { dictionary = function()
        return { resultURL = "/unknown/path" }
      end }
    end
    return { dictionary = function() return nil end }
  end

  local url = extractPostLoginUrl("direct")
  assertEq(url, "https://www.presidentialpcbanking.com/dbank/live/app/postLogin", "extractPostLoginUrl.direct")

  local url2 = extractPostLoginUrl("nested")
  assertEq(url2, "https://www.presidentialpcbanking.com/dbank/live/app/postLogin", "extractPostLoginUrl.nested")

  local urlAbs = extractPostLoginUrl("absOk")
  assertEq(urlAbs, "https://www.presidentialpcbanking.com/dbank/live/app/postLogin", "extractPostLoginUrl.absOk")

  assertEq(
    assertAllowedPostLoginUrl("https://www.presidentialpcbanking.com/dbank/live/app/postLogin?x=1"),
    "https://www.presidentialpcbanking.com/dbank/live/app/postLogin?x=1",
    "assertAllowedPostLoginUrl.queryOk")

  local okEvil, errEvil = pcall(extractPostLoginUrl, "absEvil")
  assertEq(okEvil, false, "extractPostLoginUrl.absEvil.throws")
  assertEq(
    type(errEvil) == "string" and errEvil:find("nicht erlaubt", 1, true) ~= nil,
    true,
    "extractPostLoginUrl.absEvil.message")

  local okHttp, errHttp = pcall(extractPostLoginUrl, "absHttp")
  assertEq(okHttp, false, "extractPostLoginUrl.absHttp.throws")
  assertEq(
    type(errHttp) == "string" and errHttp:find("https", 1, true) ~= nil,
    true,
    "extractPostLoginUrl.absHttp.message")

  local okPath, errPath = pcall(extractPostLoginUrl, "absBadPath")
  assertEq(okPath, false, "extractPostLoginUrl.absBadPath.throws")
  assertEq(
    type(errPath) == "string" and errPath:find("Pfad", 1, true) ~= nil,
    true,
    "extractPostLoginUrl.absBadPath.message")

  assertEq(extractPostLoginUrl("unknownRel"), nil, "extractPostLoginUrl.unknownRel")

  assertEq(extractRftokenFromText('{"rftoken":"RF-123"}'), "RF-123", "extractRftokenFromText.json")
end

-- persistSessionState / restorePersistedSessionState
do
  mergeSessionCookie("SESSION_TOKEN", "PERSIST-AAA")
  mergeSessionCookie("CSRFToken", "PERSIST-XYZ")
  mergeSessionCookie("rftoken", "RF-PERSIST")

  local storage = {}
  persistSessionState(storage)
  assertEq(type(storage.presidentialSessionCookies), "table", "persistSessionState.sessionCookies")
  assertEq(storage.presidentialSessionCookies.SESSION_TOKEN, "PERSIST-AAA", "persistSessionState.sessionCookies.SESSION_TOKEN")
  assertEq(storage.presidentialRftoken, "RF-PERSIST", "persistSessionState.rftoken")
  assertEq(storage.presidentialCsrfToken, "PERSIST-XYZ", "persistSessionState.csrfToken")
  assertEq(storage.presidentialSession, nil, "persistSessionState.noLegacyNested")
  assertEq(
    type(storage.connectionsByAccount[""].sessionCookies),
    "table",
    "persistSessionState.mapEntry")

  -- Multi-login: two accountKeys keep distinct session cookies in the map
  do
    local storageMulti = { connectionAccountKey = "user-a" }
    mergeSessionCookie("SESSION_TOKEN", "AAA")
    mergeSessionCookie("rftoken", "RF-A")
    mergeSessionCookie("CSRFToken", "CSRF-A")
    persistSessionState(storageMulti)
    storageMulti.connectionAccountKey = "user-b"
    mergeSessionCookie("SESSION_TOKEN", "BBB")
    mergeSessionCookie("rftoken", "RF-B")
    mergeSessionCookie("CSRFToken", "CSRF-B")
    persistSessionState(storageMulti)
    assertEq(
      storageMulti.connectionsByAccount["user-a"].sessionCookies.SESSION_TOKEN,
      "AAA",
      "multiLogin.map.userA")
    assertEq(
      storageMulti.connectionsByAccount["user-b"].sessionCookies.SESSION_TOKEN,
      "BBB",
      "multiLogin.map.userB")
    local snapA = getPersistedSessionSnapshot(storageMulti, "user-a")
    assertEq(snapA.sessionCookies.SESSION_TOKEN, "AAA", "multiLogin.snapshot.userA")
    local snapB = getPersistedSessionSnapshot(storageMulti, "user-b")
    assertEq(snapB.sessionCookies.SESSION_TOKEN, "BBB", "multiLogin.snapshot.userB")

    -- Empty map entry for user-c must not borrow user-b's top-level mirror.
    storageMulti.connectionsByAccount["user-c"] = { connection = {} }
    assertEq(
      getPersistedSessionSnapshot(storageMulti, "user-c"),
      nil,
      "multiLogin.snapshot.emptyEntryNoLegacySteal")

    -- Empty map entry for the same login must still restore via top-level mirror
    -- (MoneyMoney restart often drops Connection while keeping cookie tables).
    storageMulti.connectionsByAccount["user-a"] = { connection = nil }
    storageMulti.presidentialSessionCookies = { SESSION_TOKEN = "AAA-MIRROR" }
    storageMulti.presidentialSessionAccountKey = "user-a"
    storageMulti.presidentialLoginComplete = true
    local snapRestart = getPersistedSessionSnapshot(storageMulti, "user-a")
    assertEq(snapRestart ~= nil, true, "multiLogin.snapshot.emptyEntrySameLoginLegacy")
    assertEq(
      snapRestart.sessionCookies.SESSION_TOKEN,
      "AAA-MIRROR",
      "multiLogin.snapshot.emptyEntrySameLoginLegacy.token")
    assertEq(
      canRestorePersistedSession(storageMulti, "user-a"),
      true,
      "multiLogin.canRestore.emptyEntrySameLoginLegacy")
  end

  assertEq(
    getPersistedSessionSnapshot({
      presidentialSession = {
        sessionCookies = { SESSION_TOKEN = "LEGACY" },
        loginComplete = true,
        accountKey = "user1"
      }
    }),
    nil,
    "getPersistedSessionSnapshot.ignoresNestedLegacy")
  assertEq(
    canRestorePersistedSession({
      presidentialSession = {
        sessionCookies = { SESSION_TOKEN = "LEGACY" },
        loginComplete = true,
        accountKey = "user1"
      }
    }, "user1"),
    false,
    "canRestorePersistedSession.ignoresNestedLegacy")

  local storagePrivate = {
    connectionAccountKey = "user1",
    presidentialSessionCookies = { SESSION_TOKEN = "PRIV-1", MAF_IB_test = "x" },
    presidentialSessionAccountKey = "user1",
    presidentialDevicePrivate = true
  }
  assertEq(canRestorePersistedSession(storagePrivate, "user1"), true, "canRestorePersistedSession.privateDevice")
  assertEq(canRestorePersistedSession(storagePrivate, "user2"), true, "canRestorePersistedSession.privateIgnoresKey")
  assertEq(accountKeysMatch("User1", "user1"), true, "accountKeysMatch.caseInsensitive")

  local storageOther = {
    presidentialSessionCookies = { SESSION_TOKEN = "X" },
    presidentialSessionAccountKey = "user1",
    presidentialLoginComplete = true
  }
  assertEq(canRestorePersistedSession(storageOther, "user2"), false, "canRestorePersistedSession.wrongAccount")

  restorePersistedSessionState({
    presidentialSessionCookies = {
      SESSION_TOKEN = "RESTORED",
      CSRFToken = "REST-CSRF",
      rftoken = "RF-RESTORED"
    },
    presidentialRftoken = "RF-RESTORED",
    presidentialCsrfToken = "REST-CSRF",
    presidentialSessionAccountKey = "user1"
  }, "user1")
  local headers = withCookieHeader({})
  assertEq(extractCsrfTokenFromCookies(headers["Cookie"]), "REST-CSRF", "restorePersistedSessionState.csrfToken")
  assertEq(headers["Cookie"]:match("SESSION_TOKEN=RESTORED") ~= nil, true, "restorePersistedSessionState.cookies")
  assertEq(headers["Cookie"]:match("rftoken=RF%-RESTORED") ~= nil, true, "restorePersistedSessionState.rftoken")
end

-- parseJson with JSON stub
do
  local jsonMap = {
    good = { a = 1 },
  }

  function JSON(str)
    if str == "bad" then error("boom") end
    local v = jsonMap[str]
    return {
      dictionary = function()
        return v
      end
    }
  end

  local pj = parseJson("good")
  assertEq(type(pj), "table", "parseJson.good.type")
  if not pj then
    error("parseJson.good returned nil")
  end
  assertEq(pj.a, 1, "parseJson.good.value")
  assertEq(parseJson(nil), nil, "parseJson.nil")
  assertEq(parseJson("bad"), nil, "parseJson.invalid->nil")

end

-- Technische Loginfehler dürfen gespeicherte Zugangsdaten nicht invalidieren.
do
  local authFailures = {}
  local savedGlobals = {
    JSON = JSON,
    followPostLoginRedirect = followPostLoginRedirect,
    activateOlbSession = activateOlbSession,
    performApiRequest = performApiRequest,
    collectRftokenFromResponses = collectRftokenFromResponses,
    updateDevicePrivateFromAuthtoken = updateDevicePrivateFromAuthtoken,
    verifySessionWithAccounts = verifySessionWithAccounts,
    verifySessionWithHistory = verifySessionWithHistory,
  }
  local function checkTransient(value, label)
    if type(value) == "string" and value ~= "" and value ~= LoginFailed then
      print("OK    " .. label)
    else
      authFailures[#authFailures + 1] = label .. "=" .. tostring(value)
      print("FAIL  " .. label)
    end
  end

  JSON = function(value)
    return {
      dictionary = function()
        if value == "SERVER_ERROR" then
          return {
            targetView = "error",
            errorMessage = "Service temporarily unavailable",
          }
        end
        if value == "BAD_CREDENTIALS" then
          return {
            targetView = "error",
            errorMessage = "Invalid user ID or password",
          }
        end
        if value == "CONSUMER_LOGIN_REJECTED" then
          return {
            targetView = "consumer_login",
            targetData = { initialState = { invalidLogin = true, invalidLoginMessage = "Invalid" } },
          }
        end
        if value == "{}" then
          return {}
        end
        if value == "bad" then
          error("invalid JSON")
        end
        return nil
      end,
    }
  end

  local missingState = InitializeSession2(
    ProtocolWebBanking,
    "Presidential Bank",
    2,
    {"user", "secret"},
    true)
  checkTransient(missingState, "InitializeSession2.missingState.transient")

  presidentialResponses = {}
  local noExternalResponse = handleLoginStep1({"user", "secret"})
  checkTransient(noExternalResponse, "handleLoginStep1.noExternalResponse.transient")

  presidentialResponses = {"SERVER_ERROR"}
  local technicalApiError = handleLoginStep1({"user", "secret"})
  checkTransient(technicalApiError, "handleLoginStep1.technicalApiError.transient")

  presidentialResponses = {"BAD_CREDENTIALS"}
  local rejectedCredentials = handleLoginStep1({"user", "wrong"})
  assertEq(rejectedCredentials, LoginFailed, "handleLoginStep1.rejectedCredentials")

  presidentialResponses = {"CONSUMER_LOGIN_REJECTED"}
  assertEq(handleLoginStep1({"user", "wrong"}), LoginFailed, "handleLoginStep1.consumerLoginRejected")

  presidentialResponses = {"{}"}
  local noRedirectResponse = handleLoginStep1({"user", "secret"})
  checkTransient(noRedirectResponse, "handleLoginStep1.noRedirectResponse.transient")

  presidentialResponses = {}
  local noMfaConfig = getMfaConfig()
  checkTransient(noMfaConfig, "getMfaConfig.noResponse.transient")

  presidentialResponses = {"bad"}
  local invalidMfaConfig = getMfaConfig()
  checkTransient(invalidMfaConfig, "getMfaConfig.invalidResponse.transient")

  presidentialResponses = {"{}"}
  getMfaConfig()
  mergeSessionCookie("SESSION_TOKEN", "ACTIVE")
  presidentialResponses = {"bad"}
  local invalidMfaResponse = verifyMfaCode("123456")
  checkTransient(invalidMfaResponse, "verifyMfaCode.invalidResponse.transient")

  EndSession()
  followPostLoginRedirect = function() end
  activateOlbSession = function() end
  performApiRequest = function() return nil end
  collectRftokenFromResponses = function() end
  updateDevicePrivateFromAuthtoken = function() end
  verifySessionWithAccounts = function() return false end
  verifySessionWithHistory = function() return false end
  local incompleteSession = finalizeLogin("{}")
  checkTransient(incompleteSession, "finalizeLogin.incompleteSession.transient")

  for name, original in pairs(savedGlobals) do
    _G[name] = original
  end

  if #authFailures > 0 then
    error("Auth error classification failed: " .. table.concat(authFailures, ", "))
  end
end

local invalidRefreshOk, invalidRefreshError = pcall(RefreshAccount, nil, nil)
assertEq(invalidRefreshOk, false, "RefreshAccount.propagatesInvalidAccount")
assertEq(
  type(invalidRefreshError) == "string"
    and invalidRefreshError:find("Kontoabruf", 1, true) ~= nil,
  true,
  "RefreshAccount.invalidAccountMessage")

local missingBalanceOk, missingBalanceError = pcall(parseTransactions, {}, nil)
assertEq(missingBalanceOk, false, "parseTransactions.requiresBalance")
assertEq(
  type(missingBalanceError) == "string"
    and missingBalanceError:find("Kontostand", 1, true) ~= nil,
  true,
  "parseTransactions.missingBalanceMessage")
local emptyTransactions = parseTransactions({}, 12.34)
assertEq(emptyTransactions.balance, 12.34, "parseTransactions.accountBalance")
local retainedAccountBalance = parseTransactions(
  {
    {
      amount = "1.00",
      creditTransaction = false,
      transactionDate = "2026-08-31",
      ledgerBalance = "9.99",
      generatedDescription = "Debit",
    },
  },
  12.34)
assertEq(retainedAccountBalance.balance, 12.34,
  "parseTransactions.prefersProvidedAccountBalance")
local invalidAmountOk, invalidAmountError = pcall(
  parseTransactions,
  {
    {
      amount = "invalid",
      transactionDate = "2026-08-31",
      generatedDescription = "Invalid amount",
    }
  },
  12.34)
assertEq(invalidAmountOk, false, "parseTransactions.rejectsInvalidAmount")
assertEq(
  type(invalidAmountError) == "string"
    and invalidAmountError:find("Umsatzbetrag", 1, true) ~= nil,
  true,
  "parseTransactions.invalidAmountMessage")
local invalidDateOk, invalidDateError = pcall(
  parseTransactions,
  {
    {
      amount = "12.34",
      creditTransaction = false,
      transactionDate = "invalid",
      generatedDescription = "Invalid date",
    }
  },
  12.34)
assertEq(invalidDateOk, false, "parseTransactions.rejectsInvalidDate")
assertEq(
  type(invalidDateError) == "string"
    and invalidDateError:find("Umsatzdatum", 1, true) ~= nil,
  true,
  "parseTransactions.invalidDateMessage")

local originalListAccounts = ListAccounts
ListAccounts = function()
  return {
    {
      accountNumber = "Checking *9999",
      name = "Different account",
      _internalId = "OTHER-ID",
    },
  }
end
assertEq(
  resolveAccountId({ accountNumber = "Checking *1234", name = "Expected account" }),
  nil,
  "resolveAccountId.rejectsUnmatchedSingleAccount")
ListAccounts = function()
  return {
    { accountNumber = "Checking *1111", name = "Shared", _internalId = "ID-1" },
    { accountNumber = "Checking *2222", name = "Shared", _internalId = "ID-2" },
  }
end
assertEq(
  resolveAccountId({ accountNumber = "Checking *9999", name = "Shared" }),
  nil,
  "resolveAccountId.rejectsAmbiguousName")
assertEq(
  resolveAccountId({ accountNumber = "", name = "Shared" }),
  nil,
  "resolveAccountId.rejectsNameOnly")
assertEq(
  resolveAccountId({ name = "Shared" }),
  nil,
  "resolveAccountId.rejectsMissingAccountNumber")
assertEq(
  resolveAccountId({_internalId = "0", accountNumber = "Checking *9999"}),
  nil,
  "resolveAccountId.rejectsInvalidStoredId")
ListAccounts = function()
  return {
    {
      accountNumber = "Checking *1234",
      name = "Expected account",
      _internalId = "MATCH-ID",
      _balance = 98.76,
    },
  }
end
local resolvedAccountId, resolvedBalance = resolveAccountId({
  accountNumber = "Checking *1234",
  name = "Expected account",
})
assertEq(resolvedAccountId, "MATCH-ID", "resolveAccountId.exactNumber")
assertEq(resolvedBalance, 98.76, "resolveAccountId.propagatesDiscoveredBalance")
ListAccounts = originalListAccounts

local missingDirectionOk, missingDirectionError = pcall(
  parseTransactions,
  {
    {
      amount = "12.34",
      transactionDate = "2026-08-31",
      generatedDescription = "Unknown direction",
    },
  },
  12.34)
assertEq(missingDirectionOk, false, "parseTransactions.requiresDirection")
assertEq(
  type(missingDirectionError) == "string"
    and missingDirectionError:find("Umsatzrichtung", 1, true) ~= nil,
  true,
  "parseTransactions.missingDirectionMessage")

-- Verzweigung nach external-login (Browser-Ablauf aus den HAR-Dateien).
do
  resetStaleSessionForFreshLogin({}, "branch-test")
  local branchJsonValues = {
    EXT_REDIRECT = { targetView = "redirect", targetData = "/app/postLogin" },
    EXT_RESTORE = { targetView = "restore_mfa_redirect" },
    EXT_MFA = { targetView = "redirect_service", targetData = "/nxg-olb/live/mfa" },
    REDIR_MFA = { targetView = "redirect_service", targetData = "/nxg-olb/live/mfa" },
  }
  local originalJson = JSON
  JSON = function(value)
    if branchJsonValues[value] then
      return { dictionary = function() return branchJsonValues[value] end }
    end
    return originalJson(value)
  end

  local originalFinalize = finalizeLogin
  local originalRedirect = postLoginRedirect
  local originalMfaConfig = getMfaConfig
  local finalizeInput
  local redirectInput = "unset"

  -- Fall 1: "redirect" -> direkt finalisieren, kein login/redirect.
  finalizeLogin = function(response)
    finalizeInput = response
    return "FINALIZED"
  end
  postLoginRedirect = function()
    error("login/redirect darf bei targetView=redirect nicht aufgerufen werden")
  end
  presidentialResponses = {"EXT_REDIRECT"}
  assertEq(handleLoginStep1({"user", "secret"}), "FINALIZED", "branch.redirect.finalizes")
  assertEq(finalizeInput, "EXT_REDIRECT", "branch.redirect.finalizeInput")

  -- Fall 2: "restore_mfa_redirect" -> login/redirect mit leerem mfaLSO, dann MFA.
  postLoginRedirect = function(mfaLso)
    redirectInput = mfaLso
    return "REDIR_MFA"
  end
  getMfaConfig = function()
    return "MFA_CHALLENGE"
  end
  presidentialResponses = {"EXT_RESTORE"}
  assertEq(handleLoginStep1({"user", "secret"}), "MFA_CHALLENGE", "branch.restore.mfa")
  assertEq(redirectInput, "", "branch.restore.emptyMfaLso")

  -- Fall 3: "redirect_service" direkt nach external-login -> MFA-Seite.
  getMfaConfig = function()
    return "MFA_DIRECT"
  end
  presidentialResponses = {"EXT_MFA"}
  assertEq(handleLoginStep1({"user", "secret"}), "MFA_DIRECT", "branch.redirectService.mfa")

  -- Passwort-Änderung wird erkannt und gemeldet.
  assertEq(isPasswordResetRequired('{"targetData":"/app/authUpdate/resetPassword","targetView":"redirect"}'), true, "passwordReset.detected")
  assertEq(isPasswordResetRequired('{"targetData":"/app/home","targetView":"redirect"}'), false, "passwordReset.notDetected")

  local originalActivate = activateOlbSession
  activateOlbSession = function()
    return PASSWORD_RESET_MESSAGE
  end
  finalizeLogin = originalFinalize
  assertEq(finalizeLogin("{}"), PASSWORD_RESET_MESSAGE, "finalizeLogin.passwordReset.propagates")
  activateOlbSession = originalActivate

  -- E-Mail-Abfrage nach MFA (/app/emailPrompt): Login wird mit klarer Meldung beendet.
  assertEq(isEmailPromptRequired('{"targetData":"/app/emailPrompt","targetView":"redirect"}'), true, "emailPrompt.detected")
  assertEq(isEmailPromptRequired('{"targetData":"/app/home","targetView":"redirect"}'), false, "emailPrompt.notDetected")

  JSON = originalJson
  finalizeLogin = originalFinalize
  postLoginRedirect = originalRedirect
  getMfaConfig = originalMfaConfig
end

-- SCDI HTTP workflow
do
  local recorded = {}
  local queue = {}
  local statementForm = [[
    <html><form action="/scdi/Statement/statement" method="post">
      <input name="AccountNumber" value="55008429">
      <input name="__RequestVerificationToken" value="token-1">
    </form></html>
  ]]
  local statementResult = [[
    <a href="/scdi/Statement/download?id=abc">August 2026 Statement</a>
  ]]
  local ssoStartForm = [[
    <html><form action="https://www.presidentialpcbanking.com/fmis/live/sso/tpv/samltpv.action?previousflow=usp">
      <input name="opentoken" value="open-token">
    </form></html>
  ]]
  local ssoIdpForm = [[
    <html><form NAME="tpvform" METHOD="POST"
      ACTION="https://fmi-pfd-1.prd.ext.dracobank.com/idp/startSSO.ping">
      <input TYPE="hidden" NAME="opentoken" VALUE="idp-token">
    </form></html>
  ]]
  local ssoAssertionForm = [[
    <html><form method="post"
      action="https://secure2.presidential.com/scdi/SAML/AssertionConsumerService">
      <input type="hidden" name="SAMLResponse" value="saml-response">
    </form></html>
  ]]
  Connection = function()
    return {
      request = function(_, method, url, body, contentType, headers)
        table.insert(recorded, {
          method = method,
          url = url,
          body = body,
          contentType = contentType,
          headers = headers
        })
        return table.remove(queue, 1)
      end,
      getCookies = function()
        return ""
      end
    }
  end

  resetStaleSessionForFreshLogin({}, "statement-test")
  mergeSessionCookie("SESSION_TOKEN", "statement-session")
  queue = {
    ssoStartForm, ssoIdpForm, ssoAssertionForm,
    "<html>SCDI session established</html>", statementForm
  }
  for _ = 1, 12 do
    table.insert(queue, statementResult)
  end

  local available = GetAvailableStatements(nil, os.time({
    year = 2026,
    month = 8,
    day = 1
  }))
  assertEq(#available, 1, "scdiWorkflow.available.count")
  assertEq(recorded[5].method, "GET", "scdiWorkflow.form.method")
  assertEq(recorded[5].url, "https://secure2.presidential.com/scdi/Statement/",
    "scdiWorkflow.form.url")
  assertEq(recorded[6].method, "POST", "scdiWorkflow.statement.method")
  assertEq(recorded[6].contentType, "application/x-www-form-urlencoded",
    "scdiWorkflow.statement.contentType")
  assertEq(
    recorded[6].body,
    "AccountNumber=55008429&drMonth=8&drYear=2026&__RequestVerificationToken=token-1",
    "scdiWorkflow.statement.body")

  queue = {"%PDF-1.7 statement"}
  assertEq(
    GetStatement(nil, available[1].id),
    "%PDF-1.7 statement",
    "scdiWorkflow.download.pdf")

  queue = {"<html>login</html>"}
  local htmlResult = GetStatement(nil, available[1].id)
  assertTrue(
    type(htmlResult) == "string"
      and htmlResult:find("kein PDF", 1, true) ~= nil,
    "scdiWorkflow.download.rejectsHtml")

  assertTrue(hasValidSession() and true, "scdiWorkflow.session.beforeEndSession")
  EndSession()
  assertTrue(hasValidSession() and true, "scdiWorkflow.session.afterEndSession")

  resetStaleSessionForFreshLogin({}, "statement-pdf-test")
  mergeSessionCookie("SESSION_TOKEN", "statement-session-pdf")
  queue = {
    ssoStartForm, ssoIdpForm, ssoAssertionForm,
    "<html>SCDI session established</html>", statementForm, "%PDF-direct"
  }
  local pdfAvailable = GetAvailableStatements(nil, os.time({
    year = 2026,
    month = 11,
    day = 1
  }))
  assertEq(#pdfAvailable, 1, "scdiWorkflow.pdfResponse.count")
  assertEq(pdfAvailable[1].id, "scdi:2026-11", "scdiWorkflow.pdfResponse.identifier")
  assertEq(
    GetStatement(nil, pdfAvailable[1].id),
    "%PDF-direct",
    "scdiWorkflow.pdfResponse.cached")

  resetStaleSessionForFreshLogin({}, "statement-fetch-test")
  mergeSessionCookie("SESSION_TOKEN", "statement-session-fetch")
  local knownForFetch = {}
  for year = 2008, 2026 do
    for month = 1, 12 do
      if not (year == 2026 and month == 8) then
        table.insert(knownForFetch, string.format("scdi:%04d-%02d", year, month))
      end
    end
  end
  queue = {
    ssoStartForm, ssoIdpForm, ssoAssertionForm,
    "<html>SCDI session established</html>", statementForm, statementResult,
    "%PDF-1.7 fetched"
  }
  local fetched = FetchStatements({{accountNumber = "55008429"}}, knownForFetch)
  assertEq(#fetched.statements, 1, "scdiWorkflow.fetchStatements.count")
  assertEq(fetched.statements[1].pdf, "%PDF-1.7 fetched",
    "scdiWorkflow.fetchStatements.pdf")
  assertEq(fetched.statements[1].identifier, available[1].id,
    "scdiWorkflow.fetchStatements.identifier")
end

print("ALL PRESIDENTIAL BANK UNIT TESTS PASSED")
