import { randomUUID } from "node:crypto";

export function createVtpassRequestId(
  now = new Date(),
  suffix = randomUUID().replace(/-/g, ""),
): string {
  const dateParts = new Intl.DateTimeFormat("en-GB", {
    timeZone: "Africa/Lagos",
    year: "numeric",
    month: "2-digit",
    day: "2-digit",
    hour: "2-digit",
    minute: "2-digit",
    hourCycle: "h23",
  }).formatToParts(now);
  const part = (type: string) =>
    dateParts.find((value) => value.type === type)?.value ?? "";
  const timestamp = [
    part("year"),
    part("month"),
    part("day"),
    part("hour"),
    part("minute"),
  ].join("");
  if (!/^\d{12}$/.test(timestamp) || !/^[A-Za-z0-9]+$/.test(suffix)) {
    throw new Error("Could not generate a valid VTpass request ID.");
  }
  return `${timestamp}${suffix}`;
}
