#!/usr/bin/env python3
"""Troca as músicas com perda da biblioteca pela versão sem perda, baixada pelo Antra.

O Antra só baixa a partir de link, então o trabalho é em etapas:

  1. **varrer** — acha na biblioteca o que é MP3/AAC (com perda).
  2. **links** — acha cada uma no Deezer pelo ISRC (a etiqueta que identifica
     a gravação exata); sem ISRC, por artista + título com a duração batendo.
  3. **baixar** — entrega os links ao motor do Antra, sem a janela, e confere
     cada FLAC antes de trocar: tem que ser sem perda de verdade (um MP3
     convertido para FLAC não tem nada acima do corte do MP3) e tem que ser a
     mesma gravação (impressão digital do som e duração, a mesma régua do
     troca_por_melhor). Passou: a antiga vai para o lixo e a nova entra no
     lugar dela, só trocando a extensão.
  4. **navidrome** — relê a biblioteca e passa estrela, plays e lugar nas
     playlists das antigas para as novas.

O motor do Antra processa um link por vez; as vagas paralelas dele só servem
dentro de uma playlist. Por isso rodam [TRABALHADORES] cópias dele, cada uma
com uma vaga — o mesmo número de downloads simultâneos que a chave de apoiador
dá na janela, nem um a mais: os servidores são de uma pessoa só e as contas de
streaming deles são banidas se apertar.

NADA É APAGADO: a antiga vai para o lixo com o registro do troca_por_melhor,
então `BK_LIXO=<lixo> ./dev/troca_por_melhor.py --desfazer` devolve tudo.
O que veio e não serviu fica em `sobras/` para conferir.

Pode parar com Ctrl+C a qualquer hora: o estado de cada música fica em
`estado.json` e a próxima rodada continua de onde parou.

Uso:
    ./dev/melhora_qualidade.py              # tudo, até acabar (no teto de 24 h, espera e segue)
    ./dev/melhora_qualidade.py varrer
    ./dev/melhora_qualidade.py links
    ./dev/melhora_qualidade.py baixar [--quantas N]
    ./dev/melhora_qualidade.py navidrome
    ./dev/melhora_qualidade.py situacao
"""
from __future__ import annotations

import argparse
import fcntl
import glob
import json
import os
import queue
import re
import shutil
import subprocess
import sys
import threading
import time
import unicodedata
import urllib.error
import urllib.parse
import urllib.request
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

import numpy as np

PASTA = Path(os.environ.get("BK_MELHORA", "/media/thieggs/RAID0/antra-melhora"))
LIXO = PASTA / "lixo"
# O troca_por_melhor lê a pasta de lixo ao ser importado.
os.environ["BK_LIXO"] = str(LIXO)
sys.path.insert(0, str(Path(__file__).parent))
from troca_por_melhor import (  # noqa: E402  (mesma régua de "é a mesma música")
    BIBLIOTECA, DESLOCAMENTO_MESMO_NOME, ERRO_COM_MESMO_NOME, ERRO_MAXIMO, PLAYLISTS,
    SEGUNDOS_DE_FOLGA, SEGUNDOS_DE_FOLGA_MESMO_NOME, diferenca, guarda_no_lixo, impressao, titulos)

ESTADO = PASTA / "estado.json"
ENTRADA = PASTA / "entrada"
SOBRAS = PASTA / "sobras"
# A config dos trabalhadores leva a chave do Antra: fica fora do RAID, só para o usuário.
PRIVADO = Path.home() / ".local/share/bk-melhora"
ANTRA = Path.home() / ".local/share/Antra"
COM_PERDA = {".mp3", ".aac", ".m4a", ".ogg", ".opus", ".wma"}
AUDIO = COM_PERDA | {".flac", ".wav", ".alac", ".aiff"}

TRABALHADORES = 4
POR_TRABALHADOR = 12
# Teto próprio por 24 h: a conta mostra `tracks_limit` 2000. Hoje o servidor
# não aplica, mas é o número que o dono deu — ficar abaixo dele.
TETO_DIA = 2000
# O Antra espera até 240 s calado quando o servidor do Tidal está cheio, e
# repete. Com 90 s ele desiste antes e tenta a próxima fonte.
ESPERA_TIDAL = 90
# Sem dizer nada por tanto tempo, o trabalhador travou.
SEM_SINAL = 600
# Tentativas de baixar a mesma música, contando rodadas diferentes.
TENTATIVAS = 3
# Um MP3 corta os agudos: acima do corte sobra quase nada. O de 128k corta em
# ~16 kHz, o de 320k em ~19,5 kHz. Medido em FLAC de verdade, de uma faixa para
# a seguinte (14–15,5 → 16,5–18,5 → 19,5–21 kHz) a queda é de 5–12 dB; em MP3
# convertido, 36–47 dB no degrau do corte.
QUEDA_SUSPEITA = 25.0
DEEZER_POR_SEGUNDO = 8  # o Deezer aceita 50 a cada 5 s
# FLAC de 24 bits ocupa 2–4 vezes o de 16: parar antes de encher o RAID.
ESPACO_MINIMO = 40 * 10**9


# ── estado ──────────────────────────────────────────────────────────────────

def carrega() -> dict:
    try:
        return json.loads(ESTADO.read_text())
    except FileNotFoundError:
        return {"musicas": {}, "baixadas": []}


def salva(e: dict) -> None:
    PASTA.mkdir(parents=True, exist_ok=True)
    tmp = ESTADO.with_suffix(".tmp")
    tmp.write_text(json.dumps(e, ensure_ascii=False, indent=1))
    tmp.replace(ESTADO)


def baixadas_hoje(e: dict) -> int:
    limite = time.time() - 86400
    e["baixadas"] = [t for t in e["baixadas"] if t > limite]
    return len(e["baixadas"])


def nome(m: dict) -> str:
    return f"{m.get('artista') or '?'} - {m.get('titulo') or '?'}"


# ── 1. varrer ───────────────────────────────────────────────────────────────

def sonda(caminho: Path) -> dict | None:
    try:
        p = subprocess.run(
            ["ffprobe", "-v", "error", "-select_streams", "a:0", "-show_entries",
             "stream=codec_name,bit_rate,bits_per_raw_sample,sample_rate:format=bit_rate,duration:format_tags",
             "-of", "json", str(caminho)], capture_output=True, text=True, timeout=60)
        d = json.loads(p.stdout)
        s = (d.get("streams") or [None])[0]
        if not s:
            return None
        f = d.get("format", {})
        t = {k.lower(): v for k, v in (f.get("tags") or {}).items()}
        return {"codec": s.get("codec_name"), "kbps": int(s.get("bit_rate") or f.get("bit_rate") or 0) // 1000,
                "bits": int(s.get("bits_per_raw_sample") or 0), "hz": int(s.get("sample_rate") or 0),
                "dur": float(f.get("duration") or 0), "isrc": (t.get("isrc") or t.get("tsrc") or "").strip(),
                "artista": t.get("artist") or "", "titulo": t.get("title") or "", "album": t.get("album") or ""}
    except Exception:
        return None


def varrer(e: dict) -> None:
    print("1/4 · varrendo a biblioteca atrás de MP3/AAC…", flush=True)
    # RAID desmontado: a pasta vem vazia e, sem isso, tudo vira "sumiu" para sempre.
    if not BIBLIOTECA.is_dir() or not any(BIBLIOTECA.iterdir()):
        sys.exit(f"biblioteca vazia ou sem montar: {BIBLIOTECA}")
    arquivos = [p for p in BIBLIOTECA.rglob("*") if p.is_file() and p.suffix.lower() in COM_PERDA
                and PLAYLISTS not in p.relative_to(BIBLIOTECA).parts[:1]]
    ms = e["musicas"]
    novos = [p for p in arquivos if str(p.relative_to(BIBLIOTECA)) not in ms]
    with ThreadPoolExecutor(max_workers=3) as pool:
        for i, (p, s) in enumerate(zip(novos, pool.map(sonda, novos)), 1):
            rel = str(p.relative_to(BIBLIOTECA))
            if s is None:
                ms[rel] = {"situacao": "ilegivel"}
            elif s["codec"] == "alac":
                continue  # .m4a sem perda: não tem o que melhorar
            else:
                ms[rel] = {k: s[k] for k in ("isrc", "artista", "titulo", "album", "dur", "kbps")}
                ms[rel]["situacao"] = "pendente"
            if i % 500 == 0:
                print(f"  {i}/{len(novos)}", flush=True)
    existem = {str(p.relative_to(BIBLIOTECA)) for p in arquivos}
    for rel, m in ms.items():
        if rel not in existem and m["situacao"] not in ("trocada", "sumiu"):
            m["situacao"] = "sumiu"
    salva(e)
    print(f"  {sum(1 for m in ms.values() if m['situacao'] not in ('trocada', 'sumiu'))} com perda na biblioteca",
          flush=True)


# ── 2. links ────────────────────────────────────────────────────────────────

_ultima = [0.0]
_trava = threading.Lock()


def deezer(caminho: str) -> dict | None:
    for tentativa in range(5):
        with _trava:  # ritmo único para todos os fios
            espera = _ultima[0] + 1 / DEEZER_POR_SEGUNDO - time.time()
            if espera > 0:
                time.sleep(espera)
            _ultima[0] = time.time()
        try:
            r = urllib.request.Request("https://api.deezer.com/" + caminho, headers={"User-Agent": "bk-melhora/1"})
            with urllib.request.urlopen(r, timeout=15) as resp:
                d = json.loads(resp.read())
        except (urllib.error.URLError, TimeoutError, json.JSONDecodeError):
            time.sleep(2 * (tentativa + 1))
            continue
        if isinstance(d, dict) and d.get("error"):
            if d["error"].get("code") == 4:  # passou da cota: esperar a janela de 5 s
                time.sleep(5)
                continue
            return None
        return d
    # Sem resposta nenhuma (rede ou cota): não é "não achou", então não vira sem_link.
    raise OSError("Deezer não respondeu")


def simples(s: str) -> str:
    s = unicodedata.normalize("NFKD", (s or "").lower())
    s = "".join(c for c in s if not unicodedata.combining(c))
    s = re.sub(r"[(\[].*?(feat|ft|with)\b.*?[)\]]|\b(feat|ft)\b.*", "", s)
    return re.sub(r"[^a-z0-9]", "", s)


def acha_link(m: dict) -> str | None:
    dur = m.get("dur") or 0
    if m.get("isrc"):
        d = deezer("track/isrc:" + urllib.parse.quote(m["isrc"]))
        if d and d.get("link") and (not dur or abs(d.get("duration", 0) - dur) <= SEGUNDOS_DE_FOLGA):
            return d["link"]
    if not (m.get("artista") and m.get("titulo")):
        return None
    artista = re.split(r"[;,&/]| feat\.? | ft\.? ", m["artista"])[0].strip()
    q = f'artist:"{artista}" track:"{m["titulo"]}"'
    d = deezer("search?limit=10&q=" + urllib.parse.quote(q))
    alvo = simples(m["titulo"])
    for r in (d or {}).get("data", []):
        if abs(r.get("duration", 0) - dur) <= 3 and simples(r.get("title")) == alvo:
            return r.get("link")
    return None


SEM_REDE = object()


def acha_sem_rede(m: dict, parar: threading.Event):
    if parar.is_set():
        return SEM_REDE
    try:
        return acha_link(m)
    except OSError:
        parar.set()
        return SEM_REDE


def links(e: dict) -> None:
    fila = [(rel, m) for rel, m in e["musicas"].items() if m["situacao"] == "pendente"]
    print(f"2/4 · achando o link de {len(fila)} músicas no Deezer…", flush=True)
    achou = 0
    parar = threading.Event()
    with ThreadPoolExecutor(max_workers=3) as pool:
        for i, ((rel, m), link) in enumerate(zip(fila, pool.map(lambda t: acha_sem_rede(t[1], parar), fila)), 1):
            if link is SEM_REDE:
                print("  sem resposta do Deezer; as que faltam ficam pendentes para a próxima", flush=True)
                break  # o resto continua "pendente", não vira sem_link
            if link:
                m["link"], m["situacao"] = link, "link"
                achou += 1
            else:
                m["situacao"] = "sem_link"
            if i % 200 == 0:
                salva(e)
                print(f"  {i}/{len(fila)} · {achou} achadas", flush=True)
    # O mesmo MP3 em duas pastas dá o mesmo link: baixa uma vez só, e a outra
    # cópia fica para o limpa_repetidas.
    dono: dict[str, str] = {}
    for rel, m in sorted(e["musicas"].items()):
        if m.get("link") and m["situacao"] in ("link", "falhou"):
            if m["link"] in dono:
                m["situacao"], m["motivo"] = "repetida", f"mesma música que {dono[m['link']]}"
            else:
                dono[m["link"]] = rel
    salva(e)
    print(f"  achadas {achou} de {len(fila)}", flush=True)


# ── 3. baixar, conferir e trocar ────────────────────────────────────────────

def chave() -> tuple[str, bool | None]:
    """A chave do Antra e se o servidor diz que é de apoiador (None: não respondeu)."""
    k = (json.loads((ANTRA / "config.json").read_text()).get("antra_api_key") or "").strip()
    if not k or k.startswith("at_"):
        return "", False
    r = urllib.request.Request("https://tidal.anandserver.cfd/api/keys/validate",
                               headers={"X-API-Key": k, "User-Agent": "Antra/1.0"})
    # O servidor engasga às vezes (uma resposta em 0,3 s, a seguinte estoura 15 s):
    # tempo esgotado não é "não é apoiador".
    for tentativa in range(5):
        try:
            with urllib.request.urlopen(r, timeout=30) as resp:
                return k, bool(json.loads(resp.read()).get("is_supporter"))
        except urllib.error.HTTPError as erro:
            if erro.code in (401, 403):
                return k, False
        except Exception:
            pass
        time.sleep(10 * (tentativa + 1))
    return k, None


def busca_isrc(servico: str, m: dict, key: str) -> str | None:
    """Id da faixa no Qobuz ou no Tidal, pelo ISRC, no servidor do Antra.

    "" = não tem lá; None = o servidor não respondeu (ele engasga às vezes, e
    isso não pode virar "não existe" para sempre).
    """
    if not m.get("isrc"):
        return ""
    r = urllib.request.Request(
        f"https://{servico}.anandserver.cfd/api/search/isrc/{urllib.parse.quote(m['isrc'])}",
        headers={"X-API-Key": key, "User-Agent": "Antra/1.0", "Accept": "application/json"})
    for tentativa in range(3):
        try:
            with urllib.request.urlopen(r, timeout=30) as resp:
                d = json.loads(resp.read())
            achado = d.get("track_id") or d.get("id")
            dur = (d.get("duration_ms") or 0) / 1000
            # O Tidal não diz a duração; quem garante a música certa é a impressão do som.
            if achado and (not dur or not m.get("dur") or abs(dur - m["dur"]) <= SEGUNDOS_DE_FOLGA):
                return str(achado)
            return ""
        except urllib.error.HTTPError as erro:
            if erro.code in (400, 404):
                return ""
        except Exception:
            pass
        time.sleep(3 * (tentativa + 1))
    return None


def escolhe_link(m: dict, key: str) -> None:
    """O link entregue ao Antra decide de onde ele baixa. Link do Deezer só
    baixa do servidor do Deezer (lento, cortando no meio da transferência);
    link do Qobuz tenta o Qobuz e, se falhar, Tidal, Apple e Amazon; link do
    Tidal só o Tidal, que é o mais firme deles."""
    for servico in ("qobuz", "tidal"):
        if servico not in m:
            achado = busca_isrc(servico, m, key)
            if achado is not None:
                m[servico] = achado
        if m.get(servico):
            return


def endereco(m: dict) -> str:
    if m.get("qobuz"):
        return f"https://open.qobuz.com/track/{m['qobuz']}"
    if m.get("tidal"):
        return f"https://tidal.com/browse/track/{m['tidal']}"
    return m["link"]


def motor() -> str:
    achados = sorted(glob.glob(str(ANTRA / "runtime/backend/*/AntraBackend")), key=os.path.getmtime)
    if not achados:
        sys.exit("não achei o motor do Antra: abra o Antra uma vez pela janela")
    return achados[-1]


def prepara_trabalhador(k: int, pasta: Path) -> tuple[Path, dict]:
    """Casa própria para cada cópia do motor: os caches dele são arquivos
    soltos no HOME, e quatro processos escrevendo o mesmo JSON o estragam."""
    casa = PRIVADO / f"t{k}"
    dados = casa / "home/.local/share/Antra"
    dados.mkdir(parents=True, exist_ok=True)
    os.chmod(PRIVADO, 0o700)
    manifesto = ANTRA / "endpoint_manifest_cache.json"
    if manifesto.exists():
        shutil.copy2(manifesto, dados / manifesto.name)
    cfg = json.loads((ANTRA / "config.json").read_text())
    # strict_matching: sem ele o Antra aceita do Tidal outra música com o mesmo
    # ISRC errado (visto: "Situações" virou "Mensajero", 12 s mais longa).
    cfg.update(download_path=str(pasta), output_format="flac", tracked_playlists=[], auto_sync_enabled=False,
               max_retries=2, save_cover_art_sidecar=False, fetch_lyrics=True, strict_matching=True)
    arq = casa / "config.json"
    arq.write_text(json.dumps(cfg, indent=2))
    os.chmod(arq, 0o600)
    env = {**os.environ, "HOME": str(casa / "home"), "XDG_DATA_HOME": str(casa / "home/.local/share"),
           "XDG_CACHE_HOME": str(casa / "home/.cache"), "XDG_CONFIG_HOME": str(casa / "home/.config"),
           "PYTHONUTF8": "1", "ANTRA_MAX_WORKERS": "1", "ANTRA_TIDAL_RELAY_READ_TIMEOUT": str(ESPERA_TIDAL)}
    return arq, env


def parece_mp3(caminho: Path) -> tuple[float, int] | None:
    """O maior degrau de agudos, em dB, entre faixas vizinhas acima de 14 kHz,
    e onde ele está: 0 = corte em ~16 kHz (MP3 128k), 1 = em ~19,5 kHz (320k)."""
    p = subprocess.run(["ffmpeg", "-nostdin", "-v", "error", "-ss", "30", "-t", "60", "-i", str(caminho),
                        "-ac", "1", "-ar", "44100", "-f", "f32le", "-"],
                       capture_output=True, stdin=subprocess.DEVNULL, timeout=120)
    x = np.frombuffer(p.stdout, dtype=np.float32)
    n = 8192
    if len(x) < n * 20:  # música curta: mede o que tiver desde o começo
        p = subprocess.run(["ffmpeg", "-nostdin", "-v", "error", "-i", str(caminho), "-ac", "1", "-ar", "44100",
                            "-f", "f32le", "-"], capture_output=True, stdin=subprocess.DEVNULL, timeout=120)
        x = np.frombuffer(p.stdout, dtype=np.float32)
    if len(x) < n * 4:
        return None
    quadros = x[: len(x) // n * n].reshape(-1, n) * np.hanning(n)
    db = 10 * np.log10((np.abs(np.fft.rfft(quadros, axis=1)) ** 2).mean(axis=0) + 1e-20)
    f = np.fft.rfftfreq(n, 1 / 44100)
    banda = [db[(f >= a) & (f < b)].mean() for a, b in ((14000, 15500), (16500, 18500), (19500, 21000))]
    degraus = [banda[0] - banda[1], banda[1] - banda[2]]
    onde = int(np.argmax(degraus))
    return float(degraus[onde]), onde


def guarda_sobra(arq: Path, motivo: str) -> None:
    SOBRAS.mkdir(parents=True, exist_ok=True)
    destino = SOBRAS / arq.name
    n = 2
    while destino.exists():
        destino = SOBRAS / f"{arq.stem} ({n}){arq.suffix}"
        n += 1
    shutil.move(str(arq), str(destino))
    with (SOBRAS / "motivos.txt").open("a") as f:
        f.write(f"{destino.name}\t{motivo}\n")


def registra_troca(guardada: Path, lugar: Path, novo: Path) -> None:
    """No mesmo formato do troca_por_melhor: o --desfazer e o --migrar-navidrome dele servem."""
    reg = LIXO / "trocas.json"
    trocas = json.loads(reg.read_text()) if reg.exists() else []
    trocas.append({"guardada": str(guardada), "lugar": str(lugar), "novo": str(novo)})
    tmp = reg.with_suffix(".tmp")
    tmp.write_text(json.dumps(trocas, indent=1, ensure_ascii=False))
    tmp.replace(reg)


def confere_e_troca(rel: str, m: dict, novo: Path) -> str:
    """Devolve o que aconteceu, para o painel."""
    velho = BIBLIOTECA / rel
    if not velho.exists():
        m["situacao"] = "sumiu"
        guarda_sobra(novo, "a antiga sumiu da biblioteca")
        return "a antiga sumiu da biblioteca"
    s = sonda(novo)
    if not s or s["codec"] not in ("flac", "alac"):
        m["situacao"], m["motivo"] = "sem_troca", f"veio {s and s['codec']}"
        guarda_sobra(novo, m["motivo"])
        return m["motivo"]
    # Tem música que o próprio streaming só tem a partir de um MP3. Se esse MP3
    # era de 320k e o nosso é de 128k, ainda é melhora; se era de 128k, não.
    agudos = parece_mp3(novo)
    obs = ""
    if agudos and agudos[0] > QUEDA_SUSPEITA:
        if agudos[1] == 1 and (m.get("kbps") or 0) < 256:
            obs = " (o streaming só tem de um MP3 320k, ainda é melhor que o seu)"
        else:
            m["situacao"], m["motivo"] = "sem_troca", f"parece MP3 convertido (agudos caem {agudos[0]:.0f} dB)"
            guarda_sobra(novo, m["motivo"])
            return m["motivo"]
    fv, fn = impressao(velho), impressao(novo)
    if not fv or not fn:
        m["situacao"], m["motivo"] = "sem_troca", "não deu para tirar a impressão do som"
        guarda_sobra(novo, m["motivo"])
        return m["motivo"]
    titulo = simples(m.get("titulo"))
    mesmo_nome = bool(titulos(velho) & titulos(novo)) or bool(titulo and titulo == simples(s["titulo"]))
    a, b = np.array(fv[0], dtype=np.uint32), np.array(fn[0], dtype=np.uint32)
    erro = diferenca(a, b, DESLOCAMENTO_MESMO_NOME if mesmo_nome else 8)
    folga = abs(fv[1] - fn[1])
    if not ((erro <= ERRO_MAXIMO and folga <= SEGUNDOS_DE_FOLGA)
            or (mesmo_nome and erro <= ERRO_COM_MESMO_NOME and folga <= SEGUNDOS_DE_FOLGA_MESMO_NOME)):
        m["situacao"], m["motivo"] = "sem_troca", f"outra gravação (som {erro:.0%} diferente, {folga:.0f}s)"
        guarda_sobra(novo, m["motivo"])
        return m["motivo"]

    # A nova entra no lugar exato da antiga, só trocando a extensão: o
    # Navidrome mantém o álbum. Nome em NFD não casa com linha de playlist.
    destino = velho.with_suffix(novo.suffix.lower())
    destino = destino.with_name(unicodedata.normalize("NFC", destino.name))
    n = 2
    while destino.exists() and destino != velho:
        destino = destino.with_name(f"{velho.stem} ({n}){novo.suffix.lower()}")
        n += 1
    guardada = guarda_no_lixo(velho, BIBLIOTECA)
    shutil.move(str(novo), str(destino))
    # Letra: a antiga continua valendo se o nome não mudou; senão vai a que veio.
    letra_nova, letra_velha = novo.with_suffix(".lrc"), velho.with_suffix(".lrc")
    if letra_nova.exists() and not destino.with_suffix(".lrc").exists():
        shutil.move(str(letra_nova), str(destino.with_suffix(".lrc")))
    elif letra_velha.exists() and destino.stem != velho.stem:
        shutil.copy2(letra_velha, destino.with_suffix(".lrc"))
    registra_troca(guardada, velho, destino)
    m["situacao"], m["novo"] = "trocada", str(destino.relative_to(BIBLIOTECA))
    m.pop("motivo", None)
    if obs:
        m["obs"] = obs.strip(" ()")
    return f"trocada · {m.get('kbps', '?')}k → FLAC {s['bits'] or 16}-bit/{s['hz'] // 1000}kHz{obs}"


def audios(pasta: Path) -> set[Path]:
    return {p for p in pasta.rglob("*") if p.is_file() and p.suffix.lower() in AUDIO}


def lote(e: dict, itens: list[tuple[str, dict]], num: int, key: str, vagas: int, painel) -> bool:
    """Um lote: até `vagas` cópias do motor, cada uma com a sua parte dos links.
    Devolve False se o usuário mandou parar."""
    base = ENTRADA / f"lote-{num}"
    partes = [itens[k::vagas] for k in range(vagas)]
    fila: queue.Queue = queue.Queue()
    procs, atual, ultimo_sinal, ultimo_erro, vistos = {}, {}, {}, {}, {}
    with ThreadPoolExecutor(max_workers=2) as pool:
        list(pool.map(lambda m: escolhe_link(m, key), [m for _, m in itens]))
    por_link = {endereco(m): (rel, m) for rel, m in itens}
    for k, parte in enumerate(partes):
        if not parte:
            continue
        pasta = base / f"t{k}"
        pasta.mkdir(parents=True, exist_ok=True)
        cfg, env = prepara_trabalhador(k, pasta)
        if key:
            env["ANTRA_MIRROR_API_KEY"] = key
        p = subprocess.Popen(["nice", "-n", "10", motor(), *[endereco(m) for _, m in parte], "--config", str(cfg)],
                             stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, stdin=subprocess.DEVNULL,
                             env=env, cwd=str(cfg.parent), text=True, encoding="utf-8", errors="replace")
        procs[k] = (p, pasta)
        ultimo_sinal[k], vistos[k] = time.time(), set()

        def le(k=k, p=p, pasta=pasta):
            # O que o motor disse, com hora, para entender depois onde o tempo vai.
            (PASTA / "motores").mkdir(exist_ok=True)
            with (PASTA / "motores" / f"lote-{num}-t{k}.log").open("a") as diario:
                for linha in p.stdout:
                    diario.write(f"{time.strftime('%H:%M:%S')} {linha}")
                    diario.flush()
                    # A foto da pasta tem de ser tirada já: logo depois do resumo
                    # o motor começa a baixar a próxima ali dentro, e quem lê a
                    # fila pode estar ocupado conferindo outra.
                    foto = audios(pasta) if '"playlist_summary"' in linha else None
                    fila.put((k, linha, foto))
            fila.put((k, None, None))
        threading.Thread(target=le, daemon=True).start()

    vivos, resolvidos = set(procs), set()
    try:
        while vivos:
            try:
                k, linha, foto = fila.get(timeout=30)
            except queue.Empty:
                for k in list(vivos):
                    if time.time() - ultimo_sinal[k] > SEM_SINAL:
                        procs[k][0].kill()
                        ultimo_erro[k] = f"travou (sem resposta por {SEM_SINAL // 60} min)"
                continue
            ultimo_sinal[k] = time.time()
            if linha is None:
                vivos.discard(k)
                continue
            try:
                d = json.loads(linha)
            except json.JSONDecodeError:
                continue
            tipo = d.get("type")
            if tipo == "log" and "Syncing playlist to library:" in d.get("message", ""):
                atual[k] = d["message"].rsplit(" ", 1)[-1]
            elif tipo == "event" and d.get("name") == "track_failed":
                ultimo_erro[k] = (d["payload"].get("error") or "falhou")[:200]
            elif tipo == "log" and d.get("level") == "error":
                ultimo_erro[k] = d.get("message", "")[:200]
            elif tipo == "playlist_summary":
                url = d.get("url") or atual.get(k)
                if url not in por_link:
                    continue
                rel, m = por_link[url]
                resolvidos.add(url)
                chegaram = sorted(foto - vistos[k], key=lambda p: p.stat().st_mtime)
                vistos[k] |= foto
                if d.get("downloaded") and chegaram:
                    e["baixadas"].append(time.time())
                    novo = chegaram[-1]
                    for extra in chegaram[:-1]:
                        guarda_sobra(extra, f"veio a mais com {nome(m)}")
                    painel(confere_e_troca(rel, m, novo), m)
                else:
                    m["tentativas"] = m.get("tentativas", 0) + 1
                    m["motivo"] = d.get("error") or ultimo_erro.get(k) or "o Antra não achou"
                    m["situacao"] = "falhou" if m["tentativas"] < TENTATIVAS else "desistiu"
                    if m["tentativas"] == TENTATIVAS - 1:
                        # Última chance pelo outro caminho: quem foi pelo Qobuz
                        # tenta o Tidal, quem foi pelo Tidal tenta o Deezer.
                        m["qobuz" if m.get("qobuz") else "tidal"] = ""
                    painel(f"não baixou: {m['motivo']}", m)
                ultimo_erro.pop(k, None)
                salva(e)
    except KeyboardInterrupt:
        for p, _ in procs.values():
            p.kill()
        salva(e)
        return False
    finally:
        for p, _ in procs.values():
            p.wait()
    # Quem o motor nem chegou a responder (caiu no meio) volta para a fila.
    for url, (rel, m) in por_link.items():
        if url not in resolvidos and m["situacao"] == "link":
            m["tentativas"] = m.get("tentativas", 0) + 1
            if m["tentativas"] >= TENTATIVAS:
                m["situacao"], m["motivo"] = "desistiu", "o motor parou sem responder"
    salva(e)
    shutil.rmtree(base, ignore_errors=True)
    return True


def baixar(e: dict, quantas: int | None) -> None:
    if subprocess.run(["pgrep", "-f", "Antra-Linux.AppImage"], capture_output=True).returncode == 0:
        print("  o Antra está aberto pela janela: feche ele antes (os dois dividiriam o limite da chave)")
        return
    key, apoiador = chave()
    if apoiador is None:
        print("  o servidor do Antra não respondeu; tente mais tarde", flush=True)
        return
    vagas = TRABALHADORES if apoiador else 1
    print(f"3/4 · baixando e trocando — chave de apoiador: {'sim' if apoiador else 'NÃO'}, "
          f"{vagas} downloads ao mesmo tempo", flush=True)
    shutil.rmtree(ENTRADA, ignore_errors=True)  # restos de rodada interrompida

    def fila() -> list[tuple[str, dict]]:
        f = [(rel, m) for rel, m in e["musicas"].items() if m["situacao"] in ("link", "falhou")
             and m.get("tentativas", 0) < TENTATIVAS]
        # As de taxa mais baixa primeiro: são as que mais ganham.
        f.sort(key=lambda t: (t[1]["situacao"] == "falhou", t[1].get("kbps", 0), t[0]))
        return f

    total = len(fila())
    if quantas:
        total = min(total, quantas)
    feitas = [0]
    inicio = time.time()

    def painel(o_que: str, m: dict) -> None:
        feitas[0] += 1
        ritmo = (time.time() - inicio) / feitas[0]
        falta = (total - feitas[0]) * ritmo
        print(f"  [{feitas[0]}/{total}] {nome(m)[:60]} — {o_que}   "
              f"({ritmo:.0f}s cada · falta ~{falta / 3600:.1f}h)", flush=True)

    num = 0
    while feitas[0] < total:
        if shutil.disk_usage(PASTA).free < ESPACO_MINIMO:
            print(f"  o disco está com menos de {ESPACO_MINIMO // 10**9} GB livres; parei", flush=True)
            break
        livre = TETO_DIA - baixadas_hoje(e)
        if livre <= 0:
            # Bateu o teto: aproveita a pausa para o Navidrome pegar as novas e
            # espera a janela de 24 h abrir vaga, sem precisar relançar.
            volta = min(e["baixadas"]) + 86400 + 60
            print(f"  chegou no teto de {TETO_DIA} em 24 h; continuo sozinho às "
                  f"{time.strftime('%d/%m %H:%M', time.localtime(volta))}", flush=True)
            navidrome()
            try:
                time.sleep(max(0, volta - time.time()))
            except KeyboardInterrupt:
                print("\n  parado. Rode de novo para continuar de onde parou.", flush=True)
                sys.exit(130)
            print("3/4 · voltando a baixar", flush=True)
            continue
        f = fila()
        if not f:
            break
        num += 1
        tam = min(vagas * POR_TRABALHADOR, livre, total - feitas[0])
        if not lote(e, f[:tam], num, key, vagas, painel):
            print("\n  parado. Rode de novo para continuar de onde parou.", flush=True)
            sys.exit(130)
    salva(e)


# ── 4. navidrome ────────────────────────────────────────────────────────────

def navidrome() -> None:
    print("4/4 · mandando o Navidrome reler e levando estrelas e plays…", flush=True)
    r = subprocess.run(["docker", "exec", "navidrome", "/app/navidrome", "scan", "--datafolder", "/data"],
                       capture_output=True, text=True)
    if r.returncode != 0:
        print("  não consegui mandar reler (ele tem vigia e relê sozinho); "
              "rode `./dev/melhora_qualidade.py navidrome` depois", flush=True)
        return
    # Cópia do banco antes da primeira migração; a API de backup do SQLite
    # copia certo mesmo com o servidor escrevendo nele.
    copia = PASTA / "navidrome-antes.db"
    if not copia.exists():
        import sqlite3
        from troca_por_melhor import NAVIDROME_DB
        with sqlite3.connect(NAVIDROME_DB) as origem, sqlite3.connect(copia) as destino:
            origem.backup(destino)
    subprocess.run([sys.executable, str(Path(__file__).parent / "troca_por_melhor.py"), "--migrar-navidrome"],
                   env={**os.environ, "BK_LIXO": str(LIXO)})


def situacao(e: dict) -> None:
    conta: dict[str, int] = {}
    for m in e["musicas"].values():
        conta[m["situacao"]] = conta.get(m["situacao"], 0) + 1
    nomes = {"trocada": "trocadas", "link": "na fila", "falhou": "falharam (vão tentar de novo)",
             "desistiu": "desisti (não existem ou sempre falham)", "sem_link": "não achei no Deezer",
             "sem_troca": "vieram mas não serviram (ver sobras/)", "pendente": "sem link ainda",
             "sumiu": "saíram da biblioteca", "ilegivel": "arquivo estragado",
             "repetida": "repetidas na biblioteca (baixo só uma)"}
    print("\nsituação:")
    for k, v in sorted(conta.items(), key=lambda t: -t[1]):
        print(f"  {v:5d}  {nomes.get(k, k)}")
    print(f"  baixadas nas últimas 24 h: {baixadas_hoje(e)} (teto {TETO_DIA})")


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("etapa", nargs="?", default="noite",
                    choices=["noite", "varrer", "links", "baixar", "navidrome", "situacao"])
    ap.add_argument("--quantas", type=int, help="baixar no máximo estas (para testar)")
    a = ap.parse_args()
    PASTA.mkdir(parents=True, exist_ok=True)
    # Trava por fora do processo: some sozinha se a rodada morrer.
    trava = open(ESTADO.with_suffix(".lock"), "w")
    try:
        if a.etapa != "situacao":  # só lê: pode olhar com a rodada no meio
            fcntl.flock(trava, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except BlockingIOError:
        sys.exit("outra cópia já está rodando")
    e = carrega()
    if a.etapa in ("noite", "varrer"):
        varrer(e)
    if a.etapa in ("noite", "links"):
        links(e)
    if a.etapa in ("noite", "baixar"):
        baixar(e, a.quantas)
        if a.etapa == "baixar" and not a.quantas:
            navidrome()
    if a.etapa in ("noite", "navidrome"):
        navidrome()
    situacao(e)


if __name__ == "__main__":
    main()
