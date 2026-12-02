const assert = require("node:assert/strict");
const { test } = require("node:test");
const { runWithContentionRetry } = require("../lib/firestore-contention-retry.js");

test("Firestore lock timeouts retry with bounded backoff", async () => {
  let attempts = 0;
  const delays = [];
  const fakeDb = {
    async runTransaction(callback) {
      attempts += 1;
      if (attempts < 3) {
        throw Object.assign(new Error("Transaction lock timeout."), {
          code: 10,
          details: "Transaction lock timeout.",
        });
      }
      return callback({});
    },
  };

  const result = await runWithContentionRetry(
    fakeDb,
    async () => "committed",
    {
      random: () => 0.5,
      sleep: async (delay) => delays.push(delay),
    },
  );
  assert.equal(result, "committed");
  assert.equal(attempts, 3);
  assert.deepEqual(delays, [10, 20]);
});

test("Firestore retries do not hide non-contention failures or exhaust silently", async () => {
  let attempts = 0;
  const unrelated = Object.assign(new Error("permission denied"), { code: 7 });
  const fakeDb = {
    async runTransaction() {
      attempts += 1;
      throw unrelated;
    },
  };
  await assert.rejects(runWithContentionRetry(fakeDb, async () => undefined), unrelated);
  assert.equal(attempts, 1);
});
