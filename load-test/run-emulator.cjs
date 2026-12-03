"use strict";

const { spawnSync } = require("node:child_process");
const { existsSync, unlinkSync, writeFileSync } = require("node:fs");
const path = require("node:path");

const root = path.resolve(__dirname, "..");
const functionsDirectory = path.join(root, "functions");
const secretOverridePath = path.join(functionsDirectory, ".secret.local");
const allowedScripts = new Set([
  "read-load.js",
  "money-load.js",
  "paystack-webhook.js",
]);

function parseArgs(args) {
  const scriptIndex = args.indexOf("--script");
  const usersIndex = args.indexOf("--users");
  if (
    scriptIndex < 0 ||
    args.filter((argument) => argument === "--script").length !== 1 ||
    args.filter((argument) => argument === "--users").length > 1 ||
    (usersIndex >= 0 && usersIndex + 1 >= args.length)
  ) {
    throw new Error(
      "Usage: npm run load-test:emulator -- --script <read-load.js|money-load.js|paystack-webhook.js> [--users N]",
    );
  }
  const script = args[scriptIndex + 1];
  let users = usersIndex >= 0 ? args[usersIndex + 1] : undefined;
  const valueIndices = new Set([
    scriptIndex + 1,
    ...(usersIndex >= 0 ? [usersIndex + 1] : []),
  ]);
  if (
    args.length !== valueIndices.size + 1 + (usersIndex >= 0 ? 1 : 0) ||
    args.some((argument, index) =>
      !valueIndices.has(index) && !["--script", "--users"].includes(argument)
    )
  ) {
    throw new Error(
      "Usage: npm run load-test:emulator -- --script <read-load.js|money-load.js|paystack-webhook.js> [--users N]",
    );
  }
  if (!allowedScripts.has(script)) {
    throw new Error("Choose a supported script with --script.");
  }
  if (users === undefined) {
    users = script === "read-load.js" ? "10" : script === "money-load.js" ? "10" : "1";
  }
  if (!/^[1-9]\d*$/.test(users) || Number(users) > 10) {
    throw new Error("Local emulator runs support between 1 and 10 users.");
  }
  if (script === "read-load.js" && Number(users) < 10) {
    throw new Error("The local read smoke test needs 10 users.");
  }
  if (script === "money-load.js" && Number(users) < 2) {
    throw new Error("The local money smoke test needs at least two users.");
  }
  return { script, users };
}

function run() {
  const { script, users } = parseArgs(process.argv.slice(2));
  if (existsSync(secretOverridePath)) {
    throw new Error(
      "Refusing to overwrite functions/.secret.local. Preserve your local overrides and retry.",
    );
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

  writeFileSync(secretOverridePath, emulatorSecrets, {
    mode: 0o600,
    flag: "wx",
  });
  try {
    const command = process.platform === "win32" ? "firebase.cmd" : "firebase";
    const innerCommand =
      `node load-test/provision-and-run.mjs --local-emulator --users ${users}`;
    const result = spawnSync(
      command,
      [
        "emulators:exec",
        "--project",
        "demo-hsk-data",
        "--config",
        "firebase.json",
        "--only",
        "auth,firestore,functions",
        process.platform === "win32"
          ? `"${innerCommand}"`
          : innerCommand,
      ],
      {
        cwd: root,
        env: {
          ...process.env,
          APP_ENV: "staging",
          WALLET_PROVIDER: "mock",
          VTPASS_BASE_URL: "https://sandbox.vtpass.com/api",
          FUNCTIONS_REGION: "us-central1",
          LOAD_TEST_SCRIPT: script,
          PAYSTACK_WEBHOOK_SIGNING_SECRET: "emulator-webhook-signing-secret",
          GCLOUD_PROJECT: "demo-hsk-data",
          FIREBASE_AUTH_EMULATOR_HOST: "127.0.0.1:9099",
          FIRESTORE_EMULATOR_HOST: "127.0.0.1:8080",
          FUNCTIONS_EMULATOR_HOST: "127.0.0.1:5001",
        },
        stdio: "inherit",
        shell: process.platform === "win32",
      },
    );
    if (result.error) {
      throw new Error("Could not start Firebase Emulator Suite.");
    }
    if (result.signal) {
      throw new Error(`Firebase Emulator Suite stopped by ${result.signal}.`);
    }
    process.exitCode = result.status ?? 1;
  } finally {
    unlinkSync(secretOverridePath);
  }
}

try {
  run();
} catch (error) {
  console.error(error instanceof Error ? error.message : "Local load test failed.");
  process.exitCode = 1;
}
