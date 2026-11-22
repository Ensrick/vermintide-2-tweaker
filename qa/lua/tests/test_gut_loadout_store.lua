-- WP-GUT-02: the engine-free modded loadout store (_gut_loadout_store.lua).
--
-- Part 1: the store's own contract, loaded under an environment that holds only the Lua
-- standard library (no get_mod, Managers or mod).
-- Part 2: characterization. Each of the nine production writers (plus the readonly overlay and
-- the read decision) runs one scenario through the REAL _gut_native_loadouts.lua hooks (shared
-- fixture _gut_native_owner_fixture.lua) and the same scenario through the store; both must
-- produce the literal expected saved tables. Today the hooks still own their writes, so these
-- cases pin the old behaviour; after WP-GUT-03 routes the hooks through the store they must still
-- pass unchanged.
return function(H, repo_root)
    local DEV = repo_root .. "/gui_tweaker_dev/scripts/mods/gui_tweaker_dev/"

    local function stdlib_env()
        local env = {
            assert = assert, error = error, ipairs = ipairs, next = next, pairs = pairs,
            pcall = pcall, select = select, setmetatable = setmetatable,
            getmetatable = getmetatable, tostring = tostring, tonumber = tonumber,
            type = type, unpack = unpack, rawget = rawget, rawset = rawset,
            rawequal = rawequal, xpcall = xpcall,
            string = string, table = table, math = math,
        }
        env._G = env
        return env
    end
    local function load_pure(file)
        local chunk = assert(loadfile(DEV .. file))
        setfenv(chunk, stdlib_env())
        return chunk()
    end
    local Store = load_pure("_gut_loadout_store.lua")
    local Policy = load_pure("_gut_native_loadout_policy.lua")
    local ExitCore = load_pure("_gut_exit_snapshot_core.lua")
    local Fixture = assert(loadfile(repo_root .. "/qa/lua/tests/_gut_native_owner_fixture.lua"))()
    local deepcopy = Fixture.deepcopy
    local SLOTS, GEAR, WEAPONS = Fixture.SLOTS, Fixture.GEAR, Fixture.WEAPONS
    local C, HUNTSMAN = "es_mercenary", "es_huntsman"
    local O = function(career, n) return Fixture.official_row(career, n) end

    -- A store over in-memory settings. save/save_overlay deep-copy what they receive, like VMF.
    local function new_store(initial, initial_overlay, options)
        options = options or {}
        local box = { saved = deepcopy(initial or {}), saved_overlay = deepcopy(initial_overlay or {}),
            saves = 0, overlay_saves = 0, lines = {} }
        box.store = Store.new({
            load = function() return deepcopy(box.saved) end,
            save = function(tbl) box.saves = box.saves + 1; box.saved = deepcopy(tbl) end,
            load_overlay = function() return deepcopy(box.saved_overlay) end,
            save_overlay = function(tbl) box.overlay_saves = box.overlay_saves + 1; box.saved_overlay = deepcopy(tbl) end,
            slot_names = SLOTS, gear_slots = GEAR, weapon_slots = WEAPONS,
            policy = Policy, exit_core = ExitCore,
            max_loadouts = function() return options.max_loadouts or 30 end,
            log = function(fmt, ...) box.lines[#box.lines + 1] = string.format(fmt, ...) end,
        })
        return box
    end
    local function official_rows(career, n)
        local rows = {}
        for i = 1, n do rows[i] = O(career, i) end
        return rows
    end
    local function seeded(career, n, selected)
        return { selected_index = selected or 1, loadouts = official_rows(career, n),
            _seeded = true, _slot_integrity_v2 = true }
    end

    -- ======================================================================== part 1

    H.test("loadout store loads with only the Lua standard library", function()
        H.equal(type(Store.new), "function")
        local f = assert(io.open(DEV .. "_gut_loadout_store.lua", "rb"))
        local src = f:read("*a")
        f:close()
        for line in src:gmatch("[^\n]+") do
            if line:find("get_mod", 1, true) or line:find("Managers", 1, true) or line:find("mod:", 1, true) then
                H.truthy(line:match("^%s*%-%-"), "engine or VMF reference outside a comment: " .. line)
            end
        end
    end)

    H.test("loadout store fresh seed deep-copies official rows and never writes them", function()
        local box = new_store(nil, nil)
        local rows = official_rows(C, 2)
        for i = 1, #rows do
            setmetatable(rows[i], { __newindex = function() error("official row written") end })
        end
        setmetatable(rows, { __newindex = function() error("official array written") end })
        local before = deepcopy(rows)
        local changed = box.store:ensure_seeded(C, rows, 2)
        H.equal(changed, true)
        H.equal(box.saves, 1)
        H.deep_equal(box.saved, { [C] = { selected_index = 2, loadouts = before,
            _seeded = true, _slot_integrity_v2 = true } })
        rawset(rows[1], "slot_melee", "changed_after_seed")
        H.equal(box.store:entry(C).loadouts[1].slot_melee, C .. "_slot_melee_1", "store aliases official rows")
        H.equal(box.lines[1], "seeded career=es_mercenary loadouts=2 selected=2 from official (fresh)")
        H.equal((box.store:ensure_seeded(C, rows, 2)), false, "a seeded entry is not seeded again")
        H.equal(box.saves, 1)
        H.equal((box.store:ensure_seeded(HUNTSMAN, {}, 1)), false, "no official rows, no seed")
        H.equal((box.store:ensure_seeded(HUNTSMAN, nil, 1)), false)
    end)

    H.test("loadout store seed repair adds rows and refills a corrupt row except accessories", function()
        local box = new_store({ [C] = { selected_index = 1, loadouts = { { slot_melee = "keep_m" } } } }, nil)
        local changed = box.store:ensure_seeded(C, official_rows(C, 2), 1)
        H.equal(changed, true)
        local o1 = O(C, 1)
        H.deep_equal(box.saved[C].loadouts[1], { slot_melee = "keep_m", slot_ranged = o1.slot_ranged,
            slot_skin = o1.slot_skin, slot_hat = o1.slot_hat, slot_frame = o1.slot_frame,
            slot_pose = o1.slot_pose, talents = o1.talents })
        H.deep_equal(box.saved[C].loadouts[2], O(C, 2))
        H.equal(box.saved[C]._seeded, true); H.equal(box.saved[C]._slot_integrity_v2, true)
        H.equal(box.lines[1], "repaired career=es_mercenary partial store (issues #375/#402): rows_added=1 rows_repaired=1 slots_repaired=0 loadouts=2 selected=1")
    end)

    H.test("loadout store set writes the selected row or exactly the given row", function()
        local box = new_store({ [C] = seeded(C, 3, 2) }, nil)
        local r1, r3 = deepcopy(box.saved[C].loadouts[1]), deepcopy(box.saved[C].loadouts[3])
        local changed, changes = box.store:set(C, "slot_melee", "sel_melee", nil)
        H.equal(changed, true); H.equal(changes[1].index, 2); H.equal(changes[1].old, C .. "_slot_melee_2")
        H.equal(box.saved[C].loadouts[2].slot_melee, "sel_melee")
        box.store:set(C, "slot_ring", "row2_ring", 2)
        H.deep_equal(box.saved[C].loadouts[1], r1); H.deep_equal(box.saved[C].loadouts[3], r3)
        H.equal(box.saved[C].loadouts[2].slot_ring, "row2_ring")
        box.store:set(HUNTSMAN, "slot_melee", "bare", nil)
        H.deep_equal(box.saved[HUNTSMAN], { selected_index = 1, loadouts = { { slot_melee = "bare" } } },
            "a missing career gets the bare fallback entry")
        H.equal(box.saves, 3)
    end)

    H.test("loadout store select, add and delete keep the vanilla guards and quirks", function()
        local box = new_store({ [C] = seeded(C, 2, 1) }, nil, { max_loadouts = 3 })
        H.equal((box.store:select(C, 5)), false, "a missing row is refused")
        H.equal(box.saves, 0)
        H.equal((box.store:select(C, 2)), true); H.equal(box.saved[C].selected_index, 2)
        box.store:select(C, 1)
        H.equal((box.store:add(C)), true)
        H.deep_equal(box.saved[C].loadouts[3], O(C, 1), "the new row copies the selected row")
        H.equal(box.saved[C].selected_index, 2, "vanilla quirk: selection becomes old + 1")
        H.equal((box.store:add(C)), false, "stops at max_loadouts()")
        local saves = box.saves
        H.equal((box.store:delete(C, 9)), false); H.equal(box.saves, saves)
        box.store:select(C, 3)
        H.equal((box.store:delete(C, 1)), true)
        H.equal(#box.saved[C].loadouts, 2); H.equal(box.saved[C].selected_index, 2, "clamped selection")
        H.equal((box.store:delete(C, 2)), true)
        H.equal(box.saved[C].selected_index, 1, "deleting the selected row selects row 1")
        H.equal((box.store:delete(C, 1)), false, "the last row is never deleted")
        H.equal((box.store:delete(HUNTSMAN, 1)), false)
    end)

    H.test("loadout store read decision covers every source", function()
        local entry = seeded(C, 2, 1)
        entry.loadouts[1].slot_melee = nil
        entry.loadouts[1].slot_necklace = nil
        entry.loadouts[2].slot_ring = "gone_ring"
        local box = new_store({ [C] = entry }, nil)
        local resolve = function(v) if v == "gone_ring" then return false end; if v == "unknown_ring" then return nil end; return true end
        local function read(...) return { box.store:read(...) } end
        H.deep_equal(read(HUNTSMAN, "slot_melee", 3, resolve), { nil, 3, "no-entry" })
        H.deep_equal(read(C, "slot_melee", 7, resolve), { nil, 7, "row-missing" })
        H.deep_equal(read(C, "slot_melee", nil, resolve), { nil, 1, "need-official-fallback" })
        H.deep_equal(read(C, "slot_necklace", nil, resolve), { nil, 1, "nil-jewelry" })
        H.deep_equal(read(C, "slot_ring", 2, resolve), { "gone_ring", 2, "need-official-fallback" })
        box.store:set(C, "slot_ring", "unknown_ring", 2)
        H.deep_equal(read(C, "slot_ring", 2, resolve), { "unknown_ring", 2, "store-unknown" })
        H.deep_equal(read(C, "slot_ranged", nil, resolve), { C .. "_slot_ranged_1", 1, "store" })
        H.deep_equal(read(C, "talents", nil, resolve), { O(C, 1).talents, 1, "store" })
    end)

    H.test("loadout store reconcile keeps a protected stored id and writes an unprotected divergence", function()
        local entry = seeded(C, 1, 1)
        entry.loadouts[1].slot_necklace = "unresolved_neck"
        local box = new_store({ [C] = entry }, nil)
        local live = { [C] = { slot_necklace = C .. "_slot_necklace_1", slot_hat = "live_hat" } }
        local changed, changes, total, per_career, skipped = box.store:reconcile_selected(live,
            function(_, slot, value) return slot == "slot_necklace" and value == "unresolved_neck" end)
        H.equal(changed, true); H.equal(total, 1); H.equal(per_career[C], 1); H.equal(skipped, 1)
        H.equal(box.saved[C].loadouts[1].slot_necklace, "unresolved_neck")
        H.equal(box.saved[C].loadouts[1].slot_hat, "live_hat")
        H.equal(#changes, 1); H.equal(changes[1].key, "slot_hat")
        H.equal(box.saves, 1)
        H.equal((box.store:reconcile_selected(live, function() return true end)), false)
        H.equal(box.saves, 1, "no divergence, no save")
    end)

    H.test("loadout store reset keeps the bot designation and batch saves once for N seeds", function()
        local entry = seeded(C, 2, 2)
        entry.bot_index = 2; entry.bot_loadout = { slot_melee = "bot_m" }; entry._bot_designation_snapshot_v2 = true
        local box = new_store({ [C] = entry, [HUNTSMAN] = seeded(HUNTSMAN, 1, 1) }, { [C] = { [1] = { slot_hat = "h" } } })
        box.store:batch(function()
            local _, _, cleared = box.store:reset(nil)
            H.equal(cleared, 2)
            box.store:ensure_seeded(HUNTSMAN, official_rows(HUNTSMAN, 1), 1)
            box.store:ensure_seeded(C, official_rows(C, 2), 1)
        end)
        H.equal(box.saves, 1); H.equal(box.overlay_saves, 1)
        H.deep_equal(box.saved_overlay, {})
        H.deep_equal(box.saved[C], { selected_index = 1, loadouts = official_rows(C, 2), bot_index = 2,
            bot_loadout = { slot_melee = "bot_m" }, _bot_designation_snapshot_v2 = true,
            _seeded = true, _slot_integrity_v2 = true })
        H.equal(#box.lines, 0, "seed logs stay quiet inside a batch, as with defer_persist")
        local again = new_store({ [C] = seeded(C, 1, 1) }, nil)
        H.equal((again.store:reset("wh_zealot")), false)
        H.equal(again.saves, 0, "an explicit career with no data saves nothing")
    end)

    H.test("loadout store overlay set, get and clear are keyed by the official index", function()
        local box = new_store(nil, nil)
        box.store:overlay_set(C, "slot_hat", "ov_hat", 2)
        H.equal(box.store:overlay_get(C, "slot_hat", 2), "ov_hat")
        H.equal(box.store:overlay_get(C, "slot_hat", 1), nil)
        H.deep_equal(box.saved_overlay, { [C] = { [2] = { slot_hat = "ov_hat" } } })
        H.equal((box.store:overlay_clear(C, "slot_hat", 1)), false)
        H.equal((box.store:overlay_clear(C, "slot_hat", 2)), true)
        H.deep_equal(box.saved_overlay, { [C] = { [2] = {} } })
        H.equal(box.overlay_saves, 2); H.equal(box.saves, 0)
    end)

    H.test("loadout store rows returns copies", function()
        local box = new_store({ [C] = seeded(C, 2, 2) }, nil)
        local selected, rows = box.store:rows(C)
        H.equal(selected, 2)
        rows[1].slot_melee = "mutated"; rows[3] = {}
        H.equal(box.store:entry(C).loadouts[1].slot_melee, C .. "_slot_melee_1")
        H.equal(box.store:entry(C).loadouts[3], nil)
        H.equal(box.store:has(C, 2), true); H.equal(box.store:has(C, 3), false); H.equal(box.store:has(HUNTSMAN, 1), nil)
    end)

    H.test("loadout store mutators save exactly once outside batch", function()
        local function count(fn)
            local box = new_store({ [C] = seeded(C, 2, 1) }, { [C] = { [1] = { slot_hat = "h" } } })
            fn(box.store)
            return box.saves, box.overlay_saves
        end
        H.deep_equal({ count(function(s) s:ensure_seeded(HUNTSMAN, official_rows(HUNTSMAN, 1), 1) end) }, { 1, 0 })
        H.deep_equal({ count(function(s) s:set(C, "slot_melee", "x", nil) end) }, { 1, 0 })
        H.deep_equal({ count(function(s) s:select(C, 2) end) }, { 1, 0 })
        H.deep_equal({ count(function(s) s:add(C) end) }, { 1, 0 })
        H.deep_equal({ count(function(s) s:delete(C, 2) end) }, { 1, 0 })
        H.deep_equal({ count(function(s) s:overlay_set(C, "slot_hat", "y", 1) end) }, { 0, 1 })
        H.deep_equal({ count(function(s) s:overlay_clear(C, "slot_hat", 1) end) }, { 0, 1 })
        H.deep_equal({ count(function(s) s:reset(nil) end) }, { 1, 1 })
        H.deep_equal({ count(function(s) s:reconcile_selected({ [C] = { slot_hat = "z" } }) end) }, { 1, 0 })
        H.deep_equal({ count(function(s) s:set_bot_designation(C, 2, nil) end) }, { 1, 0 })
        H.deep_equal({ count(function(s) s:apply_bot_migrations({ { career_name = C, entry = s:entry(C),
            set_index = true, source_index = 1, snapshot = { slot_melee = "b" } } }) end) }, { 1, 0 })
        H.deep_equal({ count(function(s) s:batch(function() s:set(C, "slot_melee", "a"); s:set(C, "slot_ring", "b") end) end) }, { 1, 0 })
        H.deep_equal({ count(function(s) s:all()[C].bot_index = 1; s:save() end) }, { 1, 0 })
        H.deep_equal({ count(function(s) s:batch(function() s:save(); s:save() end) end) }, { 1, 0 })
        H.deep_equal({ count(function(s) s:entry(C); s:all(); s:overlay_all(); s:overlay_entry(C) end) }, { 0, 0 })
    end)

    H.test("loadout store bot migrations match the bot owner's commit phase", function()
        local Runtime = assert(loadfile(DEV .. "_gut_bot_loadout_snapshot.lua"))()
        local function plans(all)
            return {
                { career_name = HUNTSMAN, entry = { selected_index = 1, bot_index = nil, loadouts = {} },
                  snapshot = { slot_melee = "native_bot_m" }, source_index = 3, set_index = true, insert = true },
                { career_name = C, entry = all[C], snapshot = { slot_melee = "cache_m" }, source_index = 2, set_index = true },
            }
        end
        local reference = { [C] = seeded(C, 2, 1) }
        Runtime.apply_migrations(reference, plans(reference))
        local box = new_store({ [C] = seeded(C, 2, 1) }, nil)
        local changed = box.store:apply_bot_migrations(plans(box.store:all()))
        H.equal(changed, true); H.equal(box.saves, 1)
        H.deep_equal(box.saved, reference, "store migration commit differs from Runtime.apply_migrations")
        H.equal((box.store:apply_bot_migrations({})), false); H.equal(box.saves, 1)
    end)

    H.test("loadout store round trip keeps the saved shape", function()
        local fixture = {
            [C] = { selected_index = 2, bot_index = 1, bot_loadout = { slot_melee = "bm" },
                loadouts = official_rows(C, 2), _seeded = true, _slot_integrity_v2 = true,
                _bot_designation_snapshot_v2 = true },
            [HUNTSMAN] = seeded(HUNTSMAN, 1, 1),
        }
        local box = new_store(fixture, { [C] = { [2] = { slot_hat = "oh" } } })
        local resolve = function() return true end
        box.store:read(C, "slot_melee", nil, resolve); box.store:rows(C); box.store:has(C, 1)
        box.store:entry(HUNTSMAN); box.store:overlay_get(C, "slot_hat", 2)
        box.store:ensure_seeded(C, official_rows(C, 2), 1)
        H.equal(box.saves, 0, "reads and a seeded no-op do not save")
        box.store:set(C, "slot_melee", C .. "_slot_melee_2", 2)
        H.deep_equal(box.saved, fixture, "a no-op write saves the identical shape")
        H.deep_equal(box.saved_overlay, { [C] = { [2] = { slot_hat = "oh" } } })
    end)

    -- ======================================================================== part 2

    -- The same characterization cases test_gut_native_loadout_writers.lua pins against the real
    -- hooks, run through the store: identical saved tables and save counts.
    local cases, reads = assert(loadfile(repo_root .. "/qa/lua/tests/_gut_loadout_writer_cases.lua"))()(Fixture, Policy)
    for _, c in ipairs(cases) do
        H.test("loadout store matches writer characterization: " .. c.name, function()
            local s = Fixture.new(repo_root, "gui_tweaker_dev", c.options)   -- context only (mirror, items)
            local box = new_store(c.options.store, c.options.overlay, { max_loadouts = c.options.max_loadouts })
            c.new(box.store, s)
            H.deep_equal(box.saved, c.expected, "saved store")
            if c.expected_overlay ~= nil then H.deep_equal(box.saved_overlay, c.expected_overlay, "saved overlay") end
            H.equal(box.saves, c.saves, "store save count")
            if c.overlay_saves ~= nil then H.equal(box.overlay_saves, c.overlay_saves, "overlay save count") end
            if c.log ~= nil then H.equal(box.lines[1], c.log, "log text") end
        end)
    end

    H.test("loadout store matches writer characterization: read decision", function()
        local s = Fixture.new(repo_root, "gui_tweaker_dev", reads.options)
        local box = new_store(reads.options.store, nil)
        for _, r in ipairs(reads.rows) do
            local value, _, source = box.store:read(reads.career, r.key, r.index, function(v) return s.items[v] ~= nil end)
            H.equal(source, r.source, "source for " .. r.key .. " index " .. tostring(r.index))
            local served = value
            if source == "need-official-fallback" then served = O(reads.career, 1)[r.key] end
            if source == "nil-jewelry" or source == "row-missing" then served = nil end
            H.equal(served, r.served, "served " .. r.key .. " index " .. tostring(r.index))
        end
        H.equal(box.saves, 0, "reads save nothing")
    end)
end
