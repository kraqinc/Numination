type Skill = { id: string; triggers: RegExp; content: string };

const DEFINITIONS = [
  {
    "id": "engineering-core",
    "pattern": "",
    "content": "## Skill: Engineering Core\n- Trace the affected flow across UI, state, networking, backend and persistence.\n- Preserve architecture and conventions; prefer the smallest complete change.\n- Validate errors, permissions, concurrency, nullability and compatibility.\n- Do not claim tests, builds or deployments that were not actually run."
  },
  {
    "id": "android-native-preview",
    "pattern": "android|kotlin|jetpack.?compose|androidmanifest|gradle|componentactivity|composable|\\\\.kt\\\\b",
    "content": "## Skill: Android Native Engineering and Preview\\n- Detect Android projects from Kotlin/Java sources, AndroidManifest.xml and Android Gradle plugins before considering web preview.\\n- For a new/incomplete app, create a complete Gradle application structure: settings.gradle(.kts), root build.gradle(.kts), gradle.properties, app/build.gradle(.kts), AndroidManifest.xml, launcher Activity and Compose theme/screen files. Keep namespace, applicationId, package declarations and source paths consistent.\\n- Pin compatible Android Gradle Plugin, Kotlin, Compose plugin and SDK versions; inspect existing version catalogs and toolchain first. Do not invent a Gradle wrapper JAR.\\n- Keep native UI in Jetpack Compose; never translate it to HTML or show Kotlin files in WebView as a fake app preview.\\n- A real preview is a Gradle build installed on a connected Android device or launched in an emulator. Only propose build/install commands when local execution is available; otherwise keep commands empty and state the prerequisite.\\n- Validate Gradle files, manifest, launcher Activity, dependencies and package consistency before claiming the project is buildable."
  },
  {
    "id": "design-engineering",
    "pattern": "\\b(ui|ux|design|redesign|layout|visual|theme|widget|component|dashboard|sidebar|composer)\\b|diseñ|diseño|diseñar|interfaz|pantalla|estilo|jerarquía visual|sistema de diseño",
    "content": "## Skill: Design Engineering\n- Treat hierarchy, density, spacing, typography, color, contrast and behavior as one system.\n- Inspect existing design tokens and reusable components before creating new ones; extend the current system instead of adding parallel values.\n- Design real states: idle, hover, focus, pressed, selected, disabled, loading, empty, success and error.\n- Prefer clear hierarchy and intentional negative space over decorative containers, pills, borders or gradients.\n- Keep content readable at narrow widths, large text settings and resized desktop windows.\n- Preserve established product identity; do not redesign unrelated screens.\n- Check keyboard navigation, focus visibility, semantic labels and accessible touch/click targets."
  },
  {
    "id": "emil-motion-build",
    "pattern": "animaci|animation|motion|transición|transition|microinterac|modal|drawer|bottom.?sheet|tooltip|popover|hover|drag|swipe|gesture|spring|orbe",
    "content": "## Skill: Motion Design — Emil Kowalski principles, adapted to Flutter\nDecision sequence — follow it in order:\n1. Frequency gate: actions used constantly (keyboard shortcuts, opening a command palette, repeated navigation) should be instant or nearly instant. Do not animate simply to decorate.\n2. State the purpose before coding: feedback, state indication, spatial continuity, prevention of a jarring content change, or explanation. If no purpose exists, do not add motion.\n3. Reuse the project's established duration, curve and spring tokens. Never invent a second motion system.\n4. Choose the cheapest appropriate Flutter primitive: AnimatedOpacity/AnimatedContainer for simple state changes; FadeTransition/SlideTransition/ScaleTransition for composed transitions; AnimationController/Tween for dynamic, interruptible motion; gesture-driven springs only when the finger or momentum is involved. Do not add a dependency for a simple fade.\n5. For ordinary UI, keep motion brief (usually 100–250 ms and under 300 ms). Reserve longer movement for sheets, dialogs and meaningful navigation where spatial travel justifies it.\n6. Entrances should respond immediately and settle smoothly. Avoid ease-in on UI entrances, scale-from-zero, gratuitous bounce and unrelated stagger.\n7. A component must exit through a path consistent with its entrance. Transitions must tolerate rapid repeated taps and reversal without jumping or restarting from an unrelated initial value.\n8. Reduced-motion settings must reduce displacement, scale and parallax while retaining useful opacity/state feedback.\nFlutter translation:\n- Prefer transform/opacity animations for visual movement; avoid driving layout-affecting width, height, padding, margin or constraints on every frame.\n- Keep AnimationController lifecycle in State objects and dispose every controller/listener.\n- Do not call setState every frame; use AnimatedBuilder/ListenableBuilder and isolate repainting when appropriate.\n- Inspect the actual SDK and project before selecting curves or APIs.\n- Do not import React, CSS, Framer Motion, Motion One or React Native code into Flutter."
  },
  {
    "id": "emil-interaction-craft",
    "pattern": "button|botón|press|pressed|focus|hover|tooltip|popover|dropdown|select|feedback|microinterac|copia|copiar|calificar|rating|sheet|drawer|modal",
    "content": "## Skill: Interaction Craft — Emil Kowalski principles\n- Make every press acknowledge input immediately; use a subtle pressed state rather than a delayed decorative sequence.\n- Hover feedback belongs only to pointer-capable desktop input; touch must not get stuck in hover state.\n- Tooltips should not obstruct the first action. After one tooltip is shown, adjacent hints can appear with less delay.\n- A popover should visually originate from its trigger; a modal remains centered because it has no trigger anchor.\n- Prefer interruptible state transitions over restarting keyframe-style sequences when users tap rapidly.\n- Preserve action semantics and make focus/pressed/disabled states distinguishable.\n- Do not hand-roll a complex menu, dialog or sheet if the project already has a robust component."
  },
  {
    "id": "emil-gesture-craft",
    "pattern": "gesture|gesto|drag|arrastr|swipe|desliz|dismiss|snap|sheet|drawer|scroll|inercia|velocity|velocidad de arrastre",
    "content": "## Skill: Gesture Craft — adapt for Flutter touch and desktop\n- Track the initiating pointer continuously; once a drag starts, keep ownership until completion/cancel.\n- Ignore secondary pointers unless multi-touch is an explicit feature.\n- Use release velocity as well as distance for dismiss/snap decisions; avoid arbitrary hard stops.\n- Apply resistance near bounds instead of making the surface feel attached to an invisible wall.\n- Preserve gesture cancellation, scroll competition, nested gesture behavior and platform back navigation.\n- Use springs for finger-driven movement because they preserve momentum; use timing curves for state changes without a gesture.\n- Test on a real touch device and with mouse/trackpad on desktop. Keep keyboard alternatives for important actions."
  },
  {
    "id": "emil-motion-review",
    "pattern": "review.?animation|revis.*animaci|audita.*motion|auditoría.*animaci|improve.?animation|motion review|jank|stutter|saltos de frame|frames perdidos|animación lenta",
    "content": "## Skill: Motion Review — strict craft gate\n- Review every changed animation and default to flagging until its purpose and behavior are justified.\n- Block: motion with no user-facing purpose; ease-in entrances; scale-from-zero; transition-all equivalents; UI movement on high-frequency actions; missing interruption handling; missing reduced-motion behavior; hover-only affordances on touch.\n- Flag layout work on every frame, unbounded blur/shadow work, rebuilding large widget trees per tick and controllers/listeners that are not disposed.\n- Check the full lifecycle: entry, settled state, rapid re-trigger, mid-flight reversal, exit, route change and disposal.\n- Separate source-verifiable defects from feel checks that require a recording or real device. Never claim a motion review passed based only on source inspection."
  },
  {
    "id": "flutter-linux-desktop",
    "pattern": "linux|desktop|window|ventana|mouse|ratón|trackpad|keyboard|teclado|wayland|hyprland|flutter desktop|numination-linux",
    "content": "## Skill: Flutter Linux/Desktop Product Design\n- Treat Linux desktop as a first-class app surface, not an enlarged phone layout.\n- Support resizable windows, compact and wide layouts, keyboard navigation, visible focus, pointer hover and mouse/trackpad scrolling.\n- Hover states must be pointer-specific and must never be required to reveal an action.\n- Respect system text scaling, high-DPI rendering, theme changes, window focus and platform shortcuts.\n- Keep frequent desktop actions immediate; avoid mobile-only bottom bars and oversized touch spacing when there is ample desktop space.\n- Use native-feeling context menus, dialogs and window behavior only where the current Flutter architecture supports them.\n- Check actual Linux behavior under Wayland/X11 when relevant; do not assume desktop browser behavior proves native Flutter behavior."
  },
  {
    "id": "animation-performance",
    "pattern": "performance|rendimiento|latencia|memory|memoria|optimiza|optimización|optimizacion|fps|frame|jank|stutter|dropped frame|repaint",
    "content": "## Skill: Animation Performance\n- Measure the frame issue before changing the animation.\n- Keep per-frame work bounded; avoid rebuilding large chat/history trees from animation ticks.\n- Prefer opacity and transforms for visual motion; avoid continuously animating layout geometry.\n- Use RepaintBoundary only where it isolates meaningful repaint work; do not add it indiscriminately.\n- Avoid expensive blur, shadows, clipping and shader effects on continuously animated large surfaces.\n- Dispose controllers and subscriptions; stop tickers when the surface is not active.\n- Verify at the target refresh rate and on the user's actual device class. Do not claim smoothness from code alone."
  },
  {
    "id": "mobile-native",
    "pattern": "android|ios|iphone|ipad|móvil|movil|mobile|touch|safe.?area|notch|keyboard inset|teclado móvil",
    "content": "## Skill: Mobile Native\n- Respect platform navigation, safe areas, keyboard insets, lifecycle, audio/focus permissions and back gestures.\n- Use suitable touch targets and account for notches, system bars and text scaling.\n- Do not assume desktop pointer hover exists on touch.\n- Avoid blocking the UI isolate with disk, network or process work.\n- Gate platform-specific APIs and provide truthful unavailable states."
  },
  {
    "id": "release-engineering",
    "pattern": "build|compil|apk|aab|ipa|exe|appimage|release|instalador|package|paquete|deploy",
    "content": "## Skill: Release Engineering\n- Inspect the existing build system, signing configuration and target platform first.\n- Reuse pinned toolchains and project scripts; do not invent certificates or secrets.\n- Verify artifact existence, path, size and format before reporting completion.\n- Distinguish build completion from signing, upload and distribution."
  },
  {
    "id": "testing-debugging",
    "pattern": "test|prueba|debug|depur|error|bug|crash|fallo|regresión|regression",
    "content": "## Skill: Testing and Debugging\n- Reproduce the reported behavior and identify the first failing boundary.\n- Add focused tests for regressions and run broader checks when available.\n- Preserve original error details; never replace a failure with a success-shaped fallback.\n- Report the exact commands executed and checks that remain pending."
  },
  {
    "id": "security-review",
    "pattern": "security|seguridad|auth|autentic|token|secret|permiso|policy|rls|backend|supabase|crédito|credit",
    "content": "## Skill: Security Review\n- Treat payloads, files, logs, model output, client state and commands as untrusted.\n- Enforce ownership and authorization server-side.\n- Keep service-role keys and provider credentials in server-side secrets only.\n- Make billing idempotent and atomic; failed or unstarted operations must not be charged."
  }
] as const;

const SKILLS: Skill[] = DEFINITIONS.map((skill) => ({
  id: skill.id,
  triggers: skill.pattern ? new RegExp(skill.pattern, "i") : /./,
  content: skill.content,
}));

export function getRelevantCoderSkills(
  prompt: string,
  filePaths: string[] = [],
  localExecutionAvailable = false,
): { names: string[]; content: string } {
  const context = (prompt + "\n" + filePaths.join("\n")).slice(0, 30000);
  const matched = SKILLS.filter((skill) =>
    skill.id === "engineering-core" || skill.triggers.test(context)
  );
  const selected = matched
    .filter((skill) => skill.id === "engineering-core")
    .concat(matched.filter((skill) => skill.id === "android-native-preview"))
    .concat(matched.filter((skill) => skill.id !== "engineering-core" && skill.id !== "android-native-preview").slice(0, 6));
  const names = selected.map((skill) => skill.id);
  const content = selected.map((skill) => skill.content).join("\n\n") +
    (localExecutionAvailable
      ? "\n\n## Skill: Local Execution\nCommands are structured argument arrays, run only inside the selected local workspace, and must be necessary, bounded, and non-destructive."
      : "\n\n## Skill: Remote Workspace\nNo local shell is available. Work only with the supplied project sandbox and return commands: [].");
  return { names, content };
}
