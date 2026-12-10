# Amir-frequency — инструкции агентам

Обновлено: 2026-12-08. Наследовать `/Users/amanyessen/AGENTS.md` и
`/Users/amanyessen/.codex/RTK.md`. При старте прочитать
`/Users/amanyessen/NEW/mcp.json`, не выводя значения credentials.

## Последний статус — 2026-12-08

- `69a0e3e`, **1.0.1 (211)**: [run105](https://github.com/aman-tiger/Amir-frequency/actions/runs/47818540110)
  зелёный, TestFlight upload успешен. Компактный пейволл без «Нежного луга»;
  376 app / 34 Python / 3 plugin / 4 Functions, analyzer/TypeScript чистые.
  Apple processing, device/purchase QA и публичный App Store release не подтверждены.
- Trial настраивается в Apple, повторно в Qonversion не создаётся.
  На телефоне владельца trial пока не подтверждён; дата «сегодня» в TestFlight
  сама по себе ничего не доказывает. Не заявлять устранение этой проблемы.
- Готовые Header/Search PNG: `~/Desktop/Frequency-AppStore-Assets/`,
  3840×1646 и 3840×2560, RGB без alpha; в App Store Connect не загружались.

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
  Уточнение владельца 2026-12-07: годовой тариф должен иметь trial 3 дня.
  Сначала проверить существующий оффер Apple; не создавать дубль и не считать
  текст старого пейволла доказательством оффера. До проверки не заявлять настройку.
- Бесплатный тариф по решению владельца 2026-12-07: первые три звука общего
  каталога (`velvet_night`, `peaceful_drift`, `amber_glow`) и Water доступны
  без подписки, в том числе offline. Источник разрешения — `AudioAccessPolicy`.
  Остальные звуки требуют активного SDK entitlement `premium`.
  Действующий подтверждённый trial даёт Premium; отмена автопродления
  не равна истечению entitlement.
- Старые `track.isFree` и локальный `has_purchased` не доказывают доступ.
  Нативная очередь/Next/Previous не должны содержать платные источники без
  Premium. При отзыве/истечении остановить платное аудио и удалить его очередь;
  бесплатные звуки и Water остаются доступны. Не подменять это paywall UI gate.
- Close оставить видимым сейчас, включая ревью; default true. Новый Flutter
  пейволл читает `main_paywall.paywall_close_visible` из Qonversion и управляет
  X/Back вместе. Legacy NoCodes имеет отдельный capability fallback.
  Закрытие ведёт сразу на Home, без ожидания сети и без автозапуска аудио.
  Каталог/вкладки доступны без подписки; playback gate остаётся в AudioService.
- Никаких reviewer/date обходов, фиктивных медицинских эффектов, отзывов
  или анализа ответов. ATT при запуске сохраняется. После отклонения
  1.0.1 (212) не запрашивать оценку при запуске, в онбординге или переходе на
  пейволл; ручной Rate Us в Settings остаётся отдельным действием пользователя.
- Работа в `core` была прямо разрешена владельцем для этой задачи.
  Это не разрешение на другие проекты/credential stores/поиск секретов.
- Не выводить токены, сертификаты, FCM tokens, secret values. Не скачивать
  GitHub Secrets и не обходить обязательные MCP human-approval формы.
- Новые функции отложены. Известные проблемы контента в `PLAN.md` не
  выдавать за исправленные после зелёных UI/playback тестов.
  Исключение: владелец явно разрешил бесплатный тариф выше 2026-12-07.
  Архивные планы описывают прежнюю политику и не отменяют это решение.

## Карта кода

| Область | Пути и назначение |
| --- | --- |
| Старт и маршруты | `lib/main.dart`: сервисы, locale, entitlement routing |
| Онбординг | `lib/features/onboarding/controllers/onboarding_controller.dart`, `views/onboarding_screen.dart`, `onboarding_copy.dart` |
| Пейволл | `lib/features/subscription/views/paywall_screen.dart` → `qonversion_paywall_screen.dart`; цены/eligibility из SDK, `models/paywall_catalog.dart`; старый controller не источник цен |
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
- QA revision 2026-12-06: полный `python3 scripts/checks.py` — 226 app +
  34 Python + 3 plugin + 4 Functions; analyzer/TypeScript чистые.
  Это не native/purchase QA; [отчёт](design/qa-revision-2026-12-06.md).

Локально Flutter 3.44.4, CI 3.35.2. Не делать массовый upgrade:
`pub get` на локальной версии пересчитывает пять SDK-пинов lockfile.
Перед включением изменений lockfile проверять diff. CocoaPods сохраняется,
SwiftPM auto-migration в эту поставку не включать.

### Миграция iOS — 2026-12-05

- После запуска199 владелец сообщил о падении. Найдена пропущенная миграция
  `UIScene`; успешная компиляция не доказывала native launch. Владелец явно
  разрешил план Flutter3.44.4/UIScene/native gate и новую TestFlight-поставку.
  Новая CI версия Flutter —3.44.4 для обеих платформ, не возвращать3.35.2.
  `scripts/ios_launch_test.py` запускает настоящий XCUITest через RunnerTests
  (бывший пустой unit target), без mocks/доступа в обход entitlement.
  Обязателен iOS27+ runtime; отсутствие runtime — ошибка, не skip.
  Готовый IPA также проверяется на scene manifest и точный Bundle ID.
  Присланный BackgroundShortcutRunner disk-writes report — не crash приложения.
- Run99 впервые прошёл native compilation и запустил XCUITest, но онбординг
  не появился за120s при живом процессе. `lib/main.dart` больше не должен ждать
  NotificationService/FCM/Firestore до первого кадра: optional push init вынесен
  в post-frame callback. Статический контракт `test/startup_contract_test.py`;
  окончательное доказательство — неизменённый настоящий native UI test.
- Владелец утвердил план Xcode27.2 / SDK27.2 / minimum iOS15 с проверками
  после каждого изменения и последующей TestFlight-сборкой.
- `.github/workflows/build.yml`: runner `xcode-27`, явный `DEVELOPER_DIR`
  для Xcode27.2; не полагаться на default образа (27.1).
- `scripts/verify_ios_build.py`: реальные toolchain и exported IPA gates
  перед загрузкой. Версии SDK не подделывать в Info.plist.
- Minimum15.0: `ios/Podfile`, `ios/Runner.xcodeproj/project.pbxproj`,
  `ios/Flutter/AppFrameworkInfo.plist`. `scripts/ios_deployment_target.rb`
  сохраняет более высокий minimum конкретного Pod, не понижать до15 вслепую.
- Девять regression-проверок — `test/ios_migration_test.py`; полный
  локальный прогон:182 app /17 Python /3 plugin /4 Functions, analyzer/tsc чистые.
  Это не доказательство совместимости CI Flutter3.35.2 и native runtime;
  в CI также добавлены Python/app tests до импорта сертификатов.
- Не обновлять Flutter/плагины без необходимости, не мигрировать попутно
  на Swift6/SwiftPM и не менять подписку/credentials.
- Отчёт и оставшаяся native/Apple проверка:
  `design/ios-sdk-migration-2026-12-05.md`. iOS14 лишается новых обновлений;
  сохранение поддержки iOS15 требует отдельного тестирования на старой ОС.
- Итог миграции: `25c565e`, Actions run93 `47494750898` полностью зелёный.
  CI Flutter3.35.2:182 app/17 Python passed; настоящий IPA **1.0.1 (199)**,
  SDK27.2/minimum15.0, подпись и TestFlight upload успешны.
  ITMS-90725/90068 отсутствуют в доступных upload logs.
  Apple post-upload processing и device QA ещё не подтверждены.
  Не повторять ненужный upgrade Flutter ради этих предупреждений.

## Qonversion и дизайн

- Hotfix 2026-12-07:
  QProductType.trial/intro — тоже подписки; не отвергать их как InApp.
  Fixtures декодировать через SDK JSON, не принуждать Trial к Subscription.
  Язык первого запуска — предпочтения устройства, ручной выбор приоритетнее;
  12 локалей / 11 языков. Короткие tab_* не подменяют полные заголовки.
  [Воспроизведение и проверки](design/locale-paywall-fix-2026-12-07.md).
- С 2026-12-06 default — собственный Flutter-пейволл с Qonversion SDK:
  Последнее решение владельца 2026-12-07: `No Payment Now` показывать только
  при выбранном годовом тарифе с подтверждённым SDK trial; на остальных скрывать.
  Trial — только по SDK eligibility/metadata.
  Пейволл не должен прятать тарифы/CTA/Restore/Terms/Privacy ниже экрана:
  checkout закреплён при стандартном тексте; фото использует оставшуюся высоту.
  Карточку выбранного onboarding-звука («Нежный луг») не возвращать.
  При крупном тексте/низком landscape допустима доступная прокрутка без обрезки.
  Weekly → Yearly, default yearly и продукты сохранены. Полная цена списания
  заметнее месячного эквивалента. Исходный NoCodes экран не менялся/не публиковался.
- Восемь экранов онбординга, без пустой волны/повторного контекста; draft v2.
  Семь pure-tone WAV и восемь петель исправлены в source с приватным backup.
  Избранное/IDs сохранены; реальное прослушивание ещё обязательно.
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

### GitHub auth и текущий запуск

- Push поставки выполнен: `38f71d8..a5f1727`. Автоматически создан
  [Actions run 47381458129 / №90](https://github.com/aman-tiger/Amir-frequency/actions/runs/47381458129),
  SHA `a5f17278e5bb4d7892be3c2eacc200c3b6457727`; расчётный build **196**.
  Попытка 1 не получила runner. Попытка 2: archive и fallback export IPA
  успешны, upload отклонён Apple (90062/90186): версия 1.0.0 закрыта.
  Android успешно загружен в internal draft. В TestFlight build 196 не доставлен.
- Подробности и дальнейший результат — `design/testflight-2026-12-04.md`.
  Владелец разрешил версию 1.0.1, исправление CI и новый push/build.
  Перед новой отправкой проверить тесты; не перезапускать старый SHA:
  увеличение одного build number не устраняет закрытую версию 1.0.0.
- Первоначальный push получил 403: переменная `GITHUB_TOKEN` выбирала
  `amanvelikiigmailcom`, несмотря на подключённый `aman-tiger`.
  Не менять remote и не запрашивать новые секреты ради обхода этой ошибки.
- Для этого репозитория с существующей авторизацией сработало:

  ```sh
  env -u GITHUB_TOKEN -u GH_TOKEN gh auth switch --hostname github.com --user aman-tiger
  env -u GITHUB_TOKEN -u GH_TOKEN git -c credential.helper= -c 'credential.helper=!gh auth git-credential' push origin taha-new-master
  env -u GITHUB_TOKEN -u GH_TOKEN gh run list --workflow build.yml
  ```

  Исключение переменных действует только для команды; значения не читать,
  не печатать и не сохранять. Команда push выше — справка, не постоянное
  разрешение на новые отправки.

- Старый workflow раскрыл декодированный App Store Connect API-ключ в логах.
  Владелец пока отказался от замены credentials; риск остаётся открытым.
  Новый код маскирует PEM целиком и построчно до передачи через GITHUB_ENV.
  Не печатать raw logs: при чтении через CLI сначала удалять PEM-блоки
  и прочие secret values до вывода инструменту/в чат.
  Не отзывать ключ/удалять серверные логи без отдельного разрешения.

## Документация

- `PLAN.md` — незавершённое; выполненное убирать после записи доказательств.
- `design/onboarding-plan-2026-12-04.md` — архив старой спецификации/статусов.
- `POST_PAYWALL_PLAN.md` — история аудита и реализации, §12 известные аудиодефекты.
- `design/post-paywall/README.md` — скриншоты, тесты, ограничения и размер.
- Не заявлять исправление всех субъективных аудиопроблем: 7 частот и 8 петель
  исправлены в source и проверены реальными PCM-тестами; native gaplessness,
  приятность и Water MP3 ещё требуют device QA. Functions safeguards
  только в исходниках, production не изменён.
