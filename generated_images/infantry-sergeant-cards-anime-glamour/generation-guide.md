# Dream Soldiers — повтор генерации аниме-карточек

## Повторить одну из десяти карточек

1. Прикрепите PNG нужной героини из папки [references](references). Это точная копия исходной карточки, которую ImageGen получил для последней серии.
2. Возьмите полный английский промпт этой героини из [imagegen-prompts.txt](imagegen-prompts.txt). Референс в промпте обозначен как Image 1.
3. Запустите встроенный ImageGen с одним референсом и одним результатом на карточку. Для нового наряда или позы той же героини обновите абзац `Character direction` в её промпте.

[imagegen-settings.json](imagegen-settings.json) содержит точные аргументы всех десяти вызовов. Пути к референсам указаны относительно папки с JSON. Для прямого вызова инструмента передайте их как абсолютные пути в `referenced_image_paths`. JSON можно использовать как справочник для вызова.

- В вызове использовались `prompt`, `referenced_image_paths` и `transparent_background: false`.
- Вертикальные пропорции 2:3 задавались текстом промпта. Все десять карточек получились в PNG размером 1024 × 1536.
- Модель, её версия, seed, качество и степень редактирования оставались на усмотрение встроенного инструмента. При повторном запуске мелкие детали иллюстрации могут отличаться.

## Создать новую героиню в этом стиле

Прикрепите одну готовую карточку **из этой серии** как Image 1. Выберите карточку с близкой композицией или цветовым контрастом. Для новой героини задайте собственные черты лица, причёску, силуэт, позу, палитру и значок. Если у героини уже есть отдельный эскиз, приложите его вторым изображением и добавьте в шаблон фразу `Use Image 2 as the character identity reference.`

Замените поля в квадратных скобках и отправьте промпт вместе с референсом.

```text
Create one vertical 2:3 collectible character card for Dream Soldiers. Image 1 is the reference for the 2D anime rendering, angular card border, framing and nameplate. Draw an original adult heroine with the identity and pose described below.

The heroine is [age] years old, with [distinctive face, skin tone, eyes, hair and expression]. Her pose is [gesture, body angle and gaze]. She wears [fitted futuristic costume, shape, materials and accessories]. Make the illustration glamorous and self-assured. Use [main and accent colors], [simple graphic background] and [small bonus glyph].

Use deliberate dark contours, expressive mature anime eyes, saturated flat colors and sharp two-tone cel shading. Frame the heroine from head to mid-thigh, with room for her hands and hair. Show all four clipped corners of a slim two-tone border. Keep the final 17% of the card for a dark angular nameplate with an ivory condensed uppercase name, a tiny glyph and a smaller widely tracked uppercase class line. Render exactly these two lines on the panel.

[HEROINE NAME IN UPPERCASE]
[CLASS IN UPPERCASE]
```

В этой коллекции используются классы `INFANTRY SERGEANT` и `ANTI-TANK SERGEANT`. Действующие игровые бонусы перечислены в [rules.md](rules.md).
