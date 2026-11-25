#!/usr/bin/env bash
# Back up the gitignored terraform.tfvars files to one Bitwarden note, and restore them.
#
#   tfvars-backup.sh                      print the note
#   tfvars-backup.sh --copy               copy it to the clipboard (pbcopy, wl-copy or xclip)
#   tfvars-backup.sh --check              compare a note on stdin with the files; exit 1 if stale
#   tfvars-backup.sh --restore [--force]  write missing files from a note on stdin
#                                         (--force also overwrites files that differ)

set -euo pipefail

root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
cd "$root"

header_re='^# ==== (.+) ====$'

# Print the first clipboard command found; fail if there is none.
clipboard_cmd() {
  local cmd
  for cmd in pbcopy wl-copy "xclip -selection clipboard"; do
    if command -v "${cmd%% *}" >/dev/null; then
      echo "$cmd"
      return
    fi
  done
  return 1
}

# The gitignored terraform.tfvars files on disk, one path per line, sorted.
tfvars_files() {
  git ls-files --others --ignored --exclude-standard | grep '\(^\|/\)terraform\.tfvars$' | sort
}

dump() {
  local f
  tfvars_files |
    while IFS= read -r f; do
      printf '# ==== %s ====\n' "$f"
      cat "$f"
      # Make sure the next header starts on its own line.
      [[ -z $(tail -c1 "$f") ]] || printf '\n'
      printf '\n'
    done
}

# Set when --check finds anything: a missing file, a difference, a file not in the note
# or a section it had to skip.
stale=false

# mode: check (report only), keep (write missing files) or force (also overwrite).
write_section() {
  local path=$1 content=$2 mode=$3

  # Drop the blank separator lines, keep exactly one trailing newline.
  while [[ $content == *$'\n\n' ]]; do content=${content%$'\n'}; done

  if [[ $path == /* || $path == *..* || $(basename "$path") != terraform.tfvars ]]; then
    echo "skip     $path (not a terraform.tfvars path inside the repo)" >&2
    stale=true
    return
  fi
  if [[ ! -d $(dirname "$path") ]]; then
    echo "skip     $path (folder doesn't exist)" >&2
    stale=true
    return
  fi
  if [[ -z $content ]]; then
    echo "skip     $path (empty in the note)" >&2
    stale=true
    return
  fi

  if [[ -f $path ]]; then
    # Compare ignoring trailing newlines: restore always ends files with exactly one.
    if [[ "$(cat "$path")" == "${content%$'\n'}" ]]; then
      echo "same     $path"
      return
    fi
    if [[ $mode != force ]]; then
      echo "DIFFERS  $path (kept; use --restore --force to overwrite)"
      stale=true
      return
    fi
    echo "replaced $path"
  elif [[ $mode == check ]]; then
    echo "MISSING  $path (use --restore to write it)"
    stale=true
    return
  else
    echo "created  $path"
  fi

  (umask 077; printf '%s' "$content" >"$path")
}

restore() {
  local mode=$1 line path="" content="" seen=false note_paths="" f

  # Without this, a missing pipe would wait silently for typed input.
  if [[ -t 0 ]]; then
    echo "Expects a note on stdin, e.g.: pbpaste | $0 $script_args" >&2
    exit 2
  fi

  while IFS= read -r line || [[ -n $line ]]; do
    line=${line%$'\r'} # in case the note comes back with CRLF line endings
    if [[ $line =~ $header_re ]]; then
      [[ -n $path ]] && write_section "$path" "$content" "$mode"
      path=${BASH_REMATCH[1]}
      content=""
      seen=true
      note_paths+="$path"$'\n'
    elif [[ -n $path ]]; then
      content+="$line"$'\n'
    fi
  done
  [[ -n $path ]] && write_section "$path" "$content" "$mode"

  if [[ $seen != true ]]; then
    echo "No '# ==== <path> ====' headers found in the input." >&2
    exit 1
  fi

  # Files on disk that the note doesn't have: never written or deleted, only reported.
  while IFS= read -r f; do
    if ! grep -qxF -- "$f" <<<"$note_paths"; then
      echo "NOT IN NOTE $f (refresh the note: --copy)"
      stale=true
    fi
  done < <(tfvars_files)

  if [[ $mode == check && $stale == true ]]; then
    exit 1
  fi
}

script_args="$*" # for the stdin error message

case "${1:-}" in
  "") dump ;;
  --copy)
    if ! copy=$(clipboard_cmd); then
      echo "No clipboard tool found (pbcopy, wl-copy, xclip). Print the note instead: $0 > ~/bitwarden_note.txt" >&2
      exit 1
    fi
    # Unquoted on purpose: "xclip -selection clipboard" is a command with arguments.
    # shellcheck disable=SC2086
    dump | $copy
    echo "Copied. Paste it over the Bitwarden note \"codazo-foundations terraform.tfvars\"."
    ;;
  --check) restore check ;;
  --restore)
    case "${2:-}" in
      "") restore keep ;;
      --force) restore force ;;
      *) echo "Unknown option: $2" >&2; exit 2 ;;
    esac
    ;;
  -h | --help) sed -n '2,8p' "$0" | sed 's/^# \{0,1\}//' ;;
  *) echo "Unknown option: $1 (see --help)" >&2; exit 2 ;;
esac
