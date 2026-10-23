const assert = require("node:assert/strict");
const { test } = require("node:test");
const {
  makeTransactionPinRecord,
  verifyTransactionPinData,
} = require("../lib/transaction-pin.js");

class MemoryPinStore {
  constructor(user) {
    this.user = structuredClone(user);
    this.pending = Promise.resolve();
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
      const result = await action({
        async get() {
          return working;
        },
        merge(_uid, values) {
          Object.assign(changes, values);
        },
      });
      this.user = { ...working, ...changes };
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
  assert.notEqual(store.user.transactionPin.hash, hash);
});
