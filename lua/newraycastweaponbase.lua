-- accuracy adjustments
Hooks:OverrideFunction(NewRaycastWeaponBase, "conditional_accuracy_multiplier", function (self, current_state)
	local mul = 1

	if not current_state then
		return mul
	end

	local pm = managers.player
	
	-- GILZA START
	-- modify the mul between 0.2 and 1, scaling on deploy timer
	if managers.player:current_state() == "bipod" then
		if current_state._deploy_bipod_start and current_state._deploy_bipod_end and Application:time() < current_state._deploy_bipod_end then
			local normalized = (Application:time() - current_state._deploy_bipod_start) / (current_state._deploy_bipod_end - current_state._deploy_bipod_start)
			mul = mul - 0.8 + (0.8 * normalized)
		end
	end
	-- GILZA END

	if current_state:in_steelsight() and self:is_single_shot() then
		mul = mul + 1 - pm:upgrade_value("player", "single_shot_accuracy_inc", 1)
	end
	
	if current_state:in_steelsight() then
		local is_shotgun = false
		for _, category in ipairs(self:categories()) do
			mul = mul + 1 - pm:upgrade_value(category, "steelsight_accuracy_inc", 1)
			if category == "shotgun" then
				is_shotgun = true
			end
		end
		
		-- new overkill aced
		if not is_shotgun and pm:has_category_upgrade("temporary", "overkill_damage_multiplier") and pm:temporary_upgrade_value("temporary", "overkill_damage_multiplier", 1) > 1 and pm:has_category_upgrade("player", "overkill_all_weapons") then
			mul = mul + 1 - pm:upgrade_value("shotgun", "steelsight_accuracy_inc", 1)
		end
	end

	mul = mul + 1 - pm:get_property("desperado", 1)
	
	return self:_convert_add_to_mul(mul)
end)

-- code is based on WeaponLib's newraycast hook. added ammo cut for brawler, ammo override/total_ammo_mod compatibility with total ammo skills
Hooks:PostHook(NewRaycastWeaponBase, "replenish", "Gilza_NewRaycastWeaponBase_replenish_post", function(self)
	local original_tweak_data = tweak_data.weapon[self._name_id]
	local weapon_tweak_data = self:weapon_tweak_data()

	local ammo_max_multiplier = managers.player:upgrade_value("player", "extra_ammo_multiplier", 1)

	for _, category in ipairs(weapon_tweak_data.categories) do
		ammo_max_multiplier = ammo_max_multiplier + managers.player:upgrade_value(category, "extra_ammo_multiplier", 1) - 1
	end
	
	if managers.player:has_category_upgrade("player", "mrwi_ammo_supply_multiplier") then
		ammo_max_multiplier = ammo_max_multiplier + managers.player:upgrade_value("player", "mrwi_ammo_supply_multiplier", 1) - 1
	end

	--ammo_max_multiplier = ammo_max_multiplier + ammo_max_multiplier * (self._total_ammo_mod or 0)

	if managers.player:has_category_upgrade("player", "add_armor_stat_skill_ammo_mul") then
		ammo_max_multiplier = ammo_max_multiplier * managers.player:body_armor_value("skill_ammo_mul", nil, 1)
	end
	
	ammo_max_multiplier = ammo_max_multiplier * managers.player:upgrade_value("player", "extra_ammo_cut", 1)

	ammo_max_multiplier = managers.modifiers:modify_value("WeaponBase:GetMaxAmmoMultiplier", ammo_max_multiplier)
	local ammo_max_per_clip = self:calculate_ammo_max_per_clip()

	local ammo_max_override_delta = weapon_tweak_data.AMMO_MAX - original_tweak_data.AMMO_MAX
	local ammo_max = math.round(((original_tweak_data.AMMO_MAX + (managers.player:upgrade_value(self._name_id, "clip_amount_increase") * ammo_max_per_clip) + ammo_max_override_delta + math.round(original_tweak_data.AMMO_MAX * (self._total_ammo_mod or 0))) * ammo_max_multiplier))
	ammo_max_per_clip = math.min(ammo_max_per_clip, ammo_max)

	self:set_ammo_max_per_clip(ammo_max_per_clip + (self:weapon_tweak_data().chamber_size or 0))
	self:set_ammo_max(ammo_max)
	self:set_ammo_total(ammo_max)
	self:set_ammo_remaining_in_clip(ammo_max_per_clip)

	self._ammo_pickup = weapon_tweak_data.AMMO_PICKUP
end)

-- new reload speeds from tweaked 'overkill' and new akimbo skill
Hooks:OverrideFunction(NewRaycastWeaponBase, "reload_speed_multiplier", function (self)
	if self._current_reload_speed_multiplier then
		return self._current_reload_speed_multiplier
	end

	local multiplier = 1

	local simplified_categories = {}
	for _, category in ipairs(self:categories()) do
		multiplier = multiplier + 1 - managers.player:upgrade_value(category, "reload_speed_multiplier", 1)
		simplified_categories[category] = true
	end
	
	-- double trouble
	if simplified_categories.akimbo and managers.player:has_category_upgrade("akimbo", "pistol_improved_handling") then
		if simplified_categories.pistol or (simplified_categories.smg and managers.player:has_category_upgrade("akimbo", "allow_smg_improved_handling")) then
			local skill = managers.player:upgrade_value("akimbo", "pistol_improved_handling")
			if skill and type(skill) ~= "number" then
				multiplier = multiplier + 1 - skill.reload
			end	
		end
	end
	
	if managers.player:has_category_upgrade("player", "speed_junkie_meter_boost_agility") then
		local counter = managers.player._Gilza_junkie_counter or 0
		local skill = managers.player:upgrade_value("player", "speed_junkie_meter_boost_agility")
		if skill and type(skill) ~= "number" then
			local mul = (skill.reload - 1) * (counter / 100) + 1
			multiplier = multiplier + 1 - mul
		end	
	end
	
	-- overkill
	if managers.player:has_category_upgrade("temporary", "overkill_damage_multiplier") and managers.player:temporary_upgrade_value("temporary", "overkill_damage_multiplier", 1) > 1 then
		-- new reload buff
		if managers.player:has_category_upgrade("player", "overkill_all_weapons") then
			multiplier = multiplier - 0.5
		elseif simplified_categories.shotgun or simplified_categories.saw then
			multiplier = multiplier - 0.5
		end
		-- aced version provides reload boost from "shotgun cqb" to other weapons
		if not simplified_categories.shotgun and managers.player:has_category_upgrade("player", "overkill_all_weapons") then
			multiplier = multiplier + 1 - managers.player:upgrade_value("shotgun", "reload_speed_multiplier", 1)
		end
	end

	multiplier = multiplier + 1 - managers.player:upgrade_value("weapon", "passive_reload_speed_multiplier", 1)
	multiplier = multiplier + 1 - managers.player:upgrade_value(self._name_id, "reload_speed_multiplier", 1)

	if self._setup and alive(self._setup.user_unit) and self._setup.user_unit:movement() then
		local morale_boost_bonus = self._setup.user_unit:movement():morale_boost()

		if morale_boost_bonus then
			multiplier = multiplier + 1 - morale_boost_bonus.reload_speed_bonus
		end

		if self._setup.user_unit:movement():next_reload_speed_multiplier() then
			multiplier = multiplier + 1 - self._setup.user_unit:movement():next_reload_speed_multiplier()
		end
	end

	if managers.player:has_activate_temporary_upgrade("temporary", "reload_weapon_faster") then
		multiplier = multiplier + 1 - managers.player:temporary_upgrade_value("temporary", "reload_weapon_faster", 1)
	end

	if managers.player:has_activate_temporary_upgrade("temporary", "single_shot_fast_reload") then
		multiplier = multiplier + 1 - managers.player:temporary_upgrade_value("temporary", "single_shot_fast_reload", 1)
	end
	
	if managers.player:has_activate_temporary_upgrade("temporary", "single_body_shot_kill_reload") then
		if managers.player._aggressive_reload_stacks and managers.player._aggressive_reload_stacks > 0 then
			multiplier = multiplier - (managers.player:temporary_upgrade_value("temporary", "single_body_shot_kill_reload", 0) * managers.player._aggressive_reload_stacks)
		end
	end

	multiplier = multiplier + 1 - managers.player:get_property("shock_and_awe_reload_multiplier", 1)
	multiplier = multiplier + 1 - managers.player:get_temporary_property("bloodthirst_reload_speed", 1)
	multiplier = multiplier + 1 - managers.player:upgrade_value("team", "crew_faster_reload", 1)
	multiplier = self:_convert_add_to_mul(multiplier)
	multiplier = multiplier * self:reload_speed_stat()
	multiplier = managers.modifiers:modify_value("WeaponBase:GetReloadSpeedMultiplier", multiplier)

	return multiplier
end)

local ids_single = Idstring("single")
local ids_auto = Idstring("auto")
local ids_burst = Idstring("burst")
local ids_volley = Idstring("volley")
-- allow total_ammo_mod stat to have float values
Hooks:OverrideFunction(NewRaycastWeaponBase, "_update_stats_values", function (self, disallow_replenish, ammo_data)
	self:_default_damage_falloff()
	self:_check_sound_switch()

	self._silencer = managers.weapon_factory:has_perk("silencer", self._factory_id, self._blueprint)
	local weapon_perks = managers.weapon_factory:get_perks(self._factory_id, self._blueprint) or {}

	if weapon_perks.fire_mode_auto then
		self._locked_fire_mode = ids_auto
	elseif weapon_perks.fire_mode_single then
		self._locked_fire_mode = ids_single
	elseif weapon_perks.fire_mode_burst then
		self._locked_fire_mode = ids_burst
	elseif weapon_perks.fire_mode_volley then
		self._locked_fire_mode = ids_volley
	else
		self._locked_fire_mode = nil
	end

	self._fire_mode = self._locked_fire_mode or self:get_recorded_fire_mode(self:_weapon_tweak_data_id()) or Idstring(self:weapon_tweak_data().FIRE_MODE or "single")
	self._ammo_data = ammo_data or managers.weapon_factory:get_ammo_data_from_weapon(self._factory_id, self._blueprint) or {}
	self._can_shoot_through_shield = tweak_data.weapon[self._name_id].can_shoot_through_shield
	self._can_shoot_through_enemy = tweak_data.weapon[self._name_id].can_shoot_through_enemy
	self._can_shoot_through_wall = tweak_data.weapon[self._name_id].can_shoot_through_wall
	self._armor_piercing_chance = self:weapon_tweak_data().armor_piercing_chance or 0
	self._knock_down_chance = tweak_data.weapon[self._name_id].knock_down_chance or 0 -- new knockdown % stat
	local primary_category = self:categories() and self:categories()[1]
	self._movement_penalty = tweak_data.upgrades.weapon_movement_penalty[primary_category] or 1
	self._burst_count = self:weapon_tweak_data().BURST_COUNT or 3
	local fire_mode_data = self:weapon_tweak_data().fire_mode_data or {}
	local volley_fire_mode = fire_mode_data.volley

	if volley_fire_mode then
		self._volley_spread_mul = volley_fire_mode.spread_mul or 1
		self._volley_damage_mul = volley_fire_mode.damage_mul or 1
		self._volley_ammo_usage = volley_fire_mode.ammo_usage or 1
		self._volley_rays = volley_fire_mode.rays or 1
	end

	local custom_stats = managers.weapon_factory:get_custom_stats_from_weapon(self._factory_id, self._blueprint)
	local part_data = nil
	local is_underbarrel = self.is_underbarrel and self:is_underbarrel()
	local weap_factory_parts = tweak_data.weapon.factory.parts

	for part_id, stats in pairs(custom_stats) do
		part_data = weap_factory_parts[part_id]
		local can_apply = true

		if part_data.type == "underbarrel_ammo" then
			can_apply = is_underbarrel
		elseif part_data.type == "ammo" then
			can_apply = not is_underbarrel
		end

		if can_apply then
			if stats.movement_speed then
				self._movement_penalty = self._movement_penalty * stats.movement_speed
			end

			if part_data.type ~= "ammo" and part_data.type ~= "underbarrel_ammo" then
				if stats.ammo_pickup_min_mul then
					self._ammo_data.ammo_pickup_min_mul = self._ammo_data.ammo_pickup_min_mul and self._ammo_data.ammo_pickup_min_mul * stats.ammo_pickup_min_mul or stats.ammo_pickup_min_mul
				end

				if stats.ammo_pickup_max_mul then
					self._ammo_data.ammo_pickup_max_mul = self._ammo_data.ammo_pickup_max_mul and self._ammo_data.ammo_pickup_max_mul * stats.ammo_pickup_max_mul or stats.ammo_pickup_max_mul
				end

				if stats.ammo_offset then
					self._ammo_data.ammo_offset = (self._ammo_data.ammo_offset or 0) + stats.ammo_offset
				end

				if stats.fire_rate_multiplier then
					self._ammo_data.fire_rate_multiplier = (self._ammo_data.fire_rate_multiplier or 0) + stats.fire_rate_multiplier - 1
				end
			end

			if stats.burst_count then
				self._burst_count = stats.burst_count
			end

			if stats.volley_spread_mul then
				self._volley_spread_mul = stats.volley_spread_mul
			end

			if stats.volley_damage_mul then
				self._volley_damage_mul = stats.volley_damage_mul
			end

			if stats.volley_ammo_usage then
				self._volley_ammo_usage = stats.volley_ammo_usage
			end

			if stats.volley_rays then
				self._volley_rays = stats.volley_rays
			end
		end
	end

	local damage_falloff = {
		optimal_distance = self._optimal_distance,
		optimal_range = self._optimal_range,
		near_falloff = self._near_falloff,
		far_falloff = self._far_falloff,
		near_multiplier = self._near_multiplier,
		far_multiplier = self._far_multiplier
	}

	managers.blackmarket:modify_damage_falloff(damage_falloff, custom_stats)

	self._optimal_distance = damage_falloff.optimal_distance
	self._optimal_range = damage_falloff.optimal_range
	self._near_falloff = damage_falloff.near_falloff
	self._far_falloff = damage_falloff.far_falloff
	self._near_multiplier = damage_falloff.near_multiplier
	self._far_multiplier = damage_falloff.far_multiplier

	if self._ammo_data then
		if self._ammo_data.can_shoot_through_shield ~= nil then
			self._can_shoot_through_shield = self._ammo_data.can_shoot_through_shield
		end
		-- new knockdown % stat
		if self._ammo_data.knock_down_chance then
			self._knock_down_chance = self._ammo_data.knock_down_chance
		end
		if self._ammo_data.can_shoot_through_enemy ~= nil then
			self._can_shoot_through_enemy = self._ammo_data.can_shoot_through_enemy
		end

		if self._ammo_data.can_shoot_through_wall ~= nil then
			self._can_shoot_through_wall = self._ammo_data.can_shoot_through_wall
		end

		if self._ammo_data.bullet_class ~= nil then
			self._bullet_class = CoreSerialize.string_to_classtable(self._ammo_data.bullet_class)
			self._bullet_slotmask = self._bullet_class:bullet_slotmask()

			if self._setup and self._setup.user_unit == managers.player:player_unit() then
				self._bullet_slotmask = managers.mutators:modify_value("RaycastWeaponBase:modify_slot_mask", self._bullet_slotmask)
			end

			self._blank_slotmask = self._bullet_class:blank_slotmask()
		end

		if self._ammo_data.armor_piercing_add ~= nil then
			self._armor_piercing_chance = math.clamp(self._armor_piercing_chance + self._ammo_data.armor_piercing_add, 0, 1)
		end

		if self._ammo_data.armor_piercing_mul ~= nil then
			self._armor_piercing_chance = math.clamp(self._armor_piercing_chance * self._ammo_data.armor_piercing_mul, 0, 1)
		end
	end

	if self._silencer then
		self._muzzle_effect = Idstring(self:weapon_tweak_data().muzzleflash_silenced or "effects/payday2/particles/weapons/9mm_auto_silence_fps")
	elseif self._ammo_data and self._ammo_data.muzzleflash ~= nil then
		self._muzzle_effect = Idstring(self._ammo_data.muzzleflash)
	else
		self._muzzle_effect = Idstring(self:weapon_tweak_data().muzzleflash or "effects/particles/test/muzzleflash_maingun")
	end

	self._muzzle_effect_table = {
		effect = self._muzzle_effect,
		parent = self._obj_fire,
		force_synch = self._muzzle_effect_table.force_synch or false
	}

	if self._ammo_data and self._ammo_data.trail_effect ~= nil then
		self._trail_effect = Idstring(self._ammo_data.trail_effect)
	else
		self._trail_effect = self:weapon_tweak_data().trail_effect and Idstring(self:weapon_tweak_data().trail_effect) or self.TRAIL_EFFECT
	end

	self._trail_effect_table = {
		effect = self._trail_effect,
		position = Vector3(),
		normal = Vector3()
	}
	local base_stats = self:weapon_tweak_data().stats

	if not base_stats then
		return
	end

	local parts_stats = managers.weapon_factory:get_stats(self._factory_id, self._blueprint)
	local stats = deep_clone(base_stats)
	local stats_tweak_data = tweak_data.weapon.stats
	local modifier_stats = self:weapon_tweak_data().stats_modifiers
	local bonus_stats = self._cosmetics_bonus and self._cosmetics_data and self._cosmetics_data.bonus and tweak_data.economy.bonuses[self._cosmetics_data.bonus] and tweak_data.economy.bonuses[self._cosmetics_data.bonus].stats or {}

	if managers.job:is_current_job_competitive() or managers.weapon_factory:has_perk("bonus", self._factory_id, self._blueprint) then
		bonus_stats = {}
	end

	if self.modify_base_stats then
		self:modify_base_stats(stats)
	end

	if stats.zoom then
		stats.zoom = math.min(stats.zoom + managers.player:upgrade_value(primary_category, "zoom_increase", 0), #stats_tweak_data.zoom)
	end

	for stat, _ in pairs(stats) do
		if stats[stat] < 1 or stats[stat] > #stats_tweak_data[stat] then
			Application:error("[NewRaycastWeaponBase] Base weapon stat is out of bound!", "stat: " .. stat, "index: " .. stats[stat], "max_index: " .. #stats_tweak_data[stat], "This stat will be clamped!")
		end

		if parts_stats[stat] then
			stats[stat] = stats[stat] + parts_stats[stat]
		end

		if bonus_stats[stat] then
			stats[stat] = stats[stat] + bonus_stats[stat]
		end

		stats[stat] = math.clamp(stats[stat], 1, #stats_tweak_data[stat])
	end

	self._current_stats_indices = stats
	self._current_stats = {}

	for stat, i in pairs(stats) do
		if stat == "total_ammo_mod" then
			local index = math.floor(i * 1000 + 0.5)
			index = index / 1000
			self._current_stats[stat] = stats_tweak_data[stat] and stats_tweak_data[stat][index] or 1
		else
			self._current_stats[stat] = stats_tweak_data[stat] and stats_tweak_data[stat][i] or 1
		end

		if modifier_stats and modifier_stats[stat] then
			self._current_stats[stat] = self._current_stats[stat] * modifier_stats[stat]
		end
	end

	self._current_stats.alert_size = stats_tweak_data.alert_size[math.clamp(stats.alert_size, 1, #stats_tweak_data.alert_size)]

	if modifier_stats and modifier_stats.alert_size then
		self._current_stats.alert_size = self._current_stats.alert_size * modifier_stats.alert_size
	end

	if stats.concealment then
		stats.suspicion = math.clamp(#stats_tweak_data.concealment - base_stats.concealment - (parts_stats.concealment or 0), 1, #stats_tweak_data.concealment)
		self._current_stats.suspicion = stats_tweak_data.concealment[stats.suspicion]
	end

	if parts_stats and parts_stats.spread_multi then
		self._current_stats.spread_multi = parts_stats.spread_multi
	end

	self._alert_size = self._current_stats.alert_size or self._alert_size
	self._suppression = self._current_stats.suppression or self._suppression
	self._zoom = self._current_stats.zoom or self._zoom
	self._spread = self._current_stats.spread or self._spread
	self._recoil = self._current_stats.recoil or self._recoil
	self._spread_moving = self._current_stats.spread_moving or self._spread_moving
	self._extra_ammo = self._current_stats.extra_ammo or self._extra_ammo
	self._total_ammo_mod = self._current_stats.total_ammo_mod or self._total_ammo_mod

	if self._ammo_data.ammo_offset then
		self._extra_ammo = self._extra_ammo + self._ammo_data.ammo_offset
	end

	self._reload = self._current_stats.reload or self._reload
	self._spread_multiplier = self._current_stats.spread_multi or self._spread_multiplier
	self._scopes = managers.weapon_factory:get_parts_from_weapon_by_type_or_perk("scope", self._factory_id, self._blueprint)
	self._has_range_distance_scope = self:_chk_has_range_distance_scope()
	self._unit_health_displays = managers.weapon_factory:get_parts_from_weapon_by_type_or_perk("display_unit_health", self._factory_id, self._blueprint)
	self._has_unit_health_display = self:_chk_has_unit_health_display()
	self._can_highlight_with_perk = managers.weapon_factory:has_perk("highlight", self._factory_id, self._blueprint)
	self._can_highlight_with_skill = managers.player:has_category_upgrade("weapon", "steelsight_highlight_specials")
	self._can_highlight = self._can_highlight_with_perk or self._can_highlight_with_skill

	self:_check_reticle_obj()

	if not disallow_replenish then
		self:replenish()
	end

	local user_unit = self._setup and self._setup.user_unit
	local current_state = alive(user_unit) and user_unit:movement() and user_unit:movement()._current_state
	self._fire_rate_multiplier = managers.blackmarket:fire_rate_multiplier(self._name_id, self:categories(), self._silencer, nil, current_state, self._blueprint)

	if self._ammo_data.fire_rate_multiplier then
		self._fire_rate_multiplier = self._fire_rate_multiplier + self._ammo_data.fire_rate_multiplier
	end
end)

-- yet another weaponlib fix :D
-- this time for muzzle flash and projectile trail overrides not working, even tho trail overrides are seemingly unused in vanilla
Hooks:PostHook(NewRaycastWeaponBase, "_update_stats_values", "Gilza_fix_weaponlib_posthook-newraycastweaponbase_update_stats_values", function(self, disallow_replenish, ammo_data)
	local weapon_tweak_data = self:weapon_tweak_data()

	local muzzle_effect
	if self._silencer then
		muzzle_effect = Idstring(weapon_tweak_data.muzzleflash_silenced or "effects/payday2/particles/weapons/9mm_auto_silence_fps")
	elseif self._ammo_data and self._ammo_data.muzzleflash ~= nil then
		muzzle_effect = Idstring(self._ammo_data.muzzleflash)
	else
		muzzle_effect = Idstring(weapon_tweak_data.muzzleflash or "effects/particles/test/muzzleflash_maingun")
	end
	if muzzle_effect then
		self._muzzle_effect = muzzle_effect
		self._muzzle_effect_table.effect = self._muzzle_effect
	end

	local trail_effect
	if self._ammo_data and self._ammo_data.trail_effect ~= nil then
		trail_effect = Idstring(self._ammo_data.trail_effect)
	else
		trail_effect = weapon_tweak_data.trail_effect and Idstring(weapon_tweak_data.trail_effect) or self.TRAIL_EFFECT
	end
	if trail_effect then
		self._trail_effect = trail_effect
		self._trail_effect_table.effect = self._trail_effect
	end

end)

local mvec_to = Vector3()
local mvec_spread_direction = Vector3()

local mvec_right_ax = Vector3()
local mvec_up_ay = Vector3()
local mvec_ax = Vector3()
local mvec_ay = Vector3()

-- code is based on WeaponLib's newraycast code. due to an oversight (@134 in the wpnlib's raycast file), damage drop off for shotguns and other multi-ray weapons was broken.
-- normaly drop off for multi-ray weapons is calculated for every ray seperately: by coping initial weapon's damage and applying fall-off to it for every ray
-- weapon lib instead made an override for the initial weapon damage variable. to save on memory space by cutting out a local variable i guess?
-- because of that, if a collision ray hit a wall somewhere far behind the enemy, next pallet after it would deal dmg * (drop off that is caculated as distance to the wall behind the enemy).
Hooks:OverrideFunction(NewRaycastWeaponBase, "_fire_raycast", function (self,user_unit, from_pos, direction, dmg_mul, shoot_player, spread_mul, autohit_mul, suppr_mul, shoot_through_data, ammo_usage)
	
	-- adding new shotgun shot number for the new shotgun dmg system if a weapon is not classified as either of these categories, but is shooting multiple rays. currently only needed for custom weapon attachments
	if self._rays and self._rays > 1 then
		Gilza.current_shotgun_shot_id = Gilza.current_shotgun_shot_id + 1
	end
	
	Gilza.weapon_shot_id = Gilza.weapon_shot_id + 1
	
	if self:gadget_overrides_weapon_functions() then
		return self:gadget_function_override("_fire_raycast", self, user_unit, from_pos, direction, dmg_mul, shoot_player, spread_mul, autohit_mul, suppr_mul, shoot_through_data, ammo_usage)
	end

	local rays = self._rays
	if self._fire_mode == Idstring("volley") then
		local ammo_usage_ratio = math.clamp(ammo_usage > 0 and ammo_usage / (self._volley_ammo_usage or ammo_usage) or 1, 0, 1)
		rays = math.ceil(ammo_usage_ratio * (self._volley_rays or 1))
		spread_mul = spread_mul * (self._volley_spread_mul or 1)
		dmg_mul = dmg_mul * (self._volley_damage_mul or 1)
	end

	local single_hit_per_enemy = self._fire_mode ~= Idstring("volley")

	local result = {}

	local damage = self:_get_current_damage(dmg_mul)
	local hit_anyone = false

	local autoaim_enabled = not not (self._autoaim and self._autohit_data)
	local auto_hit_candidate, enemies_to_suppress
	if autoaim_enabled then
		auto_hit_candidate, enemies_to_suppress = self:check_autoaim(from_pos, direction)
	end

	local spread_x, spread_y = self:_get_spread(user_unit)
	local ray_distance = self:weapon_range()
	local right = direction:cross(Vector3(0, 0, 1)):normalized()
	local up = direction:cross(right):normalized()

	local hit_rays = {}
	local overall_ray_hits = {}

	local all_enemies_hit = {}

	for i = 1, rays or 1 do
		local distance = math.pow(math.random(), 0.62)
		local angle = math.random() * 360
		local ax = math.sin(angle) * distance * spread_x * (spread_mul or 1)
		local ay = math.cos(angle) * distance * spread_y * (spread_mul or 1)

		mvector3.set(mvec_spread_direction, direction)
		mvector3.add(mvec_spread_direction, right * math.rad(ax))
		mvector3.add(mvec_spread_direction, up * math.rad(ay))
		mvector3.set(mvec_to, mvec_spread_direction)
		mvector3.multiply(mvec_to, ray_distance)
		mvector3.add(mvec_to, from_pos)

		local ray_hits, hit_enemy, enemies_hit = self:_collect_hits(from_pos, mvec_to)

		if autoaim_enabled then
			local weight = 0.1

			if auto_hit_candidate and not hit_enemy then
				local autohit_chance = 1 - math.clamp((self._autohit_current - self._autohit_data.MIN_RATIO) / (self._autohit_data.MAX_RATIO - self._autohit_data.MIN_RATIO), 0, 1)

				if autohit_mul then
					autohit_chance = autohit_chance * autohit_mul
				end

				if math.random() < autohit_chance then
					self._autohit_current = (self._autohit_current + weight) / (1 + weight)

					mvector3.set(mvec_spread_direction, auto_hit_candidate.ray)
					mvector3.set(mvec_to, mvec_spread_direction)
					mvector3.multiply(mvec_to, ray_distance)
					mvector3.add(mvec_to, from_pos)

					ray_hits, hit_enemy, enemies_hit = self:_collect_hits(from_pos, mvec_to)
				end
			end

			if hit_enemy then
				self._autohit_current = (self._autohit_current + weight) / (1 + weight)
			elseif auto_hit_candidate then
				self._autohit_current = self._autohit_current / (1 + weight)
			end
		end

		for index, hit in ipairs(ray_hits) do
			local visual = false

			if hit.unit:character_damage() then
				if single_hit_per_enemy and all_enemies_hit[hit.unit:key()] then
					visual = true
				else
					table.insert(hit_rays, hit)
				end
			end

			table.insert(overall_ray_hits, {
				hit = hit,
				visual = visual,
				first = index == 1
			})
		end

		if enemies_hit then
			for unit_key, enemy in ipairs(enemies_hit) do
				all_enemies_hit[unit_key] = enemy
			end
		end
	end

	local hit_count = 0
	local cop_kill_count = 0
	local hit_through_wall = false
	local hit_through_shield = false
	local hit_result = nil

	local shotgun_kill_data = {
		kills = 0,
		headshots = 0,
		civilian_kills = 0
	}

	local is_civ_f = CopDamage.is_civilian

	local extra_collisions = self.extra_collisions and self:extra_collisions() or {}

	local hit_results = {}
	for index, hit_info in ipairs(overall_ray_hits) do
		local hit = hit_info.hit
		
		local dmg = self:get_damage_falloff(damage, hit, user_unit)
		if dmg > 0 then
			if hit_info.visual then
				self._bullet_class:on_collision_effects(hit, self._unit, user_unit, dmg)
			else
				local hit_result = self._bullet_class:on_collision(hit, self._unit, user_unit, dmg)

				if hit_result then
					table.insert(hit_results, {
						result = hit_result,
						hit = hit,
						through_wall = hit_through_wall,
						through_shield = hit_through_shield
					})
				end

				for _, extra_collision_data in ipairs(extra_collisions) do
					if alive(hit.unit) then
						extra_collision_data.bullet_class:on_collision(
							hit,
							self._unit,
							user_unit,
							dmg * (extra_collision_data.dmg_mul or 1)
						)
					end
				end
			end
		end

		-- Reset the hit checks at the start of each ray.
		if hit_info.first then
			hit_through_wall = false
			hit_through_shield = false
		end

		if hit.unit:in_slot(managers.slot:get_mask("world_geometry")) then
			hit_through_wall = true
		elseif hit.unit:in_slot(managers.slot:get_mask("enemy_shield_check")) then
			hit_through_shield = hit_through_shield or alive(hit.unit:parent())
		end
	end

	managers.statistics:shot_fired({
		hit = false,
		weapon_unit = self._unit
	})

	local is_shotgun = self:is_category("shotgun")
	for _, hit_result_info in ipairs(hit_results) do
		local hit_result = hit_result_info.result
		local hit = hit_result_info.hit
		local through_wall = hit_result_info.through_wall
		local through_shield = hit_result_info.through_shield

		if is_shotgun then
			hit_result = managers.mutators:modify_value("ShotgunBase:_fire_raycast", hit_result)

			if hit_result and hit_result.type == "death" then
				shotgun_kill_data.kills = shotgun_kill_data.kills + 1

				if hit.body and hit.body:name() == Idstring("head") then
					shotgun_kill_data.headshots = shotgun_kill_data.headshots + 1
				end

				if hit.unit and hit.unit:base() and (hit.unit:base()._tweak_table == "civilian" or hit.unit:base()._tweak_table == "civilian_female") then
					shotgun_kill_data.civilian_kills = shotgun_kill_data.civilian_kills + 1
				end
			end
		end

		hit.damage_result = hit_result
		hit_anyone = true
		hit_count = hit_count + 1

		if hit_result.type == "death" then
			local unit_base = hit.unit:base()
			local unit_type = unit_base and unit_base._tweak_table
			local is_civilian = unit_type and is_civ_f(unit_type)

			self:_check_kill_achievements(cop_kill_count, unit_base, unit_type, is_civilian, hit_through_wall, hit_through_shield)
		end

		if not (self._ammo_data and self._ammo_data.ignore_statistic) then
			managers.statistics:shot_fired({
				skip_bullet_count = true,
				hit = true,
				weapon_unit = self._unit
			})
		end
	end

	self:_check_tango_achievements(cop_kill_count)
	if is_shotgun then
		ShotgunBase._check_one_shot_shotgun_achievements(self, shotgun_kill_data)
	end

	result.hit_enemy = hit_anyone

	if autoaim_enabled then
		self._shot_fired_stats_table.hit = hit_anyone
		self._shot_fired_stats_table.hit_count = hit_count
	end

	local furthest_hit = hit_rays[#hit_rays]
	local required_trail_distance = self:weapon_tweak_data().required_trail_distance or 600
	if (furthest_hit and furthest_hit.distance > required_trail_distance or not furthest_hit) and alive(self._obj_fire) then
		self._obj_fire:m_position(self._trail_effect_table.position)
		mvector3.set(self._trail_effect_table.normal, mvec_spread_direction)

		local trail = World:effect_manager():spawn(self._trail_effect_table)

		if furthest_hit then
			World:effect_manager():set_remaining_lifetime(trail, math.clamp((furthest_hit.distance - required_trail_distance) / 10000, 0, furthest_hit.distance))
		end
	end

	result.enemies_in_cone = enemies_to_suppress or false

	if self._suppression then
		if autoaim_enabled then
			result.enemies_in_cone = enemies_to_suppress or {}
			local all_enemies = managers.enemy:all_enemies()

			for unit_key, enemy in pairs(all_enemies_hit) do
				if all_enemies[u_key] then
					result.enemies_in_cone[u_key] = {
						error_mul = 1,
						unit = enemy
					}
				end
			end
		else
			result.enemies_in_cone = self:check_suppression(from_pos, direction, all_enemies_hit)
		end
	end

	if self._alert_events then
		result.rays = hit_rays
	end
	
	return result
end)

-- yet another fix for a weaponlib crash
local empty_ids = Idstring("")
Hooks:OverrideFunction(NewRaycastWeaponBase, "tweak_data_anim_play_redirect", function (self, anim, speed_multiplier)
	local played = false
	
	-- this sanity check in particular
	if not self._weapon_animation_redirects or not self._part_animation_redirects then
		return false
	end
	
	if self._weapon_animation_redirects[anim] then
		local anim_name = self._weapon_animation_redirects[anim]
		local ids_anim_name = Idstring(anim_name)

		local offset = self:_get_anim_start_offset(anim_name)
		local result = self._unit:play_redirect(ids_anim_name, offset)

		if result ~= empty_ids and speed_multiplier then
			self._unit:anim_state_machine():set_speed(result, speed_multiplier)
			played = true
		end
	end

	for part_id, part_redirects in pairs(self._part_animation_redirects) do
		local unit = self._parts[part_id].unit

		if unit and part_redirects[anim] then
			local anim_name = part_redirects[anim]
			local ids_anim_name = Idstring(anim_name)

			local offset = self:_get_anim_start_offset(anim_name)
			local result = unit:play_redirect(ids_anim_name, offset)

			if result ~= empty_ids and speed_multiplier then
				unit:anim_state_machine():set_speed(result, speed_multiplier)
				played = true
			end
		end
	end

	return played
end)

-- allow for crossbows to also benefit from body expertise skill. for whatever reason only bows are allowed in vanilla
Hooks:OverrideFunction(NewRaycastWeaponBase, "get_add_head_shot_mul", function (self)
	if (self:is_category("smg", "lmg", "assault_rifle", "minigun") and (self._fire_mode == ids_auto or self._fire_mode == ids_burst)) or self:is_category("bow", "crossbow", "saw") then
		return managers.player:upgrade_value("weapon", "automatic_head_shot_add", nil)
	end
	
	return nil
end)

-- force body economy skill to reset bonuses on kill after reload is done
Hooks:PreHook(NewRaycastWeaponBase, "on_reload", "Gilza_PreHook_NewRaycastWeaponBase_on_reload", function(self)
	if managers.player:has_category_upgrade("temporary", "single_body_shot_kill_reload") then
		managers.player._gilza_new_AR_should_cancel_on_kill = true
	end
end)

-- add burst fire mode as third fire mod option if it was added to weapon's tweak data
Hooks:PostHook(NewRaycastWeaponBase, "init", "Gilza_post_NewRaycastWeaponBase_init", function(self, unit)
	local wtd = self:weapon_tweak_data()
	if wtd.HAS_BURST_AS_THIRD then
		self._burst_count = wtd.BURST_COUNT or 3
		local fire_mode_data = wtd.fire_mode_data or {}
		local toggable_fire_modes = fire_mode_data.toggable
		if self._toggable_fire_modes and toggable_fire_modes then
			if not table.contains(self._toggable_fire_modes,ids_burst) then
				table.insert(self._toggable_fire_modes,ids_burst)
			end
		end
	end
end)

-- if weapon has a burst mode, allow to switch to it. single->burst->auto cycle
local gilza_orig_toggle_firemode = Hooks:GetFunction(NewRaycastWeaponBase,"toggle_firemode")
Hooks:OverrideFunction(NewRaycastWeaponBase, "toggle_firemode", function(self, skip_post_event, ...)
	local wtd = self:weapon_tweak_data()
	if wtd and wtd.HAS_BURST_AS_THIRD then
		local can_toggle = not self._locked_fire_mode and self:can_toggle_firemode()

		if can_toggle then
			if self._toggable_fire_modes then
				local cur_fire_mode = table.index_of(self._toggable_fire_modes, self._fire_mode)

				if cur_fire_mode > 0 then
					cur_fire_mode = cur_fire_mode % #self._toggable_fire_modes + 1
					self._fire_mode = self._toggable_fire_modes[cur_fire_mode]

					if not skip_post_event then
						self._sound_fire:post_event(cur_fire_mode % 2 == 0 and "wp_auto_switch_on" or "wp_auto_switch_off")
					end

					local fire_mode_data = self._fire_mode_data[self._fire_mode:key()]
					local fire_effect = fire_mode_data and (self._silencer and fire_mode_data.muzzleflash_silenced or fire_mode_data.muzzleflash)

					self:change_fire_effect(fire_effect)

					local trail_effect = fire_mode_data and fire_mode_data.trail_effect

					self:change_trail_effect(trail_effect)
					self:call_on_digital_gui("set_firemode", self:fire_mode())
					self:update_firemode_gui_ammo()

					return true
				end

				return false
			end
			
			if self._fire_mode == ids_single then
				self._fire_mode = ids_burst
				if not skip_post_event then
					self._sound_fire:post_event("wp_auto_switch_on")
				end
			elseif self._fire_mode == ids_burst then
				self._fire_mode = ids_auto
				if not skip_post_event then
					self._sound_fire:post_event("wp_auto_switch_on")
				end
			else
				self._fire_mode = ids_single
				if not skip_post_event then
					self._sound_fire:post_event("wp_auto_switch_off")
				end
			end

			return true
		else
			return false
		end
	else
		return gilza_orig_toggle_firemode(self,skip_post_event,...)
	end
end)

Hooks:PreHook(NewRaycastWeaponBase, "fire", "Gilza_pre_NewRaycastWeaponBase_fire", function(self,...)
	-- fix for a crash from npcs or akimbo weapons with burst firemode
	if self._fire_mode == ids_burst then
		self._bullets_fired = self._bullets_fired or 0
	end
end)

-- use weapon's burst fire rate, to determine ROF during the burst
Hooks:OverrideFunction(NewRaycastWeaponBase,"weapon_fire_rate",function(self)
	if self._alt_fire_active and self._alt_fire_data and self._alt_fire_data.fire_rate then
		return self._alt_fire_data.fire_rate
	elseif self._fire_mode == ids_burst then
		return self:weapon_tweak_data().burst.fire_rate / self:fire_rate_multiplier() -- dont forget ROF skills
	end

	return NewRaycastWeaponBase.super.weapon_fire_rate(self)
end)

-- trigger happy stuff
Hooks:OverrideFunction(NewRaycastWeaponBase,"fire_rate_multiplier",function(self)
	
	local le_pistole = false
	for _, category in ipairs(self:categories()) do
		if category == "pistol" then
			le_pistole = true
			break
		end
	end
	
	-- if we have trigger happy, cache latest ROF. ROF itself depends on TH status and is re-calculated in blackmarket manager
	if le_pistole and managers.player:has_category_upgrade("pistol", "stacking_hit_damage_multiplier") then
		self._gilza_cahed_rof_state = self._gilza_cahed_rof_state or {skill_status = false, rof = self._fire_rate_multiplier}
		local TH_status = managers.player._coroutine_mgr:is_running("trigger_happy") and true or false
		if self._gilza_cahed_rof_state.skill_status ~= TH_status then
			self._gilza_cahed_rof_state.skill_status = TH_status
			local user_unit = self._setup and self._setup.user_unit
			local current_state = alive(user_unit) and user_unit:movement() and user_unit:movement()._current_state
			self._gilza_cahed_rof_state.rof = managers.blackmarket:fire_rate_multiplier(self._name_id, self:categories(), self._silencer, nil, current_state, self._blueprint)
			if self._ammo_data.fire_rate_multiplier then
				self._gilza_cahed_rof_state.rof = self._gilza_cahed_rof_state.rof + self._ammo_data.fire_rate_multiplier
			end
		end
		return self._gilza_cahed_rof_state.rof
	else
		return self._fire_rate_multiplier -- vanilla always returns this
	end
end)

-- fix for some custom weapons' underbarrel launchers animations not properly playing, by adding a sanity check that was removed in weaponLib in update 1.7.0 becase it was quote "unnecessary"
Hooks:OverrideFunction(NewRaycastWeaponBase,"reload_name_id",function(self)
	local initial_td = self:weapon_tweak_data()
	if initial_td.animations and initial_td.animations.reload_name_id then
		return initial_td.animations.reload_name_id
	end

	local second_td = self:weapon_tweak_data(self._name_id)
	if second_td.animations and second_td.animations.reload_name_id then
		return second_td.animations.reload_name_id -- thanks
	end

	return self._name_id
end)

-- weaponlib fix #2451 - this time a reload animation issue with the rotating mag shotgun added with the "under the hammer" auction heist DLC
Hooks:OverrideFunction(NewRaycastWeaponBase,"tweak_data_anim_play",function(self, anim, speed_multiplier)
	local orig_anim = anim
	local unit_anim = self:_get_tweak_data_weapon_animation(orig_anim)

	local played = self:tweak_data_anim_play_redirect(unit_anim, speed_multiplier)

	local effect_manager = World:effect_manager()

	if self._active_animation_effects[anim] then
		for _, effect in ipairs(self._active_animation_effects[anim]) do
			World:effect_manager():kill(effect)
		end
	end

	self._active_animation_effects[anim] = {}
	local data = tweak_data.weapon.factory[self._factory_id]

	if data.animations and data.animations[unit_anim] then
		-- this part in particular is now different
		local animation_data = data.animations[unit_anim]
		local anim_name = type(animation_data) == "table" and animation_data.anim or animation_data
		if type(anim_name) == "string" then
			local ids_anim_name = Idstring(anim_name)
			local length = self._unit:anim_length(ids_anim_name)
			speed_multiplier = speed_multiplier or 1

			self._unit:anim_stop(ids_anim_name)
			
			local offset = self:_get_anim_start_offset(animation_data)
			if offset then
				self._unit:anim_set_time(ids_anim_name, offset)
			end
			
			length = self:_get_anim_legth_modifier(animation_data, length)
			
			self._unit:anim_play_to(ids_anim_name, length, speed_multiplier)

			played = true
		end
	end

	if data.animation_effects and data.animation_effects[unit_anim] then
		local effect_table = data.animation_effects[unit_anim]

		if effect_table then
			effect_table = clone(effect_table)
			effect_table.parent = effect_table.parent and self._unit:get_object(effect_table.parent)
			local effect = effect_manager:spawn(effect_table)

			table.insert(self._active_animation_effects[anim], effect)
		end
	end

	for part_id, data in pairs(self._parts) do
		if data.unit and data.animations and data.animations[unit_anim] then
			local animation_data = data.animations[unit_anim] -- same here
			local anim_name = type(animation_data) == "table" and animation_data.anim or animation_data
			if type(anim_name) == "string" then
				local ids_anim_name = Idstring(anim_name)
				local length = data.unit:anim_length(ids_anim_name)
				speed_multiplier = speed_multiplier or 1

				data.unit:anim_stop(ids_anim_name)

				local offset = self:_get_anim_start_offset(animation_data)
				if offset then
					data.unit:anim_set_time(ids_anim_name, offset)
				end
				
				length = self:_get_anim_legth_modifier(animation_data, length)
				
				data.unit:anim_play_to(ids_anim_name, length, speed_multiplier)

				played = true
			end
		end

		if data.unit and data.animation_effects and data.animation_effects[unit_anim] then
			local effect_table = data.animation_effects[unit_anim]

			if effect_table then
				effect_table = clone(effect_table)
				effect_table.parent = effect_table.parent and data.unit:get_object(effect_table.parent)
				local effect = effect_manager:spawn(effect_table)

				table.insert(self._active_animation_effects[anim], effect)
			end
		end
	end

	self:set_reload_objects_visible(true, anim)
	NewRaycastWeaponBase.super.tweak_data_anim_play(self, orig_anim, speed_multiplier)

	return played
end)

-- adjustable zoom levels skill
local gilza_og_NewRaycastWeaponBase_zoom = NewRaycastWeaponBase.zoom
Hooks:OverrideFunction(NewRaycastWeaponBase,"zoom",function(self)
	
	if managers.player:has_category_upgrade("player", "adjustable_zoom_level") then
	
		local stats_table = tweak_data.weapon.stats.zoom
		local second_sight = self:get_active_second_sight()
		local selection_index = tweak_data.weapon[self._name_id].use_data.selection_index or nil

		if second_sight then
			local zoom_stats = tweak_data.weapon.factory.parts[second_sight.part_id].stats.gadget_zoom

			if not zoom_stats then
				local tweak_stats = tweak_data.weapon.factory.parts[second_sight.part_id].stats

				zoom_stats = math.min(NewRaycastWeaponBase.super.zoom(self) + tweak_stats.gadget_zoom_add, #stats_table)
			end
			
			zoom_stats = zoom_stats + (Gilza.zoomleveloffset[selection_index] or 0)
			zoom_stats = math.clamp(zoom_stats, 1, #stats_table)
			
			local fov = stats_table[zoom_stats]

			return fov
		end

		if self:is_second_sight_on() and self._second_sight_data then
			local gadget_zoom_stats = tweak_data.weapon.factory.parts[self._second_sight_data.part_id].stats.gadget_zoom

			if not gadget_zoom_stats then
				local tweak_stats = tweak_data.weapon.factory.parts[self._second_sight_data.part_id].stats

				gadget_zoom_stats = math.min(NewRaycastWeaponBase.super.zoom(self) + tweak_stats.gadget_zoom_add, #stats_table)
			end
			
			gadget_zoom_stats = gadget_zoom_stats + (Gilza.zoomleveloffset[selection_index] or 0)
			gadget_zoom_stats = math.clamp(gadget_zoom_stats, 1, #stats_table)

			local fov = stats_table[gadget_zoom_stats]

			return fov
		end
		
		local default_fov = NewRaycastWeaponBase.super.zoom(self)
		local zoom = -1
		for level, fov in ipairs(stats_table) do
			if fov == default_fov then
				zoom = level
				break
			end
		end
		
		if zoom >= 1 then
			zoom = zoom + (Gilza.zoomleveloffset[selection_index] or 0)
			zoom = math.clamp(zoom, 1, #stats_table)
			return stats_table[zoom]
		else
			return default_fov
		end
		
	else
		
		return gilza_og_NewRaycastWeaponBase_zoom(self)
		
	end
	
end)

-- new overkill aced
Hooks:OverrideFunction(NewRaycastWeaponBase,"enter_steelsight_speed_multiplier",function(self)
	local multiplier = 1
	local categories = self:categories()
	
	local is_shotgun = false
	for _, category in ipairs(categories) do
		multiplier = multiplier + (1 - managers.player:upgrade_value(category, "enter_steelsight_speed_multiplier", 1))
		if category == "shotgun" then
			is_shotgun = true
		end
	end
	
	-- here
	if not is_shotgun and managers.player:has_category_upgrade("temporary", "overkill_damage_multiplier") and managers.player:temporary_upgrade_value("temporary", "overkill_damage_multiplier", 1) > 1 and managers.player:has_category_upgrade("player", "overkill_all_weapons") then
		multiplier = multiplier + (1 - managers.player:upgrade_value("shotgun", "enter_steelsight_speed_multiplier", 1))
	end

	multiplier = multiplier + (1 - managers.player:temporary_upgrade_value("temporary", "combat_medic_enter_steelsight_speed_multiplier", 1))
	multiplier = multiplier + (1 - managers.player:upgrade_value(self._name_id, "enter_steelsight_speed_multiplier", 1))
	multiplier = multiplier + (1 - managers.player:upgrade_value("weapon", "enter_steelsight_speed_multiplier", 1))

	if self._silencer then
		multiplier = multiplier + (1 - managers.player:upgrade_value("weapon", "silencer_enter_steelsight_speed_multiplier", 1))

		for _, category in ipairs(categories) do
			multiplier = multiplier + (1 - managers.player:upgrade_value(category, "silencer_enter_steelsight_speed_multiplier", 1))
		end
	end

	return self:_convert_add_to_mul(multiplier)
end)

-- local gilza_og_NewRaycastWeaponBase_toggle_second_sight = NewRaycastWeaponBase.toggle_second_sight
-- Hooks:OverrideFunction(NewRaycastWeaponBase,"toggle_second_sight",function(self, current_state)
	
	-- local res = gilza_og_NewRaycastWeaponBase_toggle_second_sight(self, current_state)
	
	-- -- reset bipod zoom FOV
	-- if res and managers.player:player_unit():movement()._current_state_name == "bipod" then
		-- local stances = tweak_data.player.stances[self:get_stance_id() or nil] or tweak_data.player.stances.default
		-- local head_duration = tweak_data.player.TRANSITION_DURATION
		-- local head_duration_multiplier = 0
		-- local duration = head_duration + (self:transition_duration() or 0)
		-- local duration_multiplier = current_state.in_steelsight and 1 / self:enter_steelsight_speed_multiplier() or 1
		-- local new_fov = current_state:get_zoom_fov(stances.standard,true) + 0
		-- if (not current_state._setting_hold_to_steelsight and current_state._ads_zoom.is_scope_fov_active) or (current_state._setting_hold_to_steelsight and not current_state._steelsight_wanted) then
			-- new_fov = current_state:get_zoom_fov(stances.steelsight) + 0
		-- end
		-- current_state._ads_zoom.wanted_fov = new_fov
		-- current_state._ads_zoom.requested_sight_change = true
		-- current_state._camera_unit:base():clbk_stance_entered(nil, nil, nil, new_fov, nil, nil, duration_multiplier, duration, head_duration_multiplier, head_duration)
		-- managers.menu:set_mouse_sensitivity(false)
	-- end
	
	-- return res
	
-- end)