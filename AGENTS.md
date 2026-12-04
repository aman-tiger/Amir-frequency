# Amir-frequency — инструкции агентам

Обновлено: 2026-12-04. Наследовать `/Users/amanyessen/AGENTS.md` и
`/Users/amanyessen/.codex/RTK.md`. При старте прочитать
`/Users/amanyessen/NEW/mcp.json`, не выводя значения credentials.

## Начало работы

1. Прочитать `PLAN.md` целиком: там только оставшиеся задачи.
2. Проверить `git status --short --branch`; чужие изменения не откатывать,
   не включать в коммит. Сейчас отдельно оставлены `.gitignore`,
   `opencode.json`, `ios/Runner.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/`.
3. Репозиторий `https://github.com/aman-tiger/Amir-frequency.git`,
   рабочая ветка `taha-new-master`. `main` имеет отдельную старую историю;
   unrelated-history merge и force-push не делать.
4. Вопрос пользователя — только объяснение; изменения по явной команде.
   Безопасную разрешённую работу не блокировать повторными подтверждениями.

## Неприкосновенные ограничения

- Сохранить Qonversion; не мигрировать в Superwall.
- Не менять цены, продукты, периоды, trial/eligibility, порядок и default.
  Точные store metadata ещё требуют проверки.
- Никакого аудио без активного SDK entitlement `premium`, включая Water,
  native media controls и бывшие `isFree`. Действующий подтверждённый trial
  даёт доступ; отмена автопродления не равна истечению entitlement.
- Не возвращать `track.isFree || isPremiumUser` или локальный
  `has_purchased` как доказательство доступа.
- Close оставить; default true. Native запрет dismiss не реализован.
  Закрытие пейволла ведёт на locked landing, а не даёт бесплатное аудио.
- Никаких reviewer/date обходов, фиктивных медицинских эффектов, отзывов
  или анализа ответов. ATT при запуске, оценка на третьем экране спустя
  одну секунду — последнее явное решение владельца.
- Работа в `core` была прямо разрешена владельцем для этой задачи.
  Это не разрешение на другие проекты/credential stores/поиск секретов.
- Не выводить токены, сертификаты, FCM tokens, secret values. Не скачивать
  GitHub Secrets и не обходить обязательные MCP human-approval формы.
- Новые функции отложены. Известные проблемы контента в `PLAN.md` не
  выдавать за исправленные после зелёных UI/playback тестов.

## Карта кода

| Область | Пути и назначение |
| --- | --- |
| Старт и маршруты | `lib/main.dart`: сервисы, locale, entitlement routing |
| Онбординг | `lib/features/onboarding/controllers/onboarding_controller.dart`, `views/onboarding_screen.dart`, `onboarding_copy.dart` |
| Пейволл | `lib/features/subscription/views/paywall_screen.dart`; старый `paywall_controller.dart` не источник remote цен |
| Подписка | `lib/core/services/qonversion_service.dart`: SDK, loadScreen, entitlement, remote policy |
| Воспроизведение | `lib/core/services/audio_service.dart`, `playback_commands.dart`: сериализация, latest-wins, Stop/revocation, таймеры |
| Данные | `lib/core/services/storage_service.dart`: IDs, tombstones, local/cloud queues, locale; `firebase_service.dart`: server reads/auth lifecycle |
| Notifications/analytics | `lib/core/services/notification_service.dart`, `analytics_service.dart` |
| Каталог | `lib/core/data/tracks_data.dart`, `audio_assets.dart`, `lib/core/models/track_model.dart`, `assets/audio/` |
| Home и оболочка | `lib/features/home/views/home_screen.dart`, `main_shell.dart`, `controllers/home_controller.dart` |
| Post-paywall стиль | `lib/features/home/widgets/studio.dart`, `sound_wave_art.dart`, `library_copy.dart`; глобальную тему онбординга не менять попутно |
| Остальные экраны | `lib/features/{player,favourites,water_eject,settings}/views/`, включая `settings/views/support_screen.dart` |
| Переводы | `lib/core/localization/app_translations.dart` объединяет onboarding/library copy; 12 локалей |
| Сервер | `functions/src/index.ts`, `functions/test/notification-safety.test.cjs` |
| Native/build | `ios/Podfile`, `ios/Runner/Info.plist`, `android/app/src/main/AndroidManifest.xml`, `.github/workflows/build.yml` |

Не менять IDs избранного на частоты или переведённые подписи. Неизвестные
legacy-записи сохранять, не запускать через фиктивный `custom_freq.wav`.
Bundle aliases допустимы только для побайтово идентичных файлов.

## Проверки

Единая команда из корня: `python3 scripts/checks.py`.
Она запускает Flutter app tests/analyzer, Python contracts, `source_base`
plugin tests, Functions TypeScript noEmit и mocked Node tests; без deploy.

- Общие тесты — `test/`; критические гонки playback/storage отдельно в
  `test/playback_critical_test.dart`, `test/storage_critical_test.dart`.
- Доступ/пейволл — `test/access_test.dart`, `test/paywall_test.dart`;
  UI/локали — `test/post_paywall_ui_test.dart`, `test/widget_test.dart`.
- Полная карта проверок и приоритетов — `test/README.md`.
- Реальные Flutter PNG: `flutter test --no-pub tool/capture_studio_test.dart`.
- Asset audit: `python3 scripts/audit_audio.py --output design/post-paywall/audio-audit.json`.
- Последний полный локальный прогон: 182 app + 6 Python + 3 plugin +
  4 Functions tests; analyzer/TypeScript чистые. Это не native/purchase QA.

Локально Flutter 3.44.4, CI 3.35.2. Не делать массовый upgrade:
`pub get` на локальной версии пересчитывает пять SDK-пинов lockfile.
Перед включением изменений lockfile проверять diff. CocoaPods сохраняется,
SwiftPM auto-migration в эту поставку не включать.

## Qonversion и дизайн

- Проект Hum razz, UID `cxm1PO8A`; screen `Q9SgP3MO`, context `final_screen`.
- Entitlement `premium`; продукты `weekly_premium`, `monthly_premium`,
  `year_premium`; snapshot: weekly → yearly, default `year_premium`.
- `design/qonversion/README.md`: snapshot, локальный кандидат, ограничения.
  Snapshot status modified не доказывает опубликованное состояние.
- Разрешена отдельная неопубликованная копия с сохранением оригинала и
  финансовых условий, но создание блокировалось серверным подтверждением.
  Не повторять обычный вопрос владельцу, не обходить серверную форму.
- Дизайн переносится через кабинет: `update_screen` меняет только имя.
  `draft.json` — референс, не валидированный upload payload.

## Поставка и логи

- Владелец явно разрешил push текущей поставки в `taha-new-master` и TestFlight.
  Это не постоянное разрешение на будущие push, App Store release или Functions deploy.
- `.github/workflows/build.yml`: push/dispatch, iOS IPA → TestFlight;
  также Android AAB → Google Play internal draft. Build number:
  `106 + github.run_number`. Не угадывать его по pubspec `1.0.0+107`.
- Коммит `07d7286` имеет `[ci skip]`: если push не создаст запуск,
  использовать существующий `workflow_dispatch`, не переписывать историю.
- `gh run list --workflow build.yml`, `gh run view RUN_ID --json jobs`,
  `gh run watch RUN_ID --exit-status`; failed logs читать с маскированием
  секретов. Не считать Actions upload подтверждением Apple processing.
- Проверять SHA запуска и каждый шаг, особенно signing/export/upload;
  сообщать URL, build number, ошибку/итог. Production runtime logs отдельно.

## Документация

- `PLAN.md` — незавершённое; выполненное убирать после записи доказательств.
- `design/onboarding-plan-2026-12-04.md` — архив старой спецификации/статусов.
- `POST_PAYWALL_PLAN.md` — история аудита и реализации, §12 известные аудиодефекты.
- `design/post-paywall/README.md` — скриншоты, тесты, ограничения и размер.
- Не заявлять исправление всех звуков: 7 неверных подписей и 8 возможных
  разрывов петель ещё требуют отдельной работы. Functions safeguards
  только в исходниках, production не изменён.
