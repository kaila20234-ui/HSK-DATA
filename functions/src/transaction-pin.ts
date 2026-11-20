import {
  createHash,
  randomBytes,
  scryptSync,
  timingSafeEqual,
} from "node:crypto";
import { HttpsError } from "firebase-functions/v2/https";

const pinAttemptsBeforeLock = 5;
const pinLockDurationMs = 15 * 60 * 1000;
const scryptKeyLength = 64;

interface TransactionPinRecord {
  version?: unknown;
  salt?: unknown;
  hash?: unknown;
}

interface PinUserRecord {
  transactionPin?: TransactionPinRecord;
  transactionPinFailedAttempts?: unknown;
  transactionPinLockedUntil?: unknown;
}

export interface TransactionPinTransaction {
  get(uid: string): Promise<PinUserRecord | undefined>;
  merge(uid: string, values: Record<string, unknown>): void;
  audit(event: "pin_changed" | "pin_lockout", result: string): void;
}

export interface TransactionPinStore {
  runTransaction<T>(
    action: (transaction: TransactionPinTransaction) => Promise<T>,
  ): Promise<T>;
}

function makeScryptPinRecord(pin: string) {
  const salt = randomBytes(16).toString("base64url");
  const hash = scryptSync(pin, salt, scryptKeyLength).toString("hex");
  return { version: "scrypt-v1", salt, hash };
}

function verifyPinRecord(pin: string, record: TransactionPinRecord): boolean {
  if (typeof record.salt !== "string" || typeof record.hash !== "string") {
    return false;
  }

  let expectedHash: Buffer;
  let actualHash: Buffer;
  if (record.version === "scrypt-v1") {
    expectedHash = Buffer.from(record.hash, "hex");
    actualHash = scryptSync(pin, record.salt, scryptKeyLength);
  } else if (record.version === "v1" || record.version === undefined) {
    expectedHash = Buffer.from(record.hash, "hex");
    actualHash = createHash("sha256")
      .update(`${record.salt}:${pin}`)
      .digest();
  } else {
    return false;
  }

  return (
    expectedHash.length === actualHash.length &&
    timingSafeEqual(expectedHash, actualHash)
  );
}

function formatRemainingTime(milliseconds: number): string {
  const totalSeconds = Math.ceil(milliseconds / 1000);
  const minutes = Math.floor(totalSeconds / 60);
  const seconds = totalSeconds % 60;
  return minutes > 0
    ? `${minutes} minute${minutes === 1 ? "" : "s"} and ${seconds} second${seconds === 1 ? "" : "s"}`
    : `${seconds} second${seconds === 1 ? "" : "s"}`;
}

function lockedError(remainingMs: number): HttpsError {
  return new HttpsError(
    "resource-exhausted",
    `PIN locked. Try again in ${formatRemainingTime(remainingMs)}.`,
  );
}

export async function verifyTransactionPinData(
  store: TransactionPinStore,
  uid: string,
  pin: string,
  now: () => number = Date.now,
): Promise<{ valid: boolean }> {
  if (!/^\d{4}$/.test(pin)) {
    throw new HttpsError(
      "invalid-argument",
      "PIN must be a four-digit number.",
    );
  }

  const outcome = await store.runTransaction(async (transaction) => {
    const user = await transaction.get(uid);
    const currentTime = now();
    const lockedUntil = user?.transactionPinLockedUntil;
    const lockedUntilMs =
      typeof lockedUntil === "number" ? lockedUntil : Number.NaN;
    if (Number.isFinite(lockedUntilMs) && lockedUntilMs > currentTime) {
      return { lockedForMs: lockedUntilMs - currentTime };
    }

    const lockExpired = Number.isFinite(lockedUntilMs);
    const pinRecord = user?.transactionPin;
    if (!pinRecord || !verifyPinRecord(pin, pinRecord)) {
      const failedAttempts = lockExpired
        ? 0
        : typeof user?.transactionPinFailedAttempts === "number"
          ? user.transactionPinFailedAttempts
          : 0;
      const nextAttempts = failedAttempts + 1;
      if (nextAttempts >= pinAttemptsBeforeLock) {
        transaction.merge(uid, {
          transactionPinFailedAttempts: nextAttempts,
          transactionPinLockedUntil: currentTime + pinLockDurationMs,
        });
        transaction.audit("pin_lockout", "verification");
        return { lockedForMs: pinLockDurationMs };
      }

      transaction.merge(uid, {
        transactionPinFailedAttempts: nextAttempts,
        transactionPinLockedUntil: null,
      });
      return { valid: false };
    }

    const resetState = {
      transactionPinFailedAttempts: 0,
      transactionPinLockedUntil: null,
    };
    if (pinRecord.version !== "scrypt-v1") {
      transaction.audit("pin_changed", "legacy_hash_upgraded");
    }
    if (pinRecord.version !== "scrypt-v1") {
      transaction.merge(uid, {
        transactionPin: {
          ...makeScryptPinRecord(pin),
        },
        ...resetState,
      });
    } else if (
      (typeof user?.transactionPinFailedAttempts === "number" &&
        user.transactionPinFailedAttempts !== 0) ||
      user?.transactionPinLockedUntil != null
    ) {
      transaction.merge(uid, resetState);
    }
    return { valid: true };
  });

  if ("lockedForMs" in outcome && typeof outcome.lockedForMs === "number") {
    throw lockedError(outcome.lockedForMs);
  }
  return { valid: outcome.valid };
}

export async function storeTransactionPinData(
  store: TransactionPinStore,
  uid: string,
  pin: string,
): Promise<void> {
  const transactionPin = makeTransactionPinRecord(pin);
  await store.runTransaction(async (transaction) => {
    const user = await transaction.get(uid);
    if (user?.transactionPin != null) {
      throw new HttpsError(
        "failed-precondition",
        "A transaction PIN already exists. Verify your current PIN to change it.",
      );
    }
    transaction.merge(uid, {
      transactionPin,
      transactionPinFailedAttempts: 0,
      transactionPinLockedUntil: null,
    });
    transaction.audit("pin_changed", "created");
  });
}

export async function changeTransactionPinData(
  store: TransactionPinStore,
  uid: string,
  currentPin: string,
  newPin: string,
  now: () => number = Date.now,
): Promise<{ valid: boolean }> {
  if (!/^\d{4}$/.test(currentPin) || !/^\d{4}$/.test(newPin)) {
    throw new HttpsError(
      "invalid-argument",
      "PIN must be a four-digit number.",
    );
  }

  const outcome = await store.runTransaction(async (transaction) => {
    const user = await transaction.get(uid);
    const currentTime = now();
    const lockedUntil =
      typeof user?.transactionPinLockedUntil === "number"
        ? user.transactionPinLockedUntil
        : Number.NaN;
    if (Number.isFinite(lockedUntil) && lockedUntil > currentTime) {
      return { lockedForMs: lockedUntil - currentTime };
    }

    const pinRecord = user?.transactionPin;
    if (!pinRecord) {
      throw new HttpsError(
        "failed-precondition",
        "Create a transaction PIN before changing it.",
      );
    }

    const lockExpired = Number.isFinite(lockedUntil);
    if (!verifyPinRecord(currentPin, pinRecord)) {
      const failedAttempts = lockExpired
        ? 0
        : typeof user.transactionPinFailedAttempts === "number"
          ? user.transactionPinFailedAttempts
          : 0;
      const nextAttempts = failedAttempts + 1;
      transaction.merge(uid, {
        transactionPinFailedAttempts: nextAttempts,
        transactionPinLockedUntil:
          nextAttempts >= pinAttemptsBeforeLock
            ? currentTime + pinLockDurationMs
            : null,
      });
      if (nextAttempts >= pinAttemptsBeforeLock) {
        transaction.audit("pin_lockout", "change_verification");
      }
      return nextAttempts >= pinAttemptsBeforeLock
        ? { lockedForMs: pinLockDurationMs }
        : { valid: false };
    }

    transaction.merge(uid, {
      transactionPin: {
        ...makeTransactionPinRecord(newPin),
      },
      transactionPinFailedAttempts: 0,
      transactionPinLockedUntil: null,
    });
    transaction.audit("pin_changed", "updated");
    return { valid: true };
  });

  if ("lockedForMs" in outcome && typeof outcome.lockedForMs === "number") {
    throw lockedError(outcome.lockedForMs);
  }
  return { valid: outcome.valid };
}

export async function hasTransactionPin(
  store: TransactionPinStore,
  uid: string,
): Promise<boolean> {
  return store.runTransaction(async (transaction) => {
    const user = await transaction.get(uid);
    return Boolean(
      user?.transactionPin &&
        typeof user.transactionPin.salt === "string" &&
        typeof user.transactionPin.hash === "string",
    );
  });
}

export function makeTransactionPinRecord(pin: string) {
  if (!/^\d{4}$/.test(pin)) {
    throw new HttpsError(
      "invalid-argument",
      "PIN must be a four-digit number.",
    );
  }
  return makeScryptPinRecord(pin);
}
