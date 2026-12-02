"use strict";

const { createHash } = require("node:crypto");
const { readFileSync } = require("node:fs");
const path = require("node:path");
const { createInterface } = require("node:readline/promises");
const { applicationDefault, initializeApp } = require("firebase-admin/app");
const { FieldValue, getFirestore } = require("firebase-admin/firestore");

const knownServices = new Set(["airtime", "data", "electricity", "tv"]);
const itemFields = new Set([
  "service",
  "network",
  "planCode",
  "name",
  "validity",
  "priceKobo",
  "specialPriceKobo",
  "active",
]);
const stringFields = ["service", "network", "planCode", "name", "validity"];
const diffFields = [
  "service",
  "network",
  "planCode",
  "name",
  "validity",
  "priceKobo",
  "specialPriceKobo",
  "active",
];
const usage =
  "Usage: seed-catalog-production --project <project-id> " +
  "--file <catalog.json> --confirm-production";
const missingValue = Symbol("missing catalog field");

function readArguments(args) {
  let projectId;
  let filePath;
  let confirmProduction = false;

  for (let index = 0; index < args.length; index += 1) {
    const argument = args[index];
    if (argument === "--confirm-production") {
      if (confirmProduction) throw new Error(usage);
      confirmProduction = true;
      continue;
    }

    if (!["--project", "--file"].includes(argument)) {
      throw new Error(usage);
    }
    const value = args[index + 1];
    if (
      typeof value !== "string" ||
      value.length === 0 ||
      value.startsWith("--")
    ) {
      throw new Error(usage);
    }
    if (argument === "--project") {
      if (projectId !== undefined) throw new Error(usage);
      projectId = value;
    } else {
      if (filePath !== undefined) throw new Error(usage);
      filePath = value;
    }
    index += 1;
  }

  if (
    typeof projectId !== "string" ||
    !/^[a-z][a-z0-9-]{4,28}[a-z0-9]$/.test(projectId) ||
    typeof filePath !== "string" ||
    !confirmProduction
  ) {
    throw new Error(usage);
  }
  return { projectId, filePath };
}

function assertProductionEnvironment(environment = process.env) {
  if (environment.FIRESTORE_EMULATOR_HOST !== undefined) {
    throw new Error(
      "Refusing to seed production while FIRESTORE_EMULATOR_HOST is set.",
    );
  }
}

function catalogDocumentId(item) {
  const identity = JSON.stringify([
    item.service,
    item.network,
    item.planCode,
  ]);
  return `catalog-${createHash("sha256").update(identity).digest("hex")}`;
}

function validateCatalogItems(items) {
  if (!Array.isArray(items) || items.length === 0) {
    throw new Error("The catalog file must contain at least one item.");
  }

  const identifiers = new Set();
  return items.map((item, index) => {
    const label = `Catalog item ${index + 1}`;
    if (typeof item !== "object" || item === null || Array.isArray(item)) {
      throw new Error(`${label} must be an object.`);
    }
    const unknownFields = Object.keys(item).filter(
      (field) => !itemFields.has(field),
    );
    if (unknownFields.length > 0) {
      throw new Error(
        `${label} contains unsupported fields: ${unknownFields.join(", ")}.`,
      );
    }

    const normalized = {};
    for (const field of stringFields) {
      const value = item[field];
      if (typeof value !== "string" || value.trim().length === 0) {
        throw new Error(`${label}.${field} must be a non-empty string.`);
      }
      normalized[field] = value.trim();
    }
    if (!knownServices.has(normalized.service)) {
      throw new Error(
        `${label}.service must be one of ${[...knownServices].join(", ")}.`,
      );
    }
    normalized.network = normalized.network.toLowerCase();

    if (
      typeof item.priceKobo !== "number" ||
      !Number.isSafeInteger(item.priceKobo) ||
      item.priceKobo <= 0
    ) {
      throw new Error(`${label}.priceKobo must be a positive safe integer.`);
    }
    normalized.priceKobo = item.priceKobo;

    if (Object.prototype.hasOwnProperty.call(item, "specialPriceKobo")) {
      if (
        typeof item.specialPriceKobo !== "number" ||
        !Number.isSafeInteger(item.specialPriceKobo) ||
        item.specialPriceKobo <= 0 ||
        item.specialPriceKobo > item.priceKobo
      ) {
        throw new Error(
          `${label}.specialPriceKobo must be a positive safe integer ` +
          "no greater than priceKobo.",
        );
      }
      normalized.specialPriceKobo = item.specialPriceKobo;
    }
    if (typeof item.active !== "boolean") {
      throw new Error(`${label}.active must be a boolean.`);
    }
    normalized.active = item.active;

    const id = catalogDocumentId(normalized);
    if (identifiers.has(id)) {
      throw new Error(
        `${label} duplicates a service, network, and planCode identity.`,
      );
    }
    identifiers.add(id);
    return { id, ...normalized };
  });
}

function activeAirtimeNetworks(items) {
  return [...new Set(
    items
      .filter((item) => item.service === "airtime" && item.active)
      .map((item) => item.network.toLowerCase()),
  )].sort();
}

function readCatalogFile(filePath) {
  const parsed = JSON.parse(readFileSync(filePath, "utf8"));
  const items = Array.isArray(parsed) ? parsed : parsed?.items;
  return validateCatalogItems(items);
}

function fieldDiffs(before, after) {
  return diffFields.flatMap((field) => {
    const hadBefore = Object.prototype.hasOwnProperty.call(before, field);
    const hasAfter = Object.prototype.hasOwnProperty.call(after, field);
    const beforeValue = hadBefore ? before[field] : missingValue;
    const afterValue = hasAfter ? after[field] : missingValue;
    if (beforeValue === afterValue) return [];
    return [{ field, before: beforeValue, after: afterValue }];
  });
}

function makeChanges(items, references, snapshots) {
  return items.map((item, index) => {
    const snapshot = snapshots[index];
    const previous = snapshot.exists ? snapshot.data() : {};
    const differences = fieldDiffs(previous, item);
    return {
      id: item.id,
      item,
      reference: references[index],
      snapshot,
      differences,
      action: !snapshot.exists
        ? "ADD"
        : differences.length > 0
          ? "UPDATE"
          : "UNCHANGED",
    };
  });
}

function displayValue(value) {
  return value === missingValue ? "<missing>" : JSON.stringify(value);
}

function printDiff(projectId, changes) {
  console.log(`Catalog diff for project ${projectId}:`);
  for (const change of changes) {
    if (change.action === "UNCHANGED") continue;
    const { service, network, planCode } = change.item;
    console.log(
      `\n${change.action} catalog/${change.id} (${service}/${network}/${planCode})`,
    );
    for (const difference of change.differences) {
      console.log(
        `  ${difference.field}: ${displayValue(difference.before)} -> ` +
        displayValue(difference.after),
      );
    }
  }

  const added = changes.filter((change) => change.action === "ADD").length;
  const updated = changes.filter((change) => change.action === "UPDATE").length;
  const unchanged = changes.length - added - updated;
  console.log(
    `\nSummary: ${added} to add, ${updated} to update, ` +
    `${unchanged} unchanged.`,
  );
}

async function confirmProjectId(projectId) {
  if (!process.stdin.isTTY) {
    throw new Error(
      "An interactive terminal is required to confirm production writes.",
    );
  }

  const prompt = createInterface({
    input: process.stdin,
    output: process.stdout,
  });
  let answer;
  try {
    answer = await prompt.question(
      `Type project id "${projectId}" to apply these catalog changes: `,
    );
  } finally {
    prompt.close();
  }
  if (answer !== projectId) {
    throw new Error("Project ID did not match; no catalog changes were written.");
  }
}

async function readSnapshots(db, references) {
  const snapshots = [];
  for (let index = 0; index < references.length; index += 300) {
    snapshots.push(
      ...await db.getAll(...references.slice(index, index + 300)),
    );
  }
  return snapshots;
}

async function applyChanges(db, changes) {
  const toWrite = changes.filter((change) => change.action !== "UNCHANGED");
  const activeNetworks = activeAirtimeNetworks(
    changes.map((change) => change.item),
  );
  for (let index = 0; index < toWrite.length; index += 400) {
    const batch = db.batch();
    for (const change of toWrite.slice(index, index + 400)) {
      const item = { ...change.item };
      delete item.id;
      const data = {
        ...item,
        updatedAt: FieldValue.serverTimestamp(),
      };
      if (!change.snapshot.exists) {
        data.createdAt = FieldValue.serverTimestamp();
      } else if (!Object.prototype.hasOwnProperty.call(item, "specialPriceKobo")) {
        data.specialPriceKobo = FieldValue.delete();
      }
      batch.set(change.reference, data, { merge: true });
    }
    if (index + 400 >= toWrite.length) {
      batch.set(
        db.collection("catalogMeta").doc("airtimeNetworks"),
        {
          activeNetworks,
          updatedAt: FieldValue.serverTimestamp(),
        },
        { merge: true },
      );
    }
    await batch.commit();
  }
  if (toWrite.length === 0) {
    await db.collection("catalogMeta").doc("airtimeNetworks").set({
      activeNetworks,
      updatedAt: FieldValue.serverTimestamp(),
    }, { merge: true });
  }
  return toWrite.length;
}

async function main() {
  assertProductionEnvironment();
  const { projectId, filePath } = readArguments(process.argv.slice(2));
  const items = readCatalogFile(path.resolve(filePath));

  initializeApp({
    credential: applicationDefault(),
    projectId,
  });
  const db = getFirestore();
  const references = items.map(({ id }) => db.collection("catalog").doc(id));
  const snapshots = await readSnapshots(db, references);
  const changes = makeChanges(items, references, snapshots);
  printDiff(projectId, changes);
  await confirmProjectId(projectId);

  const written = await applyChanges(db, changes);
  console.log(`Applied ${written} catalog change(s) to project ${projectId}.`);
}

if (require.main === module) {
  main().catch((error) => {
    console.error("Production catalog seed failed.", error);
    process.exitCode = 1;
  });
}

module.exports = {
  assertProductionEnvironment,
  catalogDocumentId,
  readCatalogFile,
  readArguments,
  activeAirtimeNetworks,
  validateCatalogItems,
};
