-- _gut_loadout_store.lua -- the modded loadout store behind one mutation API (WP-GUT-02).
--
-- Engine-free and mod-id free: every engine read, the VMF setting I/O and the log sink arrive
-- in `deps`, so the whole module loads and runs under plain Lua 5.1 (offline suite
-- qa/lua/tests/test_gut_loadout_store.lua). It is not yet called by any production hook; the
-- methods below are line-for-line ports of the writers in _gut_native_loadouts.lua and
-- _gut_bot_loadout_snapshot.lua, quirks included, so WP-GUT-03 can route those writers here
-- one at a time without a behaviour change.
--
-- Saved shape (unchanged; VMF settings `native_loadouts` and `native_cosmetic_overlay`):
--   store[career] = { selected_index = i, bot_index = i or nil, bot_loadout = { slot = id } or nil,
--                     loadouts = { [i] = { slot_x = id, ..., talents = "1,2,.." } },
--                     _seeded = true, _slot_integrity_v2 = true, _bot_designation_snapshot_v2 = true }
--   overlay[career] = { [official_loadout_index] = { slot_x = id, ... } }
-- VMF mod:get / mod:set deep-copy tables, so the store keeps a private working copy (loaded
-- once, lazily) and saves the whole table on each write, exactly as _store() / _persist() do.
--
-- deps = {
--   load = function() return table_or_nil end,          save = function(tbl) end,
--   load_overlay = function() return table_or_nil end,  save_overlay = function(tbl) end,
--   slot_names = { "slot_ranged", ... },                 -- canonical loadout slot list (array)
--   gear_slots, weapon_slots = sets or arrays of slot names,
--   policy = _gut_native_loadout_policy.lua,  exit_core = _gut_exit_snapshot_core.lua,
--   max_loadouts = function() return n end,
--   log = function(fmt, ...) end,   -- receives the text after the "[<mod>:NATIVE_LOADOUTS] " prefix
-- }
-- Every mutator returns `changed, changes` (changes = array of { career, index, key, old, new })
-- and saves exactly once when it writes (never inside `batch`, which saves once at its end).

local Store = {}
Store.__index = Store

local BARE_ENTRY_INDEX = 1
local MIGRATION_MARKER = "_bot_designation_snapshot_v2"

local function deepcopy(t)
    if type(t) ~= "table" then return t end
    local c = {}
    for k, v in pairs(t) do c[k] = deepcopy(v) end
    return c
end
Store.deepcopy = deepcopy

local function as_set(list_or_set)
    local set = {}
    if type(list_or_set) ~= "table" then return set end
    for k, v in pairs(list_or_set) do
        if type(k) == "number" then set[v] = true elseif v then set[k] = true end
    end
    return set
end

-- foundation/scripts/util/math.lua:25-33 (math.clamp), inlined: no engine global here.
local function clamp(value, min, max)
    if max < value then return max elseif value < min then return min end
    return value
end

local function bare_entry()
    return { selected_index = BARE_ENTRY_INDEX, bot_index = nil, loadouts = {} }
end

local function change(changes, career, index, key, old, new)
    changes[#changes + 1] = { career = career, index = index, key = key, old = old, new = new }
end

function Store.new(deps)
    assert(type(deps) == "table", "loadout store dependencies required")
    local self = setmetatable({}, Store)
    self._deps = deps
    self._slot_names = assert(type(deps.slot_names) == "table" and deps.slot_names, "slot_names required")
    self._gear = as_set(deps.gear_slots)
    self._weapon = as_set(deps.weapon_slots)
    self._policy = assert(type(deps.policy) == "table" and deps.policy, "policy required")
    self._log = type(deps.log) == "function" and deps.log or function() end
    self._tbl, self._ov = nil, nil
    self._batch_depth, self._dirty, self._dirty_ov = 0, false, false
    return self
end

-- Lazy working copies, as _store() / _overlay() at _gut_native_loadouts.lua:189-195 and :223-229.
function Store:_table()
    if self._tbl == nil then
        local s = self._deps.load and self._deps.load()
        self._tbl = (type(s) == "table") and s or {}
    end
    return self._tbl
end

function Store:_overlay_table()
    if self._ov == nil then
        local s = self._deps.load_overlay and self._deps.load_overlay()
        self._ov = (type(s) == "table") and s or {}
    end
    return self._ov
end

function Store:_save()
    if self._batch_depth > 0 then self._dirty = true; return end
    self._deps.save(self:_table())
end

function Store:_save_overlay()
    if self._batch_depth > 0 then self._dirty_ov = true; return end
    self._deps.save_overlay(self:_overlay_table())
end

function Store:in_batch()
    return self._batch_depth > 0
end

-- save(): persist the store working copy now (deferred to the batch end inside `batch`). For
-- callers that mutate an entry they got from `all()` and persist themselves, as the bot owner's
-- `persist` dependency does today (_gut_native_loadouts.lua BotLoadoutSnapshot.install deps).
function Store:save()
    self:_save()
end

-- batch(fn, ...): saves are suppressed inside fn; each table that was written saves once at
-- the end (replaces the defer_persist argument of _ensure_seeded). Saves also run when fn
-- throws, so memory and the saved copy never diverge; the error is then re-raised.
local function pack(...)
    return { n = select("#", ...), ... }
end

function Store:batch(fn, ...)
    self._batch_depth = self._batch_depth + 1
    local results = pack(pcall(fn, ...))
    self._batch_depth = self._batch_depth - 1
    if self._batch_depth == 0 then
        if self._dirty then self._dirty = false; self._deps.save(self:_table()) end
        if self._dirty_ov then self._dirty_ov = false; self._deps.save_overlay(self:_overlay_table()) end
    end
    if not results[1] then error(results[2], 0) end
    return unpack(results, 2, results.n)
end

-- ------------------------------------------------------------------ reads (no save)

-- The live entry or nil. Read only: write through the mutators.
function Store:entry(career)
    return self:_table()[career]
end

-- The live store table. Read only (iteration for the exit snapshot and the bot planner).
function Store:all()
    return self:_table()
end

-- selected_index, rows: rows is a new array of shallow-copied rows (get_career_loadouts copies).
function Store:rows(career)
    local entry = self:_table()[career]
    if not entry then return nil, nil end
    local rows = {}
    for i, row in pairs(entry.loadouts or {}) do
        local copy = {}
        for k, v in pairs(row) do copy[k] = v end
        rows[i] = copy
    end
    return entry.selected_index, rows
end

-- has_loadout port (_gut_native_loadouts.lua:874-884): nil when the career has no entry
-- (the hook then asks vanilla), otherwise whether the row exists.
function Store:has(career, index)
    local entry = self:_table()[career]
    if not entry then return nil end
    return entry.loadouts[index] ~= nil
end

-- read(career, key, index, resolve) -> value, resolved_index, source
-- Port of the STORE branch of the get_character_data hook (_gut_native_loadouts.lua:776-836).
-- `resolve(value)` is injected: true = resolves now, false = checkably absent now, anything
-- else = cannot tell. Sources:
--   "no-entry"               career not in the store: the hook reads vanilla with the caller's
--                            own index (not seedable yet)
--   "row-missing"            the resolved row does not exist: serve nil
--   "need-official-fallback" weapon slot empty, or gear id that does not resolve: the hook serves
--                            the official selected row with a NIL index (store index never forwarded)
--   "nil-jewelry"            empty jewelry slot: serve nil (a legitimate state)
--   "store-unknown"          gear id the resolver cannot inspect: serve the store value
--   "store"                  everything else: serve the store value
function Store:read(career, key, index, resolve)
    local entry = self:_table()[career]
    if not entry then return nil, index, "no-entry" end
    local idx = index or entry.selected_index
    local lo = entry.loadouts[idx]
    if lo == nil then return nil, idx, "row-missing" end
    local value = lo[key]
    if self._gear[key] then
        if value == nil then
            if self._weapon[key] then return nil, idx, "need-official-fallback" end
            return nil, idx, "nil-jewelry"
        end
        local state = nil
        if type(resolve) == "function" then state = resolve(value) end
        if state == false then return value, idx, "need-official-fallback" end
        if state ~= true then return value, idx, "store-unknown" end
    end
    return value, idx, "store"
end

-- ------------------------------------------------------------------ seed and repair

-- ensure_seeded(career, official_rows, official_selected) -- port of _ensure_seeded
-- (_gut_native_loadouts.lua:385-431). official_rows = mirror._career_data[career] (read only,
-- deep-copied into the store), official_selected = mirror._career_loadouts[career] or nil.
-- The two log lines print only outside a batch, as with defer_persist.
function Store:ensure_seeded(career, official_rows, official_selected)
    local store = self:_table()
    local entry = store[career]
    local cd = official_rows
    local changes = {}
    if entry and entry._seeded and entry._slot_integrity_v2 then return false, changes end
    if type(cd) ~= "table" or cd[1] == nil then return false, changes end
    local selected = official_selected or 1
    local policy, slot_names = self._policy, self._slot_names
    if not entry then
        store[career] = {
            selected_index = selected,
            bot_index = nil,
            loadouts = deepcopy(cd),
            _seeded = true,
            _slot_integrity_v2 = true,
        }
        change(changes, career, nil, "seeded", nil, #cd)
        local deferred = self:in_batch()
        self:_save()
        if not deferred then
            self._log("seeded career=%s loadouts=%d selected=%d from official (fresh)",
                tostring(career), #cd, selected)
        end
        return true, changes
    end
    local rows_added, rows_repaired = 0, 0
    for i = 1, #cd do
        local off_row = cd[i]
        local st_row = entry.loadouts[i]
        if st_row == nil then
            entry.loadouts[i] = deepcopy(off_row)
            rows_added = rows_added + 1
            change(changes, career, i, "row-added", nil, true)
        elseif policy.row_is_corrupt_partial(st_row, slot_names) then
            policy.repair_corrupt_row(st_row, off_row)
            rows_repaired = rows_repaired + 1
            change(changes, career, i, "row-repaired", nil, true)
        end
    end
    local slots_repaired = policy.repair_missing_loadout_slots(entry, cd, slot_names)
    if slots_repaired > 0 then change(changes, career, nil, "slots-repaired", nil, slots_repaired) end
    if entry.selected_index == nil or entry.loadouts[entry.selected_index] == nil then
        change(changes, career, nil, "selected_index", entry.selected_index, selected)
        entry.selected_index = selected
    end
    entry._seeded = true
    entry._slot_integrity_v2 = true
    local deferred = self:in_batch()
    self:_save()
    if not deferred then
        self._log("repaired career=%s partial store (issues #375/#402): rows_added=%d rows_repaired=%d slots_repaired=%d loadouts=%d selected=%d",
            tostring(career), rows_added, rows_repaired, slots_repaired, #entry.loadouts, entry.selected_index)
    end
    return true, changes
end

-- ------------------------------------------------------------------ row writers

-- set(career, key, value, index) -- port of the STORE branch of set_character_data
-- (_gut_native_loadouts.lua:916-931) and set_career_read_only_data (:1049-1059); with a nil
-- index also the outer equip capture (:677-686, always the selected row). Creates a bare
-- entry when the career has none. changes[1].index is the row written.
function Store:set(career, key, value, index)
    local store = self:_table()
    local entry = store[career]
    if not entry then
        entry = bare_entry()
        store[career] = entry
    end
    local idx = index or entry.selected_index
    entry.loadouts[idx] = entry.loadouts[idx] or {}
    local old = entry.loadouts[idx][key]
    entry.loadouts[idx][key] = value
    self:_save()
    local changes = {}
    change(changes, career, idx, key, old, value)
    return old ~= value, changes
end

-- select(career, index) -- port of set_loadout_index (:946-955). A missing career gets a bare
-- in-memory entry (saved by the next write, as today); a missing row is refused, unsaved.
function Store:select(career, index)
    local store = self:_table()
    local entry = store[career]
    if not entry then entry = bare_entry(); store[career] = entry end
    local changes = {}
    if entry.loadouts[index] then
        local old = entry.selected_index
        entry.selected_index = index
        self:_save()
        change(changes, career, index, "selected_index", old, index)
        return true, changes
    end
    return false, changes
end

-- add(career) -- port of add_loadout (:969-984). Vanilla quirk kept: the new row is a copy of
-- the selected row and the selection becomes old_selected + 1, not the new row's index
-- (Vermintide-2-Source-Code/scripts/managers/backend_playfab/playfab_mirror_base.lua:2036-2067).
function Store:add(career)
    local store = self:_table()
    local entry = store[career]
    if not entry then entry = bare_entry(); store[career] = entry end
    local changes = {}
    local n = #entry.loadouts
    local max = self._deps.max_loadouts and self._deps.max_loadouts() or 6
    if n < max then
        local old_selected = entry.selected_index
        local source = entry.loadouts[old_selected] or entry.loadouts[n] or {}
        entry.loadouts[n + 1] = deepcopy(source)
        entry.selected_index = old_selected + 1
        self:_save()
        change(changes, career, n + 1, "row-added", nil, true)
        change(changes, career, nil, "selected_index", old_selected, entry.selected_index)
        return true, changes
    end
    return false, changes
end

-- delete(career, index) -- port of delete_loadout (:997-1013): no entry, index > n or n == 1
-- is a no-op; selection fix-up as written (bot_index is not adjusted, as today).
function Store:delete(career, index)
    local entry = self:_table()[career]
    local changes = {}
    if not entry then return false, changes end
    local loadouts = entry.loadouts
    local n = #loadouts
    if index > n then return false, changes end
    if n == 1 then return false, changes end
    table.remove(loadouts, index)
    local old_selected = entry.selected_index
    if index == entry.selected_index then
        entry.selected_index = 1
    else
        entry.selected_index = clamp(entry.selected_index, 1, #loadouts)
    end
    self:_save()
    change(changes, career, index, "row-removed", true, nil)
    change(changes, career, nil, "selected_index", old_selected, entry.selected_index)
    return true, changes
end

-- ------------------------------------------------------------------ readonly overlay

-- Port of _overlay_get / _overlay_set / _overlay_clear (:238-274). The caller resolves the
-- OFFICIAL loadout index (_official_index): the overlay is keyed by it, never by a store index.
function Store:overlay_get(career, key, official_index)
    local career_ov = self:_overlay_table()[career]
    if not career_ov then return nil end
    local row = career_ov[official_index]
    return row and row[key]
end

-- The live overlay rows of a career or nil. Read only.
function Store:overlay_entry(career)
    return self:_overlay_table()[career]
end

-- The live overlay table. Read only (iteration for the readonly exit snapshot).
function Store:overlay_all()
    return self:_overlay_table()
end

function Store:overlay_set(career, key, value, official_index)
    local ov = self:_overlay_table()
    local career_ov = ov[career]
    if not career_ov then career_ov = {}; ov[career] = career_ov end
    local row = career_ov[official_index]
    if not row then row = {}; career_ov[official_index] = row end
    local old = row[key]
    row[key] = value
    self:_save_overlay()
    local changes = {}
    change(changes, career, official_index, key, old, value)
    return old ~= value, changes
end

function Store:overlay_clear(career, key, official_index)
    local changes = {}
    local career_ov = self:_overlay_table()[career]
    if not career_ov then return false, changes end
    local row = career_ov[official_index]
    if not row or row[key] == nil then return false, changes end
    local old = row[key]
    row[key] = nil
    self:_save_overlay()
    change(changes, career, official_index, key, old, nil)
    return true, changes
end

-- ------------------------------------------------------------------ reset

-- reset(career_or_nil) -> changed, changes, cleared, explicit_found. Wraps
-- policy.clear_modded_loadouts (bot designation kept). Like M.reset_modded_loadouts
-- (:1199-1254), an explicit career that has no data saves nothing; otherwise both tables save
-- (once each; a caller seeding afterwards wraps both in `batch`).
function Store:reset(career)
    local cleared, explicit_found = self._policy.clear_modded_loadouts(self:_table(), self:_overlay_table(), career)
    local changes = {}
    if career and career ~= "" and not explicit_found then
        return false, changes, cleared, explicit_found
    end
    self:_save()
    self:_save_overlay()
    if cleared > 0 then change(changes, career, nil, "cleared", nil, cleared) end
    return cleared > 0, changes, cleared, explicit_found
end

-- ------------------------------------------------------------------ exit snapshot

-- reconcile_selected(live_by_career, protect) -> changed, changes, total, per_career, skipped
-- Port of the STORE branch of M.exit_snapshot (:1594-1608): exit_core.reconcile_selected with
-- the caller's protect rule (WP-GUT-01), merged rows replace the selected rows, one save.
function Store:reconcile_selected(live_by_career, protect)
    local store = self:_table()
    local total, merged_rows, per_career, skipped =
        self._deps.exit_core.reconcile_selected(live_by_career, store, self._slot_names, protect)
    local changes = {}
    if total > 0 then
        for career, merged in pairs(merged_rows) do
            local entry = store[career]
            local before = entry.loadouts[entry.selected_index] or {}
            for i = 1, #self._slot_names do
                local slot = self._slot_names[i]
                if before[slot] ~= merged[slot] then
                    change(changes, career, entry.selected_index, slot, before[slot], merged[slot])
                end
            end
            entry.loadouts[entry.selected_index] = merged
        end
        self:_save()
    end
    return total > 0, changes, total, per_career, skipped or 0
end

-- ------------------------------------------------------------------ bot designation

-- set_bot_designation(career, index, snapshot) -- port of the _save_bot_equipment write
-- (_gut_bot_loadout_snapshot.lua:477-487). With a nil snapshot the store takes the detached copy
-- of the designated row itself (policy.snapshot_bot_loadout), as the hook does.
function Store:set_bot_designation(career, index, snapshot)
    local all = self:_table()
    local entry = all[career]
    if type(entry) ~= "table" then
        entry = bare_entry()
        all[career] = entry
    end
    if type(entry.loadouts) ~= "table" then entry.loadouts = {} end
    local old_index = entry.bot_index
    entry.bot_index = index
    if snapshot == nil then
        local designated_row = entry.bot_index and entry.loadouts[entry.bot_index]
        snapshot = self._policy.snapshot_bot_loadout(designated_row, self._slot_names)
    end
    entry.bot_loadout = snapshot
    entry[MIGRATION_MARKER] = true
    self:_save()
    local changes = {}
    change(changes, career, index, "bot_index", old_index, index)
    return true, changes
end

-- apply_bot_migrations(migrations) -- port of Runtime.apply_migrations
-- (_gut_bot_loadout_snapshot.lua:179-187) on the store table; saves once when any applied.
function Store:apply_bot_migrations(migrations)
    local all = self:_table()
    local changes = {}
    for i = 1, #migrations do
        local migration = migrations[i]
        if migration.insert then all[migration.career_name] = migration.entry end
        if migration.set_index then migration.entry.bot_index = migration.source_index end
        if migration.snapshot ~= nil then migration.entry.bot_loadout = migration.snapshot end
        migration.entry[MIGRATION_MARKER] = true
        change(changes, migration.career_name, migration.source_index, "bot-migration", nil, true)
    end
    if #migrations > 0 then self:_save() end
    return #migrations > 0, changes
end

return Store
