const assert = require("node:assert/strict");
const { test } = require("node:test");
const {
  incrementWalletTotals,
  sumLedgerEntries,
} = require("../lib/wallet-totals.js");

function entry(type, amountKobo) {
  return { get: (field) => ({ type, amountKobo })[field] };
}

test("wallet totals sum ledger credits and debits and apply increments", () => {
  const totals = sumLedgerEntries([
    entry("credit", 10_000),
    entry("debit", 2_500),
    entry("credit", 400),
  ]);
  assert.deepEqual(totals, { totalInKobo: 10_400, totalOutKobo: 2_500 });
  assert.deepEqual(incrementWalletTotals(totals, "debit", 500), {
    totalInKobo: 10_400,
    totalOutKobo: 3_000,
  });
  assert.deepEqual(incrementWalletTotals(totals, "credit", 500), {
    totalInKobo: 10_900,
    totalOutKobo: 2_500,
  });
});

test("wallet totals reject invalid ledger values and overflow", () => {
  assert.throws(() => sumLedgerEntries([entry("credit", 0)]));
  assert.throws(() => sumLedgerEntries([entry("refund", 100)]));
  assert.throws(() =>
    sumLedgerEntries([
      entry("credit", Number.MAX_SAFE_INTEGER),
      entry("credit", 1),
    ])
  );
  assert.throws(() =>
    incrementWalletTotals(
      { totalInKobo: Number.MAX_SAFE_INTEGER, totalOutKobo: 0 },
      "credit",
      1,
    )
  );
});
