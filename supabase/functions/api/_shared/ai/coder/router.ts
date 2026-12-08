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

const PROVIDERS: CoderProvider[] = [
  "nvidia-coder-1",
  "nvidia-coder-2",
  "codestral",
  "pollinations-coder",
  "openrouter-coder",
];

const CALLERS: Record<
  CoderProvider,
  (request: AiRequest) => Promise<string>
> = {
  "nvidia-coder-1": (request) => callNvidia(request, "NVIDIA_API_KEY_1", "nvidia-coder-1", "NVIDIA_CODER_MODEL", "deepseek-ai/deepseek-v4-pro", 60_000),
  "nvidia-coder-2": (request) => callNvidia(request, "NVIDIA_API_KEY_2", "nvidia-coder-2", "NVIDIA_CODER_MODEL", "deepseek-ai/deepseek-v4-pro", 60_000),
  codestral: callCodestral,
  "pollinations-coder":
    callPollinationsCoder,
  "openrouter-coder":
    callOpenRouterCoder,
};

export async function runCoder(
  request: AiRequest,
  excludedProviders: readonly CoderProvider[] = [],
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
    try {
      const text =
        await CALLERS[provider](request);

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
