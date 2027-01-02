# Contributing translations

The web UI is localized through JSON files in `apps/web/locales/`, one per
language. `en.json` is canonical: every locale must contain exactly the
same keys, in the same order, with the same `{placeholders}`.

Many locales are machine-generated provisional translations; corrections
from native speakers are very welcome. Completeness and correct
placeholders matter more than polish.

## Add or fix a language

1. Copy `apps/web/locales/en.json` to `apps/web/locales/<code>.json`
   (or edit the existing `<code>.json`).
2. Translate every value. Rules:
   - Keep `{placeholders}` exactly as-is (`{count}`, `{name}`, …).
   - Keep the brand `smbwebclient` lowercase; keep SMB/CIFS/NTLM/IPC
     acronyms and `WORKGROUP` untranslated.
   - Keys with a `one…` prefix (`oneItem`, `movedOne`, …) are the
     singular shown when the count is 1; sibling keys with `{count}`
     are the generic plural. Translate both accordingly.
3. Regenerate the embedded bundle:
   `python3 test/gen-locales.py`
4. Confirm validation passes: `python3 test/gen-locales.py --check`
   (CI runs this and fails if `locales.js` is out of sync).

## Language codes

Fixed set of 37 locales restored from the PHP 2.9.x era (see `EXPECTED`
in `test/gen-locales.py`), e.g. `pt` (Portugal) and `pt-br` (Brazil),
`zh` (Simplified) and `zh-tw` (Traditional), `no` (Norwegian Bokmål).
The UI resolves `navigator.languages` against these codes: exact match
first (`pt-BR` → `pt-br`), then primary subtag (`es-ES` → `es`), else
English. Users can override with the **Auto** selector in the status bar.
