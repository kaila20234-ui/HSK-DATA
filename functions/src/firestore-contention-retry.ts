import {
  type Firestore,
  type Transaction,
} from "firebase-admin/firestore";

export async function runWithContentionRetry<T>(
  db: Firestore,
  updateFunction: (transaction: Transaction) => Promise<T>,
  options: {
    maxAttempts?: number;
    baseDelayMs?: number;
    maxDelayMs?: number;
    random?: () => number;
    sleep?: (milliseconds: number) => Promise<void>;
  } = {},
): Promise<T> {
  const maxAttempts = options.maxAttempts ?? 4;
  const baseDelayMs = options.baseDelayMs ?? 20;
  const maxDelayMs = options.maxDelayMs ?? 250;
  const random = options.random ?? Math.random;
  const sleep = options.sleep ??
    ((milliseconds) =>
      new Promise<void>((resolve) => setTimeout(resolve, milliseconds)));

  for (let attempt = 1; ; attempt += 1) {
    try {
      return await db.runTransaction(updateFunction);
    } catch (error) {
      if (!isTransactionContention(error) || attempt >= maxAttempts) {
        throw error;
      }
      const delayCeiling = Math.min(
        maxDelayMs,
        baseDelayMs * 2 ** (attempt - 1),
      );
      await sleep(Math.floor(random() * delayCeiling));
    }
  }
}

function isTransactionContention(error: unknown): boolean {
  if (typeof error !== "object" || error === null) return false;
  const code = "code" in error ? error.code : undefined;
  const details = "details" in error ? error.details : undefined;
  if (code === 10) return true;
  return (
    (code === "ABORTED" || code === "aborted") &&
    typeof details === "string" &&
    /contention|lock timeout/i.test(details)
  );
}
