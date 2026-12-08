/* ══════════════════════════════════════════════════════════════════════
   NUMINATION · supabase/functions/api/_shared/login.js
   Lógica pura del inicio de sesión con correo y contraseña.

   Este módulo no usa Deno, ni @supabase/supabase-js, ni variables de
   entorno. Por eso puede importarse tanto desde la Edge Function (Deno)
   como desde las pruebas de Node (`node --test`).

   Responsabilidades:
     · Validar el cuerpo de la petición (correo + contraseña).
     · Traducir códigos de error de Supabase Auth a códigos de la app.
     · Construir el cuerpo de respuesta de error: { ok, codigo, mensaje }.
     · Registrar intentos en los logs (solo código, ruta e id de petición).

   Nunca imprime el correo completo, la contraseña, el token ni el cuerpo
   de la petición.
   ═════════════════════════════════════════════════════════════════════ */

const EMAIL_RE = /^[^\s@]+@[^\s@]+\.[^\s@]{2,}$/;

const MENSAJES_LOGIN = {
  DATOS_INCOMPLETOS:
    "Escribe tu correo y tu contraseña para continuar.",
  CREDENCIALES_INCORRECTAS:
    "Correo o contraseña incorrectos. Revisa tus datos e inténtalo de nuevo.",
  CORREO_NO_CONFIRMADO:
    "Aún no confirmas tu correo. Revisa tu bandeja de entrada.",
  DEMASIADOS_INTENTOS:
    "Demasiados intentos. Espera unos minutos antes de volver a intentarlo.",
  ERROR_INTERNO:
    "No pudimos iniciar sesión en este momento. Inténtalo de nuevo en unos minutos.",
};

/** Valida el cuerpo del login. Devuelve { valido: true, email, password } o
 *  { valido: false, codigo: "DATOS_INCOMPLETOS" }. El correo se normaliza
 *  (trim + minúsculas); la contraseña se envía tal cual. */
export function validarEntradaLogin(body) {
  const emailRaw = typeof body.email === "string" ? body.email : "";
  const password = typeof body.password === "string" ? body.password : "";
  const email = emailRaw.trim().toLowerCase();

  if (!email || !EMAIL_RE.test(email) || password.length === 0) {
    return { valido: false, codigo: "DATOS_INCOMPLETOS" };
  }

  return { valido: true, email, password };
}

/** Traduce un código de error de Supabase Auth a un código y estado HTTP de
 *  la aplicación. Cualquier código desconocido → ERROR_INTERNO (500), sin
 *  revelar el texto original de Supabase. */
export function traducirErrorSupabase(codigoSupabase) {
  const code = String(codigoSupabase ?? "");
  switch (code) {
    case "invalid_credentials":
      return { codigo: "CREDENCIALES_INCORRECTAS", httpStatus: 401 };
    case "email_not_confirmed":
      return { codigo: "CORREO_NO_CONFIRMADO", httpStatus: 403 };
    case "over_request_rate_limit":
    case "too_many_requests":
      return { codigo: "DEMASIADOS_INTENTOS", httpStatus: 429 };
    default:
      return { codigo: "ERROR_INTERNO", httpStatus: 500 };
  }
}

/** Devuelve el mensaje en español para un código de la aplicación. */
export function mensajeParaCodigo(codigo) {
  return MENSAJES_LOGIN[codigo] ?? MENSAJES_LOGIN.ERROR_INTERNO;
}

/** Construye el cuerpo estandarizado de una respuesta de error. */
export function construirRespuestaError(codigo, status) {
  return {
    ok: false,
    codigo,
    mensaje: mensajeParaCodigo(codigo),
  };
}

/** Registra el intento en los logs: solo código de error, ruta e id de
 *  petición. Nunca el correo, la contraseña ni el token. */
export function registrarIntentoLogin(codigo, requestId) {
  console.error(
    JSON.stringify({
      nivel: "error",
      codigo,
      ruta: "/auth/login",
      requestId,
    }),
  );
}

export { EMAIL_RE, MENSAJES_LOGIN };
