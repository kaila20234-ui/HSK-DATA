"use strict";

const { spawnSync } = require("node:child_process");
const { readFileSync, existsSync } = require("node:fs");
const path = require("node:path");

const ROOT = path.resolve(__dirname, "../..");
const REQUIRED_ENV_KEYS = [
  "APP_ENV",
  "WALLET_PROVIDER",
  "VTPASS_BASE_URL",
  "FUNCTIONS_REGION",
  "PAYSTACK_CUSTOMER_EMAIL_DOMAIN",
  "MIN_INSTANCES_HOT",
  "VTPASS_MIN_BALANCE_KOBO",
  "VTPASS_HARD_FLOOR_KOBO",
  "PROVIDER_OUTCOME_THRESHOLD",
  "FUNCTION_MAX_INSTANCES",
  "FUNCTION_CONCURRENCY",
  "FUNCTION_TIMEOUT_SECONDS",
  "FUNCTION_SCHEDULED_MAX_INSTANCES",
  "FUNCTION_TRIGGER_MAX_INSTANCES",
  "FUNCTION_RECONCILIATION_TIMEOUT_SECONDS",
  "FUNCTION_MONITOR_TIMEOUT_SECONDS",
  "FUNCTION_MEMORY",
  "ADMIN_MAX_INSTANCES",
  "SUPPORT_MAX_INSTANCES",
  "PURCHASE_MAX_AMOUNT_KOBO",
  "PURCHASE_MAX_DAILY_TOTAL_KOBO",
  "PURCHASES_PER_MINUTE",
  "SUPPORT_MAX_REPORTS_PER_HOUR",
  "PROVIDER_VERIFICATIONS_PER_HOUR",
  "WALLET_FUNDING_MIN_AMOUNT_KOBO",
  "WALLET_FUNDING_MAX_AMOUNT_KOBO",
];
const REQUIRED_INDEXES = [
  ["transactions", ["uid:ASCENDING", "createdAt:DESCENDING"]],
  [
    "transactions",
    ["uid:ASCENDING", "status:ASCENDING", "createdAt:DESCENDING"],
  ],
  ["transactions", ["status:ASCENDING", "updatedAt:ASCENDING"]],
  ["transactions", ["providerOutcome:ASCENDING", "providerOutcomeAt:ASCENDING"]],
  ["transactions", ["uid:ASCENDING", "status:ASCENDING"]],
  ["fundingIntents", ["status:ASCENDING", "createdAt:ASCENDING"]],
];
const NUMERIC_ENV_KEYS = [
  "MIN_INSTANCES_HOT",
  "VTPASS_MIN_BALANCE_KOBO",
  "VTPASS_HARD_FLOOR_KOBO",
  "PROVIDER_OUTCOME_THRESHOLD",
  "FUNCTION_MAX_INSTANCES",
  "FUNCTION_CONCURRENCY",
  "FUNCTION_TIMEOUT_SECONDS",
  "FUNCTION_SCHEDULED_MAX_INSTANCES",
  "FUNCTION_TRIGGER_MAX_INSTANCES",
  "FUNCTION_RECONCILIATION_TIMEOUT_SECONDS",
  "FUNCTION_MONITOR_TIMEOUT_SECONDS",
  "ADMIN_MAX_INSTANCES",
  "SUPPORT_MAX_INSTANCES",
  "PURCHASE_MAX_AMOUNT_KOBO",
  "PURCHASE_MAX_DAILY_TOTAL_KOBO",
  "PURCHASES_PER_MINUTE",
  "SUPPORT_MAX_REPORTS_PER_HOUR",
  "PROVIDER_VERIFICATIONS_PER_HOUR",
  "WALLET_FUNDING_MIN_AMOUNT_KOBO",
  "WALLET_FUNDING_MAX_AMOUNT_KOBO",
];

function parseEnvFile(source) {
  const entries = {};
  for (const rawLine of source.split(/\r?\n/)) {
    const line = rawLine.trim();
    if (!line || line.startsWith("#")) continue;
    const separator = line.indexOf("=");
    if (separator <= 0) continue;
    entries[line.slice(0, separator).trim()] = line.slice(separator + 1).trim();
  }
  return entries;
}

function findPlaceholders(value, location = "input") {
  if (typeof value === "string") {
    return /REPLACE_ME_|YOUR_[A-Z0-9_]+|PLACEHOLDER/i.test(value)
      ? [location]
      : [];
  }
  if (Array.isArray(value)) {
    return value.flatMap((item, index) =>
      findPlaceholders(item, `${location}[${index}]`),
    );
  }
  if (value && typeof value === "object") {
    return Object.entries(value).flatMap(([key, item]) =>
      findPlaceholders(item, `${location}.${key}`),
    );
  }
  return [];
}

function assertEnvironmentConfig(
  environment,
  envValues,
  options,
  catalog,
  indexes,
  secretPrefix,
) {
  if (envValues.APP_ENV !== environment) {
    throw new Error("APP_ENV does not match the selected environment.");
  }
  if (envValues.WALLET_PROVIDER !== "vtpass") {
    throw new Error("WALLET_PROVIDER must be vtpass.");
  }
  if (!/^[a-z0-9-]+$/.test(envValues.FUNCTIONS_REGION ?? "")) {
    throw new Error("FUNCTIONS_REGION must be a valid region identifier.");
  }
  if (
    !/^[a-z0-9.-]+\.[a-z]{2,}$/i.test(
      envValues.PAYSTACK_CUSTOMER_EMAIL_DOMAIN ?? "",
    )
  ) {
    throw new Error("PAYSTACK_CUSTOMER_EMAIL_DOMAIN must be a valid domain.");
  }
  for (const key of NUMERIC_ENV_KEYS) {
    if (!/^\d+$/.test(envValues[key] ?? "")) {
      throw new Error(
        `Functions parameter ${key} must be a non-negative integer.`,
      );
    }
    if (Number(envValues[key]) > Number.MAX_SAFE_INTEGER) {
      throw new Error(`Functions parameter ${key} is outside the safe integer range.`);
    }
  }
  if (!["256MiB", "512MiB", "1GiB"].includes(envValues.FUNCTION_MEMORY)) {
    throw new Error("FUNCTION_MEMORY must be a supported Functions memory size.");
  }
  if (
    Number(envValues.WALLET_FUNDING_MIN_AMOUNT_KOBO) >
    Number(envValues.WALLET_FUNDING_MAX_AMOUNT_KOBO)
  ) {
    throw new Error("Wallet funding minimum exceeds its maximum.");
  }
  if (
    Number(envValues.VTPASS_HARD_FLOOR_KOBO) >
    Number(envValues.VTPASS_MIN_BALANCE_KOBO)
  ) {
    throw new Error("VTpass hard floor exceeds its alert threshold.");
  }
  const expectedHost = environment === "production"
    ? "vtpass.com"
    : "sandbox.vtpass.com";
  let host;
  try {
    host = new URL(envValues.VTPASS_BASE_URL).hostname;
  } catch {
    throw new Error("VTPASS_BASE_URL is not a valid URL.");
  }
  if (host !== expectedHost) {
    throw new Error("VTPASS_BASE_URL does not match the selected environment.");
  }
  if (!options.FIREBASE_PROJECT_ID) {
    throw new Error("Firebase project ID is missing from Firebase options.");
  }
  if (!/^[a-z][a-z0-9-]{4,28}[a-z0-9]$/.test(options.FIREBASE_PROJECT_ID)) {
    throw new Error("Firebase project ID is not a valid project ID.");
  }
  const expectedPrefix =
    environment === "production" ? "sk_live_" : "sk_test_";
  if (!secretPrefix.startsWith(expectedPrefix)) {
    throw new Error("Paystack key mode does not match the selected environment.");
  }
  if (!Array.isArray(catalog.items) || catalog.items.length === 0) {
    throw new Error("Catalog must contain at least one item.");
  }
  for (const item of catalog.items) {
    if (
      typeof item.planCode !== "string" ||
      item.planCode.trim().length === 0 ||
      !Number.isSafeInteger(item.priceKobo) ||
      item.priceKobo <= 0 ||
      typeof item.name !== "string" ||
      typeof item.active !== "boolean"
    ) {
      throw new Error("Catalog contains an invalid plan code, price, or item.");
    }
    if (
      item.specialPriceKobo !== undefined &&
      (!Number.isSafeInteger(item.specialPriceKobo) ||
        item.specialPriceKobo <= 0 ||
        item.specialPriceKobo > item.priceKobo)
    ) {
      throw new Error("Catalog contains an invalid special price.");
    }
  }
  const indexKeys = indexes.indexes.map((index) => [
    index.collectionGroup,
    index.fields.map((field) => `${field.fieldPath}:${field.order}`).sort(),
  ]);
  for (const [collection, fields] of REQUIRED_INDEXES) {
    const required = [...fields].sort();
    if (!indexKeys.some(([group, current]) =>
      group === collection && JSON.stringify(current) === JSON.stringify(required)
    )) {
      throw new Error(`Required Firestore index is missing for ${collection}.`);
    }
  }
}

function parseArguments(args) {
  if (args.length !== 2 || args[0] !== "--env" ||
      !["staging", "production"].includes(args[1])) {
    throw new Error("Usage: npm run preflight -- --env staging|production");
  }
  return args[1];
}

function readJson(filePath, label) {
  try {
    return JSON.parse(readFileSync(filePath, "utf8"));
  } catch {
    throw new Error(`${label} is missing or is not valid JSON.`);
  }
}

function readPaystackSecret(projectId) {
  if (!/^[a-z][a-z0-9-]{4,28}[a-z0-9]$/.test(projectId ?? "")) {
    throw new Error("Firebase project ID is not a valid project ID.");
  }
  const result = spawnSync(
    "firebase",
    ["functions:secrets:access", "PAYSTACK_SECRET_KEY", "--project", projectId],
    { encoding: "utf8", shell: process.platform === "win32" },
  );
  if (result.error || result.status !== 0) {
    throw new Error("Could not verify the configured Paystack secret.");
  }
  return result.stdout.trim();
}

function run(environment, secretPrefix) {
  const optionsPath = path.join(ROOT, `firebase_options.${environment}.json`);
  const options = readJson(optionsPath, `Firebase options for ${environment}`);
  const envPath = path.join(
    ROOT,
    "functions",
    `.env.${options.FIREBASE_PROJECT_ID}`,
  );
  const catalogPath = path.join(
    ROOT,
    environment === "staging"
      ? "catalog.staging.json"
      : "catalog.production.json",
  );
  const fileContents = [
    [envPath, "Functions environment"],
    [optionsPath, "Firebase options"],
    [catalogPath, "Catalog"],
  ];
  for (const [filePath, label] of fileContents) {
    if (!existsSync(filePath)) throw new Error(`${label} file is missing.`);
    const source = readFileSync(filePath, "utf8");
    const placeholders = findPlaceholders(source, label);
    if (placeholders.length > 0) {
      throw new Error(`${label} still contains REPLACE_ME_ placeholders.`);
    }
  }
  const envValues = parseEnvFile(readFileSync(envPath, "utf8"));
  const missingKeys = REQUIRED_ENV_KEYS.filter((key) => !envValues[key]);
  if (missingKeys.length > 0) {
    throw new Error(`Functions environment is missing required parameters.`);
  }
  const catalog = readJson(catalogPath, "Catalog");
  const indexes = readJson(
    path.join(ROOT, "firestore.indexes.json"),
    "Firestore indexes",
  );
  assertEnvironmentConfig(
    environment,
    envValues,
    options,
    catalog,
    indexes,
    secretPrefix,
  );
}

if (require.main === module) {
  try {
    const environment = parseArguments(process.argv.slice(2));
    const options = readJson(
      path.join(ROOT, `firebase_options.${environment}.json`),
      `Firebase options for ${environment}`,
    );
    if (findPlaceholders(options).length > 0) {
      throw new Error("Firebase options still contain REPLACE_ME_ placeholders.");
    }
    const secret = readPaystackSecret(options.FIREBASE_PROJECT_ID);
    run(environment, secret);
    console.log(`Preflight passed for ${environment}.`);
  } catch (error) {
    console.error(`Preflight failed: ${error.message}`);
    process.exitCode = 1;
  }
}

module.exports = {
  assertEnvironmentConfig,
  findPlaceholders,
  parseArguments,
  parseEnvFile,
};
