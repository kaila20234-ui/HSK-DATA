const { initializeApp } = require("firebase-admin/app");
const { FieldValue, getFirestore } = require("firebase-admin/firestore");

const catalog = [];
const networks = ["mtn", "airtel", "glo", "9mobile"];
const airtimeAmountsNaira = [100, 200, 500, 1000, 2000, 5000];

for (const network of networks) {
  for (const amountNaira of airtimeAmountsNaira) {
    const amountKobo = amountNaira * 100;
    catalog.push({
      id: `airtime-${network}-${amountNaira}`,
      network,
      service: "airtime",
      planCode: String(amountNaira),
      name: `${network.toUpperCase()} ₦${amountNaira} airtime`,
      validity: "Instant",
      priceKobo: amountKobo,
      active: true,
    });
  }
}

const dataPlans = {
  mtn: [
    ["mtn-500mb-30d", "500 MB", "30 days", 150000],
    ["mtn-2gb-30d", "2 GB", "30 days", 500000],
    ["mtn-5gb-30d", "5 GB", "30 days", 1000000],
  ],
  airtel: [
    ["airtel-500mb-30d", "500 MB", "30 days", 150000],
    ["airtel-2gb-30d", "2 GB", "30 days", 500000],
    ["airtel-5gb-30d", "5 GB", "30 days", 1000000],
  ],
  glo: [
    ["glo-1gb-30d", "1 GB", "30 days", 250000],
    ["glo-3gb-30d", "3 GB", "30 days", 750000],
    ["glo-10gb-30d", "10 GB", "30 days", 2000000],
  ],
  "9mobile": [
    ["9mobile-500mb-30d", "500 MB", "30 days", 150000],
    ["9mobile-2gb-30d", "2 GB", "30 days", 500000],
    ["9mobile-5gb-30d", "5 GB", "30 days", 1000000],
  ],
};

for (const [network, plans] of Object.entries(dataPlans)) {
  for (const [planCode, name, validity, priceKobo] of plans) {
    catalog.push({
      id: `data-${planCode}`,
      network,
      service: "data",
      planCode,
      name: `${network.toUpperCase()} ${name}`,
      validity,
      priceKobo,
      active: true,
    });
  }
}

for (const [id, network, name, validity, priceKobo] of [
  ["electricity-eko-5000", "eko", "Eko Electricity ₦5,000", "Prepaid/Postpaid", 500000],
  ["electricity-ikeja-5000", "ikeja", "Ikeja Electricity ₦5,000", "Prepaid/Postpaid", 500000],
  ["electricity-abuja-5000", "abuja", "Abuja Electricity ₦5,000", "Prepaid/Postpaid", 500000],
  ["tv-dstv-compact", "dstv", "DStv Compact", "30 days", 1570000],
  ["tv-gotv-max", "gotv", "GOtv Max", "30 days", 570000],
  ["tv-startimes-classic", "startimes", "StarTimes Classic", "30 days", 550000],
]) {
  catalog.push({
    id,
    network,
    service: id.startsWith("electricity-") ? "electricity" : "tv",
    planCode: id,
    name,
    validity,
    priceKobo,
    active: true,
  });
}

async function main() {
  if (!process.env.FIRESTORE_EMULATOR_HOST) {
    throw new Error("Refusing to seed outside the emulator: set FIRESTORE_EMULATOR_HOST.");
  }

  const projectId = process.env.GCLOUD_PROJECT || "demo-hsk-data";
  initializeApp({ projectId });
  const db = getFirestore();
  const batch = db.batch();
  const now = FieldValue.serverTimestamp();

  for (const { id, ...item } of catalog) {
    batch.set(db.collection("catalog").doc(id), {
      ...item,
      createdAt: now,
      updatedAt: now,
    });
  }
  batch.set(
    db.collection("catalogMeta").doc("airtimeNetworks"),
    {
      activeNetworks: [...new Set(
        catalog
          .filter((item) => item.service === "airtime" && item.active)
          .map((item) => item.network.toLowerCase()),
      )].sort(),
      updatedAt: now,
    },
    { merge: true },
  );

  await batch.commit();
  console.log(`Seeded ${catalog.length} emulator catalog items for ${projectId}.`);
}

main().catch((error) => {
  console.error("Catalog seed failed.", error);
  process.exitCode = 1;
});
