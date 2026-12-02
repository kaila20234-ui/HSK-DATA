const assert = require("node:assert/strict");
const { test } = require("node:test");
const { processBounded } = require("../lib/bounded-reconciliation.js");

test("reconciliation respects concurrency and reports per-item failures", async () => {
  let active = 0;
  let maximumActive = 0;
  const failures = [];
  const counts = await processBounded(
    [0, 1, 2, 3, 4, 5],
    { concurrency: 2, timeBudgetMs: 10_000 },
    async (item) => {
      active += 1;
      maximumActive = Math.max(maximumActive, active);
      await new Promise((resolve) => setTimeout(resolve, 2));
      active -= 1;
      if (item === 3) throw new Error("test item failure");
      return true;
    },
    (item) => failures.push(item),
  );

  assert.equal(maximumActive, 2);
  assert.deepEqual(counts, {
    total: 6,
    attempted: 6,
    failed: 1,
    skipped: 0,
  });
  assert.deepEqual(failures, [3]);
});

test("reconciliation stops scheduling work once its time budget expires", async () => {
  let now = 0;
  const counts = await processBounded(
    [0, 1, 2, 3],
    {
      concurrency: 1,
      timeBudgetMs: 2,
      now: () => now,
    },
    async () => {
      now += 2;
      return true;
    },
    () => assert.fail("successful items should not report an error"),
  );

  assert.deepEqual(counts, {
    total: 4,
    attempted: 1,
    failed: 0,
    skipped: 3,
  });
});
