Continue on the SAME asset thread: {{TARGET}}. The orchestrator reviewed your previous render and wants changes.

REVISION NOTES:
{{EXTRA}}

Rules:
- Prefer EDITING the previous image via your `image-generator` subagent (Nano Banana 3) — message the existing `image-generator` subagent or pass the exact previous output image's absolute path as input reference (`ImagePaths`) so composition, lighting, style and everything the notes do not mention stay intact. Regenerate from scratch only if the notes ask for it or an edit cannot express the change.
- Wait for `image-generator` to finish and overwrite the same declared output path(s) unless the notes name a new path.
- All hard rules from the original brief still apply: built-in `image-generator` only, only ADD/overwrite declared output paths, never commit, and preserve native RGBA transparency when `transparency: yes` was requested.

FINAL REPORT (mandatory): same format as before; the very last line must be exactly one of:
IMAGE_READY: <path> [<path> ...]
IMAGE_BLOCKED: <one-line reason>
