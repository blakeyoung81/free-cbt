import { hasActiveRevenueCatEntitlement } from "../functions/insight-chat/revenueCat.ts";

const now = new Date("2026-09-14T12:00:00Z");
const fakeFetch = (status: number, body: unknown) =>
  (async () => new Response(JSON.stringify(body), { status })) as unknown as typeof fetch;
const sub = (entitlements: Record<string, unknown>) => ({ subscriber: { entitlements } });
const opts = (fetchImpl: typeof fetch) => ({ secretKey: "sk_test", entitlementId: "insight", now, fetchImpl });

let failures = 0;
async function check(name: string, actual: Promise<boolean>, expected: boolean) {
  const value = await actual;
  if (value === expected) console.log("PASS", name);
  else { failures++; console.log("FAIL", name, "expected", expected, "got", value); }
}

await check("active entitlement", hasActiveRevenueCatEntitlement("$RCAnonymousID:abc", opts(fakeFetch(200, sub({ insight: { expires_date: "2026-10-01T00:00:00Z" } })))), true);
await check("expired entitlement", hasActiveRevenueCatEntitlement("user", opts(fakeFetch(200, sub({ insight: { expires_date: "2026-09-01T00:00:00Z" } })))), false);
await check("in billing grace period", hasActiveRevenueCatEntitlement("user", opts(fakeFetch(200, sub({ insight: { expires_date: "2026-09-01T00:00:00Z", grace_period_expires_date: "2026-09-20T00:00:00Z" } })))), true);
await check("lifetime entitlement", hasActiveRevenueCatEntitlement("user", opts(fakeFetch(200, sub({ insight: { expires_date: null } })))), true);
await check("different entitlement only", hasActiveRevenueCatEntitlement("user", opts(fakeFetch(200, sub({ other: { expires_date: null } })))), false);
await check("unknown subscriber", hasActiveRevenueCatEntitlement("user", opts(fakeFetch(404, {}))), false);
await check("invalid app user id", hasActiveRevenueCatEntitlement("", opts(fakeFetch(200, sub({ insight: { expires_date: null } })))), false);
try {
  await hasActiveRevenueCatEntitlement("user", opts(fakeFetch(500, {})));
  failures++; console.log("FAIL server error should throw");
} catch { console.log("PASS server error throws"); }

console.log(failures === 0 ? "ALL PASSED" : `${failures} FAILED`);
process.exit(failures ? 1 : 0);
