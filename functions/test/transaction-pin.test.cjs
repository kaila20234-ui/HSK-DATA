const assert = require("node:assert/strict");
const { test } = require("node:test");
const {
  changeTransactionPinData,
  makeTransactionPinRecord,
  storeTransactionPinData,
  verifyTransactionPinData,
} = require("../lib/transaction-pin.js");

class MemoryPinStore {
  constructor(user) {
    this.user = structuredClone(user);
    this.pending = Promise.resolve();
    this.auditEvents = [];
  }

  async runTransaction(action) {
    let release;
    const previous = this.pending;
    this.pending = new Promise((resolve) => {
      release = resolve;
    });
    await previous;
    try {
      const working = structuredClone(this.user);
      const changes = {};
      const auditEvents = [];
      const result = await action({
        async get() {
          return working;
        },
        merge(_uid, values) {
          Object.assign(changes, values);
        },
        audit(event, result) {
          auditEvents.push({ event, result });
        },
      });
      this.user = { ...working, ...changes };
      this.auditEvents.push(...auditEvents);
      return result;
    } finally {
      release();
    }
  }
}

function isPinLockError(error) {
  return (
    error.code === "resource-exhausted" &&
    /PIN locked\. Try again in 15 minutes and 0 seconds\./.test(error.message)
  );
}

test("five wrong attempts lock verification for 15 minutes", async () => {
  const store = new MemoryPinStore({
    transactionPin: makeTransactionPinRecord("2468"),
  });
  let now = 1_800_000_000_000;

  for (let attempt = 1; attempt < 5; attempt += 1) {
    assert.deepEqual(
      await verifyTransactionPinData(store, "uid", "0000", () => now),
      { valid: false },
    );
  }
  await assert.rejects(
    verifyTransactionPinData(store, "uid", "0000", () => now),
    isPinLockError,
  );
  assert.equal(store.user.transactionPinFailedAttempts, 5);
  assert.equal(store.user.transactionPinLockedUntil, now + 15 * 60 * 1000);
  assert.deepEqual(store.auditEvents, [
    { event: "pin_lockout", result: "verification" },
  ]);
});

test("lock expires and permits another verification attempt", async () => {
  let now = 1_800_000_000_000;
  const store = new MemoryPinStore({
    transactionPin: makeTransactionPinRecord("2468"),
  });
  for (let attempt = 0; attempt < 5; attempt += 1) {
    try {
      await verifyTransactionPinData(store, "uid", "0000", () => now);
    } catch (error) {
      assert.equal(error.code, "resource-exhausted");
    }
  }

  now += 15 * 60 * 1000 + 1;
  assert.deepEqual(
    await verifyTransactionPinData(store, "uid", "0000", () => now),
    { valid: false },
  );
  assert.equal(store.user.transactionPinFailedAttempts, 1);
  assert.equal(store.user.transactionPinLockedUntil, null);
});

test("successful verification resets failed attempts and the lock state", async () => {
  const store = new MemoryPinStore({
    transactionPin: makeTransactionPinRecord("2468"),
    transactionPinFailedAttempts: 3,
    transactionPinLockedUntil: null,
  });

  assert.deepEqual(
    await verifyTransactionPinData(store, "uid", "2468"),
    { valid: true },
  );
  assert.equal(store.user.transactionPinFailedAttempts, 0);
  assert.equal(store.user.transactionPinLockedUntil, null);
});

test("concurrent wrong attempts are counted atomically", async () => {
  const store = new MemoryPinStore({
    transactionPin: makeTransactionPinRecord("2468"),
  });

  const results = await Promise.all(
    Array.from({ length: 8 }, () =>
      verifyTransactionPinData(store, "uid", "0000").then(
        () => "invalid",
        (error) => error.code,
      ),
    ),
  );

  assert.equal(store.user.transactionPinFailedAttempts, 5);
  assert.equal(
    results.filter((result) => result === "resource-exhausted").length,
    4,
  );
});

test("successful legacy SHA-256 verification upgrades to scrypt", async () => {
  const { createHash } = require("node:crypto");
  const salt = "legacy-salt";
  const hash = createHash("sha256").update(`${salt}:2468`).digest("hex");
  const store = new MemoryPinStore({
    transactionPin: { version: "v1", salt, hash },
  });

  assert.deepEqual(
    await verifyTransactionPinData(store, "uid", "2468"),
    { valid: true },
  );
  assert.equal(store.user.transactionPin.version, "scrypt-v1");
  assert.deepEqual(store.auditEvents, [
    { event: "pin_changed", result: "legacy_hash_upgraded" },
  ]);
  assert.notEqual(store.user.transactionPin.hash, hash);
});

test("setting a PIN succeeds only when none exists", async () => {
  const store = new MemoryPinStore({});
  await storeTransactionPinData(store, "uid", "2468");

  assert.equal(store.user.transactionPin.version, "scrypt-v1");
  assert.deepEqual(store.auditEvents, [
    { event: "pin_changed", result: "created" },
  ]);
  assert.deepEqual(
    await verifyTransactionPinData(store, "uid", "2468"),
    { valid: true },
  );
});

test("setting a PIN is refused when one already exists", async () => {
  const store = new MemoryPinStore({
    transactionPin: makeTransactionPinRecord("2468"),
  });

  await assert.rejects(
    storeTransactionPinData(store, "uid", "1357"),
    (error) => error.code === "failed-precondition",
  );
  assert.deepEqual(
    await verifyTransactionPinData(store, "uid", "2468"),
    { valid: true },
  );
});

test("wrong current PIN during change increments lockout attempts", async () => {
  const store = new MemoryPinStore({
    transactionPin: makeTransactionPinRecord("2468"),
  });
  let now = 1_800_000_000_000;

  for (let attempt = 0; attempt < 4; attempt += 1) {
    assert.deepEqual(
      await changeTransactionPinData(
        store,
        "uid",
        "0000",
        "1357",
        () => now,
      ),
      { valid: false },
    );
  }
  await assert.rejects(
    changeTransactionPinData(store, "uid", "0000", "1357", () => now),
    isPinLockError,
  );
  assert.equal(store.user.transactionPinFailedAttempts, 5);
  assert.deepEqual(store.auditEvents, [
    { event: "pin_lockout", result: "change_verification" },
  ]);
});

test("changing with the current PIN stores the new PIN", async () => {
  const store = new MemoryPinStore({
    transactionPin: makeTransactionPinRecord("2468"),
  });

  assert.deepEqual(
    await changeTransactionPinData(store, "uid", "2468", "1357"),
    { valid: true },
  );
  assert.equal(store.user.transactionPin.version, "scrypt-v1");
  assert.deepEqual(
    await verifyTransactionPinData(store, "uid", "1357"),
    { valid: true },
  );
  assert.deepEqual(store.auditEvents, [
    { event: "pin_changed", result: "updated" },
  ]);
});
