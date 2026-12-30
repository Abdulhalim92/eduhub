"""Роли демо-учёток и выбор роли для запроса — общие для generate.py и record_examples.py.

Каждый запрос коллекции авторизуется токеном одной роли (переменная окружения token<Роль>):
так запросы разных кабинетов работают в одном прогоне, не перетирая общий accessToken.
"""
from __future__ import annotations

ROLE_TITLES = {
    "superadmin": "SuperAdmin", "center_admin": "владелец центра", "admin": "администратор филиала",
    "cashier": "кассир", "teacher": "преподаватель", "student": "ученик", "parent": "родитель",
}

# Переменная окружения с access-токеном роли.
TOKEN_VARS = {
    "superadmin": "tokenSuperadmin", "center_admin": "tokenOwner", "admin": "tokenAdmin",
    "cashier": "tokenCashier", "teacher": "tokenTeacher", "student": "tokenStudent", "parent": "tokenParent",
}

# Порядок выбора роли для успешного вызова.
SUCCESS_ORDER = ["center_admin", "superadmin", "admin", "cashier", "teacher", "parent", "student"]


def allowed_roles(public: bool, roles: list[str]) -> list[str]:
    """Роли, которым маршрут разрешён; owner в токене веб-кабинета — center_admin."""
    if public:
        return []
    if not roles:
        return list(SUCCESS_ORDER)  # любая авторизованная роль
    out = list(roles)
    if "owner" in out and "center_admin" not in out:
        out.append("center_admin")
    return out


def success_role(path: str, allowed: list[str]) -> str | None:
    """Роль, под которой запрос выполняется по умолчанию (кабинет по префиксу пути, иначе по SUCCESS_ORDER)."""
    if path.startswith("/me/teacher"):
        prefer = ["teacher"]
    elif path.startswith("/me/children") or path.startswith("/me/parent"):
        prefer = ["parent"]
    elif path == "/me" or path.startswith("/me/"):
        prefer = ["student", "parent", "teacher"]
    else:
        prefer = []
    for r in prefer + SUCCESS_ORDER:
        if r in allowed:
            return r
    return None
