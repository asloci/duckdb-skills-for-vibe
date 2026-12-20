# duckdb-skills-for-vibe

[DuckDB skills](https://github.com/duckdb/duckdb-skills) are Claude-centric, and there’s nothing wrong with that. This repo contains the same skills modified for [Mistral Vibe](https://github.com/mistralai/mistral-vibe), generated from upstream by `sync-upstream.sh` and the rules in `vibe-transforms.conf`.

## Install

```bash
npx skills add asloci/duckdb-skills-for-vibe -g -y
```

Or copy manually: `cp -r skills/* ~/.agents/skills/`

## Update

Re-run the install command to get the latest version (or `npx skills update` to update all your installed skills at once), then reload Vibe so it picks them up:

```bash
npx skills add asloci/duckdb-skills-for-vibe -g -y
```

Then run `/reload` in Vibe.

## Example usage

Launch Vibe with `vibe`, then attach a database and query it:

```
/attach-db /path/to/your-database.duckdb
/query SELECT * FROM my_table LIMIT 10
```

## For maintainers

The files in `skills/` are **generated**. Don’t edit them by hand — manual edits are overwritten on the next sync. To change how skills are adapted, add a rule to `vibe-transforms.conf` and re-run the sync:

```bash
./sync-upstream.sh --check    # is upstream ahead?
./sync-upstream.sh --dry-run  # preview what would change
./sync-upstream.sh            # sync (interactive)
git push origin main          # publish, so installs get the update
```

Transform rule format: `DIRECTIVE|file-glob|search|replace` — see `vibe-transforms.conf` for examples.

## License

The skill content is MIT — see [LICENSE](LICENSE). A copy ships inside each skill folder, so the notice travels with the skills when installed. The skill content derives from `duckdb/duckdb-skills` (MIT, Stichting DuckDB Foundation); its license comes from upstream and stays MIT.

The sync tooling (`sync-upstream.sh`, `vibe-transforms.conf`) is original to this repo and licensed under the ISC license — see [LICENSE-ISC.txt](LICENSE-ISC.txt) and the SPDX headers in each file. ISC and MIT are functionally equivalent permissive licenses, so the whole repo is permissively licensed.

> Note: this repo shares no git history with upstream, so syncing is file-based (`sync-upstream.sh`), not `git merge`.
