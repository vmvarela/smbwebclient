(() => {
  'use strict';

  /* ── i18n (default: Spanish, toggle ES/EN) ── */
  const DICT = {
    es: {
      appTitle: 'smbwebclient · Explorador de archivos',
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
      newTab: 'Nueva pestaña',
      closeTab: 'Cerrar pestaña {name}',
      openTab: 'Abrir en una pestaña nueva',
      quickAccess: 'Acceso rápido',
      pin: 'Anclar al acceso rápido',
      unpin: 'Desanclar del acceso rápido',
      searchIn: 'Buscar en {name}',
      fileType: 'Archivo {ext}',
      invalidName: 'Elige un nombre válido para Windows, sin caracteres reservados ni puntos o espacios al final.',
      invalidPath: 'Usa una ruta de este servidor y un recurso compartido disponible.',
      itemsCount: '{count} elementos',
      downloadRequested: 'Descarga solicitada: {name}',
      genericError: 'Error {status}. Inténtalo de nuevo.',
      networkError: 'Sin conexión con el servidor. Comprueba tu red e inténtalo de nuevo.',
      sessionExpired: 'Tu sesión ha caducado. Vuelve a iniciar sesión.',
      loggedOut: 'Has cerrado la sesión.',
      wasmUnavailable: 'Navegación básica (sin módulo local).',
      breadcrumb: 'Ruta',
      fileList: 'Lista de ficheros',
      openFolder: 'Abrir carpeta {name}',
      downloadNamed: 'Descargar {name}',
      unsupportedStreams: 'No se puede mover este archivo a la papelera sin perder flujos de datos adicionales.',
      streamCheckFailed: 'No se pudieron comprobar los flujos de datos del archivo. No se ha borrado.',
      conflict: 'Ya existe algo con ese nombre.',
      upload: 'Subir',
      uploading: 'Subiendo {name}…',
      uploaded: '«{name}» subido.',
      chooseFile: 'Elegir fichero',
      fileTooLarge: 'El fichero supera el máximo de 512 MiB.',
      newFolder: 'Nueva carpeta',
      navigationPane: 'Panel de navegación',
      expandFolder: 'Expandir {name}',
      collapseFolder: 'Contraer {name}',
      moreFolders: 'Mostrar más carpetas',
      noFolders: 'Sin subcarpetas',
      rename: 'Renombrar',
      renameNamed: 'Renombrar {name}',
      delete: 'Eliminar',
      deleteNamed: 'Eliminar {name}',
      deleteConfirm: '¿Mover «{name}» a la papelera? Podrás restaurarlo desde la Papelera.',
      deleteManyConfirm: '¿Eliminar {count} elementos? Se moverán a la papelera.',
      trash: 'Papelera',
      trashTitle: 'Papelera',
      backToFiles: 'Volver a los ficheros',
      trashEmpty: 'La papelera está vacía.',
      trashIncomplete: 'Entrada de papelera incompleta',
      originalPath: 'Ruta original',
      deletedAt: 'Eliminado el',
      deletedBy: 'Eliminado por',
      restore: 'Restaurar',
      restoreNamed: 'Restaurar {name}',
      purge: 'Eliminar definitivo',
      purgeNamed: 'Eliminar definitivamente {name}',
      restoreConfirm: '¿Restaurar «{name}»? El elemento heredará los permisos del directorio de destino; los originales podrían no conservarse.',
      purgeConfirm: '¿Eliminar definitivamente «{name}»? Esta acción no se puede deshacer.',
      forward: 'Adelante',
      up: 'Subir un nivel',
      refresh: 'Refrescar',
      search: 'Buscar',
      searchPlaceholder: 'Buscar en esta carpeta',
      commands: 'Comandos',
      new: 'Nuevo',
      uploadFile: 'Subir fichero',
    uploadFolder: 'Subir carpeta',
      dropHere: 'Suelta los archivos para subirlos aquí',
      uploadedMany: '{count} archivos subidos.',
    uploadPartial: '{ok} subidos, {fail} omitidos',
      open: 'Abrir',
      sort: 'Ordenar',
      sortName: 'Nombre',
      sortSize: 'Tamaño',
      sortDate: 'Fecha de modificación',
      sortType: 'Tipo',
      view: 'Vista',
      viewDetails: 'Detalles',
      viewIcons: 'Iconos grandes',
      modified: 'Fecha de modificación',
      oneItem: '1 elemento',
      oneSelected: '1 elemento seleccionado',
      manySelected: '{count} seleccionados',
      noResults: 'Sin resultados para «{q}»',
      error400: 'La solicitud no es válida. Revisa los datos e inténtalo de nuevo.',
      error404: 'No se ha encontrado el recurso.',
      error503: 'El servicio no está disponible ahora. Inténtalo más tarde.',
      copy: 'Copiar',
      copyTo: 'Copiar a…',
      cut: 'Cortar',
      paste: 'Pegar',
      detailsPane: 'Panel de detalles',
      copySuffix: 'copia',
      movedSummary: '{count} elementos movidos a {path}',
    movedOne: '1 elemento movido a {path}',
      movePartial: '{ok} completados, {fail} fallidos',
      copiedSummary: '{count} elementos copiados a {path}',
    copiedOne: '1 elemento copiado a {path}',
      copyTitle: 'Copiar elemento',
      copyToShare: 'Recurso compartido de destino',
      copyToDir: 'Carpeta de destino',
      copyToName: 'Nombre de destino',
      copyNoOtherShare: 'No hay ningún recurso compartido disponible.',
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
      appTitle: 'smbwebclient · File browser',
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
      newTab: 'New tab',
      closeTab: 'Close tab {name}',
      openTab: 'Open in new tab',
      quickAccess: 'Quick access',
      pin: 'Pin to Quick access',
      unpin: 'Unpin from Quick access',
      searchIn: 'Search {name}',
      fileType: '{ext} file',
      invalidName: 'Choose a valid Windows name without reserved characters, trailing dots or spaces.',
      invalidPath: 'Use a path on this server with an available share.',
      itemsCount: '{count} items',
      downloadRequested: 'Download requested: {name}',
      genericError: 'Error {status}. Please try again.',
      networkError: 'Cannot reach the server. Check your network and try again.',
      sessionExpired: 'Your session has expired. Please sign in again.',
      loggedOut: 'You have signed out.',
      wasmUnavailable: 'Basic navigation (no local module).',
      breadcrumb: 'Path',
      fileList: 'File list',
      openFolder: 'Open folder {name}',
      downloadNamed: 'Download {name}',
      unsupportedStreams: 'This file cannot be moved to trash without safely preserving additional data streams.',
      streamCheckFailed: 'The file data streams could not be verified. The file was not deleted.',
      conflict: 'Something with that name already exists.',
      upload: 'Upload',
      uploading: 'Uploading {name}…',
      uploaded: '"{name}" uploaded.',
      chooseFile: 'Choose file',
      fileTooLarge: 'The file exceeds the 512 MiB limit.',
      newFolder: 'New folder',
      navigationPane: 'Navigation pane',
      expandFolder: 'Expand {name}',
      collapseFolder: 'Collapse {name}',
      moreFolders: 'Show more folders',
      noFolders: 'No subfolders',
      rename: 'Rename',
      renameNamed: 'Rename {name}',
      delete: 'Delete',
      deleteNamed: 'Delete {name}',
      deleteConfirm: 'Move "{name}" to the trash? You can restore it from the Trash.',
      deleteManyConfirm: 'Delete {count} items? They will move to the trash.',
      trash: 'Trash',
      trashTitle: 'Trash',
      backToFiles: 'Back to files',
      trashEmpty: 'The trash is empty.',
      trashIncomplete: 'Incomplete trash entry',
      originalPath: 'Original path',
      deletedAt: 'Deleted at',
      deletedBy: 'Deleted by',
      restore: 'Restore',
      restoreNamed: 'Restore {name}',
      purge: 'Delete forever',
      purgeNamed: 'Delete {name} forever',
      restoreConfirm: 'Restore \"{name}\"? The item will inherit the destination permissions; its original permissions may not be retained.',
      purgeConfirm: 'Delete "{name}" forever? This cannot be undone.',
      forward: 'Forward',
      up: 'Up one level',
      refresh: 'Refresh',
      search: 'Search',
      searchPlaceholder: 'Search this folder',
      commands: 'Commands',
      new: 'New',
      uploadFile: 'Upload file',
    uploadFolder: 'Upload folder',
      dropHere: 'Drop files here to upload them',
      uploadedMany: '{count} files uploaded.',
    uploadPartial: '{ok} uploaded, {fail} skipped',
      open: 'Open',
      sort: 'Sort',
      sortName: 'Name',
      sortSize: 'Size',
      sortDate: 'Date modified',
      sortType: 'Type',
      view: 'View',
      viewDetails: 'Details',
      viewIcons: 'Large icons',
      modified: 'Date modified',
      oneItem: '1 item',
      oneSelected: '1 item selected',
      manySelected: '{count} selected',
      noResults: 'No results for "{q}"',
      error400: 'The request is not valid. Check the details and try again.',
      error404: 'The resource was not found.',
      error503: 'The service is unavailable right now. Please try again later.',
      copy: 'Copy',
      copyTo: 'Copy to…',
      cut: 'Cut',
      paste: 'Paste',
      detailsPane: 'Details pane',
      copySuffix: 'Copy',
      movedSummary: 'Moved {count} items to {path}',
    movedOne: '1 item moved to {path}',
      movePartial: '{ok} completed, {fail} failed',
      copiedSummary: 'Copied {count} items to {path}',
    copiedOne: '1 item copied to {path}',
      copyTitle: 'Copy item',
      copyToShare: 'Destination share',
      copyToDir: 'Destination folder',
      copyToName: 'Destination name',
      copyNoOtherShare: 'No shared resource is available.',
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
  const btnForward = $('btn-forward');
  const btnUp = $('btn-up');
  const btnLogout = $('btn-logout');
  const filesWrap = $('files-view');
  const detailsWrap = $('details-wrap');
  const iconsGrid = $('icons-view');
  const detailsPane = $('details-pane');
  const uploadInput = $('upload-input');
  const dirInput = $('dir-input');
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
  const cmdFiles = $('cmd-files');
  const cmdTrash = $('cmd-trash');
  const wrapView = $('wrap-view');
  const refreshBtn = $('btn-refresh');
  const searchInput = $('search-input');
  const statusCountEl = $('status-count');
  const copyBtn = $('btn-copy');
  const btnCut = $('btn-cut');
  const btnPaste = $('btn-paste');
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
  let forwardStack = [];
  let server = '';
  const tabs = [];
  let activeTab = null;
  const pins = [];
  let busy = false;
  // Trash is plain JS state (per share), never WASM navigation.
  let viewMode = 'files';
  let trashShare = '';
  let cachedTrash = [];
  // Explorer selection / sort / search / view (client-side only)
  let selectedName = '';
  let selectedNames = new Set();
  const clipboard = { mode: null, share: '', entries: [] };
  let detailsPaneOpen = false;
  let selectedTrashId = '';
  let sortMode = 'name';
  let sortDir = 1;
  let viewKind = 'details';
  let searchText = '';
  // Background copy jobs (pass 3): plain JS state, like the trash view.
  let jobs = [];
  let jobsOpen = false;
  let jobsTimer = null;
  let jobsRefreshPending = false;
  const pendingDeletes = new Map();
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
    btnBack.disabled = busy || (viewMode === 'files' && !jsHistory.length);
    $('btn-tab').disabled = busy || !hasShare;
    $('btn-upload').disabled = busy || !hasShare;
    btnForward.disabled = busy || viewMode === 'trash' || !hasShare || !forwardStack.length;
    btnUp.disabled = busy || !hasShare || (viewMode === 'files' && !current.path);
    newBtn.disabled = busy || !hasShare || viewMode !== 'files';
    mkdirBtn.disabled = busy || !hasShare || viewMode !== 'files';
    trashBtn.disabled = busy || !hasShare;
    const sel = viewMode === 'trash' ? getSelectedTrash() : getSelectedEntry();
    renameBtn.disabled = busy || viewMode !== 'files' || !sel;
    deleteCmdBtn.disabled = busy || viewMode !== 'files' || !selectedNames.size;
    downloadCmdBtn.disabled = busy || viewMode !== 'files' || !sel || !!(sel && sel.is_dir);
    btnCut.disabled = copyBtn.disabled = busy || viewMode !== 'files' || !getSelectedEntries().length;
    btnPaste.disabled = busy || viewMode !== 'files' || !hasShare || !clipboard.mode;
    restoreBtn.disabled = busy || viewMode !== 'trash' || !sel || !!sel.incomplete;
    purgeBtn.disabled = busy || viewMode !== 'trash' || !sel;
  }

  function syncViewChrome() {
    cmdFiles.hidden = viewMode !== 'files';
    cmdTrash.hidden = viewMode !== 'trash';
    wrapView.hidden = viewMode !== 'files';
    trashBtn.setAttribute('aria-pressed', String(viewMode === 'trash'));
    trashBtn.classList.toggle('active', viewMode === 'trash');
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
    document.querySelectorAll('[data-i18n-title]').forEach((el) => {
      el.title = t(el.dataset.i18nTitle);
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
      if (token) restoreNavigation();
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

  // Mirror the module's bounded history so each tab can restore it on activation.
  function restoreNavigation() {
    if (!wasmOk) return;
    try {
      wasmExports.sw_init();
      callWasm({ action: 'set_token', token });
      for (const location of [...jsHistory, current]) {
        if (location.share && callWasm({ action: 'navigate', ...location }).error) {
          wasmDegraded();
          return;
        }
      }
    } catch { wasmDegraded(); }
  }

  function navigateTo(share, path, { preserveForward = false } = {}) {
    if (share === current.share && path === current.path) return;
    if (!preserveForward) forwardStack.length = 0;
    if (current.share) jsHistory.push(current);
    if (jsHistory.length > 32) jsHistory.shift();
    if (wasmOk) {
      try {
        const r = callWasm({ action: 'navigate', share, path });
        if (r.share !== share || r.path !== path) wasmDegraded();
      } catch { wasmDegraded(); }
    }
    current = { share, path };
  }

  function goBack() {
    if (!jsHistory.length) return false;
    forwardStack.push(current);
    current = jsHistory.pop();
    if (wasmOk) {
      try {
        const r = callWasm({ action: 'back' });
        if (r.share !== current.share || r.path !== current.path) wasmDegraded();
      } catch { wasmDegraded(); }
    }
    return true;
  }

  // Compare only the connected host, without inferring DNS or IP aliases.
  function uncHost(address) {
    return address.replace(/^([^:]+|\[[^\]]+\]):445$/, '$1');
  }

  function uncPath({ share, path }) {
    return ['', '', server, share, ...path.split('/').filter(Boolean)].join('\\');
  }

  function locationName(location) {
    return location.path.split('/').pop() || location.share;
  }

  function renderTabs() {
    const strip = $('folder-tabs');
    const restoreFocus = strip.contains(document.activeElement);
    strip.replaceChildren();
    if (!activeTab) {
      searchInput.placeholder = t('searchPlaceholder');
      return;
    }
    activeTab.location = current;
    activeTab.trash = viewMode === 'trash';
    for (const tab of tabs) {
      const name = tab.trash ? t('trash') : locationName(tab.location) || t('shares');
      const group = document.createElement('div');
      group.className = 'folder-tab' + (tab === activeTab ? ' active' : '');
      const button = document.createElement('button');
      button.type = 'button';
      button.title = uncPath(tab.location);
      group.setAttribute('role', 'presentation');
      button.setAttribute('role', 'tab');
      button.setAttribute('aria-controls', 'folder-panel');
      button.setAttribute('aria-selected', String(tab === activeTab));
      button.setAttribute('aria-label', tab.trash ? name + ' · ' + button.title : button.title);
      button.tabIndex = tab === activeTab ? 0 : -1;
      if (tab === activeTab) button.id = 'active-folder-tab';
      button.addEventListener('keydown', (event) => {
        if (event.altKey || event.ctrlKey || event.metaKey) return;
        const index = tabs.indexOf(tab);
        const targets = {
          ArrowLeft: (index + tabs.length - 1) % tabs.length,
          ArrowRight: (index + 1) % tabs.length,
          Home: 0, End: tabs.length - 1
        };
        if (event.key === 'Delete') closeTab(tab);
        else if (Object.hasOwn(targets, event.key)) activateTab(tabs[targets[event.key]]);
        else return;
        event.preventDefault();
      });
      const label = document.createElement('span');
      label.textContent = name;
      button.append(iconSpan(tab.trash ? 'trash' : 'folder', 20), label);
      button.addEventListener('click', () => activateTab(tab));
      button.addEventListener('auxclick', (e) => {
        if (e.button === 1) closeTab(tab);
      });
      group.append(button);
      if (tabs.length > 1) {
        const close = document.createElement('button');
        close.type = 'button';
        close.className = 'icon-btn';
        close.tabIndex = -1;
        close.title = t('closeTab', { name: button.title });
        close.setAttribute('aria-label', close.title);
        close.append(svgIcon('x', 14));
        close.addEventListener('click', () => closeTab(tab));
        group.append(close);
      }
      strip.append(group);
      if (tab === activeTab) {
        document.title = name + ' · ' + t('appTitle');
        searchInput.placeholder = t('searchIn', { name });
      }
    }
    if (restoreFocus) $('active-folder-tab')?.focus({ preventScroll: true });
    strip.querySelector('.active')?.scrollIntoView({ block: 'nearest', inline: 'nearest' });
  }

  function activateTab(tab) {
    if (busy || tab === activeTab) return;
    Object.assign(activeTab, { history: jsHistory, forward: forwardStack, query: searchInput.value });
    activeTab = tab;
    current = tab.location;
    jsHistory = tab.history || [];
    forwardStack = tab.forward || [];
    restoreNavigation();
    showFilesView();
    searchInput.value = tab.query || '';
    searchText = searchInput.value.trim().toLowerCase();
    if (tab.trash) openTrash(true);
    else {
      renderShares();
      renderLocation();
      loadList();
    }
  }

  function newTab(location) {
    if (busy || !current.share) return;
    const tab = { location };
    tabs.push(tab);
    activateTab(tab);
  }

  function closeTab(tab) {
    if (busy || tabs.length === 1) return;
    const index = tabs.indexOf(tab);
    tabs.splice(index, 1);
    if (tab === activeTab) activateTab(tabs[index] || tabs[index - 1]);
    else renderTabs();
  }

  $('btn-tab').addEventListener('click', () => newTab(current));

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
        (data?.error === 'alternate data streams cannot be safely preserved' ? t('unsupportedStreams') : null) ||
        (data?.error === 'could not verify SMB data streams' ? t('streamCheckFailed') : null) ||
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
    tabs.length = pins.length = 0;
    expanded.clear();
    setNavOpen(false);
    activeTab = null;
    server = '';
    document.title = t('appTitle');
    sharesList.hidden = false;
    $('server-toggle').setAttribute('aria-expanded', 'true');
    shares = [];
    cachedEntries = [];
    cachedTrash = [];
    trashShare = '';
    prefix = '';
    selectedName = '';
    selectedNames.clear();
    clearClipboard();
    clearDrop();
    detailsPaneOpen = false;
    $('btn-details-pane')?.setAttribute('aria-pressed', 'false');
    selectedTrashId = '';
    jobs = [];
    jobsOpen = false;
    jobsRefreshPending = false;
    pendingDeletes.clear();
    filesWrap.querySelector('.rename-editor')?.blur();
    if (jobsTimer) { clearInterval(jobsTimer); jobsTimer = null; }
    jobsPanel.hidden = true;
    jobsBtn.setAttribute('aria-pressed', 'false');
    jobsBadge.hidden = true;
    jobsBadge.textContent = '';
    if (copyDialog.open) copyDialog.close();
    copySource = null;
    current = { share: '', path: '' };
    jsHistory = [];
    forwardStack.length = 0;
    uploadInput.value = '';
    showFilesView();
    setBusy(false);
    appView.hidden = true;
    loginView.hidden = false;
    loginError.hidden = true;
    passwordInput.value = '';
    renderShares();
    renderLocation();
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

  $('server-toggle').addEventListener('click', () => {
    sharesList.hidden = !sharesList.hidden;
    $('server-toggle').setAttribute('aria-expanded', String(!sharesList.hidden));
  });

  function pinIndex(location) {
    return pins.findIndex(p => p.share === location.share && p.path === location.path);
  }

  function togglePin(location) {
    const index = pinIndex(location);
    if (index < 0) pins.push(location);
    else pins.splice(index, 1);
    renderShares();
  }

  function renderShares() {
    $('server-name').textContent = server;
    $('server-toggle').title = server;
    $('server-toggle').setAttribute('aria-label', server);
    $('quick-access').hidden = !pins.length;
    const focused = document.activeElement;
    const pinFocus = $('pinned-list').contains(focused);
    const focusedIndex = pinFocus ? [...$('pinned-list').children].indexOf(focused.closest('li')) : -1;
    $('pinned-list').replaceChildren();
    for (const pin of pins) {
      const li = document.createElement('li');
      const btn = document.createElement('button');
      btn.type = 'button';
      btn.className = 'nav-item';
      btn.title = uncPath(pin);
      btn.setAttribute('aria-label', btn.title);
      btn.dataset.dropShare = pin.share;
      btn.dataset.dropPath = pin.path;
      const label = document.createElement('span');
      label.className = 'share-name';
      label.textContent = locationName(pin);
      btn.append(iconSpan('folder', 18), label);
      btn.addEventListener('click', () => goTo(pin.share, pin.path));
      const remove = document.createElement('button');
      remove.type = 'button';
      remove.className = 'icon-btn';
      remove.title = t('unpin');
      remove.setAttribute('aria-label', t('unpin') + ' ' + label.textContent);
      remove.append(svgIcon('pin', 15));
      remove.addEventListener('click', () => togglePin(pin));
      li.append(btn, remove);
      $('pinned-list').append(li);
    }
    if (pinFocus) {
      const li = $('pinned-list').children[focusedIndex] || $('pinned-list').lastElementChild;
      (li?.firstElementChild || $('server-toggle')).focus({ preventScroll: true });
    }
    renderFolderTree();
  }

  // Fetch only explicitly expanded branches. Keep directory names in memory
  // for this session, and limit how many siblings we render at once.
  const expanded = new Map();
  const branchSize = 100;
  const branchKey = (share, path) => JSON.stringify([share, path]);

  function setNavOpen(open) {
    $('nav-pane').classList.toggle('nav-open', open);
    $('btn-nav').setAttribute('aria-expanded', String(open));
  }

  $('btn-nav').addEventListener('click', () => {
    setNavOpen(!$('nav-pane').classList.contains('nav-open'));
  });
  document.addEventListener('pointerdown', e => {
    if (!e.target.closest('#nav-pane, #btn-nav')) setNavOpen(false);
  });
  $('nav-pane').addEventListener('click', e => {
    if (e.target.closest('.nav-item:not(#server-toggle, .more-folders)')) setNavOpen(false);
  });

  function collapseBranch(share, path) {
    for (const [key, branch] of expanded) {
      if (branch.share === share && (!path || branch.path === path || branch.path.startsWith(path + '/'))) {
        expanded.delete(key);
      }
    }
  }

  // Refresh open branches, including possible case-insensitive aliases.
  function refreshBranches(share, path) {
    for (const [key, branch] of expanded) {
      if (branch.share.toUpperCase() !== share.toUpperCase() || branch.path.toUpperCase() !== path.toUpperCase()) continue;
      const next = { ...branch };
      expanded.set(key, next);
      loadBranch(next);
    }
  }

  function branchContents(share, path, entries) {
    const key = branchKey(share, path);
    const branch = expanded.get(key);
    if (!branch) return;
    const names = entries.filter(entry => entry.is_dir).map(entry => entry.name);
    const compare = new Intl.Collator(lang, { numeric: true, sensitivity: 'base' });
    names.sort(compare.compare);
    const children = new Set(names);
    for (const child of expanded.values()) {
      if (child.share !== share || child.path === path || (path && !child.path.startsWith(path + '/'))) continue;
      const name = child.path.slice(path ? path.length + 1 : 0).split('/')[0];
      if (!children.has(name)) collapseBranch(share, child.path);
    }
    expanded.set(key, { ...branch, names });
    renderFolderTree();
  }

  function toggleBranch(share, path) {
    const key = branchKey(share, path);
    if (expanded.has(key)) {
      collapseBranch(share, path);
      renderFolderTree();
      return;
    }
    const branch = { share, path, limit: branchSize };
    expanded.set(key, branch);
    renderFolderTree();
    loadBranch(branch);
  }

  async function loadBranch(branch) {
    const { share, path } = branch;
    const key = branchKey(share, path);
    try {
      const entries = await listEntries(share, path);
      // A collapse, refresh or session change can supersede this request.
      if (expanded.get(key) === branch) branchContents(share, path, entries);
    } catch (err) {
      if (expanded.get(key) !== branch) return;
      collapseBranch(share, path);
      renderFolderTree();
      handleApiError(err);
    }
  }

  function renderFolderTree(requestFocus) {
    const focused = document.activeElement;
    const previous = $('nav-pane').scrollTop;
    const focusKey = requestFocus || (sharesList.contains(focused) && focused.closest('li')?.dataset.key);
    let focusTarget, active;
    const fragment = document.createDocumentFragment();

    function appendFolder(parent, share, path, name, depth) {
      const key = branchKey(share.name, path);
      const branch = expanded.get(key);
      const li = document.createElement('li');
      li.dataset.key = key;
      const row = document.createElement('div');
      row.className = 'folder-row';
      row.style.setProperty('--level', Math.min(depth, 5));
      li.append(row);
      parent.append(li);

      const toggle = document.createElement('button');
      toggle.type = 'button';
      toggle.className = 'branch-toggle';
      toggle.setAttribute('aria-expanded', String(!!branch));
      toggle.setAttribute('aria-label', t(branch ? 'collapseFolder' : 'expandFolder', { name }));
      toggle.append(svgIcon(branch ? 'chevD' : 'chevR', 13));
      toggle.addEventListener('click', () => toggleBranch(share.name, path));
      if (share.type === 'disk') row.append(toggle);

      const btn = document.createElement('button');
      btn.type = 'button';
      btn.className = 'nav-item ' + (path ? 'folder-link' : 'share-btn');
      if (!path) btn.dataset.share = share.name;
      btn.dataset.dropShare = share.name;
      btn.dataset.dropPath = path;
      btn.title = uncPath({ share: share.name, path });
      btn.setAttribute('aria-label', name);
      const label = document.createElement('span');
      label.className = 'share-name';
      label.textContent = name;
      btn.append(iconSpan(path ? 'folder' : shareIconName(share.type), 18), label);
      if (!path && share.type !== 'disk') {
        const badge = document.createElement('span');
        badge.className = 'share-type';
        badge.textContent = share.type;
        btn.append(badge);
      }
      btn.addEventListener('click', () => goTo(share.name, path));
      btn.addEventListener('auxclick', e => {
        if (e.button === 1) newTab({ share: share.name, path });
      });
      row.append(btn);
      if (viewMode === 'files' && share.name === current.share &&
          (!path || path === current.path || current.path.startsWith(path + '/'))) {
        active = row;
        if (path === current.path) btn.setAttribute('aria-current', 'location');
      }
      if (key === focusKey) focusTarget = focused.matches('.branch-toggle') ? toggle : btn;
      if (!branch) return;
      const list = document.createElement('ul');
      li.append(list);
      if (!branch.names?.length) {
        const note = document.createElement('li');
        note.className = 'empty-msg';
        note.textContent = t(branch.names ? 'noFolders' : 'loading');
        list.append(note);
        return;
      }
      for (const child of branch.names.slice(0, branch.limit)) {
        appendFolder(list, share, joinPath(path, child), child, depth + 1);
      }
      if (branch.names.length > branch.limit) {
        const more = document.createElement('button');
        more.type = 'button';
        more.className = 'nav-item more-folders';
        more.textContent = t('moreFolders');
        more.addEventListener('click', () => {
          const next = joinPath(path, branch.names[branch.limit]);
          branch.limit += branchSize;
          renderFolderTree(branchKey(share.name, next));
        });
        const item = document.createElement('li');
        item.append(more);
        list.append(item);
      }
    }

    for (const share of visibleShares()) appendFolder(fragment, share, '', share.name, 0);
    if (!fragment.childElementCount) {
      const note = document.createElement('li');
      note.className = 'empty-msg';
      note.textContent = t('noShares');
      fragment.append(note);
    }
    active?.classList.add('active');
    sharesList.replaceChildren(fragment);
    if (focusKey) (focusTarget || $('server-toggle')).focus({ preventScroll: true });
    $('nav-pane').scrollTop = previous;
    if (requestFocus) focusTarget?.scrollIntoView({ block: 'nearest' });
  }

  sharesList.addEventListener('keydown', e => {
    const row = e.target.closest('.folder-row');
    if (!row || e.altKey || e.ctrlKey || e.metaKey) return;
    const toggle = row.querySelector('.branch-toggle');
    const open = toggle?.getAttribute('aria-expanded') === 'true';
    const rows = [...sharesList.querySelectorAll('.folder-row')].filter(item => item.offsetHeight);
    const index = rows.indexOf(row);
    let next;
    switch (e.key) {
      case 'ArrowDown': next = rows[index + 1]; break;
      case 'ArrowUp': next = rows[index - 1]; break;
      case 'ArrowRight':
        if (toggle && !toggle.offsetHeight) setNavOpen(true);
        if (!open) toggle?.click();
        else next = row.nextElementSibling?.querySelector('.folder-row');
        break;
      case 'ArrowLeft':
        if (open) toggle.click();
        else next = row.parentElement.parentElement.closest('li')?.firstElementChild;
        break;
      default: return;
    }
    e.preventDefault();
    next?.querySelector('.nav-item')?.focus();
  });

  function renderLocation() {
    renderTabs();
    $('status-views').hidden = !current.share || viewMode !== 'files';
    renderBreadcrumb();
  }

  function renderBreadcrumb() {
    breadcrumbEl.textContent = '';
    if (viewMode === 'trash') {
      breadcrumbEl.textContent = t('trash') + ' · ' + current.share;
      return;
    }
    if (!current.share) {
      const span = document.createElement('span');
      span.className = 'crumb-text';
      span.textContent = t('noShareSelected');
      breadcrumbEl.appendChild(span);
      return;
    }
    const segments = current.path ? current.path.split('/').filter(Boolean) : [];
    const host = document.createElement('span');
    host.className = 'host';
    host.textContent = server;
    breadcrumbEl.append(host, svgIcon('chevR', 14));
    const rootBtn = document.createElement('button');
    rootBtn.type = 'button';
    rootBtn.textContent = current.share;
    rootBtn.dataset.dropShare = current.share;
    rootBtn.dataset.dropPath = '';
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
      btn.dataset.dropShare = shareName;
      btn.dataset.dropPath = target;
      btn.addEventListener('click', () => { goTo(shareName, target); });
      breadcrumbEl.appendChild(btn);
    });
    breadcrumbEl.scrollLeft = breadcrumbEl.scrollWidth;
  }

  breadcrumbEl.closest('.address-bar').addEventListener('click', (e) => {
    if (busy || !current.share || viewMode !== 'files' || e.target.closest('button, input')) return;
    const input = document.createElement('input');
    input.type = 'text';
    input.value = uncPath(current);
    input.setAttribute('aria-label', t('breadcrumb'));
    breadcrumbEl.replaceChildren(input);
    input.addEventListener('blur', () => {
      if (input.isConnected) renderBreadcrumb();
    });
    input.addEventListener('keydown', (event) => {
      if (event.isComposing || (event.key !== 'Enter' && event.key !== 'Escape')) return;
      event.preventDefault();
      const value = input.value.trim().replaceAll('\\', '/');
      input.blur();
      if (event.key !== 'Enter') return;
      const parts = value.split('/').filter(Boolean);
      let share = current.share;
      if (value.startsWith('//')) {
        const host = parts.shift();
        const name = parts.shift();
        share = host && uncHost(host).toLowerCase() === server.toLowerCase() &&
          shares.find(s => s.name.toLowerCase() === name?.toLowerCase())?.name;
      }
      if (!share || parts.some(p => p === '..' || p === '.')) {
        setStatus(t('invalidPath'), true);
        return;
      }
      goTo(share, parts.join('/'));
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
    plus: [['path', 'M5 12h14M12 5v14']],
    new: [['circle', 12, 12, 9.5], ['path', 'M7 12h10M12 7v10']],
    pin: [['path', 'M13 3l8 8-3 1-4 4-1 4-9-9 4-1 4-4zM8 16l-5 5']],
    network: [['rect', 2, 4, 20, 13, 1.5], ['path', 'M12 17v3M7 20h10']],
    arrowRight: [['path', 'M5 12h14M13 6l6 6-6 6']],
    folder: [], // Layered fills in svgIcon.
    file: [['path', 'M14 3H7a2 2 0 0 0-2 2v14a2 2 0 0 0 2 2h10a2 2 0 0 0 2-2V8z'], ['path', 'M14 3v5h5']],
    text: [['path', 'M14 3H7a2 2 0 0 0-2 2v14a2 2 0 0 0 2 2h10a2 2 0 0 0 2-2V8z'], ['path', 'M14 3v5h5'], ['path', 'M9 13h6'], ['path', 'M9 17h4']],
    sheet: [['rect', 3, 3, 18, 18, 2], ['path', 'M3 9h18M3 15h18M10 3v18']],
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
    details: [['rect', 3, 4, 18, 16, 2], ['path', 'M13 4v16m3-11h2m-2 4h2']],
    jobs: [['path', 'M3 12a9 9 0 1 1 2.6 6.4M3 7v5h5m4-5v5l3 2']],
    search: [['circle', 11, 11, 7], ['path', 'M20.5 20.5L16.8 16.8']],
    refresh: [['path', 'M21 12a9 9 0 1 1-2.6-6.3'], ['path', 'M21 3v6h-6']],
    chevR: [['path', 'M9 5l7 7-7 7']],
    chevD: [['path', 'M5 9l7 7 7-7']],
    arrowLeft: [['path', 'M19 12H5'], ['path', 'M11 6l-6 6 6 6']],
    arrowUp: [['path', 'M12 19V5'], ['path', 'M6 11l6-6 6 6']],
    person: [['circle', 12, 8.5, 3.8], ['path', 'M4.5 20a7.5 7.5 0 0 1 15 0']],
    copy: [['rect', 8, 8, 13, 13, 2], ['path', 'M16 8V5a2 2 0 0 0-2-2H5a2 2 0 0 0-2 2v9a2 2 0 0 0 2 2h3']],
    cut: [['circle', 6, 6, 3], ['circle', 6, 18, 3], ['path', 'M8 8l13 13M8 16L21 3']],
    paste: [['rect', 8, 3, 8, 4, 1], ['path', 'M8 5H5v16h14V5h-3M8 11h8m-8 4h8']],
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
    if (!Object.hasOwn(ICONS, name)) name = 'file';
    const spec = ICONS[name];
    let inner = '';
    spec.forEach((part) => { inner += iconMarkup(part); });
    if (name === 'folder') {
      inner = '<path fill="#e69b25" stroke="none" d="M1 5a2 2 0 0 1 2-2h6l2 2h10a2 2 0 0 1 2 2v11H1z"/>' +
        '<rect fill="#fff3cd" stroke="none" x="2" y="6" width="20" height="10" rx="1"/>' +
        '<path fill="#ffcc47" stroke="none" d="M1 9h9l2-2h11v12a2 2 0 0 1-2 2H3a2 2 0 0 1-2-2z"/>' +
        '<path stroke="none" fill="#ffb932" d="M1 15h22v4q0 2-2 2H3q-2 0-2-2z"/>';
    }
    if (name === 'pdf') {
      inner += '<text x="12" y="16.8" text-anchor="middle" font-size="5.2" font-weight="700" fill="currentColor" stroke="none">PDF</text>';
    }
    const markup =
      '<svg width="' + (size || 18) + '" height="' + (size || 18) + '" viewBox="0 0 24 24" fill="none"' +
      ' stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round"' +
      ' aria-hidden="true" focusable="false" class="icon-svg' +
      ' icon-' + name + '">' + inner + '</svg>';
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
    pdf: 'pdf', doc: 'text', docx: 'text', odt: 'text',
    xls: 'sheet', xlsx: 'sheet', ods: 'sheet',
    zip: 'archive', rar: 'archive', '7z': 'archive', tar: 'archive', gz: 'archive',
    mp4: 'video', mkv: 'video', webm: 'video', mov: 'video', avi: 'video',
    mp3: 'audio', wav: 'audio', flac: 'audio', ogg: 'audio', m4a: 'audio',
    exe: 'app', msi: 'app', dmg: 'app'
  };

  function fileIconName(entry) {
    if (entry.is_dir) return 'folder';
    const ext = extOf(entry.name || entry.original_path || '');
    return Object.hasOwn(EXT_ICONS, ext) ? EXT_ICONS[ext] : 'file';
  }

  function fileType(entry) {
    if (entry.is_dir) return t('folder');
    const ext = extOf(entry.name || entry.original_path || '');
    return ext ? t('fileType', { ext: ext.toUpperCase() }) : t('file');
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
      r = typeof a.mtime === 'number' && typeof b.mtime === 'number'
        ? a.mtime - b.mtime
        : entryDateOf(a, getDate).localeCompare(entryDateOf(b, getDate));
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
    if (typeof entry.mtime === 'number' && entry.mtime > 0) {
      return new Date(entry.mtime * 1000).toLocaleString(undefined, {
        day: '2-digit', month: '2-digit', year: 'numeric', hour: '2-digit', minute: '2-digit'
      });
    }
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
    if (viewMode === 'files' && count) {
      const selection = getSelectedEntries();
      if (selection.every(item => !item.is_dir && typeof item.size === 'number')) {
        text += ' · ' + formatSize(selection.reduce((sum, item) => sum + item.size, 0));
      }
    }
    statusCountEl.textContent = current.share ? text : '';
  }

  function applyEntrySelection() {
    // Keep the nodes (and focus) intact across clicks so dblclick can fire.
    const cutNames = new Set(clipboard.mode === 'cut' ? clipboard.entries
      .filter(item => item.share === current.share && item.path === joinPath(current.path, item.name))
      .map(item => item.name) : []);
    filesWrap.querySelectorAll('[data-entry-name]').forEach((node) => {
      const selected = selectedNames.has(node.dataset.entryName);
      node.classList.toggle('selected', selected);
      node.classList.toggle('cut-dim', cutNames.has(node.dataset.entryName));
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
    if (busy) return;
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
    const focusedName = document.activeElement.closest('[data-entry-name]')?.dataset.entryName;
    const editor = filesWrap.querySelector('.rename-editor');
    entriesBody.textContent = '';
    iconsGrid.textContent = '';
    const list = visibleEntries();
    const details = viewKind === 'details';
    if (!current.share || !list.length) {
      const message = !current.share ? t('noShareSelected') :
        searchText ? t('noResults', { q: searchInput.value.trim() }) : t('emptyFolder');
      if (details) emptyRow(entriesBody, message, 4);
      else {
        const note = document.createElement('p');
        note.className = 'grid-empty';
        note.textContent = message;
        iconsGrid.append(note);
      }
    } else {
      const basePath = current.path;
      for (const entry of list) {
        const isDir = !!entry.is_dir;
        const entryPath = joinPath(basePath, entry.name);
        const node = document.createElement(details ? 'tr' : 'button');
        node.dataset.entryName = node.title = entry.name;
        node.draggable = true;
        const name = document.createElement('span');
        name.textContent = entry.name;
        if (details) {
          if (isDir) node.classList.add('row-dir');
          node.tabIndex = 0;
          const nameTd = document.createElement('td');
          nameTd.className = 'entry-name-cell';
          nameTd.append(iconSpan(fileIconName(entry), 18), name);
          const dateTd = document.createElement('td');
          dateTd.textContent = fileDate(entry) || '—';
          const typeTd = document.createElement('td');
          typeTd.textContent = fileType(entry);
          const sizeTd = document.createElement('td');
          sizeTd.className = 'num';
          sizeTd.textContent = isDir ? '' : formatSize(entry.size);
          node.append(nameTd, dateTd, typeTd, sizeTd);
        } else {
          node.type = 'button';
          node.className = 'item-card';
          name.className = 'item-name';
          node.append(iconSpan(fileIconName(entry), 64), name);
          node.setAttribute('aria-label', isDir ? t('openFolder', { name: entry.name }) : t('downloadNamed', { name: entry.name }));
        }
        node.addEventListener('click', (e) => {
          if (e.shiftKey) e.preventDefault();
          selectEntry(entry, e);
        });
        node.addEventListener('contextmenu', (e) => { openEntryMenu(e, entry, entryPath); });
        node.addEventListener('dblclick', () => { openEntry(entry, entryPath); });
        node.addEventListener('keydown', (e) => {
          if (e.key === 'Enter') { e.preventDefault(); openEntry(entry, entryPath); }
          else if (details && e.key === ' ') { e.preventDefault(); selectEntry(entry); }
        });
        (details ? entriesBody : iconsGrid).append(node);
      }
    }
    applyEntrySelection();
    if (editor) {
      const row = editor.hasAttribute('data-create') ? folderDraft() : entryNode(editor.dataset.original);
      if (row) positionEditor(editor, row);
      else {
        editor.blur();
        setStatus(t('error404'), true);
      }
    } else if (focusedName) {
      (entryNode(focusedName) || entryNodes()[0])?.focus({ preventScroll: true });
    }
  }

  /* ── Listing & download ── */
  async function listEntries(share, path) {
    const data = await fetchJson('/api/list?' + new URLSearchParams({ share, path }));
    return Array.isArray(data?.entries) ? data.entries.filter(e => e && typeof e.name === 'string') : [];
  }

  async function loadList(previous) {
    prefix = '';
    selectedName = '';
    selectedNames.clear();
    if (!current.share) {
      cachedEntries = [];
      renderEntries();
      return;
    }
    const gen = sessionGen;
    const key = branchKey(current.share, current.path);
    const branch = expanded.get(key);
    setBusy(true);
    setStatus(t('loading'));
    try {
      const entries = await listEntries(current.share, current.path);
      if (gen !== sessionGen) return;
      cachedEntries = entries;
      if (previous?.share === current.share && previous.path) {
        const child = locationName(previous);
        if (previous.path === joinPath(current.path, child) &&
            entries.some(item => item.name === child && item.is_dir)) {
          selectedNames.add(child);
          selectedName = child;
        }
      }
      if (expanded.get(key) === branch) branchContents(current.share, current.path, entries);
      setStatus(t('ready'));
      renderEntries();
      if (selectedName) {
        const child = entryNode(selectedName);
        child?.scrollIntoView({ block: 'nearest' });
        if (!sharesList.contains(document.activeElement)) child?.focus({ preventScroll: true });
      } else if (previous && document.activeElement === document.body) {
        // Opening a folder removed the focused row. Accept typing immediately.
        filesWrap.focus({ preventScroll: true });
      }
    } catch (err) {
      if (gen !== sessionGen || (err && err.stale)) return;
      cachedEntries = [];
      if (expanded.get(key) === branch) {
        collapseBranch(current.share, current.path);
        renderFolderTree();
      }
      renderEntries();
      if (err.status === 401) expireSession(err.message);
      else setStatus(err.message, true);
    } finally {
      if (gen === sessionGen) setBusy(false);
    }
  }

  async function goTo(share, path, options) {
    if (busy) return;
    const previous = current;
    showFilesView();
    navigateTo(share, path, options);
    renderShares();
    renderLocation();
    await loadList(previous);
  }

  function downloadEntry(entry, entryPath) {
    if (busy || !token) return;
    // A native POST download streams to the browser's download manager.
    const form = document.createElement('form');
    form.method = 'POST';
    form.action = '/api/download';
    form.target = '_blank';
    form.rel = 'noopener';
    for (const [name, value] of Object.entries({ token, share: current.share, path: entryPath })) {
      const field = document.createElement('input');
      field.type = 'hidden';
      field.name = name;
      field.value = value;
      form.appendChild(field);
    }
    document.body.appendChild(form);
    form.submit();
    form.remove();
    setStatus(t('downloadRequested', { name: entry.name }));
  }

  /* ── File actions & trash (pass 2) ──
     File action POSTs are JSON via postJson (Bearer added by fetchJson); 401 ->
     expireSession via handleApiError, 409 -> localized copy in fetchJson. */
  const MAX_UPLOAD = 512 * 1024 * 1024;

  async function runPost(url, body) {
    const gen = sessionGen;
    setBusy(true);
    setStatus(t('loading'));
    try {
      const result = await postJson(url, body);
      if (gen !== sessionGen) return false;
      setBusy(false);
      if (url === '/api/delete') {
        if (result?.job_id) pendingDeletes.set(result.job_id, body);
        else updateLocations(body.share, body.path, null, body.is_dir);
      }
      if (result?.job_id) openJobsPanel();
      return true;
    } catch (err) {
      if (gen !== sessionGen || (err && err.stale)) return false;
      setBusy(false);
      handleApiError(err);
      return false;
    }
  }

  function uploadFiles(fileList, destShare, destPath) {
    return uploadItems(Array.from(fileList || [], (file) => ({ file, rel: '' })), destShare, destPath);
  }

  async function uploadItems(items, destShare = current.share, destPath = current.path, { dirs = [], failures = 0 } = {}) {
    if (busy || !token || !destShare || viewMode !== 'files') return;
    if (!items.length && !dirs.length && !failures) return;
    const gen = sessionGen;
    const validSegment = (name) => name && name !== '.' && name !== '..' && !/[/\\\x00-\x1f\x7f-\x9f]/.test(name);
    const mkdirs = new Set();
    const addDirs = (parts) => {
      for (let i = 1; i <= parts.length; i++) mkdirs.add(parts.slice(0, i).join('/'));
    };
    const files = [];
    let failCount = failures;
    for (const { file, rel } of items) {
      const parts = rel ? rel.split('/') : [file.name];
      if (!parts.every(validSegment) || file.size > MAX_UPLOAD) {
        failCount++;
        continue;
      }
      const name = parts.pop();
      addDirs(parts);
      files.push({ file, name, dir: parts.join('/') });
    }
    const fileDirs = new Set(mkdirs);
    for (const dir of dirs) {
      const parts = dir.split('/');
      if (parts.every(validSegment)) addDirs(parts);
      else failCount++;
    }
    setBusy(true);
    const failedDirs = new Set();
    const changedParents = new Set();
    let madeDirs = 0;
    for (const dir of mkdirs) {
      const parent = dir.slice(0, Math.max(0, dir.lastIndexOf('/')));
      if (failedDirs.has(parent)) {
        failedDirs.add(dir);
        if (!fileDirs.has(dir)) failCount++;
        continue;
      }
      try {
        await postJson('/api/mkdir', { share: destShare, path: joinPath(destPath, dir) });
        changedParents.add(parentDir(joinPath(destPath, dir)));
        madeDirs++;
      } catch (err) {
        if (gen !== sessionGen || err?.stale) return;
        if (err?.status === 409) continue;
        handleApiError(err);
        if (gen !== sessionGen) return;
        failedDirs.add(dir);
        if (!fileDirs.has(dir)) failCount++;
      }
    }
    for (const parent of changedParents) refreshBranches(destShare, parent);
    let okCount = 0;
    let lastName = '';
    for (const { file, name, dir } of files) {
      if (gen !== sessionGen) return;
      if (failedDirs.has(dir)) {
        failCount++;
        continue;
      }
      const qs =
        '?share=' + encodeURIComponent(destShare) +
        '&path=' + encodeURIComponent(dir ? joinPath(destPath, dir) : destPath) +
        '&name=' + encodeURIComponent(name);
      setStatus(t('uploading', { name }));
      try {
        // Raw File body: the browser sets Content-Length automatically.
        // Never logs the token or any credential.
        await fetchJson('/api/upload' + qs, { method: 'POST', body: file });
        okCount++;
        lastName = name;
      } catch (err) {
        if (gen !== sessionGen || (err && err.stale)) return;
        failCount++;
        handleApiError(err);
      }
    }
    if (gen !== sessionGen) return;
    setBusy(false);
    if ((okCount || madeDirs) && viewMode === 'files' && destShare === current.share && destPath === current.path) {
      await loadList();
    }
    if (token && gen === sessionGen) {
      setStatus(failCount ? t('uploadPartial', { ok: okCount, fail: failCount }) :
        okCount === 1 ? t('uploaded', { name: lastName }) :
        t('uploadedMany', { count: okCount }), !okCount && !!failCount);
    }
  }

  async function uploadFile() {
    await uploadFiles(uploadInput.files);
    uploadInput.value = '';
  }

  // The draft is deliberately outside cachedEntries and selection/drag targets.
  function folderDraft() {
    const details = viewKind === 'details';
    const node = document.createElement(details ? 'tr' : 'div');
    node.className = 'folder-draft selected' + (details ? '' : ' item-card');
    const cell = details ? node.insertCell() : node;
    if (details) {
      cell.className = 'entry-name-cell';
      cell.colSpan = 4;
    }
    const label = document.createElement('span');
    if (!details) label.className = 'item-name';
    label.textContent = t('newFolder');
    cell.append(iconSpan('folder', details ? 18 : 64), label);
    (details ? entriesBody : iconsGrid).prepend(node);
    return node;
  }

  function createFolder() {
    if (busy || !current.share || viewMode !== 'files') return;
    const names = new Set(cachedEntries.map(item => item.name.toUpperCase()));
    const base = t('newFolder');
    let name = base;
    for (let i = 2; names.has(name.toUpperCase()); ++i) name = base + ' (' + i + ')';
    editName({ name, is_dir: true }, null, current.path, current.share);
  }

  function entryNodes() {
    return (viewKind === 'details' ? entriesBody : iconsGrid).querySelectorAll('[data-entry-name]');
  }

  function entryNode(name) {
    return Array.from(entryNodes()).find(node => node.dataset.entryName === name);
  }

  function parentDir(path) {
    return path.slice(0, Math.max(0, path.lastIndexOf('/')));
  }

  // A move changes the path of a whole subtree. A delete removes links and
  // sends open tabs to the surviving parent instead of leaving a broken path.
  function updateLocations(share, from, to, directory) {
    const within = (path, root) => path === root || (directory && path.startsWith(root + '/'));
    const matches = item => item.share === share && within(item.path, from);
    // Without a server-confirmed canonical path, a differently cased alias
    // may denote either the same object or a distinct case-sensitive name.
    const ambiguous = item => !matches(item) && item.share.toUpperCase() === share.toUpperCase() &&
      within(item.path.toUpperCase(), from.toUpperCase());
    const removeMatches = items => {
      for (let i = items.length - 1; i >= 0; --i) {
        if (ambiguous(items[i]) || (to === null && matches(items[i]))) items.splice(i, 1);
      }
    };
    removeMatches(clipboard.entries);
    if (!clipboard.entries.length) clearClipboard();
    else if (to !== null) {
      for (const item of clipboard.entries) {
        if (!matches(item)) continue;
        item.path = to + item.path.slice(from.length);
        item.name = locationName(item);
      }
    }
    if (!directory) return;
    // Invalidate affected branches before old responses can populate them.
    for (const branch of expanded.values()) {
      if (matches(branch) || ambiguous(branch)) collapseBranch(branch.share, branch.path);
    }
    refreshBranches(share, parentDir(from));
    if (to !== null && parentDir(from) !== parentDir(to)) refreshBranches(share, parentDir(to));
    const lists = [pins, jsHistory, forwardStack];
    for (const tab of tabs) {
      if (tab !== activeTab) lists.push(tab.history, tab.forward);
    }
    const locations = new Set(tabs.map(tab => tab.location));
    const changingFolder = matches(current) || ambiguous(current);
    if (changingFolder) filesWrap.querySelector('.rename-editor')?.blur();
    for (const items of lists) {
      if (!items) continue;
      removeMatches(items);
      if (to !== null) for (const item of items) locations.add(item);
    }
    // Duplicate tabs and their histories can share location objects.
    for (const item of locations) {
      if (ambiguous(item)) item.path = '';
      else if (matches(item)) item.path = to === null ? parentDir(from) :
        to + item.path.slice(from.length);
    }
    restoreNavigation();
    renderShares();
    if (changingFolder) renderLocation();
    else renderTabs();
  }

  function validWindowsName(name) {
    return name.length > 0 && new TextEncoder().encode(name).length <= 255 &&
      !/[\\/:*?"<>|\x00-\x1f\x7f-\x9f]/.test(name) && !/[. ]$/.test(name) &&
      !/^(con|prn|aux|nul|com[1-9¹²³]|lpt[1-9¹²³]) *(?:\.|$)/i.test(name) &&
      !/^\.smbwebclient-(trash$|tmp-|copy-)/i.test(name);
  }

  function positionEditor(editor, node) {
    const label = node.querySelector('.entry-name-cell span:last-child, .item-name');
    node.scrollIntoView({ block: 'nearest', inline: 'nearest' });
    // Place the editor beside the scroll surface, outside the draggable row/button.
    const bounds = filesWrap.getBoundingClientRect();
    const rect = label.getBoundingClientRect();
    const card = node.matches('.item-card') && node.getBoundingClientRect();
    const width = Math.min(bounds.width, card ? card.width : Math.max(180, rect.width + 28));
    const left = card ? card.left : rect.left - 4;
    node.classList.add('editing-name');
    editor.style.width = width + 'px';
    editor.style.left = Math.max(0, Math.min(left - bounds.left, bounds.width - width)) + 'px';
    editor.style.top = Math.max(0, Math.min(rect.top - bounds.top - 4, bounds.height - 32)) + 'px';
  }

  function editName(entry, entryPath, basePath, share) {
    if (busy || viewMode !== 'files') return;
    const creating = entryPath === null;
    const previousName = selectedName;
    if (creating) {
      selectedNames.clear();
      selectedName = '';
      applyEntrySelection();
    }
    const node = creating ? folderDraft() : entryNode(entry.name);
    if (!node) return;
    const gen = sessionGen;
    const editor = document.createElement('input');
    editor.type = 'text';
    editor.className = 'rename-editor';
    editor.value = entry.name;
    editor.setAttribute('aria-label', creating ? t('newFolder') : t('renameNamed', { name: entry.name }));
    if (creating) editor.dataset.create = '';
    editor.dataset.original = entry.name;
    positionEditor(editor, node);
    filesWrap.append(editor);
    editor.focus();
    const dot = entry.name.lastIndexOf('.');
    editor.setSelectionRange(0, !entry.is_dir && dot > 0 ? dot : entry.name.length);
    editor.addEventListener('input', () => editor.setCustomValidity(''));
    editor.addEventListener('blur', () => {
      editor.remove();
      if (creating) filesWrap.querySelector('.folder-draft')?.remove();
      else entryNode(entry.name)?.classList.remove('editing-name');
    });
    editor.addEventListener('keydown', async (e) => {
      if (e.isComposing || !['Escape', 'Enter'].includes(e.key)) return;
      e.preventDefault();
      e.stopPropagation();
      if (editor.readOnly) return;
      const seg = editor.value;
      if (e.key === 'Escape' || (!creating && seg === entry.name)) {
        editor.blur();
        entryNode(creating ? previousName : entry.name)?.focus();
        return;
      }
      if (busy || !editor.isConnected) return;
      if (!validWindowsName(seg)) {
        editor.setCustomValidity(t('invalidName'));
        editor.reportValidity();
        return;
      }
      const to = joinPath(basePath, seg);
      editor.readOnly = true;
      const ok = creating
        ? await runPost('/api/mkdir', { share, path: to })
        : await runPost('/api/rename', { share, from: entryPath, to });
      if (gen !== sessionGen) return;
      if (!ok) {
        if (!editor.isConnected) return;
        editor.readOnly = false;
        editor.setCustomValidity(statusEl.textContent);
        editor.reportValidity();
        return;
      }
      editor.blur();
      if (creating) {
        searchInput.value = searchText = '';
        refreshBranches(share, basePath);
      } else {
        updateLocations(share, entryPath, to, entry.is_dir);
      }
      await loadList();
      if (gen !== sessionGen) return;
      const saved = entryNode(seg);
      saved?.focus();
      saved?.click();
    });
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
        if (!await runPost('/api/delete', { share, path: joinPath(path, item.name), is_dir: item.is_dir })) {
          if (gen !== sessionGen) return;
          error ||= statusEl.textContent;
        }
      }
      await loadList();
      if (error && gen === sessionGen) setStatus(error, true);
      return;
    }
    if (!window.confirm(t('deleteConfirm', { name: entry.name }))) return;
    if (await runPost('/api/delete', { share, path: joinPath(path, entry.name), is_dir: entry.is_dir })) {
      await loadList();
    }
  }

  /* Trash view: JS state per share, no WASM navigation involved. Sidecar
     fields are untrusted input: textContent only, like entry names. */
  function showFilesView() {
    iconsGrid.scrollTop = detailsWrap.scrollTop = 0;
    viewMode = 'files';
    trashView.hidden = true;
    filesWrap.hidden = false;
    searchInput.value = '';
    searchText = '';
    syncViewChrome();
    syncActionButtons();
    renderDetails();
  }

  async function openTrash(restoreQuery = false) {
    if (busy || !current.share) return;
    viewMode = 'trash';
    trashShare = current.share;
    trashShareName.textContent = trashShare;
    if (!restoreQuery) {
      searchInput.value = '';
      searchText = '';
    }
    renderShares();
    renderLocation();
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
        typeTd.textContent = fileType(entry);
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
    detailsPane.hidden = true;
    if (!detailsPaneOpen) return;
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
      detailRow(list, t('type'), fileType(entry));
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
      const entries = getSelectedEntries();
      const [entry] = entries;
      if (!entry) return;
      if (entries.length > 1) {
        const title = document.createElement('h3');
        title.className = 'details-name';
        title.textContent = t('manySelected', { count: entries.length });
        const list = document.createElement('dl');
        list.className = 'details-list';
        const total = entries.reduce((sum, item) => sum + (item.is_dir ? 0 : item.size || 0), 0);
        detailRow(list, t('size'), formatSize(total));
        detailsPane.append(title, list);
        detailsPane.hidden = false;
        return;
      }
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
      detailRow(list, t('type'), fileType(entry));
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
      actions.appendChild(detailsAction(t('rename'), 'pencil', () => { editName(entry, entryPath, basePath, share); }));
      actions.appendChild(detailsAction(t('delete'), 'trash', deleteEntry, true));
      detailsPane.appendChild(actions);
    }
    detailsPane.hidden = false;
  }

  async function restoreEntry(entry, share) {
    if (busy || entry.incomplete) return;
    if (!window.confirm(t('restoreConfirm', { name: entry.original_path }))) return;
    if (await runPost('/api/trash/restore', { share, id: entry.id, is_dir: entry.is_dir, original_path: entry.original_path })) {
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

  function selectionSnapshot() {
    return getSelectedEntries().map(({ name, is_dir }) => ({
      share: current.share, path: joinPath(current.path, name), name, is_dir
    }));
  }

  function clearClipboard() {
    Object.assign(clipboard, { mode: null, share: '', entries: [] });
    syncActionButtons();
  }

  function rememberSelection(mode) {
    if (busy || viewMode !== 'files') return;
    const entries = selectionSnapshot();
    if (!entries.length) return;
    Object.assign(clipboard, { mode, share: current.share, entries });
    applyEntrySelection();
  }

  async function pasteSelection(destShare = current.share, destPath = current.path) {
    if (busy || viewMode !== 'files' || !current.share || !clipboard.mode) return;
    const copyOnly = clipboard.mode === 'copy';
    const entries = clipboard.entries;
    const completed = await moveEntries(entries, destShare, destPath, copyOnly);
    if (copyOnly || clipboard.entries !== entries || !completed.size) return;
    clipboard.entries = entries.filter((entry) => !completed.has(entry));
    if (!clipboard.entries.length) clearClipboard();
    applyEntrySelection();
  }

  async function waitForCopy(id, gen) {
    if (typeof id !== 'string' || !id) return false;
    const controller = new AbortController();
    const deadline = setTimeout(() => controller.abort(), 120000);
    try {
      while (gen === sessionGen && !controller.signal.aborted) {
        const data = await fetchJson('/api/jobs', { signal: controller.signal });
        const job = data.jobs.find((item) => item?.id === id);
        if (job?.state === 'done') return !controller.signal.aborted;
        if (job?.state === 'error' || job?.state === 'cancelled') return false;
        await new Promise((resolve) => setTimeout(resolve, 500));
      }
      return false;
    } finally {
      clearTimeout(deadline);
    }
  }

  function normalizedPath(path) {
    return path.replace(/[\\/]+/g, '/').replace(/^\/+|\/+$/g, '').toLowerCase();
  }

  function uniqueCopyName(entry, names) {
    const dot = entry.is_dir || entry.name.endsWith('.') ? -1 : entry.name.lastIndexOf('.');
    let ext = dot > 0 ? entry.name.slice(dot) : '';
    let stem = dot > 0 ? entry.name.slice(0, dot) : entry.name;
    for (let i = 1; i <= names.size + 1; i++) {
      const suffix = ' - ' + t('copySuffix') + (i > 1 ? ' (' + i + ')' : '');
      while (new TextEncoder().encode(stem + suffix + ext).length > 255) {
        if (stem) stem = [...stem].slice(0, -1).join('');
        else ext = [...ext].slice(0, -1).join('');
      }
      const name = stem + suffix + ext.replace(/[. ]+$/, '');
      if (!validWindowsName(name)) throw new Error(t('invalidName'));
      if (!names.has(name.toUpperCase())) {
        names.add(name.toUpperCase());
        return name;
      }
    }
    throw new Error(t('conflict'));
  }

  async function moveEntries(entries, destShare, destPath, copyOnly) {
    const completed = new Set();
    if (busy || !token || !destShare || !entries.length) return completed;
    const gen = sessionGen;
    const destination = normalizedPath(destPath);
    let usedNames;
    const acted = [];
    let movedCount = 0;
    let copiedCount = 0;
    let copiedDirectory = false;
    let skipped = 0;
    let fail = 0;
    setBusy(true);
    try {
      for (const entry of [...entries]) {
        if (gen !== sessionGen) return completed;
        const sameShare = entry.share.toLowerCase() === destShare.toLowerCase();
        const source = normalizedPath(entry.path);
        const parent = parentDir(source);
        if (sameShare && ((!copyOnly && parent === destination) ||
            (entry.is_dir && (destination === source || destination.startsWith(source + '/'))))) {
          skipped++;
          continue;
        }
        acted.push({ ...entry });
        try {
          let name = entry.name;
          if (sameShare && copyOnly && parent === destination) {
            usedNames ??= new Set((await listEntries(destShare, destPath)).map(item => item.name.toUpperCase()));
            name = uniqueCopyName(entry, usedNames);
          }
          if (gen !== sessionGen) return completed;
          const to = joinPath(destPath, name);
          if (sameShare && !copyOnly) {
            const from = entry.path;
            await postJson('/api/rename', { share: entry.share, from, to });
            if (gen !== sessionGen) return completed;
            updateLocations(entry.share, from, to, entry.is_dir);
            movedCount++;
          } else {
            const result = await postJson('/api/copy', {
              from_share: entry.share, from_path: entry.path, to_share: destShare, to_path: to
            });
            if (!await waitForCopy(result.job_id, gen)) { fail++; continue; }
            if (gen !== sessionGen) return completed;
            copiedDirectory ||= entry.is_dir;
            copiedCount++;
          }
          completed.add(entry);
        } catch (err) {
          if (gen !== sessionGen || err?.stale) return completed;
          if (err?.status === 401) {
            handleApiError(err);
            return completed;
          }
          fail++;
        }
      }
    } finally {
      if (gen === sessionGen) setBusy(false);
    }
    if (gen !== sessionGen) return completed;
    if (copiedDirectory) refreshBranches(destShare, destPath);
    if (viewMode === 'files' && current.share) {
      const currentPath = normalizedPath(current.path);
      const currentShare = current.share.toLowerCase();
      if ((destShare.toLowerCase() === currentShare && destination === currentPath) ||
          acted.some((entry) => entry.share.toLowerCase() === currentShare &&
            parentDir(normalizedPath(entry.path)) === currentPath)) {
        await loadList();
      }
    }
    if (gen === sessionGen) {
      const ok = completed.size;
      const path = destShare + ':/' + destPath.replace(/^\/+/, '');
      const parts = [];
      if (fail) parts.push(t('movePartial', { ok, fail }));
      else {
        if (movedCount) parts.push(t(movedCount === 1 ? 'movedOne' : 'movedSummary', { count: movedCount, path }));
        if (copiedCount) parts.push(t(copiedCount === 1 ? 'copiedOne' : 'copiedSummary', { count: copiedCount, path }));
      }
      if (skipped) parts.push(t('jobSkipped', { count: skipped }));
      setStatus(parts.join(' · '), !ok && !!fail);
    }
    return completed;
  }

  function copyJoin(dir, name) {
    const d = String(dir || '').replace(/^\/+|\/+$/g, '');
    const n = String(name || '').replace(/^\/+/, '');
    return d ? d + '/' + n : n;
  }

  function openCopyPicker() {
    const entry = getSelectedEntry();
    if (!entry || busy || viewMode !== 'files' || !current.share) return;
    copySource = { name: entry.name, is_dir: entry.is_dir, share: current.share, path: joinPath(current.path, entry.name) };
    copyFromEl.textContent = copySource.share + ' · ' + copySource.path;
    copyErrorEl.hidden = true;
    copyErrorEl.textContent = '';
    copyToShareEl.textContent = '';
    shares.forEach((s) => {
      const opt = document.createElement('option');
      opt.value = s.name;
      opt.textContent = s.name;
      copyToShareEl.appendChild(opt);
    });
    copyToShareEl.value = shares.find(s => s.name !== current.share)?.name || current.share;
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
    const shouldPoll = !!token && (jobsOpen || hasActiveJobs() || jobsRefreshPending || pendingDeletes.size);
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
        (job.kind === 'restore_dir' ? t('trash') : String(job.from_share || '') + '/' + String(job.from_path || '')) +
        ' → ' +
        (job.kind === 'trash_dir' ? t('trash') : String(job.to_share || '') + '/' + String(job.to_path || ''));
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
    const observedDeletes = [...pendingDeletes.keys()];
    try {
      const data = await fetchJson('/api/jobs');
      if (gen !== sessionGen) return;
      const previous = new Map(jobs.map((job) => [job.id, job.state]));
      jobs =
        data && Array.isArray(data.jobs)
          ? data.jobs.filter((j) => j && typeof j.id === 'string' && typeof j.state === 'string')
          : [];
      renderJobs();
      updateJobsBadge();
      for (const job of jobs) {
        if (JOB_ACTIVE.includes(job.state) || previous.get(job.id) === job.state) continue;
        if (['trash_dir', 'restore_dir'].includes(job.kind)) jobsRefreshPending = true;
        if (['file', 'dir', 'restore_dir'].includes(job.kind) && typeof job.to_share === 'string' &&
            typeof job.to_path === 'string') {
          const path = parentDir(job.to_path);
          if (job.kind !== 'file') refreshBranches(job.to_share, path);
          if (current.share.toUpperCase() === job.to_share.toUpperCase() &&
              current.path.toUpperCase() === path.toUpperCase()) jobsRefreshPending = true;
        }
      }
      // Only process IDs pending when the request started. An evicted job
      // has an unknown outcome: discard potentially stale path references.
      if (!busy && Array.isArray(data?.jobs)) {
        for (const id of observedDeletes) {
          const deleted = pendingDeletes.get(id);
          const job = jobs.find(job => job.id === id);
          if (!deleted || (job && JOB_ACTIVE.includes(job.state))) continue;
          pendingDeletes.delete(id);
          if (!job || job.state === 'done') updateLocations(deleted.share, deleted.path, null, true);
          jobsRefreshPending = true;
        }
      }
      if (jobsRefreshPending && !busy) {
        jobsRefreshPending = false;
        if (viewMode === 'trash') await loadTrash();
        else if (viewMode === 'files') await loadList();
      }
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
    const source = copySource;
    const destShare = copyToShareEl.value;
    const destDir = copyToDirEl.value;
    let toPath = copyJoin(destDir, name);
    const gen = sessionGen;
    copySubmitBtn.disabled = true;
    try {
      if (source.share.toLowerCase() === destShare.toLowerCase() &&
          normalizedPath(source.path) === normalizedPath(toPath)) {
        const names = new Set((await listEntries(destShare, destDir)).map(item => item.name.toUpperCase()));
        toPath = copyJoin(destDir, uniqueCopyName(source, names));
      }
      if (gen !== sessionGen || copySource !== source || !copyDialog.open) return;
      await postJson('/api/copy', {
        from_share: source.share,
        from_path: source.path,
        to_share: destShare,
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
  btnCut.addEventListener('click', () => { rememberSelection('cut'); });
  copyBtn.addEventListener('click', () => { rememberSelection('copy'); });
  btnPaste.addEventListener('click', () => pasteSelection());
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
  $('btn-upload-dir-menu').addEventListener('click', () => { dirInput.click(); });
  dirInput.addEventListener('change', () => {
    const items = Array.from(dirInput.files, (file) => ({ file, rel: file.webkitRelativePath || file.name }));
    dirInput.value = '';
    uploadItems(items);
  });
  $('btn-upload').addEventListener('click', () => { uploadInput.click(); });

  /* OS files retain the window-wide upload fallback; entry drags need a target. */
  const dropOverlay = document.createElement('div');
  dropOverlay.id = 'drop-overlay';
  dropOverlay.className = 'drop-overlay';
  dropOverlay.hidden = true;
  document.body.appendChild(dropOverlay);
  let dragDepth = 0;
  let draggedEntries = null;
  let highlightedDrop = null;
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
  function highlightDrop(node) {
    if (node === highlightedDrop) return;
    highlightedDrop?.classList.remove('drop-target');
    highlightedDrop = node;
    node?.classList.add('drop-target');
  }

  function clearDrop() {
    draggedEntries = null;
    dragDepth = 0;
    highlightDrop(null);
    showDrop(false);
  }

  function resolveDropTarget(e) {
    if (viewMode !== 'files') return null;
    const node = e.target.closest('[data-entry-name]');
    if (node) {
      const entry = cachedEntries.find((item) => item.name === node.dataset.entryName);
      if (entry?.is_dir) return { node, share: current.share, path: joinPath(current.path, entry.name) };
    }
    const crumb = e.target.closest('.folder-row')?.querySelector('.nav-item') ||
      e.target.closest('[data-drop-share][data-drop-path]');
    if (crumb) return { node: crumb, share: crumb.dataset.dropShare, path: crumb.dataset.dropPath };
    const address = e.target.closest('.address-bar');
    if (address && current.share) return { node: address, ...current };
    return null;
  }

  filesWrap.addEventListener('dragstart', (e) => {
    const node = e.target.closest('[data-entry-name]');
    const entry = node && cachedEntries.find((item) => item.name === node.dataset.entryName);
    if (!entry || !e.dataTransfer) return;
    if (busy || viewMode !== 'files') { e.preventDefault(); return; }
    if (!selectedNames.has(entry.name)) selectEntry(entry);
    draggedEntries = selectionSnapshot();
    e.dataTransfer.setData('text/plain', draggedEntries.map((item) => item.name).join('\n'));
    e.dataTransfer.effectAllowed = 'copyMove';
    const ghost = document.createElement('div');
    ghost.className = 'drag-ghost';
    ghost.setAttribute('aria-hidden', 'true');
    ghost.style.left = Math.max(0, e.clientX - 12) + 'px';
    ghost.style.top = Math.max(0, e.clientY - 12) + 'px';
    ghost.append(iconSpan(fileIconName(entry), 20), document.createTextNode(entry.name));
    if (draggedEntries.length > 1) {
      const badge = document.createElement('span');
      badge.className = 'drag-count';
      badge.textContent = String(draggedEntries.length);
      ghost.appendChild(badge);
    }
    document.body.appendChild(ghost);
    e.dataTransfer.setDragImage(ghost, 12, 12);
    requestAnimationFrame(() => { ghost.remove(); });
  });
  document.addEventListener('dragend', clearDrop);
  window.addEventListener('dragenter', (e) => {
    if (!hasFiles(e.dataTransfer)) return;
    e.preventDefault();
    if (viewMode !== 'files') return;
    dragDepth++;
    if (current.share) showDrop(true);
  });
  window.addEventListener('dragover', (e) => {
    if (!hasFiles(e.dataTransfer) && !draggedEntries) return;
    e.preventDefault();
    const target = !busy && resolveDropTarget(e);
    highlightDrop(target?.node || null);
    e.dataTransfer.dropEffect = busy || viewMode !== 'files' ? 'none' : !draggedEntries ? 'copy' : !target ? 'none' :
      e.ctrlKey || e.altKey || draggedEntries[0].share.toLowerCase() !== target.share.toLowerCase() ? 'copy' : 'move';
  });
  window.addEventListener('dragleave', (e) => {
    if (highlightedDrop && !highlightedDrop.contains(e.relatedTarget)) highlightDrop(null);
    dragDepth = Math.max(0, dragDepth - 1);
    if (!dragDepth) showDrop(false);
  });
  async function uploadDrop(transfer, { share, path }) {
    if (busy || !token || !share) return;
    const gen = sessionGen;
    // Drag data is only readable during the drop event.
    const files = Array.from(transfer.files);
    const roots = Array.from(transfer.items || [], (item) => item.webkitGetAsEntry?.()).filter(Boolean);
    const items = [];
    const dirs = [];
    let failures = 0;
    async function walk(entry) {
      if (gen !== sessionGen) return;
      const rel = entry.fullPath.replace(/^\//, '');
      try {
        if (entry.isFile) {
          const file = await new Promise((resolve, reject) => entry.file(resolve, reject));
          items.push({ file, rel });
        } else if (entry.isDirectory) {
          dirs.push(rel);
          const reader = entry.createReader();
          while (gen === sessionGen) {
            const batch = await new Promise((resolve, reject) => reader.readEntries(resolve, reject));
            if (!batch.length) break;
            for (const child of batch) await walk(child);
          }
        }
      } catch {
        failures++;
      }
    }
    for (const root of roots) await walk(root);
    if (gen !== sessionGen) return;
    if (!items.length && !dirs.length && files.length) uploadFiles(files, share, path);
    else uploadItems(items, share, path, { dirs, failures });
  }

  window.addEventListener('drop', (e) => {
    const entries = draggedEntries;
    const files = e.dataTransfer?.files;
    if (!entries && !files?.length && !hasFiles(e.dataTransfer)) return;
    e.preventDefault();
    const target = resolveDropTarget(e);
    clearDrop();
    if (entries) {
      if (target) moveEntries(entries, target.share, target.path, e.ctrlKey || e.altKey);
    } else if (viewMode === 'files') {
      uploadDrop(e.dataTransfer, target || current);
    }
  });

  function freezeColumns(th) {
    const table = th.closest('table');
    if (table.style.tableLayout !== 'fixed') {
      const widths = Array.from(th.parentElement.cells, (cell) => cell.offsetWidth);
      Array.from(th.parentElement.cells).slice(0, -1).forEach((cell, i) => {
        cell.style.width = widths[i] + 'px';
      });
      table.style.tableLayout = 'fixed';
    }
    return table;
  }

  function resizeColumn(table, th, width) {
    th.style.width = width + 'px';
    const fixedWidth = Array.from(th.parentElement.cells).slice(0, -1)
      .reduce((sum, cell) => sum + parseFloat(cell.style.width), 0);
    table.style.minWidth = (fixedWidth + 48) + 'px';
  }

  document.addEventListener('pointerdown', (e) => {
    const th = e.target.closest('[data-col-resize]')?.closest('th');
    if (!th || !e.isPrimary || e.button !== 0) return;
    e.preventDefault();
    e.stopPropagation();
    const startWidth = th.offsetWidth;
    const table = freezeColumns(th);
    const move = (event) => {
      if (event.pointerId === e.pointerId) {
        resizeColumn(table, th, Math.max(48, Math.min(1200, startWidth + event.clientX - e.clientX)));
      }
    };
    const finish = (event) => {
      if (event.pointerId !== e.pointerId) return;
      window.removeEventListener('pointermove', move);
      window.removeEventListener('pointerup', finish);
      window.removeEventListener('pointercancel', finish);
    };
    window.addEventListener('pointermove', move);
    window.addEventListener('pointerup', finish);
    window.addEventListener('pointercancel', finish);
  });

  document.addEventListener('dblclick', (e) => {
    const th = e.target.closest('[data-col-resize]')?.closest('th');
    if (!th) return;
    const table = freezeColumns(th);
    const cells = Array.from(table.rows, (row) => row.cells[th.cellIndex]).filter((cell) => cell?.colSpan === 1);
    const styles = cells.map((cell) => cell.style.whiteSpace);
    th.style.width = '1px';
    cells.forEach((cell) => { cell.style.whiteSpace = 'nowrap'; });
    const width = cells.reduce((max, cell) => Math.max(max, cell.scrollWidth + cell.offsetWidth - cell.clientWidth), 48);
    cells.forEach((cell, i) => { cell.style.whiteSpace = styles[i]; });
    resizeColumn(table, th, Math.min(800, width));
  });

  filesWrap.addEventListener('pointerdown', (e) => {
    if (busy || viewMode !== 'files' || !current.share || !e.isPrimary || e.button !== 0 ||
        e.target.closest('[data-entry-name], button, input, a, select, dialog, th, thead')) return;
    const surface = viewKind === 'details' ? detailsWrap : iconsGrid;
    const rect = surface.getBoundingClientRect();
    const left = rect.left + surface.clientLeft;
    const top = rect.top + surface.clientTop;
    if (e.clientX < left || e.clientX >= left + surface.clientWidth ||
        e.clientY < top || e.clientY >= top + surface.clientHeight) return;
    if (getComputedStyle(surface).position === 'static') surface.style.position = 'relative';
    const originX = e.clientX - left + surface.scrollLeft;
    const originY = e.clientY - top + surface.scrollTop;
    const base = e.ctrlKey || e.metaKey || e.shiftKey ? [...selectedNames] : [];
    const gen = sessionGen;
    const box = document.createElement('div');
    box.className = 'sel-marquee';
    if (!base.length && selectedNames.size) {
      selectedNames.clear();
      selectedName = '';
      applyEntrySelection();
    }
    surface.setPointerCapture(e.pointerId);
    const update = (event) => {
      if (event.pointerId !== e.pointerId || busy || gen !== sessionGen || surface.hidden || filesWrap.hidden) return;
      if (!box.isConnected) surface.appendChild(box);
      const bounds = surface.getBoundingClientRect();
      const left = bounds.left + surface.clientLeft;
      const top = bounds.top + surface.clientTop;
      const x = Math.max(0, Math.min(event.clientX - left, surface.clientWidth)) + surface.scrollLeft;
      const y = Math.max(0, Math.min(event.clientY - top, surface.clientHeight)) + surface.scrollTop;
      Object.assign(box.style, {
        left: Math.min(originX, x) + 'px', top: Math.min(originY, y) + 'px',
        width: Math.abs(x - originX) + 'px', height: Math.abs(y - originY) + 'px'
      });
      const selection = box.getBoundingClientRect();
      selectedNames = new Set(base);
      surface.querySelectorAll('[data-entry-name]').forEach((node) => {
        const row = node.getBoundingClientRect();
        if (row.left < Math.min(selection.right, left + surface.clientWidth) &&
            row.right > Math.max(selection.left, left) &&
            row.top < Math.min(selection.bottom, top + surface.clientHeight) &&
            row.bottom > Math.max(selection.top, top)) selectedNames.add(node.dataset.entryName);
      });
      if (!selectedNames.has(selectedName)) selectedName = selectedNames.values().next().value || '';
      applyEntrySelection();
    };
    const finish = (event) => {
      if (event.pointerId !== e.pointerId) return;
      box.remove();
      surface.removeEventListener('pointermove', update);
      surface.removeEventListener('pointerup', finish);
      surface.removeEventListener('pointercancel', finish);
      surface.removeEventListener('lostpointercapture', finish);
    };
    surface.addEventListener('pointermove', update);
    surface.addEventListener('pointerup', finish);
    surface.addEventListener('pointercancel', finish);
    surface.addEventListener('lostpointercapture', finish);
  });
  $('btn-details-pane')?.addEventListener('click', (e) => {
    detailsPaneOpen = !detailsPaneOpen;
    e.currentTarget.setAttribute('aria-pressed', String(detailsPaneOpen));
    renderDetails();
  });
  mkdirBtn.addEventListener('click', createFolder);
  trashBtn.addEventListener('click', () => openTrash());
  closeTrashBtn.addEventListener('click', () => {
    goTo(current.share, current.path);
  });
  renameBtn.addEventListener('click', () => {
    const entry = getSelectedEntry();
    if (entry) editName(entry, joinPath(current.path, entry.name), current.path, current.share);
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
    if (busy || viewMode !== 'files' || !current.share) return;
    closeAllMenus();
    if (entry && !selectedNames.has(entry.name)) selectEntry(entry);
    const menu = document.createElement('div');
    menu.id = 'ctx-menu';
    menu.className = 'menu ctx-menu';
    menu.setAttribute('role', 'menu');
    const add = (parent, label, action, { icon, hint } = {}) => {
      const button = document.createElement('button');
      button.type = 'button';
      button.setAttribute('role', 'menuitem');
      if (icon) button.appendChild(iconSpan(icon, 18));
      const text = document.createElement('span');
      text.textContent = t(label);
      button.appendChild(text);
      if (hint) {
        const shortcut = document.createElement('span');
        shortcut.className = 'ctx-hint';
        shortcut.textContent = hint;
        button.appendChild(shortcut);
      }
      if (!action) {
        button.disabled = true;
        button.classList.add('disabled');
        button.setAttribute('aria-disabled', 'true');
      } else button.addEventListener('click', () => {
        closeEntryMenu();
        action();
      });
      parent.appendChild(button);
    };
    if (entry) {
      const single = selectedNames.size === 1;
      const open = single ? () => openEntry(entry, entryPath) : null;
      const top = document.createElement('div');
      top.className = 'ctx-top';
      top.setAttribute('role', 'group');
      menu.appendChild(top);
      add(top, 'open', open, { icon: fileIconName(entry) });
      add(top, 'cut', () => rememberSelection('cut'), { icon: 'cut' });
      add(top, 'copy', () => rememberSelection('copy'), { icon: 'copy' });
      add(top, 'rename', single ? () => renameBtn.click() : null, { icon: 'pencil' });
      add(top, 'delete', deleteEntry, { icon: 'trash' });
      if (single || clipboard.mode) {
        const separator = document.createElement('div');
        separator.className = 'ctx-sep';
        separator.setAttribute('role', 'separator');
        menu.appendChild(separator);
      }
      if (single) {
        add(menu, 'open', open, { hint: 'Enter' });
        if (entry.is_dir) {
          const location = { share: current.share, path: entryPath };
          add(menu, 'openTab', () => newTab(location), { icon: 'plus' });
          add(menu, pinIndex(location) < 0 ? 'pin' : 'unpin', () => togglePin(location), { icon: 'pin' });
        }
        if (!entry.is_dir) add(menu, 'download', () => downloadEntry(entry, entryPath));
        add(menu, 'copyTo', openCopyPicker);
      }
    }
    if (clipboard.mode) {
      add(menu, 'paste', entry?.is_dir ? () => pasteSelection(current.share, entryPath) : () => pasteSelection(), { hint: 'Ctrl+V' });
    }
    if (!entry) {
      add(menu, 'newFolder', createFolder);
      add(menu, 'upload', () => uploadInput.click());
      add(menu, 'uploadFolder', () => dirInput.click());
      add(menu, 'refresh', loadList);
    }
    document.body.appendChild(menu);
    const { width, height } = menu.getBoundingClientRect();
    menu.style.left = Math.max(0, Math.min(e.clientX, document.documentElement.clientWidth - width)) + 'px';
    menu.style.top = Math.max(0, Math.min(e.clientY, document.documentElement.clientHeight - height)) + 'px';
    menu.querySelector('button:not(:disabled)')?.focus({ preventScroll: true });
  }

  filesWrap.addEventListener('contextmenu', (e) => {
    if (!e.target.closest('[data-entry-name], button, input, a, select, dialog')) openEntryMenu(e);
  });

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
      if (!willOpen) return;
      const rect = btn.getBoundingClientRect();
      const viewport = document.documentElement;
      // Inline viewport coordinates override the CSS fallback and escape toolbar clipping.
      menu.style.position = 'fixed';
      menu.hidden = false;
      const width = menu.offsetWidth;
      const height = menu.offsetHeight;
      const below = rect.bottom + 4;
      const above = rect.top - height - 4;
      menu.style.left = Math.max(8, Math.min(rect.left, viewport.clientWidth - width - 8)) + 'px';
      menu.style.top = (below + height > viewport.clientHeight - 8 ? Math.max(8, above) : below) + 'px';
      btn.setAttribute('aria-expanded', 'true');
    });
    menu.addEventListener('click', () => { closeAllMenus(); });
  }

  document.addEventListener('click', (e) => {
    if (!e.target.closest('.menu-wrap, #ctx-menu')) closeAllMenus();
    else if (!e.target.closest('#ctx-menu')) closeEntryMenu();
  });
  document.querySelector('.command-bar').addEventListener('scroll', closeAllMenus);
  window.addEventListener('resize', closeAllMenus);
  window.visualViewport?.addEventListener('resize', closeAllMenus);
  window.addEventListener('scroll', closeEntryMenu, true);
  let prefix = '';
  let lastTyped = 0;
  filesWrap.addEventListener('focusout', e => {
    if (!filesWrap.contains(e.relatedTarget)) prefix = '';
  });

  filesWrap.addEventListener('keydown', (e) => {
    if (busy || e.isComposing || e.altKey || e.ctrlKey || e.metaKey || e.target.closest('input, th')) return;
    if (e.key.length === 1 && e.key !== ' ') {
      e.preventDefault();
      const letter = e.key.toLocaleLowerCase(lang);
      const now = performance.now();
      if (now - lastTyped > 1000 || prefix === letter) prefix = '';
      lastTyped = now;
      const nodes = Array.from(entryNodes());
      const index = nodes.indexOf(e.target.closest('[data-entry-name]'));
      const start = Math.max(0, prefix ? index : index + 1);
      prefix += letter;
      for (let i = 0; i < nodes.length; ++i) {
        const node = nodes[(start + i) % nodes.length];
        const name = node.dataset.entryName;
        if (!name.toLocaleLowerCase(lang).startsWith(prefix)) continue;
        node.focus({ preventScroll: true });
        node.scrollIntoView({ block: 'nearest' });
        selectEntry(cachedEntries.find(item => item.name === name));
        break;
      }
      return;
    }
    prefix = '';
    const moves = ['ArrowUp', 'ArrowDown', 'Home', 'End'];
    if (viewKind === 'icons') moves.push('ArrowLeft', 'ArrowRight');
    if (!moves.includes(e.key)) return;
    const nodes = Array.from(entryNodes());
    if (!nodes.length) return;
    e.preventDefault();
    const columns = viewKind === 'icons' ? getComputedStyle(iconsGrid).gridTemplateColumns.split(' ').length : 1;
    const offsets = { ArrowUp: -columns, ArrowDown: columns, ArrowLeft: -1, ArrowRight: 1 };
    const index = nodes.indexOf(e.target.closest('[data-entry-name]'));
    const next = e.key === 'Home' ? 0 : e.key === 'End' ? nodes.length - 1 : index + offsets[e.key];
    const node = nodes[Math.max(0, Math.min(next, nodes.length - 1))];
    node.focus({ preventScroll: true });
    node.scrollIntoView({ block: 'nearest', inline: 'nearest' });
    selectEntry(cachedEntries.find(item => item.name === node.dataset.entryName), e);
  });

  document.addEventListener('keydown', (e) => {
    if (e.key === 'F5' && current.share && !e.shiftKey && !e.ctrlKey) {
      e.preventDefault();
      if (!busy && !copyDialog.open) refreshBtn.click();
      return;
    }
    if (e.key === 'Escape' && $('nav-pane').classList.contains('nav-open')) {
      setNavOpen(false);
      $('btn-nav').focus();
      return;
    }
    if (e.key === 'Escape' && e.target === searchInput) {
      e.preventDefault();
      searchInput.value = '';
      searchInput.dispatchEvent(new Event('input'));
      if (viewMode === 'files') entryNodes()[0]?.focus();
      else searchInput.blur();
      return;
    }
    if (e.key === 'Escape' && document.querySelector('.menu:not([hidden])')) {
      closeAllMenus();
      return;
    }
    if (e.defaultPrevented || !current.share || copyDialog.open) return;
    const key = e.key.toLowerCase();
    const inAddress = e.target.closest('#breadcrumb input');
    const inInput = e.target.closest('input, textarea, select, [contenteditable]');
    if (!inInput || inAddress || e.target === searchInput) {
      if (e.key === 'F3' || (e.ctrlKey && key === 'f')) {
        e.preventDefault();
        searchInput.focus();
        searchInput.select();
        return;
      }
      if (e.altKey && key === 'd' && viewMode === 'files') {
        e.preventDefault();
        if (inAddress) inAddress.select();
        else breadcrumbEl.click();
        return;
      }
    }
    if (inInput) return;
    // The tree can have focus on a different folder from the file selection.
    const treeItem = e.target.closest('.folder-row')?.querySelector('.nav-item');
    if (sharesList.contains(e.target)) {
      if (['F2', 'Delete'].includes(e.key) || ((e.ctrlKey || e.metaKey) && ['x', 'c', 'a'].includes(key))) return;
      if ((e.ctrlKey || e.metaKey) && !treeItem?.hasAttribute('aria-current')) return;
    }
    if (!busy) {
      let action;
      if (e.altKey && !e.ctrlKey) {
        action = { arrowleft: btnBack, arrowright: btnForward, arrowup: btnUp }[key];
      } else if (e.ctrlKey && e.shiftKey && key === 'n') action = mkdirBtn;
      else if (e.key === 'Backspace') action = btnBack;
      if (action) {
        e.preventDefault();
        action.click();
        return;
      }
    }
    if (e.key === 'Escape') {
      if (!selectedNames.size && !selectedName && !clipboard.mode) return;
      clearClipboard();
      if (viewMode !== 'files') return;
      selectedName = '';
      selectedNames.clear();
      applyEntrySelection();
    } else if (busy || viewMode !== 'files') return;
    else if (e.key === 'F2' && !renameBtn.disabled) {
      e.preventDefault();
      renameBtn.click();
    } else if (e.key === 'Delete' && !deleteCmdBtn.disabled) {
      e.preventDefault();
      deleteEntry();
    } else if (e.ctrlKey || e.metaKey) {
      const key = e.key.toLowerCase();
      if (key === 'a') {
        e.preventDefault();
        closeEntryMenu();
        selectedNames = new Set(visibleEntries().map((entry) => entry.name));
        if (!selectedNames.has(selectedName)) selectedName = selectedNames.values().next().value || '';
        applyEntrySelection();
      } else if ((key === 'x' || key === 'c') && selectedNames.size) {
        e.preventDefault();
        closeEntryMenu();
        rememberSelection(key === 'x' ? 'cut' : 'copy');
      } else if (key === 'v' && clipboard.mode) {
        e.preventDefault();
        closeEntryMenu();
        pasteSelection();
      }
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
      const selected = b.dataset.view === viewKind;
      b.setAttribute(mark ? 'aria-checked' : 'aria-pressed', String(selected));
      if (mark) mark.textContent = selected ? '✓' : '';
    });
  }

  function updateSortHeaders() {
    document.querySelectorAll('th [data-sortkey]').forEach((b) => {
      const th = b.closest('th');
      if (b.dataset.sortkey === sortMode) th.setAttribute('aria-sort', sortDir === 1 ? 'ascending' : 'descending');
      else th.removeAttribute('aria-sort');
    });
  }

  function setSortMode(mode) {
    if (mode === sortMode) sortDir = -sortDir;
    else { sortMode = mode; sortDir = 1; }
    updateMenuMarks();
    updateSortHeaders();
    renderEntries();
    renderTrash();
  }

  document.querySelectorAll('[data-sort], [data-sortkey]').forEach((b) => {
    b.addEventListener('click', () => { setSortMode(b.dataset.sort || b.dataset.sortkey); });
  });

  function applyViewKind() {
    detailsWrap.hidden = viewKind !== 'details';
    iconsGrid.hidden = viewKind !== 'icons';
  }

  document.querySelectorAll('[data-view]').forEach((b) => {
    b.addEventListener('click', () => {
      viewKind = b.getAttribute('data-view');
      try { localStorage.setItem('smbweb-view', viewKind); } catch { /* optional */ }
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
      const data = await fetchJson('/api/discover', { headers: { 'X-SMBWebClient-Discover': '1' } });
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
    const address = serverInput.value.trim().replace(/^[\\/]{2}|[\\/]+$/g, '');
    loginError.hidden = true;
    loginBtn.disabled = true;
    loginBtn.textContent = t('connecting');
    try {
      const data = await fetchJson('/api/login', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          server: address,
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
      server = uncHost(address);
      activeTab = {};
      tabs.push(activeTab);
      shares = Array.isArray(data.shares)
        ? data.shares.filter((s) => s && typeof s.name === 'string')
        : [];
      if (wasmOk) {
        try { callWasm({ action: 'set_token', token }); }
        catch (err) { wasmDegraded(); }
      }
      jsHistory = [];
      forwardStack.length = 0;
      current = { share: '', path: '' };
      cachedEntries = [];
      cachedTrash = [];
      trashShare = '';
      loginView.hidden = true;
      appView.hidden = false;
      showFilesView();
      const first = visibleShares()[0] || shares[0];
      if (first) {
        navigateTo(first.name, '');
        renderShares();
        renderLocation();
        await loadList();
      } else {
        renderShares();
        renderLocation();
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
    if (viewMode === 'trash') return closeTrashBtn.click();
    const previous = current;
    if (goBack()) {
      showFilesView();
      renderShares();
      renderLocation();
      await loadList(previous);
    }
  });

  btnForward.addEventListener('click', () => {
    if (btnForward.disabled) return;
    const { share, path } = forwardStack.pop();
    goTo(share, path, { preserveForward: true });
  });

  btnUp.addEventListener('click', () => {
    if (btnUp.disabled) return;
    if (viewMode === 'trash') return closeTrashBtn.click();
    const segments = current.path.split('/').filter(Boolean);
    goTo(current.share, segments.slice(0, -1).join('/'));
  });

  showHiddenInput.addEventListener('change', renderShares);

  langSelect.addEventListener('change', () => {
    lang = langSelect.value === 'en' ? 'en' : 'es';
    applyI18n();
    renderShares();
    renderLocation();
    renderEntries();
    renderTrash();
    renderDetails();
    renderDiscover();
    if (wasmSettled && !wasmOk) showWasmNotice();
  });

  /* ── Boot ── */
  try {
    if (localStorage.getItem('smbweb-view') === 'icons') viewKind = 'icons';
  } catch { /* optional */ }
  fillIcons();
  applyI18n();
  updateMenuMarks();
  updateSortHeaders();
  applyViewKind();
  renderLocation();
  renderEntries();
  renderTrash();
  renderDetails();
  syncActionButtons();
  initWasm();
  serverInput.focus();
})();
