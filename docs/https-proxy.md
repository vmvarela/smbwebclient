# HTTPS con terminación TLS externa (Caddy)

El servidor Zig escucha solo en `127.0.0.1` (loopback) y habla HTTP en claro.
TLS se termina en un proxy inverso externo delante de él. La configuración
soportada es **solo Caddy**; no hay TLS dentro del proceso (la biblioteca
estándar de Zig 0.17.1 solo trae cliente TLS).

## Por qué hace falta reescribir Host y Origin

Toda petición a `/api/*` pasa por dos comprobaciones (defensa CSRF/DNS
rebinding):

- **Host**: debe ser `localhost`, `127.0.0.1` o `[::1]` y coincidir con el
  puerto de escucha.
- **Origin** (si viene): esquema `http`/`https`, host local y puerto igual al
  de escucha.

El navegador, al llegar por `https://smb.example.com`, envía
`Host: smb.example.com` y `Origin: https://smb.example.com`. Si el proxy los
reenvía tal cual, el backend responde **403 forbidden** en todo `/api/*`
(login, list, download, upload, …). Por eso el proxy debe sobrescribir
**ambos** headers con valores locales que coincidan con el puerto de escucha:

- `Host`: `127.0.0.1:<puerto>`
- `Origin`: `http://127.0.0.1:<puerto>`

`reverse_proxy` sobrescribe estos headers en la petición que reenvía; los
valores que mande el cliente son irrelevantes (el proxy no reenvía sus
`Host`/`Origin` originales). Lo importante es que los valores reescritos
coincidan exactamente con la dirección y puerto reales del backend.

Los headers `X-Forwarded-*` **no** se usan para nada: el servidor los ignora
y nunca activa confianza en ellos. No hay que añadirlos ni protegerlos.

## Ejemplo Caddy (puerto 8080)

```caddyfile
smb.example.com {
	reverse_proxy 127.0.0.1:8080 {
		header_up Host "127.0.0.1:8080"
		header_up Origin "http://127.0.0.1:8080"
	}
}
```

Caddy obtiene y renueva el certificado automáticamente (ACME) para el nombre
público.

## Ajuste de puerto

Si el backend escucha en otro puerto (p. ej. `SMBWEBCLIENT_PORT=18080`), los
tres sitios deben cambiar a la vez:

```caddyfile
smb.example.com {
	reverse_proxy 127.0.0.1:18080 {
		header_up Host "127.0.0.1:18080"
		header_up Origin "http://127.0.0.1:18080"
	}
}
```

El backend debe arrancarse con el mismo `SMBWEBCLIENT_PORT`.

## Notas

- El backend no debe exponerse directamente en `0.0.0.0`; si se necesita
  acceso directo, usar un túnel SSH o redes de confianza.
- No uses el `Caddyfile` de la raíz del repo: es la configuración legacy del
  backend PHP/FrankenPHP.

## Limitación conocida: origen real y exposición remota

La reescritura de `Host` y `Origin` en el proxy hace que el backend pierda el
origen real de la petición: todas las peticiones legítimas le parecen locales,
de modo que su comprobación Host/Origin ya no distingue el nombre público ni
protege por sí sola frente a CSRF/DNS rebinding. Este ejemplo está pensado
para loopback o redes de confianza. Antes de exponerlo a Internet, el proxy
debe validar el origen real (por ejemplo `Origin`/`Referer` frente al dominio
público y protección CSRF en métodos de escritura) y el backend debe limitar
los destinos SMB administrados a los que puede conectarse. El servidor sigue
ignorando `X-Forwarded-*`: esa validación no se delega en ellos.
