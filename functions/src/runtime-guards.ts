import { HttpsError } from "firebase-functions/v2/https";

export function requireFunctionsEmulator(
  functionsEmulator: string | undefined,
  message: string,
): void {
  if (functionsEmulator !== "true") {
    throw new HttpsError("failed-precondition", message);
  }
}
