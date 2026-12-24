#!/usr/bin/env bash
# Legt die fertigen Pakete als fortlaufendes Release ab, auf das DOWNLOAD.md verlinkt.
# Es gibt davon immer genau eins: Marke, Beschreibung und die übergebenen Pakete werden ersetzt.
# main übergibt nur Linux, eine neue Version alle Pakete. Nicht übergebene Pakete bleiben liegen.
#
# Aufruf: [TAG=Marke] publish_current.sh <Paket> …
# Erwartet GH_TOKEN, GITHUB_REPOSITORY, GITHUB_SHA und die Historie im Arbeitsverzeichnis.
set -euo pipefail
tag="${TAG:-aktuell}"
short="${GITHUB_SHA:0:7}"
version="$(sed -n 's|^config/version="\(.*\)"$|\1|p' project.godot)"
built="$(TZ=Europe/Berlin date '+%d.%m.%Y, %H:%M Uhr')"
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

# Eine Tabellenzeile je Paket
downloads() {
  local package name system
  for package in "$@"; do
    name="$(basename "$package")"
    case "$name" in
      *linux*) system="Linux (x86_64)" ;;
      *windows*) system="Windows (x86_64)" ;;
      *macos*) system="macOS (Apple Silicon und Intel)" ;;
      *) system="Sonstiges" ;;
    esac
    printf '| %s | [%s](https://github.com/%s/releases/download/%s/%s) | %s MB |\n' \
      "$system" "$name" "$GITHUB_REPOSITORY" "$tag" "$name" "$(( $(stat -c %s "$package") / 1000000 ))"
  done
}

hint=""
if [[ "$*" != *windows* || "$*" != *macos* ]]; then
  hint="Diese Angaben gelten nur für die Pakete in der Tabelle. Windows und macOS werden nur bei neuen Releases gebaut, ihre Pakete unten können deshalb älter sein."
fi

cat > "$notes" <<NOTES
**Version $version** vom $built, Stand $GITHUB_SHA

| System | Download | Größe |
|---|---|---|
$(downloads "$@")

$hint

### Zuletzt geändert

$(changes)

### Prüfsummen (SHA-256)

\`\`\`
$(cd "$(dirname "$1")" && sha256sum "${@##*/}")
\`\`\`
NOTES

title="Romulus – aktueller Build ($short)"
if gh release view "$tag" --repo "$GITHUB_REPOSITORY" > /dev/null 2>&1; then
  gh api --silent -X PATCH "repos/$GITHUB_REPOSITORY/git/refs/tags/$tag" -f sha="$GITHUB_SHA" -F force=true
  gh release upload "$tag" "$@" --repo "$GITHUB_REPOSITORY" --clobber
  gh release edit "$tag" --repo "$GITHUB_REPOSITORY" --title "$title" --notes-file "$notes" --prerelease
else
  gh release create "$tag" "$@" --repo "$GITHUB_REPOSITORY" --target "$GITHUB_SHA" \
    --title "$title" --notes-file "$notes" --prerelease
fi
