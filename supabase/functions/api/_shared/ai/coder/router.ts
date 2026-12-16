import { callCodestral } from "./codestral.ts";
import { callNvidia } from "../nvidia.ts";
import { callPollinationsCoder } from "./pollinations.ts";
import { callOpenRouterCoder } from "./openrouter.ts";
import {
  AiProviderError,
  type AiRequest,
  type AiResult,
  type CoderProvider,
} from "../types.ts";
import { providerAvailable } from "../provider-state.ts";
import { streamChatCompletion } from "../stream.ts";

const PROVIDERS: CoderProvider[] = [
  "nvidia-coder-2",
  "codestral",
  "pollinations-coder",
  "openrouter-coder",
];

const CALLERS: Record<
  CoderProvider,
  (request: AiRequest) => Promise<string>
> = {
  "nvidia-coder-2": (request) => callNvidia(request, "NVIDIA_API_KEY_2", "nvidia-coder-2", "NVIDIA_CODER_MODEL", "deepseek-ai/deepseek-v4-pro", 60_000),
  codestral: callCodestral,
  "pollinations-coder":
    callPollinationsCoder,
  "openrouter-coder":
    callOpenRouterCoder,
};


const NVIDIA_URL = "https://integrate.api.nvidia.com/v1/chat/completions";
const MISTRAL_URL = "https://api.mistral.ai/v1/chat/completions";
const POLLINATIONS_URL = "https://gen.pollinations.ai/v1/chat/completions";
const OPENROUTER_URL = "https://openrouter.ai/api/v1/chat/completions";

type DeltaHandler = (delta: string) => void | Promise<void>;
type StreamCaller = (request: AiRequest, onDelta: DeltaHandler) => Promise<string>;

function makeStreamCaller(
  provider: CoderProvider,
  envKey: string,
  url: string,
  modelKey: string,
  defaultModel: string,
  timeoutMs: number,
  extraHeaders: Record<string, string> = {},
): StreamCaller {
  return async (request, onDelta) => {
    const apiKey = Deno.env.get(envKey)?.trim();
    if (!apiKey) {
      throw new AiProviderError(envKey + " no configurado", provider, "config", 500, false);
    }
    const model = Deno.env.get(modelKey)?.trim() || defaultModel;
    return streamChatCompletion(
      provider,
      url,
      {
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          Authorization: "Bearer " + apiKey,
          ...extraHeaders,
        },
        body: JSON.stringify({
          model,
          stream: true,
          messages: [
            { role: "system", content: request.systemInstruction },
            ...request.messages,
          ],
        }),
      },
      onDelta,
      timeoutMs,
    );
  };
}

const STREAM_CALLERS: Record<CoderProvider, StreamCaller> = {
  "nvidia-coder-2": makeStreamCaller("nvidia-coder-2", "NVIDIA_API_KEY_2", NVIDIA_URL, "NVIDIA_CODER_MODEL", "deepseek-ai/deepseek-v4-pro", 60_000),
  codestral: makeStreamCaller("codestral", "MISTRAL_API_KEY", MISTRAL_URL, "MISTRAL_CODER_MODEL", "codestral-latest", 45_000),
  "pollinations-coder": makeStreamCaller("pollinations-coder", "POLLINATIONS_API_KEY", POLLINATIONS_URL, "POLLINATIONS_CODER_MODEL", "qwen/qwen3-coder-next", 45_000),
  "openrouter-coder": makeStreamCaller(
    "openrouter-coder",
    "OPENROUTER_API_KEY",
    OPENROUTER_URL,
    "OPENROUTER_CODER_MODEL",
    "qwen/qwen3-coder-30b-a3b-instruct",
    45_000,
    {
      "HTTP-Referer": Deno.env.get("OPENROUTER_HTTP_REFERER") ?? "https://numination.ai",
      "X-Title": "Numination Coder",
    },
  ),
};

export async function runCoder(
  request: AiRequest,
  excludedProviders: readonly CoderProvider[] = [],
  onDelta?: DeltaHandler,
): Promise<AiResult<CoderProvider>> {
  const failures: string[] = [];

  for (
    const provider of PROVIDERS
  ) {
    if (excludedProviders.includes(provider)) {
      failures.push(`${provider}:excluded-after-invalid-output`);
      continue;
    }

    if (!providerAvailable(provider)) {
      failures.push(
        `${provider}:circuit-open`,
      );
      continue;
    }

    const providerAttemptStartedAt = performance.now();
    let emittedAnyDelta = false;
    try {
      const reportDelta: DeltaHandler | undefined = onDelta
        ? async (delta) => {
            emittedAnyDelta = true;
            await onDelta(delta);
          }
        : undefined;
      const text = reportDelta
        ? await STREAM_CALLERS[provider](request, reportDelta)
        : await CALLERS[provider](request);

      console.log("[NUMINATION_OBS] " + JSON.stringify({
        event: "provider_attempt",
        workload: "coder",
        provider,
        outcome: "success",
        duration_ms: Math.max(0, Math.round(performance.now() - providerAttemptStartedAt)),
        timestamp: new Date().toISOString(),
      }));

      return {
        text,
        provider,
      };
    } catch (error) {
      console.log("[NUMINATION_OBS] " + JSON.stringify({
        event: "provider_attempt",
        workload: "coder",
        provider,
        outcome: "failed",
        failure_kind: error instanceof AiProviderError ? error.kind : "unknown",
        status: error instanceof AiProviderError ? error.status ?? null : null,
        duration_ms: Math.max(0, Math.round(performance.now() - providerAttemptStartedAt)),
        timestamp: new Date().toISOString(),
      }));
      const message =
        error instanceof AiProviderError
          ? error.message
          : error instanceof Error
            ? error.message
            : "error desconocido";

      failures.push(
        `${provider}:${message}`,
      );

      console.error(
        `[CODER provider failure] ${provider} ${message}`,
      );
      if (typeof emittedAnyDelta !== "undefined" && emittedAnyDelta) {
        throw error instanceof AiProviderError
          ? error
          : new AiProviderError(message, provider, "network", 502, true);
      }
    }
  }

  throw new AiProviderError(
    failures.length
      ? `Todos los modelos Coder fallaron: ${failures.join(" | ")}`
      : "No hay modelos Coder disponibles",
    "coder-router",
    "network",
    503,
    true,
  );
}
