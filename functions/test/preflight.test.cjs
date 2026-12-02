"use strict";

const assert = require("node:assert/strict");
const { test } = require("node:test");
const {
  assertEnvironmentConfig,
  findPlaceholders,
  parseArguments,
  parseEnvFile,
} = require("../scripts/preflight.cjs");

const validConfig = {
  environment: "staging",
  envValues: {
    APP_ENV: "staging",
    WALLET_PROVIDER: "vtpass",
    VTPASS_BASE_URL: "https://sandbox.vtpass.com/api",
    FUNCTIONS_REGION: "us-central1",
    PAYSTACK_CUSTOMER_EMAIL_DOMAIN: "payments.example.com",
    MIN_INSTANCES_HOT: "0",
    VTPASS_MIN_BALANCE_KOBO: "10000000",
    VTPASS_HARD_FLOOR_KOBO: "1000000",
    PROVIDER_OUTCOME_THRESHOLD: "5",
    FUNCTION_MAX_INSTANCES: "100",
    FUNCTION_CONCURRENCY: "40",
    FUNCTION_TIMEOUT_SECONDS: "120",
    FUNCTION_SCHEDULED_MAX_INSTANCES: "1",
    FUNCTION_TRIGGER_MAX_INSTANCES: "10",
    FUNCTION_RECONCILIATION_TIMEOUT_SECONDS: "300",
    FUNCTION_MONITOR_TIMEOUT_SECONDS: "60",
    FUNCTION_MEMORY: "512MiB",
    ADMIN_MAX_INSTANCES: "2",
    SUPPORT_MAX_INSTANCES: "3",
    PURCHASE_MAX_AMOUNT_KOBO: "10000000",
    PURCHASE_MAX_DAILY_TOTAL_KOBO: "50000000",
    PURCHASES_PER_MINUTE: "10",
    SUPPORT_MAX_REPORTS_PER_HOUR: "3",
    PROVIDER_VERIFICATIONS_PER_HOUR: "20",
    WALLET_FUNDING_MIN_AMOUNT_KOBO: "10000",
    WALLET_FUNDING_MAX_AMOUNT_KOBO: "10000000",
  },
  options: { FIREBASE_PROJECT_ID: "staging-project-123" },
  catalog: {
    items: [{
      planCode: "sandbox-variation",
      priceKobo: 10000,
      name: "Sandbox plan",
      active: false,
    }],
  },
  indexes: {
    indexes: [
      { collectionGroup: "transactions", fields: [
        { fieldPath: "uid", order: "ASCENDING" },
        { fieldPath: "createdAt", order: "DESCENDING" },
      ] },
      { collectionGroup: "transactions", fields: [
        { fieldPath: "uid", order: "ASCENDING" },
        { fieldPath: "status", order: "ASCENDING" },
        { fieldPath: "createdAt", order: "DESCENDING" },
      ] },
      { collectionGroup: "transactions", fields: [
        { fieldPath: "status", order: "ASCENDING" },
        { fieldPath: "updatedAt", order: "ASCENDING" },
      ] },
      { collectionGroup: "transactions", fields: [
        { fieldPath: "providerOutcome", order: "ASCENDING" },
        { fieldPath: "providerOutcomeAt", order: "ASCENDING" },
      ] },
      { collectionGroup: "transactions", fields: [
        { fieldPath: "uid", order: "ASCENDING" },
        { fieldPath: "status", order: "ASCENDING" },
      ] },
      { collectionGroup: "fundingIntents", fields: [
        { fieldPath: "status", order: "ASCENDING" },
        { fieldPath: "createdAt", order: "ASCENDING" },
      ] },
    ],
  },
};

test("parses environment parameters and selected environment", () => {
  assert.deepEqual(parseEnvFile("# comment\nAPP_ENV=staging\nA = b\n"), {
    APP_ENV: "staging",
    A: "b",
  });
  assert.equal(parseArguments(["--env", "staging"]), "staging");
  assert.throws(() => parseArguments(["--env", "local"]));
});

test("detects placeholder tokens recursively", () => {
  assert.deepEqual(findPlaceholders({ items: [{ code: "REPLACE_ME_CODE" }] }), [
    "input.items[0].code",
  ]);
  assert.deepEqual(findPlaceholders({ project: "real-project-123" }), []);
  assert.deepEqual(
    findPlaceholders({
      _warning:
        "STAGING TEMPLATE: replace the indicated sandbox variation codes.",
    }),
    [],
  );
});

test("accepts a complete staging configuration without exposing its key", () => {
  assert.doesNotThrow(() =>
    assertEnvironmentConfig(
      validConfig.environment,
      validConfig.envValues,
      validConfig.options,
      validConfig.catalog,
      validConfig.indexes,
      "sk_test_example",
    ),
  );
});

test("rejects environment mismatch, wrong Paystack key mode and invalid catalog", () => {
  const check = (overrides = {}, secret = "sk_test_example") =>
    assertEnvironmentConfig(
      validConfig.environment,
      { ...validConfig.envValues, ...overrides.envValues },
      { ...validConfig.options, ...overrides.options },
      overrides.catalog ?? validConfig.catalog,
      overrides.indexes ?? validConfig.indexes,
      secret,
    );
  assert.throws(() => check({ envValues: { VTPASS_BASE_URL: "https://vtpass.com/api" } }));
  assert.throws(() => check({}, "sk_live_example"));
  assert.throws(() => check({
    catalog: { items: [{ planCode: "plan", priceKobo: "100", name: "Plan", active: true }] },
  }));
  assert.throws(() => check({ indexes: { indexes: [] } }));
});
