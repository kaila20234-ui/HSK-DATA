"use strict";

const assert = require("node:assert/strict");
const { test } = require("node:test");
const { parseArguments } = require("../scripts/seed-catalog-staging.cjs");

test("requires explicit staging project, catalog file and confirmation", () => {
  assert.deepEqual(
    parseArguments([
      "--project",
      "staging-project-123",
      "--file",
      "..\\catalog.staging.json",
      "--confirm-staging",
    ]),
    {
      projectId: "staging-project-123",
      filePath: "..\\catalog.staging.json",
    },
  );
  assert.throws(() =>
    parseArguments(["--project", "production-project-123", "--file", "catalog.json"]),
  );
});
