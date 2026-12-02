const assert = require("node:assert/strict");
const { test } = require("node:test");
const {
  assertEnvironmentConsistent,
  isEnvironmentConsistent,
} = require("../lib/environment-consistency.js");

const combinations = [
  {
    appEnv: "staging",
    host: "https://sandbox.vtpass.com/api",
    paystackKey: "sk_test_example",
    expected: true,
  },
  {
    appEnv: "staging",
    host: "https://sandbox.vtpass.com/api",
    paystackKey: "sk_live_example",
    expected: false,
  },
  {
    appEnv: "staging",
    host: "https://vtpass.com/api",
    paystackKey: "sk_test_example",
    expected: false,
  },
  {
    appEnv: "staging",
    host: "https://vtpass.com/api",
    paystackKey: "sk_live_example",
    expected: false,
  },
  {
    appEnv: "production",
    host: "https://vtpass.com/api",
    paystackKey: "sk_live_example",
    expected: true,
  },
  {
    appEnv: "production",
    host: "https://vtpass.com/api",
    paystackKey: "sk_test_example",
    expected: false,
  },
  {
    appEnv: "production",
    host: "https://sandbox.vtpass.com/api",
    paystackKey: "sk_live_example",
    expected: false,
  },
  {
    appEnv: "production",
    host: "https://sandbox.vtpass.com/api",
    paystackKey: "sk_test_example",
    expected: false,
  },
];

test("accepts only matching staging/production URL and Paystack key combinations", () => {
  for (const combination of combinations) {
    const config = {
      appEnv: combination.appEnv,
      vtpassBaseUrl: combination.host,
      paystackSecretKey: combination.paystackKey,
    };
    assert.equal(
      isEnvironmentConsistent(config),
      combination.expected,
      `${combination.appEnv} / ${combination.host} / key mode`,
    );
    if (combination.expected) {
      assert.doesNotThrow(() => assertEnvironmentConsistent(config));
    } else {
      assert.throws(
        () => assertEnvironmentConsistent(config),
        (error) =>
          error.code === "failed-precondition" &&
          error.message === "Service not available yet.",
      );
    }
  }
});

test("rejects unknown environments, malformed URLs, and lookalike hosts", () => {
  for (const overrides of [
    { appEnv: "development" },
    { vtpassBaseUrl: "not-a-url" },
    { vtpassBaseUrl: "https://sandbox.vtpass.com.attacker.test/api" },
    { paystackSecretKey: "" },
  ]) {
    assert.equal(
      isEnvironmentConsistent({
        appEnv: "staging",
        vtpassBaseUrl: "https://sandbox.vtpass.com/api",
        paystackSecretKey: "sk_test_example",
        ...overrides,
      }),
      false,
    );
  }
});
