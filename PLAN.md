# Оставшиеся задачи Amir-frequency

Обновлено: 2026-12-04. Только незавершённые задачи; выполненное не дублировать.
История: [онбординг](design/onboarding-plan-2026-12-04.md),
[post-paywall реализация](POST_PAYWALL_PLAN.md#10).
Новые функции отложены владельцем. Приоритет — TestFlight и проверка на телефоне.

## 1. TestFlight — текущая задача

- [ ] Отправить `taha-new-master` в origin по прямой команде владельца.
- [ ] Проверить Actions `.github/workflows/build.yml`: сборка, подпись, export IPA,
  шаг Upload to TestFlight. Если push пропущен из-за `[ci skip]` в коммите
  `07d7286`, запустить существующий workflow через workflow_dispatch.
- [ ] Записать URL запуска, SHA, фактический build number и итог iOS job.
  Номер сборки вычисляется как `106 + github.run_number`, не из `+107` pubspec.
- [ ] Дождаться обработки Apple; отличать успешную загрузку от доступности
  тестировщикам. Не заявлять готовность TestFlight только по зелёной компиляции.
- [ ] При ошибке изучить конкретный failed step без раскрытия секретов;
  исправления кода/CI повторно проверить до отправки.

Push разрешён для этой поставки. Workflow также собирает Android и отправляет
draft в Google Play internal; публичного релиза в нём нет. Firebase Functions
не деплоятся этим workflow и сейчас не разрешены к деплою.

## 2. Критические проверки на устройстве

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

## 3. Известные дефекты аудиоконтента — НЕ исправлены

Численный анализ исходных 42 WAV: двухсекундные stereo-синусы; отсутствие
full-scale samples не доказывает субъективное качество или медицинский эффект.

### Неверные подписи 7 пресетов

| ID | Подпись Hz | Фактические L/R Hz |
| --- | ---: | --- |
| cellular_renewal | 528 | 220 / 228 |
| body_harmony | 432 | 220 / 226 |
| immune_support | 285 | 220 / 225 |
| nerve_soothe | 174 | 220 / 224 |
| tissue_repair | 639 | 220 / 229 |
| deep_restoration | 396 | 220 / 227 |
| complete_wellness | 741 | 220 / 230 |

- [ ] Согласовать честную семантику: частота тона и binaural-разность — разные
  величины. У остальных 35 файлов подписи совпадают с разностью каналов,
  а не с прямым низкочастотным тоном.
- [ ] Исправить соответствие подписи/сигнала без лечебных обещаний, сохранив
  стабильные IDs и избранное. В рамках текущей отправки файлы не заменять.

### Возможные щелчки на петлях

- [ ] Проверить и исправить большой разрыв на стыке у `amber_glow`,
  `soft_twilight`, `lunar_rhythm`, `quiet_sanctuary`, `azure_stillness`,
  `silk_comfort`, `flowing_consciousness`, `cosmic_connection`.
  Слышимость пока не проверена на устройстве.
- [ ] Проверить phase continuity, seamless loops, stereo separation, фактические
  частоты, RMS/peak и Water MP3; добавить регрессионные signal-тесты.
  Ненулевой обычный шаг между соседними samples сам по себе не дефект.
- [ ] Оценить повторяющийся контент и приятность длительного прослушивания.
  Не скачивать/заменять аудио без согласования лицензии и назначения.

Исходники: `assets/audio/`; каталог `lib/core/data/tracks_data.dart`;
bundle aliases `lib/core/data/audio_assets.dart`. Первичные результаты анализа:
[POST_PAYWALL_PLAN.md §12](POST_PAYWALL_PLAN.md#12).

## 4. Qonversion / предложение / аналитика

- [ ] Сравнить реально опубликованный `final_screen` с сохранённым modified
  editor snapshot: `design/qonversion/baseline.json`.
- [ ] Получить фактические store prices, периоды, trial eligibility и условия;
  проверить CTA/disclosure для eligible и ineligible пользователей.
  Цены, продукты, trial, порядок и default selection не менять.
- [ ] Перенести дизайн через кабинет на отдельную неопубликованную копию.
  `update_screen` меняет только имя, `draft.json` не layout-upload payload.
  Не обходить серверную human-approval форму; публикация отдельно не разрешена.
- [ ] Исследовать native Close/Back/swipe capability. Сейчас
  `nativeDismissControlSupported=false`, effective Close всегда true;
  не объявлять удалённый запрет dismiss реализованным и не скрывать крестик.
- [ ] Уточнить NoCodes события pending/canceled/trial/paid без вывода фактов
  по одному имени продукта; проверить отсутствие дублей аналитики.
- [ ] Проверить native media title при смене языка и Google Fonts offline.

## 5. Backend и размер — после TestFlight

- [ ] Отдельно согласовать deploy Functions; проверить production scheduler/
  HTTP endpoint и логи после деплоя. Локальная защита не меняет работающий сервер.
- [ ] Проверить реальные IPA/App Store download и native SDK breakdown.
  Экономия declared uncompressed assets ≈48% — не замер download size.
- [ ] Исследовать lossless-компрессию только с PCM/loop/native-проверками.
  Не ухудшать offline, не удалять используемые SDK/языки/функции.
- [ ] При необходимости split-debug-info с отдельным хранением символов.
  Очистка build/Pods уменьшает рабочую папку, не установленное приложение.

## Правило закрытия задач

Удалять выполненные пункты из этого файла после записи результата, команды,
SHA/run URL и ограничений в соответствующий отчёт `design/`. Unit/widget tests
не заменяют реальные платежи, обработку Apple или device QA.
