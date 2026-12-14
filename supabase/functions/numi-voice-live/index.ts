import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "npm:@supabase/supabase-js@2.120.0";

const SUPABASE_URL = Deno.env.get("SUPABASE_URL") ?? "";
const SUPABASE_ANON_KEY = Deno.env.get("SUPABASE_ANON_KEY") ?? "";
const SUPABASE_SERVICE_ROLE_KEY = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
const GEMINI_API_KEY = Deno.env.get("GEMINI_API_KEY") ?? "";
const json = (body: unknown, status = 200) => new Response(JSON.stringify(body), {
  status, headers: { "Content-Type": "application/json", "Cache-Control": "no-store" },
});

Deno.serve(async (req: Request) => {
  if (req.method !== "GET" || req.headers.get("upgrade")?.toLowerCase() !== "websocket") {
    return json({ error: "Esta función requiere una conexión WebSocket." }, 426);
  }
  if (!SUPABASE_URL || !SUPABASE_ANON_KEY || !SUPABASE_SERVICE_ROLE_KEY || !GEMINI_API_KEY) {
    return json({ error: "Numi Voice Live no está configurado en el servidor." }, 503);
  }
  const url = new URL(req.url);
  const protocols = (req.headers.get("sec-websocket-protocol") ?? "").split(",").map((v) => v.trim());
  const authIndex = protocols.indexOf("numi-auth");
  const accessToken = authIndex >= 0 ? (protocols[authIndex + 1] ?? "") : "";
  if (!accessToken || accessToken.length > 4096) return json({ error: "Sesión no autenticada." }, 401);
  const authClient = createClient(SUPABASE_URL, SUPABASE_ANON_KEY, { auth: { persistSession: false, autoRefreshToken: false } });
  const { data: authData, error: authError } = await authClient.auth.getUser(accessToken);
  if (authError || !authData.user) return json({ error: "Sesión no válida." }, 401);
  const userId = authData.user.id;
  const admin = createClient(SUPABASE_URL, SUPABASE_SERVICE_ROLE_KEY, { auth: { persistSession: false, autoRefreshToken: false } });
  const chatId = url.searchParams.get("chat_id")?.trim() ?? "";
  let chatContext = "";
  if (chatId) {
    const { data: ownedChat, error: chatError } = await admin.from("Chat").select("id")
      .eq("id", chatId).eq("userId", userId).maybeSingle();
    if (chatError || !ownedChat) return json({ error: "Conversación no autorizada." }, 404);
    const { data: history, error: historyError } = await admin.from("Message").select("role,content")
      .eq("chatId", chatId).order("createdAt", { ascending: true }).limit(20);
    if (historyError) return json({ error: "No se pudo cargar el contexto de voz." }, 500);
    chatContext = (history ?? []).map((m: any) => (m.role === "assistant" ? "Numi: " : "Usuario: ") + String(m.content ?? "").slice(0, 4000)).join("\n").slice(0, 30000);
  }
  let pendingUserTranscript = "";
  let pendingAssistantTranscript = "";
  const { socket: client, response } = Deno.upgradeWebSocket(req, { protocol: "numi-auth" });
  const upstream = new WebSocket("wss://generativelanguage.googleapis.com/ws/google.ai.generativelanguage.v1beta.GenerativeService.BidiGenerateContent?key=" + encodeURIComponent(GEMINI_API_KEY));
  let closed = false;
  let chargedCurrentTurn = false;
  let chargeInFlight: Promise<boolean> | null = null;
  const closeBoth = (code = 1000, reason = "Sesión finalizada") => {
    if (closed) return;
    closed = true;
    try { if (client.readyState === WebSocket.OPEN) client.close(code, reason); } catch { /* noop */ }
    try { if (upstream.readyState === WebSocket.OPEN || upstream.readyState === WebSocket.CONNECTING) upstream.close(code, reason); } catch { /* noop */ }
  };
  const sendClientError = (message: string, code = "VOICE_ERROR") => {
    try { if (client.readyState === WebSocket.OPEN) client.send(JSON.stringify({ type: "error", code, message })); } catch { /* noop */ }
  };
  async function chargeVoiceResponse(): Promise<boolean> {
    if (chargedCurrentTurn) return true;
    if (chargeInFlight) return await chargeInFlight;
    chargeInFlight = (async () => {
      const reservationId = crypto.randomUUID();
      try {
        const { error: reserveError } = await admin.rpc("reserve_ai_credit", { p_user_id: userId, p_reason: "AI_VOICE", p_reservation_id: reservationId });
        if (reserveError) { sendClientError("Necesitas 140 créditos para recibir una respuesta de voz.", "INSUFFICIENT_CREDITS"); return false; }
        const { data: settlement, error: settlementError } = await admin.rpc("charge_ai_credit_to_cost", { p_reservation_id: reservationId, p_total_cost: 140 });
        if (settlementError || settlement?.sufficient !== true || Number(settlement?.charged) < 140) {
          await admin.rpc("refund_ai_credit", { p_reservation_id: reservationId });
          sendClientError("Necesitas 140 créditos para recibir una respuesta de voz.", "INSUFFICIENT_CREDITS");
          return false;
        }
        const { data: committed, error: commitError } = await admin.rpc("commit_ai_credit", { p_reservation_id: reservationId });
        if (commitError || committed !== true) {
          await admin.rpc("refund_ai_credit", { p_reservation_id: reservationId });
          sendClientError("No se pudo confirmar el consumo de créditos.", "BILLING_ERROR");
          return false;
        }
        chargedCurrentTurn = true;
        return true;
      } catch (error) {
        console.error("[NUMI_VOICE] No se pudo liquidar el turno:", error instanceof Error ? error.message : "unknown");
        await admin.rpc("refund_ai_credit", { p_reservation_id: reservationId });
        sendClientError("No se pudo confirmar el consumo de créditos.", "BILLING_ERROR");
        return false;
      }
    })();
    try { return await chargeInFlight; } finally { chargeInFlight = null; }
  }
  client.onmessage = (event) => {
    if (closed || upstream.readyState !== WebSocket.OPEN) return;
    if (typeof event.data !== "string" || event.data.length > 256000) {
      sendClientError("Paquete de audio demasiado grande.", "INVALID_AUDIO_FRAME"); closeBoth(1009, "Paquete demasiado grande"); return;
    }
    try {
      const payload = JSON.parse(event.data);
      if (!payload || typeof payload !== "object" || !payload.realtimeInput || Object.keys(payload).length !== 1) {
        sendClientError("Mensaje no permitido para la sesión de voz.", "INVALID_VOICE_MESSAGE"); closeBoth(1008, "Mensaje no permitido"); return;
      }
      upstream.send(JSON.stringify(payload));
    } catch { sendClientError("Formato de audio inválido.", "INVALID_VOICE_MESSAGE"); closeBoth(1008, "JSON inválido"); }
  };
  client.onclose = () => closeBoth();
  client.onerror = () => closeBoth(1011, "Error en la conexión del cliente");
  upstream.onopen = () => upstream.send(JSON.stringify({
    setup: {
      model: "models/gemini-3.8-live",
      generationConfig: { responseModalities: ["AUDIO"], speechConfig: { voiceConfig: { prebuiltVoiceConfig: { voiceName: "Kore" } } } },
      systemInstruction: { parts: [{ text: [
        "Eres Numi, la voz de Numination. Habla español colombiano natural y claro.",
        "Conversa de forma breve, fluida y directa. No describas tus procesos internos.",
        "Escucha e interrumpe con naturalidad cuando el usuario vuelva a hablar.",
        "No afirmes que has hecho acciones fuera de esta sesión.",
        chatContext ? "Contexto previo de la conversación: " + chatContext : "",
      ].filter(Boolean).join(" ") }] },
      inputAudioTranscription: {},
      outputAudioTranscription: {},
    },
  }));
  upstream.onmessage = async (event) => {
    if (closed) return;
    const raw = typeof event.data === "string" ? event.data : await event.data.text();
    let payload: Record<string, any>;
    try { payload = JSON.parse(raw); } catch { return; }
    if (payload.setupComplete) { try { if (client.readyState === WebSocket.OPEN) client.send(JSON.stringify({ type: "ready" })); } catch { /* noop */ } return; }
    const content = payload.serverContent;
    const userText = String(content?.inputTranscription?.text ?? "").trim();
    const assistantText = String(content?.outputTranscription?.text ?? "").trim();
    if (userText) pendingUserTranscript = userText;
    if (assistantText) pendingAssistantTranscript = assistantText;
    const parts = Array.isArray(content?.modelTurn?.parts) ? content.modelTurn.parts : [];
    const hasAudio = parts.some((part: any) => typeof part?.inlineData?.data === "string" && String(part.inlineData.mimeType ?? "").toLowerCase().startsWith("audio/pcm"));
    if (hasAudio && !chargedCurrentTurn && !(await chargeVoiceResponse())) { closeBoth(1008, "Créditos insuficientes"); return; }
    try { if (client.readyState === WebSocket.OPEN) client.send(raw); } catch { closeBoth(1011, "No se pudo entregar la respuesta"); return; }
    if (content?.turnComplete === true) {
      if (chatId && pendingUserTranscript && pendingAssistantTranscript) {
        const { error: saveError } = await admin.from("Message").insert([
          { chatId, role: "user", content: pendingUserTranscript.slice(0, 10000) },
          { chatId, role: "assistant", content: pendingAssistantTranscript.slice(0, 20000) },
        ]);
        if (saveError) console.error("[NUMI_VOICE] No se pudieron guardar las transcripciones:", saveError.message);
        else await admin.from("Chat").update({ updatedAt: new Date().toISOString() }).eq("id", chatId).eq("userId", userId);
      }
      pendingUserTranscript = ""; pendingAssistantTranscript = ""; chargedCurrentTurn = false;
    } else if (content?.interrupted === true) chargedCurrentTurn = false;
  };
  upstream.onerror = () => { sendClientError("No se pudo conectar con el proveedor de voz.", "VOICE_PROVIDER_UNAVAILABLE"); closeBoth(1011, "Proveedor no disponible"); };
  upstream.onclose = () => { if (!closed) { sendClientError("La sesión de voz se desconectó.", "VOICE_DISCONNECTED"); closeBoth(1011, "Proveedor desconectado"); } };
  const keepAlive = new Promise<void>((resolve) => {
    client.addEventListener("close", () => resolve(), { once: true });
    client.addEventListener("error", () => resolve(), { once: true });
  });
  (globalThis as any).EdgeRuntime?.waitUntil?.(keepAlive);
  return response;
});
