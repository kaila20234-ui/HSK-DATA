import { createHash } from "node:crypto";
import { HttpsError } from "firebase-functions/v2/https";

export const resolveAccountProfilePhone = (
  uid: string,
  tokenPhoneNumber: unknown,
  functionsEmulator: string | undefined,
): string => {
  if (typeof tokenPhoneNumber === "string") return tokenPhoneNumber;

  // DEV ONLY, emulator only.
  if (functionsEmulator === "true") {
    const hash = createHash("sha256").update(uid).digest("hex");
    const suffix = (Number.parseInt(hash.slice(0, 12), 16) % 10_000_000)
      .toString()
      .padStart(7, "0");
    return `+2340000${suffix}`;
  }

  throw new HttpsError(
    "unauthenticated",
    "Verify your phone number before creating an account.",
  );
};
