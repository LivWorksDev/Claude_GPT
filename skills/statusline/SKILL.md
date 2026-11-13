---
name: statusline
description: Install, remove or check tandem's status line - session model, effort, context %, cost and branch on line 1; on line 2, the live Codex gate (role, model, turn, sandbox, timer, verdict, tokens) or the Opus implement attempt (presence and outcome from the durable state). Works in every project once installed; line 2 only appears where .tandem/ exists.
argument-hint: "[install|uninstall|status|upgrade]"
---

# tandem:statusline

Manages the status line integration. Claude Code does not let a plugin provide
the main status line, so this edits the **user's** `~/.claude/settings.json` —
which is why installing, upgrading and uninstalling require explicit consent.

Argument (default `status` if none given): `install`, `uninstall`, `status` or
`upgrade`.

## status

Run and report as-is:

```bash
bash "${CLAUDE_SKILL_DIR}/../../scripts/statusline-install.sh" status
```

## install

1. First show the user what will happen and **ask for confirmation**:
   - a shim is written to `~/.claude/tandem-statusline.sh` (it resolves the
     plugin's `statusline.sh` — preferring the user-scope registry entry, and
     cached until the registry changes — so plugin updates never break it,
     and it degrades to a minimal model+context line if tandem is uninstalled);
   - `~/.claude/settings.json` gets a `statusLine` entry pointing at the shim
     (atomic write, backup kept at `settings.json.tandem-backup`) with
     `refreshInterval: 15` — or the numeric `refreshInterval` the existing
     entry already had, which is kept. At rest each refresh costs `bash` plus a
     single `jq`.
2. Only after the user agrees:

```bash
bash "${CLAUDE_SKILL_DIR}/../../scripts/statusline-install.sh" install
```

3. Exit 2 means the user already has a **different** statusLine configured; the
   script printed it. "Ours" is strict: only a `command` statusLine whose
   command is exactly the shim's path — a wrapper that merely mentions
   `tandem-statusline` is foreign. Show it and ask whether to replace it — only
   then re-run with `--force`. Never pass `--force` on the first attempt.
4. Remind the user the status line appears on the next session (or restart).

## uninstall

Confirm with the user, then:

```bash
bash "${CLAUDE_SKILL_DIR}/../../scripts/statusline-install.sh" uninstall
```

Removes the settings entry only if it is tandem's, and deletes the shim.

## upgrade

Brings existing installations up to date — the shim of **every** account under
`$HOME` (`~/.claude`, `~/.claude-*`, plus `$CLAUDE_CONFIG_DIR` when it points
elsewhere). Like `install`, it writes into the user's config, so first tell the
user what it does and **ask for confirmation**:

- only accounts whose `settings.json` has **our** statusLine are touched: their
  shim is regenerated (its resolution cache is dropped) and the settings entry
  is rewritten with a backup, keeping a numeric `refreshInterval` it already
  had (an older install's `2` stays `2`; tell the user they can change it by
  hand if they want 15);
- accounts with no status line, a foreign one or a corrupt `settings.json` are
  left untouched — it never takes `--force`.

Only after the user agrees:

```bash
bash "${CLAUDE_SKILL_DIR}/../../scripts/statusline-install.sh" upgrade
```

Report its one line per account (`actualizada` / `sin línea de estado` /
`ajena, no se toca` / `settings.json corrupto, no se toca`). Exit 1 means at
least one account failed to update; show which. Installs on other machines need
their own `upgrade` there.
