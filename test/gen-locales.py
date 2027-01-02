#!/usr/bin/env python3
"""Validate apps/web/locales/*.json against en.json (en.json is canonical).

The embedded locales.js bundle is generated at build time by
tools/gen_locales.zig during `zig build`; this script only validates.
Adding a language means adding one JSON file — no registry to update.

Usage:
  python3 test/gen-locales.py --check   # validate all locales, exit 0/1
"""
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
LOCALES_DIR = ROOT / "apps" / "web" / "locales"
CODE_RE = re.compile(r"^[a-z]{2,3}(?:-(?:[a-z]{4}|[a-z]{2}|[0-9]{3}))?(?:-(?:[a-z]{2}|[0-9]{3}))?$")

# Values that may legitimately equal the English source.
ALLOW_IDENTICAL = {"domainPlaceholder", "serverPlaceholder"}
JOB_STATES = ("queued", "running", "cancelling", "done", "error", "cancelled")


def placeholders(value: str) -> list:
    return sorted(re.findall(r"\{(\w+)\}", value))


def no_duplicates(pairs):
    obj = {}
    for key, value in pairs:
        if key in obj:
            raise ValueError(f"duplicate key {key!r}")
        obj[key] = value
    return obj


def load_locales() -> tuple:
    errors = []
    files = {p.stem: p for p in sorted(LOCALES_DIR.glob("*.json"))}
    locales = {}
    for code, path in files.items():
        if not CODE_RE.match(code):
            errors.append(f"{code}: invalid locale code (want e.g. en, pt-br, zh-tw)")
        try:
            locales[code] = json.loads(
                path.read_text(encoding="utf-8"),
                object_pairs_hook=no_duplicates,
            )
        except Exception as exc:  # noqa: BLE001 - report and continue
            errors.append(f"{code}: invalid JSON: {exc}")
    return locales, errors


def required_keys() -> set:
    """Keys the UI actually looks up: t('...') literals in app.js,
    destructiveConfirm('...') keys, data-i18n* attributes in index.html,
    and the job_<state> keys."""
    app = (ROOT / "apps" / "web" / "app.js").read_text(encoding="utf-8")
    html = (ROOT / "apps" / "web" / "index.html").read_text(encoding="utf-8")
    keys = set(re.findall(r"\bt\('(\w+)'[,)]", app))
    keys |= {k for pair in re.findall(r"\bt\([^)]*?'(\w+)'\s*:\s*'(\w+)'", app) for k in pair}
    keys |= set(re.findall(r"add\((?:top|menu),\s*'(\w+)'", app))
    keys |= {k for pair in re.findall(r"add\((?:top|menu),\s*[^,]*\?\s*'(\w+)'\s*:\s*'(\w+)'", app) for k in pair}
    keys |= set(re.findall(r"destructiveConfirm\('(\w+)'", app))
    keys |= set(re.findall(r'data-i18n(?:-[a-z]+)?="(\w+)"', html))
    keys |= {f"job_{state}" for state in JOB_STATES}
    return keys


def validate(locales: dict) -> list:
    errors = []
    en = locales.get("en")
    if en is None:
        return ["en.json missing; cannot validate"]
    en_keys = list(en.keys())
    if not en_keys or en_keys[0] != "_name":
        errors.append("en: first key must be _name (native language name)")
    missing = sorted(required_keys() - set(en_keys))
    if missing:
        errors.append(f"en.json missing keys used by the UI: {', '.join(missing)}")
    for code in sorted(locales):
        loc = locales[code]
        if list(loc.keys()) != en_keys:
            errors.append(f"{code}: keys/order differ from en.json")
            continue
        if not str(loc.get("_name", "")).strip():
            errors.append(f"{code}._name: empty native language name")
        for key in en_keys:
            value = loc[key]
            if not isinstance(value, str) or not value.strip():
                errors.append(f"{code}.{key}: empty or non-string value")
            elif placeholders(value) != placeholders(en[key]):
                errors.append(f"{code}.{key}: placeholders differ from en.json")
        if "smbwebclient" not in loc.get("appTitle", ""):
            errors.append(f"{code}.appTitle: brand 'smbwebclient' missing")
        suffix = loc.get("copySuffix", "")
        if isinstance(suffix, str) and len(suffix.encode("utf-8")) > 64:
            errors.append(f"{code}.copySuffix: over 64 UTF-8 bytes")
        identical = [
            k for k in en_keys
            if code != "en" and loc[k] == en[k] and k not in ALLOW_IDENTICAL
        ]
        if identical:
            print(f"warning: {code}: {len(identical)} values identical to "
                  f"en (possible untranslated): {', '.join(identical[:6])}",
                  file=sys.stderr)
    return errors


def main() -> int:
    locales, errors = load_locales()
    if not errors:
        errors = validate(locales)
    if errors:
        for err in errors:
            print(f"error: {err}", file=sys.stderr)
        return 1
    print(f"locales ok: {len(locales)} locales, {len(locales['en'])} keys")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
