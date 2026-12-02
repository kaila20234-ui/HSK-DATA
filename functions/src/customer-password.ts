import {
  randomBytes,
  scryptSync,
  timingSafeEqual,
} from "node:crypto";
import { HttpsError } from "firebase-functions/v2/https";

const passwordMinLength = 10;
const passwordMaxLength = 128;
const passwordHashLength = 64;

export const customerSignInPinLimits = {
  failedAttempts: 5,
  lockoutMs: 15 * 60 * 1000,
} as const;

export interface CustomerPasswordRecord {
  version?: unknown;
  salt?: unknown;
  hash?: unknown;
  failedAttempts?: unknown;
  lockedUntilMs?: unknown;
}

export function validateCustomerPin(value: unknown): string {
  if (typeof value !== "string" || !/^\d{6}$/.test(value)) {
    throw new HttpsError("invalid-argument", "Enter a 6-digit PIN.");
  }
  return value;
}

export function normalizeCustomerPhone(value: unknown): string {
  if (
    typeof value !== "string" ||
    value.trim() !== value ||
    !/^\+[1-9]\d{7,14}$/.test(value)
  ) {
    throw new HttpsError(
      "invalid-argument",
      "Enter a valid phone number with country code.",
    );
  }
  return value;
}

export function validateCustomerPassword(value: unknown): string {
  if (
    typeof value !== "string" ||
    value.length < passwordMinLength ||
    value.length > passwordMaxLength ||
    value.trim() !== value ||
    !/[A-Za-z]/.test(value) ||
    !/\d/.test(value)
  ) {
    throw new HttpsError(
      "invalid-argument",
      "Use a password of 10–128 characters with at least one letter and one number.",
    );
  }
  return value;
}

export function makeCustomerPasswordRecord(password: string) {
  const salt = randomBytes(16).toString("base64url");
  const hash = scryptSync(password, salt, passwordHashLength).toString("hex");
  return {
    version: "scrypt-v1",
    salt,
    hash,
    failedAttempts: 0,
    lockedUntilMs: null,
  };
}

export function verifyCustomerPassword(
  password: string,
  record: CustomerPasswordRecord,
): boolean {
  if (
    record.version !== "scrypt-v1" ||
    typeof record.salt !== "string" ||
    typeof record.hash !== "string" ||
    !/^[a-f0-9]{128}$/.test(record.hash)
  ) {
    return false;
  }
  const expected = Buffer.from(record.hash, "hex");
  const actual = scryptSync(password, record.salt, passwordHashLength);
  return timingSafeEqual(expected, actual);
}
