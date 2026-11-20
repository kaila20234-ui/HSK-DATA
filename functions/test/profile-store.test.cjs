const assert = require("node:assert/strict");
const { test } = require("node:test");
const {
  getProfileData,
  updateProfileData,
} = require("../lib/profile-store.js");

test("updateProfile stores fullName and getProfile returns it", async () => {
  const users = new Map();
  const auditEvents = [];
  const store = {
    async get(uid) {
      return users.get(uid);
    },
    async merge(uid, profile, audit) {
      users.set(uid, { ...users.get(uid), ...profile });
      auditEvents.push(audit);
    },
  };

  const saved = await updateProfileData(store, "user-123", null, {
    fullName: "  Ada Lovelace ",
    email: "",
    dateOfBirth: "",
    gender: "",
    address: "",
  });
  const loaded = await getProfileData(store, "user-123", null);

  assert.equal(users.get("user-123").fullName, "Ada Lovelace");
  assert.equal(saved.fullName, "Ada Lovelace");
  assert.equal(loaded.fullName, "Ada Lovelace");
  assert.deepEqual(auditEvents, [
    { event: "profile_changed", result: "success" },
  ]);
});
