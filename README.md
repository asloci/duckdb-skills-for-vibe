# duckdb-skills-for-vibe
[DuckDB skills](https://github.com/duckdb/duckdb-skills) are Claude-centric, and there’s nothing wrong with that. This repo contains versions of the skills modified for Mistral’s Vibe, where applicable.

## Install

Manually copy the folder for each skill to your home skills folder:

`~/.agents/skills/`

Or use npx to install the kills globally for Vibe to use:

`npx skills add asloci/duckdb-skills-for-vibe -g -y`

## Example usage

Launch Vibe-CLI:

`vibe`

Use /attach-db skill to attach an existing DuckDB file and /query to run some SQL on one of the tables:

`/attach-db /path/to/your-database.duckdb`

`/query SELECT * FROM my_table LIMIT 10`

## Includes

```
skills/
├── attach-db/
│   └── SKILL.md
├── convert-file/
│   └── SKILL.md
├── duckdb-docs/
│   └── SKILL.md
├── install-duckdb/
│   ├── SKILL.md
├── query/
│   └── SKILL.md
├── read-file/
│   └── SKILL.md
├── read-memories/
│   └── SKILL.md
├── s3-explore/
│   └── SKILL.md
├── spatial/
│   ├── SKILL.md
│   └── references/
│       ├── functions.md
│       └── overture.md
```

Note: Original README.md file and eval.sh script have been removed.

## Keeping in sync with upstream

This repo tracks [duckdb/duckdb-skills](https://github.com/duckdb/duckdb-skills) (Claude-centric) and applies Vibe-specific modifications automatically.

### Quick start

```bash
# Check if upstream has changes you're missing
./sync-upstream.sh --check

# Preview what would change (no modifications)
./sync-upstream.sh --dry-run

# Sync with upstream (interactive)
./sync-upstream.sh

# Sync without prompts (for automation/CI)
./sync-upstream.sh --force
```

### How it works

1. Fetches latest from `upstream/main`
2. Compares upstream files with local files
3. Copies new/changed files from upstream
4. Applies Vibe-specific transforms (defined in `vibe-transforms.conf`)
5. Removes files that were deleted upstream
6. Commits the result

### Vibe-specific modifications

Transformations are declared in `vibe-transforms.conf`:

```
# Format: DIRECTIVE|file-glob|search|replace
EXCLUDE|skills/install-duckdb/eval.sh
REPLACE|skills/read-memories/SKILL.md|.claude/projects|.vibe/logs/session
REPLACE|skills/*/SKILL.md|Claude Code|Vibe
```

To add a new transformation, add a line to `vibe-transforms.conf`.

### Why not a true fork?

This repo was created by copying files, not via GitHub's fork button. This means:
- No shared git history with upstream
- `git merge upstream/main` won't work naturally
- The sync script handles this by copying files directly

To convert to a true fork, you would need to rebase your history onto upstream's.

## Considerations

- The temperature for mistral-medium-3.5 is set to 1.0 by default. Consider modifying the temperature to 0.7 or lower at `~/.vibe/config.toml`
