#!/usr/bin/env bash
# spotter の command 型検査（.spotter.yml の publish-false）。worktree 粒度で呼ばれる。
# crates/*/Cargo.toml のすべてに `publish = false` があることを確かめる（AGENTS.md「守るべき制約」）。
# spotter が渡す引数（--mode など）は使わない。
set -euo pipefail
missing=()
for f in crates/*/Cargo.toml; do
  # 行末の空白（CRLF の \r を含む）は許す。
  if ! grep -Eq '^publish[[:space:]]*=[[:space:]]*false[[:space:]]*$' "$f"; then
    missing+=("$f")
  fi
done
if ((${#missing[@]} == 0)); then
  exit 0
fi
{
  echo "publish = false が無いクレート（[package] に追加する）:"
  printf '  - %s\n' "${missing[@]}"
} >&2
exit 1
