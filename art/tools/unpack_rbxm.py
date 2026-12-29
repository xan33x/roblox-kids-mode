"""Раскладывает модели из вывода Studio по src/shared (art/README.md, шаг 4).

python art/tools/unpack_rbxm.py <файл с выводом или журнал сессии .jsonl>

Ищет в тексте строки «FILE <имя> <байт> <base64>». Файл пишется, только если длина
совпала и у .rbxm целы начало и конец. Последняя запись с тем же именем побеждает.
"""

import base64
import json
import pathlib
import re
import sys

REPO = pathlib.Path(__file__).resolve().parents[2]
LINE = re.compile(r"FILE (\w+) (\d+) ([A-Za-z0-9+/=]+)")


def folders() -> dict[str, str]:
    """Имя модели → папка в src/shared."""
    info = (REPO / "src/shared/ModelInfo.luau").read_text(encoding="utf-8")
    known = {
        name: f"Models/{category}"
        for name, category in re.findall(r'(\w+) = \{\s*category = "(\w+)"', info)
    }
    for fish in (REPO / "art/fish").iterdir():
        if (fish / "build.py").exists():
            known[fish.name] = "FishModels"
            known[fish.name + "_shoal"] = "FishModels"  # лёгкая копия для косяков
    return known


def texts(value):
    """Все строки внутри разобранного JSON."""
    if isinstance(value, str):
        yield value
    elif isinstance(value, dict):
        for item in value.values():
            yield from texts(item)
    elif isinstance(value, list):
        for item in value:
            yield from texts(item)


def main(source: pathlib.Path) -> None:
    known = folders()
    found: dict[str, bytes] = {}
    for line in source.open(encoding="utf-8"):
        if "FILE " not in line:
            continue
        try:
            chunks = texts(json.loads(line))
        except json.JSONDecodeError:
            chunks = [line]
        for chunk in chunks:
            for name, size, data in LINE.findall(chunk):
                if name not in known:
                    continue
                try:
                    raw = base64.b64decode(data, validate=True)
                except ValueError:
                    continue
                whole = raw.startswith(b"<roblox!") and raw.endswith(b"</roblox>")
                if whole and len(raw) == int(size):
                    found[name] = raw
    for name, raw in sorted(found.items()):
        folder = REPO / "src/shared" / known[name]
        folder.mkdir(parents=True, exist_ok=True)
        (folder / f"{name}.rbxm").write_bytes(raw)
        print(f"{known[name]}/{name}.rbxm", len(raw))
    print("Готово, моделей:", len(found))


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8")  # консоль Windows не знает кириллицы
    main(pathlib.Path(sys.argv[1]))
