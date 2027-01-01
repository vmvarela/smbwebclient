"""Loopback HTTP header and small-body deadline regression, with no SMB server required."""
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

        def expire(waiting, start):
            drip = waiting[-1]
            while waiting:
                assert time.monotonic() - start < DEADLINE + 4, "Slow request did not expire"
                if drip in waiting:
                    try:
                        drip.sendall(b"x")
                    except (ConnectionResetError, ConnectionAbortedError, BrokenPipeError):
                        pass
                readable, _, _ = select.select(waiting, [], [], 0.25)
                for client in readable:
                    try:
                        assert client.recv(1) == b"", "Unexpected response to slow request"
                    except (ConnectionResetError, ConnectionAbortedError):
                        pass
                    assert time.monotonic() - start >= DEADLINE - 2, "Premature closure"
                    waiting.remove(client)

        # The body gets its own deadline after the header completes.
        body = connect()
        body.sendall(
            f"POST /api/login HTTP/1.1\r\nHost: {host}\r\n"
            "Content-Type: application/json\r\nContent-Length: 2\r\n"
            "Expect: 100-continue\r\nConnection: close\r\n".encode()
        )
        start = time.monotonic()
        waiting = []
        for _ in range(SLOTS - 1):
            client = connect()
            client.sendall(f"GET / HTTP/1.1\r\nHost: {host}\r\nX-Test: ".encode())
            waiting.append(client)

        time.sleep(DEADLINE / 2)
        body.sendall(b"\r\n")
        reader = stack.enter_context(body.makefile("rb"))
        assert reader.readline().startswith(b"HTTP/1.1 100 ")
        assert reader.readline() == b"\r\n"
        expire(waiting, start)
        body.sendall(b"{}")
        assert reader.readline().startswith(b"HTTP/1.1 400 ")
        reader.read()
        with opener.open(url, timeout=2) as response:
            assert response.status == 200
            response.read()

        # Saturate every connection slot with JSON and chunked form bodies.
        start = time.monotonic()
        waiting = []
        for index in range(SLOTS):
            client = connect()
            if index % 2:
                request = (
                    f"POST /api/download HTTP/1.1\r\nHost: {host}\r\n"
                    "Content-Type: application/x-www-form-urlencoded\r\n"
                    "Transfer-Encoding: chunked\r\nConnection: close\r\n\r\n400\r\nx"
                )
            else:
                request = (
                    f"POST /api/login HTTP/1.1\r\nHost: {host}\r\n"
                    "Content-Type: application/json\r\n"
                    "Content-Length: 1024\r\nConnection: close\r\n\r\n{"
                )
            client.sendall(request.encode())
            waiting.append(client)
        expire(waiting, start)
        with opener.open(url, timeout=2) as response:
            assert response.status == 200
    print("PASS absolute header and small-body deadlines, independent deadlines and slot recovery")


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
