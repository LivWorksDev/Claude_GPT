# Plan: statusline-ligera — que cada refresco de la línea de estado lance bash y como mucho un jq

## Goal

Hoy cada refresco de `scripts/statusline.sh` lanza unos 20 procesos fuera de un proyecto tandem
(3 git, 2 jq, date, cat, basename, dirname y una docena de subshells) y **~93 dentro de este
repo**, porque cada archivo de `.tandem/state/implement-claude/` (50 aquí) cuesta un `stat` y una
subshell `$(op_mtime …)`. Además, el atajo `tandem-statusline.sh` de cada cuenta llama a `jq`
en cada refresco para encontrar el script. Con `refreshInterval: 2` y decenas de sesiones, la
línea de estado generaba dos tercios de todos los procesos nuevos del Mac (medido en el M5 el
13 nov). El objetivo: **en reposo, cada refresco lanza bash + un único jq** (2 procesos),
en cualquier proyecto, con o sin `.tandem/`, con o sin historial de intentos; la salida debe ser
**byte a byte la misma** que hoy en todos los casos que cubre la suite. Además la instalación
escribe `refreshInterval: 15` (respetando el que ya haya) y un subcomando `upgrade` pone al día
las instalaciones existentes de todas las cuentas.

Línea base medida hoy (mínimo de 80 ejecuciones sueltas con el método del PID consecutivo,
Mac con 42 sesiones): sin `.tandem/` y con git → 20; sin git → 16; este repo → 93; control
`bash` solo → 1.

## Approach

### 1. `scripts/statusline.sh`: cero procesos auxiliares salvo un jq

- **stdin sin `cat`**: `IFS= read -r -d '' INPUT || true` (builtin).
- **`command -v jq`** es builtin; se mantiene.
- **Un solo jq por refresco** que recibe el payload por stdin y el contenido crudo de los
  archivos de estado por `--arg hb "$HB_RAW" --arg op "$OP_RAW"` (leídos por bash con
  `IFS= read -r -d '' VAR <"$f"`, builtin). Dentro del jq, `($hb | fromjson? // null)` con las
  mismas validaciones de tipo de hoy (tokens solo si son números, status/last_sentinel del
  intento con los mismos tipos). Devuelve **todos** los campos en una sola línea separada por
  `\x1f` (mismo transporte, mismo orden fijo, campos de estado al final) más `NOW`
  (`now | floor`), que sustituye a `date +%s` y vale también en bash 3.2 (sin `EPOCHSECONDS`).
- **Aislamiento de errores por fuente** (hoy cada fuente tiene su propio jq y un heartbeat
  `[]` no tumba la línea 1): el filtro único se compone de tres bloques independientes
  —payload, heartbeat, intento— y **cada uno** va envuelto en `try (…) catch <fallback>`, donde
  el fallback es un array de **longitud fija** con los valores de «sin dato» de hoy (`?` para el
  modelo, `""`/`0` para el resto, y para el intento `OP_OK` vacío, que lo saca de la selección).
  **La serialización también va dentro de cada bloque protegido**: cada bloque hace su propio
  `join("\u001f")` dentro de su `try`, y antes del `join` cada campo pasa por una conversión
  explícita a cadena válida para ese campo (número → `tostring`, cadena → tal cual, cualquier
  otro tipo → el valor de «sin dato»), de modo que `{"role":[]}` no puede fallar en el `join`.
  El intento nunca devuelve `empty`: si no es renderizable devuelve su array fijo con `OP_OK`
  vacío. Los tres textos ya serializados se unen al final con el separador, operación que no
  puede fallar.
  La salida es la concatenación de los tres bloques, siempre con el mismo número de campos, de
  modo que un JSON válido pero con la forma equivocada (`[]`, `{"role":[]}`, `"x"`, `42`) en
  una fuente nunca borra ni desplaza las demás. Si el propio jq falla (p. ej. payload no JSON),
  bash tiene sus valores por defecto como hoy, y el estado se reintenta en un jq aparte sin el
  payload (solo en ese caso de error, que hoy ya es degradado).
- **Problema del huevo y la gallina**: para leer el estado antes del jq hay que saber
  `project_dir`/`current_dir`, que vienen en el payload. Solución: bash adivina las raíces
  candidatas a partir de `$PWD` (Claude Code lanza el comando en el directorio de la sesión),
  lee el estado de ahí y lanza el jq. El jq devuelve también `project_dir`/`current_dir` del
  payload; **si las raíces reales difieren de las adivinadas** y en ellas hay estado distinto
  del que se leyó, bash lee el estado correcto y hace **un segundo jq** solo sobre el estado.
  La corrección nunca depende de `$PWD`; solo el coste (3 procesos en el caso raro).
- **Rama sin git**: función `git_head <dir>` que sube desde `CUR_DIR` buscando `.git`
  (directorio, o archivo `gitdir: <ruta>` en worktrees/submódulos, ruta relativa resuelta
  contra el directorio que lo contiene), lee `HEAD` con `read`, y si es `ref: refs/heads/X`
  la rama es `X` (puede llevar `/`); HEAD separado o ref fuera de `refs/heads/` → sin rama
  (equivale a `symbolic-ref --quiet --short` fallando). Las funciones fijan variables globales
  (`GIT_DIR_FOUND`, `BRANCH`) en vez de imprimir, para no necesitar `$(…)`.
- **Checkout principal desde un worktree enlazado** (sustituye a `git rev-parse
  --git-common-dir` en `state_path`): si el gitdir contiene `commondir`, el common dir es su
  contenido (relativo al gitdir si no empieza por `/`); si no, el gitdir mismo. La ruta se
  **normaliza léxicamente** en bash (resolver `.`, `..` y `//`) con una función `path_norm`
  que deja el resultado en una global; el main es el directorio padre del common dir.
- **`basename`/`dirname`** → `${x##*/}` / `${x%/*}` (con los casos `x` sin barra y `/`).
- **`$(printf '%.2f' …)`** → `printf -v` (builtin, existe en bash 3.2). `state_path` y
  `op_mtime` dejan su resultado en globales en vez de imprimirlo.
- **Intento más nuevo sin `stat` por archivo**: el recorrido de `implement-claude/*.json`
  elige el más nuevo con `[ a -nt b ]` (builtin, cero procesos). Su mtime en segundos (necesario
  para las ventanas de 900 s / 7200 s y para comparar con `updated_at` del heartbeat) sale de
  una **caché espejo**: un archivo `implement-claude/.statusline-mtime.<M>` cuyo **contenido** es
  la ruta del intento y cuyo **propio mtime es una copia del mtime del intento** (`touch -r`);
  `<M>` es ese mtime en segundos. Validez (todo builtin): hay exactamente un archivo
  `.statusline-mtime.*`, su contenido es la ruta del intento más nuevo, y el intento **no es ni
  `-nt` ni `-ot`** que la caché — es decir, su mtime es igual. Así un cambio en **cualquier
  dirección** (reescritura o fecha hacia atrás con `touch -t`, como hace
  `statusline-opus-fallback.test.sh:114-121`) invalida la caché. Reconstrucción, solo cuando no
  es válida: (1) escribir la ruta con redirección builtin en `….tmp.$$`; (2) `touch -r intento
  tmp`; (3) `stat` **sobre el tmp** → `<M>`: el valor publicado es el del propio archivo espejo,
  así que es coherente por construcción aunque el intento cambie entre medias (en ese caso la
  validación del refresco siguiente lo detecta y reconstruye); (4) `mv` a
  `.statusline-mtime.<M>` (conserva el mtime) y borrar las demás `.statusline-mtime.*`. Ese
  refresco usa `<M>` igualmente. Son 4 procesos puntuales, dos veces por turno de implement,
  nunca en reposo. Con bash 3.2 (`-nt`/`-ot` a segundos) un cambio dentro del mismo segundo no
  se ve, pero tampoco cambia `<M>`, que es en segundos: el resultado es exacto. Si la caché no se
  puede escribir (solo lectura) o hay más de una, se usa `stat` directo en ese refresco, como
  hoy. Elegir el más nuevo con `-nt` en bash 5 (nanosegundos) puede desempatar dos intentos del
  mismo segundo de forma distinta a hoy (hoy gana el primero del glob); se acepta y se documenta.
- **Actividad en vivo de Codex** (`tail -c | jq`): se mantiene tal cual, **solo** mientras hay
  un turno `running` vivo (decisión de Marc): 2 procesos más únicamente durante ese turno.
- `kill -0` ya es builtin.

### 2. El atajo (`write_shim` en `scripts/statusline-install.sh`)

- Resolución **sin jq en cada refresco**, por **contenido** y no por fechas: la caché
  `$CLAUDE_DIR/.tandem-statusline.path` guarda en la primera línea la ruta resuelta y a
  continuación una copia literal de `installed_plugins.json`. En cada refresco el atajo lee el
  registro y la caché con `read -r -d ''` (builtin; el registro ocupa pocos KB) y la caché es
  válida solo si el registro **existe**, su texto es **idéntico** al copiado y la ruta guardada
  sigue existiendo. Así no hay huecos de resolución temporal (bash 3.2 compara mtimes a
  segundos), un registro borrado o restaurado a una versión anterior invalida la caché, y no
  hace falta ningún proceso para validarla. Reconstrucción (jq + escritura builtin a
  `….tmp.$$` + `mv`): solo cuando el registro cambia. Con un registro sin entradas tandem
  válidas **también se cachea el resultado**: la primera línea guarda `@baked` (se usa `BAKED`,
  validando en cada refresco que existe; si desaparece, la caché no vale) o `@none` (render
  mínimo). Así un registro sin tandem tampoco paga un jq extra en cada refresco: atajo con
  `BAKED` → 2 procesos; render mínimo → 2 procesos (bash + su jq). `install` y `upgrade` la
  borran.
- Corrige el fallo de selección: hoy toma la **primera** entrada `tandem@*` existente, que en
  la cuenta Work es la local de subvencions (0.37.0), así que todas las sesiones pintaban con
  0.37.0. Orden nuevo: entradas `scope == "user"` primero, luego las demás, en el orden del
  registro.
- `$TANDEM_STATUSLINE_SCRIPT` sigue teniendo prioridad y no pasa por la caché.
- Sin `$(resolve)`: la función deja la ruta en una global y se hace `exec bash "$SCRIPT"`
  (sustituye al proceso; mismo PID).
- El render mínimo de respaldo (tandem desinstalado) sigue usando un jq: 2 procesos.

### 3. `refreshInterval`, `install` y `upgrade`

- `settings_set` escribe `refreshInterval: 15` salvo que la entrada `statusLine` existente ya
  tenga un `refreshInterval` numérico, que se conserva (también con `--force` sobre una ajena,
  por coherencia: «respetar el que haya»).
- `statusline-install.sh upgrade`: recorre `$HOME/.claude` y `$HOME/.claude-*` (más
  `$CLAUDE_CONFIG_DIR` si apunta fuera de ellos), y en cada carpeta cuyo `settings.json` tiene
  **nuestro** `statusLine` regenera el atajo. «Nuestro» pasa a ser estricto (en `install`,
  `uninstall`, `status`, `upgrade` y `codex-doctor.sh`): `statusLine.type == "command"` y
  `statusLine.command` **igual** a la ruta exacta del atajo de esa cuenta
  (`$CLAUDE_DIR/tandem-statusline.sh`), la única forma que ha escrito el instalador. Hoy basta
  con que el comando contenga `tandem-statusline`, y un `/opt/x/tandem-statusline-wrapper.sh`
  ajeno pasaría por nuestro; con la regla nueva es ajeno y solo se reemplaza con `--force`
  (en `upgrade` nunca) y aplica la regla del intervalo (backup como
  `install`). Las cuentas sin línea de estado o con una ajena no se tocan. Imprime una línea por
  cuenta (`actualizada` / `sin línea de estado` / `ajena, no se toca` / `settings.json
  corrupto, no se toca`); exit 0 si no hubo errores, 1 si alguna falló. La lógica por cuenta
  reutiliza `write_shim`/`settings_set` parametrizando `CLAUDE_DIR`.
- `skills/statusline/SKILL.md`: documentar `upgrade` (con confirmación del usuario, como
  `install`) y el nuevo intervalo.

### 4. Medición reproducible

`tests/statusline-process-count.test.sh` (nuevo): cuenta procesos por refresco con el método del
PID consecutivo (mínimo de N ejecuciones sueltas para filtrar el ruido de otras apps) en estos
escenarios, y exige el tope indicado:

| Escenario | Tope |
|---|---|
| sin git ni `.tandem/` | 2 |
| repo git sin `.tandem/` | 2 |
| `.tandem/` con heartbeat terminado y 50 intentos (caché caliente) | 2 |
| worktree enlazado con estado en el checkout principal | 2 |
| atajo con caché caliente → statusline.sh | 2 |

Escenario adicional obligatorio: **heartbeat terminado y ganador con tokens** (ejercita el
formateo de tokens y el resto de la línea 2 de Codex), tope 2. `hb_tok_human` y cualquier otra
función que hoy se use dentro de `$(…)` pasan a dejar el resultado en una global.

La medición **no puede saltarse en macOS**: en Darwin, si el control `bash -c :` no da 1 tras
N intentos, el test **falla** (el entorno no permite medir y eso debe verse, no pasar en verde).
Solo en otras plataformas sin PIDs consecutivos se marca como omitido. Además, el test cuenta
**las invocaciones de jq** por separado y de forma determinista: un `jq` envoltorio al frente
del `PATH` que añade una línea a un registro y hace `exec` del jq real; se exige exactamente 1
en reposo en cada escenario (y 2 en el caso raro de `$PWD` distinto de la raíz). El test de
`PATH` reducido a `bash` + `jq` (render idéntico) queda como comprobación de dependencias, no
como prueba del tope.

## Key decisions & tradeoffs

1. **Adivinar raíces desde `$PWD` + segundo jq de rescate** frente a parsear el payload en bash
   con expresiones regulares. El parseo a mano de JSON es frágil (escapes, orden de claves); la
   adivinanza solo afecta al coste, nunca a la salida.
2. **Caché espejo del mtime en `.tandem/state/implement-claude/.statusline-mtime.<M>`** frente a lo que
   eligió Marc en la entrevista (que el skill implement escriba `updated_at` en el JSON). Cambio
   de mecanismo, mismo objetivo («sin stat»): el JSON del intento lo escribe Fable a mano con la
   herramienta Write, así que un `updated_at` sería una hora puesta por un modelo, sin garantía;
   el mtime lo pone el sistema. La caché no toca el contrato del skill y conserva la semántica
   exacta de hoy. Se le planteará a Marc en la aprobación. Coste: la línea de estado escribe un
   archivo oculto en `.tandem/state/` (ignorado por git) cuando cambia un intento.
3. **Rama leyendo `.git/HEAD`**: no cubre `GIT_DIR`/`GIT_WORK_TREE` exportados en el entorno de
   Claude Code ni `core.worktree`; se acepta (la línea de estado hoy tampoco los considera de
   forma fiable porque usa `-C`). Repos con HEAD en reftable (`ref: refs/heads/.invalid`) →
   sin rama; se acepta.
4. **`refreshInterval: 15` respetando el existente**: decisión de Marc. El cronómetro de la
   segunda línea avanza a saltos de 15 s (más los refrescos por evento).
5. **Actividad en vivo**: se mantiene `tail | jq` solo durante un turno vivo (decisión de Marc).
6. **Test de conteo basado en PIDs**: no es 100 % determinista en un Mac cargado; el mínimo de
   N ejecuciones lo hace robusto, falla (no se salta) en macOS si no se puede medir, y el
   recuento de jq con envoltorio es determinista.
7. **Validación de la caché del atajo por contenido** (copia del registro) en vez de por mtime:
   cuesta leer unos KB por refresco con un builtin, a cambio de no tener huecos de resolución.
8. **«Nuestro» estricto** (comando igual a la ruta exacta del atajo): una línea de estado que
   hoy se trataba como nuestra por contener `tandem-statusline` pasa a ser ajena.

## Files to touch

- `scripts/statusline.sh` — reescritura de la mecánica (no del formato de salida): lectura del
  estado con builtins, jq único, rama y common dir sin git, caché de mtime, globales en vez de
  `$(…)`.
- `scripts/statusline-install.sh` — atajo con caché de resolución y orden por scope;
  `refreshInterval` 15 respetando el existente; subcomando `upgrade`; `status` muestra el
  intervalo.
- `scripts/codex-doctor.sh` — sin cambios de lógica salvo que informe del intervalo si es
  trivial (opcional).
- `skills/statusline/SKILL.md`, `README.md` — `upgrade`, intervalo 15, coste por refresco.
- `tests/statusline-install-lifecycle.test.sh` — `refreshInterval == 15`; caso de intervalo
  existente conservado; caso `upgrade` con varias cuentas (nuestra, ajena, sin, corrupta).
- `tests/shim-runtime.test.sh` — caché de resolución (caliente, invalidada al tocar
  `installed_plugins.json`, ruta muerta), orden `scope: user` primero.
- `tests/statusline-process-count.test.sh` (nuevo) y un test de `PATH` restringido.
- Tests de statusline existentes (`statusline-*`): deben seguir verdes **sin modificar** salvo
  donde dependan de `git` para crear el escenario; nuevos casos de worktree (rama, estado en el
  main con `commondir` relativo) y de caché de mtime (invalidación al reescribir un intento).
- `.claude-plugin/plugin.json` (versión 0.39.0), `CHANGELOG.md`, `tests/checksums.txt` si aplica.

## Acceptance & proof

1. Todos los tests `statusline-*`, `shim-runtime` y `no-jq-degradation` existentes pasan sin
   cambiar sus aserciones de salida (contrato «nunca falla, nunca bloquea» intacto).
2. Procesos por refresco en reposo ≤ 2 en los cinco escenarios de la tabla (medido por el test
   y, a mano, con `medir-min.sh` antes/después para el CHANGELOG).
3. Render en reposo idéntico con `PATH` reducido a `bash` + `jq`.
4. Rama correcta en: checkout normal, subdirectorio, worktree enlazado, HEAD separado (sin
   rama), rama con `/`, directorio fuera de git.
5. Estado del checkout principal visible desde un worktree enlazado (con `commondir` relativo).
6. `install` escribe 15; reinstalar sobre un intervalo existente lo conserva; `upgrade`
   actualiza solo las cuentas con nuestra línea y no toca ajenas ni corruptas.
7. Atajo: con caché caliente no ejecuta jq; tras tocar `installed_plugins.json` re-resuelve;
   prefiere la entrada `scope: user`.
8. La suite completa pasa también con `TESTS_BASH=/bin/bash` (bash 3.2).
9. Caché espejo del intento: con caché caliente no hay `stat`; un intento reescrito, o con fecha
   hacia atrás (`touch -t`, como en `statusline-opus-fallback.test.sh:114-121`), invalida la
   caché y la ventana de 900 s se aplica con el mtime nuevo; una caché que ya no coincide con el
   intento más nuevo (otro archivo pasa a ser el más nuevo) se reconstruye; dos o más archivos
   `.statusline-mtime.*` → `stat` directo, sin error.
10. Aislamiento por fuente: heartbeat `[]`/`{"role":[]}`/`"x"` con un intento válido sigue
    pintando la línea 1 y el intento; intento corrupto con heartbeat válido sigue pintando el
    heartbeat; payload no JSON con estado válido sigue pintando la línea 2 si hoy lo hace.
11. «Nuestro» estricto: un `statusLine` con `/opt/x/tandem-statusline-wrapper.sh` es ajeno
    para `install` (exit 2 sin `--force`), `uninstall` (no se toca) y `upgrade` (no se toca).
12. Caché del atajo: registro borrado → re-resolución (o render mínimo); registro reescrito con
    otro contenido en el mismo segundo → re-resolución.
13. Registro sin entradas tandem y sin cambios: con `BAKED` disponible y sin él, el atajo no
    ejecuta jq para resolver (caché `@baked`/`@none`); recuento de jq = 1 y procesos ≤ 2 en
    ambos casos; si `BAKED` desaparece, se re-resuelve.

PROOF: `bash tests/run.sh && TESTS_BASH=/bin/bash bash tests/run.sh statusline && bash tests/verify.sh`

## Risks

- **Cambio de salida inadvertido** al reescribir la mecánica: lo cubren las aserciones
  existentes, que no se tocan.
- **`$PWD` distinto de la raíz real** (sesión que hizo `cd`): solo cuesta un jq más; un test lo
  cubre.
- **Argumentos grandes en `--arg`**: un heartbeat o un JSON de intento enorme/corrupto. Se
  limita la lectura (si el archivo supera, p. ej., 64 KiB se trata como corrupto) para no
  romper `ARG_MAX` ni la regla de «nunca falla».
- **Escritura de la caché de mtime en carreras** entre sesiones del mismo proyecto: nombre
  temporal por PID + `mv` atómico; contenido idéntico entre escritores; una caché ilegible se
  ignora.
- **bash 3.2**: sin `EPOCHSECONDS`, sin `${var@…}`, `read -d ''` sí existe; el NOW viene del jq.
- **Instalaciones de otras máquinas** (M4): `upgrade` es local; en el M4 habrá que ejecutarlo
  allí.

## Out of scope

- Cambiar el formato o el contenido de las dos líneas.
- Eliminar la actividad en vivo de Codex.
- Cambiar el contrato del skill implement (no se añade `updated_at`).
- `subagentStatusLine` y cualquier otra integración.
- Actualizar automáticamente instalaciones sin que el usuario ejecute `upgrade`.
