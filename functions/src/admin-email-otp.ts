import { createHmac, timingSafeEqual } from "node:crypto";
import { HttpsError } from "firebase-functions/v2/https";

export function normalizeAdminEmail(value: unknown): string {
  if (
    typeof value !== "string" ||
    value.trim() !== value ||
    value.length > 254 ||
    !/^[^\s@]+@[^\s@]+\.[^\s@]{2,}$/.test(value)
  ) {
    throw new HttpsError("invalid-argument", "Email address is invalid.");
  }
  return value.toLowerCase();
}

export function validateAdminOtp(value: unknown): string {
  if (typeof value !== "string" || !/^\d{6}$/.test(value)) {
    throw new HttpsError("invalid-argument", "Verification code is invalid.");
  }
  return value;
}

export function hashAdminOtp(
  email: string,
  otp: string,
  secret: string,
): string {
  if (secret.length < 32) {
    throw new HttpsError(
      "failed-precondition",
      "Email verification is not configured.",
    );
  }
  return createHmac("sha256", secret)
    .update(`${email}\n${otp}`)
    .digest("hex");
}

export function matchesAdminOtp(
  email: string,
  otp: string,
  secret: string,
  storedHash: unknown,
): boolean {
  if (typeof storedHash !== "string" || !/^[a-f0-9]{64}$/.test(storedHash)) {
    return false;
  }
  const expectedHash = Buffer.from(hashAdminOtp(email, otp, secret), "hex");
  const actualHash = Buffer.from(storedHash, "hex");
  return (
    expectedHash.length === actualHash.length &&
    timingSafeEqual(expectedHash, actualHash)
  );
}
