# Matriz de compatibilidad SMB (backend Zig + libsmb2 7.0.0)

Fecha: 2026-12-30 · Host: macOS arm64 · Zig 0.17.1 · libsmb2 7.0.0 (pin del repo)

Clientes/servidores probados (contenedores desechables, credenciales
sintéticas solo por variables de entorno/argumentos de shell, nunca en el
repo; fixtures y contenedores eliminados al terminar):

- **Samba 4.17.12** — imagen local `smbwebclient-test-samba:bookworm-local`
  (la misma del spike/pass 1-3), `smb.conf` propio con shares `src`/`dst`.
- **Samba 4.12.2** — imagen `dperson/samba:latest` con su configuración por
  defecto y shares `src`/`dst` por flags.
- Servidor `smbwebclient serve` en loopback, HTTP real (Bearer/JSON), mismas
  credenciales en ambos servidores.

## Matriz HTTP por servidor

Status HTTP literal devuelto por `smbwebclient` (entre paréntesis, detalle
relevante). El `copy` es asíncrono: se indica el HTTP de creación y el estado
final del job.

| Operación | Samba 4.17.12 | Samba 4.12.2 (`dperson/samba:latest`) |
| --- | --- | --- |
| login + enum shares | 200 (`src`, `dst`, `IPC$`) | 200 (`src`, `dst`, `IPC$`) |
| list raíz | 200 | 200 |
| list subdirectorio | 200 | 200 |
| download (hash) | 200 (hash idéntico) | 200 (hash idéntico) |
| upload | 200 | 400 (ver diagnóstico) |
| mkdir | 200 | 200 |
| rename fichero | 200 | 400 |
| rename directorio | 200 | 400 |
| delete → papelera | 200 (`id` 128-bit hex) | 400 |
| restore | 200 | 400 |
| purge fichero | 200 | 400 |
| purge árbol | 200 | 400 |
| copy cross-share | 202 → job `done` (`error:null`) | 202 → job `error` (`error:"bad request"`) |
| nombre unicode | download 200 + upload 200 (hash OK) | download 200 (hash OK) + upload 400 |

Notas:
- En 4.12.2 los 400 de escritura/rename/unlink corresponden a
  `STATUS_NOT_SUPPORTED` devuelto por el servidor Samba; la API responde
  HTTP 400 sin exponer el NTSTATUS crudo al cliente. Upload falla en el
  rename final del temporal (misma causa); mkdir no usa SET_INFO y funciona;
  copy crea el job (202), pero el worker falla al renombrar el temporal
  (`error:"bad request"`).
- **Servidores Windows / macOS**: **no probado** (solo se probó Samba en
  contenedor Linux; no hay evidencia de SMB nativo Windows/macOS server).

## Control con `smbclient` en Samba 4.12.2 (mismas creds/share)

Dentro del contenedor `dperson/samba:latest` (que ya trae `smbclient`),
contra el mismo share `dst` y usuario sintético:

```sh
smbclient //127.0.0.1/dst -U alice%<ALICE_PASSWORD> \
  -c 'ls ctrl1.txt; rename ctrl1.txt ctrl2.txt; ls ctrl2.txt; del ctrl1.txt'
```

Resultado (`rc=0`, pero ambos comandos fallan contra el servidor y el
fichero permanece):

```text
NT_STATUS_NOT_SUPPORTED renaming files \ctrl1.txt -> \ctrl2.txt
NT_STATUS_NOT_SUPPORTED deleting remote file \ctrl1.txt
```

Probado además con `-m SMB2_10`, `SMB3_00`, `SMB3_02` y `SMB3_11`: mismo
`NT_STATUS_NOT_SUPPORTED` en todos (el servidor rechaza NT1/SMB2_02 por
`server min protocol = SMB2_10`). Es decir, **el fallo de rename/unlink en
4.12 no es específico de libsmb2**: el propio cliente Samba falla igual.

## Experimento diagnóstico: capar dialecto (temporal, fuera del árbol)

Se hizo una copia temporal del repo fuera del árbol de trabajo (borrada al
terminar; el repo no se modificó) parcheando solo la copia de `src/smb.zig`:
`smb2_set_version(ctx, <valor>)` en `newContext` y log de
`smb2_get_dialect(ctx)` tras conectar. Se compiló un binario temporal y se
ejecutaron `rename` (HTTP `/api/rename`) y `unlink` (HTTP
`/api/trash/purge` sobre un fichero en papelera, que llama `smb2_unlink`) en
ambos servidores:

| Servidor | Cap dialecto | Dialecto negociado (`smb2_get_dialect`) | rename HTTP | unlink HTTP |
| --- | --- | --- | --- | --- |
| 4.17.12 | `SMB2_VERSION_ANY3` | `0x0311` | 200 | 200 |
| 4.17.12 | `SMB2_VERSION_0302` | `0x0302` | 200 | 200 |
| 4.12.2 | `SMB2_VERSION_ANY3` | `0x0311` | 400 | 400 |
| 4.12.2 | `SMB2_VERSION_0302` | `0x0302` | 400 | 400 |

El resultado no cambia con el dialecto: ni 3.0.2 ni 3.1.1 evitan el
`STATUS_NOT_SUPPORTED` en 4.12.

Diagnóstico adicional (mismo contenedor 4.12.2, `-g 'vfs objects ='` para
anular el stack VFS por defecto): `smbclient` rename+del funcionan, y el
binario temporal con `ANY3` también obtiene 200 en rename y unlink. El
`smb.conf` por defecto de `dperson/samba:latest` trae
`vfs objects = catia fruit recycle streams_xattr`; sobre el bind mount de
Docker Desktop (macOS) los xattrs de usuario no están soportados (`setxattr`
en `/shares` devuelve `ENOTSUP`), y ese stack VFS hace que Samba 4.12
responda `STATUS_NOT_SUPPORTED` a las operaciones que tocan SET_INFO/
disposición. No es un problema de dialecto ni de la forma de las PDUs de
libsmb2.

## Referencias al código de libsmb2 7.0.0 pinneado

- **rename**: `smb2_rename_async()` llama a `smb2_new_name_async()` con
  `SMB2_FILE_RENAME_INFORMATION` (`0x0A`, `include/smb2/smb2.h:572`), que
  envía un compuesto CREATE + SET_INFO + CLOSE con
  `replace_if_exist = 0` — `lib/libsmb2.c:3420-3431` (y
  `smb2_new_name_async` ~`lib/libsmb2.c:3313-3412`; codificación
  `lib/smb2-cmd-set-info.c`).
- **unlink/rmdir**: `smb2_unlink_internal()` abre con
  `create_options = SMB2_FILE_DELETE_ON_CLOSE | SMB2_FILE_OPEN_REPARSE_POINT`
  y un CLOSE compuesto (sin SET_INFO); `smb2_unlink_async` usa `is_dir=0` y
  `smb2_rmdir_async` `is_dir=1` — `lib/libsmb2.c:2495-2568` (contiguo
  `smb2_unlink/rmdir_async` hasta ~2580).

## Conclusión

- **Samba 4.17.12**: compatible con todo el ciclo (ficheros, directorios,
  papelera, copy cross-share, Unicode).
- **Samba 4.12.2 (`dperson/samba:latest`)**: login/lectura/descarga/mkdir
  funcionan; rename y unlink (y por tanto upload, papelera y copy) devuelven
  `STATUS_NOT_SUPPORTED` → HTTP 400 / job `error`. Causa aislada al stack VFS
  por defecto del contenedor sobre bind mount sin xattrs, no al dialecto SMB
  ni a libsmb2 (smbclient falla igual; anulando `vfs objects` funciona).
- No se cambia el comportamiento del cliente ni se hace fork de libsmb2: el
  fallo es del servidor/entorno 4.12 de esa imagen; para compatibilidad con
  Samba 4.12 en Linux nativo (ext4 con xattrs) o con `vfs objects` adecuado
  no hay evidencia de problema del cliente. Si se quiere contenedor 4.12
  funcional en Docker Desktop macOS, usar `-g 'vfs objects ='` o un volumen
  Linux con xattrs.


## Actualización: firma obligatoria (#34)

La matriz anterior corresponde a la revisión del 30 de diciembre; no se ha repetido
contra Samba 4.12.2 ni servidores Windows/macOS nativos. La CI de la PR #49
verifica Samba 4.17.12 con firma opcional: el cliente exige firma, rechaza una
sesión de invitado sin firma aceptada por `smbclient` y verifica la subida y descarga
en un recurso que exige cifrado SMB3. El cifrado no se fuerza globalmente desde
smbwebclient; debe exigirse en el servidor/recurso cuando se necesite confidencialidad.
