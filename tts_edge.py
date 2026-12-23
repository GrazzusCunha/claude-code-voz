#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
Gera um MP3 com Edge Neural TTS (gratis, sem chave), forcando IPv4.

Motivo do IPv4: em algumas redes o caminho IPv6 ate o servidor de voz da
Microsoft (speech.platform.bing.com) reseta o handshake TLS. Forcando IPv4
o edge-tts volta a funcionar.

Uso:
    python tts_edge.py <voz> <rate> <saida.mp3> [arquivo_texto.txt]
    ex.: python tts_edge.py pt-BR-AntonioNeural +20% saida.mp3 texto.txt
Se o arquivo de texto nao for passado, le o texto da entrada padrao (stdin).
Texto sempre em UTF-8.
"""
import sys
import socket
import asyncio

import edge_tts

# --- forca IPv4: filtra o getaddrinfo para enderecos AF_INET ---
_orig_getaddrinfo = socket.getaddrinfo


def _ipv4_only(host, *args, **kwargs):
    res = _orig_getaddrinfo(host, *args, **kwargs)
    v4 = [r for r in res if r[0] == socket.AF_INET]
    return v4 or res


socket.getaddrinfo = _ipv4_only


async def _main():
    voice = sys.argv[1] if len(sys.argv) > 1 else "pt-BR-AntonioNeural"
    rate = sys.argv[2] if len(sys.argv) > 2 else "+0%"
    out = sys.argv[3] if len(sys.argv) > 3 else "saida.mp3"

    if len(sys.argv) > 4:
        with open(sys.argv[4], "r", encoding="utf-8") as fh:
            text = fh.read()
    else:
        text = sys.stdin.buffer.read().decode("utf-8", "ignore")
    text = text.strip()
    if not text:
        return

    communicate = edge_tts.Communicate(text, voice, rate=rate)
    await communicate.save(out)


if __name__ == "__main__":
    asyncio.run(_main())
