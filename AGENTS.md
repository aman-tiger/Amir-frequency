# Amir-frequency — правила и передача контекста

Обновлено: 2026-12-04. Наследовать правила `/Users/amanyessen/AGENTS.md` и `/Users/amanyessen/.codex/RTK.md`.

## Активная задача

Прочитать [PLAN.md](PLAN.md) полностью перед продолжением. Это актуальная подробная спецификация с текстами, ветвлением, дизайном, ограничением доступа и критериями проверки. Более ранние предложения в чате про бесплатное демо и смену тарифов отменены владельцем.

В текущей сессии выполнена локальная реализация онбординга/ограничения аудио и подготовлен локальный дизайн-кандидат Qonversion. Live Qonversion, push и deploy не выполнялись. Актуальный отчёт — PLAN.md §12 и design/qonversion/README.md; более ранние записи ниже описывают исходную сессию, не текущий результат.

## Обязательные ограничения

- Сохранить Qonversion. Не мигрировать в Superwall.
- Не менять текущие цены, продукты, длительности, trial, eligibility, порядок и default selection. Реальные live значения ещё не прочитаны — не угадывать их.
- Нужен жёсткий доступ: никакого аудио до активного entitlement (покупка либо подтверждённая активация текущего trial). Не отменять trial ради требования «до покупки».
- Крестик сейчас оставить. Спроектировать удалённое управление его видимостью; значение по умолчанию `true`. Само скрытие сейчас не разрешено.
- Dismiss пейволла не даёт бесплатного аудио. Все обходные пути должны быть закрыты независимо от крестика.
- Не делать скрытых переключений для ревьюеров, по дате ревью или иной отдельной логики проверки. Будущее удалённое изменение режима — отдельное явное действие.
- Работать с болью через честные вопросы и отражение потребности; не придумывать диагнозы, медицинские эффекты, дефицит, отзывы или анализ ответов.
- Не читать/искать папки `core` и файлы внутри без прямого указания владельца на конкретные пути. Для реализации звукового ограничения это может понадобиться: сначала назвать нужные пути и получить разрешение, не обходить запрет копией/историей Git.
- Не показывать значения ключей, токенов, сертификатов. В GitHub Actions при проверке были 24 секрета, все 17 имён, используемых workflow, присутствовали. Значения/валидность не проверялись, локально эти секреты не скачивались.
- Безопасные локальные изменения, чтение, подготовка макетов и тесты выполнять автоматически. Разрешение на конкретное действие сохраняется в сессии: не задавать повторный вопрос в чате.
- Владелец явно разрешил создать отдельную неопубликованную копию Qonversion Q9SgP3MO в Hum razz/cxm1PO8A и загрузить туда новый дизайн, сохранив оригинал, final_screen, цены и продукты. На этот объём не запрашивать повторное разрешение в чате. Это не разрешение на публикацию.
- Push (проект не pureline), публикация/изменение действующего экрана и деплой требуют отдельного конкретного разрешения. Обязательные серверные human-approval формы MCP не подменять автоматическим ответом; AGENTS.md не может отменить требования внешнего сервера.

## Репозиторий и найденные точки

- Каталог: `/Users/amanyessen/NEW/Amir-frequency`.
- Origin: `https://github.com/aman-tiger/Amir-frequency.git`.
- Ветка `taha-new-master`, HEAD на момент клонирования `38f71d8126248718bcf6165566455ebd689a6b4c` (`final fix`, 2026-04-28).
- `main` — отдельная старая история; не выполнять unrelated-history merge. PR #15 — открытый draft-аудит без изменений файлов; замечания требуют повторной проверки.
- Flutter приложение `hertz_frequency`; pubspec version `1.0.0+107` при чтении.
- Онбординг: `lib/features/onboarding/views/onboarding_screen.dart`, `lib/features/onboarding/controllers/onboarding_controller.dart`.
- Активная оболочка NoCodes: `lib/features/subscription/views/paywall_screen.dart`; context key в комментарии `final_screen`, UID `Q9SgP3MO` — подтвердить через аккаунт.
- Старый `paywall_controller.dart` не считать доказательством текущего remote UI/цен.
- `lib/main.dart`: маршруты, подписчик на `/main`, завершивший онбординг без подписки на `/paywall`.
- `lib/features/home/controllers/home_controller.dart`: обнаружено условие `track.isFree || isPremiumUser` — противоречит новой модели.
- `lib/features/water_eject/views/water_eject_screen.dart`: отдельный запуск аудио, тоже требует общей проверки доступа.
- NoCodes close сейчас отправляет на `/main`; action finished само по себе не доказательство entitlement.

## Qonversion MCP — состояние подключения

- Успешно выполнено `codex mcp add Qonversion --url https://mcp.qonversion.io/mcp`.
- OAuth завершился `Successfully logged in.`.
- `codex mcp get Qonversion` подтвердил enabled streamable_http сервер.
- В текущей сессии инструменты Qonversion не появились. После перезапуска заново обнаружить доступные инструменты. Не утверждать доступ к live экрану только на основании успешного login.
- Ключи Qonversion не найдены среди имён активных env vars, в global.env и проверенных стандартных конфигурациях. Это не доказательство отсутствия ключей во всей системе. Не искать в core или читать credential stores ради обхода.
- Через MCP сначала read-only определить нужный проект и снять исходное состояние экрана/продуктов. Не менять цены, trial, продукты или права доступа в кабинете без необходимости и разрешения.

## Следующий шаг

После восстановления сессии проверить MCP, прочитать реальный пейволл и продукты, уточнить тексты преимуществ по фактическому доступу, затем подготовить конкретные макеты и локальную реализацию по PLAN.md. Не считать plan-файлы реализацией и не заявлять, что конверсия гарантированно повысится.

## Тесты — 2026-12-04

- Был единственный шаблонный Counter increments smoke test (кнопки + в приложении нет); integration_test/ не найден.
- test/widget_test.dart заменён двумя настоящими widget-тестами: welcome → Continue → второй экран; выбор/изменение возраста и цели с сохранением при возврате.
- `flutter test --no-pub --reporter expanded`: **2/2 passed** на Flutter 3.44.4 / Dart 3.12.2 после `flutter pub get`.
- `flutter analyze --no-pub test/widget_test.dart`: **No issues found**.
- Pub get временно адаптировал 5 SDK-зависимостей lockfile к установленному Flutter; изменения pubspec.lock и сгенерированных iOS xcconfig восстановлены из исходного чистого состояния. При следующем pub get локальный Flutter может снова пересчитать SDK-пины; не делать массовый upgrade.
- В PLAN.md раздел 11 — обязательные тесты будущего hard paywall/entitlement/remote Close. Эти проверки ещё НЕ реализованы, поскольку самого нового поведения нет.
- Тесты не обращаются к настоящим платежам и не подтверждают sandbox покупки или runtime на телефоне. При редизайне обновить проверки старых текстов и маршрутов по утверждённому варианту.


## Актуальная передача — локальная реализация 2026-12-04

- Владелец явно разрешил перечисленные core-пути: services/audio_service.dart, qonversion_service.dart, storage_service.dart, analytics_service.dart; localization/app_translations.dart; чтение data/tracks_data.dart и models/track_model.dart. Это не разрешение исследовать другие core-файлы.
- Последняя правка владельца: ATT при запуске, оценка на третьем экране спустя 1 сек; порядок сохранить. Код и тест это сохраняют. Прежнее предложение убрать раннюю оценку отменено.
- Qonversion MCP работает. Нужный проект — Hum razz/cxm1PO8A. Q9SgP3MO оказался ID экрана, не project UID. Context final_screen, status modified. Entitlement premium → weekly_premium/monthly_premium/year_premium.
- Разработаны новый ветвящийся onboarding, сохранение starting choice, SDK-entitlement gate в AudioService и main route, locked landing, безопасные callbacks/retry/restore NoCodes. Не возвращать обход track.isFree/local has_purchased.
- Новые строки в lib/features/onboarding/onboarding_copy.dart: 78 ключей × 12 локалей; AppTranslations объединяет их.
- Локальные макеты/contract snapshot: design/qonversion. Кандидат сохраняет products/order/default/price bindings/trial text. Исправляет только несуществующий badge alias annual → year_premium. Не публиковать до сверки реальной eligibility/цен/условий и native QA.
- Remote Close: схема парсится, default true. nativeDismissControlSupported=false, поэтому эффективный Close остаётся true даже при remote false. Поддержка полноценного нативного запрета dismiss в SDK11.3.0 не реализована; не заявлять обратное.
- Проверки: flutter test --no-pub --reporter expanded — 70/70 passed (включая параллельно добавленные library/catalog тесты). Python contracts — 4/4. Целевой analyze 18 путей — без замечаний. Offline HTML — 24 layout-проверки (12 языков × 100%/200%, ширина320). Capture helper сгенерировал Flutter PNG; все эти проверки без реальных покупок.
- В рабочем дереве появились параллельные изменения .gitignore, home_screen.dart, home/widgets, test/home_screen_test.dart, catalog_assets_test.dart, test/README.md, POST_PAYWALL_PLAN.md, opencode.json. Они не принадлежат этой реализации; не откатывать и не приписывать себе. Тестовые прогоны могут пересекаться с другой сессией.
- Остаток полной задачи: PLAN.md §12 и design/qonversion/README.md — native/sandbox/офлайн cold-launch/media controls, exact store metadata, published-state compare, native remote Close capability и детализация платёжной аналитики. Локальную готовность не выдавать за публикацию или полное закрытие плана.


## Последнее состояние перед коммитом — 2026-12-04

- Владелец явно попросил локальный коммит. Push не запрошен; он запускает Actions/TestFlight в taha-new-master, поэтому автоматически его не делать.
- Последние изменения/проверки: PLAN.md §13. Qonversion ^11.12.1, официальный loadScreen, защита от stale entitlement responses, 84 теста полного рабочего дерева / 66 тестов этой реализации, 4 Python-контракта.
- Обязательная поправка по MCP: update_screen по официальной документации меняет только name; draft.json не является валидированным upload payload. Дизайн через кабинет. Скрипт и JSON нужны как проверяемый локальный референс.
- Повторные подтверждения владельца уже получены для отдельного неопубликованного черновика. Однако confirm_destructive_action дважды вернул Action cancelled by user; список экранов не изменился. Не утверждать, что владелец нажимал Cancel: возможна автоматическая отмена MCP-форм клиентом Codex с approval_policy=never. Не обходить серверную human approval форму.
- Не искать секреты в credential stores и не скачивать GitHub Secrets ради обхода. Нет подписанного native build или sandbox-покупок; локальный simulator build остановлен на pod install, Firebase plist отсутствует.
