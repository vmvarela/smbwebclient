"""Offline UI regression test. Run with Python Playwright and Chromium installed."""

import os
import shutil
from pathlib import Path
from urllib.parse import parse_qs, urlparse

from playwright.sync_api import expect, sync_playwright


WEB = Path(__file__).resolve().parents[1] / "apps" / "web"
WASM = os.getenv("SMBWEBCLIENT_TEST_WASM")


def exercise(page):
    errors = []
    page.on("pageerror", lambda error: errors.append(str(error)))
    files = ["Notas.txt", "Foto.jpg", "doc.constructor"]
    folders = ["Descargas", "Documentos"]
    renames = []

    def respond(route):
        url = urlparse(route.request.url)
        if url.path == "/app.wasm":
            return route.fulfill(path=WASM) if WASM else route.fulfill(status=404)
        if url.path in ("/", "/style.css", "/app.js"):
            return route.fulfill(path=WEB / (url.path[1:] or "index.html"))
        if url.path == "/api/login":
            shares = [{"name": name, "type": "disk"} for name in ("Proyectos", "Personal")]
            return route.fulfill(json={"token": "test", "shares": shares})
        if url.path == "/api/list":
            path = parse_qs(url.query).get("path", [""])[0]
            names = folders + files if not path else ["test.txt"]
            entries = [{"name": n, "is_dir": n in folders, "size": 20} for n in names]
            return route.fulfill(json={"entries": entries})
        if url.path == "/api/rename":
            change = route.request.post_data_json
            renames.append(change)
            items = folders if change["from"] in folders else files
            items[items.index(change["from"])] = change["to"]
        route.fulfill(json={})

    page.route("**/*", respond)
    page.goto("http://localhost:8080/")
    rows = page.locator("#entries-body tr")
    folder = page.locator('#entries-body [data-entry-name="Documentos"]')

    def login():
        for key, value in [("server", "NAS.local"), ("user", "test"), ("password", "test")]:
            page.fill("#" + key, value)
        page.click("#login-btn")
        expect(rows).to_have_count(5)

    login()
    folder.click(button="right")
    page.get_by_text("Anclar al acceso rápido", exact=True).click()
    expect(page.locator("#pinned-list .nav-item")).to_have_text("Documentos")
    folder.click(button="right")
    page.get_by_text("Abrir en una pestaña nueva", exact=True).click()
    expect(rows).to_have_count(1)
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
    page.keyboard.type("Nuevo")
    page.keyboard.press("Enter")
    expect(page.locator('#entries-body [data-entry-name="Nuevo.txt"]')).to_have_count(1)
    assert renames == [{"share": "Proyectos", "from": "Notas.txt", "to": "Nuevo.txt"}]

    folder.click()
    page.keyboard.press("F2")
    editor.fill("Informes")
    page.keyboard.press("Enter")
    expect(page.locator("#pinned-list .nav-item")).to_have_text("Informes")
    expect(page.locator(".folder-tab:nth-child(2) button:first-child")).to_have_text("Informes")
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
    page.keyboard.press("Alt+d")
    page.fill("#breadcrumb input", r"\\other\Personal\Docs")
    page.keyboard.press("Enter")
    expect(page.locator("#status")).to_have_class("status error")
    page.keyboard.press("Alt+d")
    page.fill("#breadcrumb input", r"\\NAS.local\Personal\Docs")
    page.keyboard.press("Enter")
    expect(page.locator("#breadcrumb button").last).to_have_text("Docs")
    expect(page.locator(".item-card")).to_have_count(1)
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
    if WASM:
        expect(page.locator("#wasm-note")).to_be_empty()
    assert not errors, errors


if __name__ == "__main__":
    with sync_playwright() as playwright:
        chrome = os.getenv("CHROME_BIN") or shutil.which("chromium")
        browser = playwright.chromium.launch(executable_path=chrome)
        exercise(browser.new_page())
        browser.close()
        print("Explorer UI PASS")
