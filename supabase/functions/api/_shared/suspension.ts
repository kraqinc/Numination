export type SuspensionDecision = {
  active: boolean;
  permanent: boolean;
  expiresAt: string | null;
};

export function resolveAccountSuspension(input: {
  banned: boolean;
  permanent: boolean;
  expiresAt: string | null;
  nowMs?: number;
}): SuspensionDecision {
  if (!input.banned) return { active: false, permanent: false, expiresAt: null };
  if (input.permanent || input.expiresAt == null) {
    return { active: true, permanent: true, expiresAt: null };
  }

  const expiryMs = Date.parse(input.expiresAt);
  // Fail closed if a legacy or malformed timestamp cannot be interpreted.
  if (!Number.isFinite(expiryMs)) {
    return { active: true, permanent: true, expiresAt: null };
  }
  if (expiryMs <= (input.nowMs ?? Date.now())) {
    return { active: false, permanent: false, expiresAt: input.expiresAt };
  }
  return { active: true, permanent: false, expiresAt: input.expiresAt };
}
