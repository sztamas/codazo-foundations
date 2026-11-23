#!/usr/bin/env bash
# Back up and restore the gitignored terraform.tfvars files.
#
# The backup lives in one Bitwarden Secure Note, "codazo-foundations terraform.tfvars":
# every file under a "# ==== <path> ====" header, paths relative to the repo root.
#
#   scripts/tfvars-backup.sh                     print the note to stdout
#   scripts/tfvars-backup.sh --copy              copy the note to the clipboard
#   pbpaste | scripts/tfvars-backup.sh --restore           write missing files, report the rest
#   pbpaste | scripts/tfvars-backup.sh --restore --force   also overwrite files that differ
#
# Refresh the note after changing any terraform.tfvars. Running --restore without
# --force against the current note is a safe check: it only writes files that are
# missing, and lists the ones that differ from the note.

set -euo pipefail

root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
cd "$root"

header_re='^# ==== (.+) ====$'

dump() {
  local f
  git ls-files --others --ignored --exclude-standard | grep '\(^\|/\)terraform\.tfvars$' | sort |
    while IFS= read -r f; do
      printf '# ==== %s ====\n' "$f"
      cat "$f"
      # Make sure the next header starts on its own line.
      [[ -z $(tail -c1 "$f") ]] || printf '\n'
      printf '\n'
    done
}

write_section() {
  local path=$1 content=$2 force=$3

  # Drop the blank separator lines, keep exactly one trailing newline.
  while [[ $content == *$'\n\n' ]]; do content=${content%$'\n'}; done

  if [[ $path == /* || $path == *..* || $(basename "$path") != terraform.tfvars ]]; then
    echo "skip     $path (not a terraform.tfvars path inside the repo)" >&2
    return
  fi
  if [[ ! -d $(dirname "$path") ]]; then
    echo "skip     $path (folder doesn't exist)" >&2
    return
  fi
  if [[ -z $content ]]; then
    echo "skip     $path (empty in the note)" >&2
    return
  fi

  if [[ -f $path ]]; then
    # Compare ignoring trailing newlines: restore always ends files with exactly one.
    if [[ "$(cat "$path")" == "${content%$'\n'}" ]]; then
      echo "same     $path"
      return
    fi
    if [[ $force != true ]]; then
      echo "DIFFERS  $path (kept; use --force to overwrite)"
      return
    fi
    echo "replaced $path"
  else
    echo "created  $path"
  fi

  (umask 077; printf '%s' "$content" >"$path")
}

restore() {
  local force=$1 line path="" content="" seen=false

  while IFS= read -r line || [[ -n $line ]]; do
    line=${line%$'\r'} # in case the note comes back with CRLF line endings
    if [[ $line =~ $header_re ]]; then
      [[ -n $path ]] && write_section "$path" "$content" "$force"
      path=${BASH_REMATCH[1]}
      content=""
      seen=true
    elif [[ -n $path ]]; then
      content+="$line"$'\n'
    fi
  done
  [[ -n $path ]] && write_section "$path" "$content" "$force"

  if [[ $seen != true ]]; then
    echo "No '# ==== <path> ====' headers found in the input." >&2
    exit 1
  fi
}

case "${1:-}" in
  "") dump ;;
  --copy)
    dump | pbcopy
    echo "Copied. Paste it over the Bitwarden note \"codazo-foundations terraform.tfvars\"."
    ;;
  --restore)
    case "${2:-}" in
      "") restore false ;;
      --force) restore true ;;
      *) echo "Unknown option: $2" >&2; exit 2 ;;
    esac
    ;;
  -h | --help) sed -n '2,15p' "$0" | sed 's/^# \{0,1\}//' ;;
  *) echo "Unknown option: $1 (see --help)" >&2; exit 2 ;;
esac
