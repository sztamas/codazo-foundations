#!/usr/bin/env bash
# Pre-commit hook: fail if a file contains an AWS account ID or an email address.
# Account IDs and emails belong in the gitignored terraform.tfvars files.
#
# Allowed:
#   placeholder IDs made of one repeated digit (111111111111), as in *.example
#   addresses at example.com/.org/.net and users.noreply.github.com
#   git@github.com (SSH remotes)
#
# Prints file:line and what it found, not the value itself.
# Usage: scripts/check-no-ids.sh FILE...
set -euo pipefail

[[ $# -gt 0 ]] || exit 0

exec perl -ne '
  BEGIN { $bad = 0 }
  while (/(?<![0-9A-Za-z])([0-9]{12})(?![0-9A-Za-z])/g) {
    next if $1 =~ /^(\d)\1+$/;
    print "$ARGV:$.: 12-digit number (account ID?)\n"; $bad = 1;
  }
  while (/([A-Za-z0-9._%+-]+)@([A-Za-z0-9-]+(?:\.[A-Za-z0-9-]+)*\.[A-Za-z]{2,})/g) {
    my ($user, $domain) = ($1, lc $2);
    next if $domain =~ /(^|\.)example\.(com|org|net)$/;
    next if $domain eq "users.noreply.github.com";
    next if $user eq "git" && $domain eq "github.com";
    print "$ARGV:$.: email address\n"; $bad = 1;
  }
  close ARGV if eof;    # reset $. per file
  END {
    print "Account IDs and emails go in terraform.tfvars (gitignored).\n" if $bad;
    exit $bad;
  }
' "$@"
