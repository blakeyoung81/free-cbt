// Verifies a StoreKit 2 signed transaction (JWS) without calling Apple's servers.
// Checks: x5c chain ends in Apple Root CA G3, Apple's OID markers on the intermediate
// and leaf certificates, certificate validity at signing time, the ES256 signature,
// and the subscription fields (bundle, product, expiry, revocation).
import "reflect-metadata"; // required by @peculiar/x509's dependency injection
import * as x509 from "@peculiar/x509";

x509.cryptoProvider.set(globalThis.crypto);

const LEAF_OID = "1.2.840.113635.100.6.11.1";
const INTERMEDIATE_OID = "1.2.840.113635.100.6.2.1";

export interface AppleTransaction {
  bundleId: string;
  productId: string;
  transactionId: string;
  originalTransactionId: string;
  environment: string;
  signedDate: number;
  expiresDate?: number;
  revocationDate?: number;
  type?: string;
}

export type TransactionErrorCode = "invalid" | "expired" | "wrong_product";

export class TransactionError extends Error {
  constructor(public code: TransactionErrorCode, message: string) {
    super(message);
    this.name = "TransactionError";
  }
}

export interface VerifyOptions {
  /** DER bytes of Apple Root CA G3. */
  appleRootCertificate: () => Promise<Uint8Array>;
  bundleId: string;
  productIds: string[];
  /** Accept transactions signed by Xcode's local StoreKit testing certificate. Never enable in production. */
  allowXcodeEnvironment: boolean;
  now?: Date;
  /** Test hook: accept these OIDs instead of Apple's. */
  oids?: { leaf: string; intermediate: string };
}

function base64ToBytes(base64: string): Uint8Array<ArrayBuffer> {
  const binary = atob(base64);
  const bytes = new Uint8Array(new ArrayBuffer(binary.length));
  for (let i = 0; i < binary.length; i++) bytes[i] = binary.charCodeAt(i);
  return bytes;
}

function base64UrlToBytes(value: string): Uint8Array<ArrayBuffer> {
  const base64 = value.replace(/-/g, "+").replace(/_/g, "/");
  return base64ToBytes(base64 + "=".repeat((4 - (base64.length % 4)) % 4));
}

function bytesEqual(a: Uint8Array, b: Uint8Array): boolean {
  if (a.length !== b.length) return false;
  let diff = 0;
  for (let i = 0; i < a.length; i++) diff |= a[i] ^ b[i];
  return diff === 0;
}

export async function verifySignedTransaction(jws: unknown, options: VerifyOptions): Promise<AppleTransaction> {
  if (typeof jws !== "string" || jws.length === 0 || jws.length > 20_000) {
    throw new TransactionError("invalid", "Missing or malformed transaction.");
  }

  const parts = jws.split(".");
  if (parts.length !== 3) throw new TransactionError("invalid", "Malformed transaction.");

  let header: { alg?: string; x5c?: unknown };
  let payload: AppleTransaction;
  try {
    const decoder = new TextDecoder();
    header = JSON.parse(decoder.decode(base64UrlToBytes(parts[0])));
    payload = JSON.parse(decoder.decode(base64UrlToBytes(parts[1])));
  } catch {
    throw new TransactionError("invalid", "Malformed transaction.");
  }

  if (header.alg !== "ES256" || !Array.isArray(header.x5c) || header.x5c.length === 0) {
    throw new TransactionError("invalid", "Unsupported transaction signature.");
  }

  let chain: x509.X509Certificate[];
  try {
    chain = header.x5c.map((cert) => new x509.X509Certificate(base64ToBytes(String(cert))));
  } catch {
    throw new TransactionError("invalid", "Unreadable certificate chain.");
  }

  const signedAt = new Date(payload.signedDate);
  if (Number.isNaN(signedAt.getTime())) throw new TransactionError("invalid", "Missing signing date.");

  if (payload.environment === "Xcode") {
    if (!options.allowXcodeEnvironment) {
      throw new TransactionError("invalid", "Local StoreKit test transactions are not accepted.");
    }
  } else {
    if (chain.length !== 3) throw new TransactionError("invalid", "Unexpected certificate chain.");
    const [leaf, intermediate, root] = chain;
    const oids = options.oids ?? { leaf: LEAF_OID, intermediate: INTERMEDIATE_OID };

    const trustedRoot = await options.appleRootCertificate();
    if (!bytesEqual(new Uint8Array(root.rawData), trustedRoot)) {
      throw new TransactionError("invalid", "Certificate chain is not rooted in Apple Root CA G3.");
    }
    if (!intermediate.getExtension(oids.intermediate) || !leaf.getExtension(oids.leaf)) {
      throw new TransactionError("invalid", "Certificate chain is missing Apple markers.");
    }

    const intermediateValid = await intermediate.verify({ publicKey: root, date: signedAt });
    const leafValid = await leaf.verify({ publicKey: intermediate, date: signedAt });
    if (!intermediateValid || !leafValid) {
      throw new TransactionError("invalid", "Certificate chain failed verification.");
    }
  }

  const key = await chain[0].publicKey.export({ name: "ECDSA", namedCurve: "P-256" }, ["verify"]);
  const signatureValid = await crypto.subtle.verify(
    { name: "ECDSA", hash: "SHA-256" },
    key,
    base64UrlToBytes(parts[2]),
    new TextEncoder().encode(`${parts[0]}.${parts[1]}`),
  );
  if (!signatureValid) throw new TransactionError("invalid", "Transaction signature is invalid.");

  if (payload.bundleId !== options.bundleId) {
    throw new TransactionError("invalid", "Transaction belongs to a different app.");
  }
  if (!options.productIds.includes(payload.productId)) {
    throw new TransactionError("wrong_product", "Transaction is not for Insight.");
  }
  const now = (options.now ?? new Date()).getTime();
  if (payload.revocationDate) throw new TransactionError("expired", "Subscription was refunded or revoked.");
  if (typeof payload.expiresDate !== "number" || payload.expiresDate <= now) {
    throw new TransactionError("expired", "Subscription has expired.");
  }

  return payload;
}
