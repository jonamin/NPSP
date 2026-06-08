#!/usr/bin/env bash
set -euo pipefail

usage() {
    cat <<'USAGE'
Create a dedicated branch with large, incompressible binary files committed to Git.

This is intended for clone timeout testing. It makes Git history large, not just the
working tree. Do not run it on a branch you care about.

Usage:
  YES_I_REALLY_WANT_A_HUGE_REPO=1 scripts/make_huge_clone_test_branch.sh [branch] [commits] [files_per_commit] [mib_per_file]

Defaults:
  branch           clone-timeout-huge
  commits          10
  files_per_commit 2
  mib_per_file     100

Default payload size: 10 * 2 * 100 MiB = 2000 MiB before Git overhead/compression.

Examples:
  # About 2 GiB of random committed blobs.
  YES_I_REALLY_WANT_A_HUGE_REPO=1 scripts/make_huge_clone_test_branch.sh

  # About 10 GiB of random committed blobs.
  YES_I_REALLY_WANT_A_HUGE_REPO=1 scripts/make_huge_clone_test_branch.sh clone-timeout-10g 20 5 100

  # Push the test branch when ready.
  git push origin clone-timeout-huge
USAGE
}

die() {
    echo "error: $*" >&2
    exit 1
}

is_positive_integer() {
    [[ "${1:-}" =~ ^[1-9][0-9]*$ ]]
}

if [[ "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
    usage
    exit 0
fi

[[ "${YES_I_REALLY_WANT_A_HUGE_REPO:-}" == "1" ]] || die "set YES_I_REALLY_WANT_A_HUGE_REPO=1 to run this destructive test helper"

branch="${1:-clone-timeout-huge}"
commits="${2:-10}"
files_per_commit="${3:-2}"
mib_per_file="${4:-100}"

is_positive_integer "$commits" || die "commits must be a positive integer"
is_positive_integer "$files_per_commit" || die "files_per_commit must be a positive integer"
is_positive_integer "$mib_per_file" || die "mib_per_file must be a positive integer"

git rev-parse --is-inside-work-tree >/dev/null 2>&1 || die "run this from inside a Git work tree"

if [[ -n "$(git status --porcelain -- . ':(exclude)scripts/make_huge_clone_test_branch.sh')" ]]; then
    die "working tree is not clean; commit or stash existing changes first"
fi

if git show-ref --verify --quiet "refs/heads/$branch"; then
    die "branch '$branch' already exists"
fi

payload_mib=$((commits * files_per_commit * mib_per_file))
payload_dir="clone-timeout-payload"

echo "Creating branch: $branch"
echo "Payload: ${payload_mib} MiB across ${commits} commits"
echo

git switch -c "$branch"

mkdir -p "$payload_dir"

for commit_index in $(seq 1 "$commits"); do
    commit_dir="$payload_dir/commit-$(printf '%04d' "$commit_index")"
    mkdir -p "$commit_dir"

    for file_index in $(seq 1 "$files_per_commit"); do
        file="$commit_dir/blob-$(printf '%04d' "$file_index").bin"
        echo "Writing ${mib_per_file} MiB: $file"
        dd if=/dev/urandom of="$file" bs=1048576 count="$mib_per_file"
    done

    git add "$commit_dir"
    git commit -m "test: add clone timeout payload ${commit_index}/${commits}"
done

cat <<SUMMARY

Done.

Branch: $branch
Payload: ${payload_mib} MiB

Next steps:
  git push origin $branch
  git clone <repo-url> <fresh-directory>

Cleanup after testing:
  git switch -
  git branch -D $branch
  git push origin --delete $branch
SUMMARY
