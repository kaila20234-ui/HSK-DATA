"use strict";

const { spawnSync } = require("node:child_process");
const {
  existsSync,
  readFileSync,
  unlinkSync,
  writeFileSync,
} = require("node:fs");
const path = require("node:path");

const functionsDirectory = path.resolve(__dirname, "..");
const secretOverridePath = path.join(functionsDirectory, ".secret.local");
const paramsFilePath = path.join(functionsDirectory, ".env.local");
if (existsSync(secretOverridePath)) {
  console.error(
    "Refusing emulator tests because functions/.secret.local already exists. " +
    "Preserve your local overrides, move that file yourself, and retry.",
  );
  process.exit(1);
}

let createdParamsFile = false;
if (existsSync(paramsFilePath)) {
  const paramsFile = readFileSync(paramsFilePath, "utf8");
  if (
    !/^FUNCTIONS_REGION\s*=\s*\S+\s*$/m.test(paramsFile) ||
    !/^APP_ENV\s*=\s*staging\s*$/m.test(paramsFile)
  ) {
    console.error(
      "Refusing emulator tests because functions/.env.local must set " +
      "FUNCTIONS_REGION and APP_ENV=staging. Preserve your local settings and correct them before retrying.",
    );
    process.exit(1);
  }
} else {
  writeFileSync(
    paramsFilePath,
    "APP_ENV=staging\nFUNCTIONS_REGION=us-central1\n",
    {
      mode: 0o600,
      flag: "wx",
    },
  );
  createdParamsFile = true;
}

const emulatorSecrets = [
  "PAYSTACK_SECRET_KEY=sk_test_emulator_only",
  "PAYSTACK_WEBHOOK_SIGNING_SECRET=emulator-webhook-signing-secret",
  "VTPASS_API_KEY=emulator-vtpass-api-key",
  "VTPASS_SECRET_KEY=emulator-vtpass-secret-key",
  "VTPASS_PUBLIC_KEY=emulator-vtpass-public-key",
  "ADMIN_OTP_HASH_SECRET=local-emulator-only-admin-otp-hash-secret-32",
  "ADMIN_SMTP_HOST=localhost",
  "ADMIN_SMTP_PORT=2525",
  "ADMIN_SMTP_USER=emulator-user",
  "ADMIN_SMTP_PASSWORD=emulator-password",
  "ADMIN_SMTP_FROM=emulator@example.test",
].join("\n") + "\n";

let createdSecretFile = false;
try {
  writeFileSync(secretOverridePath, emulatorSecrets, {
    mode: 0o600,
    flag: "wx",
  });
  createdSecretFile = true;
  const command = process.platform === "win32" ? "firebase.cmd" : "firebase";
  const result = spawnSync(
    command,
    [
      "emulators:exec",
      "--project",
      "demo-hsk-data",
      "--config",
      "../firebase.json",
      "--only",
      "auth,firestore,storage,functions",
      process.platform === "win32"
        ? '"node scripts/run-emulator-tests.cjs"'
        : "node scripts/run-emulator-tests.cjs",
    ],
    {
      cwd: functionsDirectory,
      env: {
        ...process.env,
        APP_ENV: "staging",
        WALLET_PROVIDER: "mock",
        VTPASS_BASE_URL: "https://sandbox.vtpass.com/api",
        FUNCTIONS_REGION: "us-central1",
      },
      stdio: "inherit",
      shell: process.platform === "win32",
    },
  );
  if (result.error) {
    console.error("Could not start Firebase Emulator Suite.");
    process.exitCode = 1;
  } else if (result.signal) {
    console.error(`Firebase Emulator Suite stopped by ${result.signal}.`);
    process.exitCode = 1;
  } else {
    process.exitCode = result.status ?? 1;
  }
} finally {
  if (createdSecretFile) unlinkSync(secretOverridePath);
  if (createdParamsFile) unlinkSync(paramsFilePath);
}
