const { applicationDefault, initializeApp } = require("firebase-admin/app");
const { getAuth } = require("firebase-admin/auth");

function readArguments(args) {
  const options = {};
  for (let index = 0; index < args.length; index += 1) {
    const argument = args[index];
    if (argument === "--confirm") {
      options.confirm = true;
      continue;
    }
    if (
      !["--project", "--uid", "--action"].includes(argument) ||
      typeof args[index + 1] !== "string"
    ) {
      throw new Error(
        "Usage: set-admin-claim --project <project-id> --uid <user-id> " +
        "--action <grant|revoke> --confirm",
      );
    }
    options[argument.slice(2)] = args[index + 1];
    index += 1;
  }
  if (
    typeof options.project !== "string" ||
    !/^[a-z][a-z0-9-]{4,28}[a-z0-9]$/.test(options.project) ||
    typeof options.uid !== "string" ||
    options.uid.length === 0 ||
    options.uid.length > 128 ||
    options.uid.includes("/") ||
    !["grant", "revoke"].includes(options.action) ||
    options.confirm !== true
  ) {
    throw new Error(
      "Provide a valid project, user ID, grant/revoke action, and --confirm.",
    );
  }
  return options;
}

async function main() {
  if (
    process.env.FIREBASE_AUTH_EMULATOR_HOST ||
    process.env.FIRESTORE_EMULATOR_HOST
  ) {
    throw new Error(
      "Refusing to change admin claims while Firebase emulator variables are set.",
    );
  }
  const { project, uid, action } = readArguments(process.argv.slice(2));
  initializeApp({
    credential: applicationDefault(),
    projectId: project,
  });
  const auth = getAuth();
  const user = await auth.getUser(uid);
  if (action === "grant" && (!user.email || !user.emailVerified)) {
    throw new Error(
      "Admin sign-in requires a verified email on the Firebase Auth account.",
    );
  }
  const customClaims = { ...user.customClaims };
  if (action === "grant") {
    customClaims.admin = true;
  } else {
    delete customClaims.admin;
  }
  await auth.setCustomUserClaims(uid, customClaims);
  console.log(
    `Admin claim ${action === "grant" ? "granted to" : "removed from"} ` +
    `${uid} in project ${project}.`,
  );
}

main().catch((error) => {
  console.error("Could not update the administrator claim.", error);
  process.exitCode = 1;
});
