"""Собирает модель из многих сеток в лёгкий .rbxmx: только ссылки на сетки, размеры и места.
Studio кладёт в .rbxm ещё и физику каждой сетки, у модели в сотни деталей это мегабайты.

python art/tools/mesh_model.py <файл с выводом Studio>

Ищет строки «MESH|модель|деталь|MeshId|MeshSize|Size|Position|…», их печатает скрипт из
art/README.md. Поворот импорта на пол-оборота исправляется здесь же, атрибут Yaw не нужен.
"""

import pathlib
import re
import sys

REPO = pathlib.Path(__file__).resolve().parents[2]
FALSE = "".join(f'<bool name="{n}">false</bool>' for n in ("CanCollide", "CanQuery", "CanTouch", "CastShadow"))


# Без своей опоры Studio равняет модель по первой детали, а детали повёрнуты на пол-оборота: Skins
# поставил бы её задом наперёд.
PIVOT = (
    '<OptionalCoordinateFrame name="WorldPivotData"><CFrame><X>0</X><Y>0</Y><Z>0</Z><R00>1</R00><R01>0</R01><R02>0</R02>'
    "<R10>0</R10><R11>1</R11><R12>0</R12><R20>0</R20><R21>0</R21><R22>1</R22></CFrame></OptionalCoordinateFrame>"
)


def vector(name, text):
    x, y, z = text.split(",")
    return f'<Vector3 name="{name}"><X>{x}</X><Y>{y}</Y><Z>{z}</Z></Vector3>'


def main(source):
    info = (REPO / "src/shared/ModelInfo.luau").read_text(encoding="utf-8")
    known = dict(re.findall(r'(\w+) = \{\s*category = "(\w+)"', info))
    models = {}
    for line in source.read_text(encoding="utf-8").splitlines():
        if line.startswith("MESH|"):
            _, model, name, mesh, whole, size, at, plain, _ = line.split("|")
            assert plain == "true", f"{name}: сетка повёрнута"
            models.setdefault(model, []).append((name, mesh, whole, size, at))
    for model, parts in models.items():
        out = ['<roblox version="4">', '<Item class="Model" referent="M"><Properties>', f'<string name="Name">{model}</string>{PIVOT}</Properties>']
        for i, (name, mesh, whole, size, at) in enumerate(sorted(parts)):
            x, y, z = map(float, at.split(","))
            frame = {"X": -x, "Y": y, "Z": -z, "R00": -1, "R01": 0, "R02": 0, "R10": 0, "R11": 1, "R12": 0, "R20": 0, "R21": 0, "R22": -1}
            cf = "".join(f"<{k}>{v:g}</{k}>" for k, v in frame.items())
            out.append(
                f'<Item class="MeshPart" referent="P{i}"><Properties><string name="Name">{name}</string>'
                f'<bool name="Anchored">true</bool>{FALSE}<token name="CollisionFidelity">2</token>'
                f'<Content name="MeshId"><url>rbxassetid://{mesh}</url></Content>'
                f'{vector("InitialSize", whole)}{vector("size", size)}'
                f'<CoordinateFrame name="CFrame">{cf}</CoordinateFrame>'
                '<token name="Material">272</token></Properties></Item>'
            )
        out.append("</Item></roblox>")
        path = REPO / "src/shared/Models" / known[model] / f"{model}.rbxmx"
        path.write_text("\n".join(out), encoding="utf-8", newline="\n")
        print(path.relative_to(REPO), len(parts), "деталей", path.stat().st_size)


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8")
    main(pathlib.Path(sys.argv[1]))
