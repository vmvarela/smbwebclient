smbwebclient(1)

# NAME

smbwebclient - web-based SMB/CIFS file browser on loopback

# SYNOPSIS

*smbwebclient* [*serve*|*--discover*|*-h*|*--help*|*-V*|*--version*]

# DESCRIPTION

*smbwebclient* is a web-based file browser for SMB/CIFS network shares.
It is a single native binary (Zig) with an embedded web UI and a statically
linked libsmb2.

Running the binary with no arguments starts the server and opens the
default browser. The *serve* subcommand starts the server without opening
a browser. *--discover* searches the local network for SMB servers and
prints what it finds. *-h*/*--help* prints a short help text and
*-V*/*--version* prints the version; both exit immediately. Any other
arguments print the help text to standard error and exit with status 2.

The server listens on loopback only (*127.0.0.1*) and serves plain HTTP.
Press Ctrl-C to stop the server.

The binary prints a startup banner with its embedded version and the URL,
and a warning that HTTP is unencrypted.

# OPTIONS

(no subcommand)
	Start the HTTP server on *127.0.0.1* and open the default browser.

*serve*
	Start the HTTP server on *127.0.0.1* without opening a browser.

*--discover*
	Search the local network for SMB servers via mDNS/DNS-SD
	(the _smb._tcp service)
	and print the name and address of each one found. Servers that do
	not announce themselves are not listed; connect to them manually
	in the browser instead.

*-h*, *--help*
	Print a short help text to standard output and exit.

*-V*, *--version*
	Print the version string to standard output and exit.

# ENVIRONMENT

*SMBWEBCLIENT_PORT*
	TCP port to listen on (default: *8080*). Must be an integer in
	1\-65535; any other value prints an error and exits with status 2.
	The bind address is fixed to loopback.

# SECURITY

The server speaks unencrypted HTTP and listens on loopback only. Do not
expose it directly to the network. For HTTPS, terminate TLS in an external
reverse proxy (Caddy) in front of it; see *docs/https-proxy.md* in the
source repository (including its real-origin caveat). The proxy must
rewrite *Host* and *Origin* to the local loopback address and port.

# EXAMPLES

Start the server and open the browser:

	smbwebclient

Find SMB servers on the local network:

	smbwebclient --discover

Start the server on the default port without opening a browser:

	smbwebclient serve

Start the server on another port:

	SMBWEBCLIENT_PORT=18080 smbwebclient serve

# FILES

*/usr/share/doc/smbwebclient/copyright*
	MIT licence text on Debian packages.

*/usr/share/doc/smbwebclient/LICENCE-LGPL-2.1.txt*
	LGPL-2.1 licence of the statically linked libsmb2 on Debian packages.

*/usr/share/licenses/smbwebclient/*
	The same licence files on RPM and APK packages.

# LICENCE

*smbwebclient* is licensed under the MIT licence.
libsmb2 is licensed under LGPL-2.1.

# SEE ALSO

Repository documentation: *docs/https-proxy.md*, *docs/release.md* and
*docs/compat-matrix.md* at <https://github.com/vmvarela/smbwebclient>.
