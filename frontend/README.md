# Фронтенд «Линия»

React 19 + TypeScript + Vite, данные — RTK Query с сервера `backend/` (Go + PostgreSQL). Mock-данных нет: без сервера экраны показывают ошибку связи.

## Запуск

Нужны: Docker, Go (версия из `backend/go.mod`), Node.js 22+.

**1. База и сервер** (подробности — `backend/README.md`):

```sh
cd backend
cp .env.example .env            # при необходимости поправить DATABASE_URL, JWT_SECRET
docker compose up -d            # PostgreSQL на 127.0.0.1:5433
set -a; . ./.env; set +a        # переменные окружения для сидера и сервера
go run ./cmd/seed               # миграции + демо-данные (тарифы, 29 центров, пользователи)
go run ./cmd/api                # сервер на :8080
```

**2. Фронтенд** (во втором терминале):

```sh
cd frontend
npm install
npm run dev                     # http://localhost:5173
```

Vite проксирует `/api/*` на `http://127.0.0.1:8080`. Другой адрес сервера — переменная `API_PROXY_TARGET` (см. `.env.example`).
С телефона в той же сети: `npm run dev -- --host` и адрес `http://<ip компьютера>:5173`.

## Вход

Вкладка «По логину и паролю»:

| Кто | Логин | Пароль | Кабинет |
|---|---|---|---|
| SuperAdmin | `admin` | `admin12345` (или `SEED_ADMIN_PASSWORD` из `backend/.env`) | платформы |
| Владелец центра 1 | `center1` | `center12345` | центра |

У `center1` пароль временный: при первом входе система попросит придумать новый.
SuperAdmin открывает кабинет любого центра из «Все центры» → «Войти» (режим поддержки).

Вход по SMS-коду: SMS-шлюза нет, сервер пишет код в свой лог. Сотрудникам центра вход по коду пока недоступен (нет членств на сервере).

## Проверки

```sh
npm run lint
npm run build                   # tsc -b + сборка в dist/
```

## Что ещё не работает

Экраны, для которых на сервере нет маршрутов или полей, показывают «Раздел ещё не подключён к серверу» или «Недостаточно прав».
Список — в `docs/frontend-api-gaps.md`.

## Устройство кода

- `src/pages/<раздел>/<экран>/` — экран: `<Экран>.tsx` (компоновка), `Header.tsx`, `Filters.tsx`, `Table.tsx`, `components/` (части только этого экрана), `api/<экран>Api.ts` + `api/types.ts`.
- `src/features/` — общие бизнес-блоки со своим api (финансы, счета, смена тарифа, SMS, центры, доступ, поддержка, кабинет, курс).
- `src/global/components/` — общий UI: `Page`, `table/DataTable`, `FormDialog`, фильтры, плитки, `MonthPicker` (выбор месяца на Ant Design).
- `src/global/hooks/` — общие хуки: `useDebounce`, `useUrlFilters`, `useMediaQuery`.
- `src/components/ui/` — примитивы shadcn/ui (не править вручную без нужды).
- `src/api/baseApi.ts` — один `createApi`; экраны добавляют endpoints через `injectEndpoints`. Ошибка сервера приводится к `{code, message, fields}`.
