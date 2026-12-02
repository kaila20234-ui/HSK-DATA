import {
  type DocumentSnapshot,
  type Firestore,
  type Transaction,
} from "firebase-admin/firestore";
import { HttpsError } from "firebase-functions/v2/https";

export interface WalletTotals {
  totalInKobo: number;
  totalOutKobo: number;
}

interface LedgerEntrySnapshot {
  get(field: string): unknown;
}

export async function readWalletTotals(
  db: Firestore,
  transaction: Transaction,
  uid: string,
  wallet: DocumentSnapshot,
): Promise<WalletTotals> {
  const totalInKobo = wallet.get("totalInKobo");
  const totalOutKobo = wallet.get("totalOutKobo");
  if (totalInKobo === undefined || totalOutKobo === undefined) {
    const ledger = await transaction.get(
      db.collection("ledgerEntries").where("uid", "==", uid),
    );
    return sumLedgerEntries(ledger.docs);
  }
  if (!isNonNegativeSafeInteger(totalInKobo) ||
      !isNonNegativeSafeInteger(totalOutKobo)) {
    throw new HttpsError(
      "data-loss",
      "The wallet totals are invalid. Please contact support.",
    );
  }
  return { totalInKobo, totalOutKobo };
}

export function sumLedgerEntries(
  entries: Iterable<LedgerEntrySnapshot>,
): WalletTotals {
  let totalInKobo = 0;
  let totalOutKobo = 0;
  for (const entry of entries) {
    const amountKobo = entry.get("amountKobo");
    if (
      !isNonNegativeSafeInteger(amountKobo) ||
      amountKobo === 0
    ) {
      throw new HttpsError(
        "data-loss",
        "A wallet ledger entry is invalid. Please contact support.",
      );
    }
    if (entry.get("type") === "credit") {
      totalInKobo += amountKobo;
    } else if (entry.get("type") === "debit") {
      totalOutKobo += amountKobo;
    } else {
      throw new HttpsError(
        "data-loss",
        "A wallet ledger entry is invalid. Please contact support.",
      );
    }
    if (
      !Number.isSafeInteger(totalInKobo) ||
      !Number.isSafeInteger(totalOutKobo)
    ) {
      throw new HttpsError(
        "data-loss",
        "The wallet totals exceed supported limits. Please contact support.",
      );
    }
  }
  return { totalInKobo, totalOutKobo };
}

export function incrementWalletTotals(
  totals: WalletTotals,
  type: "credit" | "debit",
  amountKobo: number,
): WalletTotals {
  if (
    !isNonNegativeSafeInteger(amountKobo) ||
    amountKobo === 0
  ) {
    throw new HttpsError("data-loss", "Wallet ledger amount is invalid.");
  }
  const updated = {
    totalInKobo: totals.totalInKobo + (type === "credit" ? amountKobo : 0),
    totalOutKobo: totals.totalOutKobo + (type === "debit" ? amountKobo : 0),
  };
  if (
    !Number.isSafeInteger(updated.totalInKobo) ||
    !Number.isSafeInteger(updated.totalOutKobo)
  ) {
    throw new HttpsError("data-loss", "Wallet totals exceed supported limits.");
  }
  return updated;
}

function isNonNegativeSafeInteger(value: unknown): value is number {
  return typeof value === "number" &&
    Number.isSafeInteger(value) &&
    value >= 0;
}
