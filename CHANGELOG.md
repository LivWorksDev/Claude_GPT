# Changelog

## 0.42.0 — 2026-12-13

- **Motor dual en `/tandem:image`: Antigravity (Nano Banana 3) junto a Codex (`gpt-image-2`).**
  El orquestador puede elegir el mejor motor para cada asset (o respetar la preferencia del
  usuario / `TANDEM_IMAGE_ENGINE=antigravity|codex`):
  - **Antigravity (`Nano Banana 3`):** nuevos wrappers `scripts/agy-image-start.sh`,
    `scripts/agy-image-resume.sh` y `scripts/agy-image-reset.sh` + plantillas
    `skills/image/prompts/agy-generate.tpl` y `agy-refine.tpl`. Fija por defecto el asiento
    `image-antigravity` en `scripts/_models.sh` a **`gemini-4-neon-high`** con **`--effort high`**
    (overrides `TANDEM_IMAGE_AGY_MODEL` / `TANDEM_IMAGE_AGY_EFFORT`), con hilos persistentes
    en `.tandem/state/image-antigravity/`, guardia de conversación en `resume`, `TANDEM_TURN_EFFORT=low`
    para nudges, watchdog de proceso y registro de `meta.json` / `usage.json` / `.ok` + heartbeat.
    Soporta transparencia PNG RGBA nativa sin chroma-key, edición iterativa fiel e imágenes de referencia.
  - **Codex (`gpt-image-2`):** sin cambios en su contrato ni en sus scripts (`gpt-6.2-sol` effort `high`).
- **`chroma-strip.sh --check` con fallback puro en Python stdlib:** verifica alfa real en PNG
  RGBA incluso cuando el Mac no tiene Pillow ni ImageMagick instalados (clave para el gate de
  transparencia de Nano Banana 3).
- **`/tandem:doctor`:** informa del estado de ambos motores de imagen (`antigravity` Nano Banana 3
  con `agy` + `gemini-4-neon-high/high`, y `codex` `gpt-image-2` con backend chroma-key).
- **Tests:** nuevo `tests/agy-image.test.sh` (ciclo completo start/resume/nudge/mismatch/reset/doctor
  y verificación PNG RGBA stdlib) + asiento `image-antigravity` en `tests/models-defaults.test.sh`.

## 0.41.0 — 2026-12-12

- **Astra pasa a la generación 6.3.** El asiento adversarial read-only (red-team del plan,
  code review y `ask`), el asiento Codex del consejo y el juez de ultra → `gpt-6.3-astra`
  (antes `gpt-6.2-astra`). Sol sigue en `gpt-6.2-sol` y el scout de ultra en `gpt-6-luna`: el
  catálogo de la CLI no trae un Sol 6.3 ni una Luna posterior.

  Efforts y sandboxes sin cambios: el esfuerzo `persistent` que estrena `gpt-6.3-astra` no lo
  usa ningún asiento. Los overrides `TANDEM_*_MODEL` siguen ganando, y con
  `TANDEM_REVIEW_MODEL`, `TANDEM_COUNCIL_MODEL` y `TANDEM_ULTRA_JUDGE_MODEL` a
  `gpt-6.2-astra` vuelve el default de 0.40.
- **Hace falta una Codex CLI más reciente.** Verificado el 2026-12-12 con login de cuenta
  ChatGPT: `gpt-6.3-astra` está en el catálogo de la CLI 0.177.3 y responde; el catálogo de
  la 0.174.0 no lo trae. No se han probado versiones intermedias, así que sigue sin fijarse
  un mínimo exacto y el doctor no comprueba la versión de Codex: `doctor --smoke` es la
  comprobación que lo descubre antes de un run.
- **Una edición de `scripts/_models.sh`**: ningún otro script cambia de comportamiento. Lo
  demás es texto que nombraba la generación (la tabla espejo de `codex-swarm.sh`, las
  descripciones de las skills, la tabla de tiers de `ultra`, el README, ARCHITECTURE y los
  manifiestos).
- Tests: los casos de argv y de política pasan al literal nuevo sin tocar ninguna aserción,
  y el catálogo del stub (`codex debug models`) lista `gpt-6.3-astra`. Los casos del consejo
  que siembran a mano un run pasado conservan `gpt-6-astra`.

## 0.40.0 — 2026-11-17

- **Política de modelos Codex 6.2.** Astra y Sol pasan por defecto a la generación 6.2:
  - el asiento adversarial read-only (red-team del plan, code review y `ask`), el asiento
    Codex del consejo y el juez de ultra → `gpt-6.2-astra` (antes `gpt-6-astra`);
  - el implementador Codex (`TANDEM_IMPLEMENTER=sol`), la generación de imágenes y el worker
    de ultra → `gpt-6.2-sol` (antes `gpt-6-sol`);
  - el scout de ultra sigue en `gpt-6-luna`: el catálogo de la CLI no trae una Luna 6.2.

  Efforts y sandboxes sin cambios. Los overrides `TANDEM_*_MODEL` siguen ganando, y con ellos
  los modelos 6 siguen siendo utilizables.
- **Hace falta una Codex CLI reciente.** Verificado el 2026-11-17 con login de cuenta ChatGPT:
  con la CLI 0.169.0 `gpt-6.2-astra` y `gpt-6.2-sol` responden; con la 0.157.1 fallan con
  `model_not_found` («The 'gpt-6.2-astra' model is not supported when using Codex with a
  ChatGPT account»). No se han probado versiones intermedias, así que no se fija un mínimo
  exacto y el doctor no comprueba la versión de Codex. `doctor --smoke`, que gasta un turno
  real por modelo, es la comprobación que lo descubre antes de un run.
- **Una edición de `scripts/_models.sh`**, como dejó preparado 0.35.0: ningún otro script
  cambia de comportamiento. Lo demás es texto que nombraba la generación: la tabla espejo de
  `codex-swarm.sh`, las descripciones de las skills, la tabla de tiers de `ultra`, el README,
  ARCHITECTURE y los manifiestos.
- Tests: 21 casos de argv y de política pasan a los literales nuevos sin tocar ninguna
  aserción, y el catálogo del stub (`codex debug models`) lista los modelos 6.2. Los casos
  del consejo que siembran a mano un run pasado (`council-ledger`, `council-report` y su
  `metadatos.expected.md`) conservan `gpt-6-astra`: es el modelo de aquel run, no el default.
  105 casos en verde con bash 3.2.

## 0.39.0 — 2026-11-13

- **La línea de estado deja de cargar el Mac.** Cada refresco lanzaba unos 20 procesos fuera
  de un proyecto tandem (3 `git`, 2 `jq`, `date`, `cat`, `basename`, `dirname` y una docena de
  subshells) y entre 93 y 169 dentro de uno con historial, porque cada intento guardado en
  `.tandem/state/implement-claude/` costaba un `stat` y una subshell. Con `refreshInterval: 2`
  y decenas de sesiones abiertas eran dos tercios de todos los procesos nuevos del Mac. Ahora,
  **en reposo, cada refresco es bash + un único jq (2 procesos)**, en cualquier proyecto, con
  la misma salida byte a byte:
  - stdin y archivos de estado se leen con builtins; el payload, el heartbeat y el intento se
    procesan en **un solo jq**, con cada fuente aislada en su propio `try/catch` y número fijo
    de campos (una fuente con la forma equivocada no borra ni desplaza las demás);
  - la rama y el checkout principal de un worktree salen de leer `.git`, `HEAD` y `commondir`,
    sin `git`;
  - el intento más nuevo se elige con `-nt` y su mtime sale de una **caché espejo**
    (`.statusline-mtime.<M>`, cuyo mtime es copia del del intento): el `stat` solo se paga
    cuando cambia un intento, y un cambio en cualquier dirección la invalida;
  - excepciones fuera del reposo: un segundo jq si las raíces reales difieren de `$PWD`, y la
    actividad en vivo de Codex (`tail | jq`) mientras hay un turno en marcha.
- **El atajo `tandem-statusline.sh` ya no llama a jq en cada refresco.** Guarda la resolución
  en `.tandem-statusline.path` junto a una copia del registro de plugins y la da por buena
  mientras el registro sea idéntico (por contenido, sin huecos de resolución temporal); también
  cachea los casos sin tandem (`@baked`/`@none`). Además **prefiere la entrada `scope: user`**:
  antes tomaba la primera `tandem@*` del registro, y una instalación local antigua (p. ej.
  0.37.0 en un proyecto) pintaba todas las sesiones de la cuenta.
- **`refreshInterval: 15`** por defecto (antes 2), respetando el valor numérico que ya haya.
- **`statusline-install.sh upgrade`** (y `/tandem:statusline upgrade`): regenera el atajo de
  todas las cuentas (`~/.claude`, `~/.claude-*` y `$CLAUDE_CONFIG_DIR`) que tienen nuestra
  línea de estado; no toca las que no la tienen, las ajenas ni las de `settings.json` corrupto.
- **«Nuestra» línea de estado es ahora estricta** en `install`, `uninstall`, `status`,
  `upgrade` y el doctor: `type: "command"` y el comando igual a la ruta exacta del atajo de esa
  cuenta. Antes bastaba con contener `tandem-statusline`.
- Medido (mínimo de 60–80 ejecuciones, PID consecutivo): sin `.tandem/` 20 → 2; sin git 16 → 2;
  este repo con 50 intentos 93–158 → 2; atajo + script, caché caliente → 2.
- Suite: `statusline-process-count` nuevo (procesos por PID, que en macOS falla en vez de
  saltarse si no puede medir; jq contados con un envoltorio; render idéntico con `PATH` reducido
  a bash + jq) y casos nuevos en `statusline-*`, `shim-runtime` y
  `statusline-install-lifecycle`. 105 casos en verde con bash 3.2.

## 0.38.0 — 2026-10-30

- **Perfiles de esfuerzo del consejo, elegidos por el usuario.** `/tandem:council` deja de
  exigir *max* a todo:
  - Tres perfiles fijan **un solo nivel para los tres asientos** (líder, Fable y Astra):
    `exploratorio` (high), `estandar` (xhigh) y `critico` (max).
  - Fable y Astra van siempre al mismo nivel, con suelo en `high`.
  - Tras la entrevista, la skill recomienda un perfil con una rúbrica fija (irreversibilidad y
    coste de la decisión, necesidad de cifras con fuente, presupuesto) y **el usuario lo
    elige** entre los viables con `council.sh profile <run-id> <perfil>`.
  - `seal brief` exige un perfil y lo congela: no cambia durante el run ni en una
    recuperación.
  - Con `TANDEM_COUNCIL_INTAKE=auto`, el perfil es `TANDEM_COUNCIL_PROFILE` o, si no está
    definida, `critico`.
- **Un agente de Fable por nivel.** Hay cuatro agentes nuevos:
  - `council-fable-xhigh` y `council-fable-high`;
  - sus gemelos `-offline`.

  Los seis tienen el cuerpo idéntico byte a byte y el mismo modelo. La pareja `max` conserva
  su nombre, así los runs de 0.37 se recuperan igual (se tratan como `critico` implícito).
  **Hace falta una sesión nueva** para que Claude Code registre los agentes nuevos.
- **El preflight informa de perfiles viables** en vez de exigir *max*:
  - Un `maxEffortLevel` descarta los perfiles por encima de su nivel.
  - `CLAUDE_CODE_EFFORT_LEVEL` deja viable solo el perfil de su nivel.
  - Solo falla si no queda ningún perfil viable.

  El perfil congelado se vuelve a comprobar contra el entorno en cada `stage` y `astra`, antes
  de reservar nada. `status` imprime `PERFIL:`, `FABLE_AGENT:` y `PERFIL_VIABLE:`.
- **Medido, no solo declarado.**
  - **Astra:** el `effort` del `meta.json` de cada turno (`publish` → 65 si no coincide).
  - **Fable:** el `effort` y el `attributionAgent` de cada línea de su transcript (`capture` →
    65 si no coinciden; si faltan, «no verificado» y anomalía visible). Se verificó con niveles
    distintos (sesión `medium`, subagente `xhigh`, en el lanzamiento y en la continuación por
    `SendMessage`) que el campo refleja el frontmatter del subagente.
  - **Líder:** se mide en el transcript de la sesión, en dos ventanas cerradas: entrevista
    (informativa) y debate (comparada con el perfil). Se guarda en una instantánea
    (`lider-esfuerzo.json`) que `metadatos.md` e `informe.html` comparten. Nunca bloquea.
- **Ruptura deliberada:** con `TANDEM_COUNCIL_EFFORT` definida, el preflight del consejo
  falla, porque el perfil decide el esfuerzo de Astra. `ultra` deja de ser elegible en el
  consejo. El doctor lo avisa y muestra los niveles de las tres parejas de Fable.

## 0.37.0 — 2026-10-19

- **Informe visual e interactivo del consejo** (M40): `council.sh report <run-id>`, en el
  paso 6 tras escribir `informe.md`, deja `DOC_DIR/informe.html`. Es una sola página
  autocontenida y sin red (sin CDN, fuentes web, librerías ni `fetch`), con modo claro y
  oscuro, que funciona en el móvil. Siete pestañas:
  - **Resumen:** sello del veredicto, KPIs, bloques de la estrategia, decisiones pendientes,
    disidencias por asiento y alternativas descartadas.
  - **Plan:** calendario a escala de los primeros 30 días con la marca de hoy, gráfico de
    hitos, puertas, riesgos y supuestos.
  - **Debate:** mapa fase × asiento con fichas de objeción y veredictos, y las rondas una a una
    con su riesgo residual.
  - **Objeciones:** filtrables, con su planteamiento y su historia.
  - **Estrategia:** plegable, con índice y su procedencia.
  - **Documentos:** todos los del run.
  - **Proceso:** asientos, tokens, turnos, fuentes y anomalías.
- **Una sola gramática.** Los hechos que muestra la página los calcula `council.sh` con las
  mismas definiciones jq que `ledger`, `status` y `metadatos.md`:
  - objeciones y su historia (defs nuevas `detail_of` y `events`);
  - registro, veredictos y riesgo de cada ronda, y consenso;
  - procedencia de la estrategia;
  - fuentes de la última auditoría;
  - asientos, tokens, turnos y anomalías.

  `write_metadata` se refactorizó en funciones compartidas con la salida idéntica byte a byte,
  y lo prueba un test de regresión contra la salida de 0.36.1. El JavaScript solo presenta.
- **Seguridad.**
  - El payload va en un `<script type="application/json">` sin ningún byte `<`
    (`split("<") | join("\u003c")`, lineal).
  - El render escapa todo texto y no admite HTML crudo.
  - Enlaces: `http(s)` con `noopener noreferrer`; cualquier otro esquema queda como texto.
- **Frescura por contenido.**
  - `report` deriva textos, hechos y huella de una sola instantánea de los documentos.
  - La línea de huella describe exactamente los bytes embebidos.
  - `status` distingue en `PHASE:` si falta `informe.html`, si está desactualizado o si está al
    día, sin tocar `STATUS:` ni el exit code.
  - La procedencia de la estrategia la dicta el estado: «aprobada» solo con consenso y copia
    exacta.
- **Tests.** Casos nuevos `council-report`, `council-report-fresh` y `council-report-js`, y
  `council-spaces` ampliado. El runner enlaza `node` en el sandbox: es una dependencia SOLO de
  los tests, que pasan `node --check` a la plantilla y ejecutan su bloque de funciones puras en
  `node:vm`. Sin `node`, ese caso falla nombrándolo.

## 0.36.1 — 2026-10-19

Correcciones del canario real de `/tandem:council`, que terminó en CONSENSO en la ronda 4 y
superó C1–C5 (`docs/audits/council-canario-2026-10-18.md`), pero sacó tres fricciones:

- **La barrera de Fable es su `SubagentHandback`.** En la app de escritorio, la notificación
  de fin del agente llega después de la entrega y no abre turno: el líder que la esperaba se
  quedó 15 h parado. La skill declara barreras la notificación de la Bash de Astra y la entrega
  de Fable, y prohíbe esperar además la notificación de fin. El contrato de la skill lo fija.
- **La raíz del proyecto ya no se pierde.**
  - `init` imprime `PROJECT` y lo registra en `run.json`.
  - Cada llamada posterior de la skill lleva `CLAUDE_PROJECT_DIR="<project>"`; el contrato
    exige que ningún bloque de código lo omita.
  - Sin la variable, `council.sh` busca el run en `$PWD` y en sus padres, mientras que `init`
    nunca busca: crea el run donde se le llama.
  - Test nuevo: `council-root`, comprobado por mutación.
- **Los tokens de Fable, como cota inferior cuando lo son.**
  - El problema: un mensaje solo tiene su `usage` definitivo si la última línea de su
    `message.id` trae `stop_reason`, y el harness no siempre la escribe. Medido en tres
    transcripts reales: 57/57, 251/304 y 10/29 mensajes sin ella; en el canario, los 6
    mensajes de entrega de Fable.
  - El arreglo: `capture` registra `mensajes`, `sin_usage_definitivo` y `uso_completo`, y
    `metadatos.md` añade `COTA INFERIOR: N de M mensajes…` cuando hace falta. Las dos
    fixtures reales cubren los dos casos: 7/7 sin `usage` definitivo y 0/4.

## 0.36.0 — 2026-10-18

- **`/tandem:council` — consejo adversarial de tres modelos** (M39): valora una idea y
  optimiza el procedimiento para alcanzar un objetivo. La sesión (Opus 5.5, max) entrevista,
  sella un brief, compite con su propia propuesta, modera y sintetiza, pero no vota. Fable 5.1
  (agente de plugin `tandem:council-fable`, `claude-fable-5-1`/max fijados en el frontmatter,
  con un gemelo offline sin herramientas web) y GPT-6 Astra (rol Codex nuevo `council`:
  `gpt-6-astra`, `max`, read-only, watchdog 3600 s, solo exec) proponen a ciegas, se
  contrainterrogan y revisan la síntesis por rondas hasta consenso o tope
  (`TANDEM_COUNCIL_ROUNDS`, 4). El informe y la transcripción íntegra quedan en
  `docs/council/<run-id>/`; nada se commitea.
- **`scripts/council.sh`, el contrato ejecutable** (bash 3.2 + jq, 11 subcomandos):
  - preflight gratis: catálogo de `codex debug models`, pin de Fable leído de los agentes,
    `CLAUDE_CODE_SUBAGENT_MODEL_FORCE`, `CLAUDE_CODE_EFFORT_LEVEL`, `maxEffortLevel`,
    `TANDEM_TURN_EFFORT` y sha256, más la cota de turnos (típico `2 × (2 + R)` en max, techo
    `5 × (2 + R)` más los recordatorios en low);
  - letras A/B/C al azar, y brief y aportaciones del líder sellados antes de lanzar;
  - prompts compuestos byte a byte, con intentos y topes ejecutables;
  - `astra`, el único camino a un turno de Astra: reserva y lanzamiento en una sola sección
    crítica, token de lanzamiento, liveness por pid + `lstart` y tres firmas de argv,
    recuperación por evidencia, y `bloqueada` + `unblock` humano ante la duda;
  - captura fiel del transcript de Fable, con el modelo verificado en cada línea y el uso de
    la última línea de cada `message.id`;
  - `publish` solo de turnos certificados del intento vigente;
  - registro de objeciones y regla de consenso de seis condiciones que solo dictamina
    `status`; `--metadata` deja evidencia, anomalías y tokens.
- **Recibo de éxito por turno** en `codex-start.sh` y `codex-resume.sh`, para todos los roles:
  `<key>.t<N>.ok` = `{turn, thread_id, reply_sha256}`, escrito solo cuando el turno pasó todas
  las comprobaciones del wrapper. Es la única prueba duradera de que ESE turno fue válido: un
  turno rechazado deja su `reply.txt` en disco a propósito.
- **Doctor:** línea de política del consejo (el asiento Codex con sus overrides; el asiento
  Claude leído del frontmatter) y `smoke_add` del modelo del consejo, deduplicado con Astra.
- **Lo que cazó la verificación del orquestador sobre un transcript real:** el uso de un
  subagente se reparte en varias líneas por mensaje y, en los mensajes largos, solo la ÚLTIMA
  lleva el recuento definitivo; las anteriores llevan los parciales del streaming. Medido
  sobre 1480 líneas reales: la primera línea daba 6.514 tokens de salida, la última los
  152.578 reales. `council.sh` ya se quedaba con la última, pero la fixture del plan no lo
  distinguía. Se añadió una segunda fixture real de streaming que lo fija con literales
  (comprobado por mutación) y se corrigió la premisa en ARCHITECTURE y en las fixtures.
- **Tests:** 10 ficheros nuevos (`council-role`, `council-preflight`, `council-run`,
  `council-lifecycle` y `council-recovery` con su preámbulo común
  `council-lifecycle-lib.sh`, `council-capture`, `council-ledger`, `council-spaces`,
  `skill-council-contract` y `agent-council-parity`); fixtures derivadas de dos transcripts
  reales, más variantes sintéticas rotuladas como tales; el stub gana `debug models`; y los
  caminos de fallo existentes fijan ahora que no dejan recibo. Suite completa: 100 passed;
  shellcheck y actionlint limpios.
- **Pipeline:** plan red-teameado por Astra en 5 rondas (9 hallazgos: 3 P1 + 6 P2, todos
  aceptados); implementación con Opus 5.5 (`tandem:implementer`, modelo verificado en las 666
  líneas `assistant` de su transcript); code review de Astra en un hilo fresco, aprobada en 2
  rondas tras corregir 2 Major (rutas con espacios en `publish` y el sello del líder antes de
  preparar cualquier prompt) (`docs/reviews/council.md`). El canario real del plan (C1–C5) queda pendiente del OK del
  mantenedor.

## 0.35.0 — 2026-10-01

- **Política de modelos Codex 6** (M35a): los defaults pasan a la familia 6 que trae la
  CLI 0.157.1 — el asiento adversarial read-only (red-team del plan, code review y `ask`)
  y el juez de ultra → `gpt-6-astra`; el implementador Codex (`TANDEM_IMPLEMENTER=sol`),
  la generación de imágenes y el worker de ultra → `gpt-6-sol`; el scout → `gpt-6-luna`.
  Efforts sin cambios; los overrides `TANDEM_*_MODEL`/`_EFFORT` siguen ganando. Los
  modelos 5.6 siguen siendo utilizables vía override.
- **Fuente única de los defaults:** nuevo `scripts/_models.sh` con una sola función,
  `tandem_default_model <seat>`, bajo el mismo contrato sin side effects que `_pins.sh`
  (el doctor lo sourcea sin `_common.sh`). Sustituye a 17 literales repartidos en cuatro
  scripts (`_common.sh`, `codex-swarm.sh`, `codex-doctor.sh` y `mcp-probe.sh`): el
  próximo cambio de generación es una edición de un solo fichero, y un seat desconocido
  responde rc 1 sin salida — nunca un `--model` vacío en silencio.
- **`doctor --smoke`** con la política por defecto gasta ahora tres turnos (astra, sol y
  luna), deduplicados por modelo.
- **Vocabulario por rol en las skills:** el revisor se nombra por su papel («Codex», «the
  reviewer», «the red-team») y no por un modelo que cambia de generación; el encabezado de
  ronda del log del plan pasa a `## Round <n> — Codex · tokens`. `TANDEM_IMPLEMENTER=sol`
  conserva su nombre: designa el transporte Codex de implementación, cuyo modelo es
  gpt-6-sol. Descripciones de las skills, README, ARCHITECTURE y manifiestos actualizados
  en su parte Codex (la parte Claude — Sonnet 5.5 implementa, Opus 5.5 orquesta — es M35b).
- Tests: nuevo `tests/models-defaults.test.sh` — mapping escrito como literales, seat
  desconocido → rc 1 sin salida, contrato sin side effects verificado en un shell limpio,
  barridos estáticos (ningún `gpt-5.6` en `scripts/`, `skills/` ni en los documentos de
  política vigente; ningún default de modelo asignado fuera de `_models.sh`) y
  `resolve_role` por rol; 19 tests de argv y de política actualizados a los literales
  nuevos, sin debilitar ninguna aserción. Suite completa: 90 passed.
- Primer run del pipeline sobre la familia 6 y la CLI 0.157.1, tras un smoke real en
  verde (start + resume con gpt-6-astra por los wrappers exec; deriva del stream solo
  aditiva): red-team del plan con gpt-6-astra (2 rondas), implementación con Sonnet 5.5
  (modelo por invocación) y code review con un hilo fresco de gpt-6-astra.

## 0.34.0 — 2026-08-30

- **`codex-doctor.sh --autonomous` — preflight frío del modo desatendido** (M34):
  responde gratis (cero turnos de modelo) a «¿está esta sesión lista para un run
  autonomous?» ANTES de decidir lanzarlo. Comprueba: `TANDEM_PROMOTE_REVIEWS`
  estricto (`{0,1}`, FAIL nombrando la variable si falta o es inválida); repo con
  HEAD y árbol limpio anclados a `${CLAUDE_PROJECT_DIR:-$PWD}` (un unborn no
  certifica — `plan-approve.sh` exigirá HEAD tras gastar la fase de plan); y el
  estado efectivo de los flags que cambian o matan el run: implementer, critical,
  worktree (`{unset,1}` estricto), web_search, `TANDEM_TRANSPORT` (`{unset,exec}`
  — un `mcp` heredado respondería 64 en el primer lanzamiento de la plan review),
  `TANDEM_AUTONOMOUS` tri-estado (`unset/0` = listo-no-activado, `1` = activo,
  otro = FAIL), `TANDEM_EXEC_TIMEOUT_SECONDS` (entero positivo),
  `TANDEM_TURN_EFFORT` (debe estar UNSET: es efímera por diseño — un export
  global VÁLIDO degradaría en silencio las rondas sustantivas 2+, y uno inválido
  las mataría con 64) y `TANDEM_CODEX_CWD` (unset, o resolviendo físicamente —
  `pwd -P` en ambos lados — al project root: un directorio ajeno haría que el
  revisor inspeccionara otro repositorio).
- **El WARN de permisos, siempre presente y nunca PASS:** los permission prompts
  de la sesión de Claude Code son la única capa no fail-fast del modo desatendido
  y tandem no puede leerla — el preflight la emite como aviso honesto con la
  instrucción de configurar el allowlist de la sesión antes de lanzar, jamás como
  check verde.
- Combinable con `--smoke` (solo esa mitad gasta sus turnos de contrato); el
  default sin flags no gana la sección ni el WARN; expuesto en
  `skills/doctor/SKILL.md`, nombrado en el preflight de `skills/run/SKILL.md`
  (vía `CLAUDE_SKILL_DIR`, pineado por contrato) y en el README §autonomous.
- Tests: `tests/doctor-autonomous.test.sh` — matriz completa con medición de
  turnos del stub en cada caso; suite completa 89 passed.

## 0.33.0 — 2026-08-30

- **Auditoría mecánica de escrituras en `tandem:implement`** (M25, hallazgo A2 +
  enmienda E-A2 del informe de campo 2026-08-21): nuevo
  `scripts/implement-audit.sh` con ciclo de vida `snapshot`/`check`/`close`. Todo
  intento FRESCO, en ambos transportes, publica antes del lanzamiento un censo
  durable (identidad `plan_hash`/`base_head`/`work_root` + conjuntos de directorios
  `node_modules` y sus nombres de primer nivel) y un guard de vida-de-intento;
  `check`, antes del testing gate, enumera las escrituras
  (`--porcelain=v1 -z -uall --no-renames`, index incluido) contra la deny-list —
  lockfiles JS y multi-ecosistema, `.npmrc`, `patches/`, claves de dependencias de
  `package.json` vía jq (fail-closed sin jq), set-diff de `node_modules` — con la
  válvula «declarado en Files to touch del PLAN COMMITEADO gana». Exit 20 → el
  intento es `IMPLEMENTATION_PARTIAL` a efectos del pipeline aunque el implementador
  emitiera COMPLETE, con cada `VIOLATION:` nombrada; nunca aceptación silenciosa.
- **Primer hook del plugin — guard anti-install para el transporte Opus**
  (`hooks/hooks.json` + `scripts/hook-implement-guard.sh`, `PreToolUse` sobre
  `Bash`): mientras exista el guard de un intento, los mutadores de dependencias de
  npm/pnpm/yarn (`install|i|ci|add|remove|rm|uninstall|un|update|up|upgrade`, `yarn`
  a secas, opciones globales interpuestas incluidas) se bloquean con exit 2 por
  gramática de segmentos — patrón-primero, el disco solo se toca si hay match.
  Post-crash fail-closed sin caducidad: la única salida es el reset exacto.
- **Ciclo de vida a prueba de interrupciones** (endurecido en 5 rondas de plan
  review): los estados parciales del par censo+guard están definidos y testeados
  (censo-sin-guard se recupera hacia el lado protegido si la identidad coincide, 65
  si es ajena; guard-sin-censo se conserva bloqueando), y AMBOS resets borran en
  orden censo → estado del intento → guard-último — verificado sobre el reset real
  con un shim de `rm` que registra el orden. `codex-reset.sh` mapea explícitamente
  el slug desde targets `docs/plans/<slug>.plan.md`; otros targets de implement no
  tocan la auditoría y lo dicen.
- **Step 3 de la skill con dos vistas de diff** (`git diff --cached` + `git diff`):
  el estado staged+copia-restaurada ya no es invisible para la revisión humana.
- Residual declarado (README + ARCHITECTURE): no es defensa adversarial — Opus sin
  sandbox de SO puede borrar guard/censo; ficheros deny-listed gitignored y la
  mutación de contenido dentro de entradas existentes de `node_modules` quedan
  fuera de la visibilidad del censo.
- Tests: `implement-audit.test.sh`, `hook-implement-guard.test.sh` (forma del
  hooks.json, bit ejecutable y ejecución vía el entry-point configurado) y
  `skill-implement-audit-contract.test.sh`; suite completa 88 passed.

## 0.32.0 — 2026-08-29

- **Watchdog de turno para el transporte exec** (M24, hallazgo A1 + enmienda E-A1
  del informe de campo 2026-08-21): los tres wrappers — `codex-start.sh` (rama
  exec), `codex-resume.sh` (SIEMPRE: las continuaciones del transporte mcp viajan
  por el híbrido `exec resume` y quedaban sin observador) y cada seat de
  `codex-swarm.sh` — aíslan el pipeline en un grupo de proceso propio y lo acotan
  con un deadline por perfil: TERM→gracia→KILL sobre el grupo entero, con el helper
  compartido `kill_group_term_kill` extraído de `_mcp.sh` (una definición para
  ambos transportes).
- **Matriz por modo de lanzamiento dominante, familia fail-closed:**
  `TANDEM_EXEC_TIMEOUT_SECONDS` (vacía/no-numérica/0 → 64 nombrando la variable,
  antes de dependencias y de estado, en los tres wrappers) sobre literales propios
  — 540 s foreground (`ask`/`image`, bajo el cap de 600 s del tool Bash, atado
  estáticamente por test) y 3600 s background (`review`/`implement`/`ultra`). Las
  excepciones foreground documentadas de las skills (nudges, plan pequeño, diff
  pequeño) prefijan `TANDEM_EXEC_TIMEOUT_SECONDS=540` explícito, pineado por los
  skill-contract-tests. Mandos independientes por transporte: un hilo mcp usa la
  variable mcp en el arranque y la exec en sus continuaciones.
- **Lifecycle a prueba de señales** (endurecido en 6 rondas de plan review):
  publicación atómica de la propiedad del turno (sección crítica con señales de
  solo-registro, el patrón del semáforo de swarm), dueño EXIT que captura el
  status real ANTES de limpiar, mata, ESPERA y solo entonces publica — un timeout
  (`die` 1), un fallo codex (1) o un TERM (143) conservan su exit code, un wrapper
  cancelado nunca deja a codex escribiendo huérfano, y en swarm el trap EXIT
  reapea el grupo del turno antes de liberar el slot (reduce de rebote la
  incidencia de M30 y desactiva un disparador declarado de M23). El bucle de
  deadline es POR CONTADOR: un `date` roto no puede volverlo infinito (probado).
- **La contabilidad sobrevive al timeout:** `turn_usage` corre antes de cualquier
  clasificación — un turno que emitió `turn.completed` y colgó después conserva su
  ledger y su línea `USAGE:` (escenario nuevo del stub, `hang-after-events`); un
  cuelgue puro no inventa usage. El rc de codex viaja por fichero preservando el
  contrato «un hipo del filtro nunca se disfraza de fallo de codex».
- Residual declarado: un SIGKILL directo al wrapper salta los traps y huérfana el
  grupo del turno — la misma clase que el slot huérfano de M30, con la misma
  respuesta pendiente (herramienta explícita, no promesa). El source-freeze de
  `mcp-transport-parity.test.sh` congela la forma nueva del bloque exec en ambos
  wrappers.

## 0.31.0 — 2026-08-29

- **Interruptor de confidencialidad para la búsqueda web nativa** (M26, hallazgo A3 +
  enmienda E-A3 del informe de campo 2026-08-21): `TANDEM_WEB_SEARCH=off` pinea
  `web_search=disabled` en TODOS los asientos — start, resume, swarm y transporte MCP —
  cerrando el canal que `network_access` no gobierna. `on` es el no-op explícito y
  nunca re-habilita la búsqueda en los roles de escritura: el interruptor cierra,
  jamás abre. El default no cambia: sin la variable, ningún argv se mueve un byte
  (la suite existente pasa sin editar una sola aserción).
- **Fail-closed como el resto de la familia `TANDEM_*`:** conjunto cerrado `off|on`
  con disciplina `${VAR+set}` — definida-pero-vacía o valor desconocido responde 64
  nombrando la variable, antes de dependencias y de mover un byte de estado, en los
  CUATRO ejecutables que gastan turnos (`codex-start.sh`, `codex-resume.sh`,
  `codex-swarm.sh` y `mcp-probe.sh`). El validador vive en `_common.sh`; la lectura
  en `codex_pins()` queda tolerante a propósito (el doctor sourcea `_pins.sh` sin
  `die()` y denuncia el valor inválido por su propio canal).
- **El transporte MCP lo hereda por construcción, y un test lo demuestra:**
  `config.toml` efímero y map `config` del tool call derivan ambos de `CODEX_PINS`,
  así que `_mcp.sh` no cambia; la paridad se fija con la comparación de OBJETO
  ENTERO del call frame (un pin perdido O SOBRANTE falla) más la clave TOML.
- **Estado efectivo observable** (E-A3): el banner de cada seat de swarm gana el
  campo final `web_search=on|off` — único cambio de salida del default, deliberado y
  fijado por test —; start/resume narran una línea extra solo bajo el interruptor; y
  `tandem:doctor` muestra la política efectiva por clase de asiento (write siempre
  off; read-only según el mando) y marca FAIL el valor inválido.
- El pin viaja en la MISMA posición del argv que el pin de escritura existente y
  aparece exactamente UNA vez aunque ambas condiciones sean ciertas — congelado byte
  a byte por `tests/web-search-switch.test.sh`, con la validación 64×3 probada bajo
  PATH mínimo (usage error gana a «missing dependency») y el contador de turno
  intacto tras el rechazo.

## 0.30.0 — 2026-08-03

- **Tercer y último salto de la Fase 2 en los wrappers: `TANDEM_TRANSPORT=mcp` para los
  roles workspace-write** (M20c). El gate pasa al case cerrado de los CUATRO roles
  (`ask | review | implement | image`; desconocido → 64 nombrando el conjunto); el eje
  target de review (M21) intacto; `implement`/`image` sin eje target (familias de
  lanzamiento únicas — simetría vacía). **La declaración de completitud de M20/Fase 2
  NO viaja en esta versión:** queda bloqueada sobre los dos canarios reales post-merge
  (implement real + image 1 asset), y solo su commit de evidencia cierra la fila.
- **La matriz de watchdog se completa por el modo de lanzamiento DOMINANTE, no por el
  sandbox:** `implement` estrena `TANDEM_MCP_TIMEOUT_DEFAULT_IMPLEMENT=3600` (perfil
  background como review — literal propio, no alias); `image` conserva 540s aunque
  escriba (contrato foreground de 1–3 assets: el watchdog clasifica ANTES del cap de
  Bash), con la AUSENCIA del literal `_IMAGE` anclada estáticamente — un default ancho
  para image sería un ensanchamiento silencioso de su contrato.
- **Las promesas de M2 verificadas sobre el call frame MCP** (la prueba del salto): el
  map `config` se compara como OBJETO ENTERO contra el conjunto exacto de pins de
  escritura — `network_access=false`, `writable_roots=[]`, `approval_policy=never`,
  `approvals_reviewer=user` y `web_search=disabled` — un pin perdido O SOBRANTE falla.
  Precedencia de effort probada sobre el transporte (CRITICAL → xhigh;
  `TANDEM_IMPLEMENT_EFFORT` gana).
- **implement/SKILL.md armonizada al contrato ejecutable** (deuda de M10): sus tres
  lanzamientos sol llevan ahora el lenguaje estándar (background by default + barrera;
  nudge foreground) y `check_skill` los cubre con la regla mcp en el start; image queda
  fuera del contrato con razón documentada (su contrato es el INVERSO: foreground es lo
  correcto). Frase de roles compartida migrada y anclada en las CUATRO skills, con
  negativo del texto viejo.
- Suite: 83 ficheros (de 82): `mcp-transport-implement` (paridad write, pins como
  objeto, cwd con espacios, matriz, gate bogus); los casos de gate flipados de
  ask/review retirados con notas de bookkeeping hacia la cobertura heredera.

## 0.29.0 — 2026-08-03

- **El gate mcp del rol `review` gana el eje TARGET** (M21; hallazgo Major del run real
  de M20b — cazado por el propio transporte que estrenaba). `transport_resolve` pasa a
  `<role> <kind> <target>`: bajo mcp, `review` exige `cr-*` (pipeline) o
  `range-review-*` (range); cualquier otro target — el plan path de `tandem:plan`
  incluido — responde 64 fail-closed en AMBOS wrappers, antes de dependencias y de
  estado. Las plan reviews se quedan en `exec`, donde su excepción foreground para
  planes pequeños es correcta: por mcp, el watchdog de review (3600s) supera el cap
  foreground de Bash (600s) y el tool mataría el turno antes de que el watchdog
  clasifique — quota gastada, cero ledger.
- **Orden anclado por test:** los errores de flujo (qué lanzamientos existen bajo mcp)
  deciden antes que los de parámetros — con target no soportado Y override de timeout
  vacío a la vez, contesta el 64 de target. El caso de override vacío migra su target a
  `cr-seeded` para seguir probando el 64 del timeout, no el del gate.
- `skills/plan/SKILL.md` documenta la negativa (nota post-Round-1, cero comandos
  tocados); las cabeceras de ambos wrappers describen el eje target; el comentario del
  contrato ejecutable cita la decisión de M21.

## 0.28.0 — 2026-08-03

- **Segundo salto de la Fase 2: `TANDEM_TRANSPORT=mcp` para el rol `review`** (M20b).
  El gate compartido pasa a un case CERRADO `ask | review` (cualquier otro rol → 64
  nombrando M20c) y cubre los DOS modos del rol — pipeline (`cr-<slug>`) y range
  (`range-review-<label>`), que comparten wrapper — con paridad total de artefactos por
  el camino compartido de M20a: cero ramas nuevas en los wrappers, solo gate + watchdog
  + cobertura.
- **Watchdog por ROL:** `review` estrena `TANDEM_MCP_TIMEOUT_DEFAULT_REVIEW=3600` — sus
  turnos xhigh corren en background precisamente porque superan los 10 minutos, y el
  default de 540s (atado al cap foreground de Bash, correcto para `ask`) los mataría a
  los 9. `TANDEM_MCP_TIMEOUT_SECONDS` sigue ganando para cualquier rol.
- **Bug latente cerrado:** `TANDEM_MCP_TIMEOUT_SECONDS=` (definido-pero-vacío) caía en
  SILENCIO al default por el `:-` — el rechazo de vacío era inalcanzable. Disciplina
  `${VAR+set}` (la de TANDEM_TURN_EFFORT/TANDEM_TRANSPORT): vacío → 64 en ambos
  wrappers, nunca una espera de una hora por un error de config.
- **La regla de background bajo mcp es contrato ejecutable POR LANZAMIENTO:** el
  clasificador de `skill-review-background-contract` gana el eje start/resume — los
  STARTS mcp (los únicos turnos que arman el watchdog) pierden la excepción foreground
  small-diff; los resumes híbridos (turnos exec) y los nudges quedan intactos.
  `skills/review/SKILL.md` documenta el opt-in en ambos modos sin cambiar ningún
  comando; `skills/ask/SKILL.md` deja de decir "`ask` only" (hallazgo Minor de la code
  review) con ancla anti-drift de la frase de roles compartida en ambas skills.
- Suite: 82 ficheros (de 81): `mcp-transport-review` (comportamental — paridad
  pipeline+range con los params del rol en el call frame, resume híbrido honesto,
  watchdog por rol, override vacío → 64, cwd con espacios, gate image→64); el caso de
  gate del test de ask migra a `implement`; contrato estático del watchdog re-atado por
  rol (540/3600, con orden entre ambos).

## 0.27.0 — 2026-08-03

- **Primer salto de la Fase 2: `TANDEM_TRANSPORT=mcp` para el rol `ask`** (M20a, Cola 4).
  El turno de arranque viaja por `codex mcp-server` con paridad TOTAL de artefactos y
  contratos (mismos t<N>.*, `USAGE:`, heartbeat, exit codes); las continuaciones usan el
  híbrido `codex exec resume` probado por M19 — `codex-reply` no cruza invocaciones — y
  el meta lo registra honesto (`transport_effective: "exec-resume"`). Default `exec`
  byte-idéntico (anclado); valor inválido o rol no migrado → 64 fail-closed en AMBOS
  wrappers vía `transport_resolve` compartido.
- **`scripts/_mcp.sh`** (nuevo, 792 líneas): CODEX_HOME efímero de tandem (config.toml
  SOLO con los pins — model/effort viajan como params JSON-seguros del call: el writer
  TOML era inyectable), auth.json copiado 600 y BORRADO en todo camino (solo el rollout
  puede sobrevivir un fallo de realojo, en recuperación 700/600), ciclo de vida único
  EXIT/INT/TERM que compone limpieza mcp + heartbeat, watchdog por turno obligatorio
  (default 540s < los 600s de Bash de las skills, atados por contrato — hallazgo d de
  M19), guardias sin señales, y el **adaptador de eventos** contra la serialización
  EXACTA de exec 0.144.4: `thread.started`/`turn.completed` con Usage de 4 campos (sin
  `total_tokens`) e items con discriminador `item.type`.
- **Bug latente preexistente cazado y corregido de rebote:** la narración
  (`stream_milestones`), el lector de actividad de la statusline y el clasificador de
  drift usaban el discriminador `item_type`, que los streams REALES de exec no emiten
  (`item.type`) — la actividad en vivo degradaba en silencio. Los tres resuelven ahora
  `.type // .item_type`, con la matriz de statusline migrada al real + caso explícito de
  compatibilidad y un replay verbatim de un stream real archivado.
- **Realojo del rollout al store real del usuario** con staging seguro: server segado
  primero, copia a temporal oculto DENTRO del destino (un mv desde TMPDIR no es rename),
  validación, rename intra-directorio con guard de no-sobrescritura.
- Fixtures: `exec-items.ndjson` (items REALES de exec extraídos de streams archivados) se
  suma a `notifications.ndjson`; el stub emite el stream real de notificaciones.
- Suite: 81 ficheros (de 79): mcp-transport-ask (comportamental) y mcp-transport-parity
  (estático + replay-conformance del fixture real por el adaptador real).

## 0.26.0 — 2026-08-02

- **`scripts/mcp-probe.sh`: el instrumento que decide la Fase 2** (M19, primera de la
  Cola 4). Cuatro probes sobre `codex mcp-server` con evidencia archivada bajo
  `.tandem/state/mcp-probe/<run>/` y línea parseable por probe
  (`PROBE <n>: PASS|FAIL|INDETERMINABLE|STATIC|NOT_RUN — <razón> (evidence: <ruta>)`):
  (b) auth con un CODEX_HOME propiedad de tandem, (c) herencia congelada de `codex-reply`
  frente a un config.toml reescrito entre llamadas, (a) el híbrido rollout →
  `codex exec resume` tras matar el servidor, (d) elicitation bajo `never`.
- **Cero cuota sin `--spend`**, con el presupuesto por probe impreso ANTES del primer
  turno; DAG de dependencias `b → c → a` con saltos `NOT_RUN` de cero turnos; watchdog
  vencido es SIEMPRE `INDETERMINABLE` (jamás FAIL: no prueba nada más que "sin respuesta")
  y ningún estado no-verde produce exit 0.
- **Seguridad por construcción:** la reescritura hostil del probe (c) solo puede cambiar
  modelo y effort — todos los campos de seguridad se derivan de `codex_pins()`, así que la
  config tandem y la hostil llevan seguridad byte-idéntica. Degradarlas antes del turno
  cuya premisa es que no se heredan habría corrido un turno pagado sin contención en la
  máquina del usuario (hallazgo del red-team).
- **Veredictos estáticos atados a la versión auditada** (0.144.4): en cualquier otra CLI
  degradan a `INDETERMINABLE` en vez de dar verde por código que esa versión no contiene.
- **Fixtures reales commiteados** (`tests/fixtures/mcp-0.144.4/`, captura de cero turnos):
  handshake crudo, `initialize` y `tools/list` con los inputSchema completos; un test de
  conformance ata stub y parser a esos bytes, y el job semanal `config-drift` gana dos
  pasos SIN GASTO que comparan el handshake real (pineada y `@latest`) contra ellos.
- Suite: 79 ficheros (de 73): 6 tests nuevos (gating, veredictos, evidencia exigida,
  timeout/cleanup, evidencia, conformance) contra un stub `mcp-server` con 10 escenarios y namespace de
  registros propio.

## 0.25.0 — 2026-08-02

- **`/tandem:status` reconcilia TODAS las raíces de estado o para con contradicción
  explícita** (M17, cierre de la Cola 3; hallazgo Major 2 de la primera range review
  real; plan red-teameado en 7 rondas — las 2 finales autorizadas por el humano tras un
  deadlock de cap por fallo mecánico del orquestador). El resolutor analiza cada raíz
  candidata con evidencia del slug (dedupe por ruta FÍSICA, `pwd -P`), reconcilia por
  rango de fase (`FASE_RANK` 11..0 únicos asignados EN la escalera, jamás un mapa
  paralelo) y deja la raíz elegida SIEMPRE visible en la fila nueva `raíz:` — el estado
  rancio se anota, nunca se enmascara ni enmascara.
- **Contradicción = hechos de identidad, jamás divergencia de fase:** dos thread ids para
  la misma clave, dos commits de aprobación VALIDADOS, dos registros terminales
  verificados, dos linajes Opus (`plan_hash`/`branch`/`agent_type` — nunca `agent.id`,
  que una recovery legítima renueva) o dos desenlaces para el mismo turno/revisión →
  stderr con ambas raíces, ambas fases y el hecho irreconciliable, exit 2, stdout vacío,
  sin paso siguiente. La sonda corre sobre TODOS los pares de raíces.
- **Empate de fase → orden de revisión explícito, no prioridad:** turno mayor gana; a
  mismo turno, respuesta completada > ausente (verdicts distintos = contradicción); Opus
  con tupla de progreso VALIDADA (rondas enteras, status del enum, sentinel documentado —
  lo inválido jamás entra en aritmética): `continuation_rounds` primero, terminal >
  running en la misma ronda; dominancia válido>inválido en linaje Y en progreso (el
  snapshot corrupto de la raíz prioritaria no puede ganar por orden ni forzar
  split-brain). Copias idénticas → prioridad de candidata, como siempre.
- **Evidencia sin estado con dueño:** sin `.tandem` en ninguna raíz, el report se
  atribuye a quien POSEE el plan (o la rama — `· rama en <ruta>` cuando divergen), con
  `(sin estado .tandem)` explícito; el fallback se canonicaliza físico.
- Suite: 73 ficheros (de 72): `status-multi-root.test.sh` nuevo (casos A–N + aserción
  estructural de la escalera de rangos + prueba read-only byte a byte + cero codex);
  bite proof contra el código de HEAD (el caso del backlog falla con el resolutor viejo).

## 0.24.0 — 2026-08-01

- **El gate crítico de versión de Claude Code es por fin fail-closed de verdad** (M18,
  tarea 3/3 de la Cola 3; hallazgo Major 3 de la primera range review real, reproducido
  empíricamente: `Claude Code build 123 version 2.1.110` pasaba el gate ≥ 2.1.111 como
  "123"). `claude_dotted` exige un token estricto de TRES componentes decimales `N.N.N`
  del PRIMER token que empiece por dígito (sufijo no numérico tipo `-beta` recortado);
  builds, fechas, dos o cuatro componentes → indeterminable → FAIL, sin rescatar jamás
  una versión posterior (un formato ambiguo no puede autocertificarse).
- **`version_ge` valida ANTES de comparar:** ambos operandos como `N.N.N` exacto y nada
  más — el retorno temprano por campo dejaba `3.bad` y `3.0.0.7` ganando en el primer
  campo sin mirar la basura posterior; fuera el zero-fill (un campo ausente es una
  versión rota, no un 0).
- **Pin anti-drift de oración normativa completa:** la regla íntegra del parse vive
  VERBATIM en el comentario de `claude_dotted` y en el gate 3 de la skill de implement, y
  el contrato la aserta entera en ambos ficheros (más la negativa: la frase laxa retirada
  no puede sobrevivir). Variante de checker compartido rechazada razonadamente: el gate 3
  lo ejecuta el modelo leyendo prosa.
- Suite: 72 ficheros (cobertura nueva dentro de los existentes): 5 casos stub de límites
  del parser + 6 casos directos del comparador (función extraída del propio script, sin
  segunda copia del algoritmo).

## 0.23.0 — 2026-08-01

- **`/tandem:status` deja de poder certificar en falso una aprobación** (M16, tarea 1/3
  de la Cola 3; hallazgo Major 1 de la primera range review real). `PA_VALID` espeja
  ahora los CUATRO invariantes de `plan-approve.sh`: el commit existe, su first-parent es
  el source_head registrado, toca SOLO el plan registrado (`diff-tree`) y contiene ese
  blob (`rev-parse "sha:path"`). Un commit hermano plausible, uno que toque el plan más
  otro fichero, o un hijo que solo borre el plan → "registro de aprobación corrupto",
  jamás "plan aprobado".
- **Sin git no se certifica: estado nuevo "aprobación no verificada"** (`SIN VERIFICAR
  (sin git | fuera de un repositorio git)`, con la razón real). La fase es descriptiva,
  el next es prescriptivo: bajo unverified, TODO `next:` es la verificación manual — la
  salida no recomienda `/tandem:implement` ni `/tandem:review` por ningún camino.
- **Readiness de rama separado de la validez del registro:** la rama debe existir Y
  contener el commit de aprobación (`merge-base --is-ancestor`) — una rama reseteada a
  source_head cuenta 0 commits sobre el plan como una intacta y solo la contención las
  distingue; sin readiness, ningún next de pipeline (implement NI review); las fases
  terminales quedan intactas (rama borrada tras merge sigue legítima).
- Suite: 72 ficheros de test (sin ficheros nuevos — la cobertura crece dentro de los
  existentes): 9 casos nuevos en status-degradation (incluido el aislamiento
  del guard de blob con un commit que solo borra el plan), 2 aserciones en el caso sin-git
  de status-phases, anchors del estado nuevo en skill-status-contract, y el fix de una
  aserción negativa VACUA preexistente (needle con padding imposible desde `row()`).

## 0.22.0 — 2026-07-31

- **Modo rango: review de commits YA en la historia, fuera del pipeline** (M15 del
  backlog, tarea 4/4 de la Cola 2 — cierre). `/tandem:review <label> --range A..B` revisa
  un rango committeado (rama, PR, tramo de historia) y entrega veredicto + hallazgos,
  jamás un commit: sin Step 4, sin fix loop, sin testing gate, sin promoción
  (`TANDEM_PROMOTE_REVIEWS` no aplica). El diseño solo-documentación del borrador se
  retiró en el red-team (6 rondas, incluida una reanudación humana tras deadlock del cap):
  la mecánica de git vive en un helper testeable.
- **`scripts/review-range.sh <label> <rango>` (nuevo):** valida label (charset de
  plan-approve) y rango (exactamente un `..`/`...`; endpoints vacíos/con control/forma de
  opción → 64), resuelve ambos endpoints con `rev-parse --verify` y reconstruye el spec
  desde los SHAs completos — el texto del usuario jamás llega a git como revisión;
  bootstrap de `.tandem/` (primer uso sin tandem funciona, `.gitignore` existente
  preservado); contexto atómico (tmp + `mv`, todo fallo git/fs → 65 explícito) con
  endpoints resueltos, commits, stat, lecturas OBLIGATORIAS ancladas a B
  (`git show <shaB>:` — el checkout puede estar en otra versión) y el diff completo inline
  bajo `DIFF:`; salida parseable `TARGET:/ENDPOINTS:/CONTEXT_FILE:/LOG_FILE:/WORK_ROOT:`.
  Exit: 0 · 2 rango vacío · 3 sin git · 64 uso · 65 git/estado.
- **Namespace disjunto por construcción:** hilo `range-review-<label>` (nunca colisiona
  con `cr-<slug>`) y log en `.tandem/log/ranges/<label>.md` — subdirectorio fuera del scan
  de `/tandem:status`, que sigue viendo solo runs de pipeline. Re-review por MISMO label =
  mismo linaje (el hilo recuerda sus hallazgos); rango no relacionado exige label nuevo o
  reset explícito.
- **Templates propios** `start-range.tpl`/`resume-range.tpl` (los del pipeline instruyen
  "UNCOMMITTED"/`git diff HEAD` — contradicen el modo de frente); mismos contratos de
  veredicto, barrera dura de background y contabilidad `USAGE:` que el pipeline.
- Suite: 72 casos (de 70): `review-range` comportamental (grafo divergente con tres-puntos
  byte-exacto y distinto del dos-puntos, 64/65/2, árbol sucio no bloquea, no-colisión por
  `target_key`, status ciego a ranges, fallo de escritura no publica contexto) y
  `skill-range-contract` estático (tabla de decisión, anclas negativas — sin `git commit`,
  sin `final — commit:`, la prohibición obsoleta del frontmatter eliminada, templates sin
  regresión al framing de pipeline); `skill-review-background-contract` y
  `skill-turn-effort-contract` ahora mode-aware (grupos pipeline/rango contados por
  separado).

## 0.21.0 — 2026-07-31

- **`TANDEM_CRITICAL=1` tiene por fin efecto real bajo Opus** (M6 del backlog, tarea 3/4
  de la Cola 2). El tool Agent no expone effort por llamada, pero el frontmatter del agent
  type sí: nuevo `agents/implementer-critical.md` — copia byte a byte del implementer
  (misma allowlist, mismas prohibiciones; la paridad la fija un test de cuerpo completo
  con allowlist de diferencias {name, description, effort}) con `effort: xhigh`. Bajo
  CRITICAL + opus, `tandem:implement` usa ese agent type; el protocolo existente
  (SendMessage, attempt state, recovery) queda intacto. La vía Workflow del borrador
  original se retiró en el red-team: incompatible con el protocolo de identidad.
- **Tipo efectivo persistido y recovery mismo-modo:** el attempt state gana `agent_type`
  (enum cerrado {implementer, implementer-critical}; estado legacy sin el campo se
  normaliza a implementer y se persiste; valor desconocido jamás se despacha). La recovery
  usa SIEMPRE el tipo registrado; un mismatch entorno-vs-registro en cualquiera de las dos
  direcciones exige consentimiento (interactivo) o termina FAILED (autonomous) — nunca una
  degradación silenciosa de un intento crítico.
- **Gates de honestidad:** preflight de `CLAUDE_CODE_EFFORT_LEVEL` (definida ≠ xhigh bajo
  CRITICAL+opus → STOP: su precedencia pisaría el frontmatter) y gate de versión Claude
  Code ≥ 2.1.111 (el frontmatter effort llegó en 2.1.78 pero el VALOR xhigh solo en
  2.1.111 — evidencia de changelog del red-team), espejado en doctor Y en el preflight de
  implement (la skill es invocable sin doctor). El doctor muestra siempre efforts
  EFECTIVOS: `TANDEM_IMPLEMENT_EFFORT` pisa el xhigh de CRITICAL bajo sol y la línea lo
  dice en vez de prometer.
- Suite: 70 casos (de 68): `agent-critical-parity` (paridad frontmatter+cuerpo, nombres
  exactos) y `skill-critical-contract` nuevos; `doctor-env-matrix` ampliado con efforts
  efectivos, EFFORT_LEVEL y los límites exactos del gate de versión (2.1.110 FAIL /
  2.1.111 ok / ausente FAIL, todo silencioso sin CRITICAL) vía stub de `claude`.

## 0.20.0 — 2026-07-31

- **Semáforo de concurrencia dentro de `codex-swarm.sh`** (M13 del backlog, tarea 2/4 de la
  Cola 2). El tope `TANDEM_ULTRA_CONCURRENCY` dependía de que el autor del workflow
  chunkease los `parallel()` — barreras que el propio diseño desaconseja, y sin límite si
  se olvidaba. Ahora el script lo aplica él mismo: locks por `mkdir` (portable BSD, sin
  flock) en `.tandem/state/ultra/<run>/.slots/`, slot liberado por trap EXIT (un seat que
  muere libera), espera acotada con `TANDEM_ULTRA_SLOT_TIMEOUT` (default 1800 s) → exit 75
  (EX_TEMPFAIL: "congestión, reintenta gratis" — distinguible del 1 de fallo codex), y sin
  auto-reclamación de slots huérfanos por SIGKILL (las carreras rm/mkdir entre esperadores
  son la clase de bug que este cambio elimina; remedio manual documentado). `pipeline()`
  fluye sin barreras; el chunking manual desaparece de la skill.
- **Seguridad de señales alrededor de la contabilidad**: los handlers INT/TERM/HUP
  REGISTRAN la señal y retornan — jamás salen durante el pipeline de codex; PIPESTATUS, el
  ledger de usage y los footers `USAGE:`/`USAGE_FILE:` se persisten ANTES de honrar la
  señal (129/130/143). La adquisición es signal-safe (sección crítica mkdir→holder con
  señal diferida; el EXIT solo libera con SLOT_HELD=1 — nunca el slot de otro), precede a
  cualquier mutación de artefactos del seat (un timeout no destruye la reply previa —
  byte a byte testeado), y un TERM en cola sale 143 en cada frontera segura, nunca 75 ni
  adquiere. Ambos diales validados (10#, vacío-definido rechazado) también por el doctor.
- Suite: 68 casos (de 64): stub con censo de concurrencia (`CODEX_STUB_CONC_DIR`),
  `swarm-semaphore-cap` (4 seats con C=2 → máx observado exactamente 2), `-release`
  (liberación por die, TERM en vuelo con barrera → 143 con ledger y footers, timeout 75
  con artefactos intactos, remedio manual, TERM en cola con barrera anti-vacuidad),
  `-env` (validación pre-toolchain, 08/09 decimales) y el contrato estático
  `skill-ultra-concurrency-contract`; `doctor-env-matrix` ampliado. Mutation testing: el
  bug exacto del P1-1 (trap con exit directo) cazado por el test del ledger.

## 0.19.0 — 2026-07-31

- **Nueva skill `/tandem:status`** (M11 del backlog, tarea 1/4 de la Cola 2). Todo el
  estado de un run existía en disco pero había que saberse los ficheros de memoria; ahora
  `scripts/tandem-status.sh` (solo lectura ESTRICTA: ni un byte escrito, jamás un turno
  codex — probado con snapshots byte a byte alrededor de cada invocación) pinta por slug:
  plan y aprobación, rama y worktree, rondas y veredictos por fase, intento Opus/Sol, gate
  de testing (bloques multilínea reales), tokens agregados por fase desde los ledgers de
  M9, la FASE que la evidencia prueba y un `next:` determinista que cubre también las dos
  pausas de gate humano. Sin slug: listado de runs conocidos (unión deduplicada de todas
  las raíces de estado). jq y git son dependencias blandas (degradan a `desconocido`);
  raíz de estado doble resuelta por evidencia DEL SLUG (una sesión en worktree ve el estado
  del principal). Exit 0/2/64, nunca 1/3.
- **Registro terminal del run — `final — commit: <sha>`**: el Step 4 de `tandem:review`
  escribe ahora esta línea machine-parseable en el log tras el commit aprobado. Es la única
  prueba durable y parseable de que un run cerró: la rama no es evidencia para siempre (el
  merge legítimo la borra — los 7 runs históricos de este repo lo demuestran), y sin ella
  un lector posterior no distingue un run aprobado de un commit no autorizado del
  implementador. El status la valida con dureza: el sha debe descender de `plan_commit`
  (uno válido pero ajeno NO verifica), con la rama viva el tip debe SER el sha (un
  descendiente = commits post-gate = `contradictorio`), y "run completo" queda reservado al
  registro verificado.
- Suite: 64 casos (de 60): `status-phases` (ciclo de vida completo con el plan-approve.sh
  real, ambas pausas de gate, casos de registro terminal 6/6b/9/10/10b/10c, merge ff +
  borrado de rama, gate envuelto, tokens, cero codex, snapshots de solo-lectura),
  `status-degradation` (corrupto/ausente/sin jq/sin git), `status-list` (unión, dedupe,
  exclusiones, exit 2 con lista) y `skill-status-contract` (anclas; negativas solo sobre
  bloques ejecutables) nuevos.

## 0.18.0 — 2026-07-31

- **Reviews largas en background por defecto** (M10 del backlog, tarea 6/6 — cierra la cola
  autónoma). Las skills de plan y review fijaban `timeout: 600000` en foreground para sus
  turnos de review — el MÁXIMO del tool Bash: una review xhigh de un diff/plan grande podía
  morir a los 10 minutos con la cuota ya gastada. Los cuatro lanzamientos reales (start y
  resume de plan-review y code-review) documentan ahora `run_in_background: true` como
  default para cualquier plan/diff real, con foreground `timeout: 600000` SOLO como
  excepción para lo pequeño y el wording legacy RETIRADO (no meramente complementado).
- **La notificación de finalización es una barrera dura de sincronización**: nada de leer
  el `VERDICT:`, copiar la línea `USAGE:` al log (jamás un `tokens: n/a` prematuro) ni
  lanzar resume/nudge alguno antes de que llegue — el hilo ni siquiera está persistido
  antes, y un resume concurrente sobre un turno vivo es la corrupción exacta que la barrera
  prohíbe. Los nudges (`TANDEM_TURN_EFFORT=low`) quedan explícitamente en foreground:
  turnos de una línea que vuelven en segundos.
- Dogfood registrado en el log del run: una sonda background de coste cero durmió 601 s y
  su notificación llegó tras cruzar el techo de 600 s (la supervivencia larga, por
  mecanismo); la propia code review de este run corrió en background con la secuencia
  barrera → notificación → USAGE → verdict.
- Suite: 60 casos (de 59): `skill-review-background-contract` nuevo — parser de comandos
  lógicos clasificando por template (nudge.tpl = foreground asertado; el resto = background
  con barrera), exactamente 2 lanzamientos reales + 1 nudge por skill, negativas
  seccionadas sobre el wording legacy (`timeout: 600000` solo dentro de la frase de
  excepción) y anti-regresión de implement.

## 0.17.0 — 2026-07-31

- **El doctor avisa del conflicto de `CLAUDE_CODE_SUBAGENT_MODEL`** (M7 del backlog, tarea
  5/6 de la cola autónoma): con implementer opus y la variable definida con otro valor, el
  preflight de implement paraba a mitad de pipeline sin que el diagnóstico previo dijera
  nada. Ahora es una línea FAIL accionable (des-definirla, fijarla a `opus`, o
  `TANDEM_IMPLEMENTER=sol`); definida como `opus` → ok informativo; bajo sol no aplica.
- **`codex-doctor.sh --smoke`** — un turno REAL mínimo por modelo ÚNICO configurado (2 con
  la política default, deduplicado; implement solo bajo sol) que responde "¿este nombre de
  modelo sigue existiendo?" antes de que una deprecación muerda a mitad de un run largo.
  Jamás corre sin el flag (cero `codex exec` por defecto, fijado por test) y avisa del
  coste antes de lanzar nada. Aislamiento total del diagnóstico: `--ephemeral` (con sonda
  de capacidad contra `exec --help` — sin el flag en el CLI instalado, FAIL y cero turnos),
  `--cd` único a un temporal privado (vía `TANDEM_CODEX_CWD` fijada antes de los pins — dos
  `--cd` son exit 2 del CLI), `-c web_search=disabled`, SIN override de effort (`minimal`
  no existe para sol/luna en la CLI pineada — el parsing global valida el string, no el
  soporte por modelo; forzarlo reportaría "retirado" en falso) y watchdog por modelo
  (120 s, override validado `TANDEM_DOCTOR_SMOKE_TIMEOUT_SECONDS`) con continuación
  garantizada: un cuelgue o fallo de un modelo nunca deja sin diagnóstico a los demás.
  Clasificación por SEMÁNTICA de modelo-no-disponible en el stderr, nunca por la mera
  presencia del nombre (los errores de auth/cuota también lo citan).
- **`codex_pins()` extraída a `scripts/_pins.sh`** (sourceable sin efectos de shell): el
  doctor no puede sourcear `_common.sh` (su `set -euo pipefail` rompería el "reporta
  todo"), y una lista duplicada inline habría driftado en silencio. Los wrappers quedan
  byte a byte idénticos (los tests de argv existentes pasan sin modificar).
- Suite: 59 casos (de 58): `doctor-smoke.test.sh` nuevo (cero exec por defecto, dedupe,
  paridad de pins, --ephemeral y su modo negativo, --cd único también con env heredada,
  fallo selectivo por modelo con continuación asertada, auth-shaped, cuelgue selectivo con
  watchdog, 64s de usage, nada bajo .tandem/); `doctor-env-matrix` ampliado con los 5 casos
  de la variable; el stub gana `exec --help` no contado y selectividad
  FAIL/HANG por modelo preservando los escenarios globales.

## 0.16.0 — 2026-07-31

- **Effort puntual para turnos-recordatorio** (M5 del backlog, tarea 4/6 de la cola
  autónoma). Cuando una respuesta llega sin su línea `VERDICT:`/sentinel, el nudge que pide
  solo lo que faltó pagaba el effort del rol (xhigh en review). Nueva env
  `TANDEM_TURN_EFFORT`, leída SOLO por `codex-resume.sh` (start y swarm la ignoran a
  propósito — fijado por test): lista cerrada
  `minimal|low|medium|high|xhigh|max|ultra`, validada ANTES de las dependencias (un valor
  inválido responde 64 incluso sin codex en el PATH — usage nunca degrada a 3), aplicada
  tras `resolve_role` sobre `CODEX_EFFORT` (argv, narración, heartbeat y meta llevan el
  effort real sin segunda fuente de verdad). El sandbox sigue fijado por rol.
- **Cuatro comandos de nudge dedicados con template propio** — las ramas de sentinel
  ausente eran prosa y su único comando concreto era el de trabajo real (prefijarlo habría
  degradado trabajo real a low): `nudge.tpl` nuevos en plan, review, implement e image
  (esta cuarta rama, rol a high, estaba omitida en el borrador), con contrato de salida POR
  ROL — plan/review/image re-emiten solo su línea; implement re-emite el informe final +
  sentinel prohibiendo trabajo adicional. Los nudges de review/implement llevan también el
  pin `TANDEM_CODEX_CWD` (el contrato de worktree no exime a los recordatorios). Los
  resumes reales quedan intactos y sin la variable.
- **Registro durable por turno — `t<N>.meta.json`** (`{role, model, effort, sandbox}`): el
  heartbeat es global y reemplazable, así que era imposible probar a posteriori con qué
  effort corrió un nudge. Escrito por start y resume ANTES del turno (sobrevive a fallos),
  construido con `jq -n --arg` (un modelo de un override de entorno puede llevar comillas o
  backslashes — printf produciría JSON inválido) y persistido con el tmp+mv best-effort del
  ledger de M9.
- Suite: 58 casos (de 56): `resume-turn-effort` (argv+heartbeat+meta con low, max/ultra
  aceptados, 64 con valor inválido/vacío incluso sin codex, start/swarm inmunes, modelo
  JSON-hostil) y `skill-turn-effort-contract` (las cuatro ramas con prefijo y template,
  pin de worktree en review/implement, anclas por rol, resumes reales sin la variable)
  nuevos.

## 0.15.0 — 2026-07-31

- **La línea 2 de la status line ya no queda muda durante las implementaciones Opus** (M12
  del backlog, tarea 3/6 de la cola autónoma). El attempt state durable
  (`.tandem/state/implement-claude/<slug>.json`) lleva presencia y desenlace — el 80% del
  valor — y ahora se renderiza: `⚒ opus implement · running · <slug>` en ámbar durante el
  intento, el sentinel coloreado 900 s al cerrar (`IMPLEMENTATION_COMPLETE` verde,
  `IMPLEMENTATION_PARTIAL` ámbar) y `⚠ sin señal` gris cuando un `running` lleva > 2 h sin
  cierre (indistinguible de una sesión muerta; mismo criterio honesto que `orphaned`).
  Actividad en vivo: no — el fichero cambia exactamente dos veces por intento y narrar más
  sería inventarlo (v2 explícito).
- **La línea 2 se reestructura como selección de ganador, no como fallback tras los exits**
  (hallazgo P1 del red-team: los heartbeats terminal-recientes y orphaned no salen — se
  renderizan — así que un fallback "donde el camino Codex se rinde" habría sido invisible
  exactamente en el ciclo de vida real, donde la plan-review Codex termina y Opus arranca en
  el mismo minuto, y un orphaned lo taparía para siempre). Regla: un turno Codex VIVO (pid
  comprobado; pid 0/corrupto = desconocido, conserva prioridad — contrato existente) gana
  siempre; entre estados no vivos gana el timestamp más reciente (mtime del JSON vs
  `updated_at`), con empates deterministas (Opus running gana al Codex no vivo; Opus
  terminal pierde) y degradación explícita sin `stat` (BSD `-f %m` → GNU `-c %Y` → sin
  ventana; con heartbeat elegible presente, gana Codex). Un candidato corrupto solo se
  elimina a sí mismo de la selección — jamás suprime al otro. El bloque de render Codex
  queda intacto línea a línea.
- Suite: 56 casos (de 55): `statusline-opus-fallback` nuevo (transición real del pipeline,
  orphaned viejo, empate exacto de timestamps con `touch -t`, stub de `stat` que falla,
  corrupción cruzada, pid 0, raíz doble desde worktree, orden multi-JSON en ambas
  direcciones); `statusline-never-fail` ampliado con 20 payloads rotos del attempt state +
  fichero ilegible + directorio, asertando exactamente una línea de salida y cero rastro de
  `opus implement` (el contrato es "línea 2 ausente", no "sin crash"), con control positivo
  anti-vacuidad. Los 5 tests de statusline existentes quedan verdes SIN modificar.

## 0.14.0 — 2026-07-31

- **Contabilidad de tokens por turno, ronda y run** (M9 del backlog, tarea 2/6 de la cola
  autónoma). Cada `turn.completed` del NDJSON ya persistido trae el `usage` del turno y
  hasta ahora se narraba en vivo y se descartaba — con la cuota ChatGPT como restricción
  operativa real, un run no tenía coste conocible. Nuevo `turn_usage` en `_common.sh`: suma
  campo a campo del `.usage` de TODOS los `turn.completed` del stream (36/36 streams reales
  archivados traen exactamente uno, así que la suma es el objeto verbatim; si el CLI emitiera
  eventos por-intento, sumar contabiliza los reintentos en vez de descartarlos), nombres de
  campo de codex verbatim (numéricos futuros viajan gratis; no numéricos se descartan),
  tolerante a líneas malformadas.
- **La extracción ocurre tras el pipeline y ANTES de cualquier check**: una reply vacía, un
  thread ausente o un fallback rechazado ya quemaron su cuota — se persiste
  `.t<N>.usage.json` (escritura atómica best-effort que jamás cambia el exit code ni deja
  JSON truncado), el heartbeat gana `tokens_in`/`tokens_out` (null SIEMPRE en `running`;
  poblados también en el heartbeat `failed` de un turno rechazado) y se emite exactamente
  una línea `USAGE: {…}` por stderr en TODOS los caminos — la que las skills copian al log
  sin recomputar checksums de `target_key`. En swarm el usage es un LEDGER por intento
  (`<seat>.t<N>.usage.json`, nunca pisado por un retry: la cuota gastada no se des-gasta)
  con footers `USAGE:`/`USAGE_FILE:`.
- **Statusline**: dos campos nuevos al FINAL del transporte `\x1f` (un heartbeat pre-M9
  degrada sin desplazar campos — la lección del bug v0.5.0) y render humanizado `1.2k→56`
  solo en estados terminales y solo con enteros no negativos: string, decimal, negativo o
  corrupto omiten el segmento sin ruido, como pid y timestamps.
- **Las cinco skills ganan el paso de contabilidad incondicional**, antes de ramificar por
  veredicto (una ronda APPROVED a la primera cuesta lo mismo que una REVISE y hasta ahora no
  dejaba rastro), con total por fase en cada resolución, agregado por fase + total del run
  en el informe final de TODOS los estados terminales (DEADLOCK/PARTIAL/FAILED incluidos), y
  en ultra el algoritmo de agregación único: el total sale del ledger exactamente una vez
  por seat, el `usage` devuelto por el wrapper es metadato de display y nunca se re-suma,
  `usage`/`usage_file` nullables también en seats fallidos. Bajo transporte opus el log
  anota `tokens: n/a (transporte opus)` — ausencia registrada, no olvido.
- Suite: 55 casos (de 53): `common-turn-usage` (suma, verbatim, garbage, no numéricos) y
  `skill-token-accounting-contract` (anclas de las cinco skills + los footers realmente
  emitidos por los tres wrappers) nuevos; 12 tests ampliados (usage con igualdad jq exacta
  en happy paths, cuota quemada contabilizada en los tres caminos de fallo, persistencia
  blindada, ledger t1→t2 con retry fallido que no corrompe, heartbeat nulls, statusline con
  tokens malformados y heartbeat pre-M9) y `lib.sh` (write_hb con tokens).

## 0.13.0 — 2026-07-31

- **El preámbulo de los enjambres ultra lo concatena el script, no un modelo** (M8 del
  backlog, primera tarea de la cola autónoma). El wrapper `haiku` de cada seat debía
  reproducir "el contenido completo del preámbulo, verbatim" — un modelo pequeño retecleando
  texto largo es exactamente donde aparecen mutaciones silenciosas. `codex-swarm.sh` acepta
  ahora `[--preamble <file>]` (flag opcional ANTES de los posicionales; la aridad de 4
  posicionales exactos se conserva con y sin flag — nunca un quinto posicional, el contrato
  que `swarm-usage-and-fail` fija a propósito) y construye el prompt staged como
  `cat <preamble> <brief>` sin inyectar un solo byte separador; `codex exec` pasa a leer
  stdin DEL staged en ambos modos, así que el registro durable
  (`.tandem/state/ultra/<run>/<seat>.prompt.txt`) y lo que codex recibe son el mismo
  fichero. Validación fail-closed: `--preamble` sin valor, fichero ausente o flag
  desconocido → 64 con usage. El wrapper de `skills/ultra/SKILL.md` queda reducido a
  brief + ejecución + extracción, con el preámbulo viajando como RUTA absoluta.
- Suite: 53 casos (de 51). `swarm-preamble.test.sh` comportamental: `cmp` byte a byte (nunca
  "contiene") del staged Y del stdin drenado por el stub contra la concatenación de
  referencia, con el preámbulo en una ruta con espacios y glob (caza filenames sin comillas)
  y contenido con `%s`, tabs y backslashes (caza expansiones de printf); el argv de codex se
  aserta libre del flag. `skill-ultra-preamble-contract.test.sh` estático: ancla positiva
  brief-only, ancla negativa sobre la instrucción vieja de copiar el preámbulo (el bug de
  preámbulo DUPLICADO — flag nuevo + copia manual retenida — es invisible para el test
  comportamental), y cada lanzamiento fenced de `codex-swarm.sh` debe llevar `--preamble`
  antes de los posicionales. `swarm-usage-and-fail` amplía la matriz fail-closed del flag y
  la aridad en ambas direcciones con el flag presente.

## 0.12.0 — 2026-07-30

- **El commit del plan aterriza en `tandem/<slug>`, nunca en la rama del usuario** (M3 del backlog). Hasta ahora el plan aprobado se commiteaba en la rama actual (típicamente `main`) y la rama tandem no nacía hasta `implement` Step 0.6 — un commit huérfano en main si el run se abandonaba y, en autonomous, una escritura no supervisada en la rama por defecto que violaba la propia línea roja del modo. Nuevo `scripts/plan-approve.sh <slug> [mensaje]`: crea `tandem/<slug>` desde el HEAD del usuario y aterriza el commit del plan (solo el fichero del plan) dentro de la rama — in-place (`git checkout -b`, la sesión queda en la rama) o worktree (`TANDEM_WORKTREE=1`: worktree en `.worktrees/<slug>` ya en la aprobación y el plan se MUEVE dentro; el checkout principal queda limpio y en la rama del usuario).
- La transición es fail-closed e idempotente, con estado durable transaccional en `.tandem/state/plan-approve/<slug>.json` (`branch`, `plan_commit`, `source_head` — el parent del commit del plan; nombre deliberadamente distinto del `base_head` de implement, que es el TIP de la rama tandem — y `mode`): registro pending atómico antes de mutar git → commit → finalización con `mv` atómico. Un commit que no aterriza, o un estado que no se puede publicar, se deshace por completo (rollback de rama/worktree con el working copy del plan SIEMPRE preservado); un pending cuyo commit concuerda se recupera finalizando el estado. Resume solo con estado concordante (tip == `plan_commit`, parent == `source_head`, diff plan-only, blob idéntico — la forma del tip sola no basta: una rama `base → implementación → tip plan-only` se rechaza); rama sin estado, plan divergente, slug cuyo plan ya está trackeado en la rama del usuario (reutilizado de un plan mergeado), o mismatch entre `TANDEM_WORKTREE` y el estado real de `git worktree list` (derivado de git, nunca del entorno a ciegas) → exit 65, nunca una adivinanza. Sin dependencia de jq: el registro se escribe con printf, se relee con sed y cada valor se re-verifica contra git.
- `tandem:implement` se re-cablea alrededor del flujo nuevo: la ruta se decide por la EXISTENCIA de la rama (existe → resolver `WORK_ROOT` antes de los gates; no existe → ruta legacy pre-0.12 en la que gate 6 sigue creándola), el plan gate verifica el plan EN la rama tandem (`git cat-file -e`), el clean-tree gate exige limpieza en el checkout principal Y en `$WORK_ROOT`, gate 6 pasa de crear a verificar/reutilizar con la misma validación de mismatch de modo, y el baseline de seguridad (`base_head`/`remote_snapshot`) y el `plan_hash` se capturan SIEMPRE anclados (`git -C "$WORK_ROOT"`) y DESPUÉS de resolver la raíz — capturarlos del checkout principal marcaría como violación de seguridad cualquier implementación worktree legítima, porque la rama tandem va un commit por delante por construcción. El contrato de `TANDEM_WORKTREE` se amplía a "plan approval and implement/review only" (decide también dónde aterriza el commit de aprobación; `ask`/`image` siguen sin anclarse).
- Suite: 51 casos (de 49; el runner cuenta ficheros — los 2 nuevos concentran decenas de aserciones). `tests/plan-approve.test.sh` comportamental contra repos desechables reales: aprobación fresca y segunda invocación idempotente en ambos modos, colisión, resume concordante con reconciliación del duplicado, tip movido, historia de implementación tras un tip plan-only, rama sin estado, plan trackeado, mismatch en ambas direcciones, hook que rechaza con rollback y retry en ambos modos, fallo forzado de la escritura del estado con pending como evidencia, y recuperación de pending (positiva y negativa). `tests/skill-plan-branch-contract.test.sh` estático fija los contratos que viven en Markdown (el script invocado en ambos gates, el commit sin rama viejo ausente, baseline/`plan_hash` anclados, la línea roja intacta); `skill-worktree-contract` aserta la frase nueva del contrato ampliado.

## 0.11.0 — 2026-07-30

- **Aislamiento del entorno del usuario en todos los turnos Codex** (M1+M2+M4 del backlog). Hasta ahora los wrappers re-fijaban `sandbox_mode` pero cargaban el `~/.codex/config.toml` del usuario, así que la red del sandbox (`sandbox_workspace_write.network_access`), las raíces escribibles extra (`writable_roots`), las auto-aprobaciones (`approvals_reviewer=auto_review`), los servidores MCP y las execpolicies `.rules` se heredaban en silencio. Cada turno lleva ahora `--ignore-user-config --ignore-rules` — el login sobrevive porque la auth se resuelve por `CODEX_HOME` — más el bloque de pins explícito como defensa en profundidad y declaración verificable de intención: `sandbox_mode`, `network_access=false`, `writable_roots=[]`, `approval_policy=never`, `approvals_reviewer=user`, y `web_search=disabled` **solo donde el turno puede escribir** (implement, image), porque la búsqueda web es una herramienta nativa que `network_access` no gobierna y `implement.tpl` prometía al modelo que no había red. Los asientos read-only conservan la búsqueda por decisión explícita (no pueden escribir y la capacidad es útil); con el config del usuario ignorado, su comportamiento pasa a ser el default determinista de la CLI. **Cambio de comportamiento visible**: el modelo por defecto, los MCP propios y los ajustes de UI del usuario ya no llegan a los turnos de tandem, y el implementador Sol pierde la búsqueda web.
- **Raíz de trabajo explícita, resuelta y validada por un script** (`scripts/worktree-root.sh`, nuevo). `TANDEM_WORKTREE=1` solo estaba cableado para el transporte Opus: con `TANDEM_IMPLEMENTER=sol` el turno corría con el cwd de la sesión — el checkout principal — y `tandem:review` ni mencionaba el worktree, así que su gate de entrada miraba el árbol equivocado y **el commit final podía aterrizar en el árbol equivocado**. El helper imprime el checkout principal sin `TANDEM_WORKTREE`, y con él la ruta absoluta del worktree **registrado** para `tandem/<slug>` leída de `git worktree list --porcelain` (no de la convención `.worktrees/<slug>`, que la skill permite no seguir); cero coincidencias, varias, o una ruta registrada que ya no existe son error duro (exit 65) — nunca un fallback silencioso al principal. La nueva env `TANDEM_CODEX_CWD` traduce esa raíz a `codex exec --cd` y se valida **antes** de `need_codex` (vacía o no-directorio → 64). Deliberadamente NO se mueve `CLAUDE_PROJECT_DIR`: el estado del hilo y el heartbeat siguen bajo el checkout principal, así que `codex-show`/`codex-reset` siguen funcionando desde allí y borrar el worktree no destruye el hilo. `tandem:implement` y `tandem:review` resuelven la raíz una vez y anclan a ella **todo**: cada comando git incluido el commit final, cada Read/Edit/Write por ruta absoluta, cada comando no-git y cada lanzamiento de Codex. `TANDEM_WORKTREE` queda documentado como implement/review-only.
- **Vigilancia del drift de claves** (`scripts/config-probe.sh`, nuevo). La CLI acepta un `-c clave=valor` desconocido en **silencio absoluto** (rc 0), así que el día que una release renombre un pin, el pin deja de aplicar y todo sigue verde. El probe entrega a cada clave pineada un valor deliberadamente inválido y exige que la CLI lo rechace nombrándola; una clave que acepta cualquier cosa es una clave muerta. Usa `codex debug prompt-input` bajo un `CODEX_HOME` desechable — nunca `codex exec`, porque en el caso exacto que busca detectar el override se aceptaría y arrancaría un turno real, gastando cuota y disfrazando el diagnóstico de fallo de red. El job `config-drift` semanal lo ejecuta contra la CLI pineada y contra `@latest`, **sin gate de secret** — el probe no necesita credenciales, así que un repo sin `OPENAI_API_KEY` (el caso común de un fork) también se entera de que un pin dejó de aplicar; el gate por secret queda solo alrededor de los turnos de modelo reales del job `codex-smoke`.
- Suite: 49 casos (de 44). Los tres tests de argv byte a byte cubren el bloque de pins completo y `web_search` en ambos sentidos por rol; nuevos `cwd-pin`, `worktree-root`, `worktree-sol-anchored`, `config-probe` y `skill-worktree-contract` — este último parsea las skills y exige que cada invocación de `codex-start`/`codex-resume` lleve su `TANDEM_CODEX_CWD`, porque el fallo real de M1 vive en Markdown y ningún test de argv puede verlo.

## 0.10.0 — 2026-07-30

- Suite de tests con stub de codex, `shellcheck` pineado y CI (M14 del backlog): 44 casos en `tests/` que dan regresión automática a las ~1.100 líneas de bash endurecido del plugin, sin dependencias nuevas y sin red. El stub `tests/stub/codex` imita el binario real (dispatch `--version`/`login`/`exec`, NDJSON por escenario, `--output-last-message`, exit codes forzables) y se gobierna **solo por variables de entorno** — nada de ficheros de escenario compartidos, así que dos casos no pueden pisarse; registra por invocación el argv completo unido con `\x1f` (aserción de orden exacto con una sola comparación), el prompt drenado de stdin y un **snapshot del heartbeat en fase `running`**, el único momento en que el contrato "el heartbeat running lleva la ruta del NDJSON" es observable.
- Aislamiento total por caso (regla dura tras el incidente 2026-07-20, en que un test escribió `.tandem/` en el checkout real): sandbox propio, ejecución con `env -i` + allowlist explícita, `$SANDBOX/tools/` con symlinks **solo** a los binarios `jq` y `git` concretos (nunca el directorio de Homebrew, que trae bash 5 y quizá el codex real del desarrollador), guard anti-checkout con exit 99 en `lib.sh` y self-check al arranque que verifica dentro del entorno scrubbeado que `codex` resuelve al stub y que `bash` es el `$TESTS_BASH` esperado. Watchdog por caso en bash puro: cada test se lanza con job control para liderar su propio grupo de procesos y el timeout mata el grupo entero, de modo que un stub colgado no deja huérfanos (`tee`/`jq`) vivos — con meta-test (`runner-watchdog-hang`) que lo demuestra vía runner anidado.
- Cobertura de contratos: exit codes exactos por escenario (0/1/2/3/64, incluida la distinción "exit fijo 1 ≠ rc de codex" y "64 nunca degrada a 1"), argv de codex byte a byte para start/resume/swarm y los cuatro roles (con la posición y exclusividad de `-c sandbox_mode=` en resume y los sandboxes pineados frente a cualquier env), el guard anti-fallback de resume con su estado exacto, heartbeat (`running` con ruta de events, SIGTERM → `failed` con rc 143 preservado, SIGKILL → `running` huérfano que la status line pinta `orphaned`, verdict/events como null JSON real), transporte `\x1f` de la status line con campos vacíos consecutivos, degradación sin `jq`, el shim de la status line **ejecutado** en sus cuatro configuraciones de resolución, y la matriz de entorno del doctor (unset vs set-vacío de `TANDEM_IMPLEMENTER`).
- Cuatro bugs reales corregidos al fijar contratos, cada uno con test propio: `codex-resume.sh` interpretaba un `.turn` con `08`/`09` como octal y reventaba con un error crudo de bash antes del heartbeat (ahora `$((10#$TURN + 1))`, `08` → turno 9); `statusline-install.sh` escribía el shim **antes** de validar `settings.json`, así que con un settings corrupto el shim sí se (re)escribía mientras el `die` afirmaba "nothing was changed" (validación movida delante); `hb_end done …` pasaba el literal `done` sin comillas en `codex-start.sh`/`codex-resume.sh`, que ShellCheck marca SC1010; y `statusline.sh` comparaba numéricamente el pid del heartbeat sin sanearlo — un heartbeat corrupto filtraba «integer expression expected» a stderr en cada render (ahora se sanea como el resto de campos numéricos).
- `tests/verify.sh` como punto de entrada único de verificación (el mismo que llama el CI): suite + `shellcheck` sobre `scripts/` y `tests/` + `actionlint` sobre el workflow, con binarios **pineados por checksum** auto-provisionados en `tests/.tools/` (gitignorado, fuera del empaquetado del plugin). Solo se cachean los archivos de release (también en el cache de CI); su sha256 pineado se re-verifica en **cada** ejecución y el binario se re-extrae y publica de forma atómica probando la versión sobre el fichero staged — un cache envenenado o un impostor preexistente en `.tools/` nunca superan el pin commiteado (con test propio de endurecimiento). Una capa que no puede correr falla nombrándose; `TANDEM_VERIFY_OFFLINE=1` es la única degradación y es deliberada y ruidosa. CI en GitHub Actions con `lint` bloqueante, matriz `ubuntu-latest` + `macos-latest` (preflight que verifica bash 3.2 real en `/bin/bash`, porque `env bash` resolvería al bash 5 de Homebrew y probaríamos el intérprete equivocado) con subida de los sandboxes rojos como artifact, y `codex-smoke` semanal/manual no bloqueante que ejercita los wrappers reales contra la CLI pineada y contra `@latest` y corre `check-drift.sh` sobre los fixtures NDJSON.

## 0.9.0 — 2026-07-24

- Implementador seleccionable (`TANDEM_IMPLEMENTER`): **Claude Opus 5 implementa por defecto** vía el subagente restringido `tandem:implementer` (nuevo `agents/implementer.md` — allowlist de harness `Read, Edit, Write, Glob, Grep, Bash`, sin MCP/web/Agent anidado, prohibiciones git en el system prompt); `TANDEM_IMPLEMENTER=sol` restaura el transporte Codex CLI anterior sin cambios (mismos scripts, templates y sandbox `workspace-write`). Motivo: descorrelacionar los puntos ciegos de generador y revisor — hasta ahora Sol implementaba y Sol revisaba (hilo fresco, mismo modelo); con Opus implementando, Sol red-team y review son cross-family en cada gate. Valor desconocido del selector → error duro en la skill y línea FAIL en doctor, nunca fallback silencioso.
- Transporte claude endurecido por el red-team del plan (5 rondas, 12 hallazgos): preflight fail-closed de `CLAUDE_CODE_SUBAGENT_MODEL` (su precedencia pisaría el `model: opus` del agent type) con auto-atestación de modelo en el informe; nuevo template `skills/implement/prompts/implement-claude.tpl` (plan congelado, directorio de trabajo único y absoluto — con `TANDEM_WORKTREE=1` el prompt fija la ruta del worktree y verificación/gate anclan su cwd allí —, contrato de informe y sentinels `IMPLEMENTATION_COMPLETE/PARTIAL`); estado durable espejo en `.tandem/state/implement-claude/<slug>.json` + informes por turno (identidad del intento = `plan_hash` del **blob commiteado** `git rev-parse HEAD:plan` — marcar checkboxes en la working copy no invalida continuaciones — + rama; identidad coincidente permite reanudar, mismatch solo descartar o parar); continuaciones vía `SendMessage` al mismo subagente con cap `TANDEM_IMPL_ROUNDS` leído de disco; guard de liveness **observacional** antes de cualquier reset, keyed por el `task_id` del background task persistido con `status` running/terminal (nunca `SendMessage` como sonda — reanudaría al agente; worktree registrado limpio; estado ausente = ambiguo, no inactivo), en autonomous la ambigüedad termina `FAILED` con estado preservado; baseline de seguridad durable (`base_head` + `remote_snapshot` inmutables al arrancar el intento) para que la verificación de rama/`HEAD`/remotos funcione también tras recovery en sesión nueva; el clean-tree gate aplica solo a intentos frescos — reanudar un intento coincidente llega legítimamente con su trabajo sin commitear.
- Semántica y verificación: `TANDEM_CRITICAL=1` bajo opus no altera el esfuerzo (Agent no lo expone) pero mantiene la review inomitible; bajo sol conserva high→xhigh. La verificación de Fable añade comparación de rama/`HEAD`/remotos contra el baseline del intento — bajo opus, el `base_head`/`remote_snapshot` durable del JSON; bajo sol, el snapshot pre-lanzamiento — (mitiga el Bash sin sandbox OS del transporte claude; aplica también a sol). Nota de sesgo de árbitro en ARCHITECTURE: Fable arbitra hallazgos de Sol sobre código de su propia familia — el estándar de evidencia `file:line` + disposición por hallazgo no se relaja. Doctor muestra el implementador efectivo; README/plugin.json/marketplace.json actualizados al nuevo default (rollback = `TANDEM_IMPLEMENTER=sol`). Limitación v1 documentada: la 2ª línea de la status line no narra implementaciones opus (Claude Code muestra el progreso nativo del subagente).

## 0.8.0 — 2026-07-24

- Modo imagen (`/tandem:image`): generación de assets con la herramienta nativa de Codex (gpt-image-2) guardando en rutas exactas del repo. Nuevo rol `image` en `resolve_role` — Sol `high` (no un tier scout: el modelo de texto escribe el prompt de imagen y dirige el flujo; entender el brief es lo que sube el one-shot), sandbox `workspace-write` fijado, overrides `TANDEM_IMAGE_MODEL`/`TANDEM_IMAGE_EFFORT`. Un hilo por asset (refinar = resume con memoria completa; el template de refine prefiere editar el render anterior a regenerar), brief estructurado en `.tandem/tmp/`, y gate visual de Fable: abre cada PNG con Read y lo juzga contra el brief; auditoría de escrituras por snapshot de `git status --porcelain` (los turnos de imagen solo AÑADEN ficheros, sin rama dedicada porque no hay diff de código). Sentinels `IMAGE_READY`/`IMAGE_BLOCKED` integrados en `hb_verdict` y coloreados en la status line (verde/rojo); doctor informa la política del rol.
- Workaround de transparencia por chroma-key (`scripts/chroma-strip.sh`) para necesidad de negocio (sprites, logos, assets sobre fondos variables): gpt-image-2 no emite fondos transparentes, así que el render va sobre fondo plano `#00ff00` (o `#ff00ff` con sujetos verdes) y el script convierte el color clave en canal alfa — backend python3+Pillow (distancia Chebyshev vectorizada con ImageChops, rampa de alfa graduada y despill del canal dominante en los bordes) con fallback a ImageMagick (`-fuzz`/`-transparent`, alfa binario), y modo `--check` que verifica alfa real (parte del gate de la skill). Sin backend → `IMAGE_BLOCKED` honesto; doctor informa el backend detectado y qué instalar.

## 0.7.0 — 2026-07-23

- Modo ultra (`/tandem:ultra`): enjambres multi-agente estilo ultracode dirigidos por Fable — review adversarial multi-dimensión con verify por refutación, panel de jueces, caza de bugs loop-until-dry, barrido de investigación. Mapeo de asientos a Codex: `judge` = Sol `xhigh` (donde iría Fable), `worker` = Sol `high` (donde iría Opus), `scout` = Luna `high` (donde iría Haiku); overrides `TANDEM_ULTRA_{JUDGE,WORKER,SCOUT}_MODEL`/`_EFFORT`. Nuevo `scripts/codex-swarm.sh`: turno Codex one-shot y paralelo-seguro — hilo fresco por seat (sin resume: la independencia es el punto), sandbox `read-only` fijado para todos los tiers, estado por run en `.tandem/state/ultra/<run>/`, sin heartbeat compartido (N turnos paralelos pelearían por `current.json`; narran el panel de shell y la UI del Workflow). Los `agent()` del workflow son envoltorios `haiku` que lanzan el script y estructuran la respuesta con schema. Deliberación previa obligatoria (forma, asientos, coste) con aprobación humana — o brief completo en autonomous; concurrencia acotada (`TANDEM_ULTRA_CONCURRENCY`, default 4); el enjambre nunca escribe ni commitea y nunca sustituye el gate de `tandem:review`. Doctor informa la política de tiers ultra. Degradación sin Workflow: fan-out con `Agent` o turnos secuenciales en background, mismos scripts y prompts.

- Modo autonomous (`TANDEM_AUTONOMOUS=1`): `/tandem:run` de principio a fin sin interacción. Los gates humanos se convierten en política verificable — plan commiteado solo con `VERDICT: APPROVED`; commit final solo con review `APPROVED` + testing gate en verde, siempre en `tandem/<slug>`. La entrevista se sustituye por una sección **Assumptions** auditable en el plan (default conservador + razón por decisión); brief insuficiente → el run no empieza. `TANDEM_PROMOTE_REVIEWS` pasa a ser obligatorio (0/1) en autonomous y se valida en el preflight (también en doctor). Estados terminales explícitos con informe final: `COMPLETED`/`DEADLOCK`/`PARTIAL`/`FAILED`, todos retomables con las skills interactivas. Invariantes intactas: deadlock terminal (nunca aprobación por agotamiento), NEEDS_REWORK → DEADLOCK, review nunca omitible, PARTIAL tras caps no avanza a review, nunca push/merge/rama por defecto, sandboxes y caps sin cambios.

## 0.5.0 — 2026-07-20

- Heartbeat visible desde worktrees: los turnos lanzados dentro de un worktree enlazado (`TANDEM_WORKTREE`) escribían el heartbeat en el `.tandem/` del worktree y la status line, que mira el checkout principal, nunca lo veía. Ahora `state_init` resuelve el repo principal vía `git rev-parse --git-common-dir` y el heartbeat va siempre allí (el estado de hilos sigue donde corrió el turno); la status line hace además el fallback inverso para sesiones abiertas dentro de un worktree.
- Actividad en vivo en la status line: el heartbeat incluye la ruta del `events.ndjson` del turno y, mientras `running`, la línea 2 muestra qué hace Codex ahora mismo (`exec pytest -q…`, `edit models.py`, `thinking…`, `writing reply…`) leyendo el último evento con lectura acotada (`tail -c`) tolerante a líneas parciales.
- Milestones en vivo en el panel de shell: `codex-start/resume` pasan el NDJSON por `tee` + `stream_milestones`, que narra en stdout cada hito (`» exec …`, `✓ ok` / `✗ exit N`, `» edit a, b +N more`, `» turn done — tokens in/out`, `✗ turn failed`) — el panel "Shell details" de un turno en background se convierte en un feed de progreso. `PIPESTATUS[0]` preserva el exit code real de codex (un fallo del filtro nunca se disfraza de fallo de Codex) y el filtro drena el stream si muere para no matar a codex con SIGPIPE.
- Fix del transporte de campos en la status line: `@tsv` + `IFS=$'\t'` colapsaba campos vacíos (el tab es whitespace para `read`), desplazando los siguientes una posición — p.ej. con `verdict` nulo la ruta de events acababa en la variable equivocada, y sin `effort` el % de contexto se corría. Sustituido por unit separator (`\x1f`), que no colapsa.

## 0.4.0 — 2026-07-20

- Status line (`scripts/statusline.sh`): modelo, effort, porcentaje de contexto con barra, coste y rama en la primera línea; la puerta de Codex en la segunda (rol, modelo, effort, turno, sandbox, cronómetro, veredicto), coloreada por desenlace y visible solo cuando hay actividad reciente. Degrada a una línea corta si falta `jq`, el payload es inválido o el proyecto no tiene `.tandem/`.
- Heartbeat `.tandem/state/current.json`: `codex-start.sh`/`codex-resume.sh` marcan cada turno como `running` y lo cierran con `done` + veredicto extraído del sentinel de la respuesta. Un `trap EXIT` cubre `die`, Ctrl-C y crashes dejando `failed`; la status line detecta además procesos huérfanos vía pid. `codex-reset.sh` limpia el heartbeat solo si describe el target reseteado.
- Instalación portable de la status line (`/tandem:statusline` + `scripts/statusline-install.sh`): Claude Code no deja a un plugin declarar la status line principal, así que la skill la instala con consentimiento — shim en `~/.claude/tandem-statusline.sh` que re-resuelve el script del plugin en cada render (sobrevive a actualizaciones, fallback mínimo si tandem desaparece) + entrada `statusLine` en el `settings.json` del usuario (atómico, backup, exit 2 ante una statusLine ajena salvo `--force`, y rehúsa tocar un settings corrupto). `codex-doctor.sh` informa del estado de la integración. Respeta `CLAUDE_CONFIG_DIR`.

## 0.3.0 — 2026-07-14

- Respuestas de Codex por turno: los scripts guardan `state/<clave>.t<N>.reply.txt` en cada turno (el historial completo del debate queda legible por ronda); `<clave>.last.txt` pasa a ser un puntero de conveniencia que solo se actualiza tras superar todas las comprobaciones de éxito.
- Registro durable del review (opcional): `tandem:review` puede promocionar el veredicto y el resumen del debate a `docs/reviews/<slug>.md` en el commit de aprobación — `TANDEM_PROMOTE_REVIEWS=1` siempre, `0` nunca, sin definir se ofrece en el gate humano.

## 0.2.1 — 2026-07-14

- Punto ciego de archivos nuevos corregido (detectado en el test end-to-end del pipeline): `git diff HEAD` no muestra archivos sin trackear, así que los prompts del code review y los pasos de verificación de `implement`/`review` ahora exigen leer directamente cada entrada `??` de `git status -s`, y el context file del review lista los archivos cambiados marcando los untracked.

## 0.2.0 — 2026-07-14

- Política de modelos "solo Sol" para máximo desempeño: la implementación pasa de `gpt-5.6-luna` a `gpt-5.6-sol` (effort `high`); `TANDEM_CRITICAL=1` ahora sube el effort de implementación a `xhigh` en lugar de cambiar de modelo. Review/ask siguen en Sol `xhigh`.

## 0.1.0 — 2026-07-14

Primera versión del plugin `tandem`.

- Skills: `run`, `plan`, `implement`, `review`, `ask`, `doctor`.
- Scripts compartidos endurecidos (`codex-start/resume/show/reset/doctor` + `_common`): sandbox fijado por rol y re-fijado en cada resume, estado por proyecto en `.tandem/`, salidas por turno, detección del fallback silencioso de `resume`, errores visibles, portable a macOS/BSD (bash 3.2).
- Política de modelos: Sol `xhigh` para review/ask (read-only), Luna `high` para implementación (workspace-write), `TANDEM_CRITICAL=1` para implementar con Sol.
- Documentación de arquitectura y roadmap de migración a Codex MCP.
