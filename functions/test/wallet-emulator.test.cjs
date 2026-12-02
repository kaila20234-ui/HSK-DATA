const assert = require("node:assert/strict");
const { createHash, randomUUID } = require("node:crypto");
const { test } = require("node:test");

const projectId = "demo-hsk-data";
const functionsRegion = process.env.FUNCTIONS_REGION || "us-central1";
const authHost = process.env.FIREBASE_AUTH_EMULATOR_HOST || "127.0.0.1:9099";
const firestoreHost = process.env.FIRESTORE_EMULATOR_HOST || "127.0.0.1:8080";
const functionsHost = process.env.FUNCTIONS_EMULATOR_HOST || "127.0.0.1:5001";
const emulatorAppCheckToken = [
  Buffer.from(JSON.stringify({ alg: "none", typ: "JWT" })).toString("base64url"),
  Buffer.from(JSON.stringify({ sub: "emulator-test-app" })).toString("base64url"),
  "emulator-only",
].join(".");

for (const host of [authHost, firestoreHost, functionsHost]) {
  if (!/^(127\.0\.0\.1|localhost):\d+$/.test(host)) {
    throw new Error(`Refusing emulator test against non-local host "${host}".`);
  }
}

process.env.FIREBASE_AUTH_EMULATOR_HOST = authHost;
process.env.FIRESTORE_EMULATOR_HOST = firestoreHost;
process.env.GCLOUD_PROJECT = projectId;

const { initializeApp } = require("firebase-admin/app");
const { getAuth } = require("firebase-admin/auth");
const { FieldValue, getFirestore } = require("firebase-admin/firestore");
const { makeCustomerPasswordRecord } = require("../lib/customer-password.js");
const { idempotencyDocumentId } = require("../lib/transaction-idempotency.js");
initializeApp({ projectId });
const db = getFirestore();

async function callable(name, token, data = {}, ipAddress = "127.0.0.1") {
  const response = await fetch(
    `http://${functionsHost}/${projectId}/${functionsRegion}/${name}`,
    {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        "X-Forwarded-For": ipAddress,
        "X-Firebase-AppCheck": emulatorAppCheckToken,
        Authorization: `Bearer ${token}`,
      },
      body: JSON.stringify({ data }),
    },
  );
  const body = await response.json();
  if (body.error) {
    const error = new Error(body.error.message || body.error.status);
    error.code = body.error.status;
    throw error;
  }
  return body.result ?? body.data;
}

async function publicCallable(name, data = {}) {
  const response = await fetch(
    `http://${functionsHost}/${projectId}/${functionsRegion}/${name}`,
    {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        "X-Firebase-AppCheck": emulatorAppCheckToken,
      },
      body: JSON.stringify({ data }),
    },
  );
  const body = await response.json();
  if (body.error) {
    const error = new Error(body.error.message || body.error.status);
    error.code = body.error.status;
    throw error;
  }
  return body.result ?? body.data;
}

async function waitForDocumentValue(ref, field, expected, timeoutMs = 10_000) {
  const deadline = Date.now() + timeoutMs;
  while (Date.now() < deadline) {
    const snapshot = await ref.get();
    if (snapshot.get(field) === expected) return snapshot;
    await new Promise((resolve) => setTimeout(resolve, 100));
  }
  assert.fail(`Timed out waiting for ${field}=${expected}.`);
}

async function createUser() {
  const email = `wallet-test-${randomUUID()}@hsk-data.local`;
  const response = await fetch(
    `http://${authHost}/identitytoolkit.googleapis.com/v1/accounts:signUp?key=emulator-api-key`,
    {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({
        email,
        password: "emulator-only-password",
        returnSecureToken: true,
      }),
    },
  );
  const account = await response.json();
  assert.equal(response.ok, true, JSON.stringify(account));
  const token = account.idToken;
  await callable("ensureAccountProfile", token);
  await callable("storeTransactionPin", token, { pin: "2468" });
  return {
    uid: account.localId,
    token,
    email,
    password: "emulator-only-password",
  };
}

async function signIn(email, password) {
  const response = await fetch(
    `http://${authHost}/identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=emulator-api-key`,
    {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ email, password, returnSecureToken: true }),
    },
  );
  const account = await response.json();
  assert.equal(response.ok, true, JSON.stringify(account));
  return account.idToken;
}

async function signInWithCustomToken(token) {
  const response = await fetch(
    `http://${authHost}/identitytoolkit.googleapis.com/v1/accounts:signInWithCustomToken?key=emulator-api-key`,
    {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ token, returnSecureToken: true }),
    },
  );
  const account = await response.json();
  assert.equal(response.ok, true, JSON.stringify(account));
  return account.idToken;
}

async function createPhoneUser(phoneNumber) {
  const sendCode = await fetch(
    `http://${authHost}/identitytoolkit.googleapis.com/v1/accounts:sendVerificationCode?key=emulator-api-key`,
    {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ phoneNumber, recaptchaToken: "emulator-test" }),
    },
  );
  const challenge = await sendCode.json();
  assert.equal(sendCode.ok, true, JSON.stringify(challenge));

  const codeResponse = await fetch(
    `http://${authHost}/emulator/v1/projects/${projectId}/verificationCodes`,
  );
  const codes = await codeResponse.json();
  const verificationCode = codes.verificationCodes?.find(
    (entry) => entry.phoneNumber === phoneNumber,
  )?.code;
  assert.equal(typeof verificationCode, "string", JSON.stringify(codes));

  const signInResponse = await fetch(
    `http://${authHost}/identitytoolkit.googleapis.com/v1/accounts:signInWithPhoneNumber?key=emulator-api-key`,
    {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({
        sessionInfo: challenge.sessionInfo,
        code: verificationCode,
      }),
    },
  );
  const account = await signInResponse.json();
  assert.equal(signInResponse.ok, true, JSON.stringify(account));
  return account;
}

async function seedCatalog() {
  const items = [
    ["airtime-mtn-100", "airtime", "mtn", "100", "MTN ₦100 airtime", 10000],
    ["airtime-mtn-1000", "airtime", "mtn", "1000", "MTN ₦1,000 airtime", 100000],
  ];
  const batch = db.batch();
  for (const [id, service, network, planCode, name, priceKobo] of items) {
    batch.set(db.collection("catalog").doc(id), {
      service,
      network,
      planCode,
      name,
      validity: "Instant",
      priceKobo,
      active: true,
      createdAt: FieldValue.serverTimestamp(),
      updatedAt: FieldValue.serverTimestamp(),
    });
  }
  batch.set(db.collection("catalogMeta").doc("airtimeNetworks"), {
    activeNetworks: ["mtn"],
    updatedAt: FieldValue.serverTimestamp(),
  });
  await batch.commit();
}

test("wallet summary lazily backfills missing ledger totals", {
  skip: process.env.RUN_WALLET_EMULATOR_TESTS !== "true",
}, async () => {
  const user = await createUser();
  const walletRef = db.collection("wallets").doc(user.uid);
  await walletRef.set({ balanceKobo: 5_000, currency: "NGN" });
  await db.collection("ledgerEntries").doc(randomUUID()).set({
    uid: user.uid,
    type: "credit",
    amountKobo: 10_000,
  });
  await db.collection("ledgerEntries").doc(randomUUID()).set({
    uid: user.uid,
    type: "debit",
    amountKobo: 5_000,
  });

  assert.deepEqual(
    await callable("getWalletSummary", user.token),
    { balanceKobo: 5_000, totalInKobo: 10_000, totalOutKobo: 5_000 },
  );
  await walletRef.update({
    totalInKobo: FieldValue.delete(),
    totalOutKobo: FieldValue.delete(),
  });
  await callable("devCreditWallet", user.token, { amountKobo: 100_000 });
  const wallet = await walletRef.get();
  assert.equal(wallet.get("totalInKobo"), 110_000);
  assert.equal(wallet.get("totalOutKobo"), 5_000);
});

test("emulator purchases are authoritative, idempotent, refundable, and transfers are atomic", {
  skip: process.env.RUN_WALLET_EMULATOR_TESTS !== "true",
}, async () => {
  await seedCatalog();
  const sender = await createUser();
  const receiver = await createUser();
  const fcmToken = `emulator-test-token-${randomUUID()}`;
  await callable("registerFcmToken", sender.token, {
    token: fcmToken,
    platform: "android",
    uid: "attacker-controlled-uid",
  });
  const tokenId = createHash("sha256").update(fcmToken).digest("hex");
  assert.equal(
    (await db.collection("fcmTokens").doc(tokenId).get()).get("uid"),
    sender.uid,
  );
  await callable("updateNotificationPreferences", sender.token, {
    preferences: { transactions: false },
  });
  assert.equal(
    (await db.collection("users").doc(sender.uid).get())
      .get("notificationPreferences.transactions"),
    false,
  );
  await callable("unregisterFcmToken", sender.token, { token: fcmToken });
  assert.equal((await db.collection("fcmTokens").doc(tokenId).get()).exists, false);
  await callable("devCreditWallet", sender.token, { amountKobo: 100000 });
  const fundedSenderWallet = await db.collection("wallets").doc(sender.uid).get();
  assert.equal(fundedSenderWallet.get("totalInKobo"), 100000);
  assert.equal(fundedSenderWallet.get("totalOutKobo"), 0);
  await assert.rejects(
    callable("devCreditWallet", sender.token, { amountKobo: 1 }),
    (error) => error.code === "INVALID_ARGUMENT",
  );
  const catalog = await callable("getCatalog", sender.token);
  assert.equal(
    catalog.some((item) => item.id === "airtime-mtn-100" && item.active),
    true,
  );
  await assert.rejects(
    callable("deleteAccount", sender.token),
    (error) => error.code === "FAILED_PRECONDITION",
  );

  const purchaseDetails = {
    network: "mtn",
    phone: "08012345678",
    planCode: "100",
    catalogItemId: "airtime-mtn-100",
  };
  const successKey = `purchase-${randomUUID()}`;
  const success = await callable("createPurchase", sender.token, {
    service: "airtime",
    details: purchaseDetails,
    idempotencyKey: successKey,
    pin: "2468",
    amountKobo: 1,
    priceKobo: 1,
  });
  assert.equal(success.status, "success");
  assert.equal(success.amountKobo, 10000);
  const purchaseIdempotencyRef = db
    .collection("idempotencyKeys")
    .doc(idempotencyDocumentId(sender.uid, successKey));
  const purchaseIdempotency = await purchaseIdempotencyRef.get();
  assert.match(purchaseIdempotency.get("requestHash"), /^[a-f0-9]{64}$/);

  const duplicate = await callable("createPurchase", sender.token, {
    service: "airtime",
    details: {
      ...purchaseDetails,
      phone: "+2348012345678",
    },
    idempotencyKey: successKey,
    pin: "2468",
  });
  assert.equal(duplicate.transactionId, success.transactionId);
  await assert.rejects(
    callable("createPurchase", sender.token, {
      service: "airtime",
      details: { ...purchaseDetails, phone: "08012341111" },
      idempotencyKey: successKey,
      pin: "2468",
    }),
    (error) =>
      error.code === "ALREADY_EXISTS" &&
      error.message ===
        "This transaction key was already used for a different request.",
  );
  await purchaseIdempotencyRef.update({
    requestHash: FieldValue.delete(),
  });
  const legacyDuplicate = await callable("createPurchase", sender.token, {
    service: "airtime",
    details: { ...purchaseDetails, phone: "08012341111" },
    idempotencyKey: successKey,
    pin: "2468",
  });
  assert.equal(legacyDuplicate.transactionId, success.transactionId);
  assert.equal(
    (await callable("getWalletSummary", sender.token)).balanceKobo,
    90000,
  );
  const afterPurchase = await db.collection("wallets").doc(sender.uid).get();
  assert.equal(afterPurchase.get("totalInKobo"), 100000);
  assert.equal(afterPurchase.get("totalOutKobo"), 10000);
  const firstPage = await callable("listTransactions", sender.token, {
    limit: 1,
  });
  assert.equal(firstPage.transactions.length, 1);
  assert.equal(typeof firstPage.nextCursor, "string");
  const nextPage = await callable("listTransactions", sender.token, {
    limit: 1,
    cursor: firstPage.nextCursor,
  });
  assert.equal(nextPage.transactions.length, 1);
  const successfulTransactions = await callable(
    "listTransactions",
    sender.token,
    { status: "success", limit: 10 },
  );
  assert.ok(successfulTransactions.transactions.length > 0);
  assert.ok(
    successfulTransactions.transactions.every(
      (transaction) => transaction.status === "success",
    ),
  );

  const failure = await callable("createPurchase", sender.token, {
    service: "airtime",
    details: { ...purchaseDetails, phone: "08012340000" },
    idempotencyKey: `failure-${randomUUID()}`,
    pin: "2468",
  });
  assert.equal(failure.status, "failed");
  assert.equal(failure.failureReason, "The mock provider declined this test destination.");
  assert.equal(
    (await callable("getWalletSummary", sender.token)).balanceKobo,
    90000,
  );
  const afterRefund = await db.collection("wallets").doc(sender.uid).get();
  assert.equal(afterRefund.get("totalInKobo"), 110000);
  assert.equal(afterRefund.get("totalOutKobo"), 20000);

  const pending = await callable("createPurchase", sender.token, {
    service: "airtime",
    details: { ...purchaseDetails, phone: "08012349999" },
    idempotencyKey: `pending-${randomUUID()}`,
    pin: "2468",
  });
  assert.equal(pending.status, "processing");
  const reconciliationCandidates = await db
    .collection("transactions")
    .where("status", "==", "processing")
    .where("updatedAt", "<=", new Date(Date.now() + 1000))
    .orderBy("updatedAt", "asc")
    .limit(100)
    .get();
  assert.ok(
    reconciliationCandidates.docs.some(
      (transaction) => transaction.id === pending.transactionId,
    ),
  );
  assert.equal(
    (await callable("getWalletSummary", sender.token)).balanceKobo,
    80000,
  );

  const receiverProfile = await callable("getProfile", receiver.token);
  const lookup = await callable("lookupRecipient", sender.token, {
    accountNumber: receiverProfile.accountNumber,
  });
  assert.equal(lookup.maskedName, "HSK-DATA user");
  const transferKey = `transfer-${randomUUID()}`;
  const transferData = {
    recipientAccountNumber: receiverProfile.accountNumber,
    amountKobo: 20000,
    idempotencyKey: transferKey,
    pin: "2468",
    note: "test transfer",
  };
  const transfer = await callable("createTransfer", sender.token, transferData);
  assert.equal(transfer.status, "success");
  assert.equal(transfer.amountKobo, 20000);
  const repeatedTransfer = await callable(
    "createTransfer",
    sender.token,
    { ...transferData, note: ` ${transferData.note} ` },
  );
  assert.equal(repeatedTransfer.transactionId, transfer.transactionId);
  await assert.rejects(
    callable("createTransfer", sender.token, {
      ...transferData,
      amountKobo: transferData.amountKobo + 1,
    }),
    (error) =>
      error.code === "ALREADY_EXISTS" &&
      error.message ===
        "This transaction key was already used for a different request.",
  );
  assert.equal(
    (await callable("getWalletSummary", sender.token)).balanceKobo,
    60000,
  );
  assert.equal(
    (await callable("getWalletSummary", receiver.token)).balanceKobo,
    20000,
  );
  const senderTotals = await db.collection("wallets").doc(sender.uid).get();
  const receiverTotals = await db.collection("wallets").doc(receiver.uid).get();
  assert.equal(senderTotals.get("totalOutKobo"), 50000);
  assert.equal(receiverTotals.get("totalInKobo"), 20000);

  await assert.rejects(
    callable("createTransfer", sender.token, {
      ...transferData,
      recipientAccountNumber: (await callable("getProfile", sender.token))
        .accountNumber,
      idempotencyKey: `self-${randomUUID()}`,
    }),
    (error) => error.code === "FAILED_PRECONDITION",
  );

  const pendingUser = await createUser();
  await callable("devCreditWallet", pendingUser.token, { amountKobo: 100000 });
  const unresolved = await callable("createPurchase", pendingUser.token, {
    service: "airtime",
    details: {
      network: "mtn",
      phone: "08012349999",
      planCode: "1000",
      catalogItemId: "airtime-mtn-1000",
    },
    idempotencyKey: `pending-delete-${randomUUID()}`,
    pin: "2468",
  });
  assert.equal(unresolved.status, "processing");
  assert.equal(
    (await callable("getWalletSummary", pendingUser.token)).balanceKobo,
    0,
  );
  await assert.rejects(
    callable("deleteAccount", pendingUser.token),
    (error) => error.code === "FAILED_PRECONDITION",
  );

  const customAirtimeUser = await createUser();
  await callable("devCreditWallet", customAirtimeUser.token, {
    amountKobo: 100000,
  });
  const customAirtimeDetails = {
    network: "mtn",
    phone: "08012345678",
  };
  await assert.rejects(
    callable("createPurchase", customAirtimeUser.token, {
      service: "airtime",
      details: customAirtimeDetails,
      amountKobo: 9999,
      idempotencyKey: `airtime-under-minimum-${randomUUID()}`,
      pin: "2468",
    }),
    (error) => error.code === "INVALID_ARGUMENT",
  );
  await assert.rejects(
    callable("createPurchase", customAirtimeUser.token, {
      service: "airtime",
      details: { ...customAirtimeDetails, network: "unknown" },
      amountKobo: 10000,
      idempotencyKey: `airtime-invalid-network-${randomUUID()}`,
      pin: "2468",
    }),
    (error) => error.code === "FAILED_PRECONDITION",
  );
  assert.equal(
    (await callable("getWalletSummary", customAirtimeUser.token)).balanceKobo,
    100000,
  );
  const minimumAirtimePurchase = await callable(
    "createPurchase",
    customAirtimeUser.token,
    {
      service: "airtime",
      details: customAirtimeDetails,
      amountKobo: 10000,
      idempotencyKey: `airtime-minimum-${randomUUID()}`,
      pin: "2468",
    },
  );
  assert.equal(minimumAirtimePurchase.status, "success");
  assert.equal(minimumAirtimePurchase.amountKobo, 10000);

  const customAmountRequest = {
    service: "airtime",
    details: customAirtimeDetails,
    amountKobo: 12550,
    idempotencyKey: `airtime-custom-${randomUUID()}`,
    pin: "2468",
  };
  const customAmountPurchase = await callable(
    "createPurchase",
    customAirtimeUser.token,
    customAmountRequest,
  );
  assert.equal(customAmountPurchase.status, "success");
  assert.equal(customAmountPurchase.amountKobo, 12550);
  const repeatedCustomPurchase = await callable(
    "createPurchase",
    customAirtimeUser.token,
    customAmountRequest,
  );
  assert.equal(
    repeatedCustomPurchase.transactionId,
    customAmountPurchase.transactionId,
  );
  await assert.rejects(
    callable("createPurchase", customAirtimeUser.token, {
      ...customAmountRequest,
      amountKobo: customAmountRequest.amountKobo + 1,
    }),
    (error) =>
      error.code === "ALREADY_EXISTS" &&
      error.message ===
        "This transaction key was already used for a different request.",
  );
  const customAmountTransaction = await db
    .collection("transactions")
    .doc(customAmountPurchase.transactionId)
    .get();
  assert.equal(customAmountTransaction.get("catalogItem.id"), "custom-airtime");
  assert.equal(customAmountTransaction.get("catalogItem.priceKobo"), 12550);
  assert.equal(
    (await callable("getWalletSummary", customAirtimeUser.token)).balanceKobo,
    77450,
  );
  const customWallet = await db.collection("wallets")
    .doc(customAirtimeUser.uid)
    .get();
  assert.equal(customWallet.get("totalInKobo"), 100000);
  assert.equal(customWallet.get("totalOutKobo"), 22550);
});

test("Firestore emulator rules deny client document reads and writes", {
  skip: process.env.RUN_WALLET_EMULATOR_TESTS !== "true",
}, async () => {
  const probeUrl =
    `http://${firestoreHost}/v1/projects/${projectId}/databases/` +
    `(default)/documents/clientRuleProbe/${randomUUID()}`;
  const read = await fetch(probeUrl);
  assert.equal(read.status, 403);

  const write = await fetch(probeUrl, {
    method: "PATCH",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({
      fields: { probe: { stringValue: "client-write-must-be-denied" } },
    }),
  });
  assert.equal(write.status, 403);
});

test("support reports are authenticated, stored, and rate limited", {
  skip: process.env.RUN_WALLET_EMULATOR_TESTS !== "true",
}, async () => {
  const reporter = await createUser();
  const reportData = {
    category: "Service issue",
    description: "The data plan screen did not load correctly.",
    appVersion: "1.0.0+1",
    uid: "attacker-controlled-uid",
  };
  const reportIds = [];
  for (let index = 0; index < 3; index += 1) {
    const result = await callable("submitSupportReport", reporter.token, reportData);
    assert.equal(result.submitted, true);
    reportIds.push(result.reportId);
  }

  const reports = await Promise.all(
    reportIds.map((id) => db.collection("supportRequests").doc(id).get()),
  );
  for (const report of reports) {
    assert.equal(report.get("uid"), reporter.uid);
    assert.equal(report.get("category"), reportData.category);
    assert.equal(report.get("description"), reportData.description);
    assert.equal(report.get("status"), "open");
  }
  await assert.rejects(
    callable("submitSupportReport", reporter.token, reportData),
    (error) =>
      error.code === "RESOURCE_EXHAUSTED" &&
      error.message.includes("limit reached"),
  );
  await assert.rejects(
    callable("submitSupportReport", reporter.token, {
      ...reportData,
      description: "short",
    }),
    (error) => error.code === "INVALID_ARGUMENT",
  );
});

test("security audit events cover PIN, profile, lockout, and account deletion without personal data", {
  skip: process.env.RUN_WALLET_EMULATOR_TESTS !== "true",
}, async () => {
  const before = await db.collection("auditEvents").get();
  const existingIds = new Set(before.docs.map((document) => document.id));
  const user = await createUser();
  const credentialsRef = db.collection("customerCredentials").doc(user.uid);
  await credentialsRef.set(
    makeCustomerPasswordRecord("account-delete-password"),
  );

  await callable("changeTransactionPin", user.token, {
    currentPin: "2468",
    newPin: "1357",
  });
  await callable("updateProfile", user.token, {
    fullName: "Audit Test User",
    email: "audit-test@hsk-data.local",
    dateOfBirth: "1990-01-01",
    gender: "prefer_not_to_say",
    address: "Test address",
  });
  for (let attempt = 0; attempt < 5; attempt += 1) {
    await assert.rejects(
      callable("changeTransactionPin", user.token, {
        currentPin: "0000",
        newPin: "9753",
      }),
    );
  }
  await callable("deleteAccount", user.token);
  assert.equal((await credentialsRef.get()).exists, false);

  const after = await db.collection("auditEvents").get();
  const addedEvents = after.docs
    .filter((document) => !existingIds.has(document.id))
    .map((document) => document.data());
  const events = addedEvents.map((record) => record.event);
  assert.ok(events.includes("pin_changed"));
  assert.ok(events.includes("pin_lockout"));
  assert.ok(events.includes("profile_changed"));
  assert.ok(events.includes("account_deleted"));
  for (const record of addedEvents) {
    assert.deepEqual(Object.keys(record).sort(), [
      "event",
      "result",
      "timestamp",
    ]);
    assert.equal(typeof record.result, "string");
    assert.ok(record.timestamp);
  }
});

test("emulator purchase requests cannot overdraw under concurrent requests", {
  skip: process.env.RUN_WALLET_EMULATOR_TESTS !== "true",
}, async () => {
  await seedCatalog();
  const user = await createUser();
  await callable("devCreditWallet", user.token, { amountKobo: 100000 });
  const attempts = Array.from({ length: 10 }, () =>
    callable("createPurchase", user.token, {
      service: "airtime",
      details: {
        network: "mtn",
        phone: "08012345678",
        planCode: "100",
        catalogItemId: "airtime-mtn-100",
      },
      idempotencyKey: `parallel-${randomUUID()}`,
      pin: "2468",
    }),
  );
  const results = await Promise.allSettled(attempts);
  const failed = results.filter((result) => result.status === "rejected");
  assert.equal(
    results.filter((result) => result.status === "fulfilled").length,
    10,
    failed.map((result) => result.reason.message).join("; "),
  );
  const summary = await callable("getWalletSummary", user.token);
  assert.equal(summary.balanceKobo, 0);
});

test("admin data pricing and special status control displayed and charged prices", {
  skip: process.env.RUN_WALLET_EMULATOR_TESTS !== "true",
}, async () => {
  const planId = `data-admin-${randomUUID()}`;
  await db.collection("catalog").doc(planId).set({
    service: "data",
    network: "mtn",
    planCode: "1gb",
    name: "MTN 1 GB",
    validity: "30 days",
    priceKobo: 10000,
    active: true,
    createdAt: FieldValue.serverTimestamp(),
    updatedAt: FieldValue.serverTimestamp(),
  });

  const regularUser = await createUser();
  const specialUser = await createUser();
  const adminUser = await createUser();
  await getAuth().setCustomUserClaims(adminUser.uid, { admin: true });
  const adminToken = await signIn(adminUser.email, adminUser.password);

  await assert.rejects(
    callable("getAdminDataPlans", regularUser.token),
    (error) => error.code === "PERMISSION_DENIED",
  );
  await assert.rejects(
    callable("listAdminUsers", regularUser.token),
    (error) => error.code === "PERMISSION_DENIED",
  );
  await assert.rejects(
    callable("searchAdminUsers", regularUser.token, {
      query: regularUser.uid,
    }),
    (error) => error.code === "PERMISSION_DENIED",
  );
  const firstUserPage = await callable("listAdminUsers", adminToken, {
    limit: 10,
  });
  assert.ok(firstUserPage.users.length > 0);
  assert.equal(typeof firstUserPage.users[0].uid, "string");
  const foundUser = await callable("searchAdminUsers", adminToken, {
    query: specialUser.uid,
  });
  assert.equal(foundUser[0].uid, specialUser.uid);

  await callable("updateDataPlanPricing", adminToken, {
    catalogItemId: planId,
    regularPriceKobo: 10000,
    specialPriceKobo: 8000,
  });
  const airtimeMeta = await db.collection("catalogMeta")
    .doc("airtimeNetworks")
    .get();
  assert.deepEqual(airtimeMeta.get("activeNetworks"), ["mtn"]);
  await callable("setSpecialAccountStatus", adminToken, {
    uid: specialUser.uid,
    isSpecialAccount: true,
  });

  const regularCatalog = await callable("getCatalog", regularUser.token);
  const specialCatalog = await callable("getCatalog", specialUser.token);
  const regularPlan = regularCatalog.find((item) => item.id === planId);
  const specialPlan = specialCatalog.find((item) => item.id === planId);
  assert.equal(regularPlan.priceKobo, 10000);
  assert.equal(regularPlan.specialPriceApplied, false);
  assert.equal("specialPriceKobo" in regularPlan, false);
  assert.equal(specialPlan.priceKobo, 8000);
  assert.equal(specialPlan.specialPriceApplied, true);

  for (const user of [regularUser, specialUser]) {
    await callable("devCreditWallet", user.token, { amountKobo: 100000 });
    const purchase = await callable("createPurchase", user.token, {
      service: "data",
      details: {
        network: "mtn",
        phone: "08012345678",
        planCode: "1gb",
        catalogItemId: planId,
      },
      idempotencyKey: `admin-price-${randomUUID()}`,
      pin: "2468",
    });
    const transaction = await db.collection("transactions")
      .doc(purchase.transactionId)
      .get();
    assert.equal(
      transaction.get("amountKobo"),
      user.uid === specialUser.uid ? 8000 : 10000,
    );
  }

  const auditEvents = await db.collection("auditEvents")
    .where("actorUid", "==", adminUser.uid)
    .get();
  assert.equal(
    auditEvents.docs.some(
      (event) => event.get("event") === "data_plan_pricing_changed",
    ),
    true,
  );
  assert.equal(
    auditEvents.docs.some(
      (event) => event.get("event") === "special_account_status_changed",
    ),
    true,
  );
});

test("admin email OTP verifies an eligible email and issues a single-use token", {
  skip: process.env.RUN_WALLET_EMULATOR_TESTS !== "true",
}, async () => {
  const regularUser = await createUser();
  const ineligibleRequest = await publicCallable("requestAdminEmailOtp", {
    email: regularUser.email,
  });
  assert.equal(ineligibleRequest.accepted, true);
  assert.equal("debugCode" in ineligibleRequest, false);

  const adminUser = await createUser();
  await getAuth().updateUser(adminUser.uid, { emailVerified: true });
  await getAuth().setCustomUserClaims(adminUser.uid, { admin: true });

  const request = await publicCallable("requestAdminEmailOtp", {
    email: adminUser.email.toUpperCase(),
  });
  assert.equal(request.accepted, true);
  assert.match(request.debugCode, /^\d{6}$/);

  const verified = await publicCallable("verifyAdminEmailOtp", {
    email: adminUser.email,
    code: request.debugCode,
  });
  const idToken = await signInWithCustomToken(verified.customToken);
  const adminPage = await callable("listAdminUsers", idToken, { limit: 1 });
  assert.equal(Array.isArray(adminPage.users), true);

  for (let attempt = 0; attempt < 5; attempt += 1) {
    await assert.rejects(
      publicCallable("verifyAdminEmailOtp", {
        email: adminUser.email,
        code: request.debugCode === "000000" ? "000001" : "000000",
      }),
      (error) => error.code === "UNAUTHENTICATED",
    );
  }
  await assert.rejects(
    publicCallable("verifyAdminEmailOtp", {
      email: adminUser.email,
      code: request.debugCode,
    }),
    (error) => error.code === "UNAUTHENTICATED",
  );
});

test("phone and password sign-in returns a customer Firebase session", {
  skip: process.env.RUN_WALLET_EMULATOR_TESTS !== "true",
}, async () => {
  const user = await createUser();
  const phoneNumber = `+23480${String(Date.now()).slice(-8)}`;
  await db.collection("users").doc(user.uid).update({ phoneNumber });
  await db.collection("customerCredentials").doc(user.uid).set(
    makeCustomerPasswordRecord("correct horse 8"),
  );

  await assert.rejects(
    callable("setCustomerPassword", user.token, {
      password: "correct horse 8",
    }),
    (error) => error.code === "UNAUTHENTICATED",
  );
  await assert.rejects(
    callable("signInWithCustomerPassword", null, {
      phoneNumber,
      password: "incorrect password 1",
    }),
    (error) => error.code === "UNAUTHENTICATED",
  );

  const signIn = await callable("signInWithCustomerPassword", null, {
    phoneNumber,
    password: "correct horse 8",
  });

  const idToken = await signInWithCustomToken(signIn.customToken);
  const status = await callable("customerPasswordStatus", idToken);
  assert.equal(status.hasPassword, true);

  for (let attempt = 0; attempt < 4; attempt += 1) {
    await assert.rejects(
      callable("signInWithCustomerPassword", null, {
        phoneNumber,
        password: "incorrect password 1",
      }, `127.0.0.${attempt + 2}`),
      (error) => error.code === "UNAUTHENTICATED",
    );
  }
  await assert.rejects(
    callable("signInWithCustomerPassword", null, {
      phoneNumber,
      password: "incorrect password 1",
    }, "127.0.0.6"),
    (error) => error.code === "UNAUTHENTICATED",
  );
  await assert.rejects(
    callable("signInWithCustomerPassword", null, {
      phoneNumber,
      password: "correct horse 8",
    }, "127.0.0.7"),
    (error) => error.code === "UNAUTHENTICATED",
  );
});

test("verified phone session can set a six-digit PIN and continue without SMS", {
  skip: process.env.RUN_WALLET_EMULATOR_TESTS !== "true",
}, async () => {
  const phoneNumber = `+23480${String(Date.now()).slice(-8)}`;
  const phoneUser = await createPhoneUser(phoneNumber);
  const profile = await callable("ensureAccountProfile", phoneUser.idToken);
  assert.equal(profile.phoneNumber, phoneNumber);

  const savedPin = await callable(
    "setCustomerPassword",
    phoneUser.idToken,
    { pin: "012345" },
  );
  assert.equal(typeof savedPin.customToken, "string");

  const pinSessionToken = await signInWithCustomToken(
    savedPin.customToken,
  );
  assert.equal(
    (await callable("customerPasswordStatus", pinSessionToken))
      .hasPassword,
    true,
  );
  const subsequentSignIn = await callable(
    "signInWithCustomerPassword",
    null,
    { phoneNumber, pin: "012345" },
  );
  assert.equal(typeof subsequentSignIn.customToken, "string");
});

test("recipient lookups are limited to 20 per user each hour", {
  skip: process.env.RUN_WALLET_EMULATOR_TESTS !== "true",
}, async () => {
  const requester = await createUser();
  const recipient = await createUser();
  const profile = await callable("getProfile", recipient.token);

  for (let lookup = 0; lookup < 20; lookup += 1) {
    await callable("lookupRecipient", requester.token, {
      accountNumber: profile.accountNumber,
    });
  }
  await assert.rejects(
    callable("lookupRecipient", requester.token, {
      accountNumber: profile.accountNumber,
    }),
    (error) =>
      error.code === "RESOURCE_EXHAUSTED" &&
      error.message === "Recipient lookup limit reached. Try again later.",
  );
});

test("biller verification is authenticated, masks names, and rate limits per user", {
  skip: process.env.RUN_WALLET_EMULATOR_TESTS !== "true",
}, async () => {
  await assert.rejects(
    publicCallable("verifyMeter", {
      provider: "ikeja",
      meterNumber: "1111111111111",
      meterType: "Prepaid",
    }),
    (error) => error.code === "UNAUTHENTICATED",
  );

  const user = await createUser();
  const meter = await callable("verifyMeter", user.token, {
    provider: "ikeja",
    meterNumber: "1111111111111",
    meterType: "Prepaid",
  });

  assert.deepEqual(Object.keys(meter), ["maskedName"]);
  assert.equal(meter.maskedName, "E**** M**** C****");

  const smartcard = await callable("verifySmartcard", user.token, {
    provider: "gotv",
    smartcardNumber: "1212121212",
  });
  assert.deepEqual(Object.keys(smartcard), ["maskedName"]);
  assert.equal(smartcard.maskedName, "E**** T**** C****");

  for (let lookup = 2; lookup < 20; lookup += 1) {
    await callable("verifyMeter", user.token, {
      provider: "ikeja",
      meterNumber: "1111111111111",
      meterType: "Prepaid",
    });
  }
  await assert.rejects(
    callable("verifySmartcard", user.token, {
      provider: "gotv",
      smartcardNumber: "1212121212",
    }),
    (error) =>
      error.code === "RESOURCE_EXHAUSTED" &&
      error.message === "Too many biller checks. Try again later.",
  );
});

test("open purchase circuit refuses before wallet debit", {
  skip: process.env.RUN_WALLET_EMULATOR_TESTS !== "true",
}, async () => {
  const user = await createUser();
  await callable("devCreditWallet", user.token, { amountKobo: 100_000 });
  const statusRef = db.collection("systemStatus").doc("providers");
  await statusRef.set({ purchasesEnabled: false }, { merge: true });
  const walletRef = db.collection("wallets").doc(user.uid);
  const balanceBefore = (await walletRef.get()).get("balanceKobo");

  await assert.rejects(
    callable("createPurchase", user.token, {
      service: "airtime",
      details: {
        network: "mtn",
        phone: "08012345678",
        catalogItemId: "airtime-mtn-100",
      },
      idempotencyKey: `circuit-${randomUUID()}`,
      pin: "2468",
    }),
    (error) =>
      error.code === "FAILED_PRECONDITION" &&
      error.message === "Service temporarily unavailable.",
  );
  assert.equal((await walletRef.get()).get("balanceKobo"), balanceBefore);
  await statusRef.delete();
});

test("transaction status notification trigger claims an idempotency marker once", {
  skip: process.env.RUN_WALLET_EMULATOR_TESTS !== "true",
}, async () => {
  const transactionRef = db.collection("transactions").doc(randomUUID());
  const markerRef = db.collection("transactionNotifications")
    .doc(transactionRef.id);
  await transactionRef.set({
    uid: "notification-test-user",
    amountKobo: 10_000,
    status: "processing",
  });
  await transactionRef.update({ status: "success" });
  const sentMarker = await waitForDocumentValue(markerRef, "status", "sent");
  const firstStartedAt = sentMarker.get("startedAt").toMillis();

  await transactionRef.update({ status: "failed" });
  await new Promise((resolve) => setTimeout(resolve, 300));
  const markerAfterDuplicate = await markerRef.get();
  assert.equal(markerAfterDuplicate.get("status"), "sent");
  assert.equal(markerAfterDuplicate.get("startedAt").toMillis(), firstStartedAt);
});
