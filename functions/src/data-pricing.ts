import { HttpsError } from "firebase-functions/v2/https";

export function validateDataPrice(value: unknown, label: string): number {
  if (
    typeof value !== "number" ||
    !Number.isSafeInteger(value) ||
    value <= 0
  ) {
    throw new HttpsError(
      "invalid-argument",
      `${label} must be a positive whole number of kobo.`,
    );
  }
  return value;
}

export function validateSpecialDataPrice(
  value: unknown,
  regularPriceKobo: number,
): number | null {
  if (value === null) return null;
  const specialPriceKobo = validateDataPrice(value, "Special price");
  if (specialPriceKobo > regularPriceKobo) {
    throw new HttpsError(
      "invalid-argument",
      "Special price cannot be greater than the regular price.",
    );
  }
  return specialPriceKobo;
}

export function effectiveDataPrice(
  item: Record<string, unknown>,
  isSpecialAccount: boolean,
): { priceKobo: number; specialPriceApplied: boolean } {
  const regularPriceKobo = item.priceKobo;
  if (
    typeof regularPriceKobo !== "number" ||
    !Number.isSafeInteger(regularPriceKobo) ||
    regularPriceKobo <= 0
  ) {
    throw new HttpsError("data-loss", "The catalog price is invalid.");
  }

  if (!isSpecialAccount || item.specialPriceKobo == null) {
    return { priceKobo: regularPriceKobo, specialPriceApplied: false };
  }

  const specialPriceKobo = item.specialPriceKobo;
  if (
    typeof specialPriceKobo !== "number" ||
    !Number.isSafeInteger(specialPriceKobo) ||
    specialPriceKobo <= 0 ||
    specialPriceKobo > regularPriceKobo
  ) {
    throw new HttpsError("data-loss", "The special catalog price is invalid.");
  }

  return { priceKobo: specialPriceKobo, specialPriceApplied: true };
}

export function readSpecialAccountStatus(value: unknown): boolean {
  if (value === undefined || value === false) return false;
  if (value === true) return true;
  throw new HttpsError("data-loss", "The account status is invalid.");
}
