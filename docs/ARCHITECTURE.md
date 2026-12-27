# Technical architecture

Navie Lab is organized as a Swift Package Manager project (tools version 5.10; macOS 14 minimum), with two executables and a shared core. It intentionally separates the local data/workflow engine from the GUI and AI provider.

| Layer | Responsibility | Code |
|---|---|---|
| Native GUI | Windows, navigation, editing, dashboard, settings and menu bar | Sources/NavieLab |
| Agent entry | CLI parser, JSON results, error status, record commands | Sources/navie |
| Core | Models, validation, transactions, backup, legacy import | Sources/NavieCore |
| Persistence | Local SQLite3 schema v3; entries, events, collaboration and messages tables | Database.swift, Store.swift |
| Verification | XCTest, CLI concurrency, collaboration, board and maintenance scenarios | Tests/NavieCoreTests, script/test.sh |

```mermaid
flowchart TD
  Agent[Authorized agent] --> CLI[navie CLI]
  Person[Human] --> UI[SwiftUI]
  CLI --> Core[NavieCore]
  UI --> Core
  Core -->|transactions and versions| DB[(SQLite3 local workspace)]
  Core -->|export / checked snapshots| Backup[Local files]
```

## Data and coordination

- Records use UUIDs and support seven types: project, task, knowledge, idea, prompt, note and milestone.
- Task/project phases: todo → active → review → done; completion requires review/acceptance, and progress is distinct from evidence.
- Agent identities are self-declared strings. The core validates record state and revision numbers and coordinates leases; it does not implement a per-agent ACL. Authorized delegated acceptance has local guardrails, not cryptographic identity verification. Conflicting writes require re-read and reconciliation.
- SQLite uses prepared statements, a 5-second busy timeout and transactional writes. The events table stores versioned records and handoff notes. The GUI periodically refreshes local state so CLI modifications become visible.
- On a new workspace, the directory is created with mode 0700 and database 0600. Database and backups are not encrypted. Keep them out of source control. Local file permissions are not a sandbox for other processes running as the same user.
- A checked SQLite backup preserves database contents; SQLite snapshots include messages, but not attachments; back up Attachments separately. Markdown/JSON exports are useful human- and machine-readable snapshots, not full history backups.
- v0.2.3 uses Swift Charts, a SwiftUI Canvas collaboration pulse, shared theme/components, and menu bar states. The three-view workspace exposes project priorities, due entries, decisions, evidence and handoff logs. Compact CLI projections and history help limit context usage; the optional message board is intentionally independent of task revisions. The pulse reflects local recorded activity, not continuous observation of an agent or proof of causality.
- No remote server, model runtime, provider API integration, cloud synchronization or unattended agent orchestration is implemented. App and CLI do not execute instructions embedded in record content.

## Deployment

macOS-first, source builds. A future cross-platform UI must deliberately preserve data interoperability, schema/version compatibility and the CLI contract. Platform support, encryption, fine-grained authorization, automatic knowledge collection and packaging/notarization are future work, not existing guarantees.

See [Agent install guide](AGENT_INSTALL.md) for a reproducible setup and smoke test, and [AGENTS.md](../AGENTS.md) for mutation and handoff rules.

