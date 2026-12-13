---
name: image
description: Generate or edit image assets (icons, sprites, illustrations, UI mockups) saved at exact repo paths using EITHER Antigravity's Nano Banana 3 (`agy`, driven by Gemini 4 Neon at effort `high` — native RGBA transparency, surgical multi-turn editing, reference images, brand/HEX/UI mockups) OR Codex's native `gpt-image-2` (`gpt-6.2-sol` at effort `high`, chroma-key workaround for transparency) — one persistent thread per asset so refinements keep full context. You decide the best engine per asset unless the user specifies one (`antigravity`/`banana 3` vs `codex`/`gpt-image-2`). Use whenever the user asks to generate or edit an image or visual asset for the project. NOT for code changes (tandem:implement) and NOT part of the plan/review pipeline.
argument-hint: "[asset-label] [what to generate]"
---

# tandem:image — Tú eliges motor (Nano Banana 3 o gpt-image-2) y verificas

`/tandem:image` soporta **dos motores de generación/edición de imagen** con la misma disciplina (un hilo persistente por asset, gate visual obligatorio con Read y auditoría de escrituras sin commits):

1. **Antigravity (`Nano Banana 3`)** — lanzado vía `agy` fijado siempre a **Gemini 4 Neon con effort `high`** (`gemini-4-neon-high` + `--effort high`, `scripts/agy-image-start.sh` / `agy-image-resume.sh`). Usa el subagente nativo `image-generator` de Antigravity.
2. **Codex (`gpt-image-2`)** — lanzado vía `codex` con **Sol a `high`** (`gpt-6.2-sol`, `workspace-write`, `scripts/codex-start.sh` / `codex-resume.sh`). Usa la herramienta nativa `gpt-image-2` de Codex y chroma-key para transparencia.

**You** choose the engine, write the brief, look at the produced pixels and own the result. Image turns only ADD files, and neither engine ever commits.

Shared scripts: `SCRIPTS="${CLAUDE_SKILL_DIR}/../../scripts"`.

## Step 0a — Choose engine (`antigravity` vs `codex`)

Unless the user names an engine explicitly (e.g. *"con banana 3"*, *"con antigravity"*, *"con gpt"*, *"con codex"*) or sets `TANDEM_IMAGE_ENGINE=antigravity|codex`, **you decide** which engine fits the asset best:

| Criterion | Choose **`antigravity`** (Nano Banana 3 · Neon `high`) | Choose **`codex`** (`gpt-image-2` · Sol `high`) |
| --- | --- | --- |
| **Transparent background (PNG RGBA)** | **Preferred.** Native RGBA alpha — no chroma-key, no green/magenta fringe, works without Pillow/ImageMagick | Needs chroma-key workaround (`chroma-strip.sh` + Pillow/ImageMagick) |
| **Iterative edits / reference images** | **Preferred.** Strong multi-turn layout/object consistency and multimodal workspace references (`ImagePaths`) | Good, via same Codex thread |
| **UI mockups / brand `#HEX` / typography** | **Preferred.** High fidelity to `#HEX`, clean readable UI text (ES/EN/CA) and flat layouts | Good alternative or second option |
| **Alternative aesthetic / comparison / fallback** | Use when `agy` is available (check with `command -v agy`) | **Preferred** when user prefers `gpt-image-2`'s look, wants a comparison render, or `agy` is unavailable / out of Google quota |

Quota notes (tell the user when the request is more than a couple of assets):
- **Antigravity (`agy`):** uses the personal Google account signed into Antigravity CLI (pinned to `gemini-4-neon-high` + `--effort high`).
- **Codex (`gpt-image-2`):** image turns consume the ChatGPT plan allowance 3–5× faster than text turns, and stable output tops out at 2K. For big batches or CI, setting `OPENAI_API_KEY` switches Codex to API billing.

State your chosen engine (and a one-line reason) before launching so the user knows which model is rendering.

## Step 0b — Brief

`asset-label` is a short kebab-case key (e.g. `sprite-hero-idle`, `icon-billing`). One thread per asset or per coherent set; reuse the label (with the same engine) to refine with full memory.

Resolve with the user only what the request leaves genuinely open (with `TANDEM_AUTONOMOUS=1` never ask: derive from the request, take conservative defaults and record every assumption in the brief):

- **output** — exact repo-relative path(s) (`.png` for transparent assets; `.png` or `.jpg` for opaque assets).
- **size** — per asset, e.g. `128x128` or aspect ratio (`1:1`, `16:9`, `9:16`).
- **subject & style** — what appears, art direction, palette (`#HEX`), typography, language of any visible text.
- **references** — optional absolute or repo-relative paths of existing workspace images (screenshots, prior assets) to match style or edit.
- **transparency** — only when the use case needs it (sprites, icons, logos, assets rendered over variable backgrounds):
  - Under **`antigravity`**: native RGBA PNG — no key colour or chroma-strip needed (still verified with `chroma-strip.sh --check` in Step 2).
  - Under **`codex`**: `gpt-image-2` has no native transparency; the workaround renders on a flat key colour (`#00ff00`, or `#ff00ff` when the subject contains green) and strips it via `chroma-strip.sh` (requires Pillow or ImageMagick — `/tandem:doctor` reports it).

Then:

1. `mkdir -p` every output directory.
2. Snapshot the tree: `git status --porcelain > .tandem/tmp/<label>-pre.txt`. A dirty tree is acceptable here — image turns only ADD files, and this snapshot is what proves it afterwards.
3. Write the brief to `.tandem/tmp/<label>-brief.md`:

```
asset: <label>
engine: antigravity | codex
output: <repo-relative path>            # one line per asset
size: <WxH or aspect ratio>
subject: <what exactly appears>
style: <art direction, #HEX palette, typography, language>
references: <optional workspace image paths>
transparency: yes | no
key-colour: #00ff00                     # codex + transparency: yes only
chroma-strip: <"$SCRIPTS/chroma-strip.sh" resolved to an ABSOLUTE path>   # codex + transparency: yes only
notes: <margins, what to avoid, negative space…>
```

## Step 1 — Generate

### Option A — Antigravity (Nano Banana 3 · `gemini-4-neon-high` effort `high`)

```bash
bash "$SCRIPTS/agy-image-start.sh" <asset-label> \
  "${CLAUDE_SKILL_DIR}/prompts/agy-generate.tpl" \
  .tandem/tmp/<label>-brief.md
```

Exit 2 → the label already has an Antigravity thread: refine it (Step 3), or `bash "$SCRIPTS/agy-image-reset.sh" <asset-label>` if it is genuinely a new asset under an old name.

### Option B — Codex (`gpt-image-2` · `gpt-6.2-sol` effort `high`)

```bash
bash "$SCRIPTS/codex-start.sh" image <asset-label> \
  "${CLAUDE_SKILL_DIR}/prompts/generate.tpl" \
  .tandem/tmp/<label>-brief.md
```

Foreground with Bash `timeout: 600000` for 1–3 assets; `run_in_background: true` for larger sets (announce completion clearly before doing anything else) — this applies to both engines.

**Transport (opt-in, Codex only) — `TANDEM_TRANSPORT=mcp`.** The default is `codex exec` and nothing about the command above changes. With the variable set, this START turn is routed through `codex mcp-server`, with identical artefacts, `USAGE:` line, heartbeat, exit codes and guards — the workspace-write pins included (sandbox `workspace-write`, no network, no extra writable roots, approvals `never`): they travel as parameters of the tool call instead of argv. The transport serves every role — `review` only for its pipeline targets `cr-*`/`range-review-*` — and any other value, or an unknown role, is a usage error (64). The foreground criterion above is **unchanged** under `mcp`: this role's watchdog default is 540s, deliberately BELOW the Bash tool's 10-minute ceiling, precisely so a hung 1–3 asset turn is classified, its server group reaped and its quota accounted by the wrapper instead of being killed by the tool first. For a large set you intend to run in the background, raise `TANDEM_MCP_TIMEOUT_SECONDS` explicitly — the wrapper's `transport=mcp` line on stderr names the value it actually armed, so check it there rather than assuming. Refinements and nudges are unaffected: a continuation always runs through `codex exec resume` (a thread does not survive the server that created it).

Exit 2 → the label already has a Codex thread: refine it (Step 3), or `codex-reset.sh image <asset-label>` if it is genuinely a new asset under an old name.

## Step 2 — Your verification (never delegated)

The reply's last line is the sentinel:

- `IMAGE_BLOCKED: <reason>` → relay the reason verbatim; fix the blocker (or switch engines if appropriate, e.g. missing chroma backend under Codex → switch to `antigravity`) and refine or reset.
- Neither sentinel → resume once asking only for the missing status line, with the dedicated nudge template and a cheap effort for that single invocation; if it happens twice, treat as BLOCKED and log the anomaly.

For **Antigravity**:
```bash
TANDEM_TURN_EFFORT=low bash "$SCRIPTS/agy-image-resume.sh" <asset-label> \
  "${CLAUDE_SKILL_DIR}/prompts/nudge.tpl"
```

For **Codex**:
```bash
TANDEM_TURN_EFFORT=low bash "$SCRIPTS/codex-resume.sh" image <asset-label> \
  "${CLAUDE_SKILL_DIR}/prompts/nudge.tpl"
```

The template forbids rendering or editing anything — a reminder must never burn another image generation — and `TANDEM_TURN_EFFORT` is ephemeral, applying to that one invocation only (only the resume wrappers read it, nothing is exported, the sandbox is untouched, and the generate/refine turns keep the role's `high`).

- `IMAGE_READY: <paths>` → verify, in this order:

1. **Look at every produced file** with the Read tool and judge it against the brief: subject, style, composition, text legibility, size. You are the visual gate — the generator's own description of the image never counts as proof.
2. Transparency (when `transparency: yes`): `bash "$SCRIPTS/chroma-strip.sh" --check <file>` per asset (exit 2 → no usable alpha → refine). Also judge the edges yourself when viewing: under Codex a green/magenta fringe means a re-render with cleaner margins; under Antigravity check there is no fake checkerboard or stray floor shadow.
3. Audit the writes: diff `git status --porcelain` against the Step-0 snapshot — every new entry must be a declared output path (or `.tandem/` internals). Anything else → show it to the user verbatim and offer to revert; never silently accept collateral writes.

## Step 3 — Refine (same thread)

Write only what must change to `.tandem/tmp/<label>-notes.md`, then resume on the **same engine**:

For **Antigravity**:
```bash
bash "$SCRIPTS/agy-image-resume.sh" <asset-label> \
  "${CLAUDE_SKILL_DIR}/prompts/agy-refine.tpl" \
  .tandem/tmp/<label>-notes.md
```

For **Codex**:
```bash
bash "$SCRIPTS/codex-resume.sh" image <asset-label> \
  "${CLAUDE_SKILL_DIR}/prompts/refine.tpl" \
  .tandem/tmp/<label>-notes.md
```

Repeat Step 2 after every turn. Iterating burns quota fast — batch feedback into one round instead of one turn per nit.

## Step 4 — Handoff

Do NOT commit. Show the user the final paths, the engine used (`antigravity` Nano Banana 3 or `codex` `gpt-image-2`), and your verification verdict; committing — and whether many large binaries belong in git or LFS — is their call.
