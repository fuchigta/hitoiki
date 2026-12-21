#!/usr/bin/env bash
# spotter の command 型検査（.spotter.yml の commit-scope）。per-commit 粒度で呼ばれる。
# コミット件名の scope（`<type>(<scope>): ...` の括弧の中）が、crates/ のクレート名から
# `hitoiki-` を除いたものか、--scopes で渡された名前のどれかであることを確かめる。
# scope の無い件名、Conventional Commits の形でない件名（commit-subject 検査の担当）は対象外。
set -euo pipefail
message_file=""
allowed=()
while (($#)); do
  case "$1" in
    --message-file) message_file="$2"; shift 2 ;;
    --scopes) allowed+=("$2"); shift 2 ;;
    --mode|--from|--to) shift 2 ;;
    *) shift ;;
  esac
done
[[ -n "$message_file" && -f "$message_file" ]] || exit 0

# 先頭のコメント行・空行を飛ばした最初の行が件名。
subject="$(grep -v -E '^(#|[[:space:]]*$)' "$message_file" | head -n 1 | tr -d '\r')" || true
re='^[a-z]+\(([^)]*)\)!?: '
[[ "$subject" =~ $re ]] || exit 0
scope="${BASH_REMATCH[1]}"

for d in crates/hitoiki-*/; do
  d="${d%/}"
  allowed+=("${d#crates/hitoiki-}")
done
for s in "${allowed[@]}"; do
  [[ "$scope" == "$s" ]] && exit 0
done
{
  echo "scope「${scope}」は使えない（件名: ${subject}）。"
  echo "使える scope: $(printf '%s\n' "${allowed[@]}" | sort -u | paste -sd' ' -)"
  echo "新しい scope が必要なら .spotter.yml の commit-scope の scopes に足す（AGENTS.md「コミット規約」）。"
} >&2
exit 1
