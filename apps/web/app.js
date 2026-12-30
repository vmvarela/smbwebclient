(() => {
  'use strict';

  /* ── i18n (default: Spanish, toggle ES/EN) ── */
  const DICT = {
    es: {
      appTitle: 'SMB · Explorador de archivos',
      language: 'Idioma',
      loginTitle: 'Conectar a un servidor SMB',
      loginSubtitle: 'Introduce los datos del servidor. Tu contraseña solo se usa para iniciar sesión.',
      server: 'Servidor',
      serverPlaceholder: 'NAS.local o 192.168.1.10',
      domain: 'Dominio (opcional)',
      domainPlaceholder: 'WORKGROUP',
      user: 'Usuario',
      password: 'Contraseña',
      login: 'Entrar',
      connecting: 'Conectando…',
      shares: 'Recursos compartidos',
      showHidden: 'Mostrar ocultos e IPC',
      back: '← Atrás',
      logout: 'Cerrar sesión',
      name: 'Nombre',
      size: 'Tamaño',
      type: 'Tipo',
      actions: 'Acción',
      folder: 'Carpeta',
      file: 'Fichero',
      download: 'Descargar',
      emptyFolder: 'Esta carpeta está vacía.',
      noShares: 'No hay recursos visibles.',
      noShareSelected: 'Selecciona un recurso compartido.',
      loading: 'Cargando…',
      ready: 'Listo',
      itemsCount: '{count} elementos',
      downloading: 'Descargando {name}…',
      genericError: 'Error {status}. Inténtalo de nuevo.',
      networkError: 'Sin conexión con el servidor. Comprueba tu red e inténtalo de nuevo.',
      sessionExpired: 'Tu sesión ha caducado. Vuelve a iniciar sesión.',
      loggedOut: 'Has cerrado la sesión.',
      wasmUnavailable: 'Navegación básica (sin módulo local).',
      breadcrumb: 'Ruta',
      fileList: 'Lista de ficheros',
      openFolder: 'Abrir carpeta {name}',
      downloadNamed: 'Descargar {name}'
    },
    en: {
      appTitle: 'SMB · File browser',
      language: 'Language',
      loginTitle: 'Connect to an SMB server',
      loginSubtitle: 'Enter the server details. Your password is only used to sign in.',
      server: 'Server',
      serverPlaceholder: 'NAS.local or 192.168.1.10',
      domain: 'Domain (optional)',
      domainPlaceholder: 'WORKGROUP',
      user: 'User',
      password: 'Password',
      login: 'Sign in',
      connecting: 'Connecting…',
      shares: 'Shared resources',
      showHidden: 'Show hidden and IPC',
      back: '← Back',
      logout: 'Sign out',
      name: 'Name',
      size: 'Size',
      type: 'Type',
      actions: 'Action',
      folder: 'Folder',
      file: 'File',
      download: 'Download',
      emptyFolder: 'This folder is empty.',
      noShares: 'No visible resources.',
      noShareSelected: 'Select a shared resource.',
      loading: 'Loading…',
      ready: 'Ready',
      itemsCount: '{count} items',
      downloading: 'Downloading {name}…',
      genericError: 'Error {status}. Please try again.',
      networkError: 'Cannot reach the server. Check your network and try again.',
      sessionExpired: 'Your session has expired. Please sign in again.',
      loggedOut: 'You have signed out.',
      wasmUnavailable: 'Basic navigation (no local module).',
      breadcrumb: 'Path',
      fileList: 'File list',
      openFolder: 'Open folder {name}',
      downloadNamed: 'Download {name}'
    }
  };

  function savedLang() {
    try {
      const v = localStorage.getItem('smbweb-lang');
      return v === 'en' || v === 'es' ? v : 'es';
    } catch (e) {
      return 'es';
    }
  }

  let lang = savedLang();

  function t(key, vars) {
    let s = (DICT[lang] && DICT[lang][key]) || DICT.es[key] || key;
    if (vars) {
      for (const k of Object.keys(vars)) s = s.split('{' + k + '}').join(String(vars[k]));
    }
    return s;
  }

  /* ── Elements ── */
  const $ = (id) => document.getElementById(id);
  const loginView = $('login-view');
  const appView = $('app-view');
  const loginForm = $('login-form');
  const loginBtn = $('login-btn');
  const loginError = $('login-error');
  const serverInput = $('server');
  const domainInput = $('domain');
  const userInput = $('user');
  const passwordInput = $('password');
  const langSelect = $('lang-select');
  const sharesList = $('shares-list');
  const showHiddenInput = $('show-hidden');
  const breadcrumbEl = $('breadcrumb');
  const entriesBody = $('entries-body');
  const listWrap = $('list-wrap');
  const statusEl = $('status');
  const busyEl = $('busy-indicator');
  const wasmNoteEl = $('wasm-note');
  const btnBack = $('btn-back');
  const btnLogout = $('btn-logout');

  /* ── State ── */
  let token = '';
  let shares = [];
  let current = { share: '', path: '' };
  let cachedEntries = [];
  let jsHistory = [];
  let busy = false;

  function setStatus(text, isError) {
    statusEl.textContent = text;
    statusEl.classList.toggle('error', !!isError);
  }

  function setBusy(v) {
    busy = v;
    busyEl.hidden = !v;
    listWrap.setAttribute('aria-busy', v ? 'true' : 'false');
  }

  function showWasmNotice() {
    wasmNoteEl.textContent = t('wasmUnavailable');
  }

  function applyI18n() {
    document.documentElement.lang = lang;
    document.title = t('appTitle');
    document.querySelectorAll('[data-i18n]').forEach((el) => {
      el.textContent = t(el.getAttribute('data-i18n'));
    });
    document.querySelectorAll('[data-i18n-placeholder]').forEach((el) => {
      el.setAttribute('placeholder', t(el.getAttribute('data-i18n-placeholder')));
    });
    document.querySelectorAll('[data-i18n-aria]').forEach((el) => {
      el.setAttribute('aria-label', t(el.getAttribute('data-i18n-aria')));
    });
    langSelect.value = lang;
    if (wasmSettled && !wasmOk) showWasmNotice();
    try { localStorage.setItem('smbweb-lang', lang); } catch (e) { /* storage unavailable */ }
  }

  /* ── WASM (/app.wasm, damas-style ABI) ──
     Exports: sw_init(), sw_req_ptr(), sw_req_cap(), sw_handle(len) -> u64
     packed as (ptr << 32) | len on wasm32. JSON in/out.
     Entries and the password NEVER go through WASM: it only owns
     token + navigation + history. If the module fails to load, we
     degrade to a plain JS history and keep the app working. */
  let wasmExports = null;
  let wasmOk = false;
  let wasmSettled = false;

  function callWasm(payload) {
    if (!wasmOk || !wasmExports) throw new Error('wasm unavailable');
    const bytes = new TextEncoder().encode(JSON.stringify(payload));
    if (bytes.length > wasmExports.sw_req_cap()) throw new Error('wasm buffer too small');
    const ptr = wasmExports.sw_req_ptr();
    new Uint8Array(wasmExports.memory.buffer, ptr, bytes.length).set(bytes);
    const packed = wasmExports.sw_handle(bytes.length);
    if (packed === 0 || packed === 0n || packed == null) throw new Error('wasm handle failed');
    let respPtr;
    let respLen;
    if (typeof packed === 'bigint') {
      respPtr = Number((packed >> 32n) & 0xffffffffn);
      respLen = Number(packed & 0xffffffffn);
    } else {
      respPtr = Math.floor(packed / 4294967296);
      respLen = packed >>> 0;
    }
    if (!respLen) throw new Error('wasm empty response');
    // Response is valid until the next call: decode it right away.
    const text = new TextDecoder().decode(
      new Uint8Array(wasmExports.memory.buffer, respPtr, respLen)
    );
    return JSON.parse(text);
  }

  async function initWasm() {
    try {
      const resp = await fetch('/app.wasm');
      if (!resp.ok) throw new Error('app.wasm: ' + resp.status);
      const buf = await resp.arrayBuffer();
      const { instance } = await WebAssembly.instantiate(buf, {});
      const ex = instance.exports;
      if (
        typeof ex.sw_handle !== 'function' ||
        typeof ex.sw_req_ptr !== 'function' ||
        typeof ex.sw_req_cap !== 'function' ||
        !ex.memory
      ) {
        throw new Error('app.wasm: missing exports');
      }
      wasmExports = ex;
      if (typeof ex.sw_init === 'function') ex.sw_init();
      wasmOk = true;
      // Late load (login won the race): hand over token + current position.
      if (token) {
        try {
          callWasm({ action: 'set_token', token });
          if (current.share) {
            callWasm({ action: 'navigate', share: current.share, path: current.path });
          }
        } catch (e) {
          wasmDegraded();
        }
      }
    } catch (e) {
      wasmExports = null;
      wasmOk = false;
    }
    wasmSettled = true;
    if (!wasmOk) showWasmNotice();
  }

  function wasmDegraded() {
    wasmOk = false;
    wasmSettled = true;
    showWasmNotice();
  }

  /* Navigation: WASM owns it when present, JS stack otherwise. */
  function navigateTo(share, path) {
    if (share === current.share && path === current.path && current.share) return;
    if (wasmOk) {
      try {
        const r = callWasm({ action: 'navigate', share, path });
        if (r && typeof r.share === 'string' && r.share) {
          current = { share: r.share, path: typeof r.path === 'string' ? r.path : path };
          return;
        }
      } catch (e) {
        wasmDegraded();
      }
    }
    if (current.share || current.path) jsHistory.push({ share: current.share, path: current.path });
    current = { share, path };
  }

  function goBack() {
    if (wasmOk) {
      try {
        const r = callWasm({ action: 'back' });
        if (r && typeof r.share === 'string' && r.share) {
          current = { share: r.share, path: typeof r.path === 'string' ? r.path : '' };
          return true;
        }
        return false;
      } catch (e) {
        wasmDegraded();
      }
    }
    if (jsHistory.length) {
      current = jsHistory.pop();
      return true;
    }
    return false;
  }

  function joinPath(path, name) {
    return path ? path.replace(/\/+$/, '') + '/' + name : name;
  }

  /* ── HTTP API ──
     Errors arrive as {error} JSON; anything else (e.g. an HTML error
     page) is shown as a generic readable message, never dumped raw. */
  async function fetchJson(url, options) {
    const opts = options || {};
    opts.headers = Object.assign({}, opts.headers || {});
    if (token && url !== '/api/login') opts.headers.Authorization = 'Bearer ' + token;
    let res;
    try {
      res = await fetch(url, opts);
    } catch (e) {
      const err = new Error(t('networkError'));
      err.status = 0;
      throw err;
    }
    let data = null;
    try { data = await res.json(); } catch (e) { data = null; }
    if (!res.ok) {
      const msg =
        data && typeof data.error === 'string' && data.error.trim()
          ? data.error
          : t('genericError', { status: res.status });
      const err = new Error(msg);
      err.status = res.status;
      throw err;
    }
    return data;
  }

  function expireSession(message, isError) {
    // Reset the WASM module too (token + navigation history live there);
    // covers manual logout and the 401 expiry paths, which funnel here.
    if (wasmOk && wasmExports && typeof wasmExports.sw_init === 'function') {
      try { wasmExports.sw_init(); } catch (e) { wasmDegraded(); }
    }
    token = '';
    shares = [];
    cachedEntries = [];
    current = { share: '', path: '' };
    jsHistory = [];
    appView.hidden = true;
    loginView.hidden = false;
    loginError.hidden = true;
    passwordInput.value = '';
    renderShares();
    renderBreadcrumb();
    renderEntries();
    setStatus(message || t('sessionExpired'), isError !== false);
    serverInput.focus();
  }

  /* ── Rendering (SMB names are untrusted: textContent only) ── */
  function visibleShares() {
    if (showHiddenInput.checked) return shares;
    return shares.filter((s) => !s.hidden && s.type !== 'ipc');
  }

  function renderShares() {
    sharesList.textContent = '';
    const visible = visibleShares();
    if (!visible.length) {
      const li = document.createElement('li');
      li.className = 'empty-msg';
      li.textContent = t('noShares');
      sharesList.appendChild(li);
      return;
    }
    visible.forEach((share) => {
      const li = document.createElement('li');
      const btn = document.createElement('button');
      btn.type = 'button';
      btn.className = 'share-btn' + (share.name === current.share ? ' active' : '');
      if (share.hidden || share.type === 'ipc') btn.classList.add('is-hidden-share');
      const nameEl = document.createElement('span');
      nameEl.className = 'share-name';
      nameEl.textContent = share.name;
      const typeEl = document.createElement('span');
      typeEl.className = 'share-type';
      typeEl.textContent = typeof share.type === 'string' ? share.type : '';
      btn.appendChild(nameEl);
      btn.appendChild(typeEl);
      btn.addEventListener('click', () => { goTo(share.name, ''); });
      li.appendChild(btn);
      sharesList.appendChild(li);
    });
  }

  function renderBreadcrumb() {
    breadcrumbEl.textContent = '';
    if (!current.share) {
      const span = document.createElement('span');
      span.className = 'crumb-text';
      span.textContent = t('noShareSelected');
      breadcrumbEl.appendChild(span);
      return;
    }
    const segments = current.path ? current.path.split('/').filter(Boolean) : [];
    const rootBtn = document.createElement('button');
    rootBtn.type = 'button';
    rootBtn.textContent = current.share;
    if (!segments.length) rootBtn.setAttribute('aria-current', 'page');
    rootBtn.addEventListener('click', () => { goTo(current.share, ''); });
    breadcrumbEl.appendChild(rootBtn);
    segments.forEach((seg, i) => {
      const sep = document.createElement('span');
      sep.className = 'sep';
      sep.setAttribute('aria-hidden', 'true');
      sep.textContent = '›';
      breadcrumbEl.appendChild(sep);
      const btn = document.createElement('button');
      btn.type = 'button';
      btn.textContent = seg;
      if (i === segments.length - 1) btn.setAttribute('aria-current', 'page');
      const target = segments.slice(0, i + 1).join('/');
      const shareName = current.share;
      btn.addEventListener('click', () => { goTo(shareName, target); });
      breadcrumbEl.appendChild(btn);
    });
  }

  function formatSize(bytes) {
    if (typeof bytes !== 'number' || !isFinite(bytes) || bytes < 0) return '—';
    const units = ['B', 'KB', 'MB', 'GB', 'TB'];
    let value = bytes;
    let unit = 0;
    while (value >= 1024 && unit < units.length - 1) {
      value /= 1024;
      unit += 1;
    }
    const text = unit === 0 ? String(Math.round(value)) : value.toFixed(1).replace(/\.0$/, '');
    return text + ' ' + units[unit];
  }

  function renderEntries() {
    entriesBody.textContent = '';
    if (!current.share) {
      const tr = document.createElement('tr');
      tr.className = 'row-empty';
      const td = document.createElement('td');
      td.colSpan = 4;
      td.textContent = t('noShareSelected');
      tr.appendChild(td);
      entriesBody.appendChild(tr);
      return;
    }
    if (!cachedEntries.length) {
      const tr = document.createElement('tr');
      tr.className = 'row-empty';
      const td = document.createElement('td');
      td.colSpan = 4;
      td.textContent = t('emptyFolder');
      tr.appendChild(td);
      entriesBody.appendChild(tr);
      return;
    }
    const shareName = current.share;
    const basePath = current.path;
    cachedEntries.forEach((entry) => {
      const isDir = !!entry.is_dir;
      const entryPath = joinPath(basePath, entry.name);
      const tr = document.createElement('tr');
      if (isDir) tr.className = 'row-dir';

      const nameTd = document.createElement('td');
      nameTd.className = 'entry-name-cell';
      const icon = document.createElement('span');
      icon.className = 'icon';
      icon.setAttribute('aria-hidden', 'true');
      icon.textContent = isDir ? '📁' : '📄';
      nameTd.appendChild(icon);
      if (isDir) {
        const btn = document.createElement('button');
        btn.type = 'button';
        btn.className = 'name-btn';
        btn.textContent = entry.name;
        btn.setAttribute('aria-label', t('openFolder', { name: entry.name }));
        btn.addEventListener('click', () => { goTo(shareName, entryPath); });
        nameTd.appendChild(btn);
        tr.addEventListener('dblclick', () => { goTo(shareName, entryPath); });
      } else {
        const span = document.createElement('span');
        span.textContent = entry.name;
        nameTd.appendChild(span);
      }
      tr.appendChild(nameTd);

      const sizeTd = document.createElement('td');
      sizeTd.className = 'num';
      sizeTd.textContent = isDir ? '—' : formatSize(entry.size);
      tr.appendChild(sizeTd);

      const typeTd = document.createElement('td');
      typeTd.textContent = isDir ? t('folder') : t('file');
      tr.appendChild(typeTd);

      const actionTd = document.createElement('td');
      if (!isDir) {
        const btn = document.createElement('button');
        btn.type = 'button';
        btn.textContent = t('download');
        btn.setAttribute('aria-label', t('downloadNamed', { name: entry.name }));
        btn.addEventListener('click', () => { downloadEntry(entry, entryPath); });
        actionTd.appendChild(btn);
      }
      tr.appendChild(actionTd);

      entriesBody.appendChild(tr);
    });
  }

  /* ── Listing & download ── */
  async function loadList() {
    if (!current.share) {
      cachedEntries = [];
      renderEntries();
      return;
    }
    setBusy(true);
    setStatus(t('loading'));
    try {
      const qs =
        '?share=' + encodeURIComponent(current.share) +
        '&path=' + encodeURIComponent(current.path);
      const data = await fetchJson('/api/list' + qs);
      cachedEntries =
        data && Array.isArray(data.entries)
          ? data.entries.filter((e) => e && typeof e.name === 'string')
          : [];
      renderEntries();
      setStatus(t('itemsCount', { count: cachedEntries.length }));
    } catch (err) {
      cachedEntries = [];
      renderEntries();
      if (err.status === 401) expireSession(err.message);
      else setStatus(err.message, true);
    } finally {
      setBusy(false);
    }
  }

  async function goTo(share, path) {
    if (busy) return;
    navigateTo(share, path);
    renderShares();
    renderBreadcrumb();
    await loadList();
  }

  async function downloadEntry(entry, entryPath) {
    if (busy) return;
    setBusy(true);
    setStatus(t('downloading', { name: entry.name }));
    try {
      const qs =
        '?share=' + encodeURIComponent(current.share) +
        '&path=' + encodeURIComponent(entryPath);
      let res;
      try {
        res = await fetch('/api/download' + qs, {
          headers: { Authorization: 'Bearer ' + token }
        });
      } catch (e) {
        setStatus(t('networkError'), true);
        return;
      }
      if (!res.ok) {
        let msg = '';
        try {
          const data = await res.json();
          if (data && typeof data.error === 'string' && data.error.trim()) msg = data.error;
        } catch (e) { /* non-JSON error body: show the generic message */ }
        if (res.status === 401) expireSession(msg || t('sessionExpired'));
        else setStatus(msg || t('genericError', { status: res.status }), true);
        return;
      }
      const blob = await res.blob();
      const url = URL.createObjectURL(blob);
      const a = document.createElement('a');
      a.href = url;
      a.download = entry.name;
      document.body.appendChild(a);
      a.click();
      a.remove();
      // Deferred revoke: revoking right after click() cancels the download in Chrome.
      setTimeout(() => URL.revokeObjectURL(url), 10_000);
      setStatus(t('ready'));
    } finally {
      setBusy(false);
    }
  }

  /* ── Login / logout ──
     The password goes straight to the API over fetch and never enters
     WASM; only the returned token is handed over with set_token. */
  loginForm.addEventListener('submit', async (e) => {
    e.preventDefault();
    loginError.hidden = true;
    loginBtn.disabled = true;
    loginBtn.textContent = t('connecting');
    try {
      const data = await fetchJson('/api/login', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          server: serverInput.value.trim(),
          domain: domainInput.value.trim(),
          user: userInput.value.trim(),
          password: passwordInput.value
        })
      });
      passwordInput.value = '';
      if (!data || typeof data.token !== 'string' || !data.token) {
        throw new Error(t('genericError', { status: 200 }));
      }
      token = data.token;
      shares = Array.isArray(data.shares)
        ? data.shares.filter((s) => s && typeof s.name === 'string')
        : [];
      if (wasmOk) {
        try { callWasm({ action: 'set_token', token }); }
        catch (err) { wasmDegraded(); }
      }
      jsHistory = [];
      current = { share: '', path: '' };
      cachedEntries = [];
      loginView.hidden = true;
      appView.hidden = false;
      renderShares();
      const first = visibleShares()[0] || shares[0];
      if (first) {
        navigateTo(first.name, '');
        renderShares();
        renderBreadcrumb();
        await loadList();
      } else {
        renderBreadcrumb();
        renderEntries();
        setStatus(t('noShares'));
      }
    } catch (err) {
      passwordInput.value = '';
      loginError.textContent = err.message;
      loginError.hidden = false;
      setStatus(err.message, true);
    } finally {
      loginBtn.disabled = false;
      loginBtn.textContent = t('login');
    }
  });

  btnLogout.addEventListener('click', async () => {
    let logoutError = null;
    if (token) {
      try {
        // Server requires application/json on POSTs: send it (fetchJson adds
        // the Authorization header). A failure is shown, not swallowed; the
        // local session is cleared either way.
        await fetchJson('/api/logout', {
          method: 'POST',
          headers: { 'Content-Type': 'application/json' },
          body: '{}'
        });
      } catch (e) { logoutError = e; }
    }
    expireSession(logoutError ? logoutError.message : t('loggedOut'), !!logoutError);
  });

  btnBack.addEventListener('click', async () => {
    if (busy) return;
    if (goBack()) {
      renderShares();
      renderBreadcrumb();
      await loadList();
    }
  });

  showHiddenInput.addEventListener('change', renderShares);

  langSelect.addEventListener('change', () => {
    lang = langSelect.value === 'en' ? 'en' : 'es';
    applyI18n();
    renderShares();
    renderBreadcrumb();
    renderEntries();
    if (wasmSettled && !wasmOk) showWasmNotice();
  });

  /* ── Boot ── */
  applyI18n();
  renderBreadcrumb();
  renderEntries();
  initWasm();
  serverInput.focus();
})();
