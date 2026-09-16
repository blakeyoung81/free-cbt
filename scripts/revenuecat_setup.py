#!/usr/bin/env python3
"""Configure RevenueCat for Good Thoughts using the REST API v2.

Reads a v2 secret API key from the RC_SECRET_KEY environment variable (never printed).
Idempotently ensures, inside the key's project:
  - an App Store app for the bundle id
  - the Insight subscription product(s)
  - the "insight" entitlement with those products attached
  - a current "default" offering with a $rc_monthly package (and $rc_annual if requested)
Prints a JSON summary including the app's public SDK key to stdout. Logs go to stderr.
"""

import json
import os
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

API = os.environ.get("RC_API_BASE", "https://api.revenuecat.com/v2")
BUNDLE_ID = os.environ.get("BUNDLE_ID", "com.blakeyoung.freecbt")
APP_NAME = os.environ.get("APP_NAME", "Good Thoughts")
ENTITLEMENT = os.environ.get("ENTITLEMENT_ID", "insight")
MONTHLY_ID = os.environ.get("MONTHLY_PRODUCT_ID", "com.blakeyoung.freecbt.insight.monthly")
ANNUAL_ID = os.environ.get("ANNUAL_PRODUCT_ID", "")  # optional
PROJECT_ID = os.environ.get("RC_PROJECT_ID", "")


def log(message):
    print(f"  [revenuecat] {message}", file=sys.stderr)


def request(method, path, body=None, query=None):
    key = os.environ.get("RC_SECRET_KEY", "")
    if not key:
        sys.exit("RC_SECRET_KEY is not set")
    url = API + path
    if query:
        url += "?" + urllib.parse.urlencode(query)
    data = json.dumps(body).encode() if body is not None else None
    req = urllib.request.Request(url, data=data, method=method)
    req.add_header("Authorization", f"Bearer {key}")
    req.add_header("Accept", "application/json")
    if data is not None:
        req.add_header("Content-Type", "application/json")
    for attempt in range(4):
        try:
            with urllib.request.urlopen(req, timeout=30) as resp:
                raw = resp.read()
                return json.loads(raw) if raw else {}
        except urllib.error.HTTPError as err:
            detail = err.read().decode(errors="replace")
            if err.code == 429 and attempt < 3:
                time.sleep(2 * (attempt + 1))
                continue
            if err.code in (401, 403):
                raise RuntimeError(
                    f"RevenueCat rejected the key (HTTP {err.code}). Use a V2 secret key with "
                    "Project configuration set to Read & write (V1 keys don't work). Details: " + detail
                ) from None
            raise RuntimeError(f"{method} {path} failed with {err.code}: {detail}") from None
    raise RuntimeError(f"{method} {path} failed after retries")


def list_all(path):
    items, query = [], {"limit": 100}
    while True:
        page = request("GET", path, query=query)
        items.extend(page.get("items", []))
        next_page = page.get("next_page")
        if not next_page:
            return items
        cursor = urllib.parse.parse_qs(urllib.parse.urlparse(next_page).query).get("starting_after")
        if not cursor:
            return items
        query = {"limit": 100, "starting_after": cursor[0]}


def main():
    projects = list_all("/projects")
    if PROJECT_ID:
        project = next((p for p in projects if p["id"] == PROJECT_ID), None)
    elif len(projects) == 1:
        project = projects[0]
    else:
        project = next((p for p in projects if "good" in p.get("name", "").lower() or "cbt" in p.get("name", "").lower()), None)
    if not project:
        names = ", ".join(f"{p.get('name')} ({p['id']})" for p in projects) or "none"
        sys.exit(f"Couldn't pick a RevenueCat project. Available: {names}. Re-run with RC_PROJECT_ID set.")
    pid = project["id"]
    log(f"Using project {project.get('name')} ({pid})")

    # App Store app
    apps = list_all(f"/projects/{pid}/apps")
    app = next((a for a in apps if a.get("type") == "app_store" and (a.get("app_store") or {}).get("bundle_id") == BUNDLE_ID), None)
    if not app:
        log(f"Creating App Store app for {BUNDLE_ID}")
        app = request("POST", f"/projects/{pid}/apps", {
            "name": APP_NAME,
            "type": "app_store",
            "app_store": {"bundle_id": BUNDLE_ID},
        })
    else:
        log(f"App exists ({app['id']})")
    app_id = app["id"]

    # Products
    wanted = [(MONTHLY_ID, "P1M", "Insight Monthly")]
    if ANNUAL_ID:
        wanted.append((ANNUAL_ID, "P1Y", "Insight Yearly"))
    products = list_all(f"/projects/{pid}/products")
    product_ids = {}
    for store_id, duration, display in wanted:
        existing = next((p for p in products if p.get("store_identifier") == store_id and p.get("app_id") == app_id), None)
        if not existing:
            log(f"Creating product {store_id}")
            existing = request("POST", f"/projects/{pid}/products", {
                "store_identifier": store_id,
                "app_id": app_id,
                "type": "subscription",
                "display_name": display,
                "subscription": {"duration": duration},
            })
        else:
            log(f"Product exists: {store_id}")
        product_ids[store_id] = existing["id"]

    # Entitlement
    entitlements = list_all(f"/projects/{pid}/entitlements")
    entitlement = next((e for e in entitlements if e.get("lookup_key") == ENTITLEMENT), None)
    if not entitlement:
        log(f"Creating entitlement {ENTITLEMENT}")
        entitlement = request("POST", f"/projects/{pid}/entitlements", {
            "lookup_key": ENTITLEMENT,
            "display_name": "Insight",
        })
    try:
        request("POST", f"/projects/{pid}/entitlements/{entitlement['id']}/actions/attach_products",
                {"product_ids": list(product_ids.values())})
        log("Attached products to entitlement")
    except RuntimeError as err:
        if "already" not in str(err).lower():
            raise
        log("Products already attached to entitlement")

    # Offering
    offerings = list_all(f"/projects/{pid}/offerings")
    offering = next((o for o in offerings if o.get("lookup_key") == "default"), None)
    if not offering:
        log("Creating default offering")
        offering = request("POST", f"/projects/{pid}/offerings", {
            "lookup_key": "default",
            "display_name": "Insight",
        })
    if not offering.get("is_current"):
        request("POST", f"/projects/{pid}/offerings/{offering['id']}", {
            "display_name": offering.get("display_name") or "Insight",
            "is_current": True,
        })
        log("Set default offering as current")

    # Packages
    packages = list_all(f"/projects/{pid}/offerings/{offering['id']}/packages")
    plan = [("$rc_monthly", "Monthly", MONTHLY_ID, 1)]
    if ANNUAL_ID:
        plan.append(("$rc_annual", "Yearly", ANNUAL_ID, 2))
    for lookup, display, store_id, position in plan:
        package = next((p for p in packages if p.get("lookup_key") == lookup), None)
        if not package:
            log(f"Creating package {lookup}")
            package = request("POST", f"/projects/{pid}/offerings/{offering['id']}/packages", {
                "lookup_key": lookup,
                "display_name": display,
                "position": position,
            })
        try:
            request("POST", f"/projects/{pid}/packages/{package['id']}/actions/attach_products", {
                "products": [{"product_id": product_ids[store_id], "eligibility_criteria": "all"}],
            })
            log(f"Attached {store_id} to {lookup}")
        except RuntimeError as err:
            if "already" not in str(err).lower():
                raise
            log(f"{store_id} already attached to {lookup}")

    # Public SDK key
    keys = list_all(f"/projects/{pid}/apps/{app_id}/public_api_keys")
    production = next((k for k in keys if k.get("environment") == "production"), None) or (keys[0] if keys else None)
    if not production:
        sys.exit("RevenueCat didn't return a public API key for the app.")

    print(json.dumps({
        "project_id": pid,
        "app_id": app_id,
        "offering_id": offering["id"],
        "public_api_key": production["key"],
    }))


if __name__ == "__main__":
    try:
        main()
    except RuntimeError as err:
        sys.exit(f"RevenueCat setup failed: {err}")
