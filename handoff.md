# duckdb-skills-for-vibe — Handoff Document

> **Purpose:** Vibe-compatible fork of [duckdb/duckdb-skills](https://github.com/duckdb/duckdb-skills) with automated upstream sync.
>
> **Repo:** https://github.com/asloci/duckdb-skills-for-vibe
>
> **Last updated:** 2026-10-17

---

## 1. What This Is

A collection of [DuckDB skills](https://duckdb.org/2026/09/16/duckdb-skills) adapted for **Mistral Vibe** (CLI coding agent). The upstream repo is **Claude-centric**; this repo applies minimal, declarative transformations to make the skills work with Vibe.

### Why a separate repo?

| Upstream (duckdb/duckdb-skills) | This repo (duckdb-skills-for-vibe) |
|--------------------------------|-----------------------------------|
| Claude Code plugin format | Vibe skill format (`~/.agents/skills/`) |
| Session logs at `~/.claude/projects/` | Session logs at `~/.vibe/logs/session/` |
| Uses `claude --print` for evals | No eval.sh (Vibe doesn't have equivalent) |
| References "Claude" in descriptions | References "Vibe" in descriptions |

**Only 3 files need modification** out of 12 skill files. The rest are identical.

---

## 2. Architecture

```
┌─────────────────────────────────────────┐
│  upstream: duckdb/duckdb-skills (main)  │  ← Claude-centric, frequently updated
└─────────────────┬───────────────────────┘
                  │ git fetch
                  ▼
┌─────────────────────────────────────────┐
│  sync-upstream.sh                       │  ← Automation script
│  • --check    (report drift)            │
│  • --dry-run  (preview changes)         │
│  • --force    (non-interactive sync)    │
│  • (default)  (interactive sync)        │
└─────────────────┬───────────────────────┘
                  │ applies transforms from
                  ▼
┌─────────────────────────────────────────┐
│  vibe-transforms.conf                   │  ← Declarative Claude→Vibe rules
│  Format: DIRECTIVE|glob|search|replace  │
└─────────────────┬───────────────────────┘
                  │ produces
                  ▼
┌─────────────────────────────────────────┐
│  skills/ (Vibe-compatible)              │  ← Published to GitHub
│  ├── attach-db/SKILL.md                 │
│  ├── convert-file/SKILL.md              │
│  ├── duckdb-docs/SKILL.md               │
│  ├── install-duckdb/SKILL.md            │
│  ├── query/SKILL.md                     │
│  ├── read-file/SKILL.md                 │
│  ├── read-memories/SKILL.md  ← modified │
│  ├── s3-explore/SKILL.md                │
│  └── spatial/                           │
│      ├── SKILL.md                        │
│      └── references/                    │
└─────────────────────────────────────────┘
```

### Why not a "true fork"?

This repo was created by **copying files**, not via GitHub's Fork button. Consequences:

| True Fork | This Repo |
|-----------|-----------|
| Shared git history | Independent history |
| `git merge upstream/main` works | `git merge` fails (no common ancestor) |
| GitHub shows "forked from" | GitHub shows standalone repo |

**The sync script handles this** by copying files directly instead of merging.

---

## 3. Current Transforms (vibe-transforms.conf)

```bash
# Files to exclude (Claude-specific)
EXCLUDE|skills/install-duckdb/eval.sh

# read-memories: Vibe log paths differ from Claude
REPLACE|skills/read-memories/SKILL.md|.claude/projects/*/|.vibe/logs/session/
REPLACE|skills/read-memories/SKILL.md|.claude/projects/|.vibe/logs/session/
REPLACE|skills/read-memories/SKILL.md|Claude Code session logs|Vibe session logs

# convert-file: cosmetic text change
REPLACE|skills/convert-file/SKILL.md|Claude cannot produce natively|Vibe cannot produce natively

# Global replacements (all skill files)
REPLACE|skills/*/SKILL.md|Claude Code|Vibe
REPLACE|skills/*/SKILL.md|Claude|Vibe
```

**To add a new transform:** Add a line to `vibe-transforms.conf`. No code changes needed.

---

## 4. Usage Guide

### Installation (for end users)

```bash
# Option 1: npx (recommended)
npx skills add asloci/duckdb-skills-for-vibe -g -y

# Option 2: Manual copy
cp -r skills/* ~/.agents/skills/
```

### Keeping in sync with upstream

```bash
# 1. Check if upstream has changes
./sync-upstream.sh --check

# 2. Preview what would change
./sync-upstream.sh --dry-run

# 3. Sync (interactive)
./sync-upstream.sh

# 4. Push to GitHub
git push origin main
```

### Sync script modes

| Mode | Command | Use case |
|------|---------|----------|
| Check | `--check` | CI/CD, see if sync needed (exit 0 = in sync) |
| Dry run | `--dry-run` | Preview changes without modifying |
| Interactive | (no flag) | Normal use, prompts for confirmation |
| Force | `--force` | Automation, no prompts |

---

## 5. Automation: Do I Need to Check Manually?

**Currently yes** — you run `./sync-upstream.sh --check` manually. But there are better options:

### Option A: GitHub "Watch" the upstream repo (easiest)

1. Go to https://github.com/duckdb/duckdb-skills
2. Click **Watch** → **Custom** → **Releases** (or **All Activity**)
3. You'll get email notifications when upstream changes

### Option B: GitHub Actions (recommended for automation)

Create `.github/workflows/sync-upstream.yml`:

```yaml
name: Check upstream sync

on:
  schedule:
    - cron: '0 9 * * 1'  # Every Monday at 9am UTC
  workflow_dispatch:     # Allow manual trigger

jobs:
  check:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
        with:
          fetch-depth: 0

      - name: Check sync status
        run: ./sync-upstream.sh --check

      - name: Create issue if out of sync
        if: failure()
        uses: actions/github-script@v7
        with:
          script: |
            github.rest.issues.create({
              owner: context.repo.owner,
              repo: context.repo.repo,
              title: 'Upstream duckdb-skills has updates',
              body: 'Run `./sync-upstream.sh` to sync with upstream changes.'
            })
```

This **automatically creates a GitHub Issue** when upstream changes, reminding you to sync.

### Option C: Local cron job

```bash
# Add to crontab (runs every Monday at 9am)
0 9 * * 1 cd /Users/tytan/Projects/duckdb-skills-for-vibe && ./sync-upstream.sh --check && osascript -e 'display notification "duckdb-skills upstream may need syncing" with title "Sync Check"'
```

### Option D: Full auto-sync (advanced)

Modify the GitHub Actions workflow to **automatically sync and create a PR**:

```yaml
      - name: Sync and create PR
        run: |
          ./sync-upstream.sh --force
          git config user.name "github-actions"
          git config user.email "actions@github.com"
          git push origin HEAD:sync-upstream-${{ github.run_number }}
```

Then use `gh pr create` or `actions/github-script` to open a PR for your review.

---

## 6. Is This Safe to Make Public? (Professional Appearance)

### Current status: **Already public** at https://github.com/asloci/duckdb-skills-for-vibe

### Assessment: **Yes, it's professional** with minor improvements recommended.

#### What's already good:

| Aspect | Status |
|--------|--------|
| Clear README with install instructions | ✅ |
| Documented sync workflow | ✅ |
| Clean commit messages | ✅ |
| No secrets or credentials | ✅ |
| `.gitignore` covers common junk | ✅ |
| Code is documented and readable | ✅ |
| Explains why it's not a "true fork" | ✅ |

#### Recommended improvements for maximum professionalism:

| Priority | Item | Why |
|----------|------|-----|
| **High** | Add `LICENSE` file | Upstream is MIT; you should include it or choose your own. Without a license, others technically can't legally use your code. |
| **Medium** | Add `CONTRIBUTING.md` | Explains how others can contribute (even if just "fork and PR") |
| **Medium** | Add GitHub Actions for CI | Auto-run `--check` on PRs to verify sync status |
| **Low** | Add badges to README | e.g., "synced with upstream" status badge |
| **Low** | Add `CITATION.cff` | For academic/professional citation |

#### Quick fix: Add MIT License

```bash
# Copy upstream license (recommended since you're deriving from their work)
git show upstream/main:LICENSE > LICENSE
# Update copyright year if needed
```

Or create your own at https://choosealicense.com/

#### What to avoid (unprofessional):

- ❌ Committing `.DS_Store` or IDE files (already in `.gitignore`)
- ❌ Hardcoded paths or usernames in scripts
- ❌ Secrets in code (API keys, tokens)
- ❌ Large binary files
- ❌ Unclear commit messages like "fix stuff" or "update"

Your repo avoids all of these.

---

## 7. Troubleshooting

### "Local repo is out of sync with upstream"

```bash
./sync-upstream.sh --dry-run   # See what would change
./sync-upstream.sh             # Apply the sync
```

### Transform not working for a new file

1. Check the file path matches a glob in `vibe-transforms.conf`
2. Verify the search string exactly matches the upstream content (case-sensitive)
3. Test with: `./sync-upstream.sh --dry-run`

### "No common ancestor" errors

This is expected — the repo is not a true fork. The sync script handles this automatically.

### Upstream renamed/moved a skill

The sync script will:
- Copy the new file (with transforms applied)
- Detect the old file as "deleted upstream" and remove it

### Merge conflicts

Since there's no shared history, `git merge` won't work. The sync script copies files directly, so conflicts don't occur. If you manually edited a file that upstream also changed, the sync will overwrite your changes. **Commit your changes before syncing.**

---

## 8. Key Files Reference

| File | Purpose |
|------|---------|
| `README.md` | User-facing documentation, install instructions |
| `sync-upstream.sh` | Automation script for syncing with upstream |
| `vibe-transforms.conf` | Declarative Claude→Vibe transformation rules |
| `skills/*/SKILL.md` | The actual Vibe-compatible skills |
| `.gitignore` | Files to exclude from git |

---

## 9. Quick Reference Card

```bash
# Daily use
./sync-upstream.sh --check           # Am I in sync?
./sync-upstream.sh                   # Sync now

# Add a new transform
echo 'REPLACE|skills/foo/SKILL.md|Claude|Vibe' >> vibe-transforms.conf

# Install for Vibe
npx skills add asloci/duckdb-skills-for-vibe -g -y

# Git workflow
git checkout -b my-feature           # Create branch
git add -A && git commit -m "..."    # Commit
git push origin my-feature           # Push
gh pr create                         # Create PR
```

---

## 10. Contact / Attribution

- **Upstream:** [duckdb/duckdb-skills](https://github.com/duckdb/duckdb-skills) (MIT License, Stichting DuckDB Foundation)
- **This repo:** [asloci/duckdb-skills-for-vibe](https://github.com/asloci/duckdb-skills-for-vibe)
- **Blog post:** https://duckdb.org/2026/09/16/duckdb-skills
