import { callDeepSeek } from "./deepseek.ts";
import { callNvidia } from "../nvidia.ts";
import { callGemini } from "./gemini.ts";
import { callOpenRouter } from "./openrouter.ts";
import { callPollinations } from "./pollinations.ts";
import {
  AiProviderError,
  type AiRequest,
  type ChatProvider,
  type AiResult,
} from "../types.ts";
import { providerAvailable } from "../provider-state.ts";

// Orden de producción solicitado para Numination Chat.
const PROVIDERS: ChatProvider[] = [
  "nvidia-1",
  "nvidia-2",
  "pollinations",
  "deepseek",
  "gemini",
  "openrouter",
];

const CALLERS: Record<ChatProvider, (request: AiRequest) => Promise<string>> = {
  "nvidia-1": (request) => callNvidia(request, "NVIDIA_API_KEY_1", "nvidia-1", "NVIDIA_CHAT_MODEL", "nvidia/nemotron-3.5-bolt-e4b"),
  "nvidia-2": (request) => callNvidia(request, "NVIDIA_API_KEY_2", "nvidia-2", "NVIDIA_CHAT_MODEL", "nvidia/nemotron-3.5-bolt-e4b"),
  deepseek: callDeepSeek,
  gemini: callGemini,
  openrouter: callOpenRouter,
  pollinations: callPollinations,
  // Mistral queda tipado para compatibilidad con configuraciones antiguas,
  // pero no forma parte de la cadena de respaldo solicitada.
  mistral: async () => {
    throw new AiProviderError(
      "Mistral no forma parte de la cadena de Chat configurada",
      "mistral",
      "config",
      503,
      false,
    );
  },
};

export async function runChat(
  _preference: string,
  request: AiRequest,
): Promise<AiResult<ChatProvider>> {
  const failures: string[] = [];

  for (const provider of PROVIDERS) {
    if (!providerAvailable(provider)) {
      failures.push(`${provider}:circuit-open`);
      continue;
    }

    const providerAttemptStartedAt = performance.now();
    try {
      const text = await CALLERS[provider](request);
      console.log("[NUMINATION_OBS] " + JSON.stringify({
        event: "provider_attempt",
        workload: "chat",
        provider,
        outcome: "success",
        duration_ms: Math.max(0, Math.round(performance.now() - providerAttemptStartedAt)),
        timestamp: new Date().toISOString(),
      }));
      return { text, provider };
    } catch (error) {
      console.log("[NUMINATION_OBS] " + JSON.stringify({
        event: "provider_attempt",
        workload: "chat",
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

      failures.push(`${provider}:${message}`);
      console.error(`[AI provider failure] ${provider} ${message}`);
    }
  }

  throw new AiProviderError(
    failures.length
      ? `Todos los proveedores fallaron: ${failures.join(" | ")}`
      : "No hay proveedores disponibles",
    "chat-router",
    "network",
    503,
    true,
  );
}
