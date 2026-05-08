#!/bin/bash
# Updates ~/.claude/skills/ from the psagents GitHub org.
# - Clones skill repos that are missing locally
# - Pulls updates for skill repos already present
# - Never removes local-only skills
# Requirements: git, curl

set -euo pipefail

ORG="psagents"
SKILLS_DIR="${HOME}/.claude/skills"

# Repos to skip even if they have a SKILL.md
IGNORE=(".github" "psagents.github.io")

# ── helpers ────────────────────────────────────────────────────────────────

info()    { echo "[update-skills] $*"; }
warning() { echo "[update-skills] WARNING: $*" >&2; }

is_ignored() {
    local name="$1"
    for ignored in "${IGNORE[@]}"; do
        [[ "$name" == "$ignored" ]] && return 0
    done
    return 1
}

has_skill_md() {
    local repo="$1"
    local status
    status=$(curl -s -o /dev/null -w "%{http_code}" \
        "https://raw.githubusercontent.com/${ORG}/${repo}/main/SKILL.md")
    [[ "$status" == "200" ]]
}

# ── fetch org repo list (handles up to 100 repos) ──────────────────────────

info "Fetching repo list from github.com/${ORG} ..."
repos=$(curl -sf "https://api.github.com/orgs/${ORG}/repos?per_page=100" \
    | grep '"name"' \
    | awk -F'"' '{print $4}') || {
    echo "[update-skills] ERROR: Could not reach GitHub API. Check your internet connection." >&2
    exit 1
}

if [[ -z "$repos" ]]; then
    info "No repos found in the ${ORG} org. Nothing to do."
    exit 0
fi

mkdir -p "$SKILLS_DIR"

# ── process each repo ───────────────────────────────────────────────────────

updated=0
installed=0
skipped=0

for repo in $repos; do
    if is_ignored "$repo"; then
        continue
    fi

    if ! has_skill_md "$repo"; then
        continue
    fi

    skill_path="${SKILLS_DIR}/${repo}"

    if [[ -d "${skill_path}/.git" ]]; then
        info "Updating  ${repo} ..."
        if git -C "$skill_path" pull --quiet 2>&1; then
            (( updated++ )) || true
        else
            warning "Could not update ${repo} — skipping."
            (( skipped++ )) || true
        fi
    else
        # Folder exists but was not cloned — replace it with a clean clone
        [[ -d "$skill_path" ]] && rm -rf "$skill_path"
        info "Installing ${repo} ..."
        if git clone --quiet "https://github.com/${ORG}/${repo}.git" "$skill_path" 2>&1; then
            (( installed++ )) || true
        else
            warning "Could not install ${repo} — skipping."
            (( skipped++ )) || true
        fi
    fi
done

# ── summary ─────────────────────────────────────────────────────────────────

echo ""
info "Done. Installed: ${installed}  Updated: ${updated}  Skipped: ${skipped}"
