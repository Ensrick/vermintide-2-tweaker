-- qa/runtime/crt/rework_patch_rows.lua
-- WP-CIM-10 step 6 rig case (class R). For every pure-data Career Tweaker
-- rework (a `patches` list, no custom_apply/custom_restore closure), turning
-- the toggle on writes each row value into the live BuffTemplates entry and
-- turning it off restores the value read first. Closure rows are covered by
-- the mod's own named regression checks, read with T.expect_rt.
--
-- Reads: mod._crt.balance.BALANCE_MODS (career_tweaker.lua, `mod._crt.balance`),
-- BuffTemplates[buff].buffs[sub_index][field]; the apply/restore engine is
-- career_tweaker_balance.lua apply_balance_mods/restore_all_balance_mods, driven
-- by crt's own on_setting_changed through T.set. In-memory templates only; no
-- backend call. T.set puts every toggle back at cleanup.

local MOD_ID = "crt"

local CLOSURE_CHECKS = {
    "issue473_dance_of_blades_contract",
    "issue447_flagellation_contract",
    "issue472_focused_spirit_contract",
    "issue999_feel_nothing_refresh",
    "issue366_ale_independent_stack_decay",
    "issue367_ale_one_second_drink",
    "issue619_foot_knight_contract",
    "issue1686_buff_icons_in_atlas",
    "crt_tourney_leaf_catalog_936",
}

local function sub_buff(patch)
    local templates = rawget(_G, "BuffTemplates")
    local template = type(templates) == "table" and rawget(templates, patch.buff)
    local buffs = type(template) == "table" and rawget(template, "buffs")
    return type(buffs) == "table" and buffs[patch.sub_index or 1] or nil
end

local function same(a, b)
    if type(a) == "table" and type(b) == "table" then
        -- A table row value (e.g. an emptied `perks` list) is assigned by
        -- reference; compare shape when the engine copied it.
        if rawequal(a, b) then return true end
        if #a ~= #b then return false end
        for k, v in pairs(a) do if b[k] ~= v then return false end end
        return true
    end
    return a == b
end

return {
    issue = 0,
    class = "R",
    arena = "keep",
    mods = { MOD_ID },
    timeout = 300,
    covers = "WP-CIM-10 RIG: pure-data rework rows apply and restore; closure rows via named rt checks",

    run = function(T)
        local crt = get_mod(MOD_ID)
        T.require(crt ~= nil, "Career Tweaker loaded")
        local balance = type(crt._crt) == "table" and crt._crt.balance
        local rows = type(balance) == "table" and balance.BALANCE_MODS
        T.require(type(rows) == "table", "crt balance catalogue exposed")
        T.require(type(rawget(_G, "BuffTemplates")) == "table", "BuffTemplates present")

        local ids = {}
        for id, def in pairs(rows) do
            if not (def.custom_apply or def.custom_restore)
                    and type(def.patches) == "table" and #def.patches > 0 then
                ids[#ids + 1] = id
            end
        end
        table.sort(ids)
        T.note("pure_data_rows", #ids)
        T.expect(#ids > 0, "at least one pure-data row")

        for _, id in ipairs(ids) do
            local def = rows[id]
            T.step("row " .. id)
            -- Start from off: the rig profile is a copy of the owner's and may
            -- have the toggle saved on (T.set restores it at cleanup).
            T.set(MOD_ID, id, false)
            local before = {}
            for i, patch in ipairs(def.patches) do
                local sub = sub_buff(patch)
                T.expect(sub ~= nil, id .. " patch " .. i .. " template " .. tostring(patch.buff) .. " present")
                before[i] = sub and sub[patch.field]
            end
            T.set(MOD_ID, id, true)
            for i, patch in ipairs(def.patches) do
                local sub = sub_buff(patch)
                T.expect(sub ~= nil and same(sub[patch.field], patch.value),
                    id .. " on: " .. tostring(patch.buff) .. "." .. tostring(patch.field)
                        .. " = " .. tostring(patch.value))
            end
            T.set(MOD_ID, id, false)
            for i, patch in ipairs(def.patches) do
                local sub = sub_buff(patch)
                T.expect(sub ~= nil and same(sub[patch.field], before[i]),
                    id .. " off: " .. tostring(patch.buff) .. "." .. tostring(patch.field) .. " restored")
            end
        end

        -- T.expect_rt reads rows echoed earlier in this boot
        -- (tools/harness/driver/vt2_rig_driver.lua:734-740), so run the suite here.
        T.step("run /crt_regression_test")
        T.cmd("crt_regression_test")
        for i = 1, #CLOSURE_CHECKS do
            T.expect_rt(MOD_ID, CLOSURE_CHECKS[i])
        end
    end,
}
