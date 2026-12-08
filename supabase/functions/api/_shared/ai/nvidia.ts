import { AiProviderError, type AiRequest } from "./types.ts";
import { requestJson } from "./retry.ts";

const NVIDIA_URL = "https://integrate.api.nvidia.com/v1/chat/completions";

export async function callNvidia(
  request: AiRequest,
  apiKeyName: "NVIDIA_API_KEY_1" | "NVIDIA_API_KEY_2",
  provider: string,
  modelName: "NVIDIA_CHAT_MODEL" | "NVIDIA_CODER_MODEL",
  defaultModel: string,
  timeoutMs = 45_000,
): Promise<string> {
  const apiKey = Deno.env.get(apiKeyName);
  if (!apiKey) {
    throw new AiProviderError(apiKeyName + " no configurado", provider, "config", 500, false);
  }
  const model = Deno.env.get(modelName)?.trim() || defaultModel;
  return requestJson(
    provider,
    NVIDIA_URL,
    {
      method: "POST",
      headers: { "Content-Type": "application/json", Authorization: "Bearer " + apiKey },
      body: JSON.stringify({
        model,
        stream: false,
        messages: [
          { role: "system", content: request.systemInstruction },
          ...request.messages.map((message) => ({ role: message.role, content: message.content })),
        ],
      }),
    },
    (payload) => {
      const text = String((payload as any)?.choices?.[0]?.message?.content ?? "").trim();
      if (!text) throw new AiProviderError("NVIDIA devolvió una respuesta vacía", provider, "empty", 200, true);
      return text;
    },
    { timeoutMs, attempts: 2 },
  );
}
