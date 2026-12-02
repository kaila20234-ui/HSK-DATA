const sandboxScenarioPhones = new Set([
  "08011111111",
  "201000000000",
  "500000000000",
  "400000000000",
  "300000000000",
]);

export function normalizePurchasePhone(
  value: string,
  providerName: string,
  baseUrl: string,
  service: string,
): string | null {
  const phone = value.replace(/\s+/g, "");
  if (sandboxScenarioPhones.has(phone)) {
    if (
      providerName !== "vtpass" ||
      !["airtime", "data"].includes(service)
    ) {
      return null;
    }
    try {
      return new URL(baseUrl).hostname === "sandbox.vtpass.com" ? phone : null;
    } catch {
      return null;
    }
  }
  if (/^(?:0\d{10}|\+234\d{10})$/.test(phone)) {
    return phone.startsWith("+234") ? `0${phone.slice(4)}` : phone;
  }
  return null;
}
