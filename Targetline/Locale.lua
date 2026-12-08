-- Targetline: язык интерфейса аддона (русский / английский / немецкий / испанский / французский).
-- В коде все тексты написаны по-русски; T() возвращает перевод для выбранного языка.
local _, ns = ...
ns = ns or {}

local Locale = { lang = "ru", bound = {}, listeners = {} }
ns.Locale = Locale

Locale.LANGUAGES = {
    { key = "ru", name = "Русский" },
    { key = "en", name = "English" },
    { key = "de", name = "Deutsch" },
    { key = "es", name = "Español" },
    { key = "fr", name = "Français" },
}

Locale.en = {
    -- Сообщения в чат
    ["полосы здоровья врагов выключены — аддону не к чему крепиться. "] =
        "enemy nameplates are turned off, so the addon has nothing to attach to. ",
    ["Включите их клавишей V."] = "Turn them on with the V key.",
    ["включён."] = "enabled.",
    ["выключен."] = "disabled.",
    ["кнопка у миникарты скрыта."] = "minimap button hidden.",
    ["игра не даёт аддону двигать кастбар и имя врага — до перезагрузки их ставит игра."] =
        "the game doesn't let the addon move the enemy cast bar and name — the game places them until reload.",
    ["ошибок в журнале: %d (последняя: %s)"] = "errors in log: %d (last: %s)",
    ["Профили"] = "Profiles",
    ["Сохранить текущий профиль"] = "Save current profile",
    ["Название профиля:"] = "Profile name:",
    ["Отмена"] = "Cancel",
    ["Выбрать готовый профиль…"] = "Choose a ready profile…",
    ["Выберите готовый профиль"] = "Choose a ready profile",
    ["Добро пожаловать в Targetline!"] = "Welcome to Targetline!",
    ["С нуля"] = "From scratch",
    ["Пропустить"] = "Skip",
    ["введите название профиля."] = "enter a profile name.",
    ["профиль «%s» сохранён."] = "profile “%s” saved.",
    ["Профиль «%s» уже есть. Заменить?"] = "Profile “%s” already exists. Replace it?",
    ["Загрузить профиль «%s»? Текущие настройки заменятся."] = "Load profile “%s”? Current settings will be replaced.",
    ["профиль «%s» загружен."] = "profile “%s” loaded.",
    ["Удалить профиль «%s»?"] = "Delete profile “%s”?",
    ["Загрузить"] = "Load",
    ["Удалить"] = "Delete",
    ["Сохранённых профилей пока нет."] = "No saved profiles yet.",
    ["кнопка у миникарты показана."] = "minimap button shown.",
    ["работает только для разбойника."] = "works for rogues only.",

    -- Звуки
    ["Метка на карте"] = "Map ping",
    ["Предупреждение рейда"] = "Raid warning",
    ["Проверка готовности"] = "Ready check",
    ["Срабатывание эффекта"] = "Power aura",
    ["Тик отсчёта"] = "Countdown tick",
    ["Будильник"] = "Alarm clock",
    ["Будильник 2"] = "Alarm clock 2",
    ["Будильник 3"] = "Alarm clock 3",
    ["Конец отсчёта"] = "Countdown finished",
    ["Эмоция босса"] = "Boss emote",
    ["Шёпот босса"] = "Boss whisper",
    ["Личное сообщение"] = "Whisper",
    ["Сообщение Battle.net"] = "Battle.net message",
    ["Приглашение в группу"] = "Group invite",
    ["Задание выполнено"] = "Quest complete",
    ["Вход на поле боя"] = "Battleground ready",
    ["Ловушка готова"] = "Trap ready",
    ["Эпическая добыча"] = "Epic loot",
    ["Сообщение ГМ"] = "GM message",
    ["Колокольчик"] = "Chime",
    -- 0.22: кнопка Kick у полосы каста
    ["Размер кнопки"] = "Button size",
    ["Справа"] = "Right",
    -- 0.23: кнопки у полосы здоровья, сдвиги
    ["Нет зелий в сумках"] = "No potions in your bags",
    ["0 — по центру полосы. Меняется только вне боя."] = "0 is the bar's center. Changes only out of combat.",
    ["Кнопка «Ускользание»"] = "\"Evasion\" button",
    ["Сдвиг по горизонтали"] = "Horizontal offset",
    ["Сдвиг по вертикали"] = "Vertical offset",
    ["Какое зелье"] = "Which potion",
    ["Кнопка Kick"] = "Kick button",
    ["Кнопка зелья"] = "Potion button",
    ["Показать все индикации"] = "Show all indicators",
    ["Все элементы в предпросмотре на любой вкладке."] = "Every element in the preview, on any tab.",
    ["Клик — открыть эту настройку."] = "Click to open this setting.",
    ["Клик — выпить зелье. Число — сколько осталось."] = "Click to drink the potion. The number is how many are left.",
    ["Слева"] = "Left",

    -- Выравнивание и вид отметок
    ["По левому краю"] = "Left edge",
    ["По центру"] = "Center",
    ["По правому краю"] = "Right edge",
    ["Искра полосы"] = "Bar pip",
    ["Деление шкалы опыта"] = "Experience bar notch",
    ["Риска полосы заклинаний"] = "Cast bar tick",
    ["Засечка рамки"] = "Frame tick",
    ["Искра"] = "Spark",
    ["Простая линия"] = "Plain line",

    -- Приёмы и вкладки
    ["Коварный удар"] = "Sinister Strike",
    ["Потрошение"] = "Eviscerate",
    ["Общее"] = "General",
    ["Полосы"] = "Bars",
    ["Комбо-поинты"] = "Combo Points",
    ["Приёмы"] = "Abilities",

    -- Кнопка у миникарты
    ["Включён"] = "Enabled",
    ["Выключен"] = "Disabled",
    ["Левый клик"] = "Left-click",
    ["окно настроек"] = "settings window",
    ["Правый клик"] = "Right-click",
    ["включить / выключить"] = "enable / disable",
    ["Перетащить"] = "Drag",
    ["сдвинуть кнопку"] = "move the button",

    -- Окно настроек
    ["Прослушать"] = "Play",
    ["По умолчанию"] = "Default",
    ["Настроить"] = "Configure",
    ["Основное"] = "Main",
    ["Язык / Language"] = "Language / Язык",
    ["Включить аддон"] = "Enable addon",
    ["Только в бою"] = "In combat only",
    ["Вне боя этот элемент скрыт, остальные сдвигаются на его место."] =
        "Out of combat this element is hidden and the others move into its place.",
    ["Свечение"] = "Glow",
    ["Расположение"] = "Layout",
    ["Перетаскивайте строки или двигайте стрелками."] = "Drag the rows or move them with the arrows.",
    ["Полоса энергии"] = "Energy bar",
    ["Полоса здоровья врага"] = "Enemy health bar",
    ["Полоса врага стоит на месте. Ставьте остальное выше или ниже неё."] =
        "The enemy bar stays put. Place the rest above or below it.",
    ["Показывать"] = "Show",
    ["Выше"] = "Up",
    ["Ниже"] = "Down",
    ["Кнопка у миникарты"] = "Minimap button",
    ["Без кнопки окно открывается командой /tl."] = "Without the button, open this window with /tl.",
    ["Сбросить все настройки"] = "Reset all settings",
    ["/tl — это окно,  /tl on / off — включить / выключить,  /tl presets — готовые профили"] =
        "/tl — this window,  /tl on / off — enable / disable,  /tl presets — ready profiles",
    ["Показывать полосу энергии"] = "Show the energy bar",
    ["Высота полосы"] = "Bar height",
    ["Отступ"] = "Offset",
    ["Кастбар врага"] = "Enemy cast bar",
    -- 0.19.5: подсказки предпросмотра
    ["Цена Коварного удара. Горит, когда энергии хватает."] = "Sinister Strike cost. Lit when you have enough energy.",
    ["Цена Потрошения. Видна с нужного числа комбо-поинтов, горит, когда энергии хватает."] =
        "Eviscerate cost. Shown from the chosen combo points, lit when you have enough energy.",
    ["Горит, пока можно бить без потери энергии."] = "Lit while you can strike without wasting energy.",
    ["Цена Riposte. Видна несколько секунд после парирования."] =
        "Riposte cost. Shown for a few seconds after you parry.",
    ["Цена Kick. Видна, пока цель кастует."] = "Kick cost. Shown while the target is casting.",
    ["Урон Потрошения"] = "Eviscerate damage",
    ["Сколько здоровья снимет Потрошение (оценка)."] = "How much health Eviscerate takes (estimate).",
    ["Комбо-поинты на цели. На пяти — свечение и звук."] = "Combo points on the target. At five: glow and sound.",
    ["Имя цели. Его рисует игра, аддон может переставить."] = "Target name. Drawn by the game; the addon can move it.",
    ["Каст врага. Его рисует игра, аддон может переставить."] =
        "Enemy cast. Drawn by the game; the addon can move it.",
    ["Ваше здоровье. Ниже 35% полоса краснеет."] = "Your health. Below 35% the bar turns red.",
    ["Здоровье цели. Остальное стоит над ней или под ней."] = "Target health. Everything else goes above or below it.",
    ["Имя врага"] = "Enemy name",
    ["Заклинание врага"] = "Enemy spell",
    ["Ставить по списку"] = "Place by the list",
    ["Ставить по списку «Расположение»"] = "Place by the Layout list",
    ["Только у цели. Вкл — по списку «Расположение», выкл — как ставит игра."] =
        "Your target only. On: by the Layout list. Off: where the game puts it.",
    ["Расстояние до соседа со стороны полосы врага. Меньше нуля — элементы налезут друг на друга."] =
        "Gap to the neighbor on the enemy bar's side. Below zero, elements overlap.",
    ["Засечки цен приёмов настраиваются на вкладке «Приёмы»."] =
        "Ability cost ticks are set up on the “Abilities” tab.",
    ["Показывать комбо-поинты"] = "Show combo points",
    ["Выравнивание"] = "Alignment",
    ["Масштаб"] = "Scale",
    ["Сдвиг влево / вправо"] = "Offset left / right",
    ["Сигнал на 5 комбо-поинтах"] = "Alert at 5 combo points",
    ["Свечение и вспышка"] = "Glow and flash",
    ["Звук"] = "Sound",
    ["Какой звук"] = "Which sound",
    ["Отметьте приёмы. У каждого справа от окна появится значок с его настройками."] =
        "Check the abilities. Each gets an icon on the right side of the window with its settings.",
    ["Цвет свечения"] = "Glow color",
    ["Яркость свечения"] = "Glow brightness",
    ["Толщина свечения"] = "Glow width",
    ["С какого числа комбо-поинтов"] = "From combo points",
    ["Урон на полосе здоровья врага"] = "Damage on the enemy health bar",
    ["Показывать ожидаемый урон"] = "Show expected damage",
    ["Подсвечивает здоровье, которое снимет Потрошение. Оценка: без брони и крита."] =
        "Highlights the health Eviscerate will take. Estimate: no armor or crits.",
    ["Красная рамка, если убьёт"] = "Red frame if it kills",
    ["Рамка вокруг полосы врага, если Потрошение его добьёт (оценка)."] =
        "A frame around the enemy bar if Eviscerate would finish it (estimate).",
    ["Настройки — в отдельном окне: кнопка у миникарты или /tl."] =
        "Settings are in a separate window: the minimap button or /tl.",
    ["Открыть настройки Targetline"] = "Open Targetline settings",
    ["Да"] = "Yes",
    ["Нет"] = "No",
    ["Предпросмотр"] = "Preview",
    ["Картинка вокруг центра экрана, как у срабатываний в ретейле. Горит, пока условие выполнено."] =
        "An image around the screen center, like retail proc alerts. Stays lit while the condition holds.",
    ["Картинка"] = "Image",
    ["Картинки подсветок из игры, по классам. Наведите на название — она покажется на экране."] =
        "Spell alert images from the game, by class. Hover over a name to see it on screen.",
    ["Положение"] = "Position",
    ["Размер"] = "Size",
    ["Видимость"] = "Opacity",
    ["Горит с этого числа комбо-поинтов, если энергии хватает."] =
        "Lit from this many combo points if you have enough energy.",

    -- Shank

    -- Riposte
    ["После парирования, пока Riposte готов, — даже если энергии мало."] =
        "After a parry, while Riposte is ready — even if energy is low.",
    ["Цвет полосы"] = "Bar color",
    ["Цель начала каст, а Kick готов и энергии хватает."] = "The target started casting, Kick is ready and you have the energy.",
    ["По бокам"] = "Sides",
    ["По бокам снаружи"] = "Sides, outer",
    ["Сверху"] = "Top",
    ["Снизу"] = "Bottom",
    ["Разбойник"] = "Rogue",
    ["Воин"] = "Warrior",
    ["Паладин"] = "Paladin",
    ["Охотник"] = "Hunter",
    ["Жрец"] = "Priest",
    ["Рыцарь смерти"] = "Death Knight",
    ["Шаман"] = "Shaman",
    ["Маг"] = "Mage",
    ["Чернокнижник"] = "Warlock",
    ["Монах"] = "Monk",
    ["Друид"] = "Druid",
    ["Общие"] = "Generic",
    ["Азарт охоты 1"] = "Thrill of the Hunt 1",
    ["Азарт охоты 2"] = "Thrill of the Hunt 2",
    ["Азарт охоты 3"] = "Thrill of the Hunt 3",
    ["Белый тигр"] = "White Tiger",
    ["Берсерк"] = "Berserk",
    ["Благосклонность природы"] = "Nature's Grace",
    ["Большое сияние"] = "Big glow",
    ["Бык"] = "Ox",
    ["Бык 2"] = "Ox 2",
    ["Бык 3"] = "Ox 3",
    ["Великий крестоносец"] = "Grand Crusader",
    ["Внезапная смерть"] = "Sudden Death",
    ["Внезапный рок"] = "Sudden Doom",
    ["Вскипание крови"] = "Blood Boil",
    ["Демоническое ядро"] = "Demonic Core",
    ["Демоническое ядро (стоячее)"] = "Demonic Core (upright)",
    ["Длань света"] = "Hand of Light",
    ["Дуга 1"] = "Arc 1",
    ["Дуга 2"] = "Arc 2",
    ["Дуга 3"] = "Arc 3",
    ["Дуга 4"] = "Arc 4",
    ["Дуга 5"] = "Arc 5",
    ["Дуга 6"] = "Arc 6",
    ["Заморозка мозгов"] = "Brain Freeze",
    ["Змей"] = "Serpent",
    ["Знамение ясности"] = "Omen of Clarity",
    ["Импульс"] = "Impact",
    ["Иней"] = "Rime",
    ["Искусство войны"] = "Art of War",
    ["Клыки и когти"] = "Tooth and Claw",
    ["Концентрированный огонь"] = "Focus Fire",
    ["Корона 1"] = "Crown 1",
    ["Корона 2"] = "Crown 2",
    ["Лапа тигра"] = "Tiger Palm",
    ["Ледяные пальцы"] = "Fingers of Frost",
    ["Лунное затмение"] = "Lunar Eclipse",
    ["Мастер-стрелок"] = "Master Marksman",
    ["Машина смерти"] = "Killing Machine",
    ["Меч и щит"] = "Sword and Board",
    ["Мясорубка"] = "Slice and Dice",
    ["На изготовку"] = "Lock and Load",
    ["Некрополь"] = "Necropolis",
    ["Обличение"] = "Denounce",
    ["Обратный поток"] = "Backlash",
    ["Обратный поток (зелёный)"] = "Backlash (green)",
    ["Огненная полоса"] = "Hot Streak",
    ["Оружие водоворота"] = "Maelstrom Weapon",
    ["Оружие водоворота 1"] = "Maelstrom Weapon 1",
    ["Оружие водоворота 2"] = "Maelstrom Weapon 2",
    ["Оружие водоворота 3"] = "Maelstrom Weapon 3",
    ["Оружие водоворота 4"] = "Maelstrom Weapon 4",
    ["Падающие звёзды"] = "Shooting Stars",
    ["Прилив"] = "High Tide",
    ["Прилив крови"] = "Blood Surge",
    ["Прилив света"] = "Surge of Light",
    ["Прилив тьмы"] = "Surge of Darkness",
    ["Прозорливость"] = "Serendipity",
    ["Расплавленное ядро"] = "Molten Core",
    ["Расплавленное ядро (зелёное)"] = "Molten Core (green)",
    ["Рассвет"] = "Daybreak",
    ["Сверкание"] = "Fulmination",
    ["Слово Тьмы: Безумие"] = "Shadow Word: Insanity",
    ["Солнечное затмение"] = "Solar Eclipse",
    ["Сумерки"] = "Nightfall",
    ["Тень смерти"] = "Shadow of Death",
    ["Тигр"] = "Tiger",
    ["Тёмное превращение"] = "Dark Transformation",
    ["Тёмный тигр"] = "Dark Tiger",
    ["Удар чёрного быка"] = "Blackout Kick",
    ["Ультиматум"] = "Ultimatum",
    ["Усиление беса"] = "Imp Empowerment",
    ["Усиление беса (зелёное)"] = "Imp Empowerment (green)",
    ["Хитрость бандита"] = "Bandit's Guile",
    ["Хищная стремительность"] = "Predatory Swiftness",
    ["Хищная стремительность (зелёная)"] = "Predatory Swiftness (green)",
    ["Чародейские стрелы"] = "Arcane Missiles",
    ["Чародейские стрелы 1"] = "Arcane Missiles 1",
    ["Чародейские стрелы 2"] = "Arcane Missiles 2",
    ["Чародейские стрелы 3"] = "Arcane Missiles 3",
    ["Эхо стихий"] = "Echo of the Elements",
    ["Яростный выпад"] = "Raging Blow",
    ["Ярость Громовой Ярости"] = "Fury of Stormrage",
    ["Остановить"] = "Pause",
    ["Остановить анимацию и показать все элементы сразу."] = "Freeze the animation and show every element at once.",
    ["Аддон выключен"] = "Addon disabled",
    ["Русский"] = "Русский",

    ["Размер полосы врага примерный — возьмите врага в цель."] =
        "The enemy bar size is approximate — target an enemy.",
    ["Сдвиг от выбранного выравнивания, в пикселях."] = "Offset from the chosen alignment, in pixels.",

    -- Здоровье игрока
    ["Ваше здоровье"] = "Your health",
    ["Показывать ваше здоровье"] = "Show your health",
    ["Ваше здоровье рядом с энергией. Ниже 35% полоса краснеет."] =
        "Your health next to the energy. Below 35% the bar turns red.",
    ["Текст"] = "Text",
    ["Без текста"] = "No text",
    ["Проценты"] = "Percent",
    ["Число"] = "Number",

    -- 1.1.0: единые настройки приёмов (засечка, цвет полосы энергии, кнопка, сигнальный оверлей)
    ["Всегда"] = "Always",
    ["Пока видна засечка"] = "While the tick is visible",
    ["Пока горит засечка"] = "While the tick is lit",
    ["Засечка цены на шкале энергии. Свечение и звук, когда энергии хватает."] =
        "Cost tick on the energy bar. Glow and sound when you have enough energy.",
    ["Засечка цены с нужного числа комбо-поинтов и ожидаемый урон на полосе здоровья врага."] =
        "Cost tick from the chosen number of combo points and the expected damage on the enemy health bar.",
    ["Засечка: ниже неё бейте — энергия от удара не пропадёт."] =
        "Tick: strike below it and no energy from the hit is wasted.",
    ["Только после парирования: засечка, цвет полосы энергии, звук и оверлей."] =
        "Only after a parry: tick, energy bar color, sound and overlay.",
    ["Засечка цены, пока цель кастует. Горит, когда Kick готов."] =
        "Cost tick while the target is casting. Lit when Kick is ready.",
    ["Кнопка Коварного удара"] = "Sinister Strike button",
    ["Кнопка Потрошения"] = "Eviscerate button",
    ["Кнопка Shank"] = "Shank button",
    ["Кнопка Riposte"] = "Riposte button",
    ["Клик — Коварный удар по цели. Серая, пока засечка не горит."] =
        "Click — Sinister Strike on the target. Grey while the tick is not lit.",
    ["Клик — Потрошение по цели. Серая, пока засечка не горит."] =
        "Click — Eviscerate on the target. Grey while the tick is not lit.",
    ["Клик — Shank по цели. Серая, пока засечка не горит."] =
        "Click — Shank on the target. Grey while the tick is not lit.",
    ["Клик — Riposte по цели. Серая, пока засечка не горит."] =
        "Click — Riposte on the target. Grey while the tick is not lit.",
    ["Появляется, пока цель кастует. Клик — сбить каст."] = "Shows while the target is casting. Click to interrupt.",
    ["Засечка Коварного удара"] = "Sinister Strike tick",
    ["Засечка Потрошения"] = "Eviscerate tick",
    ["Засечка Shank"] = "Shank tick",
    ["Засечка Riposte"] = "Riposte tick",
    ["Засечка Kick"] = "Kick tick",
    ["Ваша энергия. Засечки на ней — цены приёмов."] = "Your energy. The ticks on it are ability costs.",
    ["Кнопка"] = "Button",
    ["Засечка на шкале энергии"] = "Tick on the energy bar",
    ["Цвет горящей засечки. Пока не горит — вдвое темнее."] = "Color of the lit tick. Twice as dark while not lit.",
    ["0 — по середине выбранной полосы. Меняется только вне боя."] =
        "0 is the middle of the chosen bar. Changes only out of combat.",
    ["Сигнальный оверлей"] = "Alert overlay",
    ["Показывать оверлей"] = "Show the overlay",
    ["Родной звук оверлея"] = "Built-in overlay sound",
    ["Звук оверлея из ретейла. Заменяет звуковой сигнал засечки."] =
        "The retail overlay sound. Replaces the tick sound alert.",
    ["Показывать засечку"] = "Show the tick",
    ["Вид засечки"] = "Tick style",
    ["Цвет засечки"] = "Tick color",
    ["Звуковой сигнал"] = "Sound alert",
    ["Цвет полосы энергии при срабатывании"] = "Energy bar color when triggered",
    ["Перекрашивать полосу энергии"] = "Recolor the energy bar",
    ["Показывать кнопку"] = "Show the button",
    ["Когда видна"] = "When shown",
    ["Серая — засечка видна, но ещё не горит."] = "Grey: the tick is visible but not lit yet.",
    ["Рядом с полосой"] = "Next to bar",
    ["Сдвиги — от середины этой полосы. Нет полосы на экране — нет и кнопки."] =
        "Offsets are from the middle of this bar. No bar on screen, no button.",
    ["Меняется только вне боя. Кнопка видна только у цели. Место кнопки не пропускает клики, даже пустое."] =
        "Changes only out of combat. The button shows on your target only. Its spot blocks clicks even when empty.",
    ["Стоит на цене удара (из игры — с учётом талантов). Горит, когда энергии хватает."] =
        "Sits at the strike's cost (from the game, talents included). Lit when you have enough energy.",
    ["Свечение, когда засечка горит"] = "Glow while the tick is lit",
    ["Звук, когда засечка загорается"] = "Sound when the tick lights up",
    ["Пока засечка горит."] = "While the tick is lit.",
    ["Кнопка у выбранной полосы. Клик — Коварный удар по цели."] =
        "A button by the chosen bar. Click — Sinister Strike on the target.",
    ["Видна с выбранного числа комбо-поинтов. Стоит на цене приёма. Горит, когда энергии хватает."] =
        "Visible from the chosen number of combo points. Sits at the ability's cost. Lit when you have enough energy.",
    ["С этого числа поинтов засечка видна. Цвет полосы — тоже."] =
        "From this many points the tick shows. The bar color too.",
    ["Кнопка у выбранной полосы. Клик — Потрошение по цели."] =
        "A button by the chosen bar. Click — Eviscerate on the target.",
    ["Стоит на «максимум энергии минус прибавка Shank» (15 или 25). Видна, если приём выучен и в левой руке оружие. Горит, когда приём готов и прибавка не уйдёт в потолок."] =
        "Sits at \"max energy minus the Shank gain\" (15 or 25). Visible if you know the ability and hold an off-hand weapon. Lit when it is ready and the gain won't hit the cap.",
    ["Кнопка у выбранной полосы. Клик — Shank по цели."] = "A button by the chosen bar. Click — Shank on the target.",
    ["Видна несколько секунд после парирования. Горит, когда приём готов и энергии хватает."] =
        "Visible for a few seconds after a parry. Lit when the ability is ready and you have enough energy.",
    ["Кнопка у выбранной полосы. Клик — Riposte по цели."] =
        "A button by the chosen bar. Click — Riposte on the target.",
    ["Видна, пока цель кастует (кроме непрерываемых кастов). Горит, когда Kick готов и энергии хватает."] =
        "Visible while the target is casting (except uninterruptible casts). Lit when Kick is ready and you have enough energy.",
    ["Кнопка у выбранной полосы, пока цель кастует. Клик — Kick по цели."] =
        "A button by the chosen bar while the target is casting. Click — Kick on the target.",
    ["«Всегда» у Kick — пока цель кастует. Серая — Kick не готов."] =
        "For Kick, \"Always\" means while the target is casting. Grey: Kick is not ready.",
    -- 1.2.0: Парализующий удар
    ["Пока цель кастует"] = "While the target is casting",
    ["Парализующий удар"] = "Gouge",
    ["Засечка цены — всегда или пока цель кастует. Горит, когда приём готов и энергии хватает."] =
        "Cost tick, always or while the target is casting. Lit when the ability is ready and you have enough energy.",
    ["Кнопка Парализующего удара"] = "Gouge button",
    ["Клик — Парализующий удар по цели. Серая, пока засечка не горит."] =
        "Click — Gouge on the target. Grey while the tick is not lit.",
    ["Засечка Парализующего удара"] = "Gouge tick",
    ["Цена Парализующего удара. Горит, когда приём готов и энергии хватает."] =
        "Gouge cost. Lit when the ability is ready and you have enough energy.",
    ["Стоит на цене приёма. Горит, когда приём готов и энергии хватает. Цель должна стоять к вам лицом — это аддон не проверяет."] =
        "Sits at the ability's cost. Lit when the ability is ready and you have enough energy. The target must face you; the addon cannot check that.",
    ["Засечка видна"] = "Tick visible",
    ["«Пока цель кастует» — как запасное прерывание, когда Kick на перезарядке."] =
        "\"While the target is casting\": a backup interrupt while Kick is on cooldown.",
    ["Кнопка у выбранной полосы. Клик — Парализующий удар по цели."] =
        "A button by the chosen bar. Click — Gouge on the target.",
    -- 1.3.0: Удар по почкам и Рваная рана
    ["Удар по почкам"] = "Kidney Shot",
    ["Рваная рана"] = "Rupture",
    ["Засечка цены с нужного числа комбо-поинтов. Горит, когда приём готов и энергии хватает."] =
        "Cost tick from the chosen number of combo points. Lit when the ability is ready and you have enough energy.",
    ["Засечка цены с нужного числа комбо-поинтов. Горит, когда энергии хватает."] =
        "Cost tick from the chosen number of combo points. Lit when you have enough energy.",
    ["Кнопка Удара по почкам"] = "Kidney Shot button",
    ["Кнопка Рваной раны"] = "Rupture button",
    ["Клик — Удар по почкам по цели. Серая, пока засечка не горит."] =
        "Click — Kidney Shot on the target. Grey while the tick is not lit.",
    ["Клик — Рваная рана по цели. Серая, пока засечка не горит."] =
        "Click — Rupture on the target. Grey while the tick is not lit.",
    ["Засечка Удара по почкам"] = "Kidney Shot tick",
    ["Засечка Рваной раны"] = "Rupture tick",
    ["Цена Удара по почкам. Видна с нужного числа комбо-поинтов, горит, когда приём готов и энергии хватает."] =
        "Kidney Shot cost. Visible from the chosen number of combo points, lit when the ability is ready and you have enough energy.",
    ["Цена Рваной раны. Видна с нужного числа комбо-поинтов, горит, когда энергии хватает."] =
        "Rupture cost. Visible from the chosen number of combo points, lit when you have enough energy.",
    ["Видна с выбранного числа комбо-поинтов. Стоит на цене приёма. Горит, когда приём готов и энергии хватает."] =
        "Visible from the chosen number of combo points. Sits at the ability's cost. Lit when the ability is ready and you have enough energy.",
    ["Кнопка у выбранной полосы. Клик — Удар по почкам по цели."] =
        "A button by the chosen bar. Click — Kidney Shot on the target.",
    ["Кнопка у выбранной полосы. Клик — Рваная рана по цели."] =
        "A button by the chosen bar. Click — Rupture on the target.",
    -- 1.4.0: Мясорубка и Ослабление доспеха
    ["Ослабление доспеха"] = "Expose Armor",
    ["Кнопка Мясорубки"] = "Slice and Dice button",
    ["Клик — Мясорубка. Серая, пока засечка не горит."] = "Click — Slice and Dice. Grey while the tick is not lit.",
    ["Кнопка Ослабления доспеха"] = "Expose Armor button",
    ["Клик — Ослабление доспеха по цели. Серая, пока засечка не горит."] =
        "Click — Expose Armor on the target. Grey while the tick is not lit.",
    ["Засечка Мясорубки"] = "Slice and Dice tick",
    ["Цена Мясорубки. Видна с нужного числа комбо-поинтов, горит, когда энергии хватает."] =
        "Slice and Dice cost. Visible from the chosen number of combo points, lit when you have enough energy.",
    ["Засечка Ослабления доспеха"] = "Expose Armor tick",
    ["Цена Ослабления доспеха. Видна с нужного числа комбо-поинтов, горит, когда энергии хватает."] =
        "Expose Armor cost. Visible from the chosen number of combo points, lit when you have enough energy.",
    ["Кнопка у выбранной полосы. Клик — Мясорубка."] = "A button by the chosen bar. Click — Slice and Dice.",
    ["Кнопка у выбранной полосы. Клик — Ослабление доспеха по цели."] =
        "A button by the chosen bar. Click — Expose Armor on the target.",
    -- 1.5.0: Удар в спину
    ["Удар в спину"] = "Backstab",
    ["Засечка цены на шкале энергии. Видна с кинжалом в правой руке, горит, когда энергии хватает."] =
        "Cost tick on the energy bar. Visible with a dagger in your main hand, lit when you have enough energy.",
    ["Кнопка Удара в спину"] = "Backstab button",
    ["Клик — Удар в спину по цели. Серая, пока засечка не горит."] =
        "Click — Backstab on the target. Grey while the tick is not lit.",
    ["Засечка Удара в спину"] = "Backstab tick",
    ["Цена Удара в спину. Видна с кинжалом в правой руке, горит, когда энергии хватает."] =
        "Backstab cost. Visible with a dagger in your main hand, lit when you have enough energy.",
    ["Видна с кинжалом в правой руке. Стоит на цене удара. Горит, когда энергии хватает. Аддон не проверяет стоите ли вы за спиной цели."] =
        "Visible with a dagger in your main hand. Sits at the strike's cost. Lit when you have enough energy. The addon does not check whether you are behind the target.",
    ["Кнопка у выбранной полосы. Клик — Удар в спину по цели."] =
        "A button by the chosen bar. Click — Backstab on the target.",
    -- 1.6.0: разделы вкладки «Приёмы»
    ["Бой"] = "Combat",
    ["Ликвидация"] = "Assassination",
    ["Скрытность"] = "Subtlety",
    ["Не изучен"] = "Not learned",
    -- 1.7.0: Гаррота, Внезапный удар, Подлый трюк, Ошеломление, Ослепление
    ["Гаррота"] = "Garrote",
    ["Засечка цены на шкале энергии. Видна в незаметности, горит, когда энергии хватает."] =
        "Cost tick on the energy bar. Visible in stealth, lit when you have enough energy.",
    ["Стоит на цене приёма. Горит, когда энергии хватает. Аддон не проверяет стоите ли вы за спиной цели."] =
        "Sits at the ability cost. Lit when you have enough energy. The addon does not check whether you are behind the target.",
    ["Кнопка у выбранной полосы. Клик — Гаррота по цели."] =
        "A button by the chosen bar. Click — Garrote on the target.",
    ["Засечка Гарроты"] = "Garrote tick",
    ["Цена Гарроты. Видна в незаметности, горит, когда энергии хватает."] =
        "Garrote cost. Visible in stealth, lit when you have enough energy.",
    ["Кнопка Гарроты"] = "Garrote button",
    ["Клик — Гаррота по цели. Серая, пока засечка не горит."] =
        "Click — Garrote on the target. Grey while the tick is not lit.",
    ["Внезапный удар"] = "Ambush",
    ["Засечка цены. Видна в незаметности с кинжалом в правой руке, горит, когда энергии хватает."] =
        "Cost tick. Visible in stealth with a dagger in your main hand, lit when you have enough energy.",
    ["Видна с кинжалом в правой руке. Стоит на цене приёма. Горит, когда энергии хватает. Аддон не проверяет стоите ли вы за спиной цели."] =
        "Visible with a dagger in your main hand. Sits at the ability cost. Lit when you have enough energy. The addon does not check whether you are behind the target.",
    ["Кнопка у выбранной полосы. Клик — Внезапный удар по цели."] =
        "A button by the chosen bar. Click — Ambush on the target.",
    ["Засечка Внезапного удара"] = "Ambush tick",
    ["Цена Внезапного удара. Видна в незаметности с кинжалом в правой руке, горит, когда энергии хватает."] =
        "Ambush cost. Visible in stealth with a dagger in your main hand, lit when you have enough energy.",
    ["Кнопка Внезапного удара"] = "Ambush button",
    ["Клик — Внезапный удар по цели. Серая, пока засечка не горит."] =
        "Click — Ambush on the target. Grey while the tick is not lit.",
    ["Подлый трюк"] = "Cheap Shot",
    ["Стоит на цене приёма. Горит, когда энергии хватает."] =
        "Sits at the ability cost. Lit when you have enough energy.",
    ["Кнопка у выбранной полосы. Клик — Подлый трюк по цели."] =
        "A button by the chosen bar. Click — Cheap Shot on the target.",
    ["Засечка Подлого трюка"] = "Cheap Shot tick",
    ["Цена Подлого трюка. Видна в незаметности, горит, когда энергии хватает."] =
        "Cheap Shot cost. Visible in stealth, lit when you have enough energy.",
    ["Кнопка Подлого трюка"] = "Cheap Shot button",
    ["Клик — Подлый трюк по цели. Серая, пока засечка не горит."] =
        "Click — Cheap Shot on the target. Grey while the tick is not lit.",
    ["Ошеломление"] = "Sap",
    ["Засечка цены. Видна в незаметности, пока цель не в бою, горит, когда энергии хватает."] =
        "Cost tick. Visible in stealth while the target is out of combat, lit when you have enough energy.",
    ["Видна, пока цель не в бою (если игра это скрывает — не учитывается). Стоит на цене приёма. Горит, когда энергии хватает. Подходит ли цель для Ошеломления, аддон не проверяет."] =
        "Visible while the target is out of combat (ignored if the game hides it). Sits at the ability cost. Lit when you have enough energy. The addon does not check whether the target can be sapped.",
    ["Кнопка у выбранной полосы. Клик — Ошеломление по цели."] =
        "A button by the chosen bar. Click — Sap on the target.",
    ["Засечка Ошеломления"] = "Sap tick",
    ["Цена Ошеломления. Видна в незаметности, пока цель не в бою, горит, когда энергии хватает."] =
        "Sap cost. Visible in stealth while the target is out of combat, lit when you have enough energy.",
    ["Кнопка Ошеломления"] = "Sap button",
    ["Клик — Ошеломление по цели. Серая, пока засечка не горит."] =
        "Click — Sap on the target. Grey while the tick is not lit.",
    ["Ослепление"] = "Blind",
    ["Засечка цены. Горит, когда приём готов, энергии хватает и есть Ослепляющий порошок."] =
        "Cost tick. Lit when the ability is ready, you have enough energy and you carry Blinding Powder.",
    ["Стоит на цене приёма. Горит, когда приём готов, энергии хватает и в сумках есть Ослепляющий порошок (без него засечка серая)."] =
        "Sits at the ability cost. Lit when the ability is ready, you have enough energy and Blinding Powder is in your bags (without it the tick stays grey).",
    ["Кнопка у выбранной полосы. Клик — Ослепление по цели."] =
        "A button by the chosen bar. Click — Blind on the target.",
    ["Засечка Ослепления"] = "Blind tick",
    ["Цена Ослепления. Горит, когда приём готов, энергии хватает и есть Ослепляющий порошок."] =
        "Blind cost. Lit when the ability is ready, you have enough energy and you carry Blinding Powder.",
    ["Кнопка Ослепления"] = "Blind button",
    ["Клик — Ослепление по цели. Серая, пока засечка не горит."] =
        "Click — Blind on the target. Grey while the tick is not lit.",
    ["Засечка, цвет полосы, кнопка и оверлей — только в незаметности. Без галочки приём виден всегда, остальные условия остаются."] =
        "Tick, bar color, button and overlay only in stealth. Unchecked, the ability is shown always; its other conditions still apply.",
    ["Показывать только в незаметности"] = "Show only in stealth",
    -- 1.8.0: Шквал клинков, Выброс адреналина
    ["Шквал клинков"] = "Blade Flurry",
    ["Засечка цены. Горит, когда приём готов и энергии хватает."] =
        "Cost tick. Lit when the ability is ready and you have enough energy.",
    ["Стоит на цене приёма. Горит, когда приём готов и энергии хватает."] =
        "Sits at the ability cost. Lit when the ability is ready and you have enough energy.",
    ["Кнопка у выбранной полосы. Клик — Шквал клинков."] = "A button by the chosen bar. Click — Blade Flurry.",
    ["Засечка Шквала клинков"] = "Blade Flurry tick",
    ["Цена Шквала клинков. Горит, когда приём готов и энергии хватает."] =
        "Blade Flurry cost. Lit when the ability is ready and you have enough energy.",
    ["Кнопка Шквала клинков"] = "Blade Flurry button",
    ["Клик — Шквал клинков. Серая, пока засечка не горит."] = "Click — Blade Flurry. Grey while the tick is not lit.",
    ["Выброс адреналина"] = "Adrenaline Rush",
    ["Кнопка и оверлей, когда приём готов."] = "A button and an overlay when the ability is ready.",
    ["Кнопка видна, пока приём выбран и выучен. Горит, когда Выброс адреналина готов."] =
        "The button is shown while the ability is chosen and learned. Lit when Adrenaline Rush is ready.",
    ["Кнопка у выбранной полосы. Клик — Выброс адреналина."] = "A button by the chosen bar. Click — Adrenaline Rush.",
    ["Кнопка Выброса адреналина"] = "Adrenaline Rush button",
    ["Клик — Выброс адреналина. Серая, пока приём не готов."] =
        "Click — Adrenaline Rush. Grey while the ability is not ready.",
    ["Серая — приём не готов."] = "Grey — the ability is not ready.",
    -- 1.9.0: Расправа, Хладнокровие
    ["Расправа"] = "Mutilate",
    ["Засечка цены на шкале энергии. Видна с кинжалом в правой руке, горит, когда энергии хватает."] =
        "Cost tick on the energy bar. Visible with a dagger in your main hand, lit when you have enough energy.",
    ["Видна с кинжалом в правой руке. Стоит на цене удара. Горит, когда энергии хватает."] =
        "Visible with a dagger in your main hand. Sits at the strike cost. Lit when you have enough energy.",
    ["Кнопка у выбранной полосы. Клик — Расправа по цели."] =
        "A button by the chosen bar. Click — Mutilate on the target.",
    ["Засечка Расправы"] = "Mutilate tick",
    ["Цена Расправы. Видна с кинжалом в правой руке, горит, когда энергии хватает."] =
        "Mutilate cost. Visible with a dagger in your main hand, lit when you have enough energy.",
    ["Кнопка Расправы"] = "Mutilate button",
    ["Клик — Расправа по цели. Серая, пока засечка не горит."] =
        "Click — Mutilate on the target. Grey while the tick is not lit.",
    ["Хладнокровие"] = "Cold Blood",
    ["Кнопка видна, пока приём выбран и выучен. Горит, когда Хладнокровие готово."] =
        "The button is shown while the ability is chosen and learned. Lit when Cold Blood is ready.",
    ["Кнопка у выбранной полосы. Клик — Хладнокровие."] = "A button by the chosen bar. Click — Cold Blood.",
    ["Кнопка Хладнокровия"] = "Cold Blood button",
    ["Клик — Хладнокровие. Серая, пока приём не готов."] = "Click — Cold Blood. Grey while the ability is not ready.",
    -- 1.10.0: Кровоизлияние, Призрачный удар, Метка смерти, Умысел, Подготовка
    ["Кровоизлияние"] = "Hemorrhage",
    ["Кнопка у выбранной полосы. Клик — Кровоизлияние по цели."] =
        "A button by the chosen bar. Click — Hemorrhage on the target.",
    ["Засечка Кровоизлияния"] = "Hemorrhage tick",
    ["Цена Кровоизлияния. Горит, когда энергии хватает."] = "Hemorrhage cost. Lit when you have enough energy.",
    ["Кнопка Кровоизлияния"] = "Hemorrhage button",
    ["Клик — Кровоизлияние по цели. Серая, пока засечка не горит."] =
        "Click — Hemorrhage on the target. Grey while the tick is not lit.",
    ["Призрачный удар"] = "Ghostly Strike",
    ["Кнопка у выбранной полосы. Клик — Призрачный удар по цели."] =
        "A button by the chosen bar. Click — Ghostly Strike on the target.",
    ["Засечка Призрачного удара"] = "Ghostly Strike tick",
    ["Цена Призрачного удара. Горит, когда приём готов и энергии хватает."] =
        "Ghostly Strike cost. Lit when the ability is ready and you have enough energy.",
    ["Кнопка Призрачного удара"] = "Ghostly Strike button",
    ["Клик — Призрачный удар по цели. Серая, пока засечка не горит."] =
        "Click — Ghostly Strike on the target. Grey while the tick is not lit.",
    ["Метка смерти"] = "Death Mark",
    ["Кнопка у выбранной полосы. Клик — Метка смерти по цели."] =
        "A button by the chosen bar. Click — Death Mark on the target.",
    ["Засечка Метки смерти"] = "Death Mark tick",
    ["Цена Метки смерти. Видна с нужного числа комбо-поинтов, горит, когда приём готов и энергии хватает."] =
        "Death Mark cost. Visible from the chosen number of combo points, lit when the ability is ready and you have enough energy.",
    ["Кнопка Метки смерти"] = "Death Mark button",
    ["Клик — Метка смерти по цели. Серая, пока засечка не горит."] =
        "Click — Death Mark on the target. Grey while the tick is not lit.",
    ["Умысел"] = "Premeditation",
    ["Кнопка и оверлей в незаметности, когда приём готов."] =
        "A button and an overlay in stealth when the ability is ready.",
    ["Кнопка видна, пока приём выбран и выучен. Горит, когда Умысел готов."] =
        "The button is shown while the ability is chosen and learned. Lit when Premeditation is ready.",
    ["Кнопка у выбранной полосы. Клик — Умысел по цели."] =
        "A button by the chosen bar. Click — Premeditation on the target.",
    ["Кнопка Умысла"] = "Premeditation button",
    ["Клик — Умысел по цели. Серая, пока приём не готов."] =
        "Click — Premeditation on the target. Grey while the ability is not ready.",
    ["Подготовка"] = "Preparation",
    ["Кнопка видна, пока приём выбран и выучен. Горит, когда Подготовка готова."] =
        "The button is shown while the ability is chosen and learned. Lit when Preparation is ready.",
    ["Кнопка у выбранной полосы. Клик — Подготовка."] = "A button by the chosen bar. Click — Preparation.",
    ["Кнопка Подготовки"] = "Preparation button",
    ["Клик — Подготовка. Серая, пока приём не готов."] = "Click — Preparation. Grey while the ability is not ready.",
    ["Кнопка и оверлей — только в незаметности. Без галочки — всегда."] =
        "Button and overlay only in stealth. Unchecked — always.",
    -- 1.11.0: «Показать все кнопки» в предпросмотре
    ["Показать все кнопки"] = "Show all buttons",
    ["Кнопки всех включённых приёмов и у полосы здоровья, всегда видны — удобно расставлять их относительно друг друга."] =
        "Buttons of all enabled skills and by the health bar, always visible — handy for arranging them relative to each other.",
    -- 1.12.0: «Отключить» внизу страницы приёма
    ["Отключить"] = "Disable",
    -- 2.0.0: вкладки «Дополнительно» и «Расходники» убраны
    ["Сбросить настройки? Всё выключится. Язык и профили останутся."] =
        "Reset settings? Everything will be turned off. Language and profiles stay.",
    -- 2.0.0: сэйвы
    ["Ускользание"] = "Evasion",
    ["Уклонение от атак. Кнопка, оверлей и звук — при малом здоровье, пока приём готов."] =
        "Dodge attacks. Button, overlay and sound at low health while the ability is ready.",
    ["Исчезновение"] = "Vanish",
    ["Уйти из боя в незаметность. Сигнал — при малом здоровье, пока приём готов."] =
        "Drop combat into stealth. Alert at low health while the ability is ready.",
    ["Спринт"] = "Sprint",
    ["Убежать. Сигнал — при малом здоровье, пока приём готов."] =
        "Run away. Alert at low health while the ability is ready.",
    ["Лечебное зелье"] = "Healing potion",
    ["Зелье из ваших сумок. Сигнал — при малом здоровье, пока зелье есть и не на перезарядке."] =
        "A potion from your bags. Alert at low health while you have one and it is off cooldown.",
    ["Сэйвы"] = "Saves",
    ["Клик — «Ускользание». Видна при малом здоровье."] = "Click to use Evasion. Shown at low health.",
    ["Кнопка «Исчезновение»"] = "\"Vanish\" button",
    ["Клик — «Исчезновение». Видна при малом здоровье."] = "Click to use Vanish. Shown at low health.",
    ["Кнопка «Спринт»"] = "\"Sprint\" button",
    ["Клик — «Спринт». Видна при малом здоровье."] = "Click to use Sprint. Shown at low health.",
    ["Только вне боя: в бою игра скрывает ваше здоровье от аддонов. Оверлей и кнопка работают и в бою."] =
        "Out of combat only: in combat the game hides your health from addons. The overlay and button work in combat too.",
    ["Условие"] = "Condition",
    ["Здоровье ниже порога, зелье есть в сумках и не на перезарядке."] =
        "Health below the threshold, a potion in your bags and off cooldown.",
    ["Здоровье ниже порога, приём выучен и не на перезарядке."] =
        "Health below the threshold, the ability learned and off cooldown.",
    ["Здоровье ниже"] = "Health below",
    ["Кнопка, оверлей и звук — только когда здоровья меньше. 100% — всегда."] =
        "Button, overlay and sound only when health is lower. 100% means always.",
    ["Кнопка у выбранной полосы. Клик — выпить зелье. Серая — зелий нет или перезарядка."] =
        "Button by the chosen bar. Click to drink the potion. Grey: no potions or on cooldown.",
    ["Кнопка у выбранной полосы. Клик — приём. Серая — на перезарядке."] =
        "Button by the chosen bar. Click to use the ability. Grey: on cooldown.",
    ["Звук, когда здоровье опускается ниже порога"] = "Sound when health drops below the threshold",
    ["Отметьте сэйвы. Когда здоровье ниже порога и сэйв готов — кнопка, оверлей и звук. У каждого справа от окна появится значок с его настройками."] =
        "Tick the saves. When health is below the threshold and the save is ready: button, overlay and sound. Each one gets an icon with its settings on the right of the window.",
    -- 2.1.0: сокращение имени врага
    ["Сокращать до числа знаков"] = "Shorten to a number of characters",
    ["Длинное имя обрезается до заданного числа знаков, в конце ставится многоточие."] =
        "A long name is cut to the set number of characters, with an ellipsis at the end.",
    ["Число знаков"] = "Characters",
    ["Не шире полос"] = "No wider than the bars",
    ["Имя, которое шире полос над целью, обрезается по их ширине, в конце ставится многоточие."] =
        "A name wider than the bars above the target is cut to their width, with an ellipsis at the end.",
    ["Очень длинное имя врага"] = "A very long enemy name",
    -- 2.3.0: имя врага по наведению
    ["Только при наведении"] = "Only on mouseover",
    ["Имя видно, только пока указатель мыши над индикаторами над целью или над её полоской здоровья. Место под имя остаётся."] =
        "The name shows only while the mouse pointer is over the indicators above the target or over its health bar. The space for the name stays.",
    -- 2.4.0: полосы и комбо-поинты по наведению
    ["Видно, только пока указатель мыши над индикаторами над целью или над её полоской здоровья. Место остаётся."] =
        "Shown only while the mouse pointer is over the indicators above the target or over its health bar. The space stays.",
    -- 2.5.0: клавиша показа индикаторов
    ["Снять"] = "Clear",
    ["Нажмите клавишу…"] = "Press a key…",
    ["Не назначена"] = "Not set",
    ["клавиша заработает после боя."] = "the key will start working after combat.",
    ["клавиша %s была назначена на «%s» — пока она у аддона, это действие с неё не работает."] =
        "key %s was bound to “%s”; while the addon uses it, that action does not work from it.",
    ["Клавиша показа индикаторов"] = "Indicator toggle key",
    ["Отображать по нажатию клавиши"] = "Show on key press",
    -- 2.6.0: клавиша — в «Общее», кнопки по клавише
    ["Переключать отображение индикаторов по нажатию клавиши"] = "Toggle indicator display with a key",
    ["Клавиша показывает и прячет индикаторы и кнопки с галочкой «Отображать по нажатию клавиши». Без этой галочки они видны как обычно."] =
        "The key shows and hides indicators and buttons that have “Show on key press” ticked. Without this tick they show as usual.",
    ["Щелчок — назначить (можно с Shift, Ctrl, Alt), Esc — отмена. То же — команда /tl toggle."] =
        "Click to set (Shift, Ctrl, Alt allowed), Esc to cancel. The /tl toggle command does the same.",
    ["Кнопка видна, только когда индикаторы показали клавишей («Общее» → «Основное») или /tl toggle. Меняется и в бою."] =
        "The button shows only after the indicators are shown with the key (General → Main) or /tl toggle. Works in combat too.",
    ["Индикатор виден, только когда его показали клавишей («Общее» → «Основное») или /tl toggle. Вместе с «Только при наведении» — виден и при наведении."] =
        "The indicator shows only after you show it with the key (General → Main) or /tl toggle. Together with “Only on mouseover” it also shows on mouseover.",
    -- 2.12.0: подсказки страниц
    ["Здесь — основное: язык, включение аддона и клавиша, которая показывает и прячет индикаторы (по умолчанию Caps Lock). «Расположение» — порядок полос над целью: перетаскивайте строки или двигайте стрелками. «Профили» — готовые и свои наборы настроек: сохранить, загрузить, удалить."] =
        "The basics: language, turning the addon on and off, and the key that shows and hides the indicators (Caps Lock by default). Layout is the order of the bars above your target: drag the rows or move them with the arrows. Profiles are ready-made and your own sets of settings: save, load, delete.",
    ["Полосы над целью: энергия, ваше здоровье, кастбар и имя врага. У каждой можно выбрать высоту, текст, рамку и отступ, а также показывать её только в бою, при наведении мыши или по клавише. Изменения сразу видны в предпросмотре."] =
        "Bars above your target: energy, your health, the enemy cast bar and name. For each you can set the height, text, border and offset, and show it only in combat, on mouseover or on the key. Changes show up in the preview at once.",
    ["Комбо-поинты над целью: выравнивание, масштаб, сдвиг и отступ, показ только в бою, при наведении или по клавише. Ниже — сигнал на 5 комбо-поинтах: свечение, вспышка и звук."] =
        "Combo points above your target: alignment, scale, shift and offset, showing them only in combat, on mouseover or on the key. Below: the 5 combo point alert — glow, flash and sound.",
    ["Отметьте приёмы, за которыми следить. У каждого отмеченного справа от окна появится значок — там его настройки: засечка цены на шкале энергии, цвет полосы, кнопка и сигнальный оверлей. Невыученные приёмы помечены «Не изучен»."] =
        "Tick the abilities to track. Each ticked one gets an icon to the right of the window with its settings: the cost tick on the energy bar, the bar colour, the button and the spell alert. Abilities you have not learned are marked Not learned.",
    ["Настройки приёма: засечка его цены на шкале энергии и её свечение, цвет полосы энергии, когда приём можно применить, кнопка у выбранной полосы и сигнальный оверлей у центра экрана. «Показать все кнопки» в предпросмотре помогает расставить кнопки разных приёмов. «Отключить» внизу — перестать следить за приёмом."] =
        "Ability settings: the cost tick on the energy bar and its glow, the energy bar colour when the ability can be used, a button next to the chosen bar and a spell alert near the centre of the screen. Show all buttons in the preview helps you arrange the buttons of different abilities. Disable at the bottom stops tracking the ability.",
    ["Настройки сэйва: порог здоровья, кнопка (полоса, размер, сдвиги, показ по клавише), звук и сигнальный оверлей. Кнопка серая и не нажимается, пока сэйв на перезарядке или его нечем применить (нет зелий или реагента)."] =
        "Save settings: the health threshold, the button (bar, size, shifts, showing on the key), the sound and the spell alert. The button is grey and cannot be clicked while the save is on cooldown or cannot be used (no potions or reagent).",
    ["В предпросмотре наведите мышь на любую часть — появится подсказка, щёлкните — откроется её настройка."] =
        "In the preview, hover over any part to see a tip, click it to open its setting.",
    ["Показать подсказку"] = "Show tip",
    ["Скрыть подсказку"] = "Hide tip",
    -- 2.13.0: /tl firstrun и /tl restore
    ["Запустить аддон как в первый раз? Настройки и свои профили сохранятся в резервной копии, вернуть их — /tl restore. Интерфейс перезагрузится."] =
        "Start the addon as if for the first time? Your settings and profiles will be kept in a backup; bring them back with /tl restore. The interface will reload.",
    ["резервной копии нет — нечего возвращать."] = "there is no backup to restore.",
    ["Вернуть настройки и профили из резервной копии? Текущие настройки заменятся. Интерфейс перезагрузится."] =
        "Restore settings and profiles from the backup? The current settings will be replaced. The interface will reload.",
    -- 2.15.0: камень здоровья, лучшее зелье из сумок
    ["Камень здоровья"] = "Healthstone",
    ["Камень здоровья из ваших сумок (его делает чернокнижник). Сигнал — при малом здоровье, пока камень есть и не на перезарядке."] =
        "A healthstone from your bags (a warlock makes it). Alert at low health while you have one and it is off cooldown.",
    ["Сэйвы — приёмы, зелье и камень здоровья на случай малого здоровья. Отметьте нужные: когда здоровье ниже порога, появятся кнопка у выбранной полосы, сигнальный оверлей и звук. Настройки каждого сэйва — на его значке справа от окна."] =
        "Saves are abilities, a potion and a healthstone for low health. Tick the ones you want: when your health drops below the threshold you get a button next to the chosen bar, a spell alert and a sound. Each save's settings are on its icon to the right of the window.",
    ["Кнопка камня здоровья"] = "Healthstone button",
    ["Клик — использовать камень здоровья. Число — сколько осталось."] =
        "Click to use the healthstone. The number is how many are left.",
    ["Лучшее из сумок"] = "Best from your bags",
    ["Здоровье ниже порога, камень здоровья есть в сумках и не на перезарядке. Берётся самый сильный."] =
        "Health below the threshold, a healthstone in your bags and off cooldown. The strongest one is used.",
    ["«Лучшее из сумок» — самое сильное лечебное зелье, которое есть в сумках и подходит по уровню. Кнопка показывает, сколько их осталось."] =
        "“Best from your bags” is the strongest healing potion in your bags that suits your level. The button shows how many are left.",
    ["Кнопка у выбранной полосы. Клик — использовать камень здоровья. Серая — камня нет или перезарядка."] =
        "Button by the chosen bar. Click to use the healthstone. Grey: no healthstone or on cooldown.",
    -- 2.17.0: рамки полос
    ["Ретейл"] = "Retail",
    ["Одноцветная"] = "Solid color",
    ["Полоса ретейла"] = "Retail bar",
    ["Полоса задания"] = "Quest bar",
    ["Кастбар"] = "Cast bar",
    ["Подсказка"] = "Tooltip",
    ["Без фона"] = "No background",
    ["Тёмный"] = "Dark",
    ["Подложка ретейла"] = "Retail backing",
    ["Вид рамки вокруг полосы. «Одноцветная» — простая линия: цвет, толщина и фон настраиваются ниже."] =
        "The look of the border around the bar. “Solid color” is a plain line: its color, thickness and background are set below.",
    ["Рамка"] = "Border",
    ["Цвет рамки"] = "Border color",
    ["Толщина рамки"] = "Border thickness",
    ["Фон"] = "Background",
    -- 2.18.0: только для разбойника
    ["работает только для разбойника — на этом персонаже выключен."] =
        "works for rogues only — it is off on this character.",
    ["Только для разбойника — на этом персонаже аддон не работает."] =
        "Rogues only — the addon does not work on this character.",
    -- 1.1.0: only while the buff / debuff is not up
    ["Пока бафф висит, засечка скрыта, сигналы молчат."] =
        "While the buff is up, the tick is hidden and cues are silent.",
    ["Пока дебафф висит на цели, засечка скрыта, сигналы молчат."] =
        "While the debuff is on the target, the tick is hidden and cues are silent.",
    ["За столько секунд до конца всё вернётся. 0 — когда спадёт."] =
        "Everything comes back this many seconds before it ends. 0: when it drops.",
    ["Только если бафф не действует"] = "Only while the buff is not up",
    ["Только если дебаффа нет на цели"] = "Only while the debuff is not on the target",
    ["Напомнить до конца, секунд"] = "Remind before it ends, seconds",
    -- 1.0.0: button hidden while the buff / debuff is up
    ["Пока бафф висит, кнопки нет."] = "While the buff is up, the button is hidden.",
    ["Пока дебафф висит на цели, кнопки нет."] = "While the debuff is on the target, the button is hidden.",
    -- 1.0.0: finisher buttons have their own combo-point threshold
    ["С этого числа поинтов кнопка активна. Отдельно от засечки."] =
        "From this many points the button is active. Separate from the tick.",
}

-- Перевод: для русского — сам текст; для остальных — из словаря языка (Locale.de, Locale.es, Locale.fr
-- лежат в Locale_de/es/fr.lua), если там нет — английский, если нет и его — русский текст.
-- 2.14.0: на мексиканском клиенте (esMX) испанские названия приёмов и предметов — из Locale.esMX.
function Locale.T(text)
    local lang = Locale.lang
    if lang == "ru" or text == nil then return text end
    if lang == "es" and Locale.mx and Locale.esMX and Locale.esMX[text] then return Locale.esMX[text] end
    local dict = Locale[lang]
    local t = type(dict) == "table" and dict[text]
    if t then return t end
    return Locale.en[text] or text
end
ns.T = Locale.T

-- Язык клиента игры → язык аддона по умолчанию.
local CLIENT_LANG = { ruRU = "ru", deDE = "de", esES = "es", esMX = "es", frFR = "fr" }
function Locale.ForClient(clientLocale)
    return CLIENT_LANG[clientLocale] or "en"
end

function Locale.IsKnown(lang)
    for _, l in ipairs(Locale.LANGUAGES) do
        if l.key == lang then return true end
    end
    return false
end

-- Надпись, которая сама меняется при смене языка.
function Locale:Bind(region, text)
    region:SetText(Locale.T(text))
    self.bound[#self.bound + 1] = { region, text }
end

function Locale:OnChange(fn)
    self.listeners[#self.listeners + 1] = fn
end

-- db.language: "ru", "en", "de", "es", "fr" или "auto" (по языку клиента; заменяется конкретным).
function Locale:Apply(db)
    local client = GetLocale and GetLocale() or "enUS"
    Locale.mx = client == "esMX"
    if not Locale.IsKnown(db.language) then
        db.language = Locale.ForClient(client)
    end
    if db.language == self.lang then return false end
    self.lang = db.language
    for _, b in ipairs(self.bound) do b[1]:SetText(Locale.T(b[2])) end
    for _, fn in ipairs(self.listeners) do pcall(fn) end
    return true
end

return Locale
