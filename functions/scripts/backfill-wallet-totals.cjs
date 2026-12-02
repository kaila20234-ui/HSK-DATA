"use strict";

const { initializeApp, applicationDefault } = require("firebase-admin/app");
const {
  FieldPath,
  FieldValue,
  getFirestore,
} = require("firebase-admin/firestore");

const statePath = ["migrationState", "walletTotalsBackfill"];
const usage =
  "Usage: backfill-wallet-totals --project <project-id> " +
  "[--apply] [--confirm-production] [--page-size <1-400>]";

function readArguments(args) {
  let projectId;
  let pageSize = 100;
  let apply = false;
  let confirmProduction = false;

  for (let index = 0; index < args.length; index += 1) {
    const argument = args[index];
    if (argument === "--apply" && !apply) {
      apply = true;
      continue;
    }
    if (argument === "--confirm-production" && !confirmProduction) {
      confirmProduction = true;
      continue;
    }
    if (!["--project", "--page-size"].includes(argument)) {
      throw new Error(usage);
    }
    const value = args[index + 1];
    if (typeof value !== "string" || value.length === 0 || value.startsWith("--")) {
      throw new Error(usage);
    }
    if (argument === "--project") {
      if (projectId !== undefined) throw new Error(usage);
      projectId = value;
    } else {
      const parsed = Number(value);
      if (!Number.isSafeInteger(parsed) || parsed < 1 || parsed > 400) {
        throw new Error(usage);
      }
      pageSize = parsed;
    }
    index += 1;
  }

  if (
    typeof projectId !== "string" ||
    !/^[a-z][a-z0-9-]{4,28}[a-z0-9]$/.test(projectId)
  ) {
    throw new Error(usage);
  }
  return { projectId, pageSize, apply, confirmProduction };
}

function assertWriteSafety(options, environment = process.env) {
  const emulatorHost = environment.FIRESTORE_EMULATOR_HOST;
  const usesLocalEmulator =
    typeof emulatorHost === "string" &&
    /^(127\.0\.0\.1|localhost|\[::1\]):\d+$/.test(emulatorHost);
  if (
    options.apply &&
    !usesLocalEmulator &&
    !options.confirmProduction
  ) {
    throw new Error(
      "Real-project writes require --confirm-production. No data was changed.",
    );
  }
}

function sumLedgerEntries(entries) {
  let totalInKobo = 0;
  let totalOutKobo = 0;
  for (const entry of entries) {
    const { type, amountKobo } = entry;
    if (
      !["credit", "debit"].includes(type) ||
      typeof amountKobo !== "number" ||
      !Number.isSafeInteger(amountKobo) ||
      amountKobo <= 0
    ) {
      throw new Error("Invalid wallet ledger entry; backfill stopped.");
    }
    if (type === "credit") totalInKobo += amountKobo;
    else totalOutKobo += amountKobo;
    if (!Number.isSafeInteger(totalInKobo) || !Number.isSafeInteger(totalOutKobo)) {
      throw new Error("Wallet ledger totals exceed supported limits.");
    }
  }
  return { totalInKobo, totalOutKobo };
}

async function loadWalletTotals(db, uid) {
  const ledger = await db
    .collection("ledgerEntries")
    .where("uid", "==", uid)
    .get();
  return sumLedgerEntries(ledger.docs.map((snapshot) => snapshot.data()));
}

async function mapWithConcurrency(items, concurrency, callback) {
  const results = new Array(items.length);
  let nextIndex = 0;
  const workers = Array.from(
    { length: Math.min(concurrency, items.length) },
    async () => {
      while (nextIndex < items.length) {
        const index = nextIndex;
        nextIndex += 1;
        results[index] = await callback(items[index]);
      }
    },
  );
  await Promise.all(workers);
  return results;
}

async function runBackfill(db, options, report = () => {}) {
  const [stateCollection, stateId] = statePath;
  const stateRef = db.collection(stateCollection).doc(stateId);
  const stateSnapshot = await stateRef.get();
  const state = stateSnapshot.exists ? stateSnapshot.data() : {};
  if (state.status === "completed") {
    return { wallets: 0, pages: 0, resumedAfter: state.lastWalletId ?? null };
  }

  let cursor = typeof state.lastWalletId === "string"
    ? state.lastWalletId
    : null;
  let wallets = 0;
  let pages = 0;

  while (true) {
    let query = db.collection("wallets")
      .orderBy(FieldPath.documentId())
      .limit(options.pageSize);
    if (cursor !== null) query = query.startAfter(cursor);
    const page = await query.get();
    if (page.empty) {
      if (options.apply) {
        await stateRef.set({
          status: "completed",
          lastWalletId: cursor,
          updatedAt: FieldValue.serverTimestamp(),
        }, { merge: true });
      }
      break;
    }

    const updates = await mapWithConcurrency(page.docs, 10, async (wallet) => ({
      reference: wallet.ref,
      totals: await loadWalletTotals(db, wallet.id),
    }));
    wallets += updates.length;
    pages += 1;
    cursor = page.docs[page.docs.length - 1].id;
    report({ page: pages, wallets: updates.length, lastWalletId: cursor });

    if (options.apply) {
      const batch = db.batch();
      for (const update of updates) {
        batch.update(update.reference, update.totals);
      }
      batch.set(stateRef, {
        status: page.size < options.pageSize ? "completed" : "in_progress",
        lastWalletId: cursor,
        updatedAt: FieldValue.serverTimestamp(),
      }, { merge: true });
      await batch.commit();
    }
    if (page.size < options.pageSize) break;
  }

  return { wallets, pages, resumedAfter: state.lastWalletId ?? null };
}

async function main() {
  const options = readArguments(process.argv.slice(2));
  assertWriteSafety(options);
  initializeApp({
    credential: applicationDefault(),
    projectId: options.projectId,
  });
  const db = getFirestore();
  const result = await runBackfill(db, options, (progress) => {
    console.log(JSON.stringify({ mode: options.apply ? "apply" : "dry-run", ...progress }));
  });
  console.log(JSON.stringify({
    mode: options.apply ? "apply" : "dry-run",
    ...result,
  }));
}

if (require.main === module) {
  main().catch((error) => {
    console.error("Wallet totals backfill failed.", error);
    process.exitCode = 1;
  });
}

module.exports = {
  assertWriteSafety,
  readArguments,
  runBackfill,
  sumLedgerEntries,
};
