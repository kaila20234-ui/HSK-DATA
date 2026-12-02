export type WalletTransactionService =
  | "airtime"
  | "data"
  | "electricity"
  | "tv"
  | "transfer"
  | "wallet_funding";

export type WalletTransactionStatus =
  | "pending"
  | "processing"
  | "success"
  | "failed"
  | "reversed"
  | "needs_review";

export interface WalletRecord {
  balanceKobo: number;
  totalInKobo?: number;
  totalOutKobo?: number;
  currency: "NGN";
  updatedAt: unknown;
}

export interface LedgerEntryRecord {
  uid: string;
  type: "credit" | "debit";
  amountKobo: number;
  balanceAfterKobo: number;
  transactionId: string;
  reason: string;
  createdAt: unknown;
}

export interface WalletTransactionRecord {
  uid: string;
  service: WalletTransactionService;
  status: WalletTransactionStatus;
  amountKobo: number;
  feeKobo: number;
  details: Record<string, unknown>;
  idempotencyKey: string;
  providerRequestId?: string | null;
  providerReference: string | null;
  providerToken?: string | null;
  providerUnits?: string | null;
  failureReason: string | null;
  createdAt: unknown;
  updatedAt: unknown;
}

export interface IdempotencyRecord {
  uid: string;
  idempotencyKey: string;
  transactionId: string;
  createdAt: unknown;
  requestHash?: string;
}

export interface CatalogItemRecord {
  network: string | null;
  service: Exclude<WalletTransactionService, "transfer" | "wallet_funding">;
  planCode: string;
  name: string;
  validity: string;
  priceKobo: number;
  active: boolean;
}

export function isNonNegativeKobo(value: unknown): value is number {
  return (
    typeof value === "number" &&
    Number.isSafeInteger(value) &&
    value >= 0
  );
}
