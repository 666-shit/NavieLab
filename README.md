# Navie Lab

**You set the direction. Your AI agents move the work forward. Your data stays yours.**

Navie Lab is a local-first macOS project workspace built for people juggling multiple long-running projects with AI agents. It gives you one place to see what is happening, what is done, what needs your judgment, and where to pick up next.

[中文介绍](README.zh-CN.md) · [Agent installation & integration](docs/AGENT_INSTALL.md) · [Architecture](docs/ARCHITECTURE.md) · [AGENTS.md](AGENTS.md)

> Current release: v0.2.3. The interface currently uses Simplified Chinese. **v0.3 is planned to support English and Japanese.** No cloud account, subscription, or model API key is needed for its core features.

## Why Navie Lab?

Instead of creating another AI chatbot or requiring everyone to use one AI provider, Navie Lab makes **the project itself the shared context**. You can work with a coding agent today, use a research agent tomorrow, and let a different agent resume later without starting from scratch.

- **One dashboard, many projects:** track tasks, progress, pending reviews, notes, and recent activity.
- **Agent-first by design:** a documented local CLI with structured JSON, not a UI that agents have to click through.
- **Continuity without vendor lock-in:** atomic task claims, structured handoffs, attached evidence, and revision history.
- **Local by default:** SQLite on your Mac, working offline, with export, checked backups, and reversible archive.
- **Human judgment stays central:** a decision queue and evidence-based review; delegated acceptance requires explicit authorization.

For independent developers, creators, researchers, project leads, and anyone coordinating multiple AI workflows.

## Get started

| Requirement | Supported now |
|---|---|
| Platform | macOS 14 or later |
| Architecture | Apple Silicon / arm64 tested; Intel has not been validated |
| Build environment | Xcode / selected toolchain with Swift 5.10+ and macOS 14+ SDK |
| Other tools | Git, Bash and standard macOS command-line utilities |
| Network | Needed to obtain source and toolchain; not needed for core local operation |
| Runtime | No Node.js, Python service, Docker, API key, or cloud account required |

Windows, Linux, iOS and remote synchronization are not supported at present.

### Install from source

Use Terminal, or ask an AI agent to follow the same checked steps in [AGENTS.md](AGENTS.md).

```bash
sw_vers -productVersion
uname -m
xcrun --find swiftc
swift --version
xcrun --sdk macosx --show-sdk-version

git clone https://github.com/666-shit/NavieLab.git
cd NavieLab
./script/test.sh
CONFIGURATION=release ./script/build_and_run.sh --build-only
open "dist/Navie Lab.app"
```

If the compiler or SDK is missing, install Xcode through Apple and select its toolchain before continuing. Do not run setup commands with sudo or disable macOS security protections. The local build script uses an ad-hoc signature, not Apple notarization; build from reviewed source. SwiftPM's build sandbox is disabled by the existing script, so only build code you trust. No downloadable signed installer is promised yet.

**Current stable source:** `main` / `v0.2.3`. The older `phase1/pulse` branch is retained as a historical preview. See the [Chinese user guide](docs/USER_GUIDE.zh-CN.md) for keyboard shortcuts, workflows, and recovery instructions.

### Give this prompt to an AI agent

> Install Navie Lab from https://github.com/666-shit/NavieLab on this Mac. Read AGENTS.md and docs/AGENT_INSTALL.md. Check platform, Swift and SDK, build from source without opening or modifying my real workspace, run all tests, then verify the CLI using a temporary workspace. Report the exact executable path and test result. Do not install global dependencies, change permissions, upload data or access my existing projects without asking.

After building, the bundled CLI is `dist/Navie Lab.app/Contents/MacOS/navie`. Open the app's Agent page for the runtime command path. The CLI also works while the graphical app is closed.

## How it works

```mermaid
flowchart LR
    H[Human] --> GUI[SwiftUI desktop app]
    A[Authorized external AI agents] --> CLI[navie CLI / JSON]
    GUI --> C[NavieCore]
    CLI --> C
    C --> S[(Local SQLite)]
    C --> E[Version history and handoffs]
    S --> B[Checked backup / export]
```

The app itself does **not** start a language model, read chats from other providers, execute text in project records, or send project information to an external provider. The shared Swift core manages the data and validates updates from both the GUI and CLI.

A practical workflow:

1. Create a project and a task.
2. Ask a trusted agent to read that task, work in the authorized folder, and update its status with evidence.
3. Atomically claim work, leave evidence and a structured handoff, and pass the task ID and current revision to another agent.
4. Review the result or answer a decision in Navie Lab, rather than reading every previous conversation.

### Privacy, stated precisely

Your Navie Lab database, attachments, backups and exports are local files. SQLite snapshots do not include attachment files; copy Attachments separately for full recovery. The current database is **not encrypted by the app**. File permissions help protect it, but programs running with access to your files, administrators, and authorized agents can read it. An external agent may transmit the data you give it under its own configuration. Use trusted agents, restricted workspace access, and secure storage; never grant Full Disk Access merely to install Navie Lab. Store the workspace outside the source repository.

## Roadmap

- [x] Native macOS app, project/task management and local CLI
- [x] Revision-aware changes, operation history, backup and exports
- [x] Baseline offline interface, local workspace selection and legacy import
- [x] Native charts, redesigned workspace, and menu bar collaboration pulse
- [x] Task priorities, due reminders, evidence-based review, decisions, claims and handoffs
- [x] Compact CLI search and history, optional agent message board, guarded migration
- [ ] v0.3: English and Japanese interface localization
- [ ] Later: German, French, Spanish, Portuguese and additional languages based on demand
- [ ] Further interface refinement, task dependencies and integration examples
- [ ] Packaging, notarization and broader device testing
- [ ] Evaluate Windows/Linux if demand and maintenance capacity justify it

Feedback and reproducible bug reports are welcome via GitHub Issues. Please use synthetic examples and redact personal paths, project records, credentials and logs before sharing.

## Source and licensing

This repository makes the source available for inspection. A reuse/distribution license has not yet been selected; public visibility is not an open-source licensing grant. Do not represent the project as licensed for unrestricted redistribution.

