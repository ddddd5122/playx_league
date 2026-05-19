# PlayX League

PlayX League - мобильное Flutter-приложение для матчей: друзья/пати, матчмейкинг, импорт результатов и рейтинг Elo на базе Supabase.

## Текущий статус

### Что работает
- Клиент с авторизацией и экранами профиля (`playx/lib/main.dart`).
- Социальный слой: друзья, входящие заявки, инвайты в пати, состав пати через Supabase RPC (`playx/lib/main.dart`, `docs/social_friends_party_mvp.sql`).
- Матчмейкинг с несколькими режимами и операциями очереди (`playx/lib/match_flow.dart`, `docs/matchmaking_*.sql`).
- Импорт результата матча и запись истории (`docs/matchmaking_mvp.sql`, `docs/match_import_result_fix.sql`).
- OCR-парсер скриншотов табло и офлайн-регрессия по фикстурам (`playx/lib/services/match_ocr/match_ocr_service.dart`, `playx/test/match_ocr_fixture_regression_test.dart`, `playx/tool/run_match_ocr_fixture_regression.dart`).
- Elo v1 и журнал изменений рейтинга на SQL-слое (`docs/elo_system_v1.md`, `docs/elo_v1.sql`).

### Что работает частично / нестабильно
- Качество OCR зависит от качества/раскладки скриншота; confidence-gates есть, но покрывают не все крайние случаи (`playx/lib/services/match_ocr/match_ocr_service.dart`).
- История SQL состоит из миграций и hotfix-файлов; процесс управления ручной, есть риск рассинхронизации между окружениями (`docs/*.sql`).
- Значительная часть клиентской логики находится в одном большом файле, что усложняет безопасные изменения (`playx/lib/main.dart`).

### Что пока не готово
- Безопасная конфигурация окружений: Supabase значения захардкожены в клиенте (`playx/lib/main.dart:62`).
- Нет полноценного UI/integration-покрытия критических пользовательских сценариев (в репозитории остается шаблонный Flutter-тест: `playx/test/widget_test.dart`).
- Не формализован единый канонический pipeline миграций БД (порядок, верификация, rollback).

## Как это работает

- **Клиент:** Flutter-приложение в `playx/` (UI, auth/session, social/matchmaking, импорт результата).
- **Backend:** Supabase Auth + Postgres + RPC.
- **Контракты данных:** SQL-файлы в `docs/` (таблицы, RLS, функции, hotfix-скрипты для matchmaking/social/elo/history).
- **OCR:** пайплайн извлечения и парсинга текста со скриншота, затем передача результата в импорт матча.

## Структура репозитория

- `playx/` - основной Flutter-клиент.
- `docs/` - SQL-миграции, hotfix-скрипты и технические заметки.
- `plans/` - чеклисты и продуктовые планы.

## Локальный запуск

Требования:
- Flutter SDK (Dart 3.11+, см. `playx/pubspec.yaml`).
- Эмулятор или устройство.
- Supabase-проект с примененной схемой/RPC из `docs/`.

Запуск клиента:

```bash
cd playx
flutter pub get
flutter run
```

OCR-регрессия по фикстурам:

```bash
cd playx
dart run tool/run_match_ocr_fixture_regression.dart
flutter test test/match_ocr_fixture_regression_test.dart
```

## Что нужно для production-ready

1. Вынести backend-конфигурацию из исходников в env-конфиги и секреты CI.
2. Декомпозировать `playx/lib/main.dart` по доменным модулям (auth/social/matchmaking/profile/import).
3. Ввести канонический процесс миграций БД (упорядочивание, promotion между окружениями, rollback).
4. Заменить шаблонные тесты на реальные widget/integration/e2e сценарии по критическим потокам.
5. Зафиксировать release quality gates (lint/test/migration checks/smoke checklist).

## Риски

- **Security/ops:** хардкод backend-параметров повышает риск ошибок и утечек.
- **Schema drift:** множество отдельных hotfix-скриптов может расходиться с фактическим состоянием БД.
- **Maintainability:** монолитный клиентский модуль повышает стоимость и риск изменений.
- **Delivery:** недостаточное автотестирование критических пользовательских сценариев.
- **Product:** ошибки OCR могут приводить к некорректному импорту результатов.

## Политика очистки репозитория

- Хранить только исходники, SQL-контракты, тестовые фикстуры и документацию.
- Не хранить generated-артефакты (`build/`, `.dart_tool/`) и IDE-состояние (`.idea/`, `*.iml`).
- Прототипы хранить отдельно от основного дерева, если они не участвуют в текущей поставке продукта.
