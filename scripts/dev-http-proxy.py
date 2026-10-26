#!/usr/bin/env python3
"""Temporary loopback-only HTTPS/SOCKS5 CONNECT proxies for manual Mercury testing.

No dependencies, TLS interception, certificates, or authentication. Logs only
destination host/port and byte counts, never URLs, headers, or request bodies.
Pandora's API and audio URLs use HTTPS. Plain HTTP forwarding is not supported.
Stop with Ctrl-C. Do not use this development tool as a production proxy.
"""

import argparse
import asyncio
import os
import ipaddress


async def forward(reader, writer, remote_reader, upstream, counts):
    async def relay(source, target, index):
        while chunk := await asyncio.wait_for(source.read(65536), 300):
            target.write(chunk)
            await target.drain()
            counts[index] += len(chunk)
    transfers = [asyncio.create_task(relay(reader, upstream, 0)),
                 asyncio.create_task(relay(remote_reader, writer, 1))]
    try:
        await asyncio.wait(transfers, return_when=asyncio.FIRST_COMPLETED)
    finally:
        for transfer in transfers:
            transfer.cancel()
        await asyncio.gather(*transfers, return_exceptions=True)


async def handle_socks(reader, writer):
    upstream = None
    destination = None
    counts = [0, 0]
    established = False
    try:
        version, count = await asyncio.wait_for(reader.readexactly(2), 15)
        methods = await asyncio.wait_for(reader.readexactly(count), 15)
        if version != 5 or 0 not in methods:
            writer.write(b"\x05\xff"); await writer.drain(); return
        writer.write(b"\x05\x00"); await writer.drain()
        version, command, reserved, kind = await asyncio.wait_for(reader.readexactly(4), 15)
        if version != 5 or command != 1 or reserved != 0:
            raise ValueError("Only SOCKS5 CONNECT is supported")
        if kind == 3:
            length = (await asyncio.wait_for(reader.readexactly(1), 15))[0]
            host = (await asyncio.wait_for(reader.readexactly(length), 15)).decode("ascii")
        elif kind in (1, 4):
            host = str(ipaddress.ip_address(await asyncio.wait_for(reader.readexactly(4 if kind == 1 else 16), 15)))
        else:
            raise ValueError("Unsupported SOCKS address")
        port = int.from_bytes(await asyncio.wait_for(reader.readexactly(2), 15), "big")
        if not host or not 1 <= port <= 65535:
            raise ValueError("Invalid destination")
        remote_reader, upstream = await asyncio.wait_for(asyncio.open_connection(host, port), 15)
        destination = f"{host}:{port}"
        print(f"SOCKS5 {destination} — opened", flush=True)
        writer.write(b"\x05\x00\x00\x01\x7f\x00\x00\x01\x00\x00")
        await writer.drain(); established = True
        await forward(reader, writer, remote_reader, upstream, counts)
    except (OSError, ValueError, UnicodeError, asyncio.TimeoutError, asyncio.IncompleteReadError):
        if not established:
            try:
                writer.write(b"\x05\x01\x00\x01\x00\x00\x00\x00\x00\x00")
                await writer.drain()
            except OSError:
                pass
    finally:
        for connection in (writer, upstream):
            if connection:
                connection.close()
                try:
                    await connection.wait_closed()
                except OSError:
                    pass
        if destination:
            print(f"SOCKS5 {destination} — closed; sent {counts[0]} bytes, received {counts[1]} bytes", flush=True)


async def handle(reader, writer):
    upstream = None
    destination = None
    counts = [0, 0]
    established = False
    try:
        header = await asyncio.wait_for(reader.readuntil(b"\r\n\r\n"), 15)
        method, authority, _ = header.split(b"\r\n", 1)[0].decode("ascii").split()
        if method != "CONNECT":
            writer.write(b"HTTP/1.1 405 Method Not Allowed\r\nConnection: close\r\nContent-Length: 0\r\n\r\n")
            await writer.drain()
            return
        host, port_text = authority.rsplit(":", 1)
        host = host.strip("[]")
        port = int(port_text)
        if not host or not 1 <= port <= 65535:
            raise ValueError("Invalid destination")
        remote_reader, upstream = await asyncio.wait_for(asyncio.open_connection(host, port), 15)
        destination = f"{host}:{port}"
        print(f"CONNECT {destination} — opened", flush=True)
        writer.write(b"HTTP/1.1 200 Connection Established\r\n\r\n")
        await writer.drain()
        established = True

        await forward(reader, writer, remote_reader, upstream, counts)
    except (OSError, ValueError, UnicodeError, asyncio.TimeoutError,
            asyncio.IncompleteReadError, asyncio.LimitOverrunError):
        if not established:
            try:
                writer.write(b"HTTP/1.1 502 Bad Gateway\r\nConnection: close\r\nContent-Length: 0\r\n\r\n")
                await writer.drain()
            except OSError:
                pass
    finally:
        for connection in (writer, upstream):
            if connection:
                connection.close()
                try:
                    await connection.wait_closed()
                except OSError:
                    pass
        if destination:
            print(f"CONNECT {destination} — closed; sent {counts[0]} bytes, received {counts[1]} bytes", flush=True)


async def main(port, socks_port=None):
    server = await asyncio.start_server(handle, "127.0.0.1", port, limit=65536)
    actual_port = server.sockets[0].getsockname()[1]
    print(f"Mercury test proxy — PID {os.getpid()} — Host 127.0.0.1 — Port {actual_port}", flush=True)
    print("CONNECT tunneling only; no certificates to install. Stop with Ctrl-C.", flush=True)
    async with server:
        if socks_port is not None:
            socks = await asyncio.start_server(handle_socks, "127.0.0.1", socks_port)
            print(f"SOCKS5 test proxy — Host 127.0.0.1 — Port {socks.sockets[0].getsockname()[1]}", flush=True)
            async with socks:
                await asyncio.gather(server.serve_forever(), socks.serve_forever())
        else:
            await server.serve_forever()


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--port", type=int, default=8899)
    parser.add_argument("--socks-port", type=int, help="Also run a loopback-only SOCKS5 CONNECT proxy")
    args = parser.parse_args()
    try:
        asyncio.run(main(args.port, args.socks_port))
    except KeyboardInterrupt:
        pass
