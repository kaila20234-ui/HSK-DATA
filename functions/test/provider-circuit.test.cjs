const assert = require("node:assert/strict");
const { test } = require("node:test");
const {
  createProviderStatusCache,
  shouldOpenPurchasesCircuit,
  validVtpassBalanceThresholds,
  vtpassBalanceState,
} = require("../lib/provider-circuit.js");

test("provider status cache expires after 15 seconds and can be cleared", async () => {
  let now = 0;
  let loads = 0;
  const cache = createProviderStatusCache(15_000, () => now);
  const load = async () => {
    loads += 1;
    return { purchasesEnabled: loads !== 2, fundingEnabled: true };
  };
  assert.deepEqual(await cache.get(load), {
    purchasesEnabled: true,
    fundingEnabled: true,
  });
  assert.deepEqual(await cache.get(load), {
    purchasesEnabled: true,
    fundingEnabled: true,
  });
  assert.equal(loads, 1);
  now = 15_001;
  assert.deepEqual(await cache.get(load), {
    purchasesEnabled: false,
    fundingEnabled: true,
  });
  cache.clear();
  await cache.get(load);
  assert.equal(loads, 3);
});

test("purchase circuit opens only after exceeding the configured threshold", () => {
  assert.equal(shouldOpenPurchasesCircuit(5, 5), false);
  assert.equal(shouldOpenPurchasesCircuit(6, 5), true);
});

test("VTpass balance selects alert and hard-floor actions independently", () => {
  assert.deepEqual(vtpassBalanceState(1_000_000, 10_000_000, 1_000_000), {
    alert: true,
    openCircuit: false,
  });
  assert.deepEqual(vtpassBalanceState(999_999, 10_000_000, 1_000_000), {
    alert: true,
    openCircuit: true,
  });
  assert.deepEqual(vtpassBalanceState(10_000_000, 10_000_000, 1_000_000), {
    alert: false,
    openCircuit: false,
  });
});

test("VTpass hard floor must be lower than a positive alert threshold", () => {
  assert.equal(validVtpassBalanceThresholds(10_000_000, 1_000_000), true);
  assert.equal(validVtpassBalanceThresholds(10_000_000, 10_000_000), false);
  assert.equal(validVtpassBalanceThresholds(0, 0), false);
});
