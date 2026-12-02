"""Fetch public Wallhaven listings and save chosen images to the local library."""
import json
import re
import tempfile
import urllib.parse
import urllib.request
from pathlib import Path


API = "https://wallhaven.cc/api/v1"
ID = re.compile(r"[a-z0-9]{6}")
MAX_IMAGE_BYTES = 64 * 1024 * 1024


def request(url, limit, content_types):
    query = urllib.request.Request(url, headers={"User-Agent": "ORGM-Wallpaper/1.0"})
    with urllib.request.urlopen(query, timeout=15) as response:
        if response.geturl() != url or response.headers.get_content_type() not in content_types:
            raise ValueError("Wallhaven no devolvió el contenido esperado")
        payload = response.read(limit + 1)
        if len(payload) > limit:
            raise ValueError("La respuesta de Wallhaven supera el tamaño permitido")
        return payload


def api(path):
    return json.loads(request(API + path, 1024 * 1024, {"application/json"}))


def search(page):
    page = int(page)
    if not 1 <= page <= 200:
        raise ValueError("Página de Wallhaven inválida")
    query = urllib.parse.urlencode({"purity": "100", "sorting": "toplist", "topRange": "1M", "page": page})
    result = api("/search?" + query)
    items = []
    for item in result["data"]:
        slug = item.get("id", "")
        if ID.fullmatch(slug) and item.get("purity") == "sfw":
            items.append({
                "path": slug,
                "url": f"https://th.wallhaven.cc/lg/{slug[:2]}/{slug}.jpg",
                "name": item.get("resolution") or slug,
                "kind": "image",
            })
    return {"items": items, "more": page < min(200, result["meta"]["last_page"])}


def download(slug, directory):
    if not ID.fullmatch(slug):
        raise ValueError("Identificador de Wallhaven inválido")
    item = api("/w/" + slug)["data"]
    if item.get("id") != slug or item.get("purity") != "sfw":
        raise ValueError("El fondo de Wallhaven ya no está disponible")
    base = f"https://w.wallhaven.cc/full/{slug[:2]}/wallhaven-{slug}"
    mime_types = {".jpg": "image/jpeg", ".png": "image/png"}
    url = item.get("path")
    suffix = next((extension for extension in mime_types if url == base + extension), None)
    if suffix is None:
        raise ValueError("Formato de Wallhaven no admitido")
    target = Path(directory) / ("wallhaven-" + slug + suffix)
    if target.exists():
        return target
    payload = request(url, MAX_IMAGE_BYTES, {mime_types[suffix]})
    signature = b"\x89PNG\r\n\x1a\n" if suffix == ".png" else b"\xff\xd8\xff"
    if not payload.startswith(signature):
        raise ValueError("Wallhaven devolvió una imagen inválida")
    target.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(dir=target.parent, prefix=".wallhaven-", delete=False) as stream:
        temporary = Path(stream.name)
        try:
            stream.write(payload)
            stream.close()
            try:
                target.hardlink_to(temporary)
            except FileExistsError:
                pass
        finally:
            temporary.unlink()
    return target
