"""Запись размеров модели в models/manifest.json. Модели собирают параллельно, поэтому с замком."""

import json
import os
import time

HERE = os.path.dirname(os.path.abspath(__file__))
PATH = os.path.join(HERE, "models", "manifest.json")
LOCK = PATH + ".lock"


def register(name, info):
    """info: category, size [x, y, z], center [x, y, z], triangles."""
    for _ in range(300):
        try:
            os.close(os.open(LOCK, os.O_CREAT | os.O_EXCL))
            break
        except (FileExistsError, PermissionError):
            time.sleep(0.1)
    else:
        raise SystemExit(f"замок {LOCK} висит 30 секунд: его оставила упавшая сборка, удалите файл")
    try:
        data = json.load(open(PATH, encoding="utf-8")) if os.path.exists(PATH) else {}
        data[name] = info
        with open(PATH + ".new", "w", encoding="utf-8", newline="\n") as f:
            json.dump(dict(sorted(data.items())), f, indent=1)
            f.write("\n")
        os.replace(PATH + ".new", PATH)
    finally:
        os.remove(LOCK)
