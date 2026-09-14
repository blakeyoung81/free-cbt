import "reflect-metadata";
import * as x509 from "@peculiar/x509";
import { verifySignedTransaction, TransactionError } from "../functions/insight-chat/appleTransaction.ts";

const alg = { name: "ECDSA", namedCurve: "P-256", hash: "SHA-256" } as const;
const oids = { leaf: "1.2.3.4.5.1", intermediate: "1.2.3.4.5.2" };
const day = 86400_000;
const now = Date.now();

async function makeChain() {
  const rootKeys = await crypto.subtle.generateKey(alg, true, ["sign", "verify"]);
  const root = await x509.X509CertificateGenerator.createSelfSigned({
    serialNumber: "01", name: "CN=Test Root", notBefore: new Date(now - 10 * day), notAfter: new Date(now + 100 * day),
    keys: rootKeys, signingAlgorithm: alg,
  });
  const interKeys = await crypto.subtle.generateKey(alg, true, ["sign", "verify"]);
  const inter = await x509.X509CertificateGenerator.create({
    serialNumber: "02", subject: "CN=Test Intermediate", issuer: root.subject, notBefore: new Date(now - 10 * day), notAfter: new Date(now + 100 * day),
    publicKey: interKeys.publicKey, signingKey: rootKeys.privateKey, signingAlgorithm: alg,
    extensions: [new x509.Extension(oids.intermediate, false, new Uint8Array([5, 0]))],
  });
  const leafKeys = await crypto.subtle.generateKey(alg, true, ["sign", "verify"]);
  const leaf = await x509.X509CertificateGenerator.create({
    serialNumber: "03", subject: "CN=Test Leaf", issuer: inter.subject, notBefore: new Date(now - 10 * day), notAfter: new Date(now + 100 * day),
    publicKey: leafKeys.publicKey, signingKey: interKeys.privateKey, signingAlgorithm: alg,
    extensions: [new x509.Extension(oids.leaf, false, new Uint8Array([5, 0]))],
  });
  return { root, inter, leaf, leafKeys };
}

const b64 = (buf: ArrayBuffer) => Buffer.from(buf).toString("base64");
const b64url = (data: Uint8Array | string) => Buffer.from(data).toString("base64url");

async function sign(chain: Awaited<ReturnType<typeof makeChain>>, payload: object, x5c?: string[]) {
  const header = b64url(JSON.stringify({ alg: "ES256", x5c: x5c ?? [b64(chain.leaf.rawData), b64(chain.inter.rawData), b64(chain.root.rawData)] }));
  const body = b64url(JSON.stringify(payload));
  const sig = await crypto.subtle.sign({ name: "ECDSA", hash: "SHA-256" }, chain.leafKeys.privateKey, new TextEncoder().encode(`${header}.${body}`));
  return `${header}.${body}.${b64url(new Uint8Array(sig))}`;
}

const good = {
  bundleId: "com.blakeyoung.freecbt", productId: "com.blakeyoung.freecbt.insight.monthly",
  transactionId: "2000", originalTransactionId: "1000", environment: "Sandbox",
  signedDate: now - 1000, expiresDate: now + 30 * day, type: "Auto-Renewable Subscription",
};

let failures = 0;
async function expect(name: string, fn: () => Promise<unknown>, expected: "ok" | string) {
  try {
    await fn();
    if (expected === "ok") console.log("PASS", name); else { failures++; console.log("FAIL", name, "expected", expected, "got ok"); }
  } catch (e) {
    const code = e instanceof TransactionError ? e.code : `threw ${e}`;
    if (code === expected) console.log("PASS", name, `(${(e as Error).message})`); else { failures++; console.log("FAIL", name, "expected", expected, "got", code, (e as Error).message); }
  }
}

const chain = await makeChain();
const other = await makeChain();
const opts = (overrides = {}) => ({
  appleRootCertificate: async () => new Uint8Array(chain.root.rawData),
  bundleId: "com.blakeyoung.freecbt", productIds: ["com.blakeyoung.freecbt.insight.monthly"],
  allowXcodeEnvironment: false, oids, ...overrides,
});

await expect("valid transaction", async () => verifySignedTransaction(await sign(chain, good), opts()), "ok");
await expect("tampered payload", async () => {
  const [h, , s] = (await sign(chain, good)).split(".");
  return verifySignedTransaction(`${h}.${b64url(JSON.stringify({ ...good, expiresDate: now + 999 * day }))}.${s}`, opts());
}, "invalid");
await expect("untrusted root", async () => verifySignedTransaction(await sign(other, good), opts()), "invalid");
await expect("missing Apple OIDs", async () => verifySignedTransaction(await sign(chain, good), opts({ oids: undefined })), "invalid");
await expect("expired subscription", async () => verifySignedTransaction(await sign(chain, { ...good, expiresDate: now - 1 }), opts()), "expired");
await expect("revoked subscription", async () => verifySignedTransaction(await sign(chain, { ...good, revocationDate: now - 1 }), opts()), "expired");
await expect("wrong bundle", async () => verifySignedTransaction(await sign(chain, { ...good, bundleId: "com.evil.app" }), opts()), "invalid");
await expect("wrong product", async () => verifySignedTransaction(await sign(chain, { ...good, productId: "other" }), opts()), "wrong_product");
await expect("xcode env rejected by default", async () => verifySignedTransaction(await sign(chain, { ...good, environment: "Xcode" }, [b64(chain.leaf.rawData)]), opts()), "invalid");
await expect("xcode env allowed when enabled", async () => verifySignedTransaction(await sign(chain, { ...good, environment: "Xcode" }, [b64(chain.leaf.rawData)]), opts({ allowXcodeEnvironment: true })), "ok");
await expect("garbage input", async () => verifySignedTransaction("not.a.jws", opts()), "invalid");
await expect("missing input", async () => verifySignedTransaction(undefined, opts()), "invalid");
console.log(failures === 0 ? "ALL PASSED" : `${failures} FAILED`);
process.exit(failures ? 1 : 0);
