const assert = require("node:assert/strict");
const { test } = require("node:test");
const firestore = require("firebase-admin/firestore");
const providerModule = require("../lib/providers/index.js");

test("status-check errors escalate processing transactions older than 24 hours", async () => {
  const transactionId = "test-processing-transaction";
  const transactionData = {
    status: "processing",
    createdAt: firestore.Timestamp.fromMillis(
      Date.now() - 25 * 60 * 60 * 1000,
    ),
    updatedAt: firestore.Timestamp.fromMillis(Date.now() - 3 * 60 * 1000),
    uid: "test-user",
    service: "airtime",
    amountKobo: 10000,
    details: { phone: "08012345678" },
    catalogItem: {
      id: "airtime-mtn-100",
      network: "mtn",
      planCode: "100",
      name: "MTN airtime",
    },
  };
  const transactions = new Map([[transactionId, transactionData]]);
  const alerts = new Map();
  const fakeDb = {
    collection(name) {
      const query = {
        where() {
          return this;
        },
        orderBy() {
          return this;
        },
        limit() {
          return this;
        },
        async get() {
          return {
            docs: [...transactions.entries()]
              .filter(([, data]) => data.status === "processing")
              .map(([id, data]) => ({
                id,
                data: () => data,
              })),
          };
        },
      };
      return {
        doc(id) {
          return { collection: name, id };
        },
        where() {
          return query;
        },
      };
    },
    async runTransaction(callback) {
      const transaction = {
        async get(reference) {
          const record = reference.collection === "transactions"
            ? transactions.get(reference.id)
            : alerts.get(reference.id);
          return {
            exists: record !== undefined,
            get: (field) => record?.[field],
          };
        },
        update(reference, changes) {
          Object.assign(transactions.get(reference.id), changes);
        },
        create(reference, value) {
          alerts.set(reference.id, value);
        },
      };
      return callback(transaction);
    },
  };
  const originalGetFirestore = firestore.getFirestore;
  const originalGetProviderAdapter = providerModule.getProviderAdapter;
  const originalFunctionsEmulator = process.env.FUNCTIONS_EMULATOR;

  process.env.FUNCTIONS_EMULATOR = "true";
  firestore.getFirestore = () => fakeDb;
  providerModule.getProviderAdapter = () => ({
    async checkStatus() {
      throw new Error("Provider status endpoint unavailable");
    },
  });

  try {
    const { reconcileProcessingTransactions } = require("../lib/index.js");
    await reconcileProcessingTransactions.run();
  } finally {
    firestore.getFirestore = originalGetFirestore;
    providerModule.getProviderAdapter = originalGetProviderAdapter;
    if (originalFunctionsEmulator === undefined) {
      delete process.env.FUNCTIONS_EMULATOR;
    } else {
      process.env.FUNCTIONS_EMULATOR = originalFunctionsEmulator;
    }
  }

  assert.equal(transactionData.status, "needs_review");
  assert.equal(alerts.get(`transaction-${transactionId}`).status, "open");
  assert.equal(transactionData.failureReason,
    "Provider status remained unknown for more than 24 hours.");
});
