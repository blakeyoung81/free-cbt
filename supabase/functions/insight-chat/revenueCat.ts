// Checks an Insight entitlement with RevenueCat's REST API. Used when the app sends a
// RevenueCat app user id (for example, promotional entitlements with no App Store transaction).

export interface RevenueCatOptions {
  secretKey: string;
  entitlementId: string;
  now?: Date;
  fetchImpl?: typeof fetch;
}

const MAX_APP_USER_ID_LENGTH = 256;

export async function hasActiveRevenueCatEntitlement(appUserId: unknown, options: RevenueCatOptions): Promise<boolean> {
  if (typeof appUserId !== "string" || appUserId.length === 0 || appUserId.length > MAX_APP_USER_ID_LENGTH) {
    return false;
  }

  const fetchImpl = options.fetchImpl ?? fetch;
  const response = await fetchImpl(
    `https://api.revenuecat.com/v1/subscribers/${encodeURIComponent(appUserId)}`,
    { headers: { Authorization: `Bearer ${options.secretKey}`, Accept: "application/json" } },
  );

  if (response.status === 404) return false;
  if (!response.ok) throw new Error(`RevenueCat request failed: ${response.status}`);

  const data = await response.json() as {
    subscriber?: { entitlements?: Record<string, { expires_date?: string | null; grace_period_expires_date?: string | null }> };
  };
  const entitlement = data.subscriber?.entitlements?.[options.entitlementId];
  if (!entitlement) return false;

  // A null expiry means a non-expiring (lifetime or promotional) entitlement.
  if (entitlement.expires_date == null) return true;

  const now = (options.now ?? new Date()).getTime();
  const expires = Date.parse(entitlement.expires_date);
  const grace = entitlement.grace_period_expires_date ? Date.parse(entitlement.grace_period_expires_date) : NaN;
  return (Number.isFinite(expires) && expires > now) || (Number.isFinite(grace) && grace > now);
}
