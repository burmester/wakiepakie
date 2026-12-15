# Wakiepakie

Menyradsapp för macOS som håller datorn vaken medan skärmen är släckt, så att till exempel Claude kan fortsätta köra i bakgrunden.

- Stor knapp överst i menyn (och snabbtangent ⌃⌥⌘L) som släcker skärmen
- Håll vaken tills vidare eller i 1, 2, 4 eller 8 timmar
- Släck skärmen automatiskt efter inaktivitet (1–30 min)
- Batterivakt: slår av håll-vaken under vald batterinivå
- Starta vid inloggning

## Bygg och installera

```bash
./build.sh && cp -R Wakiepakie.app /Applications/
```

Ikonen görs av `assets/icon-source.webp` med `swift scripts/make-icon.swift`.

## Licens

MIT, se [LICENSE](LICENSE).
