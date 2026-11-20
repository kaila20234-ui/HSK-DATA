import { createHash } from "node:crypto";

export function idempotencyDocumentId(
  uid: string,
  idempotencyKey: string,
): string {
  return createHash("sha256")
    .update(`${uid}\0${idempotencyKey}`)
    .digest("hex");
}
