import { HttpsError } from "firebase-functions/v2/https";

export function isFunctionsEmulatorRuntime(
  functionsEmulator: string | undefined = process.env.FUNCTIONS_EMULATOR,
  cloudRunService: string | undefined = process.env.K_SERVICE,
  firebaseDebugMode: string | undefined = process.env.FIREBASE_DEBUG_MODE,
  firestoreEmulatorHost: string | undefined =
    process.env.FIRESTORE_EMULATOR_HOST,
): boolean {
  // The Functions emulator also sets K_SERVICE; its debug marker distinguishes it.
  return functionsEmulator === "true" &&
    typeof firestoreEmulatorHost === "string" &&
    firestoreEmulatorHost.length > 0 &&
    (cloudRunService === undefined || firebaseDebugMode === "true");
}

export function shouldEnforceAppCheck(
  functionsEmulator: string | undefined = process.env.FUNCTIONS_EMULATOR,
  cloudRunService: string | undefined = process.env.K_SERVICE,
  firebaseDebugMode: string | undefined = process.env.FIREBASE_DEBUG_MODE,
  firestoreEmulatorHost: string | undefined =
    process.env.FIRESTORE_EMULATOR_HOST,
): boolean {
  return cloudRunService !== undefined ||
    !isFunctionsEmulatorRuntime(
      functionsEmulator,
      cloudRunService,
      firebaseDebugMode,
      firestoreEmulatorHost,
    );
}

export function requireFunctionsEmulator(
  isEmulatorRuntime: boolean,
  message: string,
): void {
  if (!isEmulatorRuntime) {
    throw new HttpsError("failed-precondition", message);
  }
}
