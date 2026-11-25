#!/usr/bin/env bash
# Pre-commit hook: fail if a file contains an AWS account ID, an Organizations ID or an
# email address. They belong in the gitignored terraform.tfvars files.
#
# Checked: 12-digit account IDs, also dashed as the console shows them (dddd-dddd-dddd);
# organization, root and OU IDs (o-..., r-..., ou-...-...), in AWS's formats; they always
# contain a digit, which keeps words like r-name out.
#
# Allowed:
#   placeholder IDs made of one repeated digit (111111111111, 1111-1111-1111), as in *.example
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
  while (/(?<![0-9A-Za-z-])([0-9]{4}-[0-9]{4}-[0-9]{4})(?![0-9A-Za-z-])/g) {
    (my $digits = $1) =~ tr/-//d;
    next if $digits =~ /^(\d)\1+$/;
    print "$ARGV:$.: dashed 12-digit number (account ID?)\n"; $bad = 1;
  }
  while (/(?<![0-9A-Za-z-])(o-(?=[a-z]*[0-9])[a-z0-9]{10,32}|r-(?=[a-z]*[0-9])[0-9a-z]{4,32}|ou-[0-9a-z]{4,32}-[a-z0-9]{8,32})(?![0-9A-Za-z-])/g) {
    print "$ARGV:$.: Organizations ID (organization, root or OU)\n"; $bad = 1;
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
    print "Account IDs, Organizations IDs and emails go in terraform.tfvars (gitignored).\n" if $bad;
    exit $bad;
  }
' "$@"
