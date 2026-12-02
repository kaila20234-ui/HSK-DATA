const assert = require("node:assert/strict");
const { test } = require("node:test");
const { createTimedCache } = require("../lib/catalog-cache.js");

test("catalog cache reloads after 60 seconds and can be cleared", async () => {
  let now = 1_000;
  let loads = 0;
  const cache = createTimedCache(60_000, () => now);
  const load = async () => ({ version: ++loads });

  assert.deepEqual(await cache.get(load), { version: 1 });
  now += 59_999;
  assert.deepEqual(await cache.get(load), { version: 1 });
  now += 1;
  assert.deepEqual(await cache.get(load), { version: 2 });
  cache.clear();
  assert.deepEqual(await cache.get(load), { version: 3 });
});
