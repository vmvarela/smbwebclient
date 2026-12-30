# Release del backend Zig

Este documento describe cómo se publican los binarios Zig del repositorio y
cómo verificarlos. **No autoriza nada**: pulsar el tag y publicar la release
requiere autorización expresa del responsable del repositorio.

## Contenido de una release (21 ficheros)

Para los 6 objetivos `{x86_64,aarch64} × {linux,macos,windows}`:

- 6 binarios: `smbwebclient-x86_64-linux`,
  `smbwebclient-aarch64-linux`, `smbwebclient-x86_64-macos`,
  `smbwebclient-aarch64-macos`,
  `smbwebclient-x86_64-windows.exe`,
  `smbwebclient-aarch64-windows.exe`.
- 6 objetos de la aplicación: `smbwebclient-<arch>-<os>.o`.
- 6 bibliotecas estáticas LGPL: `libsmb2-<arch>-<os>.a`.
- `LICENSE`, `LICENCE-LGPL-2.1.txt` y `SHA256SUMS`.

Total: 6 + 6 + 6 + 3 = 21 ficheros.

## Procedimiento de release

Workflow: **Zig Release** (`.github/workflows/release.yml`).

1. **Ensayo (dry run)**: desde la rama `next`, despachar el workflow «Zig
   Release» con `workflow_dispatch` (el dispatch es siempre ensayo: no crea
   release, sea cual sea el valor del input `dry_run`). El ensayo compila y
   valida los 21 ficheros/checksums sin publicar nada. No continuar si falla.
2. **Tag**: con autorización expresa, crear primero el tag pre-release
   `v3.1.0-rc.1` desde el commit de `next` que se quiera publicar y
   empujarlo. Los tags `-rc.N` producen una GitHub Release marcada
   **prerelease**; el tag estable `v3.1.0` queda libre para la release final
   una vez validada la rc. El push del tag se hace manualmente y este
   documento **no** lo autoriza.
3. **Publicación automática**: el push del tag dispara «Zig Release», que
   construye los artefactos, crea la release en **draft**, verifica que están
   los 21 assets (binarios, `.o`, `.a`, licencias y `SHA256SUMS`) y solo
   entonces la publica. Si la verificación falla, el draft no se publica.

## Verificación por el usuario

1. Descargar todos los assets y `SHA256SUMS` en el mismo directorio.
2. Comprobar checksums:
   ```bash
   shasum -a 256 -c SHA256SUMS   # macOS
   sha256sum -c SHA256SUMS       # Linux
   ```
3. Ejecutar el binario con el subcomando obligatorio `serve`:
   ```bash
   ./smbwebclient-x86_64-macos serve
   ```
   (en Windows, `smbwebclient-x86_64-windows.exe serve`).
4. El banner de arranque muestra la versión embebida
   (`smbwebclient <versión> en http://127.0.0.1:<puerto>`); debe coincidir
   con el tag publicado (p. ej. `v3.1.0-rc.1` en pre-release).

## Actualización de dependencia (zig-deps)

El workflow **zig-deps** (`.github/workflows/zig-deps.yml`) busca nuevos tags
de libsmb2 (`libsmb2-*`) y abre **PRs** de bump del pin.

- Se ejecuta por `schedule` semanal y también por `workflow_dispatch`.
- **Nunca** hace auto-merge: el merge de esos PRs es siempre humano (revisión
  + CI en verde).
- Los eventos `schedule` solo corren desde la rama por defecto del
  repositorio. Hasta que el workflow esté mergeado en `master` (o se cambie
  la rama por defecto), lanzar la comprobación con `workflow_dispatch` manual
  seleccionando la rama `next`. Al aterrizar en la rama por defecto, cambiar
  `ZIG_DEPS_BASE` en `.github/workflows/zig-deps.yml` a esa rama (si no, la
  guarda `on_base` seguirá falsa y el schedule nacerá estéril).

## Workflows legacy: no usar para releases Zig

- **Prohibido** despachar `release.yaml` (semantic-release: releases PHP,
  GHCR y Packagist) para publicar releases Zig.
- `build.yaml` es el CI Docker legacy; tampoco forma parte de la release
  Zig.

## Receta de relink LGPL

Los binarios enlazan estáticamente libsmb2 (LGPL-2.1). Para usar una versión
modificada de libsmb2:

1. Obtener o recompilar libsmb2 parcheado para el mismo objetivo
   (`<arch>-<os>`) produciendo un `libsmb2.a`. Recompilar el upstream
   parcheado es trabajo del usuario (el repo fija las fuentes de libsmb2
   7.0.0 en `build.zig`).
2. Sustituir mentalmente el `libsmb2-<arch>-<os>.a` publicado por el
   modificado y **reenlazar** el objeto de la aplicación shippeado
   (`smbwebclient-<arch>-<os>.o`) con `zig cc` (misma versión de Zig que la
   release, 0.17.1). No hace falta recompilar el código de la app.
3. `test/relink-lgpl.sh` es el **ejemplo ejecutable** de este relink (con
   los flags exactos por objetivo); usarlo como referencia o adaptarlo.

Esquema del comando (los flags por objetivo están en el script):

```bash
zig cc -target <triple> smbwebclient-<arch>-<os>.o libsmb2-modificado.a -o smbwebclient
```

## Limitaciones conocidas

- Artefactos **sin firmar ni notarizar**: macOS (Gatekeeper) y Windows
  (SmartScreen) avisarán al ejecutarlos.
- **Windows** solo tiene verificación de compilación cruzada; no se ha
  validado ejecución nativa en Windows.
- **HTTPS** no existe dentro del proceso: el servidor escucha solo en
  loopback y habla HTTP en claro. Para HTTPS usar un proxy TLS externo
  (Caddy); ver [docs/https-proxy.md](https-proxy.md), incluida su limitación
  de origen real.
- Compatibilidad con servidores Samba: ver
  [docs/compat-matrix.md](compat-matrix.md).
