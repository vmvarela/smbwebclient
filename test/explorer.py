"""Offline UI regression test. Run with Python Playwright and Chromium installed."""

import json
import os
import shutil
from pathlib import Path
from urllib.parse import parse_qs, urlparse

from playwright.sync_api import expect, sync_playwright


WEB = Path(__file__).resolve().parents[1] / "apps" / "web"
WASM = os.getenv("SMBWEBCLIENT_TEST_WASM")


def locales_bundle():
    parts = []
    for path in sorted((WEB / "locales").glob("*.json")):
        body = json.dumps(json.loads(path.read_text(encoding="utf-8")),
                          ensure_ascii=False, separators=(",", ":"))
        parts.append(f"{json.dumps(path.stem)}: {body}")
    return "window.SMB_LOCALES = {\n" + ",\n".join(parts) + "\n};\n"


def exercise(page):
    errors = []
    page.on("pageerror", lambda error: errors.append(str(error)))
    # Distinct contents for each share and path. Directory entries have a key
    # of their own, so a wrong destination cannot pass on row counts alone.
    tree = {
        ("Proyectos", ""): ["Descargas", "Documentos", "Notas.txt", "Foto.jpg", "doc.constructor"],
        ("Proyectos", "Documentos"): ["Acta.txt"],
        ("Proyectos", "Descargas"): ["Datos.csv"],
        ("Personal", ""): ["Docs"],
        ("Personal", "Docs"): ["Privado.txt"],
    }
    renames = []
    creations = []
    listings = []
    unexpected = []
    jobs = []
    polls = 0
    next_job_id = 0
    expire = False

    def respond(route):
        nonlocal polls, next_job_id
        url = urlparse(route.request.url)
        if url.path == "/app.wasm":
            return route.fulfill(path=WASM) if WASM else route.fulfill(status=404)
        if url.path == "/locales.js":
            return route.fulfill(body=locales_bundle(), content_type="application/javascript")
        if url.path in ("/", "/style.css", "/app.js"):
            return route.fulfill(path=WEB / (url.path[1:] or "index.html"))
        if url.path == "/api/login":
            assert route.request.post_data_json["server"] == "NAS.local:445"
            shares = [{"name": name, "type": "disk"} for name in ("Proyectos", "Personal")]
            return route.fulfill(json={"token": "test", "shares": shares})
        if expire:
            return route.fulfill(status=401, json={"error": "expired"})
        if url.path == "/api/list":
            query = parse_qs(url.query, keep_blank_values=True)
            share, path = query["share"][0], query["path"][0]
            listings.append((share, path))
            # The UNC spelling can differ from the actual Windows folder name.
            canonical = (share, path)
            if canonical not in tree:
                canonical = next((key for key in tree if key[0] == share and
                                  key[1].casefold() == path.casefold()), canonical)
            if canonical in tree:
                entries = [
                    {"name": name, "is_dir": (share, "/".join(filter(None, (canonical[1], name)))) in tree,
                     "size": 20}
                    for name in tree[canonical]
                ]
                return route.fulfill(json={"entries": entries})
        if url.path == "/api/mkdir":
            body = route.request.post_data_json
            creations.append(body)
            share, path = body["share"], body["path"]
            parent, _, name = path.rpartition("/")
            if name in tree[share, parent]:
                return route.fulfill(status=409, json={})
            tree[share, parent].append(name)
            tree[share, path] = []
            return route.fulfill(json={})
        if url.path == "/api/rename":
            change = route.request.post_data_json
            renames.append(change)
            share, src, dst = change["share"], change["from"], change["to"]
            parent, _, name = src.rpartition("/")
            target, _, new_name = dst.rpartition("/")
            if name not in tree.get((share, parent), []) or (share, target) not in tree:
                unexpected.append(change)
                return route.fulfill(status=404, json={})
            if new_name in tree[share, target]:
                return route.fulfill(status=409, json={})
            tree[share, parent].remove(name)
            tree[share, target].append(new_name)
            for key in list(tree):
                if key[0] == share and (key[1] == src or key[1].startswith(src + "/")):
                    tree[share, dst + key[1][len(src):]] = tree.pop(key)
            return route.fulfill(json={})
        if url.path == "/api/copy":
            body = route.request.post_data_json
            same_share = body["from_share"] == body["to_share"]
            if same_share:
                assert (body["from_path"], body["to_path"]) in (
                    ("Foto.jpg", "Foto - copia.jpg"),
                    ("Foto.jpg", "Foto - copia (2).jpg"),
                    ("Foto.jpg", "Foto - copia (3).jpg"),
                    ("Renamed", "Descargas/Renamed"),
                    ("Foto.jpg", "Descargas/Foto.jpg"),
                    ("file.", "file. - copia"),
                ) and body["from_share"] == "Proyectos", body
                share, src, dst = body["from_share"], body["from_path"], body["to_path"]
                parent, _, name = dst.rpartition("/")
                tree[share, parent].append(name)
                for key in list(tree):
                    if key[0] == share and (key[1] == src or key[1].startswith(src + "/")):
                        tree[share, dst + key[1][len(src):]] = list(tree[key])
                kind = "dir" if (share, src) in tree else "file"
            else:
                assert body in (
                    {"from_share": "Proyectos", "from_path": name,
                     "to_share": "Personal", "to_path": "Docs/" + name}
                    for name in ("Renamed", "Descargas")
                ), body
                kind = "dir"
            next_job_id += 1
            jobs.append({"id": str(next_job_id), "kind": kind,
                         "state": "done" if same_share else "running", **body})
            return route.fulfill(status=202, json={"job_id": jobs[-1]["id"]})
        if url.path == "/api/delete":
            body = route.request.post_data_json
            assert body == {"share": "Proyectos", "path": "Descargas/Informes", "is_dir": True}
            next_job_id += 1
            jobs.append({"id": str(next_job_id), "kind": "trash_dir", "state": "running"})
            return route.fulfill(status=202, json={"job_id": jobs[-1]["id"]})
        if url.path == "/api/jobs":
            polls += 1
            return route.fulfill(json={"jobs": jobs})
        if url.path == "/api/trash":
            return route.fulfill(json={"entries": []})
        if url.path == "/api/logout":
            return route.fulfill(json={})
        unexpected.append(route.request.url)
        route.fulfill(status=404, json={})

    page.route("**/*", respond)
    # These scenarios assert Spanish UI strings; pin the language before
    # any load instead of depending on the browser's own locale.
    page.add_init_script("localStorage.setItem('smbweb-lang', 'es')")
    page.goto("http://localhost:8080/")
    rows = page.locator("#entries-body tr")
    folder = page.locator('#entries-body [data-entry-name="Documentos"]')

    def login():
        for key, value in [("server", r"\\NAS.local:445"), ("user", "test"), ("password", "test")]:
            page.fill("#" + key, value)
        page.click("#login-btn")
        expect(page.locator("#login-view")).to_be_hidden()
        visible = page.locator(".item-card") if page.locator("#icons-view").is_visible() else rows
        expect(visible).to_have_count(len(tree["Proyectos", ""]))
        hidden = rows if page.locator("#icons-view").is_visible() else page.locator(".item-card")
        expect(hidden).to_have_count(0)
        assert listings[-1] == ("Proyectos", "")

    login()
    folder.click(button="right")
    page.get_by_text("Anclar al acceso rápido", exact=True).click()
    expect(page.locator("#pinned-list .nav-item")).to_have_text("Documentos")
    folder.click(button="right")
    page.get_by_text("Abrir en una pestaña nueva", exact=True).click()
    expect(rows).to_have_count(1)
    expect(rows.first).to_contain_text("Acta.txt")
    assert listings[-1] == ("Proyectos", "Documentos")
    page.click("#btn-up")
    expect(rows).to_have_count(5)
    page.keyboard.press("Alt+ArrowLeft")
    expect(rows).to_have_count(1)
    page.click(".folder-tab:first-child button:first-child")
    expect(page.locator("#btn-back")).to_be_disabled()
    folder.click()
    page.keyboard.press("Shift+ArrowDown")
    expect(page.locator("#entries-body .selected")).to_have_count(2)

    page.click('#entries-body [data-entry-name="Notas.txt"]')
    page.keyboard.press("F2")
    editor = page.locator(".rename-editor")
    expect(editor).to_be_focused()
    assert editor.evaluate("e => e.selectionEnd") == 5
    page.keyboard.press("Escape")
    assert not renames
    page.keyboard.press("F2")
    for invalid in ("NUL.txt", "con", "LPT2", "Docs.", "name ", "a:b", r"x\y", "x/y", "a?b", "a\x01b"):
        editor.fill(invalid)
        page.keyboard.press("Enter")
        expect(editor).to_be_focused()
        assert editor.evaluate("e => !e.validity.valid")
    assert not renames
    editor.fill("Foto.jpg")
    page.keyboard.press("Enter")
    expect(page.locator("#status")).to_have_class("status error")
    expect(editor).to_be_focused()
    expect(editor).to_have_value("Foto.jpg")
    editor.fill("Nuevo.txt")
    with page.expect_response("**/api/list?*"):
        page.keyboard.press("F5")
    expect(page.locator("#list-wrap")).to_have_attribute("aria-busy", "false")
    expect(editor).to_be_focused()
    expect(editor).to_have_value("Nuevo.txt")
    page.keyboard.press("Enter")
    expect(page.locator('#entries-body [data-entry-name="Nuevo.txt"]')).to_have_count(1)
    assert renames[-1] == {"share": "Proyectos", "from": "Notas.txt", "to": "Nuevo.txt"}
    with page.expect_response("**/api/list?*"):
        page.keyboard.press("F5")
    expect(page.locator("#list-wrap")).to_have_attribute("aria-busy", "false")
    expect(page.locator('#entries-body [data-entry-name="Nuevo.txt"]')).to_be_focused()

    # Cut a child, rename its parent, then paste using the updated source.
    page.click("#pinned-list .nav-item")
    expect(rows.first).to_contain_text("Acta.txt")
    assert listings[-1] == ("Proyectos", "Documentos")
    rows.first.click()
    page.keyboard.press("Control+x")
    page.click("#btn-up")
    expect(rows).to_have_count(5)

    folder.click()
    page.keyboard.press("F2")
    editor.fill("Informes")
    page.keyboard.press("Enter")
    expect(page.locator("#pinned-list .nav-item")).to_have_text("Informes")
    expect(page.locator(".folder-tab:nth-child(2) button:first-child")).to_have_text("Informes")
    page.click('#entries-body [data-entry-name="Descargas"]', click_count=2)
    expect(rows.first).to_contain_text("Datos.csv")
    page.keyboard.press("Control+v")
    expect(rows).to_have_count(2)
    assert renames[-1] == {"share": "Proyectos", "from": "Informes/Acta.txt",
                           "to": "Descargas/Acta.txt"}
    page.click("#btn-up")
    expect(rows).to_have_count(5)
    page.fill("#search-input", "Nuevo")
    expect(rows).to_have_count(1)
    page.click("#btn-tab")
    expect(rows).to_have_count(5)
    page.click(".folder-tab.active .icon-btn")
    page.click(".folder-tab:first-child button:first-child")
    expect(rows).to_have_count(1)
    expect(page.locator("#search-input")).to_have_value("Nuevo")
    page.focus("#search-input")
    page.keyboard.press("Escape")
    expect(rows).to_have_count(5)
    page.click('#status-views [data-view="icons"]')
    page.focus("#search-input")
    page.keyboard.press("Alt+d")
    expect(page.locator("#breadcrumb input")).to_have_value(r"\\NAS.local\Proyectos")
    page.fill("#breadcrumb input", r"\\other\Personal\Docs")
    page.keyboard.press("Enter")
    expect(page.locator("#status")).to_have_class("status error")
    page.keyboard.press("Alt+d")
    page.fill("#breadcrumb input", r"\\NAS.local\Personal\Docs")
    page.keyboard.press("Enter")
    expect(page.locator("#breadcrumb button").last).to_have_text("Docs")
    expect(page.locator(".item-card")).to_have_count(1)
    expect(page.locator(".item-name")).to_have_text("Privado.txt")
    assert listings[-1] == ("Personal", "Docs")
    page.click("#btn-trash")
    expect(page.locator("#trash-view")).to_be_visible()
    page.click(".folder-tab:nth-child(2) button:first-child")
    expect(page.locator("#btn-forward")).to_be_enabled()
    page.click("#btn-forward")
    expect(page.locator(".item-card")).to_have_count(5)
    page.set_viewport_size({"width": 390, "height": 640})
    expect(page.locator(".item-name").first).to_be_visible()
    page.click(".folder-tab.active .icon-btn")
    expect(page.locator("#trash-view")).to_be_visible()
    page.click("#btn-back")
    page.click("#btn-logout")
    login()
    expect(page.locator(".folder-tab")).to_have_count(1)
    expect(page.locator("#quick-access")).to_be_hidden()
    page.reload()
    login()
    expect(page.locator("#icons-view")).to_be_visible()
    page.set_viewport_size({"width": 1200, "height": 780})
    page.click('#status-views [data-view="details"]')

    # A moved folder keeps both its pin and its other tab. A failed
    # background deletion must preserve them until a job actually succeeds.
    moved = page.locator('#entries-body [data-entry-name="Informes"]')
    moved.click(button="right")
    page.get_by_text("Anclar al acceso rápido", exact=True).click()
    moved.click(button="right")
    page.get_by_text("Abrir en una pestaña nueva", exact=True).click()
    expect(page.locator("#btn-tab")).to_be_enabled()
    page.focus("#active-folder-tab")
    page.keyboard.press("ArrowLeft")
    expect(moved).to_be_visible()
    expect(page.locator("#active-folder-tab")).to_be_focused()
    moved.click()
    page.keyboard.press("Control+x")
    page.dblclick('#entries-body [data-entry-name="Descargas"]')
    expect(rows).to_have_count(2)
    page.keyboard.press("Control+v")
    expect(moved).to_be_visible()
    target = r"\\NAS.local\Proyectos\Descargas\Informes"
    expect(page.locator("#pinned-list .nav-item")).to_have_attribute("title", target)
    expect(page.get_by_role("tab").last).to_have_accessible_name(target)
    page.on("dialog", lambda dialog: dialog.accept())
    for state in ("error", "done"):
        moved.click()
        page.keyboard.press("Control+x")
        with page.expect_response("**/api/delete"):
            page.keyboard.press("Delete")
        expect(page.locator(".st-running")).to_be_visible()
        expect(page.locator("#quick-access")).to_be_visible()
        if state == "done":
            tree["Proyectos", "Descargas"].remove("Informes")
            del tree["Proyectos", "Descargas/Informes"]
        jobs[-1]["state"] = state
        expect(page.locator(".st-" + state)).to_be_visible()
        expect(page.locator("#list-wrap")).to_have_attribute("aria-busy", "false")
        page.click("#btn-close-jobs")
        if state == "error":
            expect(page.locator("#quick-access")).to_be_visible()
            expect(page.locator("#btn-paste")).to_be_enabled()
    expect(page.locator("#quick-access")).to_be_hidden()
    expect(page.locator("#btn-paste")).to_be_disabled()
    page.get_by_role("tab").last.click()
    expect(rows).to_have_count(2)
    assert listings[-1] == ("Proyectos", "Descargas")

    # A terminal job may be evicted before the browser sees its outcome.
    # Stop polling and invalidate path references rather than guessing success.
    tree["Proyectos", "Descargas"].append("Informes")
    tree["Proyectos", "Descargas/Informes"] = []
    page.click("#btn-refresh")
    expect(moved).to_be_visible()
    moved.click(button="right")
    page.get_by_text("Anclar al acceso rápido", exact=True).click()
    moved.click()
    page.keyboard.press("Control+x")
    with page.expect_response("**/api/delete"):
        page.keyboard.press("Delete")
    expect(page.locator(".st-running")).to_be_visible()
    expect(page.locator("#list-wrap")).to_have_attribute("aria-busy", "false")
    page.click("#btn-close-jobs")
    with page.expect_response("**/api/list?*"):
        jobs.pop()
    expect(page.locator("#list-wrap")).to_have_attribute("aria-busy", "false")
    count = polls
    page.wait_for_timeout(2200)
    assert polls == count, "Evicted job kept polling with the panel closed"
    expect(page.locator("#quick-access")).to_be_hidden()
    expect(page.locator("#btn-paste")).to_be_disabled()
    expect(moved).to_be_visible()

    # A differently cased UNC path is ambiguous on servers that may be
    # case-sensitive. Never redirect a clipboard item, pin or tab by guessing.
    tree["Proyectos", ""].append("Alias")
    tree["Proyectos", "Alias"] = ["Keep.txt", "Child"]
    tree["Proyectos", "Alias/Child"] = ["Inside.txt"]
    page.reload()
    login()
    page.focus("#search-input")
    page.keyboard.press("Alt+d")
    page.fill("#breadcrumb input", r"\\NAS.local\Proyectos\alias")
    page.keyboard.press("Enter")
    keep = page.locator('#entries-body [data-entry-name="Keep.txt"]')
    expect(keep).to_be_visible()
    keep.click()
    page.keyboard.press("Control+x")
    child = page.locator('#entries-body [data-entry-name="Child"]')
    child.click(button="right")
    page.get_by_text("Anclar al acceso rápido", exact=True).click()
    page.click("#btn-tab")
    expect(keep).to_be_visible()
    page.click('.share-btn[data-share="Proyectos"]')
    page.click('#entries-body [data-entry-name="Alias"]')
    page.keyboard.press("F2")
    editor.fill("Renamed")
    page.keyboard.press("Enter")
    expect(page.locator('#entries-body [data-entry-name="Renamed"]')).to_be_visible()
    expect(page.locator("#quick-access")).to_be_hidden()
    expect(page.locator("#btn-paste")).to_be_disabled()
    expect(page.get_by_role("tab").first).to_have_accessible_name(r"\\NAS.local\Proyectos")
    # Recreate the old name with unrelated contents; paste must not touch it.
    tree["Proyectos", ""].append("Alias")
    tree["Proyectos", "Alias"] = ["Keep.txt"]
    page.click("#btn-refresh")
    expect(page.locator('#entries-body [data-entry-name="Alias"]')).to_be_visible()
    page.dblclick('#entries-body [data-entry-name="Descargas"]')
    expect(page.locator('#entries-body [data-entry-name="Datos.csv"]')).to_be_visible()
    count = len(renames)
    page.keyboard.press("Control+v")
    assert len(renames) == count
    assert tree["Proyectos", "Alias"] == ["Keep.txt"]
    assert "Keep.txt" in tree["Proyectos", "Renamed"]

    page.fill("#search-input", "private query")
    expire = True
    page.click("#btn-refresh")
    expect(page.locator("#login-view")).to_be_visible()
    expire = False
    login()
    expect(page.locator("#search-input")).to_have_value("")
    expect(page.locator(".folder-tab")).to_have_count(1)
    expect(page.locator("#quick-access")).to_be_hidden()

    # Expanding a branch must not change the listing, filter or history.
    tree["Personal", "Docs"].append("Nueva carpeta")
    tree["Personal", "Docs/Nueva carpeta"] = []
    page.fill("#search-input", "Alias")
    personal = page.locator('.share-btn[data-share="Personal"]')
    personal.focus()
    page.keyboard.press("ArrowRight")
    docs = page.locator('.folder-link[data-drop-path="Docs"]')
    expect(docs).to_be_visible()
    assert listings[-1] == ("Personal", "")
    expect(page.locator("#search-input")).to_have_value("Alias")
    expect(page.locator("#btn-back")).to_be_disabled()
    expect(rows).to_have_count(1)
    page.keyboard.press("ArrowRight")
    expect(docs).to_be_focused()
    page.keyboard.press("ArrowRight")
    expect(page.locator('.folder-link[data-drop-path="Docs/Nueva carpeta"]')).to_be_visible()
    assert listings[-1] == ("Personal", "Docs")
    expect(page.locator('#shares-list [data-drop-path="Docs/Privado.txt"]')).to_have_count(0)
    page.keyboard.press("Enter")
    expect(rows).to_have_count(2)
    expect(docs).to_have_attribute("aria-current", "location")
    expect(page.locator("#search-input")).to_have_value("")

    # A draft is local until Enter. Use a collision-free default, validate
    # names, and preserve the text across a refresh or a server conflict.
    page.keyboard.press("Control+Shift+n")
    expect(editor).to_have_value("Nueva carpeta (2)")
    page.keyboard.press("Escape")
    assert not creations
    expect(page.locator(".folder-draft")).to_have_count(0)
    page.click("#btn-new")
    page.click("#btn-mkdir")
    editor.fill("NUL")
    page.keyboard.press("Enter")
    expect(editor).to_be_focused()
    assert not creations
    editor.fill("Nueva carpeta")
    page.keyboard.press("Enter")
    expect(page.locator("#status")).to_have_class("status error")
    expect(editor).to_have_value("Nueva carpeta")
    editor.fill("Plan 2026")
    with page.expect_response("**/api/list?*"):
        page.keyboard.press("F5")
    expect(page.locator("#list-wrap")).to_have_attribute("aria-busy", "false")
    expect(editor).to_be_focused()
    page.keyboard.press("Enter")
    plan = page.locator('#entries-body [data-entry-name="Plan 2026"]')
    expect(plan).to_be_focused()
    expect(plan).to_have_attribute("aria-selected", "true")
    assert creations == [{"share": "Personal", "path": "Docs/Nueva carpeta"},
                         {"share": "Personal", "path": "Docs/Plan 2026"}]
    link = page.locator('.folder-link[data-drop-path="Docs/Plan 2026"]')
    expect(link).to_be_visible()
    page.keyboard.type("pri")
    expect(page.locator('#entries-body [data-entry-name="Privado.txt"]')).to_be_focused()
    expect(page.locator("#search-input")).to_have_value("")
    link.click()
    expect(rows.first).to_contain_text("vacía")
    assert listings[-1] == ("Personal", "Docs/Plan 2026")
    page.click('#status-views [data-view="icons"]')
    page.keyboard.press("Control+Shift+n")
    editor.fill("Imágenes")
    page.keyboard.press("Enter")
    expect(page.locator(".item-card.selected")).to_have_text("Imágenes")
    assert creations[-1]["path"] == "Docs/Plan 2026/Imágenes"
    page.click("#btn-up")
    expect(page.locator(".item-card.selected")).to_have_text("Plan 2026")
    page.keyboard.press("Control+Shift+n")
    expect(page.locator(".item-card.selected")).to_have_count(1)
    expect(page.locator(".folder-draft")).to_be_visible()
    page.keyboard.press("Escape")
    page.keyboard.type("nu")
    expect(page.locator(".item-card.selected")).to_have_text("Nueva carpeta")
    page.click('#status-views [data-view="details"]')
    plan.click()
    page.keyboard.press("F2")
    editor.fill("Proyecto")
    page.keyboard.press("Enter")
    expect(link).to_have_count(0)
    expect(page.locator('.folder-link[data-drop-path="Docs/Proyecto"]')).to_be_visible()
    page.dblclick('#entries-body [data-entry-name="Proyecto"]')
    expect(rows.first).to_contain_text("Imágenes")
    page.keyboard.type("im")
    expect(page.locator("#entries-body .selected")).to_have_attribute("data-entry-name", "Imágenes")
    page.keyboard.press("Alt+ArrowLeft")
    expect(page.locator("#entries-body .selected")).to_have_attribute("data-entry-name", "Proyecto")
    personal.focus()
    page.keyboard.press("F2")
    expect(editor).to_have_count(0)

    page.set_viewport_size({"width": 390, "height": 720})
    page.click("#btn-nav")
    expect(docs).to_be_visible()
    docs.click(button="middle")
    expect(page.get_by_role("tab")).to_have_count(2)
    page.click('.folder-link[data-drop-path="Docs/Proyecto"]')
    expect(page.locator("#btn-nav")).to_have_attribute("aria-expanded", "false")
    expect(rows.first).to_contain_text("Imágenes")
    page.click("#btn-logout")
    login()
    expect(page.locator(".folder-link")).to_have_count(0)

    # A slow response must not overwrite a reopened branch. Showing the
    # next group should keep the mobile pane open and reuse the listing.
    for index in range(101):
        name = f"Carpeta {index}"
        tree["Personal", ""].append(name)
        tree["Personal", name] = []
    page.click('#entries-body [data-entry-name="Renamed"]')
    page.click("#btn-nav")
    delayed = []
    page.route("**/api/list?*", lambda route: delayed.append(route), times=1)
    personal.focus()
    with page.expect_request("**/api/list?*"):
        page.keyboard.press("ArrowRight")
    page.keyboard.press("ArrowLeft")
    page.keyboard.press("ArrowRight")
    expect(page.locator(".folder-link")).to_have_count(100)
    delayed.pop().fulfill(json={"entries": []})
    # The pagination button is not a file-list target for destructive shortcuts.
    dialogs = []
    page.on("dialog", lambda dialog: dialogs.append(dialog.message))
    more = page.locator(".more-folders")
    more.focus()
    page.keyboard.press("Delete")
    page.keyboard.press("F2")
    assert not dialogs
    expect(editor).to_have_count(0)
    count = len(listings)
    more.click()
    expect(page.locator(".folder-link")).to_have_count(102)
    expect(page.locator(".folder-link").nth(100)).to_be_focused()
    expect(docs).to_be_visible()
    assert len(listings) == count
    page.keyboard.press("Escape")
    expect(page.locator("#btn-nav")).to_be_focused()

    # Publish a directory after its destination branch has been expanded.
    # The job completion must refresh that branch, not merely the active tab.
    page.set_viewport_size({"width": 1200, "height": 780})
    page.locator('#entries-body [data-entry-name="Renamed"]').click(button="right")
    page.get_by_text("Copiar a…", exact=True).click()
    page.fill("#copy-to-dir", "Docs")
    page.click("#copy-submit")
    expect(page.locator(".st-running")).to_be_visible()
    page.click("#btn-close-jobs")
    docs.focus()
    page.keyboard.press("ArrowRight")
    copied = page.locator('.folder-link[data-drop-share="Personal"][data-drop-path="Docs/Renamed"]')
    expect(page.locator('#shares-list .folder-link[data-drop-path="Docs/Nueva carpeta"]')).to_be_visible()
    expect(copied).to_have_count(0)
    page.keyboard.press("ArrowLeft")
    delayed = []
    page.route("**/api/list?*", lambda route: delayed.append(route), times=1)
    with page.expect_request("**/api/list?*"):
        page.keyboard.press("ArrowRight")
    tree["Personal", "Docs"].append("Renamed")
    tree["Personal", "Docs/Renamed"] = ["Keep.txt"]
    jobs[-1]["state"] = "done"
    expect(copied).to_be_visible()
    delayed.pop().fulfill(json={"entries": []})
    page.wait_for_timeout(100)
    expect(copied).to_be_visible()
    expect(page.locator('#entries-body [data-entry-name="Renamed"]')).to_be_visible()

    # Real drag and drop: moving within a share must not collapse the expanded
    # destination even when the source parent contains that destination.
    page.locator('.share-btn[data-share="Proyectos"]').focus()
    page.keyboard.press("ArrowRight")
    destination = page.locator('.folder-link[data-drop-share="Proyectos"][data-drop-path="Descargas"]')
    destination.focus()
    page.keyboard.press("ArrowRight")
    expect(destination.locator("..").locator(".branch-toggle")).to_have_attribute("aria-expanded", "true")
    with page.expect_response("**/api/rename"):
        page.locator('#entries-body [data-entry-name="Alias"]').drag_to(destination)
    assert renames[-1] == {"share": "Proyectos", "from": "Alias", "to": "Descargas/Alias"}
    expect(page.locator('.folder-link[data-drop-share="Proyectos"][data-drop-path="Descargas/Alias"]')).to_be_visible()
    expect(page.locator("#list-wrap")).to_have_attribute("aria-busy", "false")

    # Dropping onto another share copies rather than renames the source.
    with page.expect_response("**/api/copy"):
        page.locator('#entries-body [data-entry-name="Descargas"]').drag_to(docs)
    tree["Personal", "Docs"].append("Descargas")
    tree["Personal", "Docs/Descargas"] = ["Alias"]
    tree["Personal", "Docs/Descargas/Alias"] = ["Keep.txt"]
    jobs[-1]["state"] = "done"
    expect(page.locator('.folder-link[data-drop-share="Personal"][data-drop-path="Docs/Descargas"]')).to_be_visible()
    expect(page.locator('#entries-body [data-entry-name="Descargas"]')).to_be_visible()
    expect(page.locator("#list-wrap")).to_have_attribute("aria-busy", "false")

    # A failed refresh must discard all descendant expansions before reopening.
    folder_copy = page.locator('.folder-link[data-drop-share="Personal"][data-drop-path="Docs/Descargas"]')
    folder_copy.focus()
    page.keyboard.press("ArrowRight")
    child = page.locator('.folder-link[data-drop-share="Personal"][data-drop-path="Docs/Descargas/Alias"]')
    expect(child).to_be_visible()
    def docs_listing(url):
        return "/api/list?" in url and parse_qs(urlparse(url).query).get("path") == ["Docs"]
    page.route(docs_listing, lambda route: route.fulfill(status=502, json={}))
    jobs.append({"id": "refresh-error", "kind": "dir", "state": "done",
                 "to_share": "Personal", "to_path": "Docs/New"})
    page.click("#btn-jobs")
    expect(docs.locator("..").locator(".branch-toggle")).to_have_attribute("aria-expanded", "false")
    page.unroute(docs_listing)
    page.click("#btn-close-jobs")
    docs.focus()
    page.keyboard.press("ArrowRight")
    expect(folder_copy).to_be_visible()
    expect(child).to_have_count(0)

    # Same-share clipboard duplication chooses distinct names and keeps the source.
    image = page.locator('#entries-body [data-entry-name="Foto.jpg"]')
    image.click()
    page.keyboard.press("Control+c")
    page.keyboard.press("Control+v")
    expect(page.locator('#entries-body [data-entry-name="Foto - copia.jpg"]')).to_be_visible()
    image.focus()
    page.keyboard.press("Control+v")
    expect(page.locator('#entries-body [data-entry-name="Foto - copia (2).jpg"]')).to_be_visible()
    expect(image).to_be_visible()

    # The copy dialog also accepts the current share, including duplicates.
    image.click(button="right")
    page.get_by_text("Copiar a…", exact=True).click()
    page.select_option("#copy-to-share", "Proyectos")
    page.click("#copy-submit")
    expect(page.locator('#entries-body [data-entry-name="Foto - copia (3).jpg"]')).to_be_visible()
    page.click("#btn-close-jobs")

    page.locator('#entries-body [data-entry-name="Renamed"]').click()
    page.keyboard.press("Control+c")
    page.dblclick('#entries-body [data-entry-name="Descargas"]')
    expect(page.locator('#entries-body [data-entry-name="Alias"]')).to_be_visible()
    page.keyboard.press("Control+v")
    expect(page.locator('#entries-body [data-entry-name="Renamed"]')).to_be_visible()
    assert "Renamed" in tree["Proyectos", ""]

    # A modifier drag into another folder in the same share must copy, not move.
    page.click("#btn-up")
    expect(image).to_be_visible()
    page.keyboard.down("Control")
    try:
        with page.expect_response("**/api/copy"):
            image.drag_to(destination)
    finally:
        page.keyboard.up("Control")
    expect(page.locator("#list-wrap")).to_have_attribute("aria-busy", "false")
    assert "Foto.jpg" in tree["Proyectos", "Descargas"]
    expect(image).to_be_visible()

    tree["Proyectos", ""].append("file.")
    page.click("#btn-refresh")
    trailing = page.locator('#entries-body [data-entry-name="file."]')
    trailing.click()
    page.keyboard.press("Control+c")
    page.keyboard.press("Control+v")
    expect(page.locator('#entries-body [data-entry-name="file. - copia"]')).to_be_visible()
    if WASM:
        expect(page.locator("#wasm-note")).to_be_empty()
    assert not unexpected, unexpected
    assert not errors, errors


if __name__ == "__main__":
    with sync_playwright() as playwright:
        chrome = os.getenv("CHROME_BIN") or shutil.which("chromium")
        browser = playwright.chromium.launch(executable_path=chrome)
        exercise(browser.new_page())
        browser.close()
        print("Explorer UI PASS")
