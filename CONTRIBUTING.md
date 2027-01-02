# Contributing translations

The web UI is localized through JSON files in `apps/web/locales/`, one per
language. `en.json` is canonical: every locale must contain exactly the
same keys, in the same order, with the same `{placeholders}`. The first
key of every file is `_name`, the language's native name shown in the
language selector.

Many locales are machine-generated provisional translations; corrections
from native speakers are very welcome. Completeness and correct
placeholders matter more than polish.

## Add or fix a language

There is no registry to update: adding a language is adding one file.

1. Copy `apps/web/locales/en.json` to `apps/web/locales/<code>.json`
   (or edit the existing `<code>.json`).
2. Translate every value, including `_name` (keep it first). Rules:
   - `<code>` is lowercase: `en`, `pt`, `pt-br`, `zh-tw`, …
   - Keep `{placeholders}` exactly as-is (`{count}`, `{name}`, …).
   - Keep the brand `smbwebclient` lowercase; keep SMB/CIFS/NTLM/IPC
     acronyms and `WORKGROUP` untranslated.
   - Keys with a `one…` prefix (`oneItem`, `movedOne`, …) are the
     singular shown when the count is 1; sibling keys with `{count}`
     are the generic plural. Translate both accordingly.
   - Keep `copySuffix` short (at most 64 UTF-8 bytes): it is appended
     to file names.
3. Validate: `python3 test/gen-locales.py --check` (CI runs this).
4. Build: `zig build`. The build generates the embedded `locales.js`
   bundle from `locales/*.json` itself (`tools/gen_locales.zig`); the
   generated file is not kept in the repository — do not edit or add it
   by hand.

## Language codes and Auto detection

The set of locales is open: any `<code>.json` whose code matches
`xx`/`xxx` with an optional script (`zh-hant`) and/or region
(`pt-br`, `es-419`) subtag (`pt` Portugal and `pt-br` Brazil, `zh`
Simplified and `zh-tw` Traditional, `no` Norwegian
Bokmål) is picked up automatically.

The default **Auto** mode resolves `navigator.languages` against the
available codes: exact match first (`pt-BR` → `pt-br`), then script
variants (`zh-Hans` → `zh`, `zh-Hant`/`zh-TW`/`zh-HK`/`zh-MO` →
`zh-tw`, `nb`/`nn` → `no`), then
progressively stripped subtags (`es-ES` → `es`), then the next browser
language, else English. Users can override with the language selector
in the status bar.
