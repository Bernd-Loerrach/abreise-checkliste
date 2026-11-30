#!/bin/sh
# Publish the web apps to their own sites:
#   vokabeln/ -> https://portuguesvocab.com  (GitHub project Bernd-Loerrach/portuguesvocab)
#   espanol/  -> https://espanolvocab.com    (GitHub project Bernd-Loerrach/espanolvocab)
# Each folder stays the only copy: this pushes that folder's history as the root of the other project
# (GitHub Pages from main, root). The old .../abreise-checkliste/<folder>/ addresses keep working –
# the Portuguese native app loads vocab2.json there.
# Run after pushing this repo:  sh tools/publish_site.sh
set -e
cd "$(dirname "$0")/.."
# The two site repos are pure copies of vokabeln/ and espanol/, so we force-push:
# GitHub itself adds commits there when the custom domain is changed in Settings → Pages.
publish() {
  rev=$(git subtree split --prefix "$1" 2>/dev/null)
  git push "git@github.com:Bernd-Loerrach/$2.git" "+$rev:refs/heads/main"
  echo "Published $1 ($rev) to $2"
}
publish vokabeln portuguesvocab
publish espanol espanolvocab
