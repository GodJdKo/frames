#!/bin/bash
# Writes <folder>/<language>.lproj/Localizable.strings from docs/translations.txt
# (English|French|Spanish|German|Italian). {0}, {1} in the table are text gaps: %@ here.
set -euo pipefail
OUT=$1
TABLE="$(dirname "$0")/../../docs/translations.txt"
mkdir -p "$OUT/en.lproj"
: > "$OUT/en.lproj/Localizable.strings"
column=2
for language in fr es de it; do
  mkdir -p "$OUT/$language.lproj"
  awk -F'|' -v column="$column" '
    function convert(s,   i) {
      gsub(/"/, "\\\"", s)
      if (index($1, "{1}")) { for (i = 0; i < 9; i++) gsub("[{]" i "[}]", "%" (i + 1) "$@", s) }
      else gsub(/[{]0[}]/, "%@", s)
      return s
    }
    { sub(/\r$/, "") }
    NF == 5 { printf "\"%s\" = \"%s\";\n", convert($1), convert($column) }
  ' "$TABLE" > "$OUT/$language.lproj/Localizable.strings"
  column=$((column + 1))
done
