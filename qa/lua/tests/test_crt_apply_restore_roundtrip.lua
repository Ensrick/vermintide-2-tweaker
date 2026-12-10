-- WP-CIM-10 step 5: every pure-data Career Tweaker rework (a `patches` list,
-- no custom_apply/custom_restore closure) round-trips through the production
-- apply/restore engine: apply writes each row value into a sentinel
-- BuffTemplates entry, restore puts back a table deep-equal to the start.
-- The engine is the exact source span of career_tweaker_balance.lua from
-- `local _originals = {}` up to `local function get_active_count`, run with
-- injected upvalues (BALANCE_MODS, mod:get, the #425 parity gate).
return function(H, repo_root)
    local crt_root = repo_root .. "/career_tweaker/scripts/mods/career_tweaker/"

    local function read_repo(path)
        local file = assert(io.open(path, "rb"))
        local text = file:read("*a")
        file:close()
        return text
    end

    local function build_catalog()
        local build = assert(loadfile(crt_root .. "_crt_balance_catalog.lua"))()
        local fake_mod = { _crt = { focused_spirit = {} } }
        function fake_mod:dofile(module_path)
            local name = assert(module_path:match("([^/]+)$"))
            return assert(loadfile(crt_root .. name .. ".lua"))()
        end
        return build({
            mod = fake_mod,
            wire_policy = {},
            make_stub = function() return {} end,
            ensure_wire_safe_funcs = function() end,
            min_thp_on_kill = 1.5,
        })
    end

    local function load_engine(balance_mods, enabled)
        local source = read_repo(crt_root .. "career_tweaker_balance.lua")
        local first = assert(source:find("local _originals = {}", 1, true),
            "engine start anchor moved")
        local last = assert(source:find("local function get_active_count()", first, true),
            "engine end anchor moved")
        local chunk_text = "local BALANCE_MODS, mod, _crt_parity_gate_ok = ...\n"
            .. source:sub(first, last - 1)
            .. "\nreturn apply_balance_mods, restore_all_balance_mods\n"
        local chunk = assert(loadstring(chunk_text, "=career_tweaker_balance engine span"))
        local mod = { get = function(_, setting_id) return enabled[setting_id] == true end }
        return chunk(balance_mods, mod, function() return true end)
    end

    local function deep_copy(value, seen)
        if type(value) ~= "table" then return value end
        seen = seen or {}
        if seen[value] then return seen[value] end
        local out = {}
        seen[value] = out
        for k, v in pairs(value) do out[deep_copy(k, seen)] = deep_copy(v, seen) end
        return out
    end

    local function deep_equal(a, b)
        if type(a) ~= type(b) then return false end
        if type(a) ~= "table" then return a == b end
        for k, v in pairs(a) do
            if not deep_equal(v, b[k]) then return false end
        end
        for k in pairs(b) do
            if a[k] == nil then return false end
        end
        return true
    end

    H.test("CRT every pure-data rework applies its values and restores the exact template", function()
        local rows = build_catalog()
        local ids = {}
        for id, def in pairs(rows) do
            if not (def.custom_apply or def.custom_restore)
                    and type(def.patches) == "table" and #def.patches > 0 then
                ids[#ids + 1] = id
            end
        end
        table.sort(ids)
        H.truthy(#ids > 0, "no pure-data rows found")

        local previous = rawget(_G, "BuffTemplates")
        local ok, err = pcall(function()
            for _, id in ipairs(ids) do
                local def = rows[id]
                local templates = {}
                for i, patch in ipairs(def.patches) do
                    local sub_index = patch.sub_index or 1
                    local template = templates[patch.buff] or { buffs = {} }
                    templates[patch.buff] = template
                    local sub = template.buffs[sub_index] or { untouched = "keep:" .. id }
                    template.buffs[sub_index] = sub
                    sub[patch.field] = { sentinel = id .. ":" .. i }
                end
                local start = deep_copy(templates)
                rawset(_G, "BuffTemplates", templates)

                local apply, restore = load_engine(rows, { [id] = true })
                apply()
                for i, patch in ipairs(def.patches) do
                    local sub = templates[patch.buff].buffs[patch.sub_index or 1]
                    H.truthy(rawequal(sub[patch.field], patch.value),
                        id .. " patch " .. i .. " did not apply " .. tostring(patch.field))
                end
                restore()
                H.truthy(deep_equal(templates, start),
                    id .. " restore left the template different from the start")
            end
        end)
        rawset(_G, "BuffTemplates", previous)
        if not ok then error(err, 0) end
        io.write(string.format("    [crt-apply-restore] %d pure-data rows round-tripped\n", #ids))
    end)
end
