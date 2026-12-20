#!/bin/bash
# SPDX-FileCopyrightText: 2026 Adam Slocinski
# SPDX-License-Identifier: GPL-3.0-or-later

# sync-upstream.sh - Sync duckdb-skills-for-vibe with upstream duckdb/duckdb-skills
#
# This script keeps your Vibe-compatible fork updated with the latest changes
# from the original Claude-centric repository. It applies Vibe-specific
# transformations defined in vibe-transforms.conf.
#
# Usage:
#   ./sync-upstream.sh           Interactive sync (default)
#   ./sync-upstream.sh --check   Report drift without modifying files
#   ./sync-upstream.sh --dry-run Show what would change without modifying
#   ./sync-upstream.sh --force   Sync without confirmation prompts
#
# Configuration:
#   vibe-transforms.conf - Declarative Claude→Vibe transformations
#   Format: DIRECTIVE|file-glob|search|replace
#   Directives: EXCLUDE (skip file), REPLACE (text substitution)

set -eo pipefail

# --- Configuration ---
REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
UPSTREAM="upstream"
UPSTREAM_REPO="https://github.com/duckdb/duckdb-skills.git"
BRANCH="main"
TRANSFORMS_FILE="$REPO_DIR/vibe-transforms.conf"

# --- Parse arguments ---
MODE="interactive"
for arg in "$@"; do
    case "$arg" in
        --check)   MODE="check" ;;
        --dry-run) MODE="dry-run" ;;
        --force)   MODE="force" ;;
        --help|-h)
            echo "Usage: $0 [--check|--dry-run|--force]"
            echo ""
            echo "  --check    Report drift between local and upstream without modifying"
            echo "  --dry-run  Show what would change without modifying files"
            echo "  --force    Sync without confirmation prompts"
            echo "  (default)  Interactive sync with confirmation"
            exit 0
            ;;
        *)
            echo "Unknown option: $arg"
            echo "Run '$0 --help' for usage."
            exit 1
            ;;
    esac
done

# --- Helpers ---
log_info()  { echo "  $1"; }
log_ok()    { echo "  ✓ $1"; }
log_warn()  { echo "  ⚠ $1"; }
log_error() { echo "  ✗ $1" >&2; }
log_step()  { echo ""; echo "── $1 ──"; }

# Read transforms config into arrays
declare -a EXCLUDE_PATTERNS=()
declare -a REPLACE_FILES=()
declare -a REPLACE_SEARCH=()
declare -a REPLACE_REPLACE=()

load_transforms() {
    if [ ! -f "$TRANSFORMS_FILE" ]; then
        log_error "Transforms file not found: $TRANSFORMS_FILE"
        exit 1
    fi

    local line directive file_glob search replace
    while IFS='|' read -r directive file_glob search replace || [ -n "$directive" ]; do
        # Skip comments and blank lines
        [[ "$directive" =~ ^[[:space:]]*# ]] && continue
        [[ -z "${directive// }" ]] && continue

        case "$directive" in
            EXCLUDE)
                EXCLUDE_PATTERNS+=("$file_glob")
                ;;
            REPLACE)
                REPLACE_FILES+=("$file_glob")
                REPLACE_SEARCH+=("$search")
                REPLACE_REPLACE+=("$replace")
                ;;
            *)
                log_warn "Unknown directive in $TRANSFORMS_FILE: $directive"
                ;;
        esac
    done < "$TRANSFORMS_FILE"

    log_ok "Loaded ${#EXCLUDE_PATTERNS[@]} exclude patterns, ${#REPLACE_FILES[@]} replace rules"
}

# Check if a file matches any exclude pattern
is_excluded() {
    local file="$1"
    local pattern
    for pattern in "${EXCLUDE_PATTERNS[@]}"; do
        # Use bash glob matching
        if [[ "$file" == $pattern ]]; then
            return 0
        fi
    done
    return 1
}

# Apply transformations to content (for comparison)
# Args: content, file_path (for glob matching)
# Returns: transformed content on stdout
transform_content() {
    local content="$1"
    local file_path="$2"
    local i search replace file_glob

    for i in "${!REPLACE_FILES[@]}"; do
        file_glob="${REPLACE_FILES[$i]}"
        search="${REPLACE_SEARCH[$i]}"
        replace="${REPLACE_REPLACE[$i]}"

        # Check if file matches the glob pattern
        if [[ "$file_path" == $file_glob ]]; then
            # Escape all regex metacharacters for sed (BRE)
            # Also escape & and the delimiter | for the replacement
            local search_esc replace_esc
            search_esc=$(printf '%s' "$search" | sed 's/[.[\*^$()+?{|&/]/\\&/g')
            replace_esc=$(printf '%s' "$replace" | sed 's/[&/|]/\\&/g')
            # Sentinel preserves trailing newlines through command substitution
            content=$(printf '%s' "$content" | sed "s|$search_esc|$replace_esc|g"; printf x)
            content=${content%x}
        fi
    done

    printf '%s' "$content"
}

# Apply transformations to a file
apply_transforms() {
    local file="$1"
    local modified=false
    local content
    # Sentinel preserves trailing newlines through command substitution
    content=$(cat "$file"; printf x)
    content=${content%x}
    local transformed
    transformed=$(transform_content "$content" "$file"; printf x)
    transformed=${transformed%x}

    if [ "$content" != "$transformed" ]; then
        printf '%s' "$transformed" > "$file"
        modified=true
        log_info "Transformed: $file"
    fi

    $modified && return 0 || return 1
}

# --- Main ---
cd "$REPO_DIR"

echo "=========================================="
echo "DuckDB Skills Sync for Vibe"
echo "=========================================="
echo "Mode: $MODE"
echo "Repo: $REPO_DIR"
echo ""

# Step 1: Verify git repo
if [ ! -d "$REPO_DIR/.git" ]; then
    log_error "Not in a git repository. Run from the repo root."
    exit 1
fi

# Step 2: Setup upstream remote if needed
if ! git remote | grep -q "^$UPSTREAM$"; then
    log_step "Setting up upstream remote"
    git remote add "$UPSTREAM" "$UPSTREAM_REPO"
    log_ok "Added upstream remote: $UPSTREAM_REPO"
fi

# Step 3: Fetch upstream
log_step "Fetching upstream"
git fetch "$UPSTREAM" 2>&1 | sed 's/^/  /'
log_ok "Fetched $UPSTREAM/$BRANCH"

# Step 4: Load transforms
log_step "Loading transforms"
load_transforms

# Step 5: Determine what changed upstream
log_step "Analyzing upstream changes"

# Get list of files in upstream skills/ (bash 3.2 compatible)
UPSTREAM_FILES=()
while IFS= read -r line; do
    [ -n "$line" ] && UPSTREAM_FILES+=("$line")
done < <(git ls-tree -r --name-only "$UPSTREAM/$BRANCH" -- skills/ 2>/dev/null || true)

if [ ${#UPSTREAM_FILES[@]} -eq 0 ]; then
    log_error "Could not list files from upstream. Check that $UPSTREAM/$BRANCH exists."
    exit 1
fi

log_info "Upstream has ${#UPSTREAM_FILES[@]} files in skills/"

# Categorize files
declare -a NEW_FILES=()
declare -a CHANGED_FILES=()
declare -a UNCHANGED_FILES=()
declare -a EXCLUDED_FILES=()
declare -a TRANSFORM_NEEDED=()

for file in "${UPSTREAM_FILES[@]}"; do
    # Check if excluded
    if is_excluded "$file"; then
        EXCLUDED_FILES+=("$file")
        continue
    fi

    # Check if file exists locally
    if [ ! -f "$file" ]; then
        NEW_FILES+=("$file")
        continue
    fi

    # Compare content: get upstream version, apply transforms, compare with local
    upstream_content=$(git show "$UPSTREAM/$BRANCH:$file" 2>/dev/null) || continue
    local_content=$(cat "$file")
    transformed_content=$(transform_content "$upstream_content" "$file")

    if [ "$transformed_content" = "$local_content" ]; then
        UNCHANGED_FILES+=("$file")
    else
        CHANGED_FILES+=("$file")
    fi
done

# Also check for local files that don't exist upstream (deleted upstream)
declare -a DELETED_UPSTREAM=()
while IFS= read -r file; do
    if ! git cat-file -e "$UPSTREAM/$BRANCH:$file" 2>/dev/null; then
        if ! is_excluded "$file"; then
            DELETED_UPSTREAM+=("$file")
        fi
    fi
done < <(find skills -type f 2>/dev/null || true)

# --- Report ---
echo ""
echo "=========================================="
echo "Sync Analysis"
echo "=========================================="
echo ""
echo "Upstream commit: $(git log -1 --oneline "$UPSTREAM/$BRANCH")"
echo "Local commit:    $(git log -1 --oneline HEAD)"
echo ""
echo "Files in upstream: ${#UPSTREAM_FILES[@]}"
echo "  New (not in local):     ${#NEW_FILES[@]}"
echo "  Changed (needs update): ${#CHANGED_FILES[@]}"
echo "  Unchanged:              ${#UNCHANGED_FILES[@]}"
echo "  Excluded (Claude-only): ${#EXCLUDED_FILES[@]}"
echo "  Deleted upstream:       ${#DELETED_UPSTREAM[@]}"
echo ""

if [ ${#NEW_FILES[@]} -gt 0 ]; then
    echo "New files from upstream:"
    for f in "${NEW_FILES[@]}"; do echo "  + $f"; done
    echo ""
fi

if [ ${#CHANGED_FILES[@]} -gt 0 ]; then
    echo "Changed files (need sync):"
    for f in "${CHANGED_FILES[@]}"; do echo "  ~ $f"; done
    echo ""
fi

if [ ${#DELETED_UPSTREAM[@]} -gt 0 ]; then
    echo "Files deleted upstream (consider removing):"
    for f in "${DELETED_UPSTREAM[@]}"; do echo "  - $f"; done
    echo ""
fi

if [ ${#EXCLUDED_FILES[@]} -gt 0 ]; then
    echo "Excluded files (Claude-specific, skipped):"
    for f in "${EXCLUDED_FILES[@]}"; do echo "  ✗ $f"; done
    echo ""
fi

# --- Check mode: report only ---
if [ "$MODE" = "check" ]; then
    echo "=========================================="
    if [ ${#NEW_FILES[@]} -eq 0 ] && [ ${#CHANGED_FILES[@]} -eq 0 ] && [ ${#DELETED_UPSTREAM[@]} -eq 0 ]; then
        echo "✓ Local repo is in sync with upstream"
        echo "=========================================="
        exit 0
    else
        echo "⚠ Local repo is out of sync with upstream"
        echo "  Run './sync-upstream.sh' to sync"
        echo "=========================================="
        exit 1
    fi
fi

# --- Determine if sync is needed ---
if [ ${#NEW_FILES[@]} -eq 0 ] && [ ${#CHANGED_FILES[@]} -eq 0 ] && [ ${#DELETED_UPSTREAM[@]} -eq 0 ]; then
    echo "=========================================="
    echo "✓ Already up to date with upstream"
    echo "=========================================="
    exit 0
fi

# --- Dry-run mode: show what would happen ---
if [ "$MODE" = "dry-run" ]; then
    echo "=========================================="
    echo "Dry Run - Would perform these actions:"
    echo "=========================================="
    echo ""
    for f in "${NEW_FILES[@]}"; do
        echo "  Would copy: $f"
    done
    for f in "${CHANGED_FILES[@]}"; do
        echo "  Would update: $f"
    done
    for f in "${DELETED_UPSTREAM[@]}"; do
        echo "  Would delete: $f"
    done
    echo ""
    echo "  Would apply Vibe transforms from $TRANSFORMS_FILE"
    echo ""
    echo "Run without --dry-run to apply changes."
    exit 0
fi

# --- Interactive confirmation ---
if [ "$MODE" = "interactive" ]; then
    echo "=========================================="
    echo "This will modify your local repository."
    echo "=========================================="
    echo ""
    read -p "Proceed with sync? (y/n): " -n 1 -r
    echo ""
    if [[ ! $REPLY =~ ^[Yy]$ ]]; then
        echo "Sync cancelled."
        exit 0
    fi
fi

# --- Perform sync ---
log_step "Syncing files from upstream"

# Create temp directory for upstream checkout
TEMP_DIR=$(mktemp -d)
trap 'rm -rf "$TEMP_DIR"' EXIT

# Shallow clone upstream for file access
git clone --depth 1 --branch "$BRANCH" "$UPSTREAM_REPO" "$TEMP_DIR" 2>&1 | sed 's/^/  /' || {
    log_error "Failed to clone upstream"
    exit 1
}

# Copy new and changed files
SYNCED=0
for file in "${NEW_FILES[@]}" "${CHANGED_FILES[@]}"; do
    if [ -f "$TEMP_DIR/$file" ]; then
        mkdir -p "$(dirname "$file")"
        cp "$TEMP_DIR/$file" "$file"
        log_ok "Synced: $file"
        SYNCED=$((SYNCED + 1))
    fi
done

# Handle deleted files
for file in "${DELETED_UPSTREAM[@]}"; do
    if [ -f "$file" ]; then
        rm "$file"
        log_ok "Removed: $file (deleted upstream)"
        SYNCED=$((SYNCED + 1))
    fi
done

# Remove empty directories
find skills -type d -empty -delete 2>/dev/null || true

log_ok "Synced $SYNCED files"

# --- Apply Vibe transforms ---
log_step "Applying Vibe transforms"

TRANSFORMED=0
while IFS= read -r file; do
    if apply_transforms "$file"; then
        TRANSFORMED=$((TRANSFORMED + 1))
    fi
done < <(find skills -name "*.md" -type f 2>/dev/null || true)

log_ok "Applied transforms to $TRANSFORMED files"

# --- Show diff ---
log_step "Review changes"
git status --short
echo ""
git diff --stat

# --- Commit ---
if [ "$MODE" = "force" ]; then
    COMMIT_MSG="Sync with upstream duckdb-skills and apply Vibe transforms"
    git add -A
    git commit -m "$COMMIT_MSG"
    log_ok "Committed: $COMMIT_MSG"
else
    echo ""
    read -p "Commit these changes? (y/n): " -n 1 -r
    echo ""
    if [[ $REPLY =~ ^[Yy]$ ]]; then
        COMMIT_MSG="Sync with upstream duckdb-skills and apply Vibe transforms"
        git add -A
        git commit -m "$COMMIT_MSG"
        log_ok "Committed: $COMMIT_MSG"
    else
        log_warn "Changes not committed. Review with 'git diff' and commit manually."
    fi
fi

echo ""
echo "=========================================="
echo "✓ Sync complete!"
echo "=========================================="
echo ""
echo "To push to your remote:"
echo "  git push origin $(git branch --show-current)"
echo ""
