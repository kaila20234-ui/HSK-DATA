import { HttpsError } from "firebase-functions/v2/https";

export interface EditableProfileFields {
  fullName: string;
  email: string;
  dateOfBirth: string;
  gender: string;
  address: string;
}

export interface ProfileDataStore {
  get(uid: string): Promise<Record<string, unknown> | undefined>;
  merge(
    uid: string,
    profile: EditableProfileFields,
    audit: { event: "profile_changed"; result: "success" },
  ): Promise<void>;
}

const editableProfileFieldNames = new Set([
  "fullName",
  "email",
  "dateOfBirth",
  "gender",
  "address",
]);

function invalidProfile(message: string): never {
  throw new HttpsError("invalid-argument", message);
}

function validateProfilePayload(payload: unknown): EditableProfileFields {
  if (
    typeof payload !== "object" ||
    payload === null ||
    Array.isArray(payload)
  ) {
    return invalidProfile("Profile details must be an object.");
  }

  const data = payload as Record<string, unknown>;
  if (Object.keys(data).some((key) => !editableProfileFieldNames.has(key))) {
    return invalidProfile("Profile details contain unsupported fields.");
  }

  const { fullName, email, dateOfBirth, gender, address } = data;
  if (typeof fullName !== "string") {
    return invalidProfile("Full name must be text.");
  }
  const normalizedName = fullName.trim();
  if (
    normalizedName.length < 2 ||
    normalizedName.length > 80 ||
    !/^[\p{L}\p{M}][\p{L}\p{M}\p{Zs}.'-]{1,79}$/u.test(normalizedName)
  ) {
    return invalidProfile("Full name contains invalid characters or length.");
  }

  if (typeof email !== "string") {
    return invalidProfile("Email must be text.");
  }
  const normalizedEmail = email.trim();
  if (
    normalizedEmail.length > 254 ||
    (normalizedEmail.length > 0 &&
      !/^[^\s@]+@[^\s@]+\.[^\s@]{2,}$/.test(normalizedEmail))
  ) {
    return invalidProfile("Email address is invalid.");
  }

  if (typeof dateOfBirth !== "string") {
    return invalidProfile("Date of birth must be text.");
  }
  if (dateOfBirth.length > 0) {
    const parsedDate = new Date(`${dateOfBirth}T00:00:00.000Z`);
    if (
      !/^\d{4}-\d{2}-\d{2}$/.test(dateOfBirth) ||
      Number.isNaN(parsedDate.getTime()) ||
      parsedDate.toISOString().slice(0, 10) !== dateOfBirth ||
      parsedDate.getTime() > Date.now()
    ) {
      return invalidProfile("Date of birth must be a valid past date.");
    }
  }

  if (
    typeof gender !== "string" ||
    !["", "female", "male", "non_binary", "prefer_not_to_say"].includes(
      gender,
    )
  ) {
    return invalidProfile("Gender selection is invalid.");
  }

  if (typeof address !== "string") {
    return invalidProfile("State or address must be text.");
  }
  const normalizedAddress = address.trim();
  if (
    normalizedAddress.length > 120 ||
    (normalizedAddress.length > 0 &&
      !/^[\p{L}\p{M}\p{N}\p{Zs},.'#/-]+$/u.test(normalizedAddress))
  ) {
    return invalidProfile("State or address contains invalid characters.");
  }

  return {
    fullName: normalizedName,
    email: normalizedEmail,
    dateOfBirth,
    gender,
    address: normalizedAddress,
  };
}

export async function getProfileData(
  store: ProfileDataStore,
  uid: string,
  phoneNumber: unknown,
) {
  const profile = await store.get(uid);
  return {
    fullName: typeof profile?.fullName === "string" ? profile.fullName : "",
    email: typeof profile?.email === "string" ? profile.email : "",
    dateOfBirth:
      typeof profile?.dateOfBirth === "string" ? profile.dateOfBirth : "",
    gender: typeof profile?.gender === "string" ? profile.gender : "",
    address: typeof profile?.address === "string" ? profile.address : "",
    phoneNumber: typeof phoneNumber === "string" ? phoneNumber : null,
    accountNumber:
      typeof profile?.accountNumber === "string"
        ? profile.accountNumber
        : null,
  };
}

export async function updateProfileData(
  store: ProfileDataStore,
  uid: string,
  phoneNumber: unknown,
  payload: unknown,
) {
  const profile = validateProfilePayload(payload);
  await store.merge(uid, profile, {
    event: "profile_changed",
    result: "success",
  });
  return getProfileData(store, uid, phoneNumber);
}
