import { HttpsError } from "firebase-functions/v2/https";

export function isFunctionsEmulatorRuntime(
  functionsEmulator: string | undefined = process.env.FUNCTIONS_EMULATOR,
  cloudRunService: string | undefined = process.env.K_SERVICE,
  firebaseDebugMode: string | undefined = process.env.FIREBASE_DEBUG_MODE,
): boolean {
  // The Functions emulator also sets K_SERVICE; its debug marker distinguishes it.
  return functionsEmulator === "true" &&
    (cloudRunService === undefined || firebaseDebugMode === "true");
}

export function shouldEnforceAppCheck(
  functionsEmulator: string | undefined = process.env.FUNCTIONS_EMULATOR,
  cloudRunService: string | undefined = process.env.K_SERVICE,
  firebaseDebugMode: string | undefined = process.env.FIREBASE_DEBUG_MODE,
): boolean {
  return cloudRunService !== undefined ||
    !isFunctionsEmulatorRuntime(
      functionsEmulator,
      cloudRunService,
      firebaseDebugMode,
    );
}

export function requireFunctionsEmulator(
  functionsEmulator: string | undefined,
  message: string,
  cloudRunService: string | undefined = process.env.K_SERVICE,
  firebaseDebugMode: string | undefined = process.env.FIREBASE_DEBUG_MODE,
): void {
  if (
    !isFunctionsEmulatorRuntime(
      functionsEmulator,
      cloudRunService,
      firebaseDebugMode,
    )
  ) {
    throw new HttpsError("failed-precondition", message);
  }
}
