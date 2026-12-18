#!/usr/bin/env bash
# Mechanical decisions for the task skill. The agent supplies the slug.
set -euo pipefail

usage() {
  cat >&2 <<'EOF'
usage:
  plan.sh branch-name <ref>
  plan.sh github-repo <url>
  plan.sh same-repo <url> <remote-or-name>
  plan.sh pr-number <url>
  plan.sh issue-number <url>
  plan.sh session-label <repo-basename> <slug>
EOF
  exit 2
}

branch_name() {
  local ref="$1"
  ref="${ref#refs/remotes/}"
  if [[ "$ref" == */* ]]; then
    ref="${ref#*/}"
  fi
  if [[ ! "$ref" =~ ^[A-Za-z0-9._-]+$ ]]; then
    echo "branch name must be a single segment, got: ${ref}" >&2
    exit 1
  fi
  printf '%s\n' "$ref"
}

github_repo() {
  local url="$1" owner repo
  shopt -s nocasematch
  if [[ "$url" =~ ^https?://(www\.)?github\.com/([^/]+)/([^/?#]+) ]]; then
    owner="${BASH_REMATCH[2]}"
    repo="${BASH_REMATCH[3]}"
  elif [[ "$url" =~ ^ssh://git@github\.com/([^/]+)/([^/?#]+) ]]; then
    owner="${BASH_REMATCH[1]}"
    repo="${BASH_REMATCH[2]}"
  elif [[ "$url" =~ ^git@github\.com:([^/]+)/([^/?#]+) ]]; then
    owner="${BASH_REMATCH[1]}"
    repo="${BASH_REMATCH[2]}"
  else
    exit 1
  fi
  shopt -u nocasematch
  repo="${repo%.git}"
  owner=$(printf '%s' "$owner" | tr '[:upper:]' '[:lower:]')
  repo=$(printf '%s' "$repo" | tr '[:upper:]' '[:lower:]')
  if [[ -z "$owner" || -z "$repo" || "$repo" == .* ]]; then
    exit 1
  fi
  printf '%s/%s\n' "$owner" "$repo"
}

pr_number() {
  local url="$1"
  shopt -s nocasematch
  if [[ "$url" =~ (^|://|@)(www\.)?github\.com[:/][^/]+/[^/]+/pull/([0-9]+)([^0-9]|$) ]]; then
    printf '%s\n' "${BASH_REMATCH[3]}"
    shopt -u nocasematch
    return 0
  fi
  shopt -u nocasematch
  exit 1
}

issue_number() {
  local url="$1"
  shopt -s nocasematch
  if [[ "$url" =~ (^|://|@)(www\.)?github\.com[:/][^/]+/[^/]+/issues/([0-9]+)([^0-9]|$) ]]; then
    printf '%s\n' "${BASH_REMATCH[3]}"
    shopt -u nocasematch
    return 0
  fi
  shopt -u nocasematch
  exit 1
}

sanitize() {
  local s
  s=$(printf '%s' "$1" | tr '[:upper:]' '[:lower:]' | sed -e 's/[^a-z0-9]/-/g' -e 's/-\+/-/g' -e 's/^-//' -e 's/-$//')
  if [[ -z "$s" ]]; then
    echo "empty label segment from: $1" >&2
    exit 1
  fi
  printf '%s\n' "$s"
}

session_label() {
  local repo slug label
  repo=$(sanitize "$1")
  slug=$(sanitize "$2")
  label="${repo}-${slug}"
  if ((${#label} > 64)); then
    label="${label:0:64}"
    label="${label%-}"
  fi
  printf '%s\n' "$label"
}

if [[ $# -lt 2 ]]; then
  usage
fi

cmd="$1"
shift

case "$cmd" in
  branch-name)
    [[ $# -eq 1 ]] || usage
    branch_name "$1"
    ;;
  github-repo)
    [[ $# -eq 1 ]] || usage
    github_repo "$1"
    ;;
  same-repo)
    [[ $# -eq 2 ]] || usage
    left=$(github_repo "$1")
    if [[ "$2" =~ ^[A-Za-z0-9._-]+/[A-Za-z0-9._-]+$ ]]; then
      right=$(printf '%s' "$2" | tr '[:upper:]' '[:lower:]')
    else
      right=$(github_repo "$2")
    fi
    [[ "$left" == "$right" ]]
    printf '%s\n' "$left"
    ;;
  pr-number)
    [[ $# -eq 1 ]] || usage
    pr_number "$1"
    ;;
  issue-number)
    [[ $# -eq 1 ]] || usage
    issue_number "$1"
    ;;
  session-label)
    [[ $# -eq 2 ]] || usage
    session_label "$1" "$2"
    ;;
  *)
    usage
    ;;
esac
