"""Loopback HTTP header deadline regression, with no SMB server required."""
import contextlib
import os
from pathlib import Path
import select
import socket
import subprocess
import tempfile
import time
import urllib.request

DEADLINE = 10
SLOTS = 16
BINARY = Path("zig-out/bin/smbwebclient" + (".exe" if os.name == "nt" else ""))


def run(port):
    address = ("127.0.0.1", port)
    host = f"127.0.0.1:{port}"
    url = f"http://{host}/"
    opener = urllib.request.build_opener(urllib.request.ProxyHandler({}))
    for _ in range(50):
        try:
            with opener.open(url, timeout=1) as response:
                assert response.status == 200
                response.read()
            break
        except OSError:
            time.sleep(0.1)
    else:
        raise AssertionError("HTTP server did not start")

    with contextlib.ExitStack() as stack:
        def connect():
            return stack.enter_context(socket.create_connection(address, timeout=2))

        # A complete header received before the deadline must not impose that
        # deadline on the request body. Expect/Continue proves routing started.
        body = connect()
        body.sendall(
            f"POST /api/login HTTP/1.1\r\nHost: {host}\r\n"
            "Content-Type: application/json\r\nContent-Length: 2\r\n"
            "Expect: 100-continue\r\nConnection: close\r\n\r\n".encode()
        )
        reader = stack.enter_context(body.makefile("rb"))
        assert reader.readline().startswith(b"HTTP/1.1 100 ")
        assert reader.readline() == b"\r\n"

        # Fill the other slots with incomplete headers, one making progress.
        start = time.monotonic()
        waiting = []
        for _ in range(SLOTS - 1):
            client = connect()
            client.sendall(f"GET / HTTP/1.1\r\nHost: {host}\r\nX-Test: ".encode())
            waiting.append(client)
        drip = waiting[-1]
        while waiting:
            elapsed = time.monotonic() - start
            assert elapsed < DEADLINE + 4, "Incomplete header did not expire"
            if drip in waiting:
                try:
                    drip.sendall(b"x")
                except (ConnectionResetError, ConnectionAbortedError, BrokenPipeError):
                    pass
            readable, _, _ = select.select(waiting, [], [], 0.25)
            for client in readable:
                try:
                    assert client.recv(1) == b"", "Unexpected response to incomplete header"
                except (ConnectionResetError, ConnectionAbortedError):
                    pass
                assert time.monotonic() - start >= DEADLINE - 2, "Premature closure"
                waiting.remove(client)

        # The body can still be read after the header deadline, and freed
        # connection slots serve ordinary requests again.
        body.sendall(b"{}")
        assert reader.readline().startswith(b"HTTP/1.1 400 ")
        with opener.open(url, timeout=2) as response:
            assert response.status == 200
    print("PASS absolute header deadline, slot recovery and unaffected body")


if __name__ == "__main__":
    with socket.socket() as listener:
        listener.bind(("127.0.0.1", 0))
        port = listener.getsockname()[1]
    with tempfile.TemporaryDirectory() as root:
        log = Path(root) / "server.log"
        with log.open("wb") as output:
            server = subprocess.Popen(
                [str(BINARY.resolve()), "serve"],
                env={**os.environ, "SMBWEBCLIENT_PORT": str(port),
                     "SMBWEBCLIENT_TRASH_DIR": str(Path(root) / "trash")},
                stdout=output, stderr=subprocess.STDOUT,
            )
            try:
                run(port)
            except Exception:
                print(log.read_text(errors="replace"))
                raise
            finally:
                server.terminate()
                try:
                    server.wait(timeout=5)
                except subprocess.TimeoutExpired:
                    server.kill()
                    server.wait()
