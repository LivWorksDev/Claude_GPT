# Revisión: statusline-ligera (v0.39.0)

- **Fecha:** 2026-11-13
- **Plan:** `docs/plans/statusline-ligera.plan.md`
- **Rama:** `tandem/statusline-ligera` (desde `main` 0091856)
- **Puerta de pruebas:** lint OK (shellcheck, actionlint) · tests 105/105 con bash 3.2 · proof OK (`TESTS_BASH=/bin/bash`)
- **Revisión del plan:** 3 rondas, APPROVED
- **Revisión del código:** 3 rondas, APPROVED
- **Implementación:** Opus (`tandem:implementer`), 1 turno, IMPLEMENTATION_COMPLETE; auditoría de escrituras OK

## Medición (procesos por refresco en reposo; mínimo de 60–80 ejecuciones, PID consecutivo)

| Escenario | Antes | Después |
|---|---|---|
| Este repo (50 intentos en `.tandem/`) | 93–158 | 2 |
| Repo git sin `.tandem/` | 20 | 2 |
| Sin git | 16 | 2 |
| Atajo + script, caché caliente | ~96 | 2 |

## Revisión del plan — hallazgos y decisiones

- R1 P1 caché de mtime con fecha atrasada → caché espejo validada por igualdad de mtime (`-nt`/`-ot`).
- R1 P1 jq único sin aislamiento → un bloque `try/catch` por fuente con número fijo de campos.
- R1 P2 caché del atajo por mtime → validación por contenido del registro.
- R1 P2 «nuestro» por subcadena → comando igual a la ruta exacta del atajo.
- R1 P2 la prueba de PATH no prueba el tope → medición por PID obligatoria en macOS y recuento exacto de jq.
- R2 P1 el `join` fuera del `try` → serialización dentro de cada bloque protegido.
- R2 P2 un registro sin tandem pagaba jq siempre → caché de `@baked`/`@none`.
- Decisión de Marc: caché espejo en lugar de `updated_at` escrito por el skill implement.

## Revisión del código — hallazgos y decisiones

- R1 Major: `upgrade` ocultaba fallos (función llamada dentro de `||`, errexit ignorado) → llamada directa con errexit desactivado en el padre; prueba con fallo inyectado.
- R1 Minor: los fallbacks cacheados no se recuperaban al volver un script → la caché anota los candidatos ausentes de más prioridad y se invalida si reaparecen; pruebas de restauración.
- R2 Major (introducido por el arreglo anterior): el primer fallo cortaba el resto de cuentas → errexit se restaura solo en el que llama, tras capturar el código; prueba con una cuenta sana posterior a la rota.
- Todas las pruebas nuevas comprobadas como no vacías (fallan sin el arreglo).

## Decisiones de Marc

- `refreshInterval: 15` por defecto, respetando el valor existente (también en `upgrade`, incluso si es 2).
- `upgrade` como subcomando para todas las cuentas.
- Actividad en vivo de Codex se mantiene (2 procesos más solo durante un turno).
