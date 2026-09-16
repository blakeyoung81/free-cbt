// Insight chat: verifies the caller's App Store subscription, enforces a daily quota,
// and streams a CBT-guided reply from Claude as server-sent events.
//
// Request:  POST {
//             mode?: "chat" | "reflection",
//             transaction_jws?: string,          // Apple-signed StoreKit 2 transaction
//             revenuecat_app_user_id?: string,   // alternative proof via RevenueCat entitlement
//             messages: [{ role: "user" | "assistant", content: string }]
//           }
// Response: text/event-stream of `data: {"type":"text","text":"..."}`, then `{"type":"done"}`
//           or `{"type":"error","message":"..."}`.
//
// Conversations are never stored. Only a hashed subscription id and a daily counter are persisted.
import "jsr:@supabase/functions-js@2/edge-runtime.d.ts";
import Anthropic from "@anthropic-ai/sdk";
import { createClient } from "@supabase/supabase-js";
import { TransactionError, verifySignedTransaction } from "./appleTransaction.ts";
import { REFLECTION_PROMPT, SYSTEM_PROMPT } from "./prompt.ts";
import { hasActiveRevenueCatEntitlement } from "./revenueCat.ts";

const BUNDLE_ID = Deno.env.get("APPLE_BUNDLE_ID") ?? "com.blakeyoung.freecbt";
const PRODUCT_IDS = (
  Deno.env.get("INSIGHT_PRODUCT_IDS") ?? "com.blakeyoung.freecbt.insight.monthly,com.blakeyoung.freecbt.insight.annual"
).split(",");
const REVENUECAT_SECRET_KEY = Deno.env.get("REVENUECAT_SECRET_API_KEY") ?? "";
const REVENUECAT_ENTITLEMENT_ID = Deno.env.get("REVENUECAT_ENTITLEMENT_ID") ?? "insight";
const MODEL = Deno.env.get("CLAUDE_MODEL") ?? "claude-opus-5";
const EFFORT = Deno.env.get("CLAUDE_EFFORT") ?? "medium";
const DAILY_LIMIT = Number(Deno.env.get("INSIGHT_DAILY_MESSAGE_LIMIT") ?? "150");
const ALLOW_XCODE_TRANSACTIONS = Deno.env.get("ALLOW_XCODE_TRANSACTIONS") === "true";

const MAX_MESSAGES = 40;
const MAX_MESSAGE_CHARS = 8_000;
const MAX_REFLECTION_CHARS = 12_000;
const APPLE_ROOT_CA_G3_URL = "https://www.apple.com/certificateauthority/AppleRootCA-G3.cer";
const GENERIC_ERROR = "Insight is unavailable right now. Please try again in a moment.";

const ANTHROPIC_WORKSPACE_ID = Deno.env.get("ANTHROPIC_WORKSPACE_ID") ?? "";
// Organization-level keys (not scoped to a workspace) must name the workspace on every request.
const anthropic = new Anthropic({
  apiKey: Deno.env.get("ANTHROPIC_API_KEY"),
  defaultHeaders: ANTHROPIC_WORKSPACE_ID ? { "anthropic-workspace-id": ANTHROPIC_WORKSPACE_ID } : undefined,
});
const supabaseAdmin = createClient(
  Deno.env.get("SUPABASE_URL") ?? "",
  Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "",
  { auth: { persistSession: false } },
);

let appleRootCache: Uint8Array | null = null;
async function appleRootCertificate(): Promise<Uint8Array> {
  if (!appleRootCache) {
    const response = await fetch(APPLE_ROOT_CA_G3_URL);
    if (!response.ok) throw new Error(`Failed to fetch Apple Root CA G3: ${response.status}`);
    appleRootCache = new Uint8Array(await response.arrayBuffer());
  }
  return appleRootCache;
}

type ChatMessage = { role: "user" | "assistant"; content: string };

function parseMessages(value: unknown, maxChars = MAX_MESSAGE_CHARS): ChatMessage[] | null {
  if (!Array.isArray(value) || value.length === 0) return null;
  const messages = value.slice(-MAX_MESSAGES);
  const parsed: ChatMessage[] = [];
  for (const item of messages) {
    const role = (item as ChatMessage)?.role;
    const content = (item as ChatMessage)?.content;
    if ((role !== "user" && role !== "assistant") || typeof content !== "string") return null;
    const trimmed = content.trim().slice(0, maxChars);
    if (!trimmed) return null;
    parsed.push({ role, content: trimmed });
  }
  while (parsed.length && parsed[0].role !== "user") parsed.shift();
  if (!parsed.length || parsed[parsed.length - 1].role !== "user") return null;
  for (let i = 1; i < parsed.length; i++) {
    if (parsed[i].role === parsed[i - 1].role) return null;
  }
  return parsed;
}

function json(status: number, body: Record<string, unknown>): Response {
  return new Response(JSON.stringify(body), { status, headers: { "Content-Type": "application/json" } });
}

async function sha256Hex(value: string): Promise<string> {
  const digest = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(value));
  return Array.from(new Uint8Array(digest), (b) => b.toString(16).padStart(2, "0")).join("");
}

Deno.serve(async (req) => {
  // Health check: confirms the Anthropic key works without revealing anything about it.
  if (req.method === "GET" && new URL(req.url).searchParams.has("health")) {
    if (!Deno.env.get("ANTHROPIC_API_KEY")) return json(503, { anthropic: "missing_key" });
    try {
      await anthropic.models.list({ limit: 1 });
      return json(200, { anthropic: "ok", model: MODEL });
    } catch (error) {
      const failure = error as { status?: number; error?: { error?: { type?: string; message?: string } } };
      const status = failure.status ?? 0;
      const reason = failure.error?.error?.message ?? null;
      console.error("Anthropic health check failed", status);
      // If the key needs a workspace, list workspace ids and names (no secrets) to help configure it.
      let workspaces: { id: string; name: string }[] | undefined;
      if (reason?.includes("workspace")) {
        const listing = await fetch("https://api.anthropic.com/v1/organizations/workspaces?limit=50", {
          headers: { "x-api-key": Deno.env.get("ANTHROPIC_API_KEY") ?? "", "anthropic-version": "2023-06-01" },
        }).catch(() => null);
        if (listing?.ok) {
          const data = await listing.json() as { data?: { id: string; name: string; archived_at?: string | null }[] };
          workspaces = (data.data ?? []).filter((w) => !w.archived_at).map(({ id, name }) => ({ id, name }));
        }
      }
      return json(503, { anthropic: "error", status, reason, workspaces });
    }
  }

  if (req.method !== "POST") return json(405, { error: "method_not_allowed" });

  if (!Deno.env.get("ANTHROPIC_API_KEY")) {
    console.error("ANTHROPIC_API_KEY secret is not set");
    return json(503, { error: "not_configured", message: GENERIC_ERROR });
  }

  let body: { mode?: unknown; transaction_jws?: unknown; revenuecat_app_user_id?: unknown; messages?: unknown };
  try {
    body = await req.json();
  } catch {
    return json(400, { error: "invalid_json", message: "Invalid request." });
  }

  const mode = body.mode === "reflection" ? "reflection" : "chat";
  const messages = parseMessages(body.messages, mode === "reflection" ? MAX_REFLECTION_CHARS : MAX_MESSAGE_CHARS);
  if (!messages || (mode === "reflection" && messages.length !== 1)) {
    return json(400, { error: "invalid_messages", message: "Invalid conversation." });
  }

  // Authorize with the Apple-signed transaction first, then fall back to RevenueCat.
  let subjectSource: string | null = null;
  let rejection: TransactionError | null = null;
  if (body.transaction_jws) {
    try {
      const transaction = await verifySignedTransaction(body.transaction_jws, {
        appleRootCertificate,
        bundleId: BUNDLE_ID,
        productIds: PRODUCT_IDS,
        allowXcodeEnvironment: ALLOW_XCODE_TRANSACTIONS,
      });
      subjectSource = `apple:${transaction.environment}:${transaction.originalTransactionId}`;
    } catch (error) {
      if (!(error instanceof TransactionError)) {
        console.error("Transaction verification failed", error);
        return json(503, { error: "verification_unavailable", message: GENERIC_ERROR });
      }
      console.warn(`Rejected transaction: ${error.code} ${error.message}`);
      rejection = error;
    }
  }

  if (!subjectSource && REVENUECAT_SECRET_KEY && body.revenuecat_app_user_id) {
    try {
      const active = await hasActiveRevenueCatEntitlement(body.revenuecat_app_user_id, {
        secretKey: REVENUECAT_SECRET_KEY,
        entitlementId: REVENUECAT_ENTITLEMENT_ID,
      });
      if (active) subjectSource = `revenuecat:${body.revenuecat_app_user_id}`;
    } catch (error) {
      console.error("RevenueCat check failed", error);
      if (!rejection) return json(503, { error: "verification_unavailable", message: GENERIC_ERROR });
    }
  }

  if (!subjectSource) {
    return json(rejection?.code === "invalid" || !rejection ? 401 : 402, {
      error: rejection?.code ?? "subscription_required",
      message: "An active Insight subscription is required.",
    });
  }

  const subject = await sha256Hex(subjectSource);
  const { data: allowed, error: quotaError } = await supabaseAdmin.rpc("consume_insight_quota", {
    p_subject: subject,
    p_daily_limit: DAILY_LIMIT,
  });
  if (quotaError) {
    // Fail open so a database hiccup doesn't lock out paying subscribers.
    console.error("Quota check failed", quotaError.message);
  } else if (allowed === false) {
    return json(429, { error: "daily_limit", message: "Daily Insight limit reached." });
  }

  const params: Record<string, unknown> = {
    model: MODEL,
    max_tokens: mode === "reflection" ? 8_000 : 16_000,
    thinking: { type: "adaptive" },
    output_config: { effort: EFFORT },
    cache_control: { type: "ephemeral" },
    system: mode === "reflection" ? REFLECTION_PROMPT : SYSTEM_PROMPT,
    messages,
  };
  if (/^claude-(opus-5|fable-5)/.test(MODEL)) {
    // Server-side refusal fallback routes declined requests to Anthropic's recommended model.
    params.betas = ["server-side-fallback-2026-07-01"];
    params.fallbacks = "default";
  }

  const encoder = new TextEncoder();
  // deno-lint-ignore no-explicit-any
  const stream = anthropic.beta.messages.stream(params as any);

  const body$ = new ReadableStream<Uint8Array>({
    async start(controller) {
      const send = (event: Record<string, unknown>) =>
        controller.enqueue(encoder.encode(`data: ${JSON.stringify(event)}\n\n`));
      try {
        for await (const event of stream) {
          if (event.type === "content_block_delta" && event.delta.type === "text_delta") {
            send({ type: "text", text: event.delta.text });
          }
        }
        const final = await stream.finalMessage();
        if (final.stop_reason === "refusal") {
          send({
            type: "error",
            message:
              "Insight can't help with this one. If you're struggling or not safe, please call or text 988, or reach your local emergency number.",
          });
        } else {
          send({ type: "done" });
        }
      } catch (error) {
        console.error("Claude stream failed", error);
        send({ type: "error", message: GENERIC_ERROR });
      } finally {
        controller.close();
      }
    },
    cancel() {
      stream.abort();
    },
  });

  return new Response(body$, {
    headers: {
      "Content-Type": "text/event-stream",
      "Cache-Control": "no-cache",
      Connection: "keep-alive",
    },
  });
});
