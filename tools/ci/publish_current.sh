#!/usr/bin/env bash
# Legt das fertige Paket als fortlaufendes Release ab, auf das DOWNLOAD.md verlinkt.
# Es gibt davon immer genau eins: Marke, Paket und Beschreibung werden bei jedem Lauf ersetzt.
#
# Aufruf: publish_current.sh <Paket> [Marke]
# Erwartet GH_TOKEN, GITHUB_REPOSITORY, GITHUB_SHA und die Historie im Arbeitsverzeichnis.
set -euo pipefail
package="$1"
tag="${2:-aktuell}"
name="$(basename "$package")"
short="${GITHUB_SHA:0:7}"
version="$(sed -n 's|^config/version="\(.*\)"$|\1|p' project.godot)"
built="$(TZ=Europe/Berlin date '+%d.%m.%Y, %H:%M Uhr')"
size="$(( $(stat -c %s "$package") / 1000000 )) MB"
sum="$(sha256sum "$package" | cut -d' ' -f1)"
notes="$(mktemp)"

# Änderungen auf main; bei Merges zählt der Titel des Pull Requests statt „Merge pull request …“.
changes() {
  local sha subject title
  while read -r sha; do
    subject="$(git log -1 --format=%s "$sha")"
    title="$(git log -1 --format=%b "$sha" | head -n 1)"
    if [[ "$subject" == "Merge pull request"* && -n "$title" ]]; then
      subject="$title"
    fi
    printf -- '- %s (%s)\n' "$subject" "$(TZ=Europe/Berlin git log -1 --date=format-local:%d.%m.%Y --format=%cd "$sha")"
  done < <(git rev-list --first-parent --max-count=5 "$GITHUB_SHA")
}

cat > "$notes" <<NOTES
**Version $version** vom $built, Stand $GITHUB_SHA

**[Romulus für Linux herunterladen](https://github.com/$GITHUB_REPOSITORY/releases/download/$tag/$name)** ($size, x86_64)

### Zuletzt geändert

$(changes)

### Prüfsumme (SHA-256)

\`\`\`
$sum  $name
\`\`\`
NOTES

title="Romulus – aktueller Build ($short)"
if gh release view "$tag" --repo "$GITHUB_REPOSITORY" > /dev/null 2>&1; then
  gh api --silent -X PATCH "repos/$GITHUB_REPOSITORY/git/refs/tags/$tag" -f sha="$GITHUB_SHA" -F force=true
  gh release upload "$tag" "$package" --repo "$GITHUB_REPOSITORY" --clobber
  gh release edit "$tag" --repo "$GITHUB_REPOSITORY" --title "$title" --notes-file "$notes" --prerelease
else
  gh release create "$tag" "$package" --repo "$GITHUB_REPOSITORY" --target "$GITHUB_SHA" \
    --title "$title" --notes-file "$notes" --prerelease
fi
