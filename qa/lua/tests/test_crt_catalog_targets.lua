-- WP-CIM-10 step 4: every Career Tweaker `patches` row names a buff template
-- that exists. A row whose buff is neither defined in the decompiled game
-- (`<buff> = {` or `["<buff>"] = {` in one of the buff-defining files below)
-- nor registered by crt itself (`_CRT_BUFF_NAMES`, career_tweaker_balance.lua)
-- patches nothing: the apply engine skips a missing template silently
-- (career_tweaker_balance.lua apply_balance_mods, `if sub_buff then`).
-- SKIPs when the decompiled checkout is absent (set VT2_DECOMPILE_ROOT).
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

    local function registered_buff_names()
        local balance = read_repo(crt_root .. "career_tweaker_balance.lua")
        local body = assert(balance:match("local _CRT_BUFF_NAMES%s*=%s*{(.-)\n}"),
            "_CRT_BUFF_NAMES block not found")
        local names = {}
        for name in body:gmatch('"([%w_]+)"') do names[name] = true end
        return names
    end

    -- Every decompiled file that defines buff templates (talent settings, the
    -- base buff_templates.lua and the DLC buff/talent settings), listed once
    -- from the 2026-11 decompile.
    local BUFF_SOURCE_FILES = {
        "managers/talents/talent_settings.lua",
        "managers/talents/talent_settings_bardin.lua",
        "managers/talents/talent_settings_empty.lua",
        "managers/talents/talent_settings_kerillian.lua",
        "managers/talents/talent_settings_markus.lua",
        "managers/talents/talent_settings_sienna.lua",
        "managers/talents/talent_settings_victor.lua",
        "settings/dlcs/belakor/belakor_buff_settings.lua",
        "settings/dlcs/belladonna/belladonna_buff_settings.lua",
        "settings/dlcs/bless/buff_settings_bless.lua",
        "settings/dlcs/bless/talent_settings_bless.lua",
        "settings/dlcs/carousel/carousel_buff_settings.lua",
        "settings/dlcs/celebrate/celebrate_buff_settings.lua",
        "settings/dlcs/cog/buff_settings_cog.lua",
        "settings/dlcs/cog/talent_settings_cog_dwarf_ranger.lua",
        "settings/dlcs/geheimnisnacht_2021/buff_settings_geheimnisnacht_2021.lua",
        "settings/dlcs/grudge_marks/buff_settings_grudge_marks.lua",
        "settings/dlcs/lake/buff_settings_lake.lua",
        "settings/dlcs/lake/talent_settings_lake_empire_soldier.lua",
        "settings/dlcs/morris/morris_buff_settings.lua",
        "settings/dlcs/mutators_batch_01/mutators_batch_01_buff_settings.lua",
        "settings/dlcs/mutators_batch_02/mutators_batch_02_buff_settings.lua",
        "settings/dlcs/penny/penny_buff_settings_part_3.lua",
        "settings/dlcs/scorpion/scorpion_talent_settings_bardin.lua",
        "settings/dlcs/scorpion/scorpion_talent_settings_kerillian.lua",
        "settings/dlcs/scorpion/scorpion_talent_settings_markus.lua",
        "settings/dlcs/scorpion/scorpion_talent_settings_sienna.lua",
        "settings/dlcs/scorpion/scorpion_talent_settings_victor.lua",
        "settings/dlcs/shovel/buff_settings_shovel.lua",
        "settings/dlcs/shovel/talent_settings_shovel.lua",
        "settings/dlcs/skulls_2023/buff_settings_skulls_2023.lua",
        "settings/dlcs/wizards/wizards_buff_settings_part_2.lua",
        "settings/dlcs/woods/buff_settings_woods.lua",
        "settings/dlcs/woods/talent_settings_woods.lua",
        "unit_extensions/default_player_unit/buffs/buff_templates.lua",
    }

    local source_root = (os.getenv("VT2_DECOMPILE_ROOT")
        or (repo_root .. "/../Vermintide-2-Source-Code")) .. "/scripts/"
    local sources, absent = {}, {}
    for i = 1, #BUFF_SOURCE_FILES do
        local file = io.open(source_root .. BUFF_SOURCE_FILES[i], "rb")
        if file then
            sources[#sources + 1] = "\n" .. file:read("*a"):gsub("\r\n", "\n")
            file:close()
        else
            absent[#absent + 1] = BUFF_SOURCE_FILES[i]
        end
    end
    local skip_reason = "decompiled Vermintide-2-Source-Code checkout not found (set VT2_DECOMPILE_ROOT)"
    if #absent > 0 and #absent < #BUFF_SOURCE_FILES then
        skip_reason = "decompiled checkout lacks " .. table.concat(absent, ", ")
    end

    local function defined_in_game(buff)
        local plain = buff .. " = {"
        local quoted = '["' .. buff .. '"] = {'
        for i = 1, #sources do
            local text = sources[i]
            local at = 1
            while true do
                local found = text:find(plain, at, true)
                if not found then break end
                -- `<buff> = {` must start at an identifier boundary.
                local before = text:sub(found - 1, found - 1)
                if not before:match("[%w_]") then return true end
                at = found + 1
            end
            if text:find(quoted, 1, true) then return true end
        end
        return false
    end

    H.test("CRT catalogue rows split into data, closure and owner rows", function()
        local rows = build_catalog()
        local data, closure, owner = 0, 0, 0
        for _, def in pairs(rows) do
            if def.custom_apply or def.custom_restore then closure = closure + 1
            elseif def.patches and #def.patches > 0 then data = data + 1
            else owner = owner + 1 end
        end
        H.equal(data + closure + owner, 76)
        H.truthy(data > 0 and closure > 0, "catalogue lost a row kind")
    end)

    H.test_if(#absent == 0, "CRT every patches row targets a defined buff template", function()
        local rows = build_catalog()
        local registered = registered_buff_names()
        local checked, missing = 0, {}
        local ids = {}
        for id in pairs(rows) do ids[#ids + 1] = id end
        table.sort(ids)
        for _, id in ipairs(ids) do
            local patches = rows[id].patches or {}
            for i = 1, #patches do
                local buff = patches[i].buff
                checked = checked + 1
                if type(buff) ~= "string" or buff == ""
                        or not (registered[buff] or defined_in_game(buff)) then
                    missing[#missing + 1] = id .. ":" .. tostring(buff)
                end
            end
        end
        io.write(string.format("    [crt-catalog-targets] %d patches rows checked against %d decompiled files\n",
            checked, #sources))
        H.truthy(checked > 0, "no patches rows found")
        H.equal(#missing, 0, "patches rows target unknown buffs: " .. table.concat(missing, ", "))
    end, skip_reason)
end
