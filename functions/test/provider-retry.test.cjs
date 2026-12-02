const assert = require("node:assert/strict");
const { test } = require("node:test");
const { retryWithBackoff } = require("../lib/provider-retry.js");

test("provider retry helper allows two backoff retries and then returns", async () => {
  let attempts = 0;
  const delays = [];
  const result = await retryWithBackoff(
    async () => {
      attempts += 1;
      if (attempts < 3) throw new Error("temporary network failure");
      return "verified";
    },
    () => true,
    2,
    async (delay) => delays.push(delay),
  );
  assert.equal(result, "verified");
  assert.equal(attempts, 3);
  assert.deepEqual(delays, [100, 200]);
});

test("provider retry helper does not exceed its retry limit", async () => {
  let attempts = 0;
  await assert.rejects(
    retryWithBackoff(
      async () => {
        attempts += 1;
        throw new Error("still unavailable");
      },
      () => true,
      2,
      async () => {},
    ),
    /still unavailable/,
  );
  assert.equal(attempts, 3);
});
