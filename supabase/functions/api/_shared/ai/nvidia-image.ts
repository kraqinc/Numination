const NVIDIA_IMAGE_ENDPOINT =
  "https://ai.api.nvidia.com/v1/genai/black-forest-labs/flux.2-klein-4b";
const MAX_IMAGE_BYTES = 10 * 1024 * 1024;
const MAX_IMAGE_BASE64_CHARS = Math.ceil(MAX_IMAGE_BYTES / 3) * 4;

export class NvidiaImageError extends Error {
  constructor(
    message: string,
    public readonly status = 502,
    public readonly contentFiltered = false,
  ) {
    super(message);
    this.name = "NvidiaImageError";
  }
}

function decodeBase64Image(value: string): Uint8Array {
  const normalized = value.replace(/^data:image\/jpeg;base64,/i, "").trim();
  if (!normalized || normalized.length > MAX_IMAGE_BASE64_CHARS) {
    throw new NvidiaImageError("NVIDIA devolvió una imagen vacía o demasiado grande.", 502);
  }
  if (!/^[A-Za-z0-9+/]+={0,2}$/.test(normalized)) {
    throw new NvidiaImageError("NVIDIA devolvió una imagen con formato inválido.", 502);
  }

  let binary: string;
  try {
    binary = atob(normalized);
  } catch {
    throw new NvidiaImageError("No se pudo decodificar la imagen de NVIDIA.", 502);
  }
  if (binary.length < 100 || binary.length > MAX_IMAGE_BYTES) {
    throw new NvidiaImageError("La imagen de NVIDIA está vacía o supera el tamaño permitido.", 502);
  }

  const bytes = new Uint8Array(binary.length);
  for (let i = 0; i < binary.length; i++) bytes[i] = binary.charCodeAt(i);
  if (bytes[0] !== 0xff || bytes[1] !== 0xd8 || bytes[2] !== 0xff) {
    throw new NvidiaImageError("NVIDIA no devolvió una imagen JPEG válida.", 502);
  }
  return bytes;
}

export async function generateNvidiaImage(
  prompt: string,
  externalSignal?: AbortSignal,
): Promise<{ bytes: Uint8Array; model: string }> {
  const apiKey = Deno.env.get("NVIDIA_API_KEY_1")?.trim();
  if (!apiKey) {
    throw new NvidiaImageError("NVIDIA_API_KEY_1 no está configurada.", 503);
  }

  const controller = new AbortController();
  const onAbort = () => controller.abort(externalSignal?.reason);
  if (externalSignal?.aborted) controller.abort(externalSignal.reason);
  else externalSignal?.addEventListener("abort", onAbort, { once: true });
  const timeout = setTimeout(() => controller.abort(), 60_000);

  try {
    const response = await fetch(NVIDIA_IMAGE_ENDPOINT, {
      method: "POST",
      headers: {
        Authorization: "Bearer " + apiKey,
        "Content-Type": "application/json",
        Accept: "application/json",
      },
      body: JSON.stringify({
        mode: "Image Generation",
        prompt,
        width: 1024,
        height: 1024,
        samples: 1,
        steps: 4,
        seed: 0,
      }),
      signal: controller.signal,
    });

    if (!response.ok) {
      const status = response.status;
      try { await response.body?.cancel(); } catch { /* Ignorar errores de cancelación. */ }
      const safeStatus = status === 401 || status === 403 || status === 402 || status === 429
        ? 503
        : [408, 425, 500, 502, 503, 504].includes(status) ? 502 : 400;
      throw new NvidiaImageError("NVIDIA Image API respondió HTTP " + status + ".", safeStatus);
    }

    const declaredLength = Number(response.headers.get("content-length") ?? "0");
    if (Number.isFinite(declaredLength) && declaredLength > MAX_IMAGE_BYTES * 2) {
      try { await response.body?.cancel(); } catch { /* Ignorar errores de cancelación. */ }
      throw new NvidiaImageError("La respuesta de NVIDIA supera el tamaño permitido.", 502);
    }

    let payload: any;
    try {
      payload = await response.json();
    } catch {
      throw new NvidiaImageError("NVIDIA devolvió una respuesta JSON inválida.", 502);
    }

    const artifact = Array.isArray(payload?.artifacts) ? payload.artifacts[0] : null;
    const finishReason = String(artifact?.finishReason ?? "").toUpperCase();
    if (finishReason === "CONTENT_FILTERED") {
      throw new NvidiaImageError(
        "NVIDIA bloqueó esta solicitud por sus filtros de contenido. Prueba una descripción diferente y segura.",
        400,
        true,
      );
    }
    if (finishReason !== "SUCCESS") {
      throw new NvidiaImageError(
        "NVIDIA no pudo completar la generación de imagen.",
        502,
      );
    }

    const encoded = typeof artifact?.base64 === "string" ? artifact.base64 : "";
    const bytes = decodeBase64Image(encoded);
    return { bytes, model: "black-forest-labs/flux.2-klein-4b" };
  } catch (error) {
    if (externalSignal?.aborted) {
      throw new NvidiaImageError("La generación de imagen se canceló.", 499);
    }
    if (controller.signal.aborted) {
      throw new NvidiaImageError("NVIDIA tardó demasiado en generar la imagen.", 504);
    }
    if (error instanceof NvidiaImageError) throw error;
    throw new NvidiaImageError(
      error instanceof Error ? error.message : "Error al generar la imagen con NVIDIA.",
      502,
    );
  } finally {
    clearTimeout(timeout);
    externalSignal?.removeEventListener("abort", onAbort);
  }
}
