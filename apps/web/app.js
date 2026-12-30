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
      findServers: 'Buscar en la red local',
      searchingServers: 'Buscando…',
      searchingServersHint: 'Buscando servidores en tu red local. Esto puede tardar unos segundos.',
      noServersFound: 'No se encontraron servidores. Puedes escribir la dirección manualmente.',
      oneServerFound: '1 servidor encontrado',
      serversFound: '{count} servidores encontrados',
      error429: 'Demasiadas solicitudes. Espera unos segundos e inténtalo de nuevo.',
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
      downloadNamed: 'Descargar {name}',
      conflict: 'Ya existe algo con ese nombre.',
      upload: 'Subir',
      uploading: 'Subiendo {name}…',
      uploaded: '«{name}» subido.',
      chooseFile: 'Elegir fichero',
      fileTooLarge: 'El fichero supera el máximo de 512 MiB.',
      newFolder: 'Nueva carpeta',
      newFolderPrompt: 'Nombre de la carpeta nueva:',
      rename: 'Renombrar',
      renamePrompt: 'Nuevo nombre:',
      renameNamed: 'Renombrar {name}',
      delete: 'Eliminar',
      deleteNamed: 'Eliminar {name}',
      deleteConfirm: '¿Mover «{name}» a la papelera? Podrás restaurarlo desde la Papelera.',
      deleteManyConfirm: '¿Eliminar {count} elementos? Se moverán a la papelera.',
      trash: 'Papelera',
      trashTitle: 'Papelera',
      backToFiles: 'Volver a los ficheros',
      trashEmpty: 'La papelera está vacía.',
      trashIncomplete: 'Eliminación incompleta',
      originalPath: 'Ruta original',
      deletedAt: 'Eliminado el',
      deletedBy: 'Eliminado por',
      restore: 'Restaurar',
      restoreNamed: 'Restaurar {name}',
      purge: 'Eliminar definitivo',
      purgeNamed: 'Eliminar definitivamente {name}',
      purgeConfirm: '¿Eliminar definitivamente «{name}»? Esta acción no se puede deshacer.',
      forward: 'Adelante',
      refresh: 'Refrescar',
      search: 'Buscar',
      searchPlaceholder: 'Buscar en esta carpeta',
      commands: 'Comandos',
      new: 'Nuevo',
      uploadFile: 'Subir fichero',
      dropHere: 'Suelta los archivos para subirlos aquí',
      uploadedMany: '{count} archivos subidos.',
      open: 'Abrir',
      sort: 'Ordenar',
      sortName: 'Nombre',
      sortSize: 'Tamaño',
      sortDate: 'Fecha de modificación',
      sortType: 'Tipo',
      view: 'Vista',
      viewDetails: 'Detalles',
      viewIcons: 'Iconos grandes',
      modified: 'Modificado',
      oneItem: '1 elemento',
      oneSelected: '1 elemento seleccionado',
      manySelected: '{count} seleccionados',
      noResults: 'Sin resultados para «{q}»',
      error400: 'La solicitud no es válida. Revisa los datos e inténtalo de nuevo.',
      error404: 'No se ha encontrado el recurso.',
      error503: 'El servicio no está disponible ahora. Inténtalo más tarde.',
      copy: 'Copiar',
      copyTitle: 'Copiar elemento',
      copyToShare: 'Recurso compartido de destino',
      copyToDir: 'Carpeta de destino',
      copyToName: 'Nombre de destino',
      copyNoOtherShare: 'No hay otro recurso compartido disponible.',
      copyStarted: 'Copia iniciada.',
      cancel: 'Cancelar',
      jobs: 'Trabajos',
      jobsTitle: 'Trabajos en segundo plano',
      noJobs: 'No hay trabajos todavía.',
      closeJobs: 'Cerrar panel de trabajos',
      job_queued: 'En cola',
      job_running: 'En curso',
      job_cancelling: 'Cancelando',
      job_done: 'Terminado',
      job_error: 'Error',
      job_cancelled: 'Cancelado',
      jobBytes: '{done} de {total}',
      jobFiles: '{done} de {total} ficheros',
      jobSkipped: '{count} omitidos',
      cancelJob: 'Cancelar'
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
      findServers: 'Find servers on your local network',
      searchingServers: 'Searching…',
      searchingServersHint: 'Searching for servers on your local network. This may take a few seconds.',
      noServersFound: 'No servers found. You can type the address manually.',
      oneServerFound: '1 server found',
      serversFound: '{count} servers found',
      error429: 'Too many requests. Wait a few seconds and try again.',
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
      downloadNamed: 'Download {name}',
      conflict: 'Something with that name already exists.',
      upload: 'Upload',
      uploading: 'Uploading {name}…',
      uploaded: '"{name}" uploaded.',
      chooseFile: 'Choose file',
      fileTooLarge: 'The file exceeds the 512 MiB limit.',
      newFolder: 'New folder',
      newFolderPrompt: 'Name of the new folder:',
      rename: 'Rename',
      renamePrompt: 'New name:',
      renameNamed: 'Rename {name}',
      delete: 'Delete',
      deleteNamed: 'Delete {name}',
      deleteConfirm: 'Move "{name}" to the trash? You can restore it from the Trash.',
      deleteManyConfirm: 'Delete {count} items? They will move to the trash.',
      trash: 'Trash',
      trashTitle: 'Trash',
      backToFiles: 'Back to files',
      trashEmpty: 'The trash is empty.',
      trashIncomplete: 'Incomplete deletion',
      originalPath: 'Original path',
      deletedAt: 'Deleted at',
      deletedBy: 'Deleted by',
      restore: 'Restore',
      restoreNamed: 'Restore {name}',
      purge: 'Delete forever',
      purgeNamed: 'Delete {name} forever',
      purgeConfirm: 'Delete "{name}" forever? This cannot be undone.',
      forward: 'Forward',
      refresh: 'Refresh',
      search: 'Search',
      searchPlaceholder: 'Search this folder',
      commands: 'Commands',
      new: 'New',
      uploadFile: 'Upload file',
      dropHere: 'Drop files here to upload them',
      uploadedMany: '{count} files uploaded.',
      open: 'Open',
      sort: 'Sort',
      sortName: 'Name',
      sortSize: 'Size',
      sortDate: 'Date modified',
      sortType: 'Type',
      view: 'View',
      viewDetails: 'Details',
      viewIcons: 'Large icons',
      modified: 'Modified',
      oneItem: '1 item',
      oneSelected: '1 item selected',
      manySelected: '{count} selected',
      noResults: 'No results for "{q}"',
      error400: 'The request is not valid. Check the details and try again.',
      error404: 'The resource was not found.',
      error503: 'The service is unavailable right now. Please try again later.',
      copy: 'Copy',
      copyTitle: 'Copy item',
      copyToShare: 'Destination share',
      copyToDir: 'Destination folder',
      copyToName: 'Destination name',
      copyNoOtherShare: 'No other shared resource is available.',
      copyStarted: 'Copy started.',
      cancel: 'Cancel',
      jobs: 'Jobs',
      jobsTitle: 'Background jobs',
      noJobs: 'No jobs yet.',
      closeJobs: 'Close jobs panel',
      job_queued: 'Queued',
      job_running: 'Running',
      job_cancelling: 'Cancelling',
      job_done: 'Done',
      job_error: 'Error',
      job_cancelled: 'Cancelled',
      jobBytes: '{done} of {total}',
      jobFiles: '{done} of {total} files',
      jobSkipped: '{count} skipped',
      cancelJob: 'Cancel'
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
  const discoverBtn = $('btn-discover');
  const discoverLabel = $('discover-label');
  const discoverResults = $('discover-results');
  const discoverNote = $('discover-note');
  const discoverList = $('discover-list');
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
  const filesWrap = $('files-view');
  const detailsWrap = $('details-wrap');
  const iconsGrid = $('icons-view');
  const detailsPane = $('details-pane');
  const uploadInput = $('upload-input');
  const mkdirBtn = $('btn-mkdir');
  const newBtn = $('btn-new');
  const trashBtn = $('btn-trash');
  const trashView = $('trash-view');
  const trashBody = $('trash-body');
  const trashShareName = $('trash-share-name');
  const closeTrashBtn = $('btn-close-trash');
  const renameBtn = $('btn-rename');
  const deleteCmdBtn = $('btn-delete');
  const downloadCmdBtn = $('btn-download');
  const restoreBtn = $('btn-restore');
  const purgeBtn = $('btn-purge');
  const trashCmdBtn = $('btn-trash-cmd');
  const cmdFiles = $('cmd-files');
  const cmdTrash = $('cmd-trash');
  const wrapView = $('wrap-view');
  const refreshBtn = $('btn-refresh');
  const searchInput = $('search-input');
  const statusCountEl = $('status-count');
  const copyBtn = $('btn-copy');
  const jobsBtn = $('btn-jobs');
  const jobsBadge = $('jobs-badge');
  const jobsPanel = $('jobs-panel');
  const jobsList = $('jobs-list');
  const closeJobsBtn = $('btn-close-jobs');
  const copyDialog = $('copy-dialog');
  const copyForm = $('copy-form');
  const copyFromEl = $('copy-from');
  const copyErrorEl = $('copy-error');
  const copyToShareEl = $('copy-to-share');
  const copyNoShareEl = $('copy-no-share');
  const copyToDirEl = $('copy-to-dir');
  const copyToNameEl = $('copy-to-name');
  const copySubmitBtn = $('copy-submit');

  /* ── State ── */
  let sessionGen = 0;
  let token = '';
  let shares = [];
  let current = { share: '', path: '' };
  let cachedEntries = [];
  let jsHistory = [];
  let busy = false;
  // Trash is plain JS state (per share), never WASM navigation.
  let viewMode = 'files';
  let trashShare = '';
  let cachedTrash = [];
  // Explorer selection / sort / search / view (client-side only)
  let selectedName = '';
  let selectedNames = new Set();
  let selectedTrashId = '';
  let sortMode = 'name';
  let sortDir = 1;
  let viewKind = 'details';
  let searchText = '';
  // Background copy jobs (pass 3): plain JS state, like the trash view.
  let jobs = [];
  let jobsOpen = false;
  let jobsTimer = null;
  let copySource = null;

  function setStatus(text, isError) {
    statusEl.textContent = text;
    statusEl.classList.toggle('error', !!isError);
  }

  function setBusy(v) {
    busy = v;
    if (v) closeEntryMenu();
    busyEl.hidden = !v;
    listWrap.setAttribute('aria-busy', v ? 'true' : 'false');
    syncActionButtons();
  }

  function syncActionButtons() {
    const hasShare = !!current.share;
    newBtn.disabled = busy || !hasShare || viewMode !== 'files';
    mkdirBtn.disabled = busy || !hasShare || viewMode !== 'files';
    trashBtn.disabled = busy || !hasShare;
    trashCmdBtn.disabled = busy || !hasShare;
    const sel = viewMode === 'trash' ? getSelectedTrash() : getSelectedEntry();
    renameBtn.disabled = busy || viewMode !== 'files' || !sel;
    deleteCmdBtn.disabled = busy || viewMode !== 'files' || !selectedNames.size;
    downloadCmdBtn.disabled = busy || viewMode !== 'files' || !sel || !!(sel && sel.is_dir);
    copyBtn.disabled = busy || viewMode !== 'files' || !sel;
    restoreBtn.disabled = busy || viewMode !== 'trash' || !sel || !!sel.incomplete;
    purgeBtn.disabled = busy || viewMode !== 'trash' || !sel;
  }

  function syncViewChrome() {
    cmdFiles.hidden = viewMode !== 'files';
    cmdTrash.hidden = viewMode !== 'trash';
    wrapView.hidden = viewMode !== 'files';
    trashBtn.setAttribute('aria-pressed', String(viewMode === 'trash'));
    trashBtn.classList.toggle('active', viewMode === 'trash');
    trashCmdBtn.setAttribute('aria-pressed', String(viewMode === 'trash'));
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
  function staleError() {
    const err = new Error('stale');
    err.stale = true;
    err.status = 0;
    return err;
  }

  async function fetchJson(url, options) {
    const gen = sessionGen;
    const genToken = token;
    const opts = options || {};
    opts.headers = Object.assign({}, opts.headers || {});
    if (genToken && url !== '/api/login') opts.headers.Authorization = 'Bearer ' + genToken;
    let res;
    try {
      res = await fetch(url, opts);
    } catch (e) {
      if (gen !== sessionGen) throw staleError();
      const err = new Error(t('networkError'));
      err.status = 0;
      throw err;
    }
    if (gen !== sessionGen) throw staleError();
    let data = null;
    let badJson = false;
    try { data = await res.json(); } catch (e) { badJson = true; }
    if (gen !== sessionGen) throw staleError();
    if (!res.ok) {
      // Known statuses map by STATUS to localized copy (409 conflict,
      // 400/404/503): never show the server's English string for them.
      const statusCopy = {
        400: t('error400'),
        404: t('error404'),
        409: t('conflict'),
        429: t('error429'),
        503: t('error503')
      };
      const msg =
        statusCopy[res.status] ||
        (data && typeof data.error === 'string' && data.error.trim()
          ? data.error
          : t('genericError', { status: res.status }));
      const err = new Error(msg);
      err.status = res.status;
      throw err;
    }
    if (badJson) {
      const err = new Error(t('genericError', { status: res.status }));
      err.status = res.status;
      throw err;
    }
    return data;
  }

  function postJson(url, body) {
    return fetchJson(url, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify(body)
    });
  }

  function handleApiError(err) {
    if (err && err.stale) return;
    if (err && err.status === 401) expireSession(err.message);
    else setStatus(err && err.message ? err.message : t('genericError', { status: 0 }), true);
  }

  function expireSession(message, isError) {
    sessionGen += 1;
    // Reset the WASM module too (token + navigation history live there);
    // covers manual logout and the 401 expiry paths, which funnel here.
    if (wasmOk && wasmExports && typeof wasmExports.sw_init === 'function') {
      try { wasmExports.sw_init(); } catch (e) { wasmDegraded(); }
    }
    token = '';
    shares = [];
    cachedEntries = [];
    cachedTrash = [];
    trashShare = '';
    selectedName = '';
    selectedNames.clear();
    selectedTrashId = '';
    jobs = [];
    jobsOpen = false;
    if (jobsTimer) { clearInterval(jobsTimer); jobsTimer = null; }
    jobsPanel.hidden = true;
    jobsBtn.setAttribute('aria-pressed', 'false');
    jobsBadge.hidden = true;
    jobsBadge.textContent = '';
    if (copyDialog.open) copyDialog.close();
    copySource = null;
    current = { share: '', path: '' };
    jsHistory = [];
    uploadInput.value = '';
    showFilesView();
    setBusy(false);
    appView.hidden = true;
    loginView.hidden = false;
    loginError.hidden = true;
    passwordInput.value = '';
    renderShares();
    renderBreadcrumb();
    renderEntries();
    renderTrash();
    renderDetails();
    syncActionButtons();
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
      btn.className = 'nav-item share-btn' + (share.name === current.share ? ' active' : '');
      if (share.hidden || share.type === 'ipc') btn.classList.add('is-hidden-share');
      btn.setAttribute('aria-label', share.name);
      btn.appendChild(iconSpan(shareIconName(share.type), 18));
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
      const chev = svgIcon('chevR', 14);
      if (chev) sep.appendChild(chev);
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

  breadcrumbEl.closest('.address-bar').addEventListener('click', (e) => {
    if (busy || !current.share || viewMode !== 'files' || e.target.closest('button, input')) return;
    const input = document.createElement('input');
    input.type = 'text';
    input.value = current.path;
    input.setAttribute('aria-label', t('breadcrumb'));
    breadcrumbEl.replaceChildren(input);
    input.addEventListener('blur', () => {
      if (input.isConnected) renderBreadcrumb();
    });
    input.addEventListener('keydown', (event) => {
      if (event.isComposing || (event.key !== 'Enter' && event.key !== 'Escape')) return;
      event.preventDefault();
      const path = input.value.trim();
      renderBreadcrumb();
      if (event.key === 'Enter' && !path.split(/[\\/]/).includes('..')) {
        goTo(current.share, path.startsWith('/') ? path : '/' + path);
      }
    });
    input.focus();
    input.select();
  });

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

  /* ── Fluent-style line icons (inline SVG, stroke = currentColor) ──
     Built from hardcoded path data only; no user data reaches the markup. */
  const ICONS = {
    folder: [['path', 'M3 6a2 2 0 0 1 2-2h4l2 2h8a2 2 0 0 1 2 2v9a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2z']],
    file: [['path', 'M14 3H7a2 2 0 0 0-2 2v14a2 2 0 0 0 2 2h10a2 2 0 0 0 2-2V8z'], ['path', 'M14 3v5h5']],
    text: [['path', 'M14 3H7a2 2 0 0 0-2 2v14a2 2 0 0 0 2 2h10a2 2 0 0 0 2-2V8z'], ['path', 'M14 3v5h5'], ['path', 'M9 13h6'], ['path', 'M9 17h4']],
    image: [['rect', 3, 4, 18, 16, 2], ['circle', 9, 9.5, 1.8], ['path', 'M20 16l-5-5-7 7']],
    pdf: [['path', 'M14 3H7a2 2 0 0 0-2 2v14a2 2 0 0 0 2 2h10a2 2 0 0 0 2-2V8z'], ['path', 'M14 3v5h5']],
    archive: [['path', 'M3 4a1 1 0 0 1 1-1h16a1 1 0 0 1 1 1v4a1 1 0 0 1-1 1H4a1 1 0 0 1-1-1z'], ['path', 'M5 9v10a2 2 0 0 0 2 2h10a2 2 0 0 0 2-2V9'], ['path', 'M10 13h4']],
    video: [['rect', 2, 6, 20, 12, 2], ['path', 'M10.5 9.8l5 2.2-5 2.2z']],
    audio: [['path', 'M9 18.5V6l10-2v11.5'], ['circle', 6.5, 18, 2.5], ['circle', 16.5, 15.5, 2.5]],
    app: [['rect', 3, 4, 18, 16, 3], ['circle', 12, 12, 2.6], ['path', 'M12 4v2M12 18v2M4 12h2M18 12h2']],
    drive: [['rect', 2, 7, 20, 10, 2], ['path', 'M6.5 12h.01'], ['path', 'M10.5 12h.01']],
    printer: [['path', 'M6 9V4h12v5'], ['rect', 3, 9, 18, 7, 2], ['path', 'M6 14h12v7H6z']],
    trash: [['path', 'M4 7h16'], ['path', 'M9 7V4a1 1 0 0 1 1-1h4a1 1 0 0 1 1 1v3'], ['path', 'M6 7l1 13a1 1 0 0 0 1 1h8a1 1 0 0 0 1-1l1-13'], ['path', 'M10 11v6M14 11v6']],
    upload: [['path', 'M12 15V4'], ['path', 'M6 9l6-6 6 6'], ['path', 'M4 15v4a1 1 0 0 0 1 1h14a1 1 0 0 0 1-1v-4']],
    download: [['path', 'M12 4v11'], ['path', 'M6 11l6 6 6-6'], ['path', 'M4 15v4a1 1 0 0 0 1 1h14a1 1 0 0 0 1-1v-4']],
    folderPlus: [['path', 'M3 6a2 2 0 0 1 2-2h4l2 2h8a2 2 0 0 1 2 2v9a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2z'], ['path', 'M12 11v5M9.5 13.5h5']],
    pencil: [['path', 'M17 3a2.83 2.83 0 1 1 4 4L8 20l-5 1 1-5z'], ['path', 'M15 5l4 4']],
    restore: [['path', 'M3 12a9 9 0 1 0 2.6-6.4L3 8'], ['path', 'M3 3v5h5']],
    sort: [['path', 'M7 4v13'], ['path', 'M4 14l3 3 3-3'], ['path', 'M17 20V7'], ['path', 'M14 10l3-3 3 3']],
    grid: [['rect', 3, 3, 7, 7, 1.5], ['rect', 14, 3, 7, 7, 1.5], ['rect', 3, 14, 7, 7, 1.5], ['rect', 14, 14, 7, 7, 1.5]],
    list: [['path', 'M9 6h12M9 12h12M9 18h12'], ['path', 'M4 6h.01M4 12h.01M4 18h.01']],
    search: [['circle', 11, 11, 7], ['path', 'M20.5 20.5L16.8 16.8']],
    refresh: [['path', 'M21 12a9 9 0 1 1-2.6-6.3'], ['path', 'M21 3v6h-6']],
    chevR: [['path', 'M9 5l7 7-7 7']],
    chevD: [['path', 'M5 9l7 7 7-7']],
    arrowLeft: [['path', 'M19 12H5'], ['path', 'M11 6l-6 6 6 6']],
    person: [['circle', 12, 8.5, 3.8], ['path', 'M4.5 20a7.5 7.5 0 0 1 15 0']],
    copy: [['rect', 8, 8, 13, 13, 2], ['path', 'M16 8V5a2 2 0 0 0-2-2H5a2 2 0 0 0-2 2v9a2 2 0 0 0 2 2h3']],
    x: [['path', 'M5 5l14 14M19 5L5 19']]
  };

  function iconMarkup(spec) {
    const tag = spec[0];
    if (tag === 'path') return '<path d="' + spec[1] + '"/>';
    if (tag === 'circle') return '<circle cx="' + spec[1] + '" cy="' + spec[2] + '" r="' + spec[3] + '"/>';
    if (tag === 'rect') return '<rect x="' + spec[1] + '" y="' + spec[2] + '" width="' + spec[3] + '" height="' + spec[4] + '" rx="' + spec[5] + '"/>';
    return '';
  }

  function svgIcon(name, size) {
    const spec = ICONS[name] || ICONS.file;
    let inner = '';
    spec.forEach((part) => { inner += iconMarkup(part); });
    if (name === 'pdf') {
      inner += '<text x="12" y="16.8" text-anchor="middle" font-size="5.2" font-weight="700" fill="currentColor" stroke="none">PDF</text>';
    }
    const markup =
      '<svg width="' + (size || 18) + '" height="' + (size || 18) + '" viewBox="0 0 24 24" fill="none"' +
      ' stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round"' +
      ' aria-hidden="true" focusable="false" class="icon-svg' +
      (name === 'folder' || name === 'folderPlus' ? ' icon-folder' : '') + '">' + inner + '</svg>';
    const doc = new DOMParser().parseFromString(markup, 'text/html');
    return doc.querySelector('svg');
  }

  function fillIcons() {
    document.querySelectorAll('[data-icon]').forEach((el) => {
      el.textContent = '';
      const svg = svgIcon(el.getAttribute('data-icon'), 18);
      if (svg) el.appendChild(svg);
    });
  }

  function extOf(name) {
    const base = String(name).split('/').pop() || '';
    const i = base.lastIndexOf('.');
    return i > 0 ? base.slice(i + 1).toLowerCase() : '';
  }

  const EXT_ICONS = {
    txt: 'text', md: 'text', log: 'text', csv: 'text', json: 'text', xml: 'text', html: 'text', htm: 'text',
    png: 'image', jpg: 'image', jpeg: 'image', gif: 'image', webp: 'image', svg: 'image', bmp: 'image', ico: 'image',
    pdf: 'pdf',
    zip: 'archive', rar: 'archive', '7z': 'archive', tar: 'archive', gz: 'archive',
    mp4: 'video', mkv: 'video', webm: 'video', mov: 'video', avi: 'video',
    mp3: 'audio', wav: 'audio', flac: 'audio', ogg: 'audio', m4a: 'audio',
    exe: 'app', msi: 'app', dmg: 'app'
  };

  function fileIconName(entry) {
    if (entry.is_dir) return 'folder';
    return EXT_ICONS[extOf(entry.name || entry.original_path || '')] || 'file';
  }

  function shareIconName(type) {
    if (type === 'print') return 'printer';
    if (type === 'disk') return 'drive';
    return 'folder';
  }

  function iconSpan(name, size) {
    const span = document.createElement('span');
    span.className = 'icon';
    span.setAttribute('aria-hidden', 'true');
    const svg = svgIcon(name, size || 18);
    if (svg) span.appendChild(svg);
    return span;
  }

  /* ── Client-side sort + search filter ── */
  function entryDateOf(entry, getDate) {
    const v = getDate(entry);
    return typeof v === 'string' ? v : '';
  }

  function compareByMode(a, b, getName, getDate) {
    let r = 0;
    if (sortMode === 'size') {
      r = (a.size || 0) - (b.size || 0);
    } else if (sortMode === 'date') {
      r = entryDateOf(a, getDate).localeCompare(entryDateOf(b, getDate));
    } else if (sortMode === 'type') {
      const ea = a.is_dir ? '' : extOf(getName(a));
      const eb = b.is_dir ? '' : extOf(getName(b));
      r = ea.localeCompare(eb);
    } else {
      r = getName(a).localeCompare(getName(b), undefined, { sensitivity: 'base', numeric: true });
    }
    if (r === 0) r = getName(a).localeCompare(getName(b), undefined, { sensitivity: 'base', numeric: true });
    r *= sortDir;
    if (!!a.is_dir !== !!b.is_dir) return a.is_dir ? -1 : 1;
    return r;
  }

  function fileDate(entry) {
    if (typeof entry.modified === 'string') return entry.modified;
    if (typeof entry.mtime === 'string') return entry.mtime;
    return '';
  }

  function visibleEntries() {
    const list = cachedEntries.filter(
      (e) => !searchText || e.name.toLowerCase().includes(searchText)
    );
    list.sort((a, b) => compareByMode(a, b, (e) => e.name, fileDate));
    return list;
  }

  function visibleTrash() {
    const list = cachedTrash.filter(
      (e) => !searchText || e.original_path.toLowerCase().includes(searchText)
    );
    list.sort((a, b) => compareByMode(a, b, (e) => e.original_path, (e) => e.deleted_at || ''));
    return list;
  }

  function getSelectedEntry() {
    return selectedNames.size === 1 ? getSelectedEntries()[0] || null : null;
  }

  function getSelectedEntries() {
    return cachedEntries.filter((entry) => selectedNames.has(entry.name));
  }

  function getSelectedTrash() {
    return cachedTrash.find((e) => e.id === selectedTrashId) || null;
  }

  function updateStatusCount() {
    const list = viewMode === 'trash' ? visibleTrash() : visibleEntries();
    let text = list.length === 1 ? t('oneItem') : t('itemsCount', { count: list.length });
    const count = viewMode === 'trash' ? Number(!!getSelectedTrash()) : selectedNames.size;
    if (count === 1) text += ' · ' + t('oneSelected');
    else if (count > 1) text += ' · ' + t('manySelected', { count });
    statusCountEl.textContent = text;
  }

  function applyEntrySelection() {
    // Keep the nodes (and focus) intact across clicks so dblclick can fire.
    filesWrap.querySelectorAll('[data-entry-name]').forEach((node) => {
      const selected = selectedNames.has(node.dataset.entryName);
      node.classList.toggle('selected', selected);
      node.setAttribute(node.tagName === 'TR' ? 'aria-selected' : 'aria-pressed', String(selected));
    });
    updateStatusCount();
    syncActionButtons();
    renderDetails();
  }

  function selectEntry(entry, ev) {
    if (busy) return;
    const name = entry.name;
    if (ev?.shiftKey) {
      const list = visibleEntries();
      const anchor = list.findIndex((e) => e.name === selectedName);
      const end = list.indexOf(entry);
      if (anchor !== -1 && end !== -1) {
        selectedNames = new Set(list.slice(Math.min(anchor, end), Math.max(anchor, end) + 1).map((e) => e.name));
        applyEntrySelection();
        return;
      }
    }
    if (ev?.ctrlKey || ev?.metaKey) {
      if (!selectedNames.delete(name)) selectedNames.add(name);
    } else {
      selectedNames = new Set([name]);
    }
    selectedName = name;
    applyEntrySelection();
  }

  function openEntry(entry, entryPath) {
    if (entry.is_dir) goTo(current.share, entryPath);
    else downloadEntry(entry, entryPath);
  }

  function emptyRow(body, message, colSpan) {
    const tr = document.createElement('tr');
    tr.className = 'row-empty';
    const td = document.createElement('td');
    td.colSpan = colSpan;
    td.textContent = message;
    tr.appendChild(td);
    body.appendChild(tr);
  }

  function renderEntries() {
    entriesBody.textContent = '';
    iconsGrid.textContent = '';
    const list = visibleEntries();
    if (!current.share) {
      emptyRow(entriesBody, t('noShareSelected'), 4);
    } else if (!list.length) {
      emptyRow(
        entriesBody,
        searchText ? t('noResults', { q: searchInput.value.trim() }) : t('emptyFolder'),
        4
      );
    } else {
      const basePath = current.path;
      list.forEach((entry) => {
        const isDir = !!entry.is_dir;
        const entryPath = joinPath(basePath, entry.name);
        const isSelected = selectedNames.has(entry.name);

        const tr = document.createElement('tr');
        tr.dataset.entryName = entry.name;
        if (isDir) tr.classList.add('row-dir');
        if (isSelected) tr.classList.add('selected');
        tr.tabIndex = 0;
        tr.setAttribute('aria-selected', String(isSelected));

        const nameTd = document.createElement('td');
        nameTd.className = 'entry-name-cell';
        nameTd.appendChild(iconSpan(fileIconName(entry), 18));
        const nameSpan = document.createElement('span');
        nameSpan.textContent = entry.name;
        nameTd.appendChild(nameSpan);
        tr.appendChild(nameTd);

        const sizeTd = document.createElement('td');
        sizeTd.className = 'num';
        sizeTd.textContent = isDir ? '—' : formatSize(entry.size);
        tr.appendChild(sizeTd);

        const typeTd = document.createElement('td');
        typeTd.textContent = isDir ? t('folder') : t('file');
        tr.appendChild(typeTd);

        const dateTd = document.createElement('td');
        dateTd.textContent = fileDate(entry) || '—';
        tr.appendChild(dateTd);

        tr.addEventListener('click', (e) => { selectEntry(entry, e); });
        tr.addEventListener('contextmenu', (e) => { openEntryMenu(e, entry, entryPath); });
        tr.addEventListener('dblclick', () => { openEntry(entry, entryPath); });
        tr.addEventListener('keydown', (e) => {
          if (e.key === 'Enter') { e.preventDefault(); openEntry(entry, entryPath); }
          else if (e.key === ' ') { e.preventDefault(); selectEntry(entry); }
        });
        entriesBody.appendChild(tr);

        const card = document.createElement('button');
        card.type = 'button';
        card.dataset.entryName = entry.name;
        card.className = 'item-card' + (isSelected ? ' selected' : '');
        card.setAttribute('aria-pressed', String(isSelected));
        card.appendChild(iconSpan(fileIconName(entry), 42));
        const cardName = document.createElement('span');
        cardName.className = 'item-name';
        cardName.textContent = entry.name;
        card.appendChild(cardName);
        card.setAttribute('aria-label', isDir ? t('openFolder', { name: entry.name }) : t('downloadNamed', { name: entry.name }));
        card.addEventListener('click', (e) => { selectEntry(entry, e); });
        card.addEventListener('contextmenu', (e) => { openEntryMenu(e, entry, entryPath); });
        card.addEventListener('dblclick', () => { openEntry(entry, entryPath); });
        card.addEventListener('keydown', (e) => {
          if (e.key === 'Enter') { e.preventDefault(); openEntry(entry, entryPath); }
        });
        iconsGrid.appendChild(card);
      });
    }
    updateStatusCount();
    syncActionButtons();
    renderDetails();
  }

  /* ── Listing & download ── */
  async function loadList() {
    selectedName = '';
    selectedNames.clear();
    if (!current.share) {
      cachedEntries = [];
      renderEntries();
      return;
    }
    const gen = sessionGen;
    setBusy(true);
    setStatus(t('loading'));
    try {
      const qs =
        '?share=' + encodeURIComponent(current.share) +
        '&path=' + encodeURIComponent(current.path);
      const data = await fetchJson('/api/list' + qs);
      if (gen !== sessionGen) return;
      cachedEntries =
        data && Array.isArray(data.entries)
          ? data.entries.filter((e) => e && typeof e.name === 'string')
          : [];
      renderEntries();
      setStatus(t('ready'));
    } catch (err) {
      if (gen !== sessionGen || (err && err.stale)) return;
      cachedEntries = [];
      renderEntries();
      if (err.status === 401) expireSession(err.message);
      else setStatus(err.message, true);
    } finally {
      if (gen === sessionGen) setBusy(false);
    }
  }

  async function goTo(share, path) {
    if (busy) return;
    showFilesView();
    navigateTo(share, path);
    renderShares();
    renderBreadcrumb();
    await loadList();
  }

  async function downloadEntry(entry, entryPath) {
    if (busy) return;
    const gen = sessionGen;
    const genToken = token;
    setBusy(true);
    setStatus(t('downloading', { name: entry.name }));
    try {
      const qs =
        '?share=' + encodeURIComponent(current.share) +
        '&path=' + encodeURIComponent(entryPath);
      let res;
      try {
        res = await fetch('/api/download' + qs, {
          headers: { Authorization: 'Bearer ' + genToken }
        });
      } catch (e) {
        if (gen !== sessionGen) return;
        setStatus(t('networkError'), true);
        return;
      }
      if (gen !== sessionGen) return;
      if (!res.ok) {
        let msg = '';
        try {
          const data = await res.json();
          if (data && typeof data.error === 'string' && data.error.trim()) msg = data.error;
        } catch (e) { /* non-JSON error body: show the generic message */ }
        if (gen !== sessionGen) return;
        if (res.status === 401) expireSession(msg || t('sessionExpired'));
        else setStatus(msg || t('genericError', { status: res.status }), true);
        return;
      }
      const blob = await res.blob();
      if (gen !== sessionGen) return;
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
      if (gen === sessionGen) setBusy(false);
    }
  }

  /* ── File actions & trash (pass 2) ──
     All POSTs are JSON via postJson (Bearer added by fetchJson); 401 ->
     expireSession via handleApiError, 409 -> localized copy in fetchJson. */
  const MAX_UPLOAD = 512 * 1024 * 1024;

  async function runPost(url, body) {
    const gen = sessionGen;
    setBusy(true);
    setStatus(t('loading'));
    try {
      await postJson(url, body);
      if (gen !== sessionGen) return false;
      setBusy(false);
      return true;
    } catch (err) {
      if (gen !== sessionGen || (err && err.stale)) return false;
      setBusy(false);
      handleApiError(err);
      return false;
    }
  }

  async function uploadFiles(fileList) {
    if (busy || !current.share) return;
    const files = Array.from(fileList || []).filter(
      (f) => f && typeof f.name === 'string',
    );
    if (!files.length) return;
    const gen = sessionGen;
    setBusy(true);
    let okCount = 0;
    let lastName = '';
    for (const file of files) {
      if (gen !== sessionGen) return;
      if (file.size > MAX_UPLOAD) {
        setStatus(t('fileTooLarge'), true);
        continue;
      }
      const qs =
        '?share=' + encodeURIComponent(current.share) +
        '&path=' + encodeURIComponent(current.path) +
        '&name=' + encodeURIComponent(file.name);
      setStatus(t('uploading', { name: file.name }));
      try {
        // Raw File body: the browser sets Content-Length automatically.
        // Never logs the token or any credential.
        await fetchJson('/api/upload' + qs, { method: 'POST', body: file });
        okCount++;
        lastName = file.name;
      } catch (err) {
        if (gen !== sessionGen || (err && err.stale)) return;
        handleApiError(err);
      }
    }
    if (gen !== sessionGen) return;
    uploadInput.value = '';
    setBusy(false);
    if (okCount) {
      await loadList();
      if (token && gen === sessionGen) {
        setStatus(
          files.length === 1
            ? t('uploaded', { name: lastName })
            : t('uploadedMany', { count: okCount }),
        );
      }
    }
  }

  async function uploadFile() {
    await uploadFiles(uploadInput.files);
    uploadInput.value = '';
  }

  async function createFolder() {
    if (busy || !current.share) return;
    const name = window.prompt(t('newFolderPrompt'));
    if (name === null) return;
    const seg = name.trim();
    if (!seg) return;
    if (await runPost('/api/mkdir', { share: current.share, path: joinPath(current.path, seg) })) {
      await loadList();
    }
  }

  async function renameEntry(entry, entryPath, basePath, share) {
    if (busy) return;
    const next = window.prompt(t('renamePrompt'), entry.name);
    if (next === null) return;
    const seg = next.trim();
    if (!seg || seg === entry.name) return;
    if (await runPost('/api/rename', { share, from: entryPath, to: joinPath(basePath, seg) })) {
      await loadList();
    }
  }

  async function deleteEntry() {
    if (busy || viewMode !== 'files') return;
    const entries = getSelectedEntries();
    const [entry] = entries;
    if (!entry) return;
    const { share, path } = current;
    if (entries.length > 1) {
      if (!window.confirm(t('deleteManyConfirm', { count: entries.length }))) return;
      const gen = sessionGen;
      let error = '';
      for (const item of entries) {
        if (!await runPost('/api/delete', { share, path: joinPath(path, item.name) })) {
          if (gen !== sessionGen) return;
          error ||= statusEl.textContent;
        }
      }
      await loadList();
      if (error && gen === sessionGen) setStatus(error, true);
      return;
    }
    if (!window.confirm(t('deleteConfirm', { name: entry.name }))) return;
    if (await runPost('/api/delete', { share, path: joinPath(path, entry.name) })) {
      await loadList();
    }
  }

  /* Trash view: JS state per share, no WASM navigation involved. Sidecar
     fields are untrusted input: textContent only, like entry names. */
  function showFilesView() {
    viewMode = 'files';
    trashView.hidden = true;
    filesWrap.hidden = false;
    searchInput.value = '';
    searchText = '';
    syncViewChrome();
    syncActionButtons();
    renderDetails();
  }

  async function openTrash() {
    if (busy || !current.share) return;
    viewMode = 'trash';
    trashShare = current.share;
    trashShareName.textContent = trashShare;
    searchInput.value = '';
    searchText = '';
    filesWrap.hidden = true;
    trashView.hidden = false;
    syncViewChrome();
    await loadTrash();
  }

  async function loadTrash() {
    selectedTrashId = '';
    if (!trashShare) return;
    const gen = sessionGen;
    setBusy(true);
    setStatus(t('loading'));
    try {
      const data = await fetchJson('/api/trash?share=' + encodeURIComponent(trashShare));
      if (gen !== sessionGen) return;
      cachedTrash =
        data && Array.isArray(data.entries)
          ? data.entries.filter(
              (e) => e && typeof e.id === 'string' && typeof e.original_path === 'string'
            )
          : [];
      renderTrash();
      setStatus(t('ready'));
    } catch (err) {
      if (gen !== sessionGen || (err && err.stale)) return;
      cachedTrash = [];
      renderTrash();
      handleApiError(err);
    } finally {
      if (gen === sessionGen) setBusy(false);
    }
  }

  function selectTrash(entry) {
    if (selectedTrashId === entry.id) return;
    selectedTrashId = entry.id;
    renderTrash();
    renderDetails();
  }

  function renderTrash() {
    trashBody.textContent = '';
    const list = visibleTrash();
    if (!list.length) {
      emptyRow(
        trashBody,
        searchText ? t('noResults', { q: searchInput.value.trim() }) : t('trashEmpty'),
        5
      );
    } else {
      const share = trashShare;
      list.forEach((entry) => {
        const isDir = !!entry.is_dir;
        const tr = document.createElement('tr');
        if (entry.id === selectedTrashId) tr.classList.add('selected');
        tr.tabIndex = 0;

        const pathTd = document.createElement('td');
        pathTd.appendChild(iconSpan(fileIconName(entry), 18));
        const pathSpan = document.createElement('span');
        pathSpan.className = 'wrap-anywhere';
        pathSpan.textContent = entry.original_path;
        pathTd.appendChild(pathSpan);
        if (entry.incomplete) {
          const badge = document.createElement('span');
          badge.className = 'job-state st-error';
          badge.textContent = t('trashIncomplete');
          pathTd.appendChild(badge);
        }
        tr.appendChild(pathTd);

        const atTd = document.createElement('td');
        atTd.textContent = typeof entry.deleted_at === 'string' ? entry.deleted_at : '—';
        tr.appendChild(atTd);

        const byTd = document.createElement('td');
        byTd.className = 'wrap-anywhere';
        byTd.textContent = typeof entry.deleted_by === 'string' ? entry.deleted_by : '—';
        tr.appendChild(byTd);

        const sizeTd = document.createElement('td');
        sizeTd.className = 'num';
        sizeTd.textContent =
          isDir || typeof entry.size !== 'number' ? '—' : formatSize(entry.size);
        tr.appendChild(sizeTd);

        const typeTd = document.createElement('td');
        typeTd.textContent = isDir ? t('folder') : t('file');
        tr.appendChild(typeTd);

        tr.addEventListener('click', () => { selectTrash(entry); });
        tr.addEventListener('dblclick', () => { restoreEntry(entry, share); });
        tr.addEventListener('keydown', (e) => {
          if (e.key === 'Enter') { e.preventDefault(); restoreEntry(entry, share); }
          else if (e.key === ' ') { e.preventDefault(); selectTrash(entry); }
        });
        trashBody.appendChild(tr);
      });
    }
    updateStatusCount();
    syncActionButtons();
    renderDetails();
  }

  /* Details pane (right, Win11 style): selection properties + actions. */
  function detailRow(list, label, value) {
    const wrap = document.createElement('div');
    wrap.className = 'detail-row';
    const dt = document.createElement('dt');
    dt.textContent = label;
    const dd = document.createElement('dd');
    dd.textContent = value;
    wrap.appendChild(dt);
    wrap.appendChild(dd);
    list.appendChild(wrap);
  }

  function detailsAction(label, iconName, handler, danger) {
    const btn = document.createElement('button');
    btn.type = 'button';
    if (danger) btn.className = 'danger';
    const svg = svgIcon(iconName, 16);
    if (svg) btn.appendChild(svg);
    const text = document.createElement('span');
    text.textContent = label;
    btn.appendChild(text);
    btn.addEventListener('click', handler);
    return btn;
  }

  function renderDetails() {
    detailsPane.textContent = '';
    if (viewMode === 'trash') {
      const entry = getSelectedTrash();
      if (!entry) { detailsPane.hidden = true; return; }
      const share = trashShare;
      const tile = document.createElement('div');
      tile.className = 'details-tile';
      const tileSvg = svgIcon(fileIconName(entry), 52);
      if (tileSvg) tile.appendChild(tileSvg);
      detailsPane.appendChild(tile);
      const title = document.createElement('h3');
      title.className = 'details-name';
      title.textContent = entry.original_path;
      detailsPane.appendChild(title);
      const list = document.createElement('dl');
      list.className = 'details-list';
      detailRow(list, t('originalPath'), entry.original_path);
      detailRow(list, t('deletedAt'), typeof entry.deleted_at === 'string' ? entry.deleted_at : '—');
      detailRow(list, t('deletedBy'), typeof entry.deleted_by === 'string' ? entry.deleted_by : '—');
      detailRow(list, t('size'), entry.is_dir || typeof entry.size !== 'number' ? '—' : formatSize(entry.size));
      detailRow(list, t('type'), entry.is_dir ? t('folder') : t('file'));
      detailsPane.appendChild(list);
      if (entry.incomplete) {
        const warn = document.createElement('p');
        warn.className = 'job-error';
        warn.textContent = t('trashIncomplete');
        detailsPane.appendChild(warn);
      }
      const actions = document.createElement('div');
      actions.className = 'details-actions';
      const restoreAction = detailsAction(t('restore'), 'restore', () => { restoreEntry(entry, share); });
      if (entry.incomplete) restoreAction.disabled = true;
      actions.appendChild(restoreAction);
      actions.appendChild(detailsAction(t('purge'), 'trash', () => { purgeEntry(entry, share); }, true));
      detailsPane.appendChild(actions);
    } else {
      const entry = getSelectedEntry();
      if (!entry) { detailsPane.hidden = true; return; }
      const entryPath = joinPath(current.path, entry.name);
      const basePath = current.path;
      const share = current.share;
      const tile = document.createElement('div');
      tile.className = 'details-tile';
      const tileSvg = svgIcon(fileIconName(entry), 52);
      if (tileSvg) tile.appendChild(tileSvg);
      detailsPane.appendChild(tile);
      const title = document.createElement('h3');
      title.className = 'details-name';
      title.textContent = entry.name;
      detailsPane.appendChild(title);
      const list = document.createElement('dl');
      list.className = 'details-list';
      detailRow(list, t('size'), entry.is_dir ? '—' : formatSize(entry.size));
      detailRow(list, t('type'), entry.is_dir ? t('folder') : t('file'));
      detailRow(list, t('modified'), fileDate(entry) || '—');
      detailsPane.appendChild(list);
      const actions = document.createElement('div');
      actions.className = 'details-actions';
      actions.appendChild(detailsAction(
        entry.is_dir ? t('open') : t('download'),
        entry.is_dir ? 'folder' : 'download',
        () => { openEntry(entry, entryPath); }
      ));
      actions.appendChild(detailsAction(t('copy'), 'copy', () => { openCopyPicker(); }));
      actions.appendChild(detailsAction(t('rename'), 'pencil', () => { renameEntry(entry, entryPath, basePath, share); }));
      actions.appendChild(detailsAction(t('delete'), 'trash', deleteEntry, true));
      detailsPane.appendChild(actions);
    }
    detailsPane.hidden = false;
  }

  async function restoreEntry(entry, share) {
    if (busy || entry.incomplete) return;
    if (await runPost('/api/trash/restore', { share, id: entry.id })) {
      await loadList();
      await loadTrash();
    }
  }

  async function purgeEntry(entry, share) {
    if (busy) return;
    if (!window.confirm(t('purgeConfirm', { name: entry.original_path }))) return;
    if (await runPost('/api/trash/purge', { share, id: entry.id })) {
      await loadTrash();
    }
  }

  /* ── Copy with destination picker & background jobs (pass 3, C13) ──
     Plain JS state like the trash view: nothing here goes through WASM.
     Copy does NOT auto-navigate to the destination when it finishes. */
  const JOB_ACTIVE = ['queued', 'running', 'cancelling'];

  function copyJoin(dir, name) {
    const d = String(dir || '').replace(/^\/+|\/+$/g, '');
    const n = String(name || '').replace(/^\/+/, '');
    return d ? d + '/' + n : n;
  }

  function openCopyPicker() {
    const entry = getSelectedEntry();
    if (!entry || busy || viewMode !== 'files' || !current.share) return;
    copySource = { share: current.share, path: joinPath(current.path, entry.name) };
    copyFromEl.textContent = copySource.share + ' · ' + copySource.path;
    copyErrorEl.hidden = true;
    copyErrorEl.textContent = '';
    copyToShareEl.textContent = '';
    shares
      .filter((s) => s.name !== current.share)
      .forEach((s) => {
        const opt = document.createElement('option');
        opt.value = s.name;
        opt.textContent = s.name;
        copyToShareEl.appendChild(opt);
      });
    const none = copyToShareEl.options.length === 0;
    copyNoShareEl.hidden = !none;
    copyToDirEl.value = current.path;
    copyToNameEl.value = entry.name;
    copySubmitBtn.disabled = none;
    if (!copyDialog.open) copyDialog.showModal();
  }

  function hasActiveJobs() {
    return jobs.some((j) => JOB_ACTIVE.includes(j.state));
  }

  function syncJobsPolling() {
    const shouldPoll = !!token && (jobsOpen || hasActiveJobs());
    if (shouldPoll && !jobsTimer) {
      jobsTimer = setInterval(() => { refreshJobs(); }, 1000);
    } else if (!shouldPoll && jobsTimer) {
      clearInterval(jobsTimer);
      jobsTimer = null;
    }
  }

  function updateJobsBadge() {
    const active = jobs.filter((j) => JOB_ACTIVE.includes(j.state)).length;
    jobsBadge.hidden = active === 0;
    jobsBadge.textContent = active ? String(active) : '';
  }

  function jobStateLabel(state) {
    const label = t('job_' + state);
    return label === 'job_' + state ? state : label;
  }

  function renderJobs() {
    jobsList.textContent = '';
    if (!jobs.length) {
      const empty = document.createElement('p');
      empty.className = 'jobs-empty';
      empty.textContent = t('noJobs');
      jobsList.appendChild(empty);
      return;
    }
    jobs.forEach((job) => {
      const card = document.createElement('div');
      card.className = 'job-card';

      const top = document.createElement('div');
      top.className = 'job-top';
      const title = document.createElement('span');
      title.className = 'job-title';
      title.textContent =
        String(job.from_share || '') + '/' + String(job.from_path || '') +
        ' → ' +
        String(job.to_share || '') + '/' + String(job.to_path || '');
      top.appendChild(title);
      const statePill = document.createElement('span');
      statePill.className =
        'job-state' + (JOB_ACTIVE.includes(job.state) || ['done', 'error', 'cancelled'].includes(job.state) ? ' st-' + job.state : '');
      statePill.textContent = jobStateLabel(job.state);
      top.appendChild(statePill);
      if (JOB_ACTIVE.includes(job.state)) {
        const cancelBtn = document.createElement('button');
        cancelBtn.type = 'button';
        cancelBtn.className = 'job-cancel';
        cancelBtn.textContent = t('cancelJob');
        cancelBtn.addEventListener('click', () => { cancelJob(job.id); });
        top.appendChild(cancelBtn);
      }
      card.appendChild(top);

      const determinate = typeof job.bytes_total === 'number';
      const bar = document.createElement('div');
      bar.className = 'progress';
      bar.setAttribute('role', 'progressbar');
      bar.setAttribute('aria-min', '0');
      bar.setAttribute('aria-max', '100');
      const fill = document.createElement('div');
      if (determinate) {
        const pct = job.bytes_total > 0
          ? Math.max(0, Math.min(100, Math.round(((job.bytes_done || 0) / job.bytes_total) * 100)))
          : 0;
        fill.className = 'progress-fill';
        fill.style.width = pct + '%';
        bar.setAttribute('aria-valuenow', String(pct));
      } else {
        fill.className = 'progress-fill indeterminate';
      }
      bar.appendChild(fill);
      card.appendChild(bar);

      const meta = document.createElement('div');
      meta.className = 'job-meta';
      if (determinate) {
        const bytes = document.createElement('span');
        bytes.textContent = t('jobBytes', {
          done: formatSize(job.bytes_done || 0),
          total: formatSize(job.bytes_total)
        });
        meta.appendChild(bytes);
      }
      if (typeof job.files_total === 'number') {
        const files = document.createElement('span');
        files.textContent = t('jobFiles', { done: job.files_done || 0, total: job.files_total });
        meta.appendChild(files);
      }
      if (typeof job.files_skipped === 'number' && job.files_skipped > 0) {
        const skipped = document.createElement('span');
        skipped.textContent = t('jobSkipped', { count: job.files_skipped });
        meta.appendChild(skipped);
      }
      if (meta.childNodes.length) card.appendChild(meta);

      if (typeof job.error === 'string' && job.error) {
        const errLine = document.createElement('p');
        errLine.className = 'job-error';
        errLine.textContent = job.error;
        card.appendChild(errLine);
      }

      jobsList.appendChild(card);
    });
  }

  async function refreshJobs() {
    const gen = sessionGen;
    try {
      const data = await fetchJson('/api/jobs');
      if (gen !== sessionGen) return;
      jobs =
        data && Array.isArray(data.jobs)
          ? data.jobs.filter((j) => j && typeof j.id === 'string' && typeof j.state === 'string')
          : [];
      renderJobs();
      updateJobsBadge();
    } catch (err) {
      if (gen !== sessionGen || (err && err.stale)) return;
      // Polling stays silent except for session expiry.
      if (err && err.status === 401) expireSession(err.message);
    }
    if (gen !== sessionGen) return;
    syncJobsPolling();
  }

  async function cancelJob(id) {
    if (busy) return;
    const gen = sessionGen;
    setBusy(true);
    try {
      await postJson('/api/jobs/cancel', { id });
    } catch (err) {
      if (gen !== sessionGen || (err && err.stale)) return;
      setBusy(false);
      handleApiError(err);
      return;
    }
    if (gen !== sessionGen) return;
    setBusy(false);
    refreshJobs();
  }

  function openJobsPanel() {
    jobsOpen = true;
    jobsPanel.hidden = false;
    jobsBtn.setAttribute('aria-pressed', 'true');
    refreshJobs();
    syncJobsPolling();
  }

  function closeJobsPanel() {
    jobsOpen = false;
    jobsPanel.hidden = true;
    jobsBtn.setAttribute('aria-pressed', 'false');
    syncJobsPolling();
  }

  copyForm.addEventListener('submit', async (e) => {
    e.preventDefault();
    if (!copySource || !copyToShareEl.value) return;
    const name = copyToNameEl.value.trim();
    if (!name) return;
    const toPath = copyJoin(copyToDirEl.value, name);
    const gen = sessionGen;
    copySubmitBtn.disabled = true;
    try {
      await postJson('/api/copy', {
        from_share: copySource.share,
        from_path: copySource.path,
        to_share: copyToShareEl.value,
        to_path: toPath
      });
    } catch (err) {
      if (gen !== sessionGen || (err && err.stale)) return;
      copySubmitBtn.disabled = false;
      if (err && err.status === 401) handleApiError(err);
      else {
        copyErrorEl.textContent = err && err.message ? err.message : t('genericError', { status: 0 });
        copyErrorEl.hidden = false;
      }
      return;
    }
    if (gen !== sessionGen) return;
    copyDialog.close();
    setStatus(t('copyStarted'));
    openJobsPanel();
  });
  $('btn-copy-cancel').addEventListener('click', () => { copyDialog.close(); });
  copyBtn.addEventListener('click', openCopyPicker);
  jobsBtn.addEventListener('click', () => {
    if (jobsOpen) closeJobsPanel();
    else openJobsPanel();
  });
  closeJobsBtn.addEventListener('click', closeJobsPanel);

  /* Choosing a file from the Nuevo menu uploads it right away. */
  uploadInput.addEventListener('change', () => {
    if (uploadInput.files && uploadInput.files.length) uploadFile();
  });
  $('btn-upload-menu').addEventListener('click', () => { uploadInput.click(); });
  $('btn-upload').addEventListener('click', () => { uploadInput.click(); });

  /* Drag & drop: dropping files anywhere in the window uploads them to the
     current folder. dragover/drop are always prevented so the browser never
     navigates to a dropped file. */
  const dropOverlay = document.createElement('div');
  dropOverlay.id = 'drop-overlay';
  dropOverlay.className = 'drop-overlay';
  dropOverlay.hidden = true;
  document.body.appendChild(dropOverlay);
  let dragDepth = 0;
  const hasFiles = (dt) =>
    !!dt &&
    !!dt.types &&
    (dt.types.includes
      ? dt.types.includes('Files')
      : Array.from(dt.types).includes('Files'));
  function showDrop(on) {
    dropOverlay.hidden = !on;
    if (on) dropOverlay.textContent = t('dropHere');
  }
  window.addEventListener('dragenter', (e) => {
    if (!hasFiles(e.dataTransfer)) return;
    e.preventDefault();
    dragDepth++;
    if (current.share) showDrop(true);
  });
  window.addEventListener('dragover', (e) => {
    if (hasFiles(e.dataTransfer)) e.preventDefault();
  });
  window.addEventListener('dragleave', () => {
    dragDepth = Math.max(0, dragDepth - 1);
    if (!dragDepth) showDrop(false);
  });
  window.addEventListener('drop', (e) => {
    e.preventDefault();
    dragDepth = 0;
    showDrop(false);
    if (e.dataTransfer && e.dataTransfer.files && e.dataTransfer.files.length) {
      uploadFiles(e.dataTransfer.files);
    }
  });
  mkdirBtn.addEventListener('click', createFolder);
  trashBtn.addEventListener('click', openTrash);
  trashCmdBtn.addEventListener('click', () => {
    if (viewMode === 'trash') {
      showFilesView();
      setStatus(t('ready'));
    } else {
      openTrash();
    }
  });
  closeTrashBtn.addEventListener('click', () => {
    showFilesView();
    setStatus(t('ready'));
  });
  renameBtn.addEventListener('click', () => {
    const entry = getSelectedEntry();
    if (entry) renameEntry(entry, joinPath(current.path, entry.name), current.path, current.share);
  });
  deleteCmdBtn.addEventListener('click', deleteEntry);
  downloadCmdBtn.addEventListener('click', () => {
    const entry = getSelectedEntry();
    if (entry && !entry.is_dir) downloadEntry(entry, joinPath(current.path, entry.name));
  });
  restoreBtn.addEventListener('click', () => {
    const entry = getSelectedTrash();
    if (entry) restoreEntry(entry, trashShare);
  });
  purgeBtn.addEventListener('click', () => {
    const entry = getSelectedTrash();
    if (entry) purgeEntry(entry, trashShare);
  });
  refreshBtn.addEventListener('click', () => {
    if (busy) return;
    if (viewMode === 'trash') loadTrash();
    else loadList();
  });
  searchInput.addEventListener('input', () => {
    searchText = searchInput.value.trim().toLowerCase();
    selectedName = '';
    selectedNames.clear();
    selectedTrashId = '';
    renderEntries();
    renderTrash();
    renderDetails();
  });

  /* Floating menus (Nuevo / Ordenar / Vista) */
  function closeEntryMenu() {
    $('ctx-menu')?.remove();
  }

  function openEntryMenu(e, entry, entryPath) {
    e.preventDefault();
    if (busy || viewMode !== 'files') return;
    closeAllMenus();
    if (!selectedNames.has(entry.name)) selectEntry(entry);
    const menu = document.createElement('div');
    menu.id = 'ctx-menu';
    menu.className = 'menu ctx-menu';
    menu.setAttribute('role', 'menu');
    const add = (label, action) => {
      const button = document.createElement('button');
      button.type = 'button';
      button.setAttribute('role', 'menuitem');
      button.textContent = t(label);
      button.addEventListener('click', () => {
        closeEntryMenu();
        action();
      });
      menu.appendChild(button);
    };
    if (selectedNames.size === 1) {
      // On files, opening already downloads the file.
      add(entry.is_dir ? 'open' : 'download', () => openEntry(entry, entryPath));
      add('rename', () => renameBtn.click());
      add('copy', () => copyBtn.click());
    }
    add('delete', deleteEntry);
    document.body.appendChild(menu);
    const { width, height } = menu.getBoundingClientRect();
    menu.style.left = Math.max(0, Math.min(e.clientX, document.documentElement.clientWidth - width)) + 'px';
    menu.style.top = Math.max(0, Math.min(e.clientY, document.documentElement.clientHeight - height)) + 'px';
    menu.querySelector('button').focus({ preventScroll: true });
  }

  function closeAllMenus() {
    closeEntryMenu();
    document.querySelectorAll('.menu').forEach((m) => { m.hidden = true; });
    document.querySelectorAll('.menu-wrap > button').forEach((b) => {
      b.setAttribute('aria-expanded', 'false');
    });
  }

  function wireMenu(btnId, menuId) {
    const btn = $(btnId);
    const menu = $(menuId);
    btn.addEventListener('click', (ev) => {
      ev.stopPropagation();
      const willOpen = menu.hidden;
      closeAllMenus();
      menu.hidden = !willOpen;
      btn.setAttribute('aria-expanded', String(willOpen));
    });
    menu.addEventListener('click', () => { closeAllMenus(); });
  }

  document.addEventListener('click', (e) => {
    if (!e.target.closest('.menu-wrap, #ctx-menu')) closeAllMenus();
    else if (!e.target.closest('#ctx-menu')) closeEntryMenu();
  });
  window.addEventListener('resize', closeEntryMenu);
  window.addEventListener('scroll', closeEntryMenu, true);
  document.addEventListener('keydown', (e) => {
    if (e.key === 'Escape') closeAllMenus();
    if (e.defaultPrevented || viewMode !== 'files' || !current.share || copyDialog.open ||
        e.target.closest('input, textarea, select, [contenteditable]')) return;
    if (e.key === 'Escape') {
      if (!selectedNames.size && !selectedName) return;
      selectedName = '';
      selectedNames.clear();
      applyEntrySelection();
    } else if (busy) return;
    else if (e.key === 'F2' && !renameBtn.disabled) {
      e.preventDefault();
      renameBtn.click();
    } else if (e.key === 'Delete' && !deleteCmdBtn.disabled) {
      e.preventDefault();
      deleteEntry();
    } else if ((e.ctrlKey || e.metaKey) && e.key.toLowerCase() === 'a') {
      e.preventDefault();
      closeEntryMenu();
      selectedNames = new Set(visibleEntries().map((entry) => entry.name));
      if (!selectedNames.has(selectedName)) selectedName = selectedNames.values().next().value || '';
      applyEntrySelection();
    }
  });

  wireMenu('btn-new', 'menu-new');
  wireMenu('btn-sort', 'menu-sort');
  wireMenu('btn-view', 'menu-view');

  function updateMenuMarks() {
    document.querySelectorAll('[data-sort]').forEach((b) => {
      const mark = b.querySelector('.menu-check');
      if (mark) mark.textContent = b.getAttribute('data-sort') === sortMode ? '✓' : '';
    });
    document.querySelectorAll('[data-view]').forEach((b) => {
      const mark = b.querySelector('.menu-check');
      if (mark) mark.textContent = b.getAttribute('data-view') === viewKind ? '✓' : '';
    });
  }

  document.querySelectorAll('[data-sort]').forEach((b) => {
    b.addEventListener('click', () => {
      const mode = b.getAttribute('data-sort');
      if (mode === sortMode) sortDir = -sortDir;
      else { sortMode = mode; sortDir = 1; }
      updateMenuMarks();
      renderEntries();
      renderTrash();
    });
  });

  function applyViewKind() {
    detailsWrap.hidden = viewKind !== 'details';
    iconsGrid.hidden = viewKind !== 'icons';
  }

  document.querySelectorAll('[data-view]').forEach((b) => {
    b.addEventListener('click', () => {
      viewKind = b.getAttribute('data-view');
      updateMenuMarks();
      applyViewKind();
      renderEntries();
    });
  });

  /* ── Find servers on the local network (login screen) ──
     GET /api/discover may take a few seconds (LAN scan) and may return
     an empty list. Clicking a result only fills #server and moves focus
     to #user: it never submits the login form. Server names/addresses
     are untrusted: textContent only. */
  let discoverBusy = false;
  let discoverSearched = false;
  let discoveredServers = [];
  let discoveredSelected = '';
  let discoverErrorText = '';

  function renderDiscover() {
    discoverBtn.disabled = discoverBusy;
    discoverBtn.setAttribute('aria-busy', String(discoverBusy));
    discoverLabel.textContent = discoverBusy ? t('searchingServers') : t('findServers');
    discoverList.textContent = '';
    discoverNote.hidden = true;
    discoverNote.className = 'net-note';
    discoverNote.textContent = '';
    if (!discoverSearched) {
      discoverResults.hidden = true;
      return;
    }
    discoverResults.hidden = false;
    if (discoverBusy) {
      discoverNote.textContent = t('searchingServersHint');
      discoverNote.hidden = false;
    } else if (discoverErrorText) {
      discoverNote.classList.add('net-error');
      discoverNote.textContent = discoverErrorText;
      discoverNote.hidden = false;
    } else if (!discoveredServers.length) {
      discoverNote.textContent = t('noServersFound');
      discoverNote.hidden = false;
    } else {
      discoverNote.textContent =
        discoveredServers.length === 1
          ? t('oneServerFound')
          : t('serversFound', { count: discoveredServers.length });
      discoverNote.hidden = false;
      discoveredServers.forEach((server) => {
        const li = document.createElement('li');
        const btn = document.createElement('button');
        btn.type = 'button';
        const isSelected = server.address === discoveredSelected;
        btn.className = 'net-server-row' + (isSelected ? ' selected' : '');
        btn.setAttribute('aria-pressed', String(isSelected));
        btn.appendChild(iconSpan('drive', 18));
        const text = document.createElement('span');
        text.className = 'net-server-text';
        const nameEl = document.createElement('span');
        nameEl.className = 'net-server-name';
        nameEl.textContent = server.name;
        const addrEl = document.createElement('span');
        addrEl.className = 'net-server-address';
        addrEl.textContent = server.address;
        text.appendChild(nameEl);
        text.appendChild(addrEl);
        btn.appendChild(text);
        btn.addEventListener('click', () => {
          discoveredSelected = server.address;
          serverInput.value = server.address;
          renderDiscover();
          userInput.focus();
        });
        li.appendChild(btn);
        discoverList.appendChild(li);
      });
    }
  }

  discoverBtn.addEventListener('click', async () => {
    if (discoverBusy) return;
    discoverBusy = true;
    discoverSearched = true;
    discoveredServers = [];
    discoveredSelected = '';
    discoverErrorText = '';
    renderDiscover();
    try {
      const data = await fetchJson('/api/discover');
      discoveredServers = (data && Array.isArray(data.servers) ? data.servers : [])
        .filter((s) => s && typeof s.address === 'string' && s.address.trim())
        .map((s) => ({
          name: typeof s.name === 'string' && s.name.trim() ? s.name.trim() : s.address.trim(),
          address: s.address.trim()
        }));
    } catch (err) {
      if (err && err.stale) return;
      discoverErrorText =
        err && err.message ? err.message : t('genericError', { status: (err && err.status) || 0 });
    } finally {
      discoverBusy = false;
      renderDiscover();
    }
  });

  // Typing a different address by hand drops the stale selected-row mark.
  serverInput.addEventListener('input', () => {
    if (discoveredSelected && serverInput.value.trim() !== discoveredSelected) {
      discoveredSelected = '';
      renderDiscover();
    }
  });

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
      sessionGen += 1;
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
      cachedTrash = [];
      trashShare = '';
      loginView.hidden = true;
      appView.hidden = false;
      showFilesView();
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
      } catch (e) { logoutError = e && e.stale ? null : e; }
    }
    expireSession(logoutError ? logoutError.message : t('loggedOut'), !!logoutError);
  });

  btnBack.addEventListener('click', async () => {
    if (busy) return;
    if (goBack()) {
      showFilesView();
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
    renderTrash();
    renderDetails();
    renderDiscover();
    if (wasmSettled && !wasmOk) showWasmNotice();
  });

  /* ── Boot ── */
  fillIcons();
  applyI18n();
  updateMenuMarks();
  applyViewKind();
  renderBreadcrumb();
  renderEntries();
  renderTrash();
  renderDetails();
  syncActionButtons();
  initWasm();
  serverInput.focus();
})();
