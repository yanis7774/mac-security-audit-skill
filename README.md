# 🔐 mac-security-audit

![Platform](https://img.shields.io/badge/platform-macOS-lightgrey)
![Shell](https://img.shields.io/badge/shell-bash-green)
![Mode](https://img.shields.io/badge/mode-read--only-brightgreen)
![Agents](https://img.shields.io/badge/agents-Claude%20Code%20·%20Codex%20·%20OpenCode-blueviolet)
![License](https://img.shields.io/badge/license-MIT-blue)

A comprehensive **read-only** macOS security audit — for humans and for AI agents
(**Claude Code**, **Codex CLI**, **OpenCode**). One script maps your Mac's security
posture into a clean Markdown report; the agent skills triage the findings and
propose fixes — always with confirmation. A companion utility redacts secrets that
leaked into AI-agent logs, without deleting your history.

**🌐 [English](README.md) · [Русский](README.ru.md)**

> ⚠️ The audit script makes **no changes** to your system. Read-only by design.

## Why

Macs accumulate risk quietly: open ports, forgotten reverse tunnels, an expired
trusted root certificate still marked "trust", API keys leaked into AI-agent
transcripts. `mac-security-audit` surfaces all of it in a single pass and hands the
findings to a human or an AI agent for triage — without touching anything until you
say so.

## What it checks (27 sections)

| # | Category | Looks for |
|---|---|---|
| 1 | OS protections | SIP, FileVault, Gatekeeper, macOS version, MDM |
| 2 | Network | listening ports, external exposure (`0.0.0.0`/`*`), connections |
| 3 | Firewall | Application Firewall, stealth, pf (NAT/forwarding) |
| 4 | Remote access | SSH (:22), Screen Sharing/VNC, ARD, TeamViewer/AnyDesk |
| 5 | VPN & tunnels | Tailscale, WireGuard, OpenVPN, reverse SSH, utun interfaces |
| 6 | Traffic interception | `/etc/hosts`, DNS, system proxy |
| 7 | Certificates | third-party trusted root CAs (MITM vector) |
| 8 | Persistence (basic) | LaunchAgents/Daemons, cron, login hooks, shell rc |
| 9 | Persistence (advanced) | BTM (`sfltool dumpbtm`), system/network extensions, kext, authorization plugins |
| 10 | Processes | location (`/tmp` etc.) + code signatures of running binaries |
| 11 | Plaintext secrets | `.env`/`.netrc`/`.aws`/shell history (paths & counts only) |
| 12 | SSH keys | perms (`600`), passphrase, stray copies, `authorized_keys` |
| 13 | Users | accounts, admins, autologin, guest |
| 14 | Login history | recent logins, foreign/remote sessions |
| 15 | Browser extensions | Chrome, Brave, Edge, Yandex, Opera, Vivaldi, Arc + Firefox/Safari |
| 16 | TCC privacy | Accessibility, Input Monitoring, Screen Recording, Full Disk, Automation |
| 17 | Secrets in AI-agent logs | Claude Code / Codex / Cursor / Windsurf transcripts (types & counts, no values) |
| 18 | OS updates | auto-update, security patches, XProtect version, history |
| 19 | App signatures | `codesign` across all of `/Applications`, flags unsigned/unknown |
| 20 | Provenance | quarantine attribute (download source), recently installed |
| 21 | Backups & lock | Time Machine, password-on-wake + Find My/firmware (manual) |
| 22 | Browser passwords | saved-password counts per profile (no values) |
| 23 | IDE extensions | VS Code / Cursor / Windsurf — counts (supply-chain) |
| 24 | Outbound map | process→IP grouped, beaconing/C2 detection |
| 25 | Keychains | list of keychains (no contents) |
| 26 | Privilege escalation | `sudoers.d`, world-writable `$PATH` dirs, `DYLD_*` injection |
| 27 | Sharing services | SMB/AFP/print/media/screen — listening ports & processes |

Full "normal / suspicious / fix-with-rollback" reference: [`docs/CHECKS.md`](docs/CHECKS.md).
Manual checks beyond the script (router, Apple ID, physical): [`docs/MANUAL-CHECKS.md`](docs/MANUAL-CHECKS.md).

## Example output

```markdown
# 🔐 macOS Security Audit
- Host: example-macbook   ·   macOS: 26.5 (25F71)

## 📋 Summary
- 🔴 Firewall: DISABLED
- 🟡 Inbound SSH (port 22): OPEN
- 🟢 FileVault: on   ·   🟢 SIP: on   ·   🟢 Gatekeeper: on
- 🟡 Listeners on all interfaces: 3

> 1 critical, 2 warnings. Heuristic — a human/agent makes the call per section.
```

## Quick start (no agent)

```bash
git clone https://github.com/<you>/mac-security-audit.git
cd mac-security-audit
bash bin/mac-security-audit.sh
```

The report lands on your Desktop: `~/Desktop/mac-security-report-<date>.md`.
Some checks (pf, profiles, BTM, TCC) need `sudo`/Full Disk Access — the script prints
the exact commands to run manually.

## Install for AI agents

Each agent has its skill in its native location — same engine, three thin wrappers:

### Claude Code → `skills/mac-security-audit/`
```bash
cp -r skills/mac-security-audit ~/.claude/skills/
```
Then in Claude Code: `/mac-security-audit` (or "audit my Mac's security"). The skill
folder is self-contained (`SKILL.md` + engine + patterns).

### Codex CLI → `codex/prompts/`
```bash
cp codex/prompts/mac-security-audit.md ~/.codex/prompts/
```
Then `/mac-security-audit`. Codex also reads [`AGENTS.md`](AGENTS.md).

### OpenCode → `opencode/command/`
```bash
mkdir -p ~/.config/opencode/command
cp opencode/command/mac-security-audit.md ~/.config/opencode/command/
```
Then `/mac-security-audit`. OpenCode also reads [`AGENTS.md`](AGENTS.md).

> In all cases the agent: runs the script → reads the report → explains normal vs
> suspicious → proposes fixes with rollback, changing nothing without your confirmation.

## Redaction: clean secrets out of agent logs

If section 17 finds tokens in AI-agent logs, redact them **without deleting history** —
`bin/redact-agent-secrets.sh` replaces values with `[REDACTED]`, preserving structure:

```bash
bash bin/redact-agent-secrets.sh                       # DRY-RUN (changes nothing)
bash bin/redact-agent-secrets.sh --apply               # backup + redact (STRICT)
bash bin/redact-agent-secrets.sh --apply --aggressive  # + generic api_key/secret/password=
```

- **STRICT** (default): vendor tokens (`sk-ant-`, `ghp_`, `AKIA`, `AIza`, Stripe, SendGrid…),
  **JWT** (Supabase/Auth0), **Telegram bot tokens**, **connection strings** (only the
  password is masked), **PEM private keys**. High precision.
- **AGGRESSIVE**: also generic `api_key=`/`secret=`/`password=`. Higher recall, some
  false positives (safe for logs).
- `--apply` backs up originals to your Desktop first. Masking keeps the type:
  `sk-ant-…` → `sk-ant-[REDACTED]`. JSON stays valid.
- For bare high-entropy secrets without a prefix, use
  [gitleaks](https://github.com/gitleaks/gitleaks) / [trufflehog](https://github.com/trufflesecurity/trufflehog).
- ⚠️ **Redaction ≠ rotation.** Rotate anything that ever leaked.

## Security philosophy

- **Read-only.** The audit changes nothing. Fixes are separate and confirmed.
- **Rollback for everything.** Every recommendation in `docs/CHECKS.md` ships a revert command.
- **Backup before deleting** certs/keys.
- **Reports are private.** They contain IPs, names, infra — don't commit them (see `.gitignore`).

## Requirements

- macOS (tested on macOS 26).
- `ripgrep` (`brew install ripgrep`) — recommended for section 17 (agent-log scan): tens of
  times faster than `grep` on gigabytes of logs. Falls back to `grep` with a warning.
- `python3` — optional (only to decode browser-extension names).

## Repo layout

```
skills/mac-security-audit/   → Claude Code skill (SKILL.md + engine + secret-patterns.sh)
codex/prompts/               → Codex CLI prompt
opencode/command/            → OpenCode command
AGENTS.md                    → shared contract (Codex/OpenCode read it)
bin/                         → standalone runner + redact-agent-secrets.sh
docs/CHECKS.md               → reference: normal / suspicious / fix-with-rollback
docs/MANUAL-CHECKS.md        → manual checklists (router, Apple ID, physical)
examples/sample-report.md    → anonymized sample output
```

The audit engine lives inside the Claude skill folder (so the skill is self-contained
when copied); `bin/mac-security-audit.sh` is a thin wrapper for repo-root/Codex/OpenCode use.

## License

[MIT](LICENSE).
