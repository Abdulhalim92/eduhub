#!/usr/bin/env python3
"""Сверка контракта docs/tz/50-api.md с маршрутами Go-бэкенда.

Проверяет:
1. «Реестр маршрутов» (между <!-- routes:begin --> и <!-- routes:end -->) совпадает с кодом один к одному;
2. каждый «МЕТОД /путь» в остальных разделах документа существует в коде — кроме строк,
   помеченных «Не реализовано» (там перечислено то, чего в коде нет намеренно).

Запуск из корня репозитория:  python3 docs/postman/check_api_sync.py
Код возврата 0 — расхождений нет, 1 — есть (список печатается).
"""
from __future__ import annotations

import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import generate  # noqa: E402  (тот же разбор маршрутов, что и для коллекции)

METHODS = "GET|POST|PUT|PATCH|DELETE"


def norm(path: str) -> str:
    path = re.sub(r"\{[^}]*\}|:[A-Za-z]+", "{}", path.split("?")[0].strip())
    return "/" + path.strip("/")


def code_routes() -> set[tuple[str, str]]:
    generate.load_structs()
    routes = {(r["method"], norm(r["path"])) for r in generate.collect_routes()}
    routes.add(("GET", "/health"))
    return routes


def main() -> int:
    code = code_routes()
    text = generate.read(generate.API_DOC)
    head, rest = text.split(generate.BEGIN, 1)
    registry, tail = rest.split(generate.END, 1)

    problems = []

    # 1. реестр
    reg = set()
    for m in re.finditer(rf"^\| `({METHODS})` \| `([^`]+)` \|", registry, re.M):
        reg.add((m.group(1), norm(m.group(2))))
    for m, p in sorted(code - reg):
        problems.append(f"реестр: нет маршрута из кода {m} {p} — запустите generate.py")
    for m, p in sorted(reg - code):
        problems.append(f"реестр: маршрута нет в коде {m} {p} — запустите generate.py")

    # 2. описательные разделы
    for no, line in enumerate((head + tail).split("\n"), 1):
        if "Не реализовано" in line:
            continue
        for span in re.findall(r"`([^`]+)`", line):
            for part in re.split(r"\s+·\s+|,\s+", span):
                m = re.match(rf"^\s*((?:{METHODS})(?:/(?:{METHODS}))*)\s+(/\S*)", part)
                if not m:
                    continue
                path = m.group(2).rstrip(",.;")
                for meth in m.group(1).split("/"):
                    if (meth, norm(path)) not in code:
                        problems.append(f"описание, строка ~{no}: {meth} {path} нет в коде")

    if problems:
        print(f"Расхождений: {len(problems)}")
        print("\n".join(problems))
        return 1
    print(f"Синхронно: {len(code)} маршрутов кода = реестр; все маршруты в описаниях существуют.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
