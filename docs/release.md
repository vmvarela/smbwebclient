# Release del backend Zig

Este documento describe cómo se publican los binarios Zig del repositorio y
cómo verificarlos. **No autoriza nada**: pulsar el tag y publicar la release
requiere autorización expresa del responsable del repositorio. La misma autorización se aplica a una PR de publicación.

## Contenido de una release (31 ficheros)

Nueve objetivos: los 6 originales
`{x86_64,aarch64} × {linux,macos,windows}` más `riscv64-linux`,
`x86_64-freebsd` y `aarch64-freebsd`.

- 9 binarios: `smbwebclient-<arch>-<os>` (con `.exe` en Windows).
- 9 artefactos de relink de la aplicación: `smbwebclient-<arch>-<os>.o`
  (`.a` en Windows, donde COFF no admite unir varios objetos en uno).
- 9 bibliotecas estáticas LGPL: `libsmb2-<arch>-<os>.a`.
- `LICENSE`, `LICENCE-LGPL-2.1.txt`, `smbwebclient.1.gz` (man page
generada desde `man/smbwebclient.1.scd` con `scdoc`) y `sha256sums.txt`.

Total: 9 + 9 + 9 + 4 = 31 ficheros. `sha256sums.txt` (minúsculas) tiene 30
líneas: cubre los 30 ficheros anteriores y se excluye a sí mismo.

Los receptores de paquetes y distribución de esta pasada usan solo los
binarios; los ficheros `.o` y `.a` se publican igualmente en la release para
permitir el relink LGPL (ver más abajo).

## Objetivos cortados (32 bits)

`armv7` (`arm-linux-musleabihf`), `x86-linux` (`x86-linux-musl`) y
`x86-windows` (`x86-windows-gnu`) no compilan: usan atómicos de 64 bits en
`src/smb.zig` (líneas 1365 y 1264), no soportados en objetivos de 32 bits.
`packaging/release-local.sh` los mantiene como objetivos opcionales y los corta
al fallar la compilación ReleaseSafe; no forman parte de la release hasta que
se porten esos atómicos (fuera de alcance de esta pasada).

## Paquetes Linux (solo tags estables)

En tags **estables** (sin `-rc`), el job `packages` genera 6 paquetes con
`nfpm` 2.45.1 y `packaging/nfpm.yaml` (VERSION sin prefijo `v`):

- `deb`: `amd64` y `arm64`
- `rpm`: `amd64` (x86_64) y `arm64` (aarch64)
- `apk`: `amd64` y `arm64`

Todos instalan el binario en `/usr/bin/smbwebclient` y la man page
(`smbwebclient.1.gz`) en `/usr/share/man/man1/smbwebclient.1.gz`.

Se suben al draft de la release antes de publicarla y están presentes en el
recuento dinámico de assets (31 ficheros de `dist/` + 6 paquetes = 37). El
job `checksums` regenera `sha256sums.txt` sobre **todos** los assets del
draft (incluidos los paquetes) antes de publicar; el job `publish` lo
verifica con `sha256sum --check`. En tags pre-release (`-rc.N`) este job se
salta con un `notice` porque los receptores rechazan prereleases.

## Procedimiento de release

Workflow: **Zig Release** (`.github/workflows/release.yml`).

1. **Ensayo (dry run)**: desde la rama `next`, despachar el workflow «Zig
   Release» con `workflow_dispatch` (el dispatch es siempre ensayo: no crea
   release, sea cual sea el valor del input `dry_run`). El ensayo compila,
   ejecuta el relink LGPL y valida `dist/` sin crear draft, sin paquetes y sin
   distribuir a ningún canal. No continuar si falla.
2. **PR de pre-release**: con autorización expresa, crear una PR que actualice
   `.github/prerelease-version` (por ejemplo `v4.0.0-rc.2`). Si procede,
   actualizar también las referencias de versión en el README. Tras revisar y
   fusionar a `master`, el workflow compila ese commit, crea el tag con
   `GITHUB_TOKEN` y publica la candidata. Solo acepta versiones `-rc.N`;
   no distribuye a canales estables ni necesita un token personal. Un tag que
   apunta a otro commit o una release ya publicada no se sobrescribe.
   Los tags manuales siguen admitidos: crear primero el tag pre-release
   `v4.0.0-rc.1` desde el commit de `next` que se quiera publicar y
   empujarlo. Los tags `-rc.N` producen una GitHub Release marcada
   **prerelease**; el tag estable `v4.0.0` queda libre para la release final
   (la eliminación del backend PHP es un cambio mayor: por eso 4.0.0)
   una vez validada la rc. El push del tag se hace manualmente y este
   documento **no** lo autoriza.
3. **Publicación automática**: el push del tag o el merge de una PR que actualiza la versión dispara «Zig Release»:
   - job `build`: construye los artefactos, verifica el relink LGPL, crea la
     release en **draft** y sube los 31 ficheros.
   - job `packages` (solo estables): genera y sube los 6 paquetes.
   - job `checksums`: descarga el draft, regenera `sha256sums.txt` sobre
     todos los assets (31 ficheros de `dist/` + paquetes si hay; la línea del
     propio sumario se excluye) y lo vuelve a subir (`--clobber`).
   - job `publish`: comprueba el conjunto **exacto de nombres** de assets
     del draft (31 ficheros base + 6 paquetes en estables = 37), ejecuta
     `sha256sum --check sha256sums.txt` sobre los assets descargados y solo
     entonces publica. Si la verificación falla, el draft no se publica.
     Reejecutar tras un fallo parcial reutiliza el draft existente
     (`gh release view` → `upload --clobber`) en lugar de fallar; si la
     release ya está **publicada**, el workflow falla en vez de volver a
     ponerla en borrador. El borrador que mantiene Release Drafter (notas
     de cambio) se reutiliza igual: al pushear el tag, el job `assemble`
     sube los assets sobre ese draft.
   - jobs de distribución (solo estables): ver abajo.

## Canales de distribución (solo tags estables)

Todos los jobs de distribución se ejecutan solo tras publicar una release
estable; en prerelease y en el ensayo se saltan. Si el secret o variable que
necesitan no existe, emiten un `notice` y se saltan sin fallar.

| Canal | Destino | Condición |
|-------|---------|-----------|
| APT / RPM / APK / Nix / Scoop | `repository_dispatch` (`update-smbwebclient`, `client_payload[version]`) a `vmvarela/{apt-packages,rpm-packages,apk-packages,nix-packages,scoop-bucket}` | secret `PACKAGE_DISTRIBUTION_TOKEN` |
| Homebrew | `Formula/smbwebclient.rb` en `vmvarela/homebrew-tap` vía Contents API | secret `PACKAGE_DISTRIBUTION_TOKEN` |
| AUR | `PKGBUILD` de `smbwebclient` vía `KSXGitHub/github-actions-deploy-aur` | secret `PACKAGE_SSH_KEY` (`HAS_AUR_KEY`; desviación deliberada respecto a sql-pipe, que no lo comprueba) |
| WinGet | `vedantmgoyal9/winget-releaser@v2`, identifier `vmvarela.smbwebclient`, assets `*-windows.exe` | secret `PACKAGE_DISTRIBUTION_TOKEN` |
| npm | `prepare-native@5a83c2999214a763cd70ce95457840f8ab261647` (channel `npm`, project `smbwebclient`), `npm publish --provenance --access public` | variable `NPM_TRUSTED_PUBLISHING=true` |
| PyPI | `prepare-native` (channel `pypi`) construye las wheels en cada estable; `publish-pypi` las sube con Trusted Publishing (entorno `pypi`) | build siempre en estables; publicación con variable `PYPI_TRUSTED_PUBLISHING=true` |
| OCI | `prepare-native` (channel `oci`, `publish-oci: 'true'`) publica `ghcr.io/vmvarela/smbwebclient` (amd64/arm64) | variable `OCI_PUBLISHING=true` (opt-in: ver nota) |

Notas:

- La fórmula de Homebrew comprueba la versión con `smbwebclient --version`
  (el binario lo soporta desde la pasada 8).
- `catalog/smbwebclient.json` está mergeado en `vmvarela/package-distribution`
  (commit `5a83c29`, canales APT/RPM/APK/Nix/Scoop/npm/PyPI/OCI) y el pin de
  los workflows apunta a ese commit: los jobs `publish-npm`,
  `build-pypi`/`publish-pypi` y `publish-oci` (y el paso `smoke-wheel` de la
  CI) leen el catálogo de ese SHA, así que hay que subir el pin cuando el
  catálogo cambie allí. Los jobs se saltan con `notice` si su variable no
  está activada.
- La imagen OCI usa el binario sin argumentos como entrypoint: sirve en
  loopback **dentro** del contenedor, así que hay que ejecutarla con red del
  host (`docker run --network host …`) hasta que el binario tenga una opción
  de bind explícita. Por eso `publish-oci` es opt-in.
- **E1 (secrets los crea el usuario)**: `PACKAGE_DISTRIBUTION_TOKEN` y
  `PACKAGE_SSH_KEY`. **E2 (receptores externos)**: los repositorios receptores
  de cada canal y el merge del catálogo en `package-distribution` requieren
  autorización separada. El workflow no los crea. Chocolatey queda fuera,
  igual que en sql-pipe.

## Verificación por el usuario

1. Descargar todos los assets y `sha256sums.txt` en el mismo directorio.
2. Comprobar checksums de los 30 ficheros listados:
   ```bash
   shasum -a 256 -c sha256sums.txt   # macOS
   sha256sum -c sha256sums.txt       # Linux
   ```
3. Ejecutar el binario con el subcomando obligatorio `serve`:
   ```bash
   ./smbwebclient-x86_64-macos serve
   ```
   (en Windows, `smbwebclient-x86_64-windows.exe serve`).
4. El banner de arranque muestra la versión embebida
   (`smbwebclient <versión> en http://127.0.0.1:<puerto>`); debe coincidir
   con el tag publicado (p. ej. `v4.0.0-rc.1` en pre-release).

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

En Windows, usar el archivo estático de la aplicación y las bibliotecas del sistema:

```bash
zig cc -target x86_64-windows-gnu smbwebclient-x86_64-windows.a libsmb2-modificado.a -lws2_32 -lbcrypt -ladvapi32 -o smbwebclient.exe
```

Para ARM64 sustituir `x86_64` por `aarch64`. La CI comprueba ambos relinks.

## Limitaciones conocidas

- Artefactos **sin firmar ni notarizar**: macOS (Gatekeeper) y Windows
  (SmartScreen) avisarán al ejecutarlos.
- **Windows** solo tiene verificación de compilación cruzada; no se ha
  validado ejecución nativa en Windows.
- **Objetivos de 32 bits cortados** (`armv7`, `x86-linux`, `x86-windows`) por
  los atómicos de 64 bits de `src/smb.zig`.
- **HTTPS** no existe dentro del proceso: el servidor escucha solo en
  loopback y habla HTTP en claro. Para HTTPS usar un proxy TLS externo
  (Caddy); ver [docs/https-proxy.md](https-proxy.md), incluida su limitación
  de origen real.
- **Distribución externa condicionada**: sin los secrets/variables E1 los
  canales se saltan; los receptores E2 y el catálogo npm requieren
  autorización separada.
- Compatibilidad con servidores Samba: ver
  [docs/compat-matrix.md](compat-matrix.md).
