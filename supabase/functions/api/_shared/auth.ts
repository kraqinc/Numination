import { createClient, type SupabaseClient } from "https://esm.sh/@supabase/supabase-js@2";

type Profile = {
  id: string;
  email: string;
  role: string;
  tier: string;
  proExpiresAt: string | null;
};

export type PlanName = "basic" | "pro" | "max" | "business";

export type AuthenticatedUser = {
  sub: string;
  email: string;
  role: string;
  tier: string;
  plan: PlanName;
  proExpiresAt: string | null;
};

const VALID_PLANS = new Set<PlanName>(["basic", "pro", "max", "business"]);

export async function getEffectivePlan(
  userId: string,
  legacyTier?: string | null,
  legacyExpiry?: string | null,
): Promise<PlanName> {
  const { data: rows, error } = await admin.rpc("get_user_plan", {
    p_user_id: userId,
  });

  if (error) {
    console.error("[PLAN_ACCESS] No se pudo consultar la suscripción; se aplica Basic.", error.code ?? "UNKNOWN");
    return "basic";
  }

  const data = Array.isArray(rows) ? rows[0] ?? null : null;
  if (data) {
    if (String(data.status ?? "").toLowerCase() !== "active") return "basic";
    if (data.expires_at) {
      const expiry = Date.parse(String(data.expires_at));
      if (!Number.isFinite(expiry) || expiry <= Date.now()) return "basic";
    }
    const plan = String(data.plan ?? "").toLowerCase() as PlanName;
    return VALID_PLANS.has(plan) ? plan : "basic";
  }

  // Compatibilidad temporal con cuentas antiguas que aún no tienen entitlement.
  const tier = String(legacyTier ?? "").trim().toUpperCase();
  const expiry = legacyExpiry ? Date.parse(legacyExpiry) : NaN;
  const isActiveLegacyPlan = Number.isFinite(expiry) && expiry > Date.now();
  if (isActiveLegacyPlan && tier === "BUSINESS") return "business";
  if (isActiveLegacyPlan && tier === "PRO") return "pro";
  if (isActiveLegacyPlan && (tier === "MAX" || tier === "ULTIMATE" || tier === "PREMIUM")) return "max";
  return "basic";
}

const SUPABASE_URL = Deno.env.get("SUPABASE_URL") ?? "";
const SUPABASE_SERVICE_ROLE_KEY = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
const SUPABASE_PUBLISHABLE_KEY = Deno.env.get("SUPABASE_ANON_KEY") ?? Deno.env.get("SUPABASE_PUBLISHABLE_KEY") ?? "";

if (!SUPABASE_URL || !SUPABASE_SERVICE_ROLE_KEY || !SUPABASE_PUBLISHABLE_KEY) {
  throw new Error("Faltan variables de entorno: SUPABASE_URL, SUPABASE_SERVICE_ROLE_KEY, SUPABASE_PUBLISHABLE_KEY");
}

export const admin = createClient(
  SUPABASE_URL,
  SUPABASE_SERVICE_ROLE_KEY,
  {
    auth: {
      autoRefreshToken: false,
      persistSession: false,
    },
  },
);

export function userClient(token: string): SupabaseClient {
  return createClient(
    SUPABASE_URL,
    SUPABASE_PUBLISHABLE_KEY,
    {
      global: {
        headers: {
          Authorization: `Bearer ${token}`,
        },
      },
      auth: {
        autoRefreshToken: false,
        persistSession: false,
      },
    },
  );
}

/** Cliente de Supabase sin token de usuario (anon), para rutas públicas. */
export function anonClient(): SupabaseClient {
  return createClient(SUPABASE_URL, SUPABASE_PUBLISHABLE_KEY, {
    auth: {
      autoRefreshToken: false,
      persistSession: false,
    },
  });
}

/** Identificador del proyecto a partir de SUPABASE_URL (para nombres de cookie). */
export function projectRefFromUrl(): string {
  try {
    return new URL(SUPABASE_URL).hostname.split(".")[0];
  } catch {
    return "supabase";
  }
}

export function accessToken(req: Request): string | null {
  const value = req.headers.get("Authorization") ?? "";
  return value.startsWith("Bearer ") ? value.slice(7).trim() : null;
}

export async function authenticate(req: Request): Promise<AuthenticatedUser | null> {
  const token = accessToken(req);
  if (!token) return null;
  try {
    const client = userClient(token);
    const { data, error: authError } = await client.auth.getUser(token);
    if (authError || !data.user) return null;
    const userId = data.user.id;
    const email = data.user.email ?? "";
    // Leer primero con el JWT del usuario: la política RLS permite consultar
    // únicamente su propio perfil. Usar admin solo como fallback.
    let profile: Profile | null = null;
    const profileColumns = 'id,email,role,tier,"proExpiresAt"';
    const { data: ownProfile, error: ownProfileError } = await client
      .from("profiles")
      .select(profileColumns)
      .eq("id", userId)
      .maybeSingle();

    if (ownProfileError) {
      console.error("[auth] profile lookup failed", ownProfileError.code ?? "UNKNOWN");
      const { data: adminProfile, error: adminProfileError } = await admin
        .from("profiles")
        .select(profileColumns)
        .eq("id", userId)
        .maybeSingle();

      if (adminProfileError) {
        // Degradación segura: no conceder permisos Pro/OWNER si el perfil falla.
        console.error("[auth] admin profile fallback failed", adminProfileError.code ?? "UNKNOWN");
      } else {
        profile = adminProfile as Profile | null;
      }
    } else {
      profile = ownProfile as Profile | null;
    }
    const typedProfile = profile;
    const plan = await getEffectivePlan(
      userId,
      typedProfile?.tier ?? null,
      typedProfile?.proExpiresAt ?? null,
    );
    return {
      sub: userId,
      email: typedProfile?.email || email,
      role: typedProfile?.role || "USER",
      tier: plan.toUpperCase(),
      plan,
      proExpiresAt: typedProfile?.proExpiresAt ?? null,
    };
  } catch (err) {
    console.error("Error en authenticate (sin detalles sensibles):", err instanceof Error ? err.message : "Error desconocido");
    return null;
  }
}

export async function requireAuth(req: Request): Promise<AuthenticatedUser> {
  const user = await authenticate(req);
  if (!user) throw new AuthError("No autorizado", 401);
  return user;
}

export async function requireOwner(req: Request): Promise<AuthenticatedUser> {
  const user = await requireAuth(req);
  if (user.role !== "OWNER") {
    throw new AuthError("No autorizado: se requiere rol OWNER", 401);
  }
  return user;
}

export class AuthError extends Error {
  constructor(message: string, public readonly status: number, public readonly code: string = "NO_AUTENTICADO") {
    super(message);
  }
}
