#!/usr/bin/env python3
"""O mesmo arquivo trocado duas vezes e desfeito volta ao original.

Rodar: python3 dev/test_troca_por_melhor.py (não mexe na biblioteca de verdade).
"""
import json
import os
import sys
import tempfile
from pathlib import Path

base = Path(tempfile.mkdtemp(prefix="bk-troca-"))
os.environ["BK_LIXO"] = str(base / "lixo")  # lido ao importar
sys.path.insert(0, str(Path(__file__).parent))
import troca_por_melhor as t  # noqa: E402

bib = base / "Music"
song = bib / "Artista" / "Album" / "Song.mp3"
song.parent.mkdir(parents=True)
song.write_bytes(b"A original")
registro = []

# 1ª troca: MP3 melhor com o mesmo nome.
g1 = t.guarda_no_lixo(song, bib)
song.write_bytes(b"B do meio")
registro.append({"guardada": str(g1), "lugar": str(song), "novo": str(song)})
# 2ª troca do mesmo arquivo: agora FLAC.
g2 = t.guarda_no_lixo(song, bib)
flac = song.with_suffix(".flac")
flac.write_bytes(b"C nova")
registro.append({"guardada": str(g2), "lugar": str(song), "novo": str(flac)})

assert g1 != g2, "a 2ª troca sobrescreveu o original guardado"
assert g1.read_bytes() == b"A original"

t.LIXO.mkdir(parents=True, exist_ok=True)
(t.LIXO / "trocas.json").write_text(json.dumps(registro))
t.desfazer()
assert song.read_bytes() == b"A original", song.read_bytes()
assert not flac.exists(), "a nova ficou na biblioteca depois de desfazer"
print("ok: duas trocas desfeitas devolvem o original")
