import { resolveAccountSuspension } from "./suspension.ts";

Deno.test("temporary suspensions remain active until the server expiration time", () => {
  const decision = resolveAccountSuspension({
    banned: true, permanent: false,
    expiresAt: "2026-12-10T09:00:00.000Z",
    nowMs: Date.parse("2026-12-08T09:00:00.000Z"),
  });
  if (!decision.active || decision.permanent) throw new Error("temporary ban decision was wrong");
});

Deno.test("permanent suspensions stay active without a countdown", () => {
  const decision = resolveAccountSuspension({
    banned: true, permanent: true, expiresAt: null, nowMs: Date.now(),
  });
  if (!decision.active || !decision.permanent || decision.expiresAt !== null) {
    throw new Error("permanent ban decision was wrong");
  }
});

Deno.test("expired temporary suspensions automatically allow access", () => {
  const decision = resolveAccountSuspension({
    banned: true, permanent: false,
    expiresAt: "2026-12-07T09:00:00.000Z",
    nowMs: Date.parse("2026-12-08T09:00:00.000Z"),
  });
  if (decision.active) throw new Error("expired suspension stayed active");
});

Deno.test("an unbanned account is allowed even if a former expiry exists", () => {
  const decision = resolveAccountSuspension({
    banned: false, permanent: false,
    expiresAt: "2026-12-10T09:00:00.000Z",
  });
  if (decision.active) throw new Error("unbanned account remained blocked");
});
