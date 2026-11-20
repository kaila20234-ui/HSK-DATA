const assert = require("node:assert/strict");
const { test } = require("node:test");
const { MockProvider } = require("../lib/providers/mock-provider.js");

function request(destination) {
  return {
    transactionId: "transaction-123",
    service: "airtime",
    amountKobo: 10000,
    details: { phone: destination },
    catalogItem: {
      id: "airtime-mtn-100",
      network: "mtn",
      planCode: "100",
      name: "MTN ₦100 airtime",
    },
  };
}

test("mock provider succeeds for ordinary destinations", async () => {
  const result = await new MockProvider().purchaseAirtime(
    request("08012345678"),
  );
  assert.equal(result.status, "success");
  assert.equal(result.reference, "mock-airtime-transaction-123");
});

test("mock provider deterministically declines destinations ending in 0000", async () => {
  const result = await new MockProvider().purchaseAirtime(
    request("08012340000"),
  );
  assert.equal(result.status, "failed");
  assert.match(result.failureReason, /mock provider declined/i);
});

test("mock provider leaves destinations ending in 9999 pending", async () => {
  const result = await new MockProvider().purchaseAirtime(
    request("08012349999"),
  );
  assert.deepEqual(result, {
    status: "pending",
    reference: null,
    failureReason: null,
  });
});

test("provider status checks preserve deterministic outcomes", async () => {
  const provider = new MockProvider();
  assert.equal((await provider.checkStatus(request("08012340000"))).status, "failed");
  assert.equal((await provider.checkStatus(request("08012349999"))).status, "pending");
});
