-- adds weapon stat adjustments from new melee skills to blackmarket GUI.
Hooks:OverrideFunction(BlackMarketGui, "_get_melee_weapon_stats", function (self, name)
	local base_stats = {}
	local mods_stats = {}
	local skill_stats = {}
	local stats_data = managers.blackmarket:get_melee_weapon_stats(name)
	local multiple_of = {}
	local has_non_special = managers.player:has_category_upgrade("player", "non_special_melee_multiplier")
	local has_special = managers.player:has_category_upgrade("player", "melee_damage_multiplier")
	local non_special = managers.player:upgrade_value("player", "non_special_melee_multiplier", 1) - 1
	local special = managers.player:upgrade_value("player", "melee_damage_multiplier", 1) - 1

	for i, stat in ipairs(self._mweapon_stats_shown) do
		local skip_rounding = stat.num_decimals
		base_stats[stat.name] = {
			value = 0,
			max_value = 0,
			min_value = 0
		}
		mods_stats[stat.name] = {
			value = 0,
			max_value = 0,
			min_value = 0
		}
		skill_stats[stat.name] = {
			value = 0,
			max_value = 0,
			min_value = 0
		}

		if stat.name == "damage" then
			local base_min = stats_data.min_damage * tweak_data.gui.stats_present_multiplier
			local base_max = stats_data.max_damage * tweak_data.gui.stats_present_multiplier
			local dmg_mul = managers.player:upgrade_value("player", "melee_" .. tostring(tweak_data.blackmarket.melee_weapons[name].stats.weapon_type) .. "_damage_multiplier", 1)
			local newzerkmul = 1 + managers.player:upgrade_value("player", "melee_damage_newzerk_addin", 0)
			local skill_mul = newzerkmul * dmg_mul * ((has_non_special and has_special and math.max(non_special, special) or 0) + 1) - 1
			local skill_min = skill_mul
			local skill_max = skill_mul
			base_stats[stat.name] = {
				min_value = base_min,
				max_value = base_max,
				value = (base_min + base_max) / 2
			}
			skill_stats[stat.name] = {
				min_value = skill_min,
				max_value = skill_max,
				value = (skill_min + skill_max) / 2,
				skill_in_effect = skill_min > 0 or skill_max > 0
			}
		elseif stat.name == "damage_effect" then
			local base_min = stats_data.min_damage_effect
			local base_max = stats_data.max_damage_effect
			base_stats[stat.name] = {
				min_value = base_min,
				max_value = base_max,
				value = (base_min + base_max) / 2
			}
			local dmg_mul = managers.player:upgrade_value("player", "melee_" .. tostring(tweak_data.blackmarket.melee_weapons[name].stats.weapon_type) .. "_damage_multiplier", 1) - 1
			local gst_skill = managers.player:upgrade_value("player", "melee_knockdown_mul", 1) - 1
			local skill_mul = (1 + dmg_mul) * (1 + gst_skill) - 1
			local skill_min = skill_mul
			local skill_max = skill_mul
			skill_stats[stat.name] = {
				skill_min = skill_min,
				skill_max = skill_max,
				min_value = skill_min,
				max_value = skill_max,
				value = (skill_min + skill_max) / 2,
				skill_in_effect = skill_min > 0 or skill_max > 0
			}
		elseif stat.name == "charge_time" then
			local base = stats_data.charge_time
			local chargespeedmul = managers.player:upgrade_value("player", "melee_faster_charge", 0)
			base_stats[stat.name] = {
				value = base,
				min_value = base,
				max_value = base
			}
			skill_stats[stat.name] = {
				value = chargespeedmul * -1,
				min_value = chargespeedmul * -1,
				max_value = chargespeedmul * -1,
				skill_in_effect = chargespeedmul > 0
			}
		elseif stat.name == "range" then
			local base_min = stats_data.range
			local base_max = stats_data.range
			base_stats[stat.name] = {
				min_value = base_min,
				max_value = base_max,
				value = (base_min + base_max) / 2
			}
		elseif stat.name == "concealment" then
			local base = managers.blackmarket:_calculate_melee_weapon_concealment(name)
			local skill = managers.blackmarket:concealment_modifier("melee_weapons")
			base_stats[stat.name] = {
				min_value = base,
				max_value = base,
				value = base
			}
			skill_stats[stat.name] = {
				min_value = skill,
				max_value = skill,
				value = skill,
				skill_in_effect = skill > 0
			}
		end

		if stat.multiple_of then
			table.insert(multiple_of, {
				stat.name,
				stat.multiple_of
			})
		end

		base_stats[stat.name].real_value = base_stats[stat.name].value
		mods_stats[stat.name].real_value = mods_stats[stat.name].value
		skill_stats[stat.name].real_value = skill_stats[stat.name].value
		base_stats[stat.name].real_min_value = base_stats[stat.name].min_value
		mods_stats[stat.name].real_min_value = mods_stats[stat.name].min_value
		skill_stats[stat.name].real_min_value = skill_stats[stat.name].min_value
		base_stats[stat.name].real_max_value = base_stats[stat.name].max_value
		mods_stats[stat.name].real_max_value = mods_stats[stat.name].max_value
		skill_stats[stat.name].real_max_value = skill_stats[stat.name].max_value
	end

	for i, data in ipairs(multiple_of) do
		local multiplier = data[1]
		local stat = data[2]
		base_stats[multiplier].min_value = base_stats[stat].real_min_value * base_stats[multiplier].real_min_value
		base_stats[multiplier].max_value = base_stats[stat].real_max_value * base_stats[multiplier].real_max_value
		base_stats[multiplier].value = (base_stats[multiplier].min_value + base_stats[multiplier].max_value) / 2
	end

	for i, stat in ipairs(self._mweapon_stats_shown) do
		if not stat.index then
			if skill_stats[stat.name].value and base_stats[stat.name].value then
				skill_stats[stat.name].value = base_stats[stat.name].value * skill_stats[stat.name].value
				base_stats[stat.name].value = base_stats[stat.name].value
			end

			if skill_stats[stat.name].min_value and base_stats[stat.name].min_value then
				skill_stats[stat.name].min_value = base_stats[stat.name].min_value * skill_stats[stat.name].min_value
				base_stats[stat.name].min_value = base_stats[stat.name].min_value
			end

			if skill_stats[stat.name].max_value and base_stats[stat.name].max_value then
				skill_stats[stat.name].max_value = base_stats[stat.name].max_value * skill_stats[stat.name].max_value
				base_stats[stat.name].max_value = base_stats[stat.name].max_value
			end
		end
	end

	return base_stats, mods_stats, skill_stats
end)

-- update armor description texts
Hooks:PostHook(BlackMarketGui, "update_info_text", "Gilza_BlackMarketGui_update_info_text_post", function(self)
	local slot_data = self._slot_data
	local tab_data = self._tabs[self._selected]._data
	local identifier = tab_data.identifier
	
	if identifier == self.identifiers.armor then
		
		local upgrade_level = tweak_data.blackmarket.armors[slot_data.name].upgrade_level
		
		-- new ex-pres
		if managers.player:has_category_upgrade("player", "armor_health_store_amount") then
			local amount = managers.player:body_armor_value("skill_max_health_store", upgrade_level, 1)
			local multiplier = managers.player:upgrade_value("player", "armor_max_health_store_multiplier", 1)
			local recovery_bonus = managers.player:body_armor_value("skill_store_armor_recovery_bonus_timer", upgrade_level, 1)
			local new_info_str = managers.localization:text("bm_menu_armor_max_health_store", {
				amount = (amount * multiplier * tweak_data.gui.stats_present_multiplier),
				amount_2 = recovery_bonus
			})
			self._info_texts[2]:set_text(tostring(new_info_str))
		end
		
		-- new anarchist
		if managers.player:has_category_upgrade("player", "armor_grinding") then
			local new_info_str = managers.localization:text("bm_menu_anarchist_armor_desc", {
				amount_1 = tweak_data.upgrades.values.player.armor_grinding[1][upgrade_level][1] * 10,
				amount_2 = tweak_data.upgrades.values.player.armor_grinding[1][upgrade_level][2],
				amount_3 = tweak_data.upgrades.values.player.damage_to_armor[1][upgrade_level][1] * 10,
				amount_4 = tweak_data.upgrades.values.player.damage_to_armor[1][upgrade_level][2],
			})
			if slot_data.unlocked then
				self._info_texts[2]:set_text(tostring(new_info_str))
			end
		end
		
		-- new sicario
		if managers.player:has_category_upgrade("player", "dodge_shot_gain_gilza") then
			local new_info_str = managers.localization:text("bm_menu_sicario_armor_CD_desc", {amount_1 = tweak_data.upgrades.values.player.new_armor_based_sicario_cd[upgrade_level]})
			if slot_data.unlocked then
				self._info_texts[2]:set_text(tostring(new_info_str))
			end
		end
		
		-- add armor-based ammo pickup info
		if managers.player:has_category_upgrade("player", "add_armor_ammo_pickup_stat_skill") then
			local amount = managers.player:body_armor_value("skill_ammo_mul", upgrade_level, 1)
			local new_desc = managers.localization:text("bm_menu_armor_pickup_desc", {amount = (amount * 100).."%"})
			new_desc = new_desc.."\n"..self._info_texts[2]:text().."\n\n\n\n"
			if slot_data.unlocked then -- prevent ICTV's skill requirement text from overlapping with new description if we dont have it unlocked
				self._info_texts[2]:set_text(tostring(new_desc))
				
				-- gui activation, positioning and scaling
				local info_text = self._info_texts[2]
				local _, _, _, th = info_text:text_rect()
				info_text:set_h(th)
				info_text:set_w(self._info_texts_panel:w())
				info_text:set_font_size(tweak_data.menu.pd2_small_font_size)
				if slot_data.comparision_data and alive(self._stats_text_modslist) then
					info_text:set_world_y(self._stats_text_modslist:world_top())
				end
				
				local scale = 1
				local attempts = 5
				local max_h = self._info_texts_panel:h() - info_text:top()

				if info_text:h() ~= 0 and max_h > 0 and max_h < info_text:h() then
					local font_size = info_text:font_size()
					local wanted_h = max_h

					while info_text:h() ~= 0 and not math.within(math.ceil(info_text:h()), wanted_h - 10, wanted_h) and attempts > 0 do
						scale = wanted_h / info_text:h()
						font_size = math.clamp(font_size * scale, 0, tweak_data.menu.pd2_small_font_size)
						info_text:set_font_size(font_size)
						_, _, _, th = info_text:text_rect()
						info_text:set_h(th)
						attempts = attempts - 1
					end

					if info_text:h() ~= 0 and info_text:h() > self._info_texts_panel:h() - info_text:top() then
						log("[Gilza - BlackMarketGui] Info text dynamic font sizer failed")
						scale = (self._info_texts_panel:h() - info_text:top()) / info_text:h()
						info_text:set_font_size(font_size * scale)
						_, _, _, th = info_text:text_rect()
						info_text:set_h(th)
					end
				end
				
			end
		end
		
	end
	
	-- make scope names always put zoom string in front
	if identifier == self.identifiers.weapon_mod then
		local part_id = slot_data.name
		local part_data = part_id and tweak_data.weapon.factory.parts[part_id]
		local current_zoom = slot_data.comparision_data and slot_data.comparision_data.zoom or 1
		local zoom_stat = part_data and part_data.stats and part_data.stats.zoom
		local gadget_zoom_stat = part_data and part_data.stats and part_data.stats.gadget_zoom
		local gadget_zoom_add_stat = part_data and part_data.stats and part_data.stats.gadget_zoom_add
		local zoom_magnification

		if zoom_stat then
			zoom_magnification = 1 + zoom_stat
		elseif gadget_zoom_stat then
			zoom_magnification = gadget_zoom_stat
		elseif gadget_zoom_add_stat then
			zoom_magnification = current_zoom + gadget_zoom_add_stat
		end
		
		if zoom_magnification and self._info_texts[1].text then
			local optic_string_split = string.split(self._info_texts[1]:text(), "  ")
			if optic_string_split and #optic_string_split >= 2 then
				local optic_name = string.sub(optic_string_split[1], 1, -1)
				local start_idx, end_idx = string.find(optic_name, "x[^x]-/") -- find additional zoom string, used in vanilla's "Tuunbaq" scope
				if start_idx and end_idx then
					optic_name = string.sub(optic_name, 1, start_idx - 1)
				end
				if #optic_string_split > 2 then -- if optic has more than 1 double space split, include them
					for i=2,#optic_string_split-1 do
						optic_name = optic_name.." "..optic_string_split[i]
					end
				else
					if start_idx and end_idx then -- add the additional zoom string
						optic_string_split[2] = string.sub(optic_string_split[1], start_idx, end_idx)..optic_string_split[2]
					end
				end
				local new_str = "("..optic_string_split[#optic_string_split]..") "..optic_name
				self._info_texts[1]:set_text(new_str)
			end
		end
	end
end)

-- weapon sorting based on damage value
Hooks:PreHook(BlackMarketGui, "populate_buy_weapon", "Gilza_BlackMarketGui_populate_buy_weapon_pre", function(self, data)
	
	-- 1 disable, 2 descend, 3 ascend
	local order_preference = Gilza.settings.blackmarket_weapon_sorting or 1
	
	if order_preference > 1 and data.name ~= "wpn_special" then
		local default_data_clone = deep_clone(data.on_create_data)
		local new_data = {}
		for i=1, #data.on_create_data do
			local wpn_id = data.on_create_data[i].weapon_id
			local dmg = 0
			if tweak_data.weapon[wpn_id] then
				dmg = tweak_data.weapon[wpn_id].stats.damage
			end
			new_data[dmg] = new_data[dmg] or {}
			table.insert(new_data[dmg], wpn_id)
		end
		
		local new_new_data = {}
		local import_order = 1
		local function sort_weapon_order()
			local positions = 0
			for ___, ____ in pairs(new_data) do
				positions = positions + 1
			end
			
			if order_preference == 2 then
				for i = 1, positions do
					local highest_dmg = 0
					for dmg_type, weapons in pairs(new_data) do
						if highest_dmg < dmg_type then
							highest_dmg = dmg_type
						end
					end
					new_new_data[import_order] = deep_clone(new_data[highest_dmg])
					import_order = import_order + 1
					new_data[highest_dmg] = nil
				end
			elseif order_preference == 3 then
				for i = 1, positions do
					local lowest_dmg = 999999
					for dmg_type, weapons in pairs(new_data) do
						if lowest_dmg > dmg_type then
							lowest_dmg = dmg_type
						end
					end
					new_new_data[import_order] = deep_clone(new_data[lowest_dmg])
					import_order = import_order + 1
					new_data[lowest_dmg] = nil
				end
			end
		end
		sort_weapon_order()
		
		local table_fill_id = 1
		for order, weapons in ipairs(new_new_data) do
			for _, weapon in pairs(weapons) do
				local orig_item_spot = 0
				for i=1, #default_data_clone do
					if default_data_clone[i].weapon_id == weapon then
						orig_item_spot = i
					end
				end
				if orig_item_spot ~= 0 then
					data.on_create_data[table_fill_id] = deep_clone(default_data_clone[orig_item_spot])
					table_fill_id = table_fill_id + 1
				end
			end
		end
	end
	
end)