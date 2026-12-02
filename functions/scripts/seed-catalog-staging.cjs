"use strict";

const { applicationDefault, initializeApp } = require("firebase-admin/app");
const { FieldValue, getFirestore } = require("firebase-admin/firestore");
const { existsSync, readFileSync } = require("node:fs");
const path = require("node:path");
const {
  activeAirtimeNetworks,
  readCatalogFile,
} = require("./seed-catalog-production.cjs");
const { createInterface } = require("node:readline/promises");
const { stdin, stdout } = require("node:process");

function parseArguments(args) {
  let projectId;
  let filePath;
  let confirmStaging = false;
  for (let index = 0; index < args.length; index += 1) {
    const argument = args[index];
    if (argument === "--confirm-staging") {
      confirmStaging = true;
      continue;
    }
    if (!["--project", "--file"].includes(argument)) {
      throw new Error(
        "Usage: seed-catalog-staging --project <id> --file <catalog.json> --confirm-staging",
      );
    }
    const value = args[index + 1];
    if (!value || value.startsWith("--")) {
      throw new Error("A project ID and catalog file are required.");
    }
    if (argument === "--project") projectId = value;
    else filePath = value;
    index += 1;
  }
  if (
    !confirmStaging ||
    !/^[a-z][a-z0-9-]{4,28}[a-z0-9]$/.test(projectId ?? "") ||
    !filePath
  ) {
    throw new Error(
      "Usage: seed-catalog-staging --project <id> --file <catalog.json> --confirm-staging",
    );
  }
  return { projectId, filePath };
}

async function confirmProjectId(projectId) {
  if (!stdin.isTTY) {
    throw new Error("An interactive terminal is required to confirm staging writes.");
  }
  const prompt = createInterface({ input: stdin, output: stdout });
  let answer;
  try {
    answer = await prompt.question(
      `Type staging project id "${projectId}" to apply these catalog changes: `,
    );
  } finally {
    prompt.close();
  }
  if (answer !== projectId) {
    throw new Error("Project ID did not match; no catalog changes were written.");
  }
}

async function main() {
  if (process.env.FIRESTORE_EMULATOR_HOST) {
    throw new Error("Refusing to seed staging while a Firestore emulator is set.");
  }
  const { projectId, filePath } = parseArguments(process.argv.slice(2));
  const root = path.resolve(__dirname, "../..");
  const stagingOptions = JSON.parse(readFileSync(
    path.join(root, "firebase_options.staging.json"),
    "utf8",
  ));
  if (stagingOptions.FIREBASE_PROJECT_ID !== projectId) {
    throw new Error("Project ID does not match the local staging Firebase options.");
  }
  const productionOptionsPath = path.join(root, "firebase_options.production.json");
  if (existsSync(productionOptionsPath)) {
    const productionOptions = JSON.parse(readFileSync(productionOptionsPath, "utf8"));
    if (productionOptions.FIREBASE_PROJECT_ID === projectId) {
      throw new Error("The selected project is configured as production.");
    }
  }
  const items = readCatalogFile(path.resolve(process.cwd(), filePath));
  initializeApp({ credential: applicationDefault(), projectId });
  const db = getFirestore();
  await confirmProjectId(projectId);
  const references = items.map((item) =>
    db.collection("catalog").doc(item.id),
  );
  const snapshots = [];
  for (let offset = 0; offset < references.length; offset += 300) {
    snapshots.push(...await db.getAll(...references.slice(offset, offset + 300)));
  }
  for (let offset = 0; offset < items.length; offset += 400) {
    const batch = db.batch();
    for (let index = offset; index < Math.min(offset + 400, items.length); index += 1) {
      const item = items[index];
      const { id, ...data } = item;
      const document = {
        ...data,
        updatedAt: FieldValue.serverTimestamp(),
      };
      if (!snapshots[index].exists) {
        document.createdAt = FieldValue.serverTimestamp();
      }
      batch.set(references[index], document, { merge: true });
    }
    await batch.commit();
  }
  await db.collection("catalogMeta").doc("airtimeNetworks").set({
    activeNetworks: activeAirtimeNetworks(items),
    updatedAt: FieldValue.serverTimestamp(),
  }, { merge: true });
  console.log(`Seeded ${items.length} catalog item(s) to staging project ${projectId}.`);
}

if (require.main === module) {
  main().catch((error) => {
    console.error("Staging catalog seed failed.", error.message);
    process.exitCode = 1;
  });
}

module.exports = { parseArguments };
