# Оставшиеся задачи Amir-frequency

Обновлено: 2026-12-06. Только незавершённые задачи; выполненное не дублировать.
История: [онбординг](design/onboarding-plan-2026-12-04.md),
[post-paywall реализация](POST_PAYWALL_PLAN.md#10).
Новые функции отложены владельцем. Приоритет — TestFlight и проверка на телефоне.

## Приоритет: исправление Trial/локалей после build208

Локально воспроизведены и исправлены отказ SDK Trial-продукта, принудительный
English при первом запуске и переносы таб-бара. Полный прогон зелёный.
[Доказательства и оставшиеся ограничения](design/locale-paywall-fix-2026-12-07.md).

- [ ] Дождаться CI и TestFlight upload hotfix: владелец отдельно дал команду
  «отправь в тестфлайт». Публичный App Store release не разрешён.
- [ ] На реальном устройстве проверить реальные цены/trial/restore и переход
  ошибки в тарифы; локальные SDK JSON-fixtures не являются StoreKit-покупкой.
- [ ] Проверить native автолокаль, ручной выбор и короткие вкладки. Support
  сейчас открывает mailto:support@flyprox.com; другой адрес требует указания.

## 0. QA revision после замечаний владельца — ещё не поставлена

- [ ] Проверить на устройстве новую source-реализацию: Close → Home, просмотр
  всех вкладок без подписки, аудио только по entitlement, Next на первом запуске,
  восемь экранов онбординга и возобновление draft.
- [ ] Проверить Sandbox покупки/eligibility/restore и новый Flutter-пейволл
  через Qonversion SDK. No Payment Now убрано из новой реализации; старый
  опубликованный NoCodes экран не менялся. Close сейчас default true;
  native X/Back/swipe и будущий Remote Config false требуют device QA.
- [ ] Дождаться новой поставки: владелец подтвердил GitHub + TestFlight,
  включая Android internal draft. Публичный App Store release не разрешён.
  SHA/run/build и результат upload записывать отдельно от Apple processing.

Доказательства, ограничения и превью:
[QA revision 2026-12-06](design/qa-revision-2026-12-06.md).

## 1. Xcode 27.2 / iOS 15 — текущая задача

- [ ] Устранить падение build199 на старте: отсутствовала миграция `UIScene`.
  Код миграции и pin Flutter3.44.4 подготовлены; обязателен реальный native
  launch gate перед новой загрузкой. Присланный отчёт BackgroundShortcutRunner
  относится к Apple Shortcuts, не к нашему Bundle ID и не доказывает причину.
- [ ] Пройти CI native UI test: cold launch до онбординга, background/return,
  повторный запуск с сохранением sandbox; затем проверить новый TestFlight.
  Локально нет simulator runtime, физический iPhone недоступен.
- [ ] Подтвердить последующую обработку Apple/email для **1.0.1 (199)**:
  ITMS-90725 / ITMS-90068 уже отсутствуют в логах успешной загрузки run93,
  но post-upload processing ещё не проверен.
  [Отчёт миграции](design/ios-sdk-migration-2026-12-05.md),
  [история поставки](design/testflight-2026-12-04.md).
- [ ] Дождаться обработки Apple; отличать успешную загрузку от доступности
  тестировщикам. Не заявлять готовность TestFlight только по зелёной компиляции.
- [ ] При ошибке изучить конкретный failed step без раскрытия секретов;
  исправления кода/CI повторно проверить до отправки.

Push разрешён для этой поставки. Workflow также собирает Android и отправляет
draft в Google Play internal; публичного релиза в нём нет. Firebase Functions
не деплоятся этим workflow и сейчас не разрешены к деплою.

## 2. Критические проверки на устройстве

- [ ] Закрыть инцидент с раскрытым App Store Connect API-ключом: владелец
  пока отказался от ротации. Исправление маскирования предотвращает новый
  вывод, но не обезвреживает ранее раскрытый ключ. Не считать риск устранённым;
  отзыв/замена и удаление старых логов требуют отдельного разрешения.

- [ ] Новый пользователь / inactive / expired: ни один вход, включая Water,
  deep link, mini-player и lock-screen, не запускает звук без SDK entitlement.
- [ ] Sandbox покупка, trial, restore; cancel/pending/error не разблокируют.
  Отменённое автопродление не лишает ещё действующего entitlement.
- [ ] Отзыв доступа во время playback/loading; очередь очищается и не оживает.
- [ ] Cold launch offline отдельно для нового пользователя и ранее
  подтверждённого подписчика; ошибка SDK, retry, dismiss/Back/swipe.
- [ ] Фактический звук iOS/Android, быстрые переключения, пауза/Stop/Cancel,
  Water, таймеры и воспроизведение после возврата из фона.
- [ ] Bluetooth, отключение наушников, звонки/interruptions, lock-screen,
  повторный запуск приложения. Логи без FCM-токенов/персональных данных.
- [ ] Проверить все пять вкладок, язык и сохранение после перезапуска,
  избранное offline/online, ссылки, поддержку и restore на реальном устройстве.

## 3. Аудио — source исправлен, нужно прослушивание

Семь pure-tone частот и восемь петель исправлены с backup, стабильными IDs
и проверкой реального PCM. [Хеши и параметры](design/audio-repair-2026-12-06.json),
[метод и rollback](design/qa-revision-2026-12-06.md#audio-repair-and-rollback).
Остальные 35 пресетов — binaural-разность каналов, не прямой низкий тон.

- [ ] Проверить слышимость стыков и переключений на устройствах, реальный
  decoder/native loop, stereo separation, громкость и неизменённый Water MP3.
  Математическая периодичность PCM не доказывает gapless native playback.
- [ ] Оценить повторяющийся контент и приятность длительного прослушивания.
  Не скачивать/заменять аудио без согласования лицензии и назначения.

Исходники: `assets/audio/`; каталог `lib/core/data/tracks_data.dart`;
bundle aliases `lib/core/data/audio_assets.dart`. Первичные результаты анализа:
[POST_PAYWALL_PLAN.md §12](POST_PAYWALL_PLAN.md#12).

## 4. Qonversion / предложение / аналитика

- [ ] Получить фактические store prices, периоды, trial eligibility и условия;
  проверить CTA/disclosure для eligible и ineligible пользователей.
  Цены, продукты, trial, порядок и default selection не менять.
- [ ] Подтвердить native Close/Back/swipe у нового Flutter-пейволла и поведение
  Qonversion `main_paywall.paywall_close_visible`. Флаг сейчас отсутствует —
  действует true. Remote payload/публикацию не менять без актуальной команды.
  Legacy NoCodes capability fallback не путать с новым Flutter экраном.
- [ ] Уточнить NoCodes события pending/canceled/trial/paid без вывода фактов
  по одному имени продукта; проверить отсутствие дублей аналитики.
- [ ] Проверить native media title при смене языка и Google Fonts offline.

## 5. Backend и размер — после TestFlight

- [ ] Отдельно согласовать deploy Functions; проверить production scheduler/
  HTTP endpoint и логи после деплоя. Локальная защита не меняет работающий сервер.
- [ ] Проверить реальные IPA/App Store download и native SDK breakdown.
  После аудиоремонта declared audio — 16 297 064 bytes; старые ≈48% экономии
  больше не описывают этот source. Это не замер download size.
- [ ] Исследовать lossless-компрессию только с PCM/loop/native-проверками.
  Не ухудшать offline, не удалять используемые SDK/языки/функции.
- [ ] При необходимости split-debug-info с отдельным хранением символов.
  Очистка build/Pods уменьшает рабочую папку, не установленное приложение.

## Правило закрытия задач

Удалять выполненные пункты из этого файла после записи результата, команды,
SHA/run URL и ограничений в соответствующий отчёт `design/`. Unit/widget tests
не заменяют реальные платежи, обработку Apple или device QA.
