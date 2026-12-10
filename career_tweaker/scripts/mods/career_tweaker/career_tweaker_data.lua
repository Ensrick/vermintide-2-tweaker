local mod = get_mod("crt")

local function cb(id)
    local tooltip_suffix = id:match("^trn_[^_]+_[^_]+$") and "_tooltip" or "_description"
    return { setting_id = id, type = "checkbox", default_value = false,
        tooltip = id .. tooltip_suffix }
end

return {
    name              = mod:localize("mod_name"),
    description       = mod:localize("mod_description"),
    is_togglable      = true,
    options = {
        widgets = {
            -- ============================================================
            -- Armor & Overcharge (hook-based; v0.3.32-dev)
            -- ============================================================
            {
                setting_id  = "armor_overcharge_group",
                type        = "group",
                sub_widgets = {
                    { setting_id = "armor_gromril_ignore_chip",             type = "checkbox", default_value = false, tooltip = "armor_gromril_ignore_chip_tooltip" },
                    { setting_id = "armor_specials_dont_break_gromril",     type = "checkbox", default_value = false, tooltip = "armor_specials_dont_break_gromril_tooltip" },
                    { setting_id = "unchained_no_overcharge_from_ff",       type = "checkbox", default_value = false, tooltip = "unchained_no_overcharge_from_ff_tooltip" },
                    { setting_id = "unchained_no_overcharge_from_disablers", type = "checkbox", default_value = false, tooltip = "unchained_no_overcharge_from_disablers_tooltip" },
                    { setting_id = "unchained_no_overcharge_from_self_dot",  type = "checkbox", default_value = false, tooltip = "unchained_no_overcharge_from_self_dot_tooltip" },
                    { setting_id = "maidenguard_focused_spirit_ignore_chip_damage", type = "checkbox", default_value = true, tooltip = "maidenguard_focused_spirit_ignore_chip_damage_tooltip" },
                    { setting_id = "oe_benefit_from_cooldown_reduction",    type = "checkbox", default_value = false, tooltip = "oe_benefit_from_cooldown_reduction_tooltip" },
                },
            },
            -- ============================================================
            -- Character Experience Level Override
            -- Roster-order exemption: per-character level fields follow the
            -- vanilla hero roster (Kruber, Bardin, Kerillian, Saltzpyre,
            -- Sienna), not A-Z. All careers under one hero share the same XP;
            -- the override is keyed by hero display_name. 0 = no override;
            -- 1-35 = report that level everywhere (inventory badge,
            -- char-select, mission spawn).
            -- ============================================================
            {
                setting_id  = "experience_levels_group",
                type        = "group",
                sub_widgets = {
                    { setting_id = "level_override_empire_soldier", type = "numeric", default_value = 0, range = { 0, 35 } },
                    { setting_id = "level_override_dwarf_ranger",   type = "numeric", default_value = 0, range = { 0, 35 } },
                    { setting_id = "level_override_wood_elf",       type = "numeric", default_value = 0, range = { 0, 35 } },
                    { setting_id = "level_override_witch_hunter",   type = "numeric", default_value = 0, range = { 0, 35 } },
                    { setting_id = "level_override_bright_wizard",  type = "numeric", default_value = 0, range = { 0, 35 } },
                    -- v0.3.21-dev: bypass the LEVEL gate on owned careers. DLC
                    -- ownership is preserved (unowned-DLC careers stay locked).
                    -- Hooks ProgressionUnlocks.is_unlocked_for_profile only.
                    { setting_id = "unlock_all_careers",            type = "checkbox", default_value = false, tooltip = "unlock_all_careers_tooltip" },
                },
            },
            -- Big Rebalance widgets (retired #321/#433) are archived in
            -- _archive/career_tweaker_big_rebalance/career_tweaker_data_br_widgets.lua.txt.
            -- ============================================================
            -- Talent Reworks
            --
            -- Roster-order exemption: character subgroups follow the vanilla
            -- hero roster (Kruber, Bardin, Kerillian, Saltzpyre, Sienna), not
            -- A-Z; General (cross-career) stays first. Each toggle label names
            -- its career so the player sees which talent it reworks.
            -- ============================================================
            {
                setting_id = "talent_reworks_group",
                type       = "group",
                sub_widgets = {
                    -- Issue #445: live rework-family controls. The masters stay
                    -- in one dedicated nested group instead of being mixed into
                    -- the individual rework rows. These are ordinary checkboxes
                    -- so stock VMF can use them. The first two are exclusive
                    -- family presets; the third explicitly selects both.
                    {
                        setting_id = "rework_master_group",
                        type = "group",
                        sub_widgets = {
                            { setting_id = "rework_master_ensrick", type = "checkbox", default_value = false },
                            { setting_id = "rework_master_tourney", type = "checkbox", default_value = false },
                            { setting_id = "rework_master_all", type = "checkbox", default_value = false },
                            { setting_id = "rework_master_armor", type = "checkbox", default_value = false, tooltip = "rework_master_armor_description" },
                        },
                    },
                    -- General (cross-career)
                    {
                        setting_id  = "rework_general_group",
                        type        = "group",
                        sub_widgets = {
                            { setting_id = "rework_general_stagger_thp",         type = "checkbox", default_value = false },
                            { setting_id = "rework_general_thp_kill_minimum",    type = "checkbox", default_value = false },
                            { setting_id = "rework_general_enhanced_power_10pct", type = "checkbox", default_value = false },
                            { setting_id = "rework_general_mainstay_stagger_15pct", type = "checkbox", default_value = false },
                        },
                    },
                    -- Kruber (Markus)
                    {
                        setting_id  = "rework_es_group",
                        type        = "group",
                        sub_widgets = {
                            {
                                setting_id  = "rework_es_huntsman_group",
                                type        = "group",
                                sub_widgets = {
                                    { setting_id = "rework_es_huntsman_crit_aura_unlimited_range", type = "checkbox", default_value = false },
                                    { setting_id = "rework_es_huntsman_base_hp_plus_25",            type = "checkbox", default_value = false },
                                    { setting_id = "rework_es_huntsman_prowl_monster_power",        type = "checkbox", default_value = false },
                                    cb("trn_es_huntsman"),
                                    cb("trn_es_huntsman_crit_aura_range"),
                                    cb("trn_es_huntsman_prowl_reload_speed"),
                                },
                            },
                            {
                                setting_id  = "rework_es_mercenary_group",
                                type        = "group",
                                sub_widgets = {
                                    { setting_id = "rework_es_mercenary_hellborgs_tutelage",            type = "checkbox", default_value = false },
                                    { setting_id = "rework_es_mercenary_blade_barrier_60x_minus_10_on_hit", type = "checkbox", default_value = false },
                                    { setting_id = "rework_es_mercenary_enhanced_training_tiered",      type = "checkbox", default_value = false },
                                    cb("trn_es_mercenary"),
                                    cb("trn_es_mercenary_paced_strikes"),
                                },
                            },
                            {
                                setting_id  = "rework_es_knight_group",
                                type        = "group",
                                sub_widgets = {
                                    { setting_id = "rework_es_knight_innate_uninterruptible_heavies",                 type = "checkbox", default_value = false },
                                    { setting_id = "rework_es_knight_protective_presence_10m_rock_20m",                  type = "checkbox", default_value = false },
                                    { setting_id = "rework_es_knight_rock_shield_offense",                              type = "checkbox", default_value = false },
                                    { setting_id = "rework_es_knight_teamwork_great_weapon_offense",                    type = "checkbox", default_value = false },
                                    { setting_id = "rework_es_knight_final_march",                                      type = "checkbox", default_value = false },
                                    { setting_id = "rework_es_knight_secondary_melee",                                 type = "checkbox", default_value = false },
                                    { setting_id = "rework_es_knight_valiant_charge_great_foes_45s_battering_ram_30s",   type = "checkbox", default_value = false },
                                    { setting_id = "rework_es_knight_counter_punch_stagger_stack",                       type = "checkbox", default_value = false },
                                    cb("trn_es_knight"),
                                    cb("trn_es_knight_protective_presence"),
                                    cb("trn_es_knight_have_at_them_range"),
                                    cb("trn_es_knight_cooldown_on_damage"),
                                    cb("trn_es_knight_elite_stagger_power_duration"),
                                    cb("trn_es_knight_push_attack_speed_duration"),
                                    cb("trn_es_knight_impact_power"),
                                    cb("trn_es_knight_stagger_cooldown_duration"),
                                },
                            },
                            {
                                setting_id  = "rework_es_questingknight_group",
                                type        = "group",
                                sub_widgets = {
                                    { setting_id = "rework_es_questingknight_virtue_of_ideal_3pct_per_kill",        type = "checkbox", default_value = false },
                                    { setting_id = "rework_es_questingknight_virtue_of_discipline_double_parry",    type = "checkbox", default_value = false },
                                    { setting_id = "rework_es_questingknight_virtue_of_impetuous_buffed",           type = "checkbox", default_value = false },
                                    cb("trn_es_questingknight"),
                                    cb("trn_es_questingknight_instant_kill_threshold"),
                                    cb("trn_es_questingknight_kill_move_speed_duration"),
                                    cb("trn_es_questingknight_health_refund"),
                                },
                            },
                        },
                    },
                    -- Bardin
                    {
                        setting_id  = "rework_dr_group",
                        type        = "group",
                        sub_widgets = {
                            {
                                setting_id  = "rework_dr_ranger_group",
                                type        = "group",
                                sub_widgets = {
                                    { setting_id = "rework_dr_ranger_ale_independent_decay", type = "checkbox", default_value = false },
                                    { setting_id = "rework_dr_ranger_ale_one_second_drink", type = "checkbox", default_value = false },
                                    { setting_id = "rework_dr_ranger_attack_speed_5_to_10",  type = "checkbox", default_value = false },
                                    { setting_id = "rework_dr_ranger_base_hp_plus_25",       type = "checkbox", default_value = false },
                                    { setting_id = "rework_dr_ranger_exuberance_stacking_dr", type = "checkbox", default_value = false },
                                    cb("trn_dr_ranger"),
                                    cb("trn_dr_ranger_attack_speed"),
                                    cb("trn_dr_ranger_exuberance_dr"),
                                    cb("trn_dr_ranger_free_grenade_duration"),
                                },
                            },
                            {
                                setting_id = "rework_dr_ironbreaker_group",
                                type = "group",
                                sub_widgets = {
                                    cb("trn_dr_ironbreaker"),
                                    cb("trn_dr_ironbreaker_cooldown_on_damage"),
                                    cb("trn_dr_ironbreaker_gromril_regeneration"),
                                    cb("trn_dr_ironbreaker_gromril_attack_speed"),
                                },
                            },
                            {
                                setting_id  = "rework_dr_slayer_group",
                                type        = "group",
                                sub_widgets = {
                                    { setting_id = "rework_dr_slayer_trophy_hunter_30_stacks_bundle",   type = "checkbox", default_value = false },
                                    { setting_id = "rework_dr_slayer_dawi_drop_buffed",                 type = "checkbox", default_value = false },
                                    { setting_id = "rework_dr_slayer_no_escape_15s",                    type = "checkbox", default_value = false },
                                    { setting_id = "rework_dr_slayer_adrenaline_surge_150pct_nerf",     type = "checkbox", default_value = false },
                                    cb("trn_dr_slayer"),
                                    cb("trn_dr_slayer_dodge_damage_reduction"),
                                },
                            },
                            {
                                setting_id  = "rework_dr_engineer_group",
                                type        = "group",
                                sub_widgets = {
                                    { setting_id = "rework_dr_engineer_ingenious_ordnance_240s",       type = "checkbox", default_value = false },
                                    { setting_id = "rework_dr_engineer_full_head_of_steam_4pct",       type = "checkbox", default_value = false },
                                    { setting_id = "rework_dr_engineer_gromril_plated_shot_full_speed", type = "checkbox", default_value = false },
                                    { setting_id = "rework_dr_engineer_leading_shots",                 type = "checkbox", default_value = false, tooltip = "rework_dr_engineer_leading_shots_description" },
                                },
                            },
                        },
                    },
                    -- Kerillian
                    {
                        setting_id  = "rework_we_group",
                        type        = "group",
                        sub_widgets = {
                            {
                                setting_id  = "rework_we_maidenguard_group",
                                type        = "group",
                                sub_widgets = {
                                    { setting_id = "rework_we_maidenguard_crit_chance_5_to_10", type = "checkbox", default_value = false },
                                    { setting_id = "rework_we_maidenguard_focused_spirit_stacks", type = "checkbox", default_value = false },
                                    { setting_id = "rework_we_maidenguard_dance_of_blades", type = "checkbox", default_value = false },
                                    cb("trn_we_maidenguard"),
                                    cb("trn_we_maidenguard_stamina_aura_range"),
                                    cb("trn_we_maidenguard_focused_spirit_cooldown"),
                                    cb("trn_we_maidenguard_push_block_stacks"),
                                    cb("trn_we_maidenguard_power_on_dodge"),
                                    cb("trn_we_maidenguard_max_health"),
                                    cb("trn_we_maidenguard_max_ammo"),
                                },
                            },
                            {
                                setting_id  = "rework_we_shade_group",
                                type        = "group",
                                sub_widgets = {
                                    { setting_id = "rework_we_shade_hungry_wind_buffed", type = "checkbox", default_value = false },
                                    cb("trn_we_shade"),
                                    cb("trn_we_shade_infiltrate_duration"),
                                    cb("trn_we_shade_stealth_parry"),
                                    cb("trn_we_shade_critical_damage"),
                                },
                            },
                            {
                                setting_id  = "rework_we_waywatcher_group",
                                type        = "group",
                                sub_widgets = {
                                    { setting_id = "rework_we_waywatcher_drakiras_alacrity_passive_as", type = "checkbox", default_value = false },
                                    { setting_id = "rework_we_waywatcher_fervent_huntress_passive_ms",  type = "checkbox", default_value = false },
                                    { setting_id = "rework_we_waywatcher_kurnous_reward_5pct",          type = "checkbox", default_value = false },
                                    { setting_id = "rework_we_waywatcher_ricochet_no_ff_5_bounces",     type = "checkbox", default_value = false },
                                    { setting_id = "rework_we_waywatcher_serrated_shots_all_arrows",    type = "checkbox", default_value = false },
                                    cb("trn_we_waywatcher"),
                                    cb("trn_we_waywatcher_headshot_attack_speed"),
                                },
                            },
                            {
                                setting_id = "rework_we_thornsister_group",
                                type = "group",
                                sub_widgets = {
                                    cb("trn_we_thornsister"),
                                    cb("trn_we_thornsister_team_aura_duration"),
                                    cb("trn_we_thornsister_thp_funnel"),
                                },
                            },
                        },
                    },
                    -- Saltzpyre (Victor)
                    {
                        setting_id  = "rework_wh_group",
                        type        = "group",
                        sub_widgets = {
                            {
                                setting_id  = "rework_wh_zealot_group",
                                type        = "group",
                                sub_widgets = {
                                    { setting_id = "rework_wh_zealot_smite_random_crits",                     type = "checkbox", default_value = false },
                                    { setting_id = "rework_wh_zealot_power_5_to_10",                          type = "checkbox", default_value = false },
                                    { setting_id = "rework_wh_zealot_feel_nothing_refresh",                   type = "checkbox", default_value = false },
                                    { setting_id = "rework_wh_zealot_ability_green_to_thp",                   type = "checkbox", default_value = false },
                                    { setting_id = "rework_wh_zealot_fiery_faith_1pct_per_5_hp_max_30",       type = "checkbox", default_value = false },
                                    { setting_id = "rework_wh_zealot_castigate_4pct_as_per_fiery_faith",      type = "checkbox", default_value = false },
                                    { setting_id = "rework_wh_zealot_holy_fortitude_30_max_hp",               type = "checkbox", default_value = false },
                                    { setting_id = "rework_wh_zealot_flagellation",                            type = "checkbox", default_value = false },
                                    cb("trn_wh_zealot"),
                                    cb("trn_wh_zealot_melee_power"),
                                },
                            },
                            {
                                setting_id  = "rework_wh_bountyhunter_group",
                                type        = "group",
                                sub_widgets = {
                                    { setting_id = "rework_wh_bountyhunter_double_shotted_80",                            type = "checkbox", default_value = false },
                                    { setting_id = "rework_wh_bountyhunter_double_shotted_damage_double",                 type = "checkbox", default_value = false },
                                    { setting_id = "rework_wh_bountyhunter_blessed_combat_25_and_passive_melee_reset",    type = "checkbox", default_value = false },
                                    { setting_id = "rework_wh_bountyhunter_rile_the_mob_movement",                        type = "checkbox", default_value = false },
                                    { setting_id = "rework_wh_bountyhunter_salvaged_ammo_no_gate_and_passive_reload",     type = "checkbox", default_value = false },
                                    { setting_id = "rework_wh_bountyhunter_job_well_done_passive_and_special_kill_dr",    type = "checkbox", default_value = false, tooltip = "rework_wh_bountyhunter_job_well_done_passive_and_special_kill_dr_tooltip" },
                                    { setting_id = "rework_wh_bountyhunter_just_reward_5s_cooldown",                      type = "checkbox", default_value = false },
                                    { setting_id = "rework_wh_bountyhunter_indiscriminate_blast_refund_per_kill",         type = "checkbox", default_value = false },
                                    cb("trn_wh_bountyhunter"),
                                    cb("trn_wh_bountyhunter_double_shotted_refund"),
                                    cb("trn_wh_bountyhunter_job_well_done_stacks"),
                                    cb("trn_wh_bountyhunter_just_reward_cooldown"),
                                    cb("trn_wh_bountyhunter_blessed_kill"),
                                },
                            },
                            {
                                setting_id  = "rework_wh_captain_group",
                                type        = "group",
                                sub_widgets = {
                                    { setting_id = "rework_wh_captain_parry_window", type = "checkbox", default_value = false },
                                },
                            },
                            {
                                setting_id  = "rework_wh_priest_group",
                                type        = "group",
                                sub_widgets = {
                                    { setting_id = "rework_wh_priest_shield_of_faith_10s_110s_cd_plus_unyielding_20s", type = "checkbox", default_value = false },
                                    { setting_id = "rework_wh_priest_prayer_of_vengeance_self_40_others_20",            type = "checkbox", default_value = false },
                                    cb("trn_wh_priest"),
                                    cb("trn_wh_priest_prayer_movement_speed"),
                                },
                            },
                        },
                    },
                    -- Sienna (Bright Wizard)
                    {
                        setting_id  = "rework_bw_group",
                        type        = "group",
                        sub_widgets = {
                            {
                                setting_id  = "rework_bw_adept_group",
                                type        = "group",
                                sub_widgets = {
                                    { setting_id = "rework_bw_adept_famished_flames_buffed",            type = "checkbox", default_value = false },
                                    { setting_id = "rework_bw_adept_volcanic_force_doubled",            type = "checkbox", default_value = false },
                                    { setting_id = "rework_bw_adept_fires_from_ash_1pct_plus_thp",      type = "checkbox", default_value = false },
                                    cb("trn_bw_adept"),
                                    cb("trn_bw_adept_famished_flames"),
                                    cb("trn_bw_adept_ignite_damage_reduction"),
                                    cb("trn_bw_adept_fires_from_ash"),
                                    cb("trn_bw_adept_burning_vigour"),
                                },
                            },
                            {
                                setting_id  = "rework_bw_necromancer_group",
                                type        = "group",
                                sub_widgets = {
                                    { setting_id = "rework_bw_necromancer_lost_souls_double_radius",   type = "checkbox", default_value = false },
                                    { setting_id = "rework_bw_necromancer_withering_touch_30s",        type = "checkbox", default_value = false },
                                    { setting_id = "rework_bw_necromancer_malediction_5_souls",        type = "checkbox", default_value = false },
                                    { setting_id = "rework_bw_necromancer_vanhels_per_skeleton_as",    type = "checkbox", default_value = false },
                                    { setting_id = "rework_bw_necromancer_death_ascendant_10s",        type = "checkbox", default_value = false },
                                    { setting_id = "rework_bw_necromancer_army_of_dead_buffed",        type = "checkbox", default_value = false },
                                    cb("trn_bw_necromancer"),
                                    cb("trn_bw_necromancer_spell_cast_ranged_power"),
                                    cb("trn_bw_necromancer_critical_cleave"),
                                    cb("trn_bw_necromancer_cursed_blood"),
                                },
                            },
                            {
                                setting_id = "rework_bw_scholar_group",
                                type = "group",
                                sub_widgets = {
                                    cb("trn_bw_scholar"),
                                    cb("trn_bw_scholar_martial_study"),
                                },
                            },
                            {
                                setting_id  = "rework_bw_unchained_group",
                                type        = "group",
                                sub_widgets = {
                                    { setting_id = "rework_bw_unchained_unstable_strength_rescale",                  type = "checkbox", default_value = false },
                                    { setting_id = "rework_bw_unchained_unstable_strength_dot",                      type = "checkbox", default_value = false },
                                    { setting_id = "rework_bw_unchained_natural_talent_ranged",                     type = "checkbox", default_value = false },
                                    { setting_id = "rework_bw_unchained_numb_to_pain_4x_burn_kill_lose_on_hit",      type = "checkbox", default_value = false },
                                    { setting_id = "rework_bw_unchained_abandon_innate_flame_unending",             type = "checkbox", default_value = false },
                                    { setting_id = "rework_bw_unchained_chain_reaction_ignite",                      type = "checkbox", default_value = false },
                                    { setting_id = "rework_bw_unchained_fuel_for_the_fire_vent",                     type = "checkbox", default_value = false },
                                    { setting_id = "rework_bw_unchained_career_skill_max_us",                        type = "checkbox", default_value = false },
                                    { setting_id = "rework_bw_unchained_wildfire_burst_and_radius",                  type = "checkbox", default_value = false },
                                },
                            },
                        },
                    },
                },
            },
        },
    },
}
