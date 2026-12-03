"use strict";

const { spawnSync } = require("node:child_process");
const { readdirSync } = require("node:fs");
const path = require("node:path");

const testDirectory = path.join(__dirname, "../test");
const testFiles = readdirSync(testDirectory)
  .filter((name) => name.endsWith(".test.cjs"))
  .map((name) => path.join(testDirectory, name));
const result = spawnSync(
  process.execPath,
  ["--test", "--test-concurrency=1", ...testFiles],
  {
    stdio: "inherit",
    cwd: path.join(__dirname, ".."),
    env: {
      ...process.env,
      RUN_WALLET_EMULATOR_TESTS: "true",
    },
  },
);

if (result.error) {
  console.error("Could not start the complete emulator test suite.");
  process.exitCode = 1;
} else if (result.signal) {
  console.error(`Emulator test process stopped by ${result.signal}.`);
  process.exitCode = 1;
} else {
  process.exitCode = result.status ?? 1;
}
