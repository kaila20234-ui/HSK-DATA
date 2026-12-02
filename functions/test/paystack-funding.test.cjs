const assert = require("node:assert/strict");
const { createHmac, randomUUID } = require("node:crypto");
const { test } = require("node:test");
const {
  createPaystackFundingService,
  HttpPaystackClient,
  verifyPaystackWebhookSignature,
} = require("../lib/paystack-funding.js");

const signingSecret = "test-webhook-signing-secret";
const secretKey = "test-paystack-secret-key";
const projectId = "demo-hsk-data";
const authHost = process.env.FIREBASE_AUTH_EMULATOR_HOST || "127.0.0.1:9099";
const firestoreHost = process.env.FIRESTORE_EMULATOR_HOST || "127.0.0.1:8080";
const functionsHost = process.env.FUNCTIONS_EMULATOR_HOST || "127.0.0.1:5001";

function timestampedSignature(rawBody, timestamp, secret = signingSecret) {
  const signature = createHmac("sha512", secret)
    .update(`${timestamp}.`)
    .update(rawBody)
    .digest("hex");
  return `t=${timestamp},v1=whk_testkey:${signature}`;
}

function legacySignature(rawBody, secret = secretKey) {
  return createHmac("sha512", secret).update(rawBody).digest("hex");
}

test("Paystack timestamped signatures are verified and expire outside tolerance", () => {
  const now = 1_800_000_000_000;
  const rawBody = Buffer.from('{"event":"charge.success"}');
  const timestamp = Math.floor(now / 1000);
  const signature = timestampedSignature(rawBody, timestamp);

  assert.equal(
    verifyPaystackWebhookSignature(
      rawBody,
      signature,
      undefined,
      signingSecret,
      secretKey,
      now,
    ),
    true,
  );
  assert.equal(
    verifyPaystackWebhookSignature(
      rawBody,
      signature.replace("whk_testkey:", "whk_testkey:00"),
      undefined,
      signingSecret,
      secretKey,
      now,
    ),
    false,
  );
  assert.equal(
    verifyPaystackWebhookSignature(
      rawBody,
      timestampedSignature(rawBody, timestamp - 301),
      undefined,
      signingSecret,
      secretKey,
      now,
    ),
    false,
  );
  const rotatedSignature = timestampedSignature(rawBody, timestamp);
  const rotatedDigest = createHmac("sha512", "old-signing-secret")
    .update(`${timestamp}.`)
    .update(rawBody)
    .digest("hex");
  assert.equal(
    verifyPaystackWebhookSignature(
      rawBody,
      `t=${timestamp},v1=whk_oldkey:${rotatedDigest},${rotatedSignature.slice(
        rotatedSignature.indexOf(",") + 1,
      )}`,
      undefined,
      signingSecret,
      secretKey,
      now,
    ),
    true,
  );
  assert.equal(
    verifyPaystackWebhookSignature(
      rawBody,
      timestampedSignature(rawBody, timestamp + 301),
      undefined,
      signingSecret,
      secretKey,
      now,
    ),
    false,
  );
});

test("legacy Paystack signatures are accepted only when the timestamped header is absent", () => {
  const rawBody = Buffer.from('{"event":"charge.success"}');
  const signature = legacySignature(rawBody);

  assert.equal(
    verifyPaystackWebhookSignature(
      rawBody,
      undefined,
      signature,
      signingSecret,
      secretKey,
    ),
    true,
  );
  assert.equal(
    verifyPaystackWebhookSignature(
      rawBody,
      undefined,
      `${signature}x`,
      signingSecret,
      secretKey,
    ),
    false,
  );
  assert.equal(
    verifyPaystackWebhookSignature(
      rawBody,
      "invalid",
      signature,
      signingSecret,
      secretKey,
    ),
    false,
  );
  const timestamp = Math.floor(Date.now() / 1000);
  assert.equal(
    verifyPaystackWebhookSignature(
      rawBody,
      timestampedSignature(rawBody, timestamp, "different-signing-secret"),
      undefined,
      signingSecret,
      secretKey,
    ),
    false,
  );
});

test("Paystack webhook returns 401 for invalid signatures without legacy fallback", async () => {
  const { client } = createFakeClient();
  const service = createPaystackFundingService({
    db: {},
    client,
    getSecretKey: () => secretKey,
    getSigningSecret: () => signingSecret,
    minAmountKobo: 10_000,
    maxAmountKobo: 10_000_000,
  });
  const rawBody = Buffer.from('{"event":"charge.success","data":{"reference":"ref-1"}}');

  assert.equal(
    await service.handleWebhook(rawBody, "invalid-current-signature", undefined),
    401,
  );
  assert.equal(
    await service.handleWebhook(rawBody, undefined, "invalid-legacy-signature"),
    401,
  );
  assert.equal(
    await service.handleWebhook(
      rawBody,
      "invalid-current-signature",
      legacySignature(rawBody),
    ),
    401,
  );
});

test("wallet funding rejects amounts outside its safe integer bounds", async () => {
  const { client } = createFakeClient();
  const service = createPaystackFundingService({
    db: {},
    client,
    getSecretKey: () => secretKey,
    getSigningSecret: () => signingSecret,
    minAmountKobo: 10_000,
    maxAmountKobo: 10_000_000,
  });
  for (const amountKobo of [9_999, 10_000_001, 10_000.5, Number.MAX_SAFE_INTEGER + 1]) {
    await assert.rejects(
      service.initialize("user-test", {
        amountKobo,
        idempotencyKey: "funding-key-test",
      }),
      (error) => error.code === "invalid-argument",
    );
  }
});

test("Paystack verification retries twice with a 20-second request timeout", async () => {
  const originalFetch = global.fetch;
  let calls = 0;
  global.fetch = async (_url, options) => {
    calls += 1;
    assert.ok(options.signal instanceof AbortSignal);
    if (calls < 3) throw new Error("temporary network failure");
    return new Response(JSON.stringify({
      status: true,
      data: { status: "success", amount: 25_000, currency: "NGN" },
    }), { status: 200 });
  };
  try {
    const verification = await new HttpPaystackClient().verifyTransaction(
      secretKey,
      "reference-test",
    );
    assert.equal(verification.status, "success");
    assert.equal(calls, 3);
  } finally {
    global.fetch = originalFetch;
  }
});

test("Paystack initialization uses an explicit timeout without retrying", async () => {
  const originalFetch = global.fetch;
  let calls = 0;
  global.fetch = async (_url, options) => {
    calls += 1;
    assert.ok(options.signal instanceof AbortSignal);
    throw new Error("temporary network failure");
  };
  try {
    await assert.rejects(
      new HttpPaystackClient().initializeTransaction(secretKey, {
        amount: 25_000,
        currency: "NGN",
        reference: "reference-test",
        email: "test@example.com",
      }),
      /temporary network failure/,
    );
    assert.equal(calls, 1);
  } finally {
    global.fetch = originalFetch;
  }
});

function createFakeClient(verification = {
  status: "success",
  amount: 25_000,
  currency: "NGN",
}) {
  const calls = { initialize: [], verify: [] };
  return {
    calls,
    client: {
      async initializeTransaction(key, request) {
        calls.initialize.push({ key, request });
        return {
          authorizationUrl: `https://checkout.paystack.test/${request.reference}`,
          accessCode: `access-${request.reference}`,
        };
      },
      async verifyTransaction(key, reference) {
        calls.verify.push({ key, reference });
        return typeof verification === "function"
          ? verification(reference)
          : verification;
      },
    },
  };
}

async function emulatorContext() {
  if (!/^(127\.0\.0\.1|localhost):\d+$/.test(firestoreHost) ||
      !/^(127\.0\.0\.1|localhost):\d+$/.test(authHost) ||
      !/^(127\.0\.0\.1|localhost):\d+$/.test(functionsHost)) {
    throw new Error("Paystack tests require loopback Firebase emulator hosts.");
  }
  process.env.FIRESTORE_EMULATOR_HOST = firestoreHost;
  process.env.FIREBASE_AUTH_EMULATOR_HOST = authHost;
  process.env.GCLOUD_PROJECT = projectId;
  const { getApps, initializeApp } = require("firebase-admin/app");
  const { getFirestore } = require("firebase-admin/firestore");
  const app = getApps().find((candidate) => candidate.name === "paystack-tests") ??
    initializeApp({ projectId }, "paystack-tests");
  return getFirestore(app);
}

function makeService(db, verification) {
  const fake = createFakeClient(verification);
  const service = createPaystackFundingService({
    db,
    client: fake.client,
    getSecretKey: () => secretKey,
    getSigningSecret: () => signingSecret,
    minAmountKobo: 10_000,
    maxAmountKobo: 10_000_000,
  });
  return { service, calls: fake.calls };
}

async function createIntent(service, uid = `user-${randomUUID()}`) {
  const result = await service.initialize(uid, {
    amountKobo: 25_000,
    idempotencyKey: `funding-${randomUUID()}`,
  });
  return { ...result, uid };
}

function signedEvent(reference, event = "charge.success") {
  const rawBody = Buffer.from(JSON.stringify({
    event,
    data: { reference },
  }));
  const timestamp = Math.floor(Date.now() / 1000);
  return {
    rawBody,
    signature: timestampedSignature(rawBody, timestamp),
  };
}

test("Paystack funding duplicate webhooks credit a wallet once", {
  skip: process.env.RUN_WALLET_EMULATOR_TESTS !== "true",
}, async () => {
  const db = await emulatorContext();
  const { service, calls } = makeService(db);
  const intent = await createIntent(service);
  const event = signedEvent(intent.reference);

  const results = await Promise.all([
    service.handleWebhook(event.rawBody, event.signature, undefined),
    service.handleWebhook(event.rawBody, event.signature, undefined),
  ]);
  assert.deepEqual(results, [200, 200]);
  assert.equal(calls.verify.length, 2);
  assert.equal(
    (await db.collection("wallets").doc(intent.uid).get()).get("balanceKobo"),
    25_000,
  );
  const wallet = await db.collection("wallets").doc(intent.uid).get();
  assert.equal(wallet.get("totalInKobo"), 25_000);
  assert.equal(wallet.get("totalOutKobo"), 0);
  assert.equal(
    (await db.collection("transactions")
      .where("providerReference", "==", intent.reference)
      .get()).size,
    1,
  );
  assert.equal(
    (await db.collection("auditEvents")
      .where("providerReference", "==", intent.reference)
      .get()).size,
    1,
  );
});

test("concurrent Paystack webhook and owner verification credit once", {
  skip: process.env.RUN_WALLET_EMULATOR_TESTS !== "true",
}, async () => {
  const db = await emulatorContext();
  const { service } = makeService(db);
  const intent = await createIntent(service);
  const event = signedEvent(intent.reference);

  const results = await Promise.all([
    service.handleWebhook(event.rawBody, event.signature, undefined),
    service.verify(intent.uid, intent.reference),
  ]);
  assert.equal(results[0], 200);
  assert.equal(typeof results[1], "boolean");
  assert.equal(
    (await db.collection("wallets").doc(intent.uid).get()).get("balanceKobo"),
    25_000,
  );
  const wallet = await db.collection("wallets").doc(intent.uid).get();
  assert.equal(wallet.get("totalInKobo"), 25_000);
  assert.equal(wallet.get("totalOutKobo"), 0);
  assert.equal(
    (await db.collection("ledgerEntries").where("uid", "==", intent.uid).get())
      .docs.filter((document) => document.get("reason") === "paystack_funding")
      .length,
    1,
  );
});

test("Paystack amount mismatch moves intent to review without crediting", {
  skip: process.env.RUN_WALLET_EMULATOR_TESTS !== "true",
}, async () => {
  const db = await emulatorContext();
  const { service } = makeService(db, {
    status: "success",
    amount: 25_001,
    currency: "NGN",
  });
  const intent = await createIntent(service);
  assert.equal(await service.creditFundingIntent(intent.reference), false);
  assert.equal(
    (await db.collection("fundingIntents").doc(intent.reference).get())
      .get("status"),
    "needs_review",
  );
  assert.equal(
    (await db.collection("wallets").doc(intent.uid).get()).exists,
    false,
  );
  assert.equal(
    (await db.collection("adminAlerts").doc(`funding-${intent.reference}`).get())
      .exists,
    true,
  );
  assert.equal(
    (await db.collection("auditEvents")
      .where("fundingReference", "==", intent.reference)
      .get()).size,
    1,
  );
});

test("Paystack currency mismatch moves intent to review without crediting", {
  skip: process.env.RUN_WALLET_EMULATOR_TESTS !== "true",
}, async () => {
  const db = await emulatorContext();
  const { service } = makeService(db, {
    status: "success",
    amount: 25_000,
    currency: "USD",
  });
  const intent = await createIntent(service);
  assert.equal(await service.creditFundingIntent(intent.reference), false);
  assert.equal(
    (await db.collection("fundingIntents").doc(intent.reference).get())
      .get("status"),
    "needs_review",
  );
  assert.equal(
    (await db.collection("wallets").doc(intent.uid).get()).exists,
    false,
  );
});

test("Paystack webhook acknowledges unknown references", {
  skip: process.env.RUN_WALLET_EMULATOR_TESTS !== "true",
}, async () => {
  const db = await emulatorContext();
  const { service, calls } = makeService(db);
  const event = signedEvent(`unknown-${randomUUID()}`);
  assert.equal(
    await service.handleWebhook(event.rawBody, event.signature, undefined),
    200,
  );
  const ignoredEvent = signedEvent(`unused-${randomUUID()}`, "charge.failed");
  assert.equal(
    await service.handleWebhook(
      ignoredEvent.rawBody,
      ignoredEvent.signature,
      undefined,
    ),
    200,
  );
  assert.equal(calls.verify.length, 0);
});

test("funding reconciliation credits when Paystack webhook was missed", {
  skip: process.env.RUN_WALLET_EMULATOR_TESTS !== "true",
}, async () => {
  const db = await emulatorContext();
  const { service } = makeService(db);
  const intent = await createIntent(service);
  await db.collection("fundingIntents").doc(intent.reference).update({
    createdAt: require("firebase-admin/firestore")
      .Timestamp.fromMillis(Date.now() - 6 * 60 * 1000),
  });

  await service.reconcile();

  assert.equal(
    (await db.collection("wallets").doc(intent.uid).get()).get("balanceKobo"),
    25_000,
  );
  assert.equal(
    (await db.collection("fundingIntents").doc(intent.reference).get())
      .get("status"),
    "credited",
  );
});

test("a customer cannot verify another user's funding reference", {
  skip: process.env.RUN_WALLET_EMULATOR_TESTS !== "true",
}, async () => {
  const db = await emulatorContext();
  const { service, calls } = makeService(db);
  const intent = await createIntent(service);

  await assert.rejects(
    service.verify(`other-${randomUUID()}`, intent.reference),
    (error) => error.code === "permission-denied",
  );
  assert.equal(calls.verify.length, 0);
});

test("initializing funding is idempotent and rejects a different amount for the same key", {
  skip: process.env.RUN_WALLET_EMULATOR_TESTS !== "true",
}, async () => {
  const db = await emulatorContext();
  const { service, calls } = makeService(db);
  const uid = `user-${randomUUID()}`;
  const idempotencyKey = `funding-${randomUUID()}`;
  const first = await service.initialize(uid, {
    amountKobo: 25_000,
    idempotencyKey,
  });
  const retry = await service.initialize(uid, {
    amountKobo: 25_000,
    idempotencyKey,
  });

  assert.equal(retry.reference, first.reference);
  assert.equal(calls.initialize.length, 1);
  await assert.rejects(
    service.initialize(uid, { amountKobo: 25_001, idempotencyKey }),
    (error) =>
      error.code === "already-exists" &&
      error.message ===
        "This transaction key was already used for a different request.",
  );
  assert.equal(calls.initialize[0].request.amount, 25_000);
  assert.equal(calls.initialize[0].request.currency, "NGN");
  assert.equal(calls.initialize[0].request.reference, first.reference);
  assert.match(calls.initialize[0].request.email, /^[a-f0-9]{64}@example\.com$/);
  assert.equal("metadata" in calls.initialize[0].request, false);
});

test("funding reconciliation expires pending intents after 24 hours", {
  skip: process.env.RUN_WALLET_EMULATOR_TESTS !== "true",
}, async () => {
  const db = await emulatorContext();
  const { service, calls } = makeService(db, {
    status: "pending",
    amount: 25_000,
    currency: "NGN",
  });
  const intent = await createIntent(service);
  await db.collection("fundingIntents").doc(intent.reference).update({
    createdAt: require("firebase-admin/firestore")
      .Timestamp.fromMillis(Date.now() - 25 * 60 * 60 * 1000),
  });

  await service.reconcile();

  assert.equal(calls.verify.length, 1);
  assert.equal(
    (await db.collection("fundingIntents").doc(intent.reference).get())
      .get("status"),
    "expired",
  );
  assert.equal(
    (await db.collection("wallets").doc(intent.uid).get()).exists,
    false,
  );
});
