# RogueInterface Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** WoW Forever addon: energy bar with a live Sinister Strike cost marker and 5 combo points above the current hostile target's nameplate.

**Architecture:** Pure logic (cost extraction, marker offset, combo colours, defaults) in `Logic.lua`, testable outside the game. `HUD.lua` owns frames and nameplate attachment; `Core.lua` owns SavedVariables, events and slash commands; `Options.lua` the settings panel.

**Tech Stack:** Lua 5.1 (WoW), WoW Forever API (Interface 16001, retail‑12.x style, secret values).

**Spec:** `docs/2026-12-03-rogueinterface-design.md`

## Global Constraints

- `## Interface: 16001`; folder `RogueInterface`; SavedVariables `RogueInterfaceDB`.
- Sinister Strike rank IDs (highest first): 11294, 11293, 8621, 1760, 1759, 1758, 1757, 1752. Fallback cost 45, fallback max energy 100.
- Colours: energy `1, 0.96, 0.41`; marker dim `0.35, 0.15, 0.5, 0.9`, lit `0.75, 0.3, 1, 1` + glow; pip empty `0.3, 0.3, 0.3`, filled `1, 0.82, 0`, full (5/5) `1, 0.15, 0.15`.
- Defaults: enabled=true, showEnergy=true, showCombo=true, combatOnly=false, below=false, energyHeight=4 (2–12), offset=2 (0–30), comboSize=8 (4–16).
- Slash: `/ri` (settings), `/ri on`, `/ri off`. All UI text in Russian.
- Any value that may be secret goes only into secret‑accepting widgets (`StatusBar:SetValue/SetMinMaxValues`, `SetVertexColor`) or through `pcall`; never compared or used in arithmetic.
- Rogue only: on other classes the addon stays idle.

## Review Focus

- Energy secret in combat → no Lua errors; marker colour via colour curve, else stays dim (Task 2 test: secret cost ignored, cached cost kept).
- Poised active at full energy → cost drops and marker moves; when it ends cost returns (Task 1 test: `ExtractEnergyCost` picks current energy entry).
- Target changes / nameplate recycled for another mob → HUD re-attaches or hides, never sticks to a wrong mob (Task 3, manual check in game).
- Bar width 0 before layout → marker offset clamps to 0, no NaN (Task 1 test).
- Corrupt / old SavedVariables → missing keys filled from defaults, out‑of‑range values clamped (Task 1 test).

---

### Task 1: Pure logic + tests

**Files:** Create `RogueInterface/Logic.lua`, `tests/test_logic.lua`

**Interfaces — Produces (`ns.Logic`):**
- `IsSecret(v) -> boolean` (uses global `issecretvalue` if present)
- `Usable(v) -> boolean` (number and not secret)
- `ExtractEnergyCost(costs: table|nil, energyType: number) -> number|nil`
- `MarkerOffset(width, cost, max) -> number` clamped to `[0, width]`, 0 on bad input
- `ComboColor(index, points, maxPoints) -> {r,g,b}` (empty/filled/full)
- `ApplyDefaults(db: table|nil, defaults) -> table` (fills missing, clamps ranges)
- `DEFAULTS`, `RANGES`, `COLORS`, `SS_IDS`

- [ ] Tests: costs `{ {type=3,cost=45} }` → 45; `{ {type=0,cost=10},{type=3,cost=35} }` → 35; nil → nil; secret cost → nil. `MarkerOffset(200,45,100)`=90, `(0,45,100)`=0, `(200,150,100)`=200, `(200,45,0)`=0. `ComboColor(3,2,5)`=empty, `(2,2,5)`=filled, `(5,5,5)`=full for all indices. `ApplyDefaults(nil)` equals DEFAULTS; `{energyHeight=99}` → 12; `{enabled=false}` keeps false.
- [ ] Implement Logic.lua. Run `lua tests/test_logic.lua` when a Lua 5.1 interpreter is available → `All tests passed`.

### Task 2: HUD

**Files:** Create `RogueInterface/HUD.lua`
**Consumes:** `ns.Logic`, `ns.db`. **Produces:** `ns.HUD:Init()`, `:Refresh()` (re-attach + full update), `:UpdatePower()`, `:UpdateCost()`, `:UpdateCombo()`, `:ApplyLayout()`.

- [ ] Container frame parented to target plate (`C_NamePlate.GetNamePlateForUnit("target")` in pcall), anchored to `UnitFrame.HealthBarsContainer` → `UnitFrame.healthBar` → plate; hidden when: disabled, no hostile target, combatOnly and out of combat, no plate, forbidden plate. Re-attach also `C_Timer.After(0)`.
- [ ] Energy StatusBar (`SetMinMaxValues(0, UnitPowerMax)`, `SetValue(UnitPower)`); marker 2px + glow; offset from cached usable cost/max; colour: direct compare if power usable, else colour curve via `UnitPowerPercent(..., curve)` step at `(cost-0.5)/max`, else dim.
- [ ] Cost: first known SS rank (`IsPlayerSpell`), `C_Spell.GetSpellPowerCost` → `ExtractEnergyCost`; unusable → keep last.
- [ ] 5 round pips as StatusBars (range i-1..i, `SetValue(GetComboPoints("player","target"))`); colour via `ComboColor` when usable, else curve on ComboPoints step at 4.5/5, else filled colour.
- [ ] Layout outward from health bar: energy, then pips; above or below per `db.below`.

### Task 3: Core (DB, events, slash, warning)

**Files:** Create `RogueInterface/Core.lua`, `RogueInterface/RogueInterface.toc`
- [ ] ADDON_LOADED → `ApplyDefaults`; rogue check; events: PLAYER_TARGET_CHANGED, NAME_PLATE_UNIT_ADDED/REMOVED, PLAYER_ENTERING_WORLD, PLAYER_REGEN_DISABLED/ENABLED → Refresh; UNIT_POWER_FREQUENT/UNIT_MAXPOWER (player) → UpdatePower; UNIT_AURA (player), SPELLS_CHANGED → UpdateCost; UNIT_POWER_FREQUENT combo / UNIT_POWER_UPDATE → UpdateCombo.
- [ ] Once per session: if `nameplateShowEnemies` off → chat warning.
- [ ] `/ri`, `/ri on`, `/ri off` with chat confirmation.

### Task 4: Options panel

**Files:** Create `RogueInterface/Options.lua`. **Produces:** `ns.Options:Init()`, `ns.Options:Open()`.
- [ ] Canvas panel registered via `Settings.RegisterCanvasLayoutCategory` + `RegisterAddOnCategory`; fallback standalone movable frame.
- [ ] 5 checkboxes (enabled, showEnergy, showCombo, combatOnly, below), 3 sliders (ranges from `RANGES`), reset button; every change → `ns.HUD:ApplyLayout()` + `Refresh()`.

### Task 5: Verification
- [ ] Syntax check all `.lua` (luac -p) when an interpreter is available; manual in‑game checklist in `RogueInterface/README.md`.
