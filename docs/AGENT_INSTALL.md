# AI Agent installation and integration

This is a deterministic local build and verification guide. It applies to the v0.2.3 stable source release.

## 1. Supported environment

- **Supported target:** macOS 14 or later. Build and CLI tests have been performed on Apple Silicon. Intel Macs are unverified; Windows, Linux, iOS and mobile controllers are not supported deployment targets.
- **Tools:** Git, Xcode or selected developer toolchain providing Swift 5.10+ with macOS SDK >=14; standard macOS Bash, codesign, plutil, sqlite3. No external package manager or model credential is required.
- **Network:** clone and developer tool installation require network access. The build contains no third-party Swift package dependencies; core use is offline.
- **Permissions:** ordinary user-local folders. Do not request Full Disk Access or sudo for installation. Ask before installing Xcode, changing toolchain settings, changing a workspace or launching software.
- **Distribution:** local ad-hoc signing. Not Apple-notarized. Never bypass Gatekeeper or download unverified binaries.
- **Build security:** the provided script calls SwiftPM with `--disable-sandbox`; this is not a command to disable OS protections, but it reduces package-build isolation. Inspect the source and scripts before building.

Preflight:

```bash
sw_vers -productVersion
uname -m
git --version
xcode-select -p
xcrun --find swiftc
swift --version
xcrun --sdk macosx --show-sdk-version
```

Stop on unsupported OS or missing tools. If the OS or SDK version is below 14, do not attempt the macOS build. If Swift is older than 5.10, ask the user to select/install an appropriate official Apple toolchain. Do not assume that Command Line Tools alone satisfy the SDK requirement.

## 2. Clone, build and verify

Choose a new directory under a user-approved path, outside private project data. If it exists, inspect and preserve it; never overwrite.

```bash
git clone https://github.com/666-shit/NavieLab.git
cd NavieLab
git status --short --branch
git rev-parse --short HEAD
./script/test.sh
CONFIGURATION=release ./script/build_and_run.sh --build-only
```

For an exact reproducible version, use `git checkout v0.2.3` after cloning. Do not merge branches on the user’s behalf.

The test script builds and runs XCTest, then tests CLI concurrent writes, conflict checks, search and field projection, priority, collaboration, board and maintenance under a temporary workspace. Stop and report exact errors rather than claiming success on a failed test. The build-only path does not launch the GUI or stop a running app. The build writes only inside the source tree; it bundles `NavieLab` and `navie` plus README/AGENTS and app assets.

```bash
APP="$PWD/dist/Navie Lab.app"
CLI="$APP/Contents/MacOS/navie"
test -x "$APP/Contents/MacOS/NavieLab"
test -x "$CLI"
codesign --verify --strict --deep "$APP"
"$CLI" --help
printf 'App: %s\nCLI: %s\n' "$APP" "$CLI"
```

## 3. First-run smoke test (never use live data)

The following only creates synthetic records in a newly created private temporary directory. Retain the directory until verification is complete; no real workspace is touched.

```bash
SMOKE="$(mktemp -d)"
"$CLI" status --home "$SMOKE"
PROJECT_JSON="$("$CLI" add project --title "Install smoke test" --agent "InstallCheck" --home "$SMOKE")"
PROJECT_ID="$(printf '%s' "$PROJECT_JSON" | plutil -extract id raw -o - -)"
TASK_JSON="$("$CLI" add task --title "Verify installation" --project "$PROJECT_ID" --agent "InstallCheck" --home "$SMOKE")"
TASK_ID="$(printf '%s' "$TASK_JSON" | plutil -extract id raw -o - -)"
REV="$(printf '%s' "$TASK_JSON" | plutil -extract revision raw -o - -)"
"$CLI" edit "$TASK_ID" --rev "$REV" --phase active --agent "InstallCheck" --note "Smoke test started" --home "$SMOKE"
"$CLI" show "$TASK_ID" --home "$SMOKE"
"$CLI" history "$TASK_ID" --home "$SMOKE"
"$CLI" export --markdown --home "$SMOKE"
```

Expect JSON for status, created entries, edit, show and history; an active task with revision incremented, and Markdown containing the synthetic task name. The user may delete that specific temporary test directory afterwards. Do not delete or overwrite an active production database.

If requested, launch the GUI using `open "$APP"`. Do not use the ordinary run script before checking whether the user is editing an existing app; non-build-only modes may stop a process from the same build location. On the first real launch, the app can initialize its default workspace.

## 4. Connect to the user's existing environment

The UI's 智能体 (Agents) page shows the bundled CLI path and instructions. Keep the app and CLI on the same workspace. Default: `~/Library/Application Support/Navie Lab/Workspace/`; a custom location is saved in `~/Library/Application Support/Navie Lab/location.txt`.

If the user explicitly authorizes a specific workspace, confirm the selected directory; use `--home` consistently. If the selected workspace is missing or unavailable, stop. Do not create a replacement workspace and pretend it is the original. Do not inspect databases outside the authorized scope.

Example read/hand-off cycle:

```bash
"$CLI" status
"$CLI" list project
"$CLI" list task --phase active
"$CLI" ready
"$CLI" brief "TASK_UUID"
# Read current revision, then use claim, prove, handoff and review according to AGENTS.md.
"$CLI" history "TASK_UUID" --brief --limit 5
```

The placeholders are not literal commands to run. Use an actual UUID/revision/name and only write once authorized. Read latest revision before edits. On conflict, re-read and reconcile. Do not self-accept tasks or set them to done. Human-delegated accept/reject requires explicit permission for the specific review and follows AGENTS.md. No external provider-specific API is required; local agents need permission to run this executable and access the approved workspace. Web-only agents without local execution cannot directly call this CLI.

## 5. Backup, migration and uninstall

- `navie backup` creates and checks a local SQLite snapshot; store it privately. SQLite snapshots include the message board but exclude the Attachments directory; copy it separately. Markdown/JSON exports are not complete history backups and omit collaboration history and messages.
- Version 3 workspaces are incompatible with older applications; stop old app/CLI writers before first upgrade. The old-workbench import is preview-only by default. Stop old writes, inspect preview, obtain explicit approval, then apply. Do not use `--apply` without user approval.
- To restore, copy a backup into a **new empty directory**, name it `navie.sqlite3`, switch workspace via settings and verify; never replace an active database in place.
- The app bundle and source tree can be removed separately from personal data. Keep the user's workspace intact unless they explicitly ask to delete it.
- Current database and backups are not app-encrypted. Limit filesystem permissions and external agent context. The app won't automatically call external models or read other chat history.

## 6. Agent completion report

Return: selected branch/commit, macOS and architecture, Swift/SDK, tests passed/failed, build artifacts, CLI smoke-test evidence, and verified source/CLI paths. Mention unsupported environments or any user step needed; do not claim installation was successful before checking the artifact.

