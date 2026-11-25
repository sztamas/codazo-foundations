#!/usr/bin/env bash
# Check every Terraform root for drift: plan it read-only, in dependency order.
#
#   check-drift.sh       one line per folder: no changes / CHANGES / ERROR
#   check-drift.sh -v    also print the plan of each folder with changes or errors
#
# Each folder runs with its own direnv profile (*-readonly). Exits 0 if every folder is
# clean, 2 if any has changes, 1 if any failed. Sign in first (awslogin).
set -uo pipefail

verbose=false
case "${1:-}" in
  "") ;;
  -v) verbose=true ;;
  -h | --help) sed -n '2,8p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
  *) echo "Unknown option: $1 (see --help)" >&2; exit 2 ;;
esac

root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
cd "$root" || exit 1

command -v direnv >/dev/null || { echo "direnv not found" >&2; exit 1; }

folders=(bootstrap landing-zone org identity billing)
for d in accounts/*/; do folders+=("${d%/}"); done

status=0
for d in "${folders[@]}"; do
  out=$(cd "$d" && direnv exec . terraform plan -detailed-exitcode -input=false -no-color 2>&1)
  rc=$?
  case $rc in
    0) printf '%-20s no changes\n' "$d" ;;
    2) printf '%-20s CHANGES\n' "$d"; [[ $status -eq 1 ]] || status=2 ;;
    *) printf '%-20s ERROR\n' "$d"; status=1 ;;
  esac
  if [[ $verbose == true && $rc -ne 0 ]]; then
    printf '%s\n\n' "$out" | sed 's/^/    /'
  fi
done

exit $status
