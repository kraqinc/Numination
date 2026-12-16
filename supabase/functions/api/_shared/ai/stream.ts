import { AiProviderError } from "./types.ts";
import {
  markProviderFailure,
  markProviderSuccess,
  providerAvailable,
} from "./provider-state.ts";

export async function streamChatCompletion(
  provider: string,
  url: string,
  init: RequestInit,
  onDelta: (delta: string) => void | Promise<void>,
  timeoutMs = 60_000,
): Promise<string> {
  if (!providerAvailable(provider)) {
    throw new AiProviderError("Proveedor temporalmente deshabilitado", provider, "network", 503, true);
  }

  const controller = new AbortController();
  const timeout = setTimeout(() => controller.abort(), timeoutMs);
  let output = "";

  try {
    const response = await fetch(url, { ...init, signal: controller.signal });
    if (!response.ok) {
      const detail = (await response.text()).slice(0, 1000);
      const credentialError = response.status === 401 || response.status === 403;
      throw new AiProviderError(
        provider + " HTTP " + response.status + (detail ? ": " + detail : ""),
        provider,
        "http",
        response.status,
        !credentialError && [408, 425, 429, 500, 502, 503, 504].includes(response.status),
      );
    }

    const contentType = response.headers.get("content-type")?.toLowerCase() ?? "";
    if (!contentType.includes("text/event-stream")) {
      const raw = await response.text();
      let payload: any;
      try { payload = JSON.parse(raw); }
      catch { throw new AiProviderError(provider + " devolvió una respuesta inválida", provider, "invalid_json", response.status, true); }
      const content = payload?.choices?.[0]?.message?.content ?? payload?.choices?.[0]?.text ?? "";
      const delta = typeof content === "string" ? content : "";
      if (!delta) throw new AiProviderError(provider + " devolvió una respuesta vacía", provider, "empty", 200, true);
      output = delta;
      await onDelta(delta);
      markProviderSuccess(provider);
      return output;
    }

    if (!response.body) {
      throw new AiProviderError(provider + " no abrió el stream de respuesta", provider, "network", 502, true);
    }

    const reader = response.body.getReader();
    const decoder = new TextDecoder();
    let buffer = "";
    let ended = false;

    const consumeLine = async (line: string) => {
      const trimmed = line.trim();
      if (!trimmed.startsWith("data:")) return;
      const rawData = trimmed.slice(5).trim();
      if (!rawData) return;
      if (rawData === "[DONE]") {
        ended = true;
        return;
      }

      let payload: any;
      try { payload = JSON.parse(rawData); }
      catch {
        throw new AiProviderError(provider + " envió un fragmento SSE inválido", provider, "invalid_json", 502, true);
      }

      let content = payload?.choices?.[0]?.delta?.content
        ?? payload?.choices?.[0]?.message?.content
        ?? payload?.choices?.[0]?.text
        ?? "";
      if (Array.isArray(content)) {
        content = content.map((part: any) => typeof part?.text === "string" ? part.text : "").join("");
      }
      if (typeof content === "string" && content.length > 0) {
        output += content;
        await onDelta(content);
      }
    };

    while (!ended) {
      const { value, done } = await reader.read();
      if (done) break;
      buffer += decoder.decode(value, { stream: true });
      let newline = buffer.indexOf("\n");
      while (newline >= 0) {
        const line = buffer.slice(0, newline).replace(/\r$/, "");
        buffer = buffer.slice(newline + 1);
        await consumeLine(line);
        if (ended) break;
        newline = buffer.indexOf("\n");
      }
    }
    buffer += decoder.decode();
    if (!ended && buffer.trim()) await consumeLine(buffer);

    if (!output.trim()) {
      throw new AiProviderError(provider + " devolvió una respuesta vacía", provider, "empty", 200, true);
    }
    markProviderSuccess(provider);
    return output;
  } catch (cause) {
    if (cause instanceof AiProviderError) {
      if (cause.kind !== "config") markProviderFailure(provider, {
        credentialError: cause.status === 401 || cause.status === 403,
      });
      throw cause;
    }
    const timedOut = controller.signal.aborted;
    markProviderFailure(provider);
    throw new AiProviderError(
      timedOut ? provider + " timeout tras " + timeoutMs + " ms" : (cause instanceof Error ? cause.message : "Error de red"),
      provider,
      timedOut ? "timeout" : "network",
      timedOut ? 504 : undefined,
      true,
    );
  } finally {
    clearTimeout(timeout);
  }
}
