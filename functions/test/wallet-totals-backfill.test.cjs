const assert = require("node:assert/strict");
const { test } = require("node:test");
const {
  assertWriteSafety,
  readArguments,
  runBackfill,
  sumLedgerEntries,
} = require("../scripts/backfill-wallet-totals.cjs");

test("wallet totals backfill defaults to dry-run and bounds page size", () => {
  assert.deepEqual(readArguments(["--project", "demo-hsk-data"]), {
    projectId: "demo-hsk-data",
    pageSize: 100,
    apply: false,
    confirmProduction: false,
  });
  assert.equal(readArguments([
    "--project",
    "demo-hsk-data",
    "--apply",
    "--confirm-production",
    "--page-size",
    "400",
  ]).apply, true);
  assert.throws(() =>
    readArguments(["--project", "demo-hsk-data", "--page-size", "401"])
  );
});

test("real-project backfill writes require explicit confirmation", () => {
  const options = { apply: true, confirmProduction: false };
  assert.throws(() => assertWriteSafety(options, {}), /--confirm-production/);
  assert.doesNotThrow(() =>
    assertWriteSafety(options, { FIRESTORE_EMULATOR_HOST: "127.0.0.1:8080" })
  );
  assert.throws(() =>
    assertWriteSafety(options, { FIRESTORE_EMULATOR_HOST: "remote.example:8080" })
  );
  assert.doesNotThrow(() =>
    assertWriteSafety({ ...options, confirmProduction: true }, {})
  );
});

test("backfill computes absolute totals from ledger entries", () => {
  assert.deepEqual(sumLedgerEntries([
    { type: "credit", amountKobo: 10_000 },
    { type: "debit", amountKobo: 1_250 },
  ]), { totalInKobo: 10_000, totalOutKobo: 1_250 });
  assert.throws(() =>
    sumLedgerEntries([{ type: "credit", amountKobo: -1 }])
  );
});

function fakeBackfillDb() {
  const wallets = new Map([
    ["user-a", { balanceKobo: 10_000 }],
    ["user-b", { balanceKobo: 20_000 }],
  ]);
  const ledger = new Map([
    ["user-a", [
      { type: "credit", amountKobo: 15_000 },
      { type: "debit", amountKobo: 5_000 },
    ]],
    ["user-b", [{ type: "credit", amountKobo: 20_000 }]],
  ]);
  const state = {};
  let failAfterWalletId = null;
  const db = {
    collection(name) {
      return {
        doc(id) {
          const reference = { collection: name, id };
          return {
            ...reference,
            ref: reference,
            async get() {
              const value = name === "wallets"
                ? wallets.get(id)
                : state[id];
              return {
                exists: value !== undefined,
                data: () => value,
              };
            },
            async set(value) {
              state[id] = { ...state[id], ...value };
            },
          };
        },
        where(field, operator, value) {
          assert.equal(name, "ledgerEntries");
          assert.equal(field, "uid");
          assert.equal(operator, "==");
          return {
            async get() {
              return {
                docs: (ledger.get(value) ?? []).map((entry) => ({
                  data: () => entry,
                })),
              };
            },
          };
        },
        orderBy() {
          let cursor = null;
          let pageSize = 100;
          const query = {
            limit(size) {
              pageSize = size;
              return query;
            },
            startAfter(id) {
              cursor = id;
              return query;
            },
            async get() {
              if (failAfterWalletId === cursor && cursor !== null) {
                failAfterWalletId = null;
                throw new Error("simulated interruption");
              }
              const ids = [...wallets.keys()]
                .filter((id) => cursor === null || id > cursor)
                .sort()
                .slice(0, pageSize);
              const docs = ids.map((id) => ({
                id,
                ref: { collection: "wallets", id },
              }));
              return { docs, size: docs.length, empty: docs.length === 0 };
            },
          };
          return query;
        },
      };
    },
    batch() {
      const operations = [];
      return {
        update(reference, value) {
          operations.push(() => Object.assign(wallets.get(reference.id), value));
        },
        set(reference, value) {
          operations.push(() => {
            state[reference.id] = { ...state[reference.id], ...value };
          });
        },
        async commit() {
          for (const operation of operations) operation();
        },
      };
    },
    setFailAfterWalletId(id) {
      failAfterWalletId = id;
    },
    wallets,
    state,
  };
  return db;
}

test("backfill dry-runs by default and resumes from its last committed wallet", async () => {
  const db = fakeBackfillDb();
  const dryRun = await runBackfill(db, { pageSize: 1, apply: false });
  assert.equal(dryRun.wallets, 2);
  assert.equal(db.wallets.get("user-a").totalInKobo, undefined);
  assert.equal(db.state.walletTotalsBackfill, undefined);

  db.setFailAfterWalletId("user-a");
  await assert.rejects(
    runBackfill(db, { pageSize: 1, apply: true }),
    /simulated interruption/,
  );
  assert.equal(db.wallets.get("user-a").totalInKobo, 15_000);
  assert.equal(db.state.walletTotalsBackfill.lastWalletId, "user-a");
  const resumed = await runBackfill(db, { pageSize: 1, apply: true });
  assert.equal(resumed.wallets, 1);
  assert.equal(db.wallets.get("user-b").totalInKobo, 20_000);
  assert.equal(db.state.walletTotalsBackfill.status, "completed");
});
