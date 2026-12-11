# Contributing to Apex Auditor

We welcome contributions of all kinds! High-impact areas right now:

1. **macOS / Linux Shell Ports**: Equivalent `.sh` / Python implementations of `stop-review-gate.ps1` and `run-acceptance-tools.ps1`.
2. **New Domain Acceptance Validators**: Adding lightweight, non-destructive CLI checks for Mobile (Swift/Kotlin), Video/Audio (`ffprobe`), Design tokens, or Accessibility (Lighthouse/axe).
3. **Domain Red-Flag Checklists**: Sharpening P0/P1 red-flags in `apex-auditor/skills/apex-audit/references/domain-checklists.md`.

Please run `apex-auditor/scripts/run-acceptance-tools.ps1` on your changes before opening a PR.
