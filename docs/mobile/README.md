# Руководство по мобильному приложению «Линия» (`mobile/`)

Единое кроссплатформенное Flutter-приложение (`iOS`, `Android`, `Web`) для образовательной платформы «Линия» (EduHub), реализованное по спецификации [`docs/spec/Specifikaciya_Liniya_v2_5.docx`](../spec/Specifikaciya_Liniya_v2_5.docx) и ТЗ [`docs/tz/`](../tz/README.md) (`NFR-CLI-010`, `NFR-CLI-020`).

В текущей версии полностью реализован контур **Преподавателя (`teacher`)** и единый механизм входа с выбором учебного центра и переключением ролей (`BR-035`, `BR-040`). Роли `parent` и `student` подключаются в ту же оболочку `LiniyaApp`.

---

## 1. Структура и архитектура

Исходный код расположен в каталоге [`mobile/`](../../mobile/):

| Путь | Назначение |
|:--|:--|
| `mobile/lib/main.dart` | Точка входа; читает `--dart-define=API_BASE_URL` и выбирает `DataMode.mock` или `DataMode.api` |
| `mobile/lib/app/` | Корневой виджет `LiniyaApp` (маршрутизация по сессии/роли) и тема оформления `theme.dart` |
| `mobile/lib/core/` | Обработка ошибок API (`ApiException`), геолокация (`Haversine`, радиус 100 м), форматирование денег (`Dirams` — целые дирамы `int`) |
| `mobile/lib/l10n/` | Двуязычная локализация `RU / TJ` (`AppStrings`, `L10n`) |
| `mobile/lib/data/models/` | DTO авторизации, журнала, смен, тестов, баллов и зарплатных начислений |
| `mobile/lib/data/repositories/` | Интерфейс `EduRepository`, автономный `MockEduRepository` и HTTP-клиент `HttpEduRepository` |
| `mobile/lib/state/app_state.dart` | Централизованное состояние (`ChangeNotifier`) с поддержкой переключения источника данных `Mock / API` |
| `mobile/lib/features/auth/` | Экраны входа (`LoginScreen`) и выбора центра/роли (`MembershipScreen`) |
| `mobile/lib/features/teacher/` | Рабочий контур преподавателя: «Сегодня», журнал урока, группы/материалы/баллы, тесты, зарплата |
| `mobile/lib/features/shared/` | Общий профиль (переключение языка/роли/выход) и заглушка для будущих ролей |
| `mobile/test/` | Unit- и widget-тесты (`core_logic_test.dart`, `mock_repository_test.dart`) |
| `mobile/android/`, `ios/`, `web/` | Сгенерированные платформенные оболочки Flutter (`org: tj.liniya`) |

---

## 2. Требования к окружению

- **Flutter SDK:** `>= 3.3.0 < 4.0.0` (проверено на `Flutter 3.50.1 stable`, `Dart 3.14.0`).
- **Для запуска в браузере (быстрая проверка на macOS/Linux/Windows):** Google Chrome.
- **Для Android:** Android Studio + Android SDK + настроенный эмулятор или физическое устройство с USB-отладкой.
- **Для iOS (только macOS):** полный Xcode (из App Store) + `CocoaPods` (`brew install cocoapods`).

Проверка готовности рабочей машины:

```sh
flutter --version
flutter doctor
```

> **Примечание для macOS + Homebrew:** если `flutter doctor` выводит предупреждение о том, что `dart` в `PATH` берётся из `/opt/homebrew/Cellar/dart/...`, а не из Flutter SDK, для Web и автотестов это не мешает. Чтобы убрать предупреждение, добавьте `/opt/homebrew/share/flutter/bin` в начало `PATH` (например, в `~/.zshrc`).

---

## 3. Подготовка проекта и зависимостей

Перейдите в каталог мобильного приложения и подтяните пакеты:

```sh
cd mobile
flutter pub get
```

Основные зависимости (`pubspec.yaml`): `http`, `geolocator`, `shared_preferences`, `intl`, `flutter_lints`.

Каталоги `android/`, `ios/`, `web/` уже сгенерированы и включены в репозиторий. Если потребуется пересоздать нативные файлы с нуля:

```sh
flutter create . --platforms=web,ios,android --org tj.liniya
flutter pub get
```

---

## 4. Запуск приложения

### Вариант A: Mock-режим (по умолчанию, без бэкенда)

Поднимает `MockEduRepository` с автономными демо-данными Таджикистана (филиалы Душанбе, группы, ученики, начисления, эмуляция геопозиции).

```sh
cd mobile

# Запуск в браузере Chrome (самый быстрый способ проверить UI и логику)
flutter run -d chrome

# Запуск на iOS Simulator (при установленном полном Xcode)
open -a Simulator
flutter run

# Запуск на Android Emulator / подключённом устройстве
flutter devices
flutter run -d <device_id>
```

### Вариант B: Подключение к Go-бэкенду (`HttpEduRepository`)

Сначала поднимите бэкенд из `backend/` (по умолчанию порт `:8080`), затем передайте базовый URL через `--dart-define`:

```sh
cd mobile

# Web / iOS Simulator
flutter run -d chrome --dart-define=API_BASE_URL=http://localhost:8080

# Android Emulator (localhost хост-машины проброшен на 10.0.2.2)
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8080
```

Режим работы (`Mock` или `API`) и URL сервера также можно переключить прямо в интерфейсе экрана входа (блок настройки источника данных).

> **Ограничение текущего бэкенда:** в текущей версии `backend/` эндпоинты `journal/handler.go` и `cashier/handler.go` в RBAC открыты для `superadmin` и `center_admin`. Для полноценного E2E-сценария преподавателя на живом сервере потребуется добавить роль `teacher` в соответствующие права на стороне Go-бэкенда. При этом контракт DTO и заголовки (`Accept-Language`, `X-Request-Id`, `Idempotency-Key`, `Authorization`) в `HttpEduRepository` уже соответствуют `docs/tz/50-api.md`.

---

## 5. Автотесты и статический анализ

Все проверки выполняются из каталога `mobile/`:

```sh
cd mobile

# Запуск всех unit- и widget-тестов с подробным выводом
flutter test -r expanded

# Запуск отдельного тестового файла
flutter test test/core_logic_test.dart
flutter test test/mock_repository_test.dart

# Статический анализ (во Flutter 3.50.1 присутствуют deprecation info — см. ниже)
flutter analyze --no-fatal-infos
```

### Что проверяют автотесты (8 тестов)

- **`test/core_logic_test.dart`:**
  - `Dirams.format` (`BR-027`) — корректное форматирование сумм из целых дирам без `float`.
  - `Haversine` (`LRN-TCH-010`) — проверка попадания точки в радиус 100 м от филиала и отклонения дальней точки.
  - Widget-тест `LoginScreen` (`SYS-I18-010`) — рендеринг экрана входа и переключение языка `RU ↔ TJ`.
- **`test/mock_repository_test.dart`:**
  - `SYS-ACC-030 / BR-025` — блокировка OTP после 5 неверных попыток ввода кода (`LOCKED`).
  - `BR-035` — вход по OTP возвращает список членств/ролей и открывает сессию `teacher`.
  - `LRN-TCH-010` — старт смены с проверкой гео-радиуса 100 м.
  - `LRN-TCH-040 / BR-011` — валидация причины начисления баллов (`>= 5` символов) и защита от превышения бюджета группы.
  - `LRN-TCH-020 / CTR-PAY-010` — перевод урока в «Проведён» автоматически создаёт начисление зарплаты.

### Примечание по `flutter analyze`

Во Flutter `3.50.1` при строгом запуске `flutter analyze` без флагов появляются информационные (`info`) замечания `deprecated_member_use` (наследие миграций API самого Flutter: `package:flutter/material.dart`, `DropdownButtonFormField.value`, `Radio.groupValue`). При этом:
- ошибок компиляции (`error`) — **0**;
- предупреждений (`warning`) — **0**;
- флаг `--no-fatal-infos` возвращает exit code `0`.

---

## 6. Сценарии ручной проверки (Mock-режим)

### Демо-данные для входа

| Способ входа | Значения | Примечание |
|:--|:--|:--|
| SMS-OTP (основной, `SYS-ACC-030`) | Телефон: `+992 90 555 01 01`, код: `1234` | Можно заполнить одной кнопкой «Заполнить демо» на экране входа. После входа доступны 3 центра/роли: `teacher` (Сино Академия), `parent` (Умед Плюс), `student` (Ориён Лингва) |
| Логин и пароль (`SYS-ACC-010`) | Логин: `ustod`, пароль: `Pass1234` | Запасной вход без SMS |

### Чеклист функциональной проверки

1. **Язык `RU / TJ` (`SYS-I18-010`):** на экране входа или в профиле нажмите чип `RU / TJ` — весь интерфейс мгновенно переключится на тоҷикӣ и обратно.
2. **Блокировка OTP (`BR-025`):** введите неверный код (например, `0000`) 5 раз подряд — появится сообщение о блокировке.
3. **Выбор центра и роли (`BR-035`, `BR-040`):** войдите по SMS-коду, выберите «Сино Академия — Преподаватель», затем перейдите во вкладку «Профиль» и проверьте переключение на роль `parent` / `student` (откроется `RolePlaceholderScreen`) и возврат обратно.
4. **Гео-чек-ин смены (`LRN-TCH-010`):** на вкладке «Сегодня» переключите эмуляцию GPS в положение «445 м — вне зоны 100 м» и попробуйте открыть смену (должна появиться ошибка радиуса). Переключите в «22 м — в зоне» — смена откроется.
5. **Электронный журнал (`LRN-TCH-020`):** откройте любой слот урока, отметьте присутствующих/опоздавших (укажите минуты опоздания), поставьте оценки (5- или 100-балльная шкала) и теги, затем переведите урок в статус «Проведён».
6. **Баллы и приватность (`LRN-TCH-040`, `BR-011`, `BR-022`):** во вкладке «Группы» начислите ученику баллы. Проверьте, что причина короче 5 символов и сумма сверх остатка бюджета отклоняются, а телефоны родителей и финансовые долги учеников нигде не отображаются.
7. **Материалы и тесты (`LRN-TCH-030`):** прикрепите материал к группе; во вкладке «Тесты» создайте новый тест с вопросами и вариантами ответов.
8. **Зарплата (`CTR-PAY-010`, `BR-027`):** во вкладке «Зарплата» проверьте отображение схем (`fixed`, `perhead`, `revshare`) и начислений в сомони — после проведения урока в шаге 5 в ведомости должно появиться новое начисление.

---

## 7. Сборка релизных и отладочных артефактов

```sh
cd mobile

# Web-сборка (результат в mobile/build/web)
flutter build web

# Android APK (требуется установленный Android SDK)
flutter build apk --release

# iOS IPA / архив (только macOS с полным Xcode и сертификатами подписи)
flutter build ios --release --no-codesign
```

---

## 8. Типичные проблемы (Troubleshooting)

- **Android Emulator не видит локальный Go-бэкенд на `localhost:8080`:** используйте `http://10.0.2.2:8080` вместо `localhost`.
- **Ошибка геолокации на реальном устройстве / в браузере:** разрешите доступ к Location в настройках браузера/ОС или используйте встроенный переключатель GPS-эмуляции в Mock-режиме на вкладке «Сегодня».
- **Ошибка `flutter run` на iOS из-за CocoaPods:** установите Xcode полностью (`sudo xcode-select --switch /Applications/Xcode.app/Contents/Developer`, `sudo xcodebuild -runFirstLaunch`) и `brew install cocoapods`.
- **Запуск `flutter test` падает из-за отсутствующих пакетов:** выполните `flutter pub get` в каталоге `mobile/`.
