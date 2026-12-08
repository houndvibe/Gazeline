# Targetline — rogue combat HUD for WoW Forever

**Version 1.0.0** · WoW Forever (client 1.60.x, Interface 16001) · **Rogues only** · English / Русский / Deutsch / Español / Français

Targetline attaches all the combat info a rogue needs to the enemy's health bar, so your eyes never leave the target. It uses the game's own art, so it looks like part of the default UI.

[Русская версия ниже ↓](#русский)

## Why Targetline

1. **Everything in one spot.** Energy, your health, combo points, ability costs, ability buttons and more sit right on the enemy's health bar. In combat you keep your eyes on the target instead of darting around the screen.
2. **One-handed play with the mouse.** Ability and save buttons (Kick, Evasion, Vanish, Sprint, potion, Healthstone) sit next to that info. Click them with the mouse and play with one hand.

## Features

- **Above your target:** energy bar, your health bar and combo points. You can change their order and spacing, move the enemy cast bar and name, and pick a bar frame style from the game's own art. A key (Caps Lock by default) shows or hides the indicators.
- **Ability cost ticks** on the energy bar for every rogue attack (Combat, Assassination and Subtlety). A tick glows and can play a sound when you have enough energy. Finishers light up from the combo-point count you choose. Slice and Dice, Rupture, Expose Armor and Garrote can stay quiet while their buff or debuff is up, and remind you a few seconds before it ends.
- **Spell activation overlays**, retail style: an image near the screen center plus a sound.
- **Eviscerate damage estimate** on the enemy health bar, plus a red "kill" frame.
- **Click buttons** next to the target's bars: Kick by the cast bar, or any other ability.
- **Saves:** Evasion, Vanish, Sprint, healing potion and Healthstone. When your health drops below a threshold, the button, overlay and sound appear. By default the potion button uses the best potion in your bags.
- **Profiles:** six built-in profiles with previews, plus your own.
- A settings window with a live preview, and a minimap / addon-compartment button.

## Install

1. Download the repository (**Code → Download ZIP**) or a release.
2. Copy **only the `Targetline` folder** to `World of Warcraft\_forever_\Interface\AddOns\`, so that you get `AddOns\Targetline\Targetline.toc`.
3. Restart the game. `/reload` is not enough for new files.
4. Turn on enemy nameplates (V key).

## Commands

| Command | What it does |
|---|---|
| `/tl` (`/targetline`) | Settings window |
| `/tl on`, `/tl off` | Turn the addon on / off |
| `/tl presets` | Pick a built-in profile |
| `/tl toggle` | Show / hide the indicators (same as the key) |
| `/tl minimap` | Show / hide the minimap button |
| `/tl firstrun`, `/tl restore` | Run as on first launch / bring your settings back |
| `/tl debug` | Diagnostic info for a bug report |

## Known limitations

- In combat the game hides some values from addons, such as your energy, enemy health and casts. Targetline only passes these values to the game's own display APIs, so everything keeps working. A few extras, such as the save sound, work only out of combat.
- Buttons and their settings can change only out of combat. This is a game rule.
- The Eviscerate damage is an estimate. It ignores enemy armor and crits.
- In combat the game hides buffs and debuffs from addons. For "Only while not up" Targetline then times them from your own cast (combo points and talents count): only your own Slice and Dice, Rupture, Garrote and Expose Armor, and only on the target you hit.

## Repository layout

| Path | Contents |
|---|---|
| `Targetline/` | The addon itself. This is the only folder that goes into the game. |
| `tests/` | Unit tests for the settings and layout logic. |
| `tools/` | Checks and tooling: Lua 5.1 syntax check, a smoke test on WoW API stubs, translation builder. See `tools/README.md`. |
| `docs/` | Design notes, the in-game test checklist, reviews and development notes. |

### Running the checks

You need **node**, **python** and **sh** (on Windows: Git Bash). No Lua install is needed, because `tools/lua` bundles fengari.

```sh
sh tools/run_tests.sh    # Lua 5.1 syntax (60-upvalue limit), unit tests, translations
sh tools/run_smoke.sh    # addon run on WoW API stubs, 12 variants, compared with baselines
```

## License

[MIT](LICENSE)

---

## Русский

**Targetline** — боевой HUD разбойника для WoW Forever (1.60.x), в стиле родного интерфейса. **Только для разбойника**: на другом классе аддон выключен и сообщит об этом.

**Зачем он нужен:**
1. **Всё в одной точке.** Энергия, ваше здоровье, комбо-поинты, цены приёмов, кнопки приёмов и прочее крепятся прямо к полосе здоровья врага. В бою взгляд остаётся на цели и не бегает по экрану.
2. **Игра одной рукой, мышью.** Рядом с этой информацией — кнопки приёмов и сэйвов (Kick, Ускользание, Исчезновение, Спринт, зелье, камень здоровья). Нажимайте их мышью — можно играть одной рукой.

**Что умеет:**
- засечки цен всех атакующих приёмов на полосе энергии, со свечением и звуком;
- сигнальные оверлеи как в ретейле;
- оценка урона Потрошения;
- у Мясорубки, Рваной раны, Ослабления доспеха и Гарроты — засечка и кнопка, только пока бафф или дебафф не действует;
- кнопки приёмов (Kick у кастбара) и сэйвов (Ускользание, Исчезновение, Спринт, лучшее зелье из сумок, камень здоровья);
- шесть готовых профилей и свои;
- рамки полос из графики игры;
- окно настроек с предпросмотром.

Языки: русский, английский, немецкий, испанский, французский.

**Установка:**
1. Скачайте репозиторий (**Code → Download ZIP**).
2. Скопируйте **только папку `Targetline`** в `World of Warcraft\_forever_\Interface\AddOns\`.
3. Перезапустите игру (`/reload` мало).
4. Включите полосы здоровья врагов (клавиша V).

**Команды:** `/tl` открывает настройки (подробно — в [Targetline/README.md](Targetline/README.md)). `/tl debug` выдаёт сведения для отчёта об ошибке.

**Разработка:** проверки — `sh tools/run_tests.sh` и `sh tools/run_smoke.sh`. Правила кода и устройство проекта — в [CLAUDE.md](CLAUDE.md), история решений — в [docs/dev-notes.md](docs/dev-notes.md).
