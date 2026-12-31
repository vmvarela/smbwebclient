# smbwebclient: estudio comparativo de rendimiento

**31 de diciembre de 2026 · Informe independiente**

Run principal: [53010407858](https://github.com/vmvarela/smbwebclient/actions/runs/53010407858), AMD EPYC 9V45 96-Core Processor. 7 ejecuciones independientes.

## Entornos

- 2.9.1: PHP 5.6.40 Apache, smbclient 4.5.16 Debian; tag bdef6b9f7c7aeb7701f05fc0abfdfdcde74e395e.
- 3.0.0: PHP 8.3.7 FrankenPHP 1.1.5, Icewind 3.8.1, libsmbclient 4.17.12; tag 925fcbd61f926d40ed663361e18e5fa1ad85907a.
- 4.0-dev: Zig 0.17.1 ReleaseSafe Linux musl, libsmb2 7.0.0; commit 215968074a2e19b7a2bec8e772820c4198d5dc62. RC2 + #47, no estable.

## Metodología

El estudio compara el producto completo en su interfaz HTTP, no una operación de CPU aislada ni la velocidad intrínseca de Zig frente a PHP. Se fijó el código 2.9.1, 3.0.0 y el candidato 4.0 en desarrollo (RC2 más #47). El arnés vive únicamente en la rama bench/three-generations; no hay PR, merge ni publicación de versión.

Se utilizó un único servidor Samba 4.17.12 Debian por ejecución, con datos ficticios y autenticación alice de prueba. Los tres procesos HTTP comparten el espacio de red del contenedor Samba en una red Docker interna, sin puertos expuestos. El cliente curl entra en ese espacio mediante nsenter. La red es loopback: elimina variación WAN, no representa una LAN física o Internet. SMB2_02 a SMB3_11, firma obligatoria, sin SMB1 y sin seguir enlaces simbólicos.

Carpetas de 100 y 1.000 archivos; transferencias de 1 y 64 MiB de datos aleatorios idénticos dentro de cada ejecución; rutas separadas por versión. Un calentamiento no contado y 30 mediciones por listado, cinco por transferencia y borrado. Orden de versiones aleatorizado con semilla fija por repetición y solicitudes seriales. No se vació la caché del SO; la prueba representa uso caliente. Las comprobaciones de nombres exactos, SHA-256, existencia o ausencia y restauración están fuera del cronómetro.

curl time_total mide la respuesta HTTP completa; time_starttransfer, el primer byte de descarga. En PHP las subidas y borrados devuelven una redirección: no se mide cargar después el listado. La 4 devuelve JSON; las PHP devuelven HTML en listados y más bytes. No se mide renderizado, CSS, JS ni el tiempo completo percibido por el navegador. La latencia de subida al primer byte puede ser un 100 Continue y se excluye como indicador.

p50 es la mediana; p95 es el percentil por rango más próximo (en cinco muestras equivale al máximo). Las tasas son la mediana de tamaño/tiempo, en MiB/s (1 MiB = 1.048.576 bytes). Se rechazan respuestas incorrectas; no se convierten errores en ratios. Cgroup v2: memory.stat anon y memory.current muestreados cada 20 ms, incluyendo el proceso externo del legado; los máximos muestreados no son RSS exacta, pueden omitir picos más breves y el total incluye caché de archivos y memoria del kernel.

## Latencia (p50 / p95 · n, ms)

| Operación | 2.9.1 p50 / p95 · n | 3.0 p50 / p95 · n | 4.0-dev p50 / p95 · n |
| --- | --- | --- | --- |
| Listar 100 archivos | 34,4 / 37,1 · 30 | 31,8 / 37,8 · 30 | 6,4 / 7,4 · 30 |
| Listar 1.000 archivos | 1.133,2 / 1.140,3 · 30 | 204,2 / 249,6 · 30 | 21,1 / 23,6 · 30 |
| Descargar 1 MiB | 12.981,1 / 12.981,9 · 5 | 17,5 / 17,6 · 5 | 8,9 / 9,5 · 5 |
| Descargar 64 MiB | N/D (0) | 336,3 / 392,3 · 5 | 144,5 / 156,2 · 5 |
| Subir 1 MiB | 323,2 / 325,0 · 5 | 18,4 / 19,8 · 5 | 10,6 / 26,0 · 5 |
| Subir 64 MiB | 31.287,0 / 31.296,9 · 5 | 190,4 / 194,4 · 5 | 373,4 / 378,7 · 5 |
| Borrar 1 MiB | 28,0 / 31,0 · 5 | 12,5 / 12,9 · 5 | 14,6 / 17,8 · 5 |
| Borrar 64 MiB | 31,9 / 32,0 · 5 | 16,9 / 17,3 · 5 | 709,5 / 718,3 · 5 |

![Listados](listados.png)

## Caudal (MiB/s)

| Carga | 2.9.1 | 3.0 | 4.0-dev |
| --- | --- | --- | --- |
| Descargar 1 MiB | 0,08 | 57,11 | 112,21 |
| Descargar 64 MiB | N/D | 190,33 | 442,98 |
| Subir 1 MiB | 3,09 | 54,48 | 94,75 |
| Subir 64 MiB | 2,05 | 336,15 | 171,39 |

![Transferencias](transferencias.png)

### Primer byte de descarga (ms)

| Carga | 2.9.1 · PHP 5 | 3.0.0 · PHP 8 | 4.0-dev · Zig |
| --- | --- | --- | --- |
| Descargar 1 MiB | 12.979,16 | 16,15 | 7,88 |
| Descargar 64 MiB | N/D | 283,92 | 8,64 |

En 2.9.1, la descarga de 1 MiB solo fue válida usando caché local fría (opción documentada mediante subclase, sin modificar la fuente). La ruta directa devolvió 0 bytes y, aun con caché fría, la de 64 MiB falló: N/D. No son resultados de streaming histórico.

## Borrado y memoria

![Borrado](borrado.png)

| Métrica (MiB) | 2.9.1 · PHP 5 | 3.0.0 · PHP 8 | 4.0-dev · Zig |
| --- | --- | --- | --- |
| Anónima en reposo | 6,80 | 17,10 | 0,21 |
| Total en reposo | 11,02 | 19,18 | 0,77 |
| Pico anónima | 27,94 | 27,91 | 2,71 |
| Pico total | 101,18 | 99,29 | 69,50 |

![Memoria](memoria.png)

## Réplicas (ratio 3/4; >1 favorece 4)

| Run / CPU | Lista 1.000 | TTFB 64 MiB | Subida 64 MiB | Pico anon. |
| --- | --- | --- | --- | --- |
| 53004603317<br>AMD EPYC 7763 | 16,44× | 13,47× | 1,24× | 11,30× |
| 53004655592<br>AMD EPYC 9V74 | 13,73× | 30,56× | 0,52× | 10,24× |
| 53006022362<br>Intel XEON Platinum 8573C | 15,69× | 26,32× | 0,44× | 10,27× |
| 53006980785<br>Intel Xeon Platinum 8370C | 17,02× | 12,43× | 1,08× | 10,32× |
| 53008073279<br>Intel XEON Platinum 8573C | 16,50× | 29,98× | 0,44× | 10,44× |
| 53008939348<br>AMD EPYC 9V74 | 13,43× | 30,43× | 0,55× | 10,31× |
| 53010407858<br>AMD EPYC 9V45 96-Core Processor | 9,68× | 32,87× | 0,51× | 10,30× |

Los intentos 1–2 no instalaron el smbclient de Bullseye (404); PHP 7.4 del tercer intento no listó correctamente. Los intentos 4–5 usaron archivo Stretch pero tuvieron errores de firmas antiguas. La versión histórica funcionó con el archivo principal firmado y PHP5.6. No se modificó el código original. El control de run 53008939348 obtuvo listados/subidas/borrados históricos válidos pero descarga directa de cero bytes. No se incorpora como muestra válida.

## Conclusiones

1. El salto más sólido es la navegación: en 7 runners la 4 lista 1.000 archivos 9,68–17,02× más rápido frente a la 3, con ratios calculados en cada mismo runner. Frente a la 2.9.1, en el run de referencia la mejora es 53,7×. No atribuir íntegramente el factor a Zig: el volumen y formato de la respuesta, la arquitectura y el protocolo de acceso también cambian.

2. Las descargas de 64 MiB empiezan antes: primer byte 12,43–32,87× más rápido frente a la 3. En la 3 se crea primero un archivo temporal; en la 4 se transmite directamente. El tiempo total mejora de forma menos uniforme; una red real puede ser el límite. En 2.9.1, 1 MiB tardó aproximadamente 13 s usando el modo alternativo de caché y 64 MiB no se pudo validar.

3. Subida de 1 MiB: la 4 gana de forma consistente frente a la 3 (1,37–1,84×). En 64 MiB, en cambio, gana 2 de 7 ejecuciones; no se puede afirmar que todas las subidas sean más rápidas. El código de la 4 usa creación exclusiva y sincronización SMB antes del rename; la 3 delega el put de Icewind sin fsync explícito equivalente. Esta diferencia es una hipótesis de coste de durabilidad, no causalidad demostrada. Conviene perfilar la fase de escritura y la de flush separadamente, sin eliminar la protección.

4. El borrado no es funcionalmente equivalente: 2.9.1 y 3.0 eliminan el objeto; 4.0 guarda una copia local verificada, sincroniza y elimina por handle. Tras medir el borrado se recuperó cada archivo en la 4 y se comprobó su hash. Debe presentarse como coste de recuperabilidad, no como regresión del mismo algoritmo.

5. El pico de memoria anónima muestreada es 10,24–11,30× menor frente a la 3. La memoria total se reduce menos por la caché del sistema. Esto favorece el despliegue ligero, pero no permite extrapolar a concurrencia, NAS reales ni consumo del navegador.

6. Recomendación: priorizar una prueba de subida grande con almacenamiento controlado y desglose de tiempos, añadir una medición de concurrencia y probar sobre Windows SMB nativo antes de usar cifras comerciales universales. Mantener el enfoque de producto: acceso SMB local con un ejecutable, sin depender de PHP ni Docker. El presente informe documenta resultados de laboratorio, no una release estable ni una certificación.

## Evidencia y reproducción

Arnés: [rama bench/three-generations](https://github.com/vmvarela/smbwebclient/tree/bench/three-generations). Ejecutar `bash test/benchmark/run.sh` en runner Linux desechable con Docker, Zig 0.17.1, Python 3.11+ y RUNNER_TEMP. No fusionar ni desplegar el PHP histórico.

- [Run 53004603317](https://github.com/vmvarela/smbwebclient/actions/runs/53004603317) · AMD EPYC 7763 · [datos crudos](run-53004603317.zip)

- [Run 53004655592](https://github.com/vmvarela/smbwebclient/actions/runs/53004655592) · AMD EPYC 9V74 · [datos crudos](run-53004655592.zip)

- [Run 53006022362](https://github.com/vmvarela/smbwebclient/actions/runs/53006022362) · Intel XEON Platinum 8573C · [datos crudos](run-53006022362.zip)

- [Run 53006980785](https://github.com/vmvarela/smbwebclient/actions/runs/53006980785) · Intel Xeon Platinum 8370C · [datos crudos](run-53006980785.zip)

- [Run 53008073279](https://github.com/vmvarela/smbwebclient/actions/runs/53008073279) · Intel XEON Platinum 8573C · [datos crudos](run-53008073279.zip)

- [Run 53008939348](https://github.com/vmvarela/smbwebclient/actions/runs/53008939348) · AMD EPYC 9V74 · [datos crudos](run-53008939348.zip)

- [Run 53010407858](https://github.com/vmvarela/smbwebclient/actions/runs/53010407858) · AMD EPYC 9V45 96-Core Processor · [datos crudos](run-53010407858.zip)

Las muestras, entorno, hashes y diagnósticos completos están en los ZIPs. No se publicó release, no se creó PR y no se cambió código de producción.
