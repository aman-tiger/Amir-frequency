# Компактный пейволл и проверка trial — 2026-12-07

## Запрос владельца

В build210 весь пейволл уходил под прокрутку, включая цены, CTA и Privacy.
Владелец просит уменьшить экран, удалить строку выбранного звука («Нежный луг»)
и проверить layout тестами. После зелёных проверок владелец отдельно дал команду
«отправляй»: разрешены commit/push и текущий workflow TestFlight, включая
Android internal draft. Публичный App Store release не разрешён.

## Изменения

- Выбранный в onboarding звук и его декоративная карточка удалены с пейволла.
- Тарифы компактнее: название и полная цена в строке, годовой эквивалент и
  реальный trial ниже; цена списания остаётся заметнее эквивалента.
- Checkout (оба тарифа, условия продления, покупка, No Payment Now при годовом
  trial, Restore/Terms/Privacy) закреплён внизу при стандартном размере текста.
- Фото использует оставшуюся высоту, а не постоянные 210px. Заголовок и четыре
  пункта владельца сохранены. На самом маленьком экране верх может прокручиваться,
  но цены и правовые ссылки не уезжают вниз.
- При увеличенном тексте/низком landscape экране и длинных сообщениях остаётся
  доступная прокрутка без обрезания. Это явное исключение из single-screen fit.
- Убрана дублирующая длинная справка об управлении магазином. Полная цена,
  период, trial при eligibility и автопродление, Terms/Privacy/Restore сохранены.

## Trial: документация, а не предположение

Прочитаны действующие официальные страницы:

- https://documentation.qonversion.io/docs/displaying-products
- https://documentation.qonversion.io/docs/making-purchases
- https://developer.apple.com/help/app-store-connect/test-a-beta-version/testing-subscriptions-and-in-app-purchases-in-testflight/

На iOS introductory offer выбирает StoreKit; создавать второй trial в Qonversion
или передавать Android offerId не нужно. Связанный продукт должен оставаться
`year_premium` → `com.taha.frequencytone.premium.yearly`. По коду выбранный продукт
фиксируется перед транзакцией и передаётся в purchaseWithResult; removeOffer,
promotionalOffer или другой подмены оффера нет. Повторная проверка кнопки и trial
на предыдущем source:73 targeted tests прошли. Это не доказательство device payload.

SDK обновляет SKProduct при каждом запуске. Для показа пробного периода важны
наличие trialPeriod и право пользователя на introductory offer в этой группе.
Apple window не контролируется нашим Flutter текстом. Нельзя диагностировать
отсутствие trial только по дате «сегодня»: TestFlight использует ускоренные
подписки, а Sandbox-аккаунт допускает изменение скорости. Прежний категоричный
вывод ассистента по одной дате был необоснован.

Владелец сообщил, что добавил Free/3 Days в App Store Connect. Фактический оффер,
страны/даты и store payload на его телефоне всё ещё независимо не проверены.
Qonversion MCP сейчас недоступен; никаких удалённых изменений не сделано.

## Проверки

Добавлены проверки координат всех checkout-элементов без предварительного scroll
на320×568,375×667,390×844,430×932, с safe-area и обеими eligibility ветками во всех
12 локалях. Реальный SF/Roboto шрифт вместо квадратного Ahem обязателен.
Целевой прогон: **90 тестов прошли**, включая 2 PNG captures.
Финальный `python3 scripts/checks.py`: **376 app / 34 Python / 3 plugin /
4 Functions**, analyzer и TypeScript чистые.
Лог: временный `amir-paywall-fit-full-checks.log`. Первый полный прогон
остановился на analyzer warning о mock preferences в tool capture; test-only
аннотация добавлена строго к этой строке, затем весь runner повторён успешно.

`tool/capture_paywall_fit_test.dart` создаёт Flutter PNG для русского eligible/
ineligible состояния. Все цены/eligibility в этих превью — fixtures, не StoreKit.
