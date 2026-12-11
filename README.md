<p align="center">
  <img src="./logo.png" alt="Apex Auditor Logo" width="128" height="128" />
</p>

<h1 align="center">Apex Auditor v4.0</h1>

<p align="center">
  <strong>Stop letting AI agents grade their own homework.</strong><br/>
  Automated, zero-noise, multi-domain quality gate, independent red-team panel &amp; self-evolving refinement loop for AI coding agents.
</p>

<p align="center">
  <img src="https://img.shields.io/badge/version-4.0.0-6366f1.svg" alt="Version" />
  <img src="https://img.shields.io/badge/license-MIT-10b981.svg" alt="License" />
  <img src="https://img.shields.io/badge/Windows-Ready-0ea5e9.svg" alt="Windows Ready" />
  <img src="https://img.shields.io/badge/macOS%20%2F%20Linux-PR%20Welcome-f59e0b.svg" alt="macOS/Linux PR Welcome" />
  <img src="https://img.shields.io/badge/Agents-Antigravity%20%7C%20Claude%20Code%20%7C%20Cursor%20%7C%20Codex-8b5cf6.svg" alt="Supported Agents" />
</p>

---

## Why Apex Auditor? / 为什么需要 Apex Auditor？

Most AI "self-review" prompts suffer from **confirmation bias** (the same model grading its own work in the same context), **token waste** (triggering on trivial Q&A), and **lip-service reviews** (listing suggestions instead of fixing and verifying).

**Apex Auditor v4.0** solves all three with a native `Stop` lifecycle hook + automated acceptance engine + independent cold-start red-team subagents:

```mermaid
flowchart LR
    A[Agent Finishes Work] --> B{Zero-Noise Filter}
    B -- Pure Q&A / Skip --> Z[Silent Pass 0ms Token Cost]
    B -- Substantive Deliverable --> C[Run Acceptance Engine]
    C --> D[Tier 1/2/3 Red-Team Audit]
    D --> E[Direct Fix & Re-Verify]
    E --> F{All Metrics >= 95 & 0 P0/P1?}
    F -- No: ITERATE --> C
    F -- Yes: PERFECT --> G[Log Ledger & Stop Cleanly]
```

## Key Features / 核心特性

- **Zero-Noise Smart Gating（零噪音静默过滤）**：Parses JSONL transcripts accurately; pure Q&A and greetings pass silently with zero wasted turns.
- **All-Industry Acceptance Engine（全行业自动验收引擎）**：Automatically runs Secret/Key Leak Scan, JSON/PowerShell AST, TypeScript (`tsc`), ESLint/Tests, Python (`ruff`/`mypy`/`pytest`), Go/Rust, SQL Safety, HTML WCAG/Viewport, CSV Consistency, SVG ViewBox, Image Resolution/Alpha Transparency, Markdown Lint, and **Runtime HTTP Health/Error Probes**.
- **Tier 1 / 2 / 3 Escalation（三层红队分级会审）**：
  - **Tier 1**: Direct red-team audit + machine acceptance.
  - **Tier 2**: Cold-start read-only `Red-Team Auditor` subagent.
  - **Tier 3 (Ultra-Complex / ≥5 files)**: Parallel 3-expert red-team panel (*Architecture & Correctness* / *Security & Reliability* / *Craft & Beyond-Standard*) + staged regression fixing.
- **Iterative Loop Until Perfect（多轮迭代直至完美停机）**：Loops up to 8 rounds until `[APEX_VERDICT: PERFECT]` is verified at the end of the final model response.
- **Project-Level Rules & Self-Evolution（项目规范与自进化）**：Auto-loads `.apex-audit.md` from workspace root; `evolve-audit-rules.ps1` promotes recurring defects from `.apex-audit-log.md` into permanent pre-emptive rules.

## Quick Start / 1 分钟一键安装

### Windows (One-Click / 双击安装)
1. Download or clone this repository.
2. Double-click **`install.bat`** (or run `.\install.ps1 -Target All`).
   - Automatically installs to **Antigravity** (full plugin + `Stop` hook), **Claude Code**, **Cursor**, and **Codex**.
3. For any other AI agent (ChatGPT, Windsurf, Cline, Copilot, etc.), paste **`UNIVERSAL_AGENT_PROMPT.md`** into your system prompt or rules file.

### Escape Hatch / 手动跳过
Include `[skip-audit]`, `/skip-audit`, or `跳过审核` in any prompt to bypass the gate for quick drafts.

## Measured Benchmarks / 实测性能

| Benchmark | Measured Result |
| :--- | :--- |
| Pure Q&A Silent Pass-Through | **723 ms** avg (PowerShell 5.1 cold-start) |
| 2,000-Line / 269 KB Transcript Parsing | **772 ms** (+49 ms overhead) |
| 8-Round Circuit Breaker & Multi-Conv Isolation | **100% Pass** |
| Cross-Domain Defect Detection & Fix-Loop E2E | **100% Pass** |

## Contributing / 参与贡献
PRs are warmly welcomed — especially **macOS/Linux `.sh` ports** and **new domain acceptance validators**! See [CONTRIBUTING.md](./CONTRIBUTING.md).

## License
[MIT](./LICENSE)


---

## 🌐 关注【AI红队】全网官方矩阵 / Follow AI Red Team

| 平台 | 官方账号 | 直达方式 / 亮点 |
| --- | --- | --- |
| **微信公众号** | **AI红队** | 微信搜索 `AI红队`，后台回复 **`开源`** 直达全部每日开源源码总库 |
| **X (Twitter)** | **[@autospaceking](https://x.com/autospaceking)** | `AI Red Team · Felix` — 每日英文开源速报与基准数据 |
| **B站 (Bilibili)** | **[AI红队](https://space.bilibili.com/179435298)** | 16:9 黑白钢笔漫画硬核科普视频 |
| **抖音 (Douyin)** | **AI红队**（抖音号：`MVUU`） | 抖音搜索 `AI红队`，1 分钟看懂每日硬核开源神器 |
| **小红书** | **AI红队** | 每日 ≥4 张零乱码硬核架构图与红队打分卡 |
