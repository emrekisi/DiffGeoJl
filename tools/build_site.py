"""Refresh the GitHub Pages examples from the local calculator's built-in presets.

Start the calculator from a clean checkout on port 8722. From the repository
root run python -B tools/build_site.py. Only the Python standard library is used.
"""

import gzip
import io
import json
from pathlib import Path
import re
from urllib.request import Request, urlopen
from zipfile import ZipFile


ROOT = Path(__file__).resolve().parents[1]
APP = ROOT / "web" / "app"
OUTPUT = ROOT / "docs" / "calculator"


def encode(obj):
    return json.dumps(obj, ensure_ascii=False, allow_nan=False, separators=(",", ":")).encode()


def api(path, key=None, body=None, method="GET"):
    headers = {"X-DiffGeoJl-Key": key} if key else {}
    request = Request("http://127.0.0.1:8722/api/" + path, body, headers, method=method)
    with urlopen(request, timeout=180) as response:
        return response.read()


def calculate(preset, key):
    # The stream carries the MathML and the 3D scene in addition to the record.
    job = json.loads(api("jobs?task=calculate", key, encode(preset["request"]), "POST"))
    path = "jobs/" + job["id"]
    record = {}
    since = 0
    while True:
        page = json.loads(api(f"{path}?since={since}&wait=10", key))
        for name, value in page["parts"]:
            *parents, prop = name.removesuffix("+").split(".")
            obj = record
            for parent in parents:
                obj = obj.setdefault(parent, {})
            if name.endswith("+"):
                obj.setdefault(prop, []).append(value)
            else:
                obj[prop] = value
        if page["status"] not in ("queued", "running"):
            break
        since = page["next"]
    if page["status"] != "finished":
        raise RuntimeError(f"{preset['name']} ended with {page['status']}")
    return record, api(path + "/archive", key, b"", "POST")


def bundle(record, archive):
    # Keep the exact bytes of the downloadable text files, including numeric
    # precision and line endings. Only the enumerated public files are included.
    with ZipFile(io.BytesIO(archive)) as source:
        paths = ["record.json", "request.json", "results.tex"]
        paths.extend(f"tables/{table['id']}.csv" for table in record.get("tables", []))
        files = {name: source.read(name).decode() for name in paths}
        for figure in record.get("figures", []):
            if "svg" in figure and figure["svg"] != source.read(f"figures/{figure['id']}.svg").decode():
                raise ValueError("Figure and download differ")
    if json.loads(files["record.json"])["digest"] != record["digest"]:
        raise ValueError("Record and display refer to different requests")
    data = encode({"record": record, "files": files})
    if re.search(rb'(?i)[A-Z]:[\\/]+Users[\\/]+|/(?:home|Users)/\w|[\w.+-]+@[\w-]+\.[A-Z]{2,}|X-DiffGeoJl-Key', data):
        raise ValueError("Check the exported data for private paths or credentials")
    return gzip.compress(data, compresslevel=9, mtime=0)


def main():
    presets = json.loads(api("presets"))
    index = []
    output = {}
    key = json.loads(api("session", method="POST"))["key"]
    try:
        for preset in presets:
            name = preset["name"]
            if not re.fullmatch("[a-z0-9-]+", name) or name + ".json.gz" in output:
                raise ValueError("Invalid or duplicate preset name")
            record, archive = calculate(preset, key)
            output[name + ".json.gz"] = bundle(record, archive)
            index.append({field: preset[field] for field in ("name", "title", "group", "note")})
            print(name, record["digest"], flush=True)
    finally:
        api("session", key, method="DELETE")

    # Publish the same rendering code as the calculator, without its API client.
    for file in ("formula.js", "viewer.js", "results.js", "app.css"):
        text = (APP / file).read_text(encoding="utf-8")
        output[file] = text.replace("url(/fonts/", "url(../fonts/").encode()
    output["examples.json"] = (json.dumps(index, ensure_ascii=False, indent=2) + "\n").encode()
    OUTPUT.mkdir(exist_ok=True)
    for name, data in output.items():
        (OUTPUT / name).write_bytes(data)


if __name__ == "__main__":
    main()
