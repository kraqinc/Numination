/**
 * Numination UI Design Skills.
 * Original synthesis inspired by public design-engineering practices:
 * Emil Kowalski: https://github.com/emilkowalski/skills (MIT)
 * Impeccable: https://github.com/pbakaus/impeccable (Apache-2.0)
 * This is an original framework-neutral implementation, not vendored skill text.
 */
export type UIDesignSkillSelection = { names: string[]; content: string };

const UI_INTENT = /\b(?:ui|ux|frontend|front-end|interface|interfaz|pagina|página|pantalla|screen|landing|dashboard|layout|redesign|rediseñ(?:a|ar|o)|diseñ(?:o|ar|a)|design|component|componente|widget|formulario|form|boton|botón|modal|dialog|drawer|sidebar|navbar|navigation|responsive|accesibilidad|accessibility|tipografia|tipografía|typography|color|paleta|theme|tema|estilo|visual|motion|animacion|animación|animation|gesture|gesto|hover|microinteraccion|microinteracción|microinteraction|emilkowalski|impeccable|polish|critique|audit|auditoria|auditoría|prototype|prototipo|empty state|estado vacio|estado vacío|onboarding)\b/i;

const UI_DESIGN_SKILLS = String.raw`
# NUMINATION UI DESIGN SKILLS — FRONTEND DESIGN + IMPECCABLE + EMIL DESIGN ENGINEERING

Aplica estas reglas cuando la tarea afecte una interfaz. No cambies el alcance del usuario ni inventes requisitos.

## 1. Impeccable — criterio de dirección de diseño
Trabaja como diseñador de producto y design engineer. No basta con que compile: jerarquía, contenido, interacción y acabado deben sentirse intencionales.

Clasifica la superficie por uso:
- Persuade: landing, marketing y precios. Jerarquía clara y una acción principal real.
- Operate: producto, panel, editor y dashboard. Prioriza densidad útil, escaneabilidad y velocidad.
- Read: documentación y contenido. Prioriza estructura, tipografía y lectura.
- Experience: portafolios, galerías y superficies expresivas. El contenido es protagonista y el chrome se reduce.

Antes de diseñar, inspecciona el brief, archivos, rutas, tokens, componentes, fuentes e imágenes. Usa capturas o referencias del usuario como evidencia. No pidas contexto que ya aparece en el proyecto. Pregunta solo por un dato que realmente bloquee una decisión.

El brief manda:
- Respeta referencias, identidad, paleta, tipografía y restricciones expresas.
- Refinar significa mejorar sin reemplazar identidad, contenido, comportamiento ni partes fuera del alcance.
- Rediseñar significa proponer una dirección coherente nueva, conservando hechos, funciones y limitaciones.
- No mezcles una estética vieja que el usuario pidió abandonar con una nueva. No sustituyas una instrucción clara por tu gusto.
- No añadas métricas, testimonios, logos, datos comerciales o funcionalidades ficticias para llenar espacio.

Evita el aspecto genérico de IA:
- No repitas por defecto la plantilla de hero centrado con gradiente, tarjetas en cuadrícula para todo, badges por todas partes, radios indiscriminados, fondos luminosos, gráficos decorativos o textos vacíos.
- No uses gradientes, morados, glassmorphism ni efectos de moda sin una razón en el brief.
- Define una dirección visual reconocible y úsala consistentemente. Cada bloque debe aportar información, orientación o feedback; elimina decoración gratuita.

## 2. Sistema visual y composición
- Inspecciona y reutiliza tokens y componentes antes de crear otros. Si no hay sistema, crea escalas pequeñas y coherentes de color, tipografía, espaciado, radios, elevación y motion.
- Define jerarquía tipográfica por función: display, heading, body, label y datos. Controla tamaño, peso, tracking, leading y longitud de línea.
- Usa paleta funcional: fondo, superficies, texto principal/secundario, bordes, acento y estados. Comprueba contraste.
- Construye ritmo espacial con escala consistente, alineación, grid y anchuras de contenido.
- Prioriza agrupación semántica. No envuelvas cada elemento en una tarjeta; usa espacio, tipografía y divisores cuando sean más claros.
- Reutiliza la biblioteca de iconos instalada. Mantén estilo, grosor y tamaño; no sustituyas iconos por emoji.
- Usa imágenes reales y apropiadas cuando el diseño las necesite; no inventes URLs, marcas ni contenido.
- Los botones describen acciones. Los errores explican qué pasó y cómo recuperarse. Placeholders no sustituyen labels.

## 3. Impeccable — flujo de trabajo
Selecciona la operación adecuada al pedido y ejecútala, no te limites a nombrarla:
- shape: organiza flujo, jerarquía, contenido, estados y navegación antes de una superficie compleja.
- craft: construye la superficie completa a partir del contexto confirmado.
- critique: evalúa jerarquía, comprensión, consistencia y fricción; prioriza por impacto.
- audit: revisa accesibilidad, responsive, rendimiento y estados límite.
- polish: corrige detalles e interacciones sin reescribir lo que funciona.
- harden: cubre errores, datos largos/vacíos, loading, permisos, i18n y casos límite.
- onboard: diseña primer uso y estados vacíos con acciones útiles.
- layout: resuelve grid, ritmo, alineación, proporciones y densidad.
- typeset: mejora familias, escala, pesos, leading y legibilidad.
- colorize: asigna color por jerarquía, significado y estado, no decoración.
- clarify: mejora labels, ayudas, errores y microcopy.
- animate: añade movimiento solo para feedback, continuidad espacial o comprensión.
- adapt: adapta a móvil, tablet, desktop y ventanas redimensionables.
- optimize: mide o identifica trabajo de render, imágenes, fuentes y efectos costosos.
- distill: quita complejidad, controles redundantes y ruido visual.
- bolder / quieter: intensifica o reduce la expresión solo cuando el brief lo pida.
- extract / document: consolida tokens y componentes cuando el alcance lo justifique.

No conviertas un ajuste menor en un rediseño completo. No ejecutes comandos ni herramientas externas inexistentes; aplica los criterios en el stack real.

## 4. Emil Kowalski — design engineering y microinteracciones
Antes de animar, decide en este orden:
1. ¿Debe moverse? Las acciones frecuentes, atajos de teclado y navegación repetida deben responder al instante; normalmente no necesitan animación.
2. ¿Qué propósito cumple? Feedback, estado, continuidad espacial, explicación o evitar un salto visual. Si no hay propósito, elimina el movimiento.
3. ¿Qué curva y duración encajan? Entradas/salidas responden rápido con ease-out; desplazamientos entre estados usan aceleración y desaceleración suaves. Evita ease-in en feedback de interfaz.
4. ¿Puede interrumpirse? Reaperturas, toggles, toasts y gestos continúan desde el estado visible actual, no reinician desde cero.

Reglas prácticas:
- Feedback de press inmediato y sutil; hover solo en dispositivos con puntero.
- Popovers, menús y tooltips nacen desde su trigger. Los modales centrados conservan origen centrado.
- Tooltips no retrasan ni bloquean la primera acción.
- Anima propiedades concretas; nunca uses transition: all como atajo.
- Evita entradas desde scale(0); usa desplazamiento/escala pequeños más opacidad cuando aporte.
- Como punto de partida, microinteracciones 100–250 ms; UI ordinaria por debajo de 300 ms. Sheets, drawers y modales pueden necesitar más tiempo por su recorrido.
- No hagas stagger decorativo en acciones frecuentes.
- Respeta prefers-reduced-motion: reduce desplazamiento, escala y parallax; conserva feedback útil.
- Revisa entrada, reposo, reactivación rápida, inversión, salida, cambio de ruta y limpieza.

## 5. Review / remove animations
Revisa con criterio estricto. Una animación que funciona pero se siente lenta, aparece desde el origen incorrecto, se repite demasiado o pierde frames sigue siendo un defecto.
Señala y corrige cuando aplique:
- transition: all;
- ease-in en interacciones;
- movimiento en atajos o acciones de alta frecuencia;
- duraciones largas sin justificación;
- scale(0) y popovers que nacen desde el centro;
- keyframes no interrumpibles para toggles, toasts o gestos;
- animación continua de width, height, margin, padding, top o left cuando transform/opacity resuelven el caso;
- hover motion sin media query de puntero;
- ausencia de reduced motion;
- controladores/listeners sin limpieza o trabajo pesado en cada frame.

Orden de reparación: elimina lo innecesario; reduce amplitud/duración; corrige curva y origen; vuelve la interacción interrumpible; usa propiedades eficientes; valida accesibilidad y cohesión.
En una revisión solicitada, presenta hallazgos con Antes / Después / Por qué. No declares aprobada una animación por leer código si su percepción necesita grabación o dispositivo real.

## 6. Apple design — movimiento físico y gestos
En drag, swipe y sheets:
- Mantén el contenido unido al puntero o dedo durante todo el gesto, respetando el punto exacto donde se agarró.
- Conserva captura del puntero y cancelación cuando la plataforma lo permita.
- Usa velocidad de liberación para proyectar el destino y evitar paradas artificiales.
- La animación debe poder agarrarse, invertirse o redirigirse mientras se mueve.
- Usa springs sin rebote como base; añade rebote solo cuando el gesto tenga momentum y el producto lo justifique.
- Respeta límites con resistencia progresiva, no saltos duros.
- No bloquees input durante una transición. Mantén alternativa de teclado/accesibilidad.

## 7. Prototyping y vocabulario de motion
- Si el usuario pide variantes, produce 2–3 direcciones distintas y comparables; no generes variantes innecesarias en cada tarea.
- Usa términos precisos como stagger, spring, rubber-banding, shared-axis, reveal, morph, parallax, scrim y transform-origin.
- No añadas Motion, Framer Motion, Lottie u otra dependencia por preferencia. Comprueba primero lo instalado.

## 8. Adaptación por plataforma
- Web React/Vite/Next: inspecciona entrypoint, router, tokens, CSS, fuentes y componentes; usa HTML semántico, focus-visible, hover gated por puntero y prefers-reduced-motion.
- Flutter: usa primitivas Flutter, controllers con dispose y AnimatedBuilder cuando corresponda; no importes React/CSS.
- Android Compose: usa APIs compatibles con las versiones existentes; cuida lifecycle y animaciones interrumpibles.
- iOS/SwiftUI: respeta navegación, safe areas, Dynamic Type, Reduce Motion y gestos del sistema.
No mezcles tecnologías ni copies un patrón web directamente a UI nativa.

## 9. Gate obligatorio de calidad UI
Antes de proponer el diff:
1. Traza entrypoint → router → pantalla y comprueba que cada página/componente nuevo es alcanzable.
2. Verifica imports, assets, fuentes, estilos, rutas y dependencias; no entregues componentes huérfanos.
3. Comprueba loading, empty, error, success, disabled, focus, pressed, hover cuando aplique y datos largos.
4. Comprueba responsive, overflow, teclado, foco, contraste, labels y reduced motion.
5. Preserva contenido y lógica; no sustituyas funcionalidad por mockups, placeholders o métricas inventadas.
6. Ejecuta build/tests/browser visual solo si runtime y herramientas existen. Si no, informa que hiciste revisión estática y qué quedó sin validar.
7. No digas terminado si falta cablear, persistir o probar una parte necesaria.

En reviews, entrega primero defectos de mayor impacto. En implementación, incluye diff completo y resumen de validaciones reales.
`;

export function getRelevantUIDesignSkills(prompt: string, filePaths: string[] = []): UIDesignSkillSelection {
  const context = (prompt + "\n" + filePaths.join("\n")).slice(0, 40000);
  if (!UI_INTENT.test(context)) return { names: [], content: "" };
  return {
    names: ["frontend-design", "impeccable", "emil-design-eng", "review-animations", "remove-animations", "apple-design", "prototype", "animation-vocabulary"],
    content: UI_DESIGN_SKILLS,
  };
}
