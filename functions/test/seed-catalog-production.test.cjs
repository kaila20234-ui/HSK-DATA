"use strict";

const assert = require("node:assert/strict");
const path = require("node:path");
const { test } = require("node:test");
const {
  assertProductionEnvironment,
  activeAirtimeNetworks,
  catalogDocumentId,
  readCatalogFile,
  readArguments,
  validateCatalogItems,
} = require("../scripts/seed-catalog-production.cjs");

const validItem = {
  service: "data",
  network: " MTN ",
  planCode: "mtn-1gb-30d",
  name: "MTN 1 GB",
  validity: "30 days",
  priceKobo: 10000,
  specialPriceKobo: 9000,
  active: false,
};

test("production seed requires project, file, and explicit production confirmation", () => {
  assert.throws(() => readArguments([]), /Usage:/);
  assert.throws(
    () => readArguments(["--project", "hsk-data-prod", "--file", "catalog.json"]),
    /Usage:/,
  );
  assert.deepEqual(
    readArguments([
      "--project",
      "hsk-data-prod",
      "--file",
      "catalog.json",
      "--confirm-production",
    ]),
    { projectId: "hsk-data-prod", filePath: "catalog.json" },
  );
});

test("production seed refuses any configured Firestore emulator host", () => {
  assert.doesNotThrow(() => assertProductionEnvironment({}));
  assert.throws(
    () => assertProductionEnvironment({ FIRESTORE_EMULATOR_HOST: "" }),
    /FIRESTORE_EMULATOR_HOST is set/,
  );
});

test("catalog items are normalized, validated, and assigned stable IDs", () => {
  const [item] = validateCatalogItems([validItem]);
  assert.equal(item.network, "mtn");
  assert.equal(item.priceKobo, 10000);
  assert.equal(item.specialPriceKobo, 9000);
  assert.equal(item.active, false);
  assert.equal(item.id, catalogDocumentId(item));
  assert.equal(
    item.id,
    validateCatalogItems([{ ...validItem, network: "mtn" }])[0].id,
  );
});

test("catalog validation rejects unknown services, invalid prices, and duplicate identities", () => {
  assert.throws(
    () => validateCatalogItems([{ ...validItem, service: "payments" }]),
    /service must be one of/,
  );
  assert.throws(
    () => validateCatalogItems([{ ...validItem, priceKobo: 0 }]),
    /priceKobo must be a positive safe integer/,
  );
  assert.throws(
    () => validateCatalogItems([{ ...validItem, specialPriceKobo: 10001 }]),
    /no greater than priceKobo/,
  );
  assert.throws(
    () => validateCatalogItems([validItem, { ...validItem }]),
    /duplicates a service, network, and planCode identity/,
  );
});

test("active airtime networks are normalized and deduplicated for catalog metadata", () => {
  assert.deepEqual(activeAirtimeNetworks([
    { service: "airtime", network: "MTN", active: true },
    { service: "airtime", network: "mtn", active: true },
    { service: "airtime", network: "airtel", active: false },
    { service: "data", network: "glo", active: true },
  ]), ["mtn"]);
});

test("production example file parses to inactive placeholder catalog items", () => {
  const items = readCatalogFile(
    path.join(__dirname, "../scripts/catalog.production.example.json"),
  );
  assert.equal(items.length, 2);
  assert.ok(items.every((item) => item.active === false));
  assert.ok(items.every((item) => item.name.includes("PLACEHOLDER")));
});
