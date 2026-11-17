---
name: ask
description: Get a grounded second opinion from the Codex consultant (GPT-6.2 Astra by default, via Codex CLI, read-only) on architecture, debugging hypotheses, tradeoffs or research — consultative, never a gate. Follow-ups continue the same thread per topic. Use for "what would Codex say about X", red-teaming a decision, or a debugging second opinion. NOT for reviewing plans or diffs (use tandem:plan / tandem:review).
argument-hint: "[topic-label] [question]"
---

# tandem:ask — segunda opinión

Codex answers from inside the repository (read-only). Its opinion is **advisory**: disagreement between you and Codex is the valuable signal — show it to the user verbatim, never resolve it silently, and never treat the answer as an approval of anything.

Shared scripts: `SCRIPTS="${CLAUDE_SKILL_DIR}/../../scripts"`.

## Usage

`topic-label` is a short kebab-case key (e.g. `auth-strategy`, `flaky-upload-test`). One thread per topic; reuse the label to continue the conversation with full memory.

**New topic** — write the question (plus your own current position, if red-teaming) to `.tandem/tmp/<topic>-q.md`, then (Bash timeout: 600000):

```bash
bash "$SCRIPTS/codex-start.sh" ask <topic-label> \
  "${CLAUDE_SKILL_DIR}/prompts/ask.tpl" \
  .tandem/tmp/<topic>-q.md
```

Exit 2 → the topic already has a thread; use the follow-up form below (or reset if it is genuinely a new subject under an old name).

**Transport (opt-in).** The default is `codex exec` and nothing about the commands below changes. Setting `TANDEM_TRANSPORT=mcp` routes the *new-topic* turn through `codex mcp-server` instead, with identical artefacts, `USAGE:` line and exit codes; follow-ups always continue through `codex exec resume`, because a thread does not survive the server that created it. The transport serves every role — `review` only for its pipeline targets `cr-*`/`range-review-*` — and any other value, or an unknown role, is a usage error (64); the review, implement and image skills document their own launch rules.

**Follow-up** — write it to `.tandem/tmp/<topic>-q.md` and (Bash timeout: 600000):

```bash
bash "$SCRIPTS/codex-resume.sh" ask <topic-label> \
  "${CLAUDE_SKILL_DIR}/prompts/followup.tpl" \
  .tandem/tmp/<topic>-q.md
```

## After each reply

Relay Codex's "Bottom line" and reasoning to the user, and state clearly where you agree and where you differ, with your reasons. Do not gate any workflow on this answer.
