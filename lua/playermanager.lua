-- made dmg resistance additive instead of multiplicative. to avoid god mode, max dmg resist is capped
Hooks:OverrideFunction(PlayerManager, "damage_reduction_skill_multiplier", function (self, damage_type)
	
	local multiplier = 1
	local highest_singular_source = 0
	
	local function reduce_mul_by(reduction)
		multiplier = multiplier - reduction
		if reduction > highest_singular_source then
			highest_singular_source = reduction
		end
	end
	
	reduce_mul_by(1 - self:temporary_upgrade_value("temporary", "dmg_dampener_outnumbered", 1))
	reduce_mul_by(1 - self:temporary_upgrade_value("temporary", "dmg_dampener_outnumbered_strong", 1))
	reduce_mul_by(1 - self:temporary_upgrade_value("temporary", "dmg_dampener_close_contact", 1))
	reduce_mul_by(1 - self:temporary_upgrade_value("temporary", "revived_damage_resist", 1))
	reduce_mul_by(1 - self:upgrade_value("player", "damage_dampener", 1))
	reduce_mul_by(1 - self:upgrade_value("player", "health_damage_reduction", 1))
	reduce_mul_by(1 - self:temporary_upgrade_value("temporary", "first_aid_damage_reduction", 1))
	reduce_mul_by(1 - self:temporary_upgrade_value("temporary", "revive_damage_reduction", 1))
	reduce_mul_by(1 - self:get_hostage_bonus_multiplier("damage_dampener"))
	reduce_mul_by(1 - self._properties:get_property("revive_damage_reduction", 1))
	reduce_mul_by(1 - self._temporary_properties:get_property("revived_damage_reduction", 1))
	
	-- 2 slow and steady buffs
	if managers.network:session():local_peer():unit():movement()._current_state._moving == false or managers.player:current_state() == "bipod" then
		reduce_mul_by(1 - managers.player:upgrade_value("player", "not_moving_damage_reduction_bonus", 1))
	end
	if managers.player:current_state() == "bipod" then
		reduce_mul_by(1 - managers.player:upgrade_value("player", "not_moving_damage_reduction_bonus_bipoded", 1))
	end
	
	-- new technician skill
	if self:Gilza_is_close_to_sentry_gun() then
		reduce_mul_by(1 - managers.player:upgrade_value("player", "sentry_proximity_damage_resist", 1))
	end
	
	if damage_type == "bullet" then
		
		-- yakuza behind
		if managers.player:has_category_upgrade("player", "yakuza_behind_player_resist") and self._last_damage_taken_direction and self._last_damage_taken_direction ~= 69 then
			if self._last_damage_taken_direction < 0 then
				local yakuza_bhind_resist = 1
				if Global.game_settings and Global.game_settings.difficulty and Global.game_settings.difficulty == "sm_wish" then
					yakuza_bhind_resist = yakuza_bhind_resist * 2
				end
				reduce_mul_by(1 - self:upgrade_value("player", "yakuza_behind_player_resist", 1) * yakuza_bhind_resist)
			end
			self._last_damage_taken_direction = 69
		end
		
		-- brawler's melee hold dr
		if managers.player:has_category_upgrade("player", "damage_resist_brawler") then
			if managers.player:player_unit():character_damage():get_real_armor() > 0 and self:get_current_state():_is_meleeing() then
				reduce_mul_by(1 - managers.player:upgrade_value("player", "damage_resist_brawler", 1))
			end
		end
		
		-- brawler teammate based dr
		if managers.player:has_category_upgrade("player", "damage_resist_teammates_brawler") then
			if ( managers.player:player_unit():character_damage():_max_health() / managers.player:player_unit():character_damage():get_real_health() ) >= 2 and managers.player:player_unit():character_damage():get_real_armor() > 0 then
				if self._gilza_brawler_teammates_nearby and self._gilza_brawler_teammates_nearby >= 1 then
					local skill = managers.player:upgrade_value("player", "damage_resist_teammates_brawler")
					local brawler_resist = 1
					if skill and type(skill) ~= "number" then
						brawler_resist = skill.resist
					end
					brawler_resist = 1 - brawler_resist
					
					if Global.game_settings and Global.game_settings.difficulty and Global.game_settings.difficulty == "sm_wish" then
						brawler_resist = brawler_resist * 2
					end
					
					brawler_resist = brawler_resist * self._gilza_brawler_teammates_nearby
					
					if brawler_resist > 0 then
						reduce_mul_by(brawler_resist)
					end
				end
			end
		end
	end

	local dmg_red_mul = self:team_upgrade_value("damage_dampener", "team_damage_reduction", 1)
	if self:has_category_upgrade("player", "passive_damage_reduction") then
		local health_ratio = self:player_unit():character_damage():health_ratio()
		local min_ratio = self:upgrade_value("player", "passive_damage_reduction")

		if health_ratio < min_ratio then
			dmg_red_mul = dmg_red_mul - (1 - dmg_red_mul)
		end
	end
	
	reduce_mul_by(1 - dmg_red_mul)

	if damage_type == "melee" then
		reduce_mul_by(1 - managers.player:upgrade_value("player", "melee_damage_dampener", 1))
	end

	local current_state = self:get_current_state()

	if current_state and current_state:_interacting() then
		reduce_mul_by(1 - managers.player:upgrade_value("player", "interacting_damage_multiplier", 1))
	end
	
	local max_resist = 0.4
	if Global.game_settings and Global.game_settings.difficulty and Global.game_settings.difficulty == "sm_wish" then
		max_resist = 0.25
	end
	
	-- if a single upgrade is higher than max allowed DR, allow it to be used as new ceiling (should only really affect the painkillers aced effect, and not much else)
	if (1-highest_singular_source) <= max_resist then
		return 1-highest_singular_source
	else
		return math.round(math.clamp(multiplier, max_resist, 1) * 1000) / 1000 -- no idea why math.clamp has floating point errors, but it does.
	end
	
end)

-- new speed bonuses
local gilza_orig_pm_movement_speed_multiplier = Hooks:GetFunction(PlayerManager, "movement_speed_multiplier")
Hooks:OverrideFunction(PlayerManager, "movement_speed_multiplier", function (self, speed_state, bonus_multiplier, upgrade_level, health_ratio)
	
	local multiplier = gilza_orig_pm_movement_speed_multiplier(self, speed_state, bonus_multiplier, upgrade_level, health_ratio)
	
	-- swan song speed adjustments
	if managers.player:has_activate_temporary_upgrade("temporary", "berserker_damage_multiplier") then
		
		local grpai = managers.groupai:state()
		local disabled_allies = 0
		
		for u_key, u_data in pairs(grpai._player_criminals) do
			if u_data.status == "disabled" then
				disabled_allies = disabled_allies + 1
				break
			end
		end
		
		if disabled_allies == 0 then
			for u_key, u_data in pairs(grpai._ai_criminals) do
				if u_data.status == "disabled" then
					disabled_allies = disabled_allies + 1
					break
				end
			end
		end
		
		-- revert vanilla penalty
		if disabled_allies > 0 then
			multiplier = multiplier / (tweak_data.upgrades.berserker_movement_speed_multiplier or 1)
		end
		
	end
	
	-- fearmonger
	local panic_speed_multiplier = managers.player:temporary_upgrade_value("temporary", "speed_boost_on_panic_kill", 0)
	multiplier = multiplier + panic_speed_multiplier
	
	-- armor percentage based junkie bonus
	if self:has_category_upgrade("player", "speed_junkie_armor_berserk") then
		local skill_max_value = managers.player:upgrade_value("player", "speed_junkie_armor_berserk", 0)
		local max_armor = managers.player.local_player and alive(managers.player:local_player()) and managers.player:local_player().character_damage and managers.player:local_player():character_damage():_max_armor()
		local cur_armor = managers.player.local_player and alive(managers.player:local_player()) and managers.player:local_player().character_damage and managers.player:local_player():character_damage():get_real_armor()
		if max_armor and cur_armor then
			local addin = skill_max_value - (skill_max_value * (cur_armor / max_armor))
			multiplier = multiplier + addin
		end
	end
	
	-- pistol wielding skill
	if self:has_category_upgrade("player", "pistol_eqipped_move_speed_bonus") and self:player_unit() and alive(self:player_unit()) then
		local active_at_all_times = self:has_category_upgrade("player", "pistol_eqipped_or_holstered_move_speed_bonus")
		local pistol_eqipped = false
		local pistol_eqipped_now = false
		for i, weapon in pairs(self:player_unit():inventory():available_selections()) do
			if weapon.unit:base():is_category("pistol") then
				pistol_eqipped = true
				if self:equipped_weapon_unit() == weapon.unit then
					pistol_eqipped_now = true
				end
			end
		end
		if (active_at_all_times and pistol_eqipped) or pistol_eqipped_now then
			multiplier = multiplier + self:upgrade_value("player", "pistol_eqipped_move_speed_bonus", 0)
		end
	end
	
	-- yeap
	if self:has_category_upgrade("player", "guardian_movement_penalty") then
		multiplier = multiplier + self:upgrade_value("player", "guardian_movement_penalty", 1) - 1
	end
	
	return multiplier
	
end)

-- new dodge bonuses
local gilza_orig_pm_skill_dodge_chance = Hooks:GetFunction(PlayerManager, "skill_dodge_chance")
Hooks:OverrideFunction(PlayerManager, "skill_dodge_chance", function (self, running, crouching, on_zipline, override_armor, detection_risk)
	-- ex-president
	if self:has_category_upgrade("player", "static_dodge_chance") then
		result = self:upgrade_value("player", "static_dodge_chance", 0)
		return result
	end
	local result = gilza_orig_pm_skill_dodge_chance(self, running, crouching, on_zipline, override_armor, detection_risk)
	if self:has_category_upgrade("player", "speed_junkie_meter") then
		local max_junkie_dodge = self:upgrade_value("player", "speed_junkie_max_dodge", 0.3)
		if self:has_category_upgrade("player", "copycat_9th_card_identifier") then
			max_junkie_dodge = 0.3
		end
		local junkie_adds_dodge = self._Gilza_junkie.adrenaline / 100 * max_junkie_dodge 
		result = result + junkie_adds_dodge
	end
	-- new gambler 9th card
	if self:has_category_upgrade("player", "loose_ammo_add_dodge_amount") then
		result = result + (self._gilza_gambler_new_dodge or 0) 
	end
	-- revitalized
	local function should_allow_revitalized_dodge()
		if not ( self:player_unit() and alive(self:player_unit()) ) then
			return false
		end
		if not ( self:has_category_upgrade("temporary", "player_dodge_armor_regen") and not self:has_activate_temporary_upgrade("temporary", "player_dodge_armor_regen") ) then
			return false
		end
		if not ( self:player_unit():character_damage() and (self:player_unit():character_damage():get_real_armor() <= 0) ) then
			return false
		end
		local excluded_state = {
			["bleed_out"] = true,
			["fatal"] = true,
			["incapacitated"] = true,
			["arrested"] = true,
			["jerry1"] = true
		}
		if not ( self:current_state() and not excluded_state[self:current_state()] ) then
			return false
		end
		return true
	end
	if should_allow_revitalized_dodge() then
		local to_add = 0
		local skill = self:upgrade_value("temporary", "player_dodge_armor_regen", 0)
		if skill and type(skill) ~= "number" then
			to_add = skill[1].dodge_gain
		end
		result = result + to_add
	end
	-- running from death
	if self:has_category_upgrade("player", "dmg_immunity_while_sprinting") and self:player_unit() and alive(self:player_unit()) and self:player_unit():movement():running() and self.dmg_immunity_while_sprinting and self.dmg_immunity_while_sprinting > 0 then
		result = result + 2.22
	end
	return result
end)

-- "on kill" buffs from new skills and perks
Hooks:PostHook(PlayerManager, "on_killshot", "Gilza_PlayerManager_post_on_killshot", function(self, killed_unit, variant, headshot, weapon_id)
	local player_unit = self:player_unit()

	if not player_unit then
		return
	end

	if CopDamage.is_civilian(killed_unit:base()._tweak_table) then
		return
	end
	
	local function skill_triggers()
		
		-- menace suppression from new stockholm basic
		if self:has_category_upgrade("player", "menace_panic_spread") then
			local pos = player_unit:position()
			local skill = self:upgrade_value("player", "menace_panic_spread")

			if skill and type(skill) ~= "number" then
				local area = skill.area
				local chance = skill.chance * (1 + (self._Gilza_menace_kill_tracker or 0))
				local amount = skill.amount * (1 + (self._Gilza_menace_kill_tracker or 0))
				local enemies = World:find_units_quick("sphere", pos, area, 12, 21)

				for i, unit in ipairs(enemies) do
					if unit:character_damage() then
						unit:character_damage():build_suppression(amount, chance)
					end
				end
			end
		end
		
		-- shotgun CQB aced - activation
		if self:has_category_upgrade("temporary", "instant_melee_kill_after_shotgun_kill") and variant ~= "melee" then
			local equipped_unit = self:get_current_state()._equipped_unit:base()
			local held_weapon = weapon_id == equipped_unit.name_id
			local valid_weapon = equipped_unit:is_category("shotgun")
			-- ovk aced allows all weapons
			if self:has_category_upgrade("temporary", "overkill_damage_multiplier") and self:temporary_upgrade_value("temporary", "overkill_damage_multiplier", 1) > 1 and self:has_category_upgrade("player", "overkill_all_weapons") then
				valid_weapon = true
			end
			local valid_range = mvector3.distance(player_unit:position(), killed_unit:position()) <= 500
			if held_weapon and valid_weapon and valid_range then
				Gilza.NSI:activated_new_shotgunCQB_aced()
				managers.player:activate_temporary_upgrade("temporary", "instant_melee_kill_after_shotgun_kill")
			end
		end
		
		-- shotgun suppression on kill from fearmonger
		local shotgun_panic_on_kill = self:has_category_upgrade("shotgun", "panic_when_kill")
		if shotgun_panic_on_kill and variant ~= "melee" then
			local equipped_unit = self:get_current_state()._equipped_unit:base()
			local held_weapon = weapon_id == equipped_unit.name_id
			local valid_weapon = equipped_unit:is_category("shotgun")
			-- ovk aced allows all weapons
			if self:has_category_upgrade("temporary", "overkill_damage_multiplier") and self:temporary_upgrade_value("temporary", "overkill_damage_multiplier", 1) > 1 and self:has_category_upgrade("player", "overkill_all_weapons") then
				valid_weapon = true
			end
			if held_weapon and valid_weapon and equipped_unit._suppression >= 3.7 then -- only for weapons with threat of 35 and above (idk where the extra base 0.2 comes from ngl)
				local pos = player_unit:position()
				local skill = self:upgrade_value("shotgun", "panic_when_kill")

				if skill and type(skill) ~= "number" then
					local area = skill.area
					local chance = skill.chance
					local amount = skill.amount
					local enemies = World:find_units_quick("sphere", pos, area, 12, 21)

					for i, unit in ipairs(enemies) do
						if unit:character_damage() then
							unit:character_damage():build_suppression(amount, chance)
						end
					end
				end
			end
		end
		
		-- temp speed boost on kill from fearmonger
		if killed_unit:movement() and killed_unit:movement()._action_common_data and killed_unit:movement()._action_common_data.is_suppressed then
			if Gilza.panicking_enemies and Gilza.panicking_enemies[killed_unit:id()] and Gilza.panicking_enemies[killed_unit:id()] ~= "removed" then
				if Gilza.settings.shotgun_skill_notification then
					managers.hud:show_hint({text = managers.localization:text("Gilza_fearmonger_trigger_notification")})
				end
				self:get_current_state()._unit:movement():_change_stamina(self:get_current_state()._unit:movement():_max_stamina()+1)
				if managers.player:has_category_upgrade("temporary", "speed_boost_on_panic_kill") then
					managers.player:activate_temporary_upgrade("temporary", "speed_boost_on_panic_kill")
					Gilza.NSI:activated_fearmonger_speed_boost()
				end
			end
		end
		
		-- stockholm menace cop kill
		if managers.player:has_category_upgrade("player", "menace_panic_spread") and Gilza.intimidated_enemies[killed_unit:id()] then
			local orig_amount = managers.player._Gilza_menace_kill_tracker
			managers.player._Gilza_menace_kill_tracker = managers.player._Gilza_menace_kill_tracker + 0.5
			if orig_amount < 4 and managers.player._Gilza_menace_kill_tracker >= 4 then
				managers.player._Gilza_menace_kill_tracker = 4
				Gilza.New_Skills_Informer:adjusted_stockholm_stacks(4-managers.player._Gilza_menace_kill_tracker)
			elseif managers.player._Gilza_menace_kill_tracker >= 4 then
				managers.player._Gilza_menace_kill_tracker = 4
			else
				Gilza.New_Skills_Informer:adjusted_stockholm_stacks(0.5)
			end
		end
		
		-- reworked "shock and awe" which is a skill named lock'n load
		if self:has_category_upgrade("player", "automatic_faster_reload") then
			local equipped_unit = self:get_current_state()._equipped_unit:base()
			local held_weapon = weapon_id == equipped_unit.name_id
			local selection_index = equipped_unit and equipped_unit and equipped_unit:selection_index() or nil
			if held_weapon and selection_index and (selection_index == 1 or selection_index == 2) then
				if equipped_unit:is_category("flamethrower") or ((equipped_unit:fire_mode() == "auto" or equipped_unit:fire_mode() == "burst") and equipped_unit:is_category("smg", "lmg", "assault_rifle", "minigun")) then
					self._num_SHOCK_AND_AWE_kills[selection_index] = self._num_SHOCK_AND_AWE_kills[selection_index] + 1
					if self._num_SHOCK_AND_AWE_kills[selection_index] >= self._SHOCK_AND_AWE_TARGET_KILLS then
						self:_on_enter_shock_and_awe_event_Gilza()
					end
				end
			end
		end
		
	end
	skill_triggers()
	
	local function perk_triggers()
		
		local function HITMAN()
			
			if not alive(player_unit) then
				return
			end
			
			-- akimbo/pistol/smg armor recovery temp buff
			if managers.player:has_category_upgrade("temporary", "akimbo_pistol_armor_regen_timer_multiplier") then
				if tweak_data.weapon[weapon_id] then
					for i=1, #tweak_data.weapon[weapon_id].categories do
						if tweak_data.weapon[weapon_id].categories[i] == "akimbo" or tweak_data.weapon[weapon_id].categories[i] == "pistol" or tweak_data.weapon[weapon_id].categories[i] == "smg" then
							managers.player:activate_temporary_upgrade("temporary", "akimbo_pistol_armor_regen_timer_multiplier")
							Gilza.NSI:activated_new_hitman_akimbo_recovery()
						end
					end
				end
			end
			
			local throwables_list = {
				wpn_prj_ace = true,
				wpn_prj_four = true,
				wpn_prj_jav = true,
				wpn_prj_target = true,
				wpn_prj_hur = true
			}
			local badass_kill = (variant == "bullet" and throwables_list[weapon_id]) or variant == "melee"
			
			-- armor on "badass" kills
			if badass_kill and managers.player:has_inactivate_temporary_upgrade("temporary", "badass_hitman_kill_armor_regen") then
				managers.player:activate_temporary_upgrade("temporary", "badass_hitman_kill_armor_regen")
				local armor_percent = 0.2
				if managers.player:has_activate_temporary_upgrade("temporary", "player_bounty_hunter") then
					armor_percent = 0.4
				end
				player_unit:character_damage():restore_armor(player_unit:character_damage():_max_armor() * armor_percent)
			end
			
			-- "death dance" combo
			if managers.player:has_category_upgrade("temporary", "death_dance_combo_invulnerability") and not managers.player:has_activate_temporary_upgrade("temporary", "death_dance_combo_invulnerability") then
				
				self._gilza_death_dance = self._gilza_death_dance or 0
				self._gilza_death_dance_next_kill_expected_at = self._gilza_death_dance_next_kill_expected_at or 0
				self._gilza_death_dance_invuln_end = self._gilza_death_dance_invuln_end or 0
				
				local function reset_combo()
					self._gilza_death_dance = 0
					self._gilza_death_dance_next_kill_expected_at = -1
					self._gilza_death_dance_invuln_end = 0
				end
				
				if badass_kill and self._gilza_death_dance == 0 then
					self._gilza_death_dance = 1
					self._gilza_death_dance_next_kill_expected_at = Application:time() + 1
				elseif self._gilza_death_dance >= 1 and math.abs(self._gilza_death_dance_next_kill_expected_at - Application:time()) <= 0.5 then
					if badass_kill then
						self._gilza_death_dance = self._gilza_death_dance + 2
					else
						self._gilza_death_dance = self._gilza_death_dance + 1
					end
					self._gilza_death_dance_next_kill_expected_at = Application:time() + 1
				elseif self._gilza_death_dance >= 1 and self._gilza_death_dance_next_kill_expected_at - Application:time() > 0.5 then
					-- if we got a kill before the expected time forgiveness interval, igonre the kill
				else
					reset_combo()
				end
				
				if self._gilza_death_dance == 4 or (self._gilza_death_dance == 5 and badass_kill) then
					if managers.player:has_inactivate_temporary_upgrade("temporary", "death_dance_combo_invulnerability") then
						managers.player:activate_temporary_upgrade("temporary", "death_dance_combo_invulnerability")
						duration_mul = 1
						if Global.game_settings and Global.game_settings.difficulty and Global.game_settings.difficulty == "sm_wish" then
							duration_mul = duration_mul * 1.5
						end
						if managers.player:has_activate_temporary_upgrade("temporary", "player_bounty_hunter") then
							duration_mul = duration_mul * 2
						end
						local duration = managers.player:temporary_upgrade_value("temporary", "death_dance_combo_invulnerability", 0) * duration_mul
						player_unit:sound():play("perkdeck_activate", nil, false)
						player_unit:character_damage():Gilza_add_damage_invuln_timer(duration)
						self._gilza_death_dance_invuln_end = Application:time() + duration
					end
				elseif self._gilza_death_dance >= 5 then
					reset_combo()
				end
				
			end
			
			-- bounty
			if managers.player:has_category_upgrade("temporary", "player_bounty_hunter") then
				if self._gilza_hitman_has_active_bounty then
					if killed_unit == self._gilza_hitman_bounty_target then
						managers.player:activate_temporary_upgrade("temporary", "player_bounty_hunter")
						self._gilza_hitman_bounty_cooldown_end = Application:time() + 40
						self._gilza_hitman_has_active_bounty = false
					end
				end
			end
			
		end
		HITMAN()
		
		local function LEECH()
			
			-- heal during invuln window
			if self:has_activate_temporary_upgrade("temporary", "copr_ability") and self:has_activate_temporary_upgrade("temporary", "copr_invuln_on_segment_loss") then
				local damage_ext = player_unit:character_damage()
				local static_damage_ratio = self:upgrade_value_nil("player", "copr_static_damage_ratio")
				
				if static_damage_ratio and damage_ext then
					local health_regen = static_damage_ratio

					if health_regen > 0 then
						damage_ext:restore_health(health_regen * managers.player:upgrade_value("player", "copr_heal_during_invuln_increase", 1))
						local teammate_heal_level = managers.player:upgrade_level_nil("player", "copr_teammate_heal")
						if teammate_heal_level and damage_ext:get_real_health() > 0 then
							player_unit:network():send("copr_teammate_heal", teammate_heal_level)
							-- doubled heal for teammates from a kill during invuln. techically would still most likely be less heals per minute than vanilla leech
							if self:has_category_upgrade("player", "copr_heal_during_invuln_increase") then
								player_unit:network():send("copr_teammate_heal", teammate_heal_level)
							end
						end
						-- deactivate temp upgrade to only allow to heal ourselves once per invuln period. invuln effect itself is not attached to this upgrade
						managers.player:deactivate_temporary_upgrade("temporary", "copr_invuln_on_segment_loss")
					end
				end
			end
			
		end
		LEECH()
	
		local function BRAWLER()
			
			-- stamina on kill
			if self:get_current_state()._unit and alive(self:get_current_state()._unit) and managers.player:has_category_upgrade("player", "stamina_on_melee_kill_brawler") and variant == "melee" then
				self:get_current_state()._unit:movement():_change_stamina(self:get_current_state()._unit:movement():_max_stamina() * managers.player:upgrade_value("player", "stamina_on_melee_kill_brawler", 0))
			end
			
			-- armor regen on melee kill
			self._gilza_brawler_melee_kill_count = self._gilza_brawler_melee_kill_count or 0 -- used for delayed call naming to avoid interupting previous delayedcalls
			self._gilza_brawler_regen_count = self._gilza_brawler_regen_count or 0
			local function is_brawler_regen_allowed()
				local res = false
				if variant == "melee" then
					res = true
				elseif weapon_id == "saw" or weapon_id == "saw_secondary" then
					res = true
				elseif self._gilza_brawler_regen_count == 0 then
					res = true
				end
				return res
			end
			if managers.player:has_category_upgrade("player", "armor_regen_brawler") and player_unit:character_damage() and is_brawler_regen_allowed() then
				-- instant regen
				if variant == "melee" and not managers.player:has_category_upgrade("player", "copycat_9th_card_identifier") then
					if Global.game_settings and Global.game_settings.difficulty and Global.game_settings.difficulty == "sm_wish" then
						player_unit:character_damage():restore_armor(12)
					else
						player_unit:character_damage():restore_armor(4)
					end
				end
				self._gilza_brawler_melee_kill_count = self._gilza_brawler_melee_kill_count + 1
				-- if we recieved a 4th stack, we reset very first regen effect, then next kill resets second, and so on. allows for better upkeep
				-- works cause we reset the delayed calls with same names
				if self._gilza_brawler_melee_kill_count >= 4 then
					self._gilza_brawler_melee_kill_count = 1
				end
				-- i am too lazy to set up an proper overtime regeneration effect for armor, so here is a braindead solution
				-- add 5 delayed calls with a 1 interval in between each call, as a result we get 6 "ticks" every 1s
				local total_regen = 4 -- 40 hp
				if Global.game_settings and Global.game_settings.difficulty and Global.game_settings.difficulty == "sm_wish" then
					total_regen = 12
				end
				local tick_delay = 2
				local tick_total_count = 5
				
				if managers.player:has_category_upgrade("player", "copycat_9th_card_identifier") then
					if Global.game_settings and Global.game_settings.difficulty and Global.game_settings.difficulty == "sm_wish" then
						total_regen = 5
					else
						total_regen = 2
					end
					tick_delay = 2.5
					tick_total_count = 4
				end
				
				local regen_per_tick = total_regen / tick_total_count
				
				-- current stacks
				if self._gilza_brawler_regen_count < 3 then
					self._gilza_brawler_regen_count = self._gilza_brawler_regen_count + 1
				end
				for i=0, (tick_total_count - 1) do
					DelayedCalls:Add("Gilza_brawler_armor_regen_"..tostring(i).."_for_hit_number_"..tostring(self._gilza_brawler_melee_kill_count), tick_delay * i, function()
						if player_unit and alive(player_unit) and player_unit:character_damage() then
							player_unit:character_damage():restore_armor(regen_per_tick)
						end
						if i == (tick_total_count - 1) then
							self._gilza_brawler_regen_count = self._gilza_brawler_regen_count - 1
						end
					end)
				end
			end
			
		end
		BRAWLER()
		
		local function SPEED_JUNKIE()
			
			-- GUI and counter (stacks) updates
			if managers.player:has_category_upgrade("player", "speed_junkie_meter_on_kill") then
				if managers.hud and managers.hud:script(PlayerBase.PLAYER_INFO_HUD_PD2) then
					local hud = managers.hud:script(PlayerBase.PLAYER_INFO_HUD_PD2)
					if hud.panel:child("Gilza_speed_junkie_GUI_icon") then
						local amount_to_add = 1
						local skill = managers.player:upgrade_value("player", "speed_junkie_meter_on_kill")
						if skill and type(skill) ~= "number" then
							amount_to_add = math.lerp(skill[2], skill[1], self._Gilza_junkie.adrenaline * 0.01)
						end
						if (self._Gilza_junkie.adrenaline < 90 and (amount_to_add + self._Gilza_junkie.adrenaline) >= 90) or self._Gilza_junkie.adrenaline > 90 then
							amount_to_add = 89.99 - self._Gilza_junkie.adrenaline
							self._Gilza_junkie.ticks_at_high_stacks = 0
						end
						self._Gilza_junkie.adrenaline = self._Gilza_junkie.adrenaline + amount_to_add
						-- 10% chance to enter adrenaline mode on kill if eligible
						if self._Gilza_junkie.is_eligible_for_spike and math.random() <= 0.1 then
							self._Gilza_junkie.has_spike = true
							self._Gilza_junkie.spike_started_at = Application:time()
							player_unit:sound():play("perkdeck_activate", nil, false)
						end
					end
				end
			end
			
			-- stamina on kill
			if self:get_current_state()._unit and alive(self:get_current_state()._unit) and managers.player:has_category_upgrade("player", "speed_junkie_stamina_on_kill") then
				self:get_current_state()._unit:movement():_change_stamina(self:get_current_state()._unit:movement():_max_stamina() * managers.player:upgrade_value("player", "speed_junkie_stamina_on_kill", 0))
			end
			
		end
		SPEED_JUNKIE()
		
		local function GUARDIAN()
			
			-- area activation on kill
			if managers.player:has_category_upgrade("player", "guardian_activate_area_on_kill") and alive(player_unit) then
				if not self:Gilza_is_guardian_zone_active() and (Application:time() - self.Gilza_guardian_area.last_attended_time) >= 16 then
					local area = self.Gilza_guardian_area
					area.position = player_unit:position()
					area.is_active = true
					area.is_player_inside = true
					area.last_attended_time = Application:time()
					
					local info_hud = managers.hud:script(PlayerBase.PLAYER_INFO_HUD_PD2)
					local icon = info_hud.panel:child("Gilza_guardian_GUI_icon")
					if icon then
						icon:set_visible(true)
						icon:set_color(Color(1, 0.06, 0.65, 0.27))
					end
					player_unit:sound():play("perkdeck_activate", nil, false)
				end
			end
			
			-- health on kill
			if managers.player:has_category_upgrade("player", "guardian_health_on_kill") and alive(player_unit) and self:Gilza_is_player_in_guardian_zone() then
				local diff_mul = 1
				if Global.game_settings and Global.game_settings.difficulty and Global.game_settings.difficulty == "sm_wish" then
					diff_mul = 2
				end
				local heal = managers.player:upgrade_value("player", "guardian_health_on_kill", 0) * diff_mul
				player_unit:character_damage():restore_health(heal, true)
			end
			
			-- auto ammo pickup
			if managers.player:has_category_upgrade("player", "guardian_auto_ammo_pickup_on_kill") and alive(player_unit) and self:Gilza_is_player_in_guardian_zone() then
				local function find_pickups_at_death_location(death_spot, desync_compensation)
					local desync_compensation = desync_compensation or 0
					local skill_range_increase = managers.player:upgrade_value("player", "increased_pickup_area", 1)
					local pickups = World:find_units_quick("sphere", death_spot, (20 * skill_range_increase) + desync_compensation, managers.slot:get_mask("pickups"))

					if pickups and #pickups >= 1 then
						for _, pickup in ipairs(pickups) do
							if pickup:pickup() and pickup:pickup()._ammo_box and pickup:pickup():pickup(player_unit) then
								return true
							end
						end
					end
					return false
				end
				local death_spot = Vector3(0,0,0)
				mvector3.set(death_spot,killed_unit:movement():m_pos())
				local max_pickups = (self._target_kills_double_drop and self._num_kills % self._target_kills_double_drop == 0) and 2 or 1
				local max_attempts = 0 -- 3 seconds tops
				
				local function ammo_loop(death_spot)
					-- whenever we kill more than 1 enemy unit in one shot, this func will trigger for each dead enemy. if delayedcall name was the same, it would override
					-- first kill's delayed call with the second kill's delayed call, giving less ammo, so we are adding shot id to the name. on top of that, we add randomised number,
					-- because grenade launcher's shots fired tracker is more complex. for that case a RNG should help in cases where we get <10-20 kills per explosion. otherwise there would be higher chance for RNG to repeat itself
					DelayedCalls:Add("Gilza_try_finding_ammo_pickups_for_killshot_"..tostring(Gilza.weapon_shot_id).."_rng_"..tostring( math.random( math.random(0,55555), math.random(55555,99999) ) ), 0.01, function()
						if player_unit and alive(player_unit) then
							max_attempts = max_attempts + 1
							local ammo_found = find_pickups_at_death_location(death_spot,max_attempts*1.5)
							if ammo_found then
								max_pickups = max_pickups - 1
							end
							if max_attempts < 300 and (not ammo_found or max_pickups > 0) then
								ammo_loop(death_spot)
							end
						end
					end)
				end
				ammo_loop(death_spot)
				
			end
			
		end
		GUARDIAN()
		
	end
	perk_triggers()
	
end)

-- if brawler perk deck takes dmg x times, simulate one standard ammo pickup
function PlayerManager:_Gilza_check_brawler_ammo_pickup()
	
	-- ammo pickup is further reduced in the add_ammo() func, so its effectively target * brawler's mul. other pickups, like nades, should happen every time this target is hit
	local target = 4.5
	
	if self.brawler_damage_taken_instance >= target then
		self.brawler_damage_taken_instance = self.brawler_damage_taken_instance - target
		
		-- cable ties
		if math.random() <= 0.2 then
			managers.player:add_cable_ties(1)
		end
		
		-- nades
		local grenade_tweak = tweak_data.blackmarket.projectiles[managers.blackmarket:equipped_grenade()]
		local may_find_grenade = not grenade_tweak.base_cooldown and managers.player:has_category_upgrade("player", "regain_throwable_from_ammo")
		if may_find_grenade then
			local data = self:upgrade_value("player", "regain_throwable_from_ammo", nil)

			if data and not self:got_max_grenades() then
				self:add_coroutine("regain_throwable_from_ammo", PlayerAction.FullyLoaded, self, data.chance, data.chance_inc)
			end
		end
		
		-- ammo
		local inventory = self:player_unit():inventory()
		if not self:player_unit():character_damage():dead() and inventory then
			for i, weapon in pairs(inventory:available_selections()) do
				weapon.unit:base():add_ammo(1) -- this func reduced pickup even further, except for the saw
				managers.hud:set_ammo_amount(i, weapon.unit:base():ammo_info())
			end
			self:send_message(Message.OnAmmoPickup, nil, self:player_unit()) -- also nades and maybe other stuff
		end
	end
end

-- reworked agressive reload, aka body economy
function PlayerManager:_Gilza_activate_bodyshot_kill_aggressive_reload(attack_data, head)
	if self:has_category_upgrade("temporary", "single_body_shot_kill_reload") then
		self._aggressive_reload_stacks = self._aggressive_reload_stacks or 0
		if attack_data and attack_data.variant ~= "projectile" then
			local weapon_unit = self:equipped_weapon_unit()

			if weapon_unit then
				local weapon = weapon_unit:base()
				
				if managers.player._gilza_new_AR_should_cancel_on_kill then
					self._aggressive_reload_stacks = 0
					managers.player._gilza_new_AR_should_cancel_on_kill = false
					self:deactivate_temporary_upgrade("temporary", "single_body_shot_kill_reload")
					Gilza.NSI:adjusted_body_economy_stacks(0, true)
				else
					if not head and weapon and weapon:fire_mode() == "single" and weapon:is_category("smg", "assault_rifle", "snp") then
						if not managers.player:has_activate_temporary_upgrade("temporary", "single_body_shot_kill_reload") then
							self:activate_temporary_upgrade("temporary", "single_body_shot_kill_reload")
						end
						
						self._aggressive_reload_stacks = self._aggressive_reload_stacks + 0.75
						if self._aggressive_reload_stacks >= 7.5 then
							self._aggressive_reload_stacks = 7.5
						end
						Gilza.NSI:adjusted_body_economy_stacks(self._aggressive_reload_stacks / 0.75)
					end
				end
			end
		end
	end
end

-- body economy ammo
function PlayerManager:_Gilza_activate_bodyshot_kill_ammo_refill(attack_data)
	if self:has_category_upgrade("player", "single_body_shot_kill_refill_ammo") then
		if attack_data and attack_data.variant ~= "projectile" then
			local weapon_unit = self:equipped_weapon_unit()

			if weapon_unit then
				local weapon = weapon_unit:base()

				if weapon and weapon:fire_mode() == "single" and weapon:is_category("smg", "assault_rifle", "snp") then
					local player_unit = self:player_unit()
					local inventory = player_unit:inventory()
					
					if not player_unit:character_damage():dead() and inventory then
						local picked_up = false
						local available_selections = {}

						for i, weapon in pairs(inventory:available_selections()) do
							if inventory:is_equipped(i) then
								table.insert(available_selections, 1, weapon)
							else
								table.insert(available_selections, weapon)
							end
						end

						for _, weapon in ipairs(available_selections) do
							local pick_up_mul = managers.player:upgrade_value("player", "single_body_shot_kill_refill_ammo", 0)
							local success, add_amount = weapon.unit:base():add_ammo(pick_up_mul)
							picked_up = success or picked_up
						end
						
						if picked_up then
							player_unit:sound():play("pickup_ammo", nil, true)
							for id, weapon in pairs(inventory:available_selections()) do
								managers.hud:set_ammo_amount(id, weapon.unit:base():ammo_info())
							end
						end
					end
					
				end
				
			end
			
		end
	end
end

-- lock n load's skill. a few adjustments to make infohud's track new reload bonus better
function PlayerManager:_on_enter_shock_and_awe_event_Gilza()
	if not self._coroutine_mgr:is_running("automatic_faster_reload") then
		local equipped_unit = self:get_current_state()._equipped_unit
		local data = self:upgrade_value("player", "automatic_faster_reload", nil)
		local selection_index = equipped_unit:base():selection_index() or nil
		if not (selection_index == 1 or selection_index == 2) then
			return
		end
		if data and equipped_unit and (equipped_unit:base():is_category("flamethrower") or ((equipped_unit:base():fire_mode() == "auto" or equipped_unit:base():fire_mode() == "burst") and equipped_unit:base():is_category("smg", "lmg", "assault_rifle", "minigun"))) then
			self._coroutine_mgr:add_and_run_coroutine("automatic_faster_reload", PlayerAction.ShockAndAwe, self, data.target_enemies, data.max_reload_increase, data.min_reload_increase, data.penalty, data.min_bullets, equipped_unit)
			-- INFOHUD UI
			Gilza.NSI:new_lock_n_load_status(true)
			local reload_multiplier = data.min_reload_increase
			reload_multiplier = reload_multiplier + self._num_SHOCK_AND_AWE_bullets_fired[selection_index] * data.penalty
			reload_multiplier = math.clamp(reload_multiplier,data.min_reload_increase,data.max_reload_increase)
			Gilza.NSI:new_lock_n_load_buff_update(reload_multiplier)
		end
	else
		Gilza.NSI:new_lock_n_load_status(true)
	end
end

Hooks:OverrideFunction(PlayerManager, "_on_enter_shock_and_awe_event", function (self)
	-- in vanilla this would activate the courotine, but now it activated in a on_killshot posthook and a new function, so the vanilla function is effectively disabled this way, to avoid overriding more larger functions.
end)

-- fix lock and load aced target kill propety being static, instead of being taken from the skill value
Hooks:PostHook(PlayerManager, "_setup", "Gilza_PlayerManager_post_setup", function(self)
	local skill = self:upgrade_value("player", "automatic_faster_reload")
	local val
	if skill and type(skill) ~= "number" then
		val = skill.target_enemies
	end
	self._SHOCK_AND_AWE_TARGET_KILLS = val or 5 -- but still default to our new value
	self._num_SHOCK_AND_AWE_kills = {[1] = 0,[2] = 0}
	self._num_SHOCK_AND_AWE_bullets_fired = {[1] = 0,[2] = 0}
	self._Gilza_menace_kill_tracker = 0 -- murderhobo from stockholm syndrome
	-- speed junkie. this shouldnt really even need to load unless we made sure we have SJ, but skills seem to load only after PM is loaded so we do this as a safety net
	if not self._Gilza_junkie then
		self._Gilza_junkie = {
			should_update_at = 0,
			adrenaline = 0,
			is_exhausted = false,
			is_exhausted_since = 0,
			last_sprint_exhaust_hurt = 0,
			last_exhaust_end = 0,
			ticks_since_motionless = 0,
			ticks_in_air = 0,
			ticks_at_high_stacks = 0,
			ticks_in_spike_range = 0,
			has_spike = false,
			is_eligible_for_spike = false,
			spike_started_at = 0,
			last_interacted_with_chat = 0
		}
	end
end)

-- clear stockholm stacks
Hooks:PreHook(PlayerManager, "on_enter_custody", "Gilza_pm_pre_on_enter_custody", function(self, _player, already_dead)
	local player = _player or self:player_unit()
	if not player then
		return
	end

	if player == self:player_unit() then
		self._Gilza_menace_kill_tracker = 0
		Gilza.New_Skills_Informer:adjusted_stockholm_stacks(0, true)
	end
	
	-- clear melee toggle UI
	managers.player:Gilza_melee_toggle_updater(false)
end)

-- aced bullseye
Hooks:OverrideFunction(PlayerManager, "on_headshot_dealt", function (self)
	local player_unit = self:player_unit()

	if not player_unit then
		return
	end
	
	if self:has_category_upgrade("player", "headshot_regen_armor_shorter_cooldown") then
		tweak_data.upgrades.on_headshot_dealt_cooldown = 1.5
	end

	self._message_system:notify(Message.OnHeadShot, nil, nil)

	local t = Application:time()

	if self._on_headshot_dealt_t and t < self._on_headshot_dealt_t then
		return
	end

	self._on_headshot_dealt_t = t + (tweak_data.upgrades.on_headshot_dealt_cooldown or 0)
	local damage_ext = player_unit:character_damage()

	if damage_ext then
		
		local regen_armor_bonus = managers.player:upgrade_value("player", "headshot_regen_armor_bonus", 0)
		if regen_armor_bonus > 0 then
			damage_ext:restore_armor(regen_armor_bonus)
		end

		local regen_health_bonus = managers.player:upgrade_value("player", "headshot_regen_health_bonus", 0)
		if regen_health_bonus > 0 then
			-- reduce heal for copycat's headshot heal amount. this keeps the heal per minute amount the same without breaking infohuds, but does make it slighlty harder to use.
			if self:has_category_upgrade("player", "headshot_regen_armor_shorter_cooldown") then
				regen_health_bonus = regen_health_bonus * 0.75
			end
			
			damage_ext:restore_health(regen_health_bonus, true)
		end
		
	end
end)

-- lethal fall damage resist, code based on messiah skill implementaion
Hooks:PostHook(PlayerManager, "check_skills", "Gilza_posthook_pm_check_skills", function(self)
	-- speed junkie
	if self:has_category_upgrade("player", "speed_junkie_meter") then
		if not self._Gilza_junkie then
			self._Gilza_junkie = {
				should_update_at = 0,
				adrenaline = 0,
				is_exhausted = false,
				is_exhausted_since = 0,
				last_sprint_exhaust_hurt = 0,
				last_exhaust_end = 0,
				ticks_since_motionless = 0,
				ticks_in_air = 0,
				ticks_at_high_stacks = 0,
				ticks_in_spike_range = 0,
				has_spike = false,
				is_eligible_for_spike = false,
				spike_started_at = 0,
				last_interacted_with_chat = 0
			}
		end
	end
	-- charge based fall_damage_immunity
	if self:has_category_upgrade("player", "limited_fall_damage_immunity") then
		self._limited_fall_damage_charges = self:upgrade_value("player", "limited_fall_damage_immunity", 0)
		self._max_limited_fall_damage_charges = self._limited_fall_damage_charges
		
		self._message_system:register(Message.OnDoctorBagUsed, "recharge_limited_fall_damage", callback(self, self, "_on_limited_fall_damage_recharge_event"))
	else
		self._limited_fall_damage_charges = 0
		self._max_limited_fall_damage_charges = self._limited_fall_damage_charges
		self._message_system:unregister(Message.OnDoctorBagUsed, "recharge_limited_fall_damage")
	end
	-- new sicario
	if self:has_category_upgrade("player", "dodge_shot_gain_gilza") then
		self._gilza_sicario_dodge_cd = self._gilza_sicario_dodge_cd or 0
		local dodge_gain = self:upgrade_value("player", "dodge_shot_gain_gilza")[1]
		local armor_id = tweak_data.blackmarket.armors[managers.blackmarket:equipped_armor(true, true)].upgrade_level
		local cooldown = tweak_data.upgrades.values.player.new_armor_based_sicario_cd[armor_id] or 10
		
		local function on_player_damage(attack_data)
			local t = TimerManager:game():time()
			if (attack_data.variant == "bullet" or attack_data.variant == "melee") and t > self._gilza_sicario_dodge_cd + cooldown then
				managers.player:_dodge_shot_gain(managers.player:_dodge_shot_gain() + dodge_gain)
			end
		end

		self:register_message(Message.OnPlayerDodge, "dodge_shot_gain_dodge_gilza", callback(self, self, "_dodge_shot_gain", -69))
		self:register_message(Message.OnPlayerDamage, "dodge_shot_gain_damage_gilza", on_player_damage)
	else
		self:unregister_message(Message.OnPlayerDodge, "dodge_shot_gain_dodge_gilza")
		self:unregister_message(Message.OnPlayerDamage, "dodge_shot_gain_damage_gilza")
	end
	-- new lock n load
	if self:has_category_upgrade("player", "automatic_faster_reload") then
		
		local function on_weapon_fired(weapon_unit)
			
			if not alive(weapon_unit) then
				return
			end
			
			local is_player_weapon = weapon_unit == managers.player:equipped_weapon_unit()
			
			local selection_index = weapon_unit:base():selection_index() or nil
			if not (selection_index == 1 or selection_index == 2) then
				return
			end
			
			if is_player_weapon and (weapon_unit:base():is_category("flamethrower") or ((weapon_unit:base():fire_mode() == "auto" or weapon_unit:base():fire_mode() == "burst") and weapon_unit:base():is_category("smg", "lmg", "assault_rifle", "minigun"))) then
				self._num_SHOCK_AND_AWE_bullets_fired[selection_index] = self._num_SHOCK_AND_AWE_bullets_fired[selection_index] + 1
				
				if self._coroutine_mgr:is_running("automatic_faster_reload") then
					local upg_values = self:upgrade_value("player", "automatic_faster_reload", nil)
					if upg_values ~= nil then
						local reload_multiplier = upg_values.min_reload_increase
						reload_multiplier = reload_multiplier + self._num_SHOCK_AND_AWE_bullets_fired[selection_index] * upg_values.penalty
						reload_multiplier = math.clamp(reload_multiplier,upg_values.min_reload_increase,upg_values.max_reload_increase)
						Gilza.NSI:new_lock_n_load_buff_update(reload_multiplier)
					end
				end
				
			end
			
		end
		
		local function on_switch_weapon()
			local equipped_unit = self:get_current_state()._equipped_unit
			local selection_index = equipped_unit:base():selection_index() or nil
			if not (selection_index == 1 or selection_index == 2) then
				return
			end
			local index_to_check = 1
			if selection_index == 1 then
				index_to_check = 2
			end
			for i, weapon in pairs(self:player_unit():inventory():available_selections()) do
				if weapon.unit:base():selection_index() == index_to_check then
					local equipped_unit = weapon.unit
					if equipped_unit and (equipped_unit:base():is_category("flamethrower") or ((equipped_unit:base():fire_mode() == "auto" or equipped_unit:base():fire_mode() == "burst") and equipped_unit:base():is_category("smg", "lmg", "assault_rifle", "minigun"))) then
						if self._num_SHOCK_AND_AWE_kills[index_to_check] >= self._SHOCK_AND_AWE_TARGET_KILLS then
							local data = self:upgrade_value("player", "automatic_faster_reload", nil)
							if data and not self._coroutine_mgr:is_running("automatic_faster_reload") then
								self._coroutine_mgr:add_and_run_coroutine("automatic_faster_reload", PlayerAction.ShockAndAwe, self, data.target_enemies, data.max_reload_increase, data.min_reload_increase, data.penalty, data.min_bullets, equipped_unit)
							end
							-- INFOHUD UI
							Gilza.NSI:new_lock_n_load_status(true)
							local reload_multiplier = data.min_reload_increase
							reload_multiplier = reload_multiplier + self._num_SHOCK_AND_AWE_bullets_fired[index_to_check] * data.penalty
							reload_multiplier = math.clamp(reload_multiplier,data.min_reload_increase,data.max_reload_increase)
							Gilza.NSI:new_lock_n_load_buff_update(reload_multiplier)
						else
							Gilza.NSI:new_lock_n_load_status(false)
						end
					else
						Gilza.NSI:new_lock_n_load_status(false)
					end
				end
			end
		end
		
		local function on_weapon_reload()
			local equipped_unit = self:get_current_state()._equipped_unit
			local selection_index = equipped_unit:base():selection_index() or nil
			if not (selection_index == 1 or selection_index == 2) then
				return
			end
			if self._num_SHOCK_AND_AWE_kills[selection_index] > 0 and self._num_SHOCK_AND_AWE_kills[selection_index] < self._SHOCK_AND_AWE_TARGET_KILLS then
				self._num_SHOCK_AND_AWE_bullets_fired[selection_index] = 0
				self._num_SHOCK_AND_AWE_kills[selection_index] = 0
				Gilza.NSI:new_lock_n_load_status(false)
			end
		end
		
		self:register_message(Message.OnWeaponFired, "locknload_bullets", on_weapon_fired)
		self:register_message(Message.OnSwitchWeapon, "locknload_bullets", on_switch_weapon)
		self:register_message(Message.OnPlayerReload, "locknload_bullets", on_weapon_reload)
	else
		self:unregister_message(Message.OnWeaponFired, "locknload_bullets")
		self:unregister_message(Message.OnSwitchWeapon, "locknload_bullets")
		self:unregister_message(Message.OnPlayerReload, "locknload_bullets")
	end
end)

-- new sicario
Hooks:OverrideFunction(PlayerManager, "_dodge_shot_gain", function (self, gain_value)
	if gain_value then
		local in_smoke = false
		for _, smoke_screen in ipairs(self._smoke_screen_effects or {}) do
			if smoke_screen:is_in_smoke(self:player_unit()) then
				if smoke_screen:mine() then
					in_smoke = true
				end
			end
		end
		local armor_id = tweak_data.blackmarket.armors[managers.blackmarket:equipped_armor(true, true)].upgrade_level
		local cooldown = tweak_data.upgrades.values.player.new_armor_based_sicario_cd[armor_id] or 10
		if gain_value == -69 then
			if self._dodge_shot_gain_value and self._dodge_shot_gain_value > 0 and not in_smoke then
				self._gilza_sicario_dodge_cd = TimerManager:game():time()
				self._dodge_shot_gain_value = 0
				Gilza.NSI:new_sicario_proc("reset", cooldown)
			end
		else
			self._dodge_shot_gain_value = gain_value
			Gilza.NSI:new_sicario_proc("update", cooldown, gain_value)
		end
	else
		return self._dodge_shot_gain_value or 0
	end
end)

function PlayerManager:limited_fall_damage_charges()
	return self._limited_fall_damage_charges
end

function PlayerManager:use_limited_fall_damage_charge()
	if self._limited_fall_damage_charges then
		self._limited_fall_damage_charges = math.max(self._limited_fall_damage_charges - 1, 0)
	end
end

function PlayerManager:_on_limited_fall_damage_recharge_event()
	if self._limited_fall_damage_charges and self._max_limited_fall_damage_charges then
		self._limited_fall_damage_charges = math.min(self._limited_fall_damage_charges + 1, self._max_limited_fall_damage_charges)
	end
end

-- needed for new tower defense skill. area is manualy set to 8m here
-- todo: sentry gun slot mask is a friendly sentry gun, which means that purchasable sentries on golden grin count for it. at least i think, so maybe add some checks for it?
function PlayerManager:Gilza_is_close_to_sentry_gun()
	local player_unit = self:player_unit()
	local sentries = World:find_units_quick(player_unit, "sphere", player_unit:position(), 800, managers.slot:get_mask("sentry_gun"))
	if sentries and #sentries >=1 then
		return true
	end
	
	return false
end

-- muscle 9th card buff for DS
local gilza_orig_PlayerManager_health_regen = Hooks:GetFunction(PlayerManager, "health_regen")
Hooks:OverrideFunction(PlayerManager, "health_regen", function (self)
	local res = gilza_orig_PlayerManager_health_regen(self)
	local adjustments_wanted = 0
	if managers.player:has_category_upgrade("player", "passive_health_regen") then
		-- copycat's reduced heal
		if managers.player:has_category_upgrade("player", "copycat_9th_card_identifier") then
			adjustments_wanted = adjustments_wanted - 0.015
		end
		-- DS increased heal
		if Global.game_settings and Global.game_settings.difficulty and Global.game_settings.difficulty == "sm_wish" then
			if managers.player:has_category_upgrade("player", "copycat_9th_card_identifier") then
				-- but not so much for kitty
				adjustments_wanted = adjustments_wanted + 0.01
			else
				adjustments_wanted = adjustments_wanted + 0.02
			end
		end
	end
	Gilza.NSI:new_passive_health_regen_adjustment(adjustments_wanted)
	return res + adjustments_wanted
end)

-- allowed for grinder to get regen stacks if shooting at a converted enemy
Hooks:OverrideFunction(PlayerManager, "_check_damage_to_hot", function (self, t, unit, damage_info)
	local player_unit = self:player_unit()

	if not self:has_category_upgrade("player", "damage_to_hot") then
		return
	end

	if not alive(player_unit) or player_unit:character_damage():need_revive() or player_unit:character_damage():dead() then
		return
	end

	if not alive(unit) or not unit:base() or not damage_info then
		return
	end

	local data = tweak_data.upgrades.damage_to_hot_data

	if not data then
		return
	end

	if self._next_allowed_doh_t and t < self._next_allowed_doh_t then
		return
	end

	local add_stack_sources = data.add_stack_sources or {}

	if not add_stack_sources.swat_van and unit:base().sentry_gun then
		return
	elseif not add_stack_sources.civilian and CopDamage.is_civilian(unit:base()._tweak_table) then
		return
	end

	if not add_stack_sources[damage_info.variant] then
		return
	end

	if not unit:brain():is_hostile() and not unit:character_damage()._converted then -- thx
		return
	end

	local player_armor = managers.blackmarket:equipped_armor(data.works_with_armor_kit, true)

	if not table.contains(data.armors_allowed or {}, player_armor) then
		return
	end

	player_unit:character_damage():add_damage_to_hot()

	self._next_allowed_doh_t = t + data.stacking_cooldown
end)

-- new biker preventions
Hooks:OverrideFunction(PlayerManager, "chk_wild_kill_counter", function (self, killed_unit, variant)
	local player_unit = self:player_unit()

	if not player_unit then
		return
	end

	if CopDamage.is_civilian(killed_unit:base()._tweak_table) then
		return
	end

	local damage_ext = player_unit:character_damage()

	if damage_ext and (managers.player:has_category_upgrade("player", "wild_health_amount") or managers.player:has_category_upgrade("player", "wild_armor_amount")) then
		self._wild_kill_triggers = self._wild_kill_triggers or {}
		self._wild_kills_stored = self._wild_kills_stored or {}
		local t = Application:time()

		while self._wild_kill_triggers[1] and self._wild_kill_triggers[1] <= t do
			table.remove(self._wild_kill_triggers, 1)
		end

		if tweak_data.upgrades.wild_max_triggers_per_time <= #self._wild_kill_triggers then
			return
		end

		local trigger_cooldown = tweak_data.upgrades.wild_trigger_time or 30
		local wild_health_amount = managers.player:upgrade_value("player", "wild_health_amount", 0)
		local wild_armor_amount = managers.player:upgrade_value("player", "wild_armor_amount", 0)
		local less_health_wild_armor = managers.player:upgrade_value("player", "less_health_wild_armor", 0)
		local less_armor_wild_health = managers.player:upgrade_value("player", "less_armor_wild_health", 0)
		local less_health_wild_cooldown = managers.player:upgrade_value("player", "less_health_wild_cooldown", 0)
		local less_armor_wild_cooldown = managers.player:upgrade_value("player", "less_armor_wild_cooldown", 0)
		local missing_health_ratio = math.clamp(1 - damage_ext:health_ratio(), 0, 1)
		local missing_armor_ratio = math.clamp(1 - damage_ext:armor_ratio(), 0, 1)
		
		-- copycat version nerfs, hardcoded because lazynessssss
		if managers.player:has_category_upgrade("player", "copycat_9th_card_identifier") then
			trigger_cooldown = 6
			if wild_health_amount > 0 then
				wild_health_amount = 0.4
			end
			if wild_armor_amount > 0 then
				wild_armor_amount = 0.4
			end
		end

		if less_health_wild_armor ~= 0 and less_health_wild_armor[1] ~= 0 then
			local missing_health_stacks = math.floor(missing_health_ratio / less_health_wild_armor[1])
			wild_armor_amount = wild_armor_amount + less_health_wild_armor[2] * missing_health_stacks
		end

		if less_armor_wild_health ~= 0 and less_armor_wild_health[1] ~= 0 then
			local missing_armor_stacks = math.floor(missing_armor_ratio / less_armor_wild_health[1])
			wild_health_amount = wild_health_amount + less_armor_wild_health[2] * missing_armor_stacks
		end
		
		-- new prevention var
		local regen_pause_duration = tweak_data.upgrades.values.player.wild_temporary_regen_pause_default[1]
		
		if less_health_wild_cooldown ~= 0 and less_health_wild_cooldown[1] ~= 0 then
			local missing_health_stacks = math.floor(missing_health_ratio / less_health_wild_cooldown[1])
			trigger_cooldown = trigger_cooldown - less_health_wild_cooldown[2] * missing_health_stacks
			regen_pause_duration = regen_pause_duration - 0.025 * missing_health_stacks
		end

		if less_armor_wild_cooldown ~= 0 and less_armor_wild_cooldown[1] ~= 0 then
			local missing_armor_stacks = math.floor(missing_armor_ratio / less_armor_wild_cooldown[1])
			trigger_cooldown = trigger_cooldown - less_armor_wild_cooldown[2] * missing_armor_stacks
			regen_pause_duration = regen_pause_duration - 0.025 * missing_armor_stacks
		end
		
		-- only heal if armor or health is damaged
		local did_restore = false
		-- for some very reasonable reasons these 2 damage extension functions can return the same number but not be equal
		-- if i log these numbers they will both show up as 23 and 23, yet not be equal. and when i substract one from the other result turns up to be -7
		-- im definetly too stupid to understand why it works this way software logic wise, but why this was never an issue for OVK devs is also confusing.
		-- rounding them like this seems to fix it somehow as well. idek why, but it works, so here it is.
		local curr_armor = math.round(damage_ext:get_real_armor() * 100) / 100
		local max_armor = math.round(damage_ext:_max_armor() * 100) / 100
		if not (damage_ext:get_real_health() == damage_ext:_max_health()) or not (curr_armor == max_armor) then
			if curr_armor > 0 then
				-- dont allow wasting stacks while armor is >0
				if managers.player:has_category_upgrade("temporary", "player_wild_temporary_regen_pause") and not managers.player:has_activate_temporary_upgrade("temporary", "player_wild_temporary_regen_pause") then
					tweak_data.upgrades.values.temporary.player_wild_temporary_regen_pause[1][2] = regen_pause_duration -- reduce cooldown duration if armor/health is damaged
					managers.player:activate_temporary_upgrade("temporary", "player_wild_temporary_regen_pause")
					damage_ext:restore_health(wild_health_amount, true, false)
					damage_ext:restore_armor(wild_armor_amount)
					did_restore = true
				end
			else
				damage_ext:restore_health(wild_health_amount, true, false)
				damage_ext:restore_armor(wild_armor_amount)
				did_restore = true
			end
		end

		local trigger_time = t + math.max(trigger_cooldown, 0)
		local insert_index = #self._wild_kill_triggers

		while insert_index > 0 and trigger_time < self._wild_kill_triggers[insert_index] do
			insert_index = insert_index - 1
		end
		
		-- only add a kill based stack that actualy healed
		if did_restore then
			table.insert(self._wild_kill_triggers, insert_index + 1, trigger_time)
		end
	end
end)

-- leech deactivation cleanup
Hooks:OverrideFunction(PlayerManager, "clbk_copr_ability_ended", function (self)
	self:deactivate_temporary_upgrade("temporary", "copr_ability")

	local player_unit = self:local_player()
	local character_damage = alive(player_unit) and player_unit:character_damage()

	if character_damage then
		local health_ratio = math.round(character_damage:health_ratio() * 10000) / 10000
		local static_damage_ratio = math.round(self:upgrade_value("player", "copr_static_damage_ratio", 0) * 10000) / 10000
		local out_of_health = health_ratio < static_damage_ratio
		local risen_from_dead = self:get_property("copr_risen", false) == true

		character_damage:on_copr_ability_deactivated()

		if self._Gilza_leech_did_revive_during_effect then
			self._block_medkit_auto_revive = false
			character_damage:restore_health(character_damage:_max_health() * 0.5, true, false)
			character_damage:restore_armor(character_damage:_max_armor())
			local secs = self:upgrade_value("player", "copr_regain_cooldown_on_revives", 0)
			if secs > 0 then
				self:speed_up_grenade_cooldown(secs)
			end
			self._Gilza_leech_did_revive_during_effect = false
		elseif out_of_health or risen_from_dead then
			character_damage:force_into_bleedout(false, risen_from_dead)
		end
	end

	self:set_property("copr_risen", nil)
	managers.hud:set_copr_indicator(false)
end)

-- leech activate
Hooks:OverrideFunction(PlayerManager, "_attempt_copr_ability", function (self)
	if self:has_activate_temporary_upgrade("temporary", "copr_ability") then
		return false
	end

	local character_damage = self:local_player():character_damage()
	local duration = self:upgrade_value("temporary", "copr_ability")[2]
	local now = managers.game_play_central:get_heist_timer()

	managers.network:session():send_to_peers("sync_ability_hud", now + duration, duration)

	local is_downed = game_state_machine:verify_game_state(GameStateFilters.downed)

	self:set_property("copr_risen", is_downed)

	if is_downed then
		character_damage:revive(true)
	end

	self:activate_temporary_upgrade("temporary", "copr_ability")
	
	local expire_time = self:get_activate_temporary_expire_time("temporary", "copr_ability")
	
	managers.enemy:add_delayed_clbk("copr_ability_active", callback(self, self, "clbk_copr_ability_ended"), expire_time)
	managers.hud:activate_teammate_ability_radial(HUDManager.PLAYER_PANEL, duration)

	local bonus_health = self:upgrade_value("player", "copr_activate_bonus_health_ratio", tweak_data.upgrades.values.player.copr_activate_bonus_health_ratio[1])

	character_damage:restore_health(bonus_health)
	character_damage:set_armor(0)
	character_damage:send_set_status()

	local speed_up_on_kill_time = self:upgrade_value("player", "copr_speed_up_on_kill", 0)

	if speed_up_on_kill_time > 0 then
		local function speed_up_on_kill_func()
			managers.player:speed_up_grenade_cooldown(speed_up_on_kill_time)
		end

		self:register_message(Message.OnEnemyKilled, "speed_up_copr_ability", speed_up_on_kill_func)
	end

	character_damage:on_copr_ability_activated()

	self._copr_kill_life_leech_num = 0
	local static_damage_ratio = self:upgrade_value("player", "copr_static_damage_ratio", 0)

	managers.hud:set_copr_indicator(true, static_damage_ratio)

	if is_downed then
		self:register_message("ability_activated", "copr_risen_cooldown_key", callback(self, self, "add_copr_risen_cooldown"))
	end

	return true
end)

-- if leech self-revives, force a longer CD
Hooks:PostHook(PlayerManager, "add_copr_risen_cooldown", "Gilza_post_PlayerManager_add_copr_risen_cooldown", function(self)
	self:speed_up_grenade_cooldown(-40)
end)

-- if we deal damage, delay maniac's decay by it's decay interval
Hooks:PreHook(PlayerManager, "_update_damage_dealt", "Gilza_pre_update_damage_dealt", function(self, t, dt)
	if self._damage_dealt_to_cops_recently and self._damage_dealt_to_cops_recently > 0 then
		self._damage_dealt_to_cops_decay_t = t + (tweak_data.upgrades.cocaine_stacks_decay_t or 5)
		self._damage_dealt_to_cops_recently = 0
	end
end)

-- grab latest damage for maniac changes
Hooks:PostHook(PlayerManager, "_check_damage_to_cops", "Gilza_post_check_damage_to_cops", function(self, t, unit, damage_info)
	local player_unit = self:player_unit()

	if alive(player_unit) and not player_unit:character_damage():need_revive() and player_unit:character_damage():dead() then
		-- Nothing
	end

	if not alive(unit) or not unit:base() or not damage_info then
		return
	end

	if CopDamage.is_civilian(unit:base()._tweak_table) then
		return
	end
	
	self._damage_dealt_to_cops_recently = 0 + (damage_info.damage or 0)
end)

-- adds absorption for 9th maniac card on DS
Hooks:OverrideFunction(PlayerManager, "damage_absorption", function (self)
	local total = 0

	for _, absorption in pairs(self._damage_absorption) do
		total = total + Application:digest_value(absorption, false)
	end
	
	-- new dmg absorb bonuses for brawler
	if managers.player:has_category_upgrade("player", "damage_resist_teammates_brawler") then
		if self._gilza_brawler_teammates_nearby and self._gilza_brawler_teammates_nearby >= 1 and self:player_unit() and self:player_unit():character_damage() and (self:player_unit():character_damage():_max_health() / self:player_unit():character_damage():get_real_health()) >= 2 then
			local skill = managers.player:upgrade_value("player", "damage_resist_teammates_brawler")
			local brawler_absorb = 0
			if skill and type(skill) ~= "number" then
				brawler_absorb = skill.absorption
			end
			
			if Global.game_settings and Global.game_settings.difficulty and Global.game_settings.difficulty == "sm_wish" then
				brawler_absorb = brawler_absorb * 2
			end
			
			brawler_absorb = brawler_absorb * self._gilza_brawler_teammates_nearby
			
			total = total + brawler_absorb
		end
	end
	
	-- add more absorption for maniac on DS
	local diff_mul = 1
	if managers.player:has_category_upgrade("player", "cocaine_stack_absorption_multiplier") and Global.game_settings and Global.game_settings.difficulty and Global.game_settings.difficulty == "sm_wish" then
		diff_mul = 1.5
	end

	total = total + (self:get_best_cocaine_damage_absorption(managers.network:session():local_peer():id()) * diff_mul)
	total = managers.modifiers:modify_value("PlayerManager:GetDamageAbsorption", total)

	return total
end)

-- ex-president's new 9th card - team kill tracking. used for new armor regen time bonuses. 
Hooks:PostHook(PlayerManager, "chk_store_armor_health_kill_counter", "Gilza_post_chk_store_armor_health_kill_counter", function(self, killed_unit, variant)
	local player_unit = self:player_unit()

	if not player_unit then
		return
	end

	if CopDamage.is_civilian(killed_unit:base()._tweak_table) then
		return
	end
	
	if self:has_category_upgrade("player", "store_armor_recovery_bonus_timer") then
		self._gilza_armor_regen_bonus_timer_on_kill = (self._gilza_armor_regen_bonus_timer_on_kill or 0) - managers.player:body_armor_value("skill_store_armor_recovery_bonus_timer", nil, 0)
	end
end)

-- returns all armor stats. if we have static dodge, set armor's dodge stat to 0. static dodge itself is set in the dodge func
local gilza_orig_pm_body_armor_value = Hooks:GetFunction(PlayerManager, "body_armor_value")
Hooks:OverrideFunction(PlayerManager, "body_armor_value", function (self, category, override_value, default)
	if category == "dodge" then
		if managers.player:has_category_upgrade("player", "static_dodge_chance") then
			return 0
		else
			return gilza_orig_pm_body_armor_value(self, category, override_value, default)
		end
	else
		return gilza_orig_pm_body_armor_value(self, category, override_value, default)
	end
end)

-- report current bonus as a negative timer reduction
function PlayerManager:Gilza_new_expres_armor_regen_bonus_timer_on_kill()
	return self._gilza_armor_regen_bonus_timer_on_kill or 0
end

function PlayerManager:Gilza_new_expres_armor_regen_bonus_timer_on_kill_reset()
	self._gilza_armor_regen_bonus_timer_on_kill = 0
end

-- override tag team LOS check
local orig_attempt_tag_team = Hooks:GetFunction(PlayerManager, "_attempt_tag_team")
Hooks:OverrideFunction(PlayerManager, "_attempt_tag_team", function (self, ...)
	local success = orig_attempt_tag_team(self, ...)
	
	if not success and not self._coroutine_mgr:is_running("tag_team") then
		local player = managers.player:player_unit()
		local criminals = managers.groupai:state():all_criminals()
		if player and not table.empty(criminals) then
			local player_eye = player:camera():position()
			local player_fwd = player:camera():rotation():y()
			local tagged = nil
			local tag_distance = managers.player:upgrade_value("player", "tag_team_base").distance * 100			
			for u_key, u_data in pairs(criminals) do
				local unit = u_data.unit
				if alive(unit) and unit:movement() then
					if mvector3.distance_sq(player_eye, unit:movement():m_pos()) < tag_distance * tag_distance then
						local cam_fwd = player_fwd
						local vec = unit:movement():m_pos() - player_eye
						local dis = mvector3.normalize(vec)
						local max_angle = math.max(8, math.lerp(10, 30, dis / 1200))
						local angle = vec:angle(cam_fwd)
						if angle < max_angle or math.abs(max_angle - angle) < 10 then
							tagged = unit
							break
						end				
					end
				end
			end
			if tagged and not self._coroutine_mgr:is_running("tag_team") then
				self:add_coroutine("tag_team", PlayerAction.TagTeam, tagged, player)
				return true
			end			
		end
	end
	
	return success
end)

-- before activating PECM, set it's duration based on game state (stealth/loud). hardcoded duration because lazynessssss
Hooks:PreHook(PlayerManager, "_attempt_pocket_ecm_jammer", "Gilza_attempt_pocket_ecm_jammer", function(self)
	if managers.groupai and not managers.groupai:state():whisper_mode() then
		tweak_data.upgrades.values.player.pocket_ecm_jammer_base[1].duration = 9
	else
		tweak_data.upgrades.values.player.pocket_ecm_jammer_base[1].duration = 6
	end
end)

function PlayerManager:Gilza_add_gambler_new_dodge(amount)
	self._gilza_gambler_new_dodge = (self._gilza_gambler_new_dodge or 0) + amount
	if self._gilza_gambler_new_dodge < 0 then
		self._gilza_gambler_new_dodge = 0
	end
	if self._gilza_gambler_new_dodge > 0.35 then
		self._gilza_gambler_new_dodge = 0.35
	end
end

function PlayerManager:Gilza_new_gambler_triggered(heal_gamble)
	self._gilza_new_gambler_activated_recently = true
	DelayedCalls:Add("Gilza_new_gambler_trigger_deactivate", 2, function(self) -- detemines for how long icon will have effect color and flash if its a jackpot
		managers.player._gilza_new_gambler_activated_recently = false
	end)
	
	self._gilza_new_gambler_recent_effect = heal_gamble.effect
	self._gilza_new_gambler_recent_is_jackpot = heal_gamble.jackpot
end

-- ui and sound updates
local new_gambler_jackpoint_flash_cycle = 0
local jackpot_announced = false
function PlayerManager:Gilza_new_gambler_recursive_updater()
	
	local player_unit = self:player_unit()
	
	local info_hud = managers.hud:script(PlayerBase.PLAYER_INFO_HUD_PD2)
	local icon = info_hud.panel:child("Gilza_new_gambler_GUI_icon")

	if alive(player_unit) then
		
		if self._gilza_new_gambler_activated_recently then -- first 1 second manager
			-- color
			if self._gilza_new_gambler_recent_effect == "add" then
				icon:set_color(Color(1, 0.06, 0.65, 0.27)) -- prettier green
			elseif self._gilza_new_gambler_recent_effect == "remove" then
				icon:set_color(Color(1, 0.73, 0.24, 0)) -- prettier red
			else
				icon:set_color(Color(0.9, 1, 1, 1)) -- full white
			end
			
			-- jackpot flash
			if self._gilza_new_gambler_recent_is_jackpot then
				if not jackpot_announced then
					player_unit:sound():play("perkdeck_activate", nil, false)
					jackpot_announced = true
				end
				
				new_gambler_jackpoint_flash_cycle = new_gambler_jackpoint_flash_cycle + 1
				
				if new_gambler_jackpoint_flash_cycle < 4 then
					icon:set_visible(false)
				else
					icon:set_visible(true)
				end
				
				if new_gambler_jackpoint_flash_cycle == 7 then
					new_gambler_jackpoint_flash_cycle = 0
				end
			else
				icon:set_visible(true)
			end
			
			if self:has_category_upgrade("player", "loose_ammo_add_dodge_amount") then
				self._Gilza_new_gambler_dodge_counter_GUI:set_visible(true)
				local text = (self._gilza_gambler_new_dodge or 0) * 100
				self._Gilza_new_gambler_dodge_counter_GUI:set_text(tostring(text).." %")
				self._Gilza_new_gambler_dodge_counter_GUI:set_outlines_visible(true)
				self._Gilza_new_gambler_dodge_counter_GUI:show()
			end
			
		else -- other time
			icon:set_visible(true)
			if self:has_activate_temporary_upgrade("temporary", "loose_ammo_restore_health") then
				jackpot_announced = false
				icon:set_color(Color(1, 1, 1, 1)) -- low transperancy while on cooldown
			else
				icon:set_color(Color(0.2, 1, 1, 1)) -- active white icon indicating cooldown
			end
		end
	else
		if icon then
			icon:set_visible(false)
		end
	end
	
	DelayedCalls:Add("Gilza_new_gambler_recursive_updater", 0.05, function(self)
		managers.player:Gilza_new_gambler_recursive_updater()
	end)
end

function PlayerManager:Gilza_ex_pres_recovery_bonus_updater()
	
	local player_unit = self:player_unit()
	local info_hud = managers.hud:script(PlayerBase.PLAYER_INFO_HUD_PD2)
	local icon = info_hud and info_hud.panel:child("Gilza_new_expres_GUI_icon")
	
	if player_unit and alive(player_unit) then
		
		local lowest_allowed = self:upgrade_value("player", "store_armor_recovery_bonus_timer", 4)
		local potential_timer = math.max(tweak_data.player.damage.REGENERATE_TIME + self:Gilza_new_expres_armor_regen_bonus_timer_on_kill(), lowest_allowed)
		self._Gilza_new_expres_recovery_bonus_GUI:set_visible(true)
		self._Gilza_new_expres_recovery_bonus_GUI:set_text(string.format("%.2f", potential_timer))
		self._Gilza_new_expres_recovery_bonus_GUI:set_outlines_visible(true)
		self._Gilza_new_expres_recovery_bonus_GUI:show()
		
		if icon then
			icon:set_visible(true)
			local color = math.lerp(Color(1, 0.06, 0.65, 0.27), Color(1, 1, 1, 1), (potential_timer - lowest_allowed) / (tweak_data.player.damage.REGENERATE_TIME - lowest_allowed))
			icon:set_color(color)
		end
		
	else
		
		if icon then
			icon:set_visible(false)
		end
		self._Gilza_new_expres_recovery_bonus_GUI:set_text("?")
		self._Gilza_new_expres_recovery_bonus_GUI:set_visible(false)
		self._Gilza_new_expres_recovery_bonus_GUI:set_outlines_visible(false)
		
	end
	
	DelayedCalls:Add("Gilza_ex_pres_recovery_bonus_updater", 0.05, function(self)
		managers.player:Gilza_ex_pres_recovery_bonus_updater()
	end)
end

-- ui/sound updates + bounty target finder/activator
local new_hitman_bounty_notifier_flash_cycle = 0
function PlayerManager:Gilza_new_hitman_recursive_updater()
	
	self._gilza_hitman_has_active_bounty = self._gilza_hitman_has_active_bounty or false
	self._gilza_hitman_bounty_target = self._gilza_hitman_bounty_target or false
	self._gilza_hitman_bounty_cooldown_end = self._gilza_hitman_bounty_cooldown_end or 0
	self._gilza_death_dance = self._gilza_death_dance or 0
	self._gilza_death_dance_next_kill_expected_at = self._gilza_death_dance_next_kill_expected_at or 0
	self._gilza_hitman_bounty_received_at = self._gilza_hitman_bounty_received_at or 0
	
	local player_unit = managers.player:player_unit()
	
	if player_unit and alive(player_unit) and self:has_category_upgrade("temporary", "player_bounty_hunter") and not self._gilza_hitman_has_active_bounty and Application:time() >= self._gilza_hitman_bounty_cooldown_end then
		
		local enemies = World:find_units_quick(player_unit, "sphere", player_unit:position(), 2500, managers.slot:get_mask("enemies"))
		if enemies and #enemies > 0 then
			
			local prefered_bounty = false
			local prefered_min_dist = 900
			local prefered_max_dist = 1800
			local middle_dist = prefered_min_dist + (prefered_max_dist - prefered_min_dist * 0.5)
			local best_dist = 99999999
			for i, enemy in pairs(enemies) do
				local function is_enemy_enemy()
					if not enemy or not player_unit or not player_unit:movement() or not enemy:movement() or not player_unit:movement():team() or not enemy:movement():team() then
						return false
					end
					if enemy:brain()._current_logic_name == "trade" then
						return false
					end
					return player_unit:movement():team().foes[enemy:movement():team().id] and true or false
				end
				
				if alive(enemy) and is_enemy_enemy() then
					
					local dist = mvector3.distance(enemy:position(), player_unit:position())

					if dist > prefered_min_dist and dist < prefered_max_dist then
						if (middle_dist - dist) < best_dist then
							best_dist = dist
							prefered_bounty = enemy
						elseif not prefered_bounty then
							prefered_bounty = enemy
						end
					else
						if dist > prefered_max_dist and not prefered_bounty then
							prefered_bounty = enemy
						elseif dist < prefered_min_dist and not prefered_bounty then
							prefered_bounty = enemy
						end
					end
					
				end
			end
			
			if prefered_bounty then
				self._gilza_hitman_bounty_target = prefered_bounty
				prefered_bounty:contour():add("generic_interactable_selected", false)
				self._gilza_hitman_has_active_bounty = true
				self._gilza_hitman_bounty_received_at = Application:time()
			end
		
		end
		
	end
	
	if managers.player:has_category_upgrade("temporary", "death_dance_combo_invulnerability") then
		if self._gilza_death_dance >= 1 and self._gilza_death_dance_next_kill_expected_at - Application:time() <= -0.3 then
			self._gilza_death_dance = 0
			self._gilza_death_dance_next_kill_expected_at = -1
		end
		
		if managers.player._Gilza_new_hitman_combo_counter_GUI then
			if managers.player:has_activate_temporary_upgrade("temporary", "death_dance_combo_invulnerability") then
				if Application:time() > self._gilza_death_dance_invuln_end then
					managers.player._Gilza_new_hitman_combo_counter_GUI:set_text("") -- invuln end CD
					managers.player._Gilza_new_hitman_combo_counter_GUI:set_color(Color(1, 1, 0, 0))
				else
					managers.player._Gilza_new_hitman_combo_counter_GUI:set_text("") -- active invuln skull
					managers.player._Gilza_new_hitman_combo_counter_GUI:set_color(Color(1, 0, 0.5, 0.9))
				end
			else
				managers.player._Gilza_new_hitman_combo_counter_GUI:set_text(tostring(self._gilza_death_dance).."x")
				if self._gilza_death_dance > 0 then
					managers.player._Gilza_new_hitman_combo_counter_GUI:set_color(Color(1, 1, 1, 0))
				else
					managers.player._Gilza_new_hitman_combo_counter_GUI:set_color(Color(1, 1, 1, 1))
				end
			end
			managers.player._Gilza_new_hitman_combo_counter_GUI:set_visible(true)
		end
	end
	
	if managers.player:has_category_upgrade("temporary", "player_bounty_hunter") then
		local info_hud = managers.hud:script(PlayerBase.PLAYER_INFO_HUD_PD2)
		local icon = info_hud.panel:child("Gilza_new_hitman_GUI_icon")
		
		if icon then
			if managers.player:has_activate_temporary_upgrade("temporary", "player_bounty_hunter") then
				icon:set_visible(true)
				icon:set_color(Color(1, 0.06, 0.65, 0.27))
			else
				if self._gilza_hitman_has_active_bounty then
					if (self._gilza_hitman_bounty_received_at + 3) > Application:time() then
						new_hitman_bounty_notifier_flash_cycle = new_hitman_bounty_notifier_flash_cycle + 1
						icon:set_color(Color(0.9, 1, 1, 1))
						if new_hitman_bounty_notifier_flash_cycle < 4 then
							icon:set_visible(false)
						else
							icon:set_visible(true)
						end
						if new_hitman_bounty_notifier_flash_cycle == 7 then
							new_hitman_bounty_notifier_flash_cycle = 0
						end
					else
						new_hitman_bounty_notifier_flash_cycle = 0
						icon:set_visible(true)
						icon:set_color(Color(0.9, 1, 1, 1))
					end
				else
					icon:set_visible(true)
					icon:set_color(Color(0.2, 1, 1, 1))
				end
			end
		end
		
		if self._gilza_hitman_has_active_bounty then
			local is_alive = alive(self._gilza_hitman_bounty_target) and not self._gilza_hitman_bounty_target:character_damage():dead()
			local is_enemy = is_alive and self._gilza_hitman_bounty_target:brain():is_hostile()
			local too_long_since_bounty_received = ((self._gilza_hitman_bounty_received_at + 40) < Application:time())
			if too_long_since_bounty_received or not is_alive or not is_enemy then
				local extension = 40
				if too_long_since_bounty_received then
					extension = 10
					if is_alive then
						managers.player._gilza_hitman_bounty_target:contour():remove("generic_interactable_selected" , false)
					end
				end
				managers.player._gilza_hitman_bounty_cooldown_end = Application:time() + extension
				managers.player._gilza_hitman_has_active_bounty = false
			end
		end
		
	end

	DelayedCalls:Add("Gilza_new_hitman_recursive_updater", 0.05, function(self)
		managers.player:Gilza_new_hitman_recursive_updater()
	end)
end

-- updated the way health to armor conversion is calculated with anarchist/speed junkie deck to make it work properly
Hooks:OverrideFunction(PlayerManager, "body_armor_skill_addend", function (self, override_armor)
	local addend = 0
	addend = addend + self:upgrade_value("player", tostring(override_armor or managers.blackmarket:equipped_armor(true, true)) .. "_armor_addend", 0)

	if self:has_category_upgrade("player", "armor_increase") then
		local default_health = (PlayerDamage._HEALTH_INIT + self:health_skill_addend())
		local health_multiplier = self:health_skill_multiplier()
		local anarch_health_decrease = self:upgrade_value("player", "health_decrease", 0)
		
		local perk_health_update = default_health - default_health * (1 - anarch_health_decrease)
		local skills_health_update = (health_multiplier + anarch_health_decrease) * default_health - default_health
		
		addend = addend + (perk_health_update + skills_health_update) * self:upgrade_value("player", "armor_increase", 1)
	end

	addend = addend + self:upgrade_value("team", "crew_add_armor", 0)

	return addend
end)

-- speed junkie updater. affects current stack count and UI/sounds. p.s. this shit is a mess and needs a re-write lmao
local spike_flash_timer = 0
function PlayerManager:Gilza_update_junkie()
	
	-- update at a stable "tickrate" of 20 times a second
	if self._Gilza_junkie and self._Gilza_junkie.should_update_at and Application:time() > self._Gilza_junkie.should_update_at then
		self._Gilza_junkie.should_update_at = Application:time() + 0.05
	else
		return
	end
	
	local info_hud = managers.hud and managers.hud:script(PlayerBase.PLAYER_INFO_HUD_PD2)
	local icon = info_hud and info_hud.panel:child("Gilza_speed_junkie_GUI_icon")
	
	-- HUD visibility and player_unit sanity check
	if not (self:player_unit() and alive(self:player_unit())) then
		if info_hud and icon then
			icon:set_visible(false)
			if self._Gilza_junkie_counter_GUI and self._Gilza_junkie_counter_GUI.set_visible then
				self._Gilza_junkie_counter_GUI:set_visible(false)
			end
		end
		return
	else
		if info_hud and icon then
			icon:set_visible(true)
			if self._Gilza_junkie_counter_GUI and self._Gilza_junkie_counter_GUI.set_visible then
				self._Gilza_junkie_counter_GUI:set_visible(true)
			end
		end
	end
	
	local current_state = self:get_current_state()
	local current_state_name = self:current_state()
	local damage_ext = self:player_unit():character_damage()
	
	if current_state and not current_state:_interacting() then
		
		-- if user was typing in chat within last x seconds prevent drop beyond 65. also prevent abusing this for armor regen
		if (self._Gilza_junkie.last_interacted_with_chat + 2) > Application:time() and (math.floor(damage_ext:_max_armor() * 1000) == math.floor(damage_ext:get_real_armor() * 1000)) then
			
			if self._Gilza_junkie.adrenaline < 65 then
				-- freeze at 65 or bellow
				if math.abs(65 - self._Gilza_junkie.adrenaline) < 0.4 then
					self._Gilza_junkie.adrenaline = 65
				end
				self._Gilza_junkie.ticks_in_air = 0
			elseif self._Gilza_junkie.adrenaline > 65 then
				self._Gilza_junkie.adrenaline = self._Gilza_junkie.adrenaline - 0.4
			end
			
		elseif current_state_name == "standard" or current_state_name == "carry" then -- speed and movement state related updates
			
			if alive(self:local_player()) and current_state._get_max_walk_speed then
				
				-- if we are in air, mostly from jumping, deplete really slowly for the first second, afterwards freeze
				if current_state._state_data.in_air then
					self._Gilza_junkie.ticks_in_air = self._Gilza_junkie.ticks_in_air + 1
					if self._Gilza_junkie.adrenaline > 0 then
						if self._Gilza_junkie.ticks_in_air < 20 then
							self._Gilza_junkie.adrenaline = self._Gilza_junkie.adrenaline - 0.1
						end
					end
					self._Gilza_junkie.ticks_since_motionless = 0
				else
					self._Gilza_junkie.ticks_in_air = 0
				end
				
				-- go up or down if we move or dont
				if current_state._moving and not current_state._state_data.in_air then
					
					-- update stacks based on movement speed
					local player_speed = current_state:_get_max_walk_speed(self:player_timer():time(),false)
					local junkie_power_adust_mul = player_speed / 565 -- speed value where you dont loose the meter
					local junkie_adjustment = -0.55 + (0.55 * junkie_power_adust_mul)
					self._Gilza_junkie.adrenaline = self._Gilza_junkie.adrenaline + junkie_adjustment
					
					self._Gilza_junkie.ticks_since_motionless = 0
				
				elseif not current_state._moving and not current_state._state_data.in_air then
					
					-- if we dont't move start depleting stacks
					self._Gilza_junkie.ticks_since_motionless = self._Gilza_junkie.ticks_since_motionless + 1
					if self._Gilza_junkie.adrenaline > 0 then
						-- first 1 second of not moving deplete at stable rate, later speed up
						if self._Gilza_junkie.ticks_since_motionless <= 20 then
							self._Gilza_junkie.adrenaline = self._Gilza_junkie.adrenaline - 0.3
						else
							self._Gilza_junkie.adrenaline = self._Gilza_junkie.adrenaline - (self._Gilza_junkie.ticks_since_motionless * 0.015)
						end
					end
					
				end
				
			end
			
		elseif current_state_name == "arrested" or current_state_name == "tased" or current_state_name == "player_turret" or current_state_name == "bipod" then
			
			-- player states where we loose stucks, but not that quickly
			if self._Gilza_junkie.adrenaline > 0 then
				self._Gilza_junkie.adrenaline = self._Gilza_junkie.adrenaline - 0.06
			end
			
		elseif current_state_name == "jerry1" or current_state_name == "jerry2" then -- parachuting
			
			if self._Gilza_junkie.adrenaline < 90 then
				self._Gilza_junkie.adrenaline = self._Gilza_junkie.adrenaline + 0.4
			else
				self._Gilza_junkie.adrenaline = 90
			end
			
		elseif current_state_name == "driving" then
		
			if math.abs(65 - self._Gilza_junkie.adrenaline) < 0.4 then
				self._Gilza_junkie.adrenaline = 65
			elseif self._Gilza_junkie.adrenaline < 65 then
				self._Gilza_junkie.adrenaline = self._Gilza_junkie.adrenaline + 0.4
			elseif self._Gilza_junkie.adrenaline > 65 then
				self._Gilza_junkie.adrenaline = self._Gilza_junkie.adrenaline - 0.4
			end
			
		else -- loose stacks, mostly on downs
			self._Gilza_junkie.adrenaline = 0
		end
		
		-- clear existing exhaustion after x seconds
		if self._Gilza_junkie.is_exhausted and (self._Gilza_junkie.is_exhausted_since + 4) < Application:time() then
			self._Gilza_junkie.is_exhausted = false
			self._Gilza_junkie.is_exhausted_since = 0
			self._Gilza_junkie.last_exhaust_end = Application:time()
		elseif self._Gilza_junkie.is_exhausted then
			current_state._unit:movement():_change_stamina(-999999)
		end
		
		-- apply exhaust if stacks are high for long enough
		if self._Gilza_junkie.adrenaline > 90 and not self._Gilza_junkie.has_spike then
			
			icon:animate(info_hud.flash_icon, 999999)
			self._Gilza_junkie.ticks_at_high_stacks = self._Gilza_junkie.ticks_at_high_stacks + 1
			
			-- if we reach and maintain high stacks for over 4 seconds apply exhaustion and drain stamina
			if self._Gilza_junkie.ticks_at_high_stacks >= 80 and not self._Gilza_junkie.is_exhausted then
				
				local function exhaust_player()
					self._Gilza_junkie.adrenaline = self._Gilza_junkie.adrenaline * math.random(200,350)/1000 -- rand value between 0.2 and 0.35
					if current_state._unit and alive(current_state._unit) and current_state._unit:movement() then
						self._Gilza_junkie.is_exhausted = true
						self._Gilza_junkie.is_exhausted_since = Application:time()
						self._Gilza_junkie.last_sprint_exhaust_hurt = 0
						current_state._unit:movement():_change_stamina(-999999)
					end
				end
				
				if self:has_category_upgrade("player", "speed_junkie_last_sprint") and self:player_unit():movement():running() then
					local skill = self:upgrade_value("player", "speed_junkie_last_sprint", 0)
					local dmg = -0.1
					local delay = 0.1
					if skill and type(skill) ~= "number" then
						dmg = skill.damage
						delay = skill.damage_tick_delay
					end
					if damage_ext:get_real_health() >= 0.02 then
						if (damage_ext:get_real_health() + dmg) <= 0 and (Application:time() > self._Gilza_junkie.last_sprint_exhaust_hurt) then
							damage_ext:restore_health((damage_ext:get_real_health() - 0.01) * -1, true) -- prevent player health from going bellow 0
							exhaust_player()
						else
							if Application:time() > self._Gilza_junkie.last_sprint_exhaust_hurt then
								damage_ext:restore_health(dmg, true)
								self._Gilza_junkie.last_sprint_exhaust_hurt = Application:time() + delay -- if damage is dealt too frequently the red flash on the screen doesnt happen, which is bad feedback, however this way there's potential for player to avoid taking some damage, which is tbh probably fine
							end
						end
					else
						exhaust_player()
					end
				else
					exhaust_player()
				end
			end
		
		elseif self._Gilza_junkie.adrenaline <= 90 or self._Gilza_junkie.has_spike then
			self._Gilza_junkie.ticks_at_high_stacks = 0
		end
			
		-- spike eligibility
		if self._Gilza_junkie.adrenaline > 70 and not self._Gilza_junkie.is_eligible_for_spike and not self._Gilza_junkie.has_spike then
			self._Gilza_junkie.ticks_in_spike_range = self._Gilza_junkie.ticks_in_spike_range + 1
			if self._Gilza_junkie.ticks_in_spike_range >= 1000 then -- 50 seconds total
				self._Gilza_junkie.is_eligible_for_spike = true
			end
		end
		
		-- anims
		if self._Gilza_junkie_adrenaline_spike then
			icon:animate(info_hud.flash_icon, 999999)
		else
			icon:stop()
		end
		
	end
	
	-- avoid going below 0 and over 100
	if self._Gilza_junkie.adrenaline < 0 then
		self._Gilza_junkie.adrenaline = 0
	elseif self._Gilza_junkie.adrenaline > 100 then
		self._Gilza_junkie.adrenaline = 100
	end
	
	-- no huge boosts in stealth
	if self._Gilza_junkie.adrenaline >= 25 and managers.groupai and managers.groupai:state():whisper_mode() then
		self._Gilza_junkie.adrenaline = 25
	end
	
	-- adrenaline spike stuff
	if self._Gilza_junkie.has_spike then
		self._Gilza_junkie.adrenaline = 999 -- always at 999 during a spike
		self._Gilza_junkie.is_exhausted = false
		-- maintain max stamina during a spike
		if current_state._unit and alive(current_state._unit) and current_state._unit:movement() then
			current_state._unit:movement():_change_stamina(999999)
		end
		self._Gilza_junkie.is_eligible_for_spike = false
		self._Gilza_junkie.ticks_in_spike_range = 0
		
		-- after spike is complete remove eligibility, reset values, and apply harsher version of exhaustion
		if self._Gilza_junkie.spike_started_at and (self._Gilza_junkie.spike_started_at + 12) <  Application:time() then
			self._Gilza_junkie.has_spike = false
			self._Gilza_junkie.adrenaline = math.random(1200,2400)/100
			self._Gilza_junkie.is_exhausted = true
			self._Gilza_junkie.is_exhausted_since = Application:time() - 2
			if alive(current_state._unit) and current_state._unit:movement() then
				current_state._unit:movement():_change_stamina(-999999)
			end
		end
	end
	
	-- HUD/GUI adjustments: element goes from white to yelow then to green then to red; blue for the spike
	if self._Gilza_junkie.has_spike then -- adrenaline spike
		-- spike will flash from blue to white color to indicate the "FUCKING RUN" feeling
		spike_flash_timer = spike_flash_timer + 1
		if spike_flash_timer >= 4 then
			self._Gilza_junkie_counter_GUI:set_color(Color(1, 1, 1, 1))
			icon:set_color(Color(1, 1, 1, 1))
			if spike_flash_timer >= 5 then
				spike_flash_timer = 0
			end
		else
			self._Gilza_junkie_counter_GUI:set_color(Color(1, 0.1, 0.4, 0.84))
			icon:set_color(Color(1, 0.1, 0.4, 0.84))
		end
	elseif self._Gilza_junkie.is_exhausted then -- dark purple if we have the high meter debuff
		self._Gilza_junkie_counter_GUI:set_color(Color(1, 0.6, 0, 0.6))
		icon:set_color(Color(1, 0.6, 0, 0.6))
	elseif current_state:_interacting() then -- black if we are interacting
		self._Gilza_junkie_counter_GUI:set_color(Color(0.1, 1, 1, 1))
		icon:set_color(Color(0.1, 1, 1, 1))
	elseif self:has_category_upgrade("player", "speed_junkie_last_sprint") and self:player_unit():movement():running() and self._Gilza_junkie.ticks_at_high_stacks >= 80 then -- exhaust flash while sprinting
		-- flash from red to purple to white to indicate the upcoming exhaust
		spike_flash_timer = spike_flash_timer + 1
		if spike_flash_timer <= 1 then
			self._Gilza_junkie_counter_GUI:set_color(Color(1, 1, 1, 1))
			icon:set_color(Color(1, 1, 1, 1))
		elseif spike_flash_timer <= 4 then
			self._Gilza_junkie_counter_GUI:set_color(Color(1, 1, 0, 0))
			icon:set_color(Color(1, 1, 0, 0))
		else
			self._Gilza_junkie_counter_GUI:set_color(Color(1, 0.6, 0, 0.6))
			icon:set_color(Color(1, 0.6, 0, 0.6))
			if spike_flash_timer >= 9 then
				spike_flash_timer = 0
			end
		end
	elseif self._Gilza_junkie.adrenaline < 38 then -- white to yellow
		local color = math.lerp(Color(1, 1, 1, 1), Color(1, 1, 1, 0.4), self._Gilza_junkie.adrenaline / 42)
		self._Gilza_junkie_counter_GUI:set_color(color)
		icon:set_color(color)
	elseif self._Gilza_junkie.adrenaline < 90 then -- yellow to green
		local color = math.lerp(Color(1, 1, 1, 0.4), Color(1, 0, 1, 0), (self._Gilza_junkie.adrenaline - 42) / 54)
		self._Gilza_junkie_counter_GUI:set_color(color)
		icon:set_color(color)
	else -- red
		self._Gilza_junkie_counter_GUI:set_color(Color(1, 1, 0, 0))
		icon:set_color(Color(1, 1, 0, 0))
	end
	
	-- set text for UI. remove decimal for 0, 100 and 999, cause it looks prettier this way. otherwise only use 1 decimal number
	local text = "0"
	if self._Gilza_junkie.adrenaline ~= 100 and self._Gilza_junkie.adrenaline ~= 0 and self._Gilza_junkie.adrenaline ~= 999 then
		text = string.format("%.1f", self._Gilza_junkie.adrenaline)
	else
		text = tostring(self._Gilza_junkie.adrenaline)
	end
	self._Gilza_junkie_counter_GUI:set_text(text)
	self._Gilza_junkie_counter_GUI:set_outlines_visible(true)
	self._Gilza_junkie_counter_GUI:show()
	
end

-- guardian init
function PlayerManager:Gilza_start_guardian_tracking()
	if not self.Gilza_guardian_area then
		self.Gilza_guardian_area = {
			position = Vector3(0,0,0),
			is_active = false,
			radius = managers.player:upgrade_value("player", "guardian_area_range", 100),
			is_player_inside = false,
			last_attended_time = 0
		}
	end
	self:Gilza_guardian_recursive_updater()
	self:Gilza_guardian_recursive_healing()
end

-- constant checks related to the guardian deck. various guardian timers are hard coded here instead of upgradestweaks cause lazynesssssss
function PlayerManager:Gilza_guardian_recursive_updater()
	
	local player_unit = self:player_unit()
	local area = self.Gilza_guardian_area
	
	local info_hud = managers.hud:script(PlayerBase.PLAYER_INFO_HUD_PD2)
	local icon = info_hud.panel:child("Gilza_guardian_GUI_icon")

	if alive(player_unit) then
		
		-- passive are activation vars
		self._gilza_is_moving = player_unit:movement() and player_unit:movement()._current_state and player_unit:movement()._current_state._moving
		if not self._gilza_is_moving and not self._gilza_stopped_moving then
			self._gilza_stopped_moving = true
			self._gilza_stopped_moving_at = Application:time()
		elseif self._gilza_is_moving then
			self._gilza_stopped_moving = false
		end
		
		local function get_ricochet_text()
			if not managers.player:has_category_upgrade("player", "guardian_heavy_armor_ricochet") then
				return ""
			end
			local base_chance_mul = self:upgrade_value("player", "guardian_heavy_armor_ricochet", 0)
			local remote_pickup_bonus_mul = (self.Gilza_is_guardian_zone_active and self._gilza_guardian_remotepickups.last_total > 0 and self._gilza_guardian_remotepickups.last_total or 0) * 0.2
			local required_roll = math.floor(managers.player:player_unit():character_damage():_raw_max_armor()) * (base_chance_mul + remote_pickup_bonus_mul) * 0.01
			required_roll = math.min(required_roll,1)
			return string.format("%.1f", required_roll*100).."%"
		end
		
		-- if area is active, check how far away player is, and update that info. remove zone is far away for long
		if area.is_active then
			-- set vertical axis for both positions to 0 to make this area effectively an endless vertical cylinder instead of a sphere
			local player_pos = mvector3.copy(player_unit:position())
			player_pos = Vector3(player_pos.x,player_pos.y,0)
			local area_pos = Vector3(area.position.x,area.position.y,0)
			
			if mvector3.distance(player_pos, area_pos) <= area.radius then
				area.is_player_inside = true
				area.last_attended_time = Application:time()
				
				icon:set_visible(true)
				icon:set_color(Color(1, 0.06, 0.65, 0.27))
				
				self._Gilza_guardian_counter_GUI:set_text(get_ricochet_text())
				self._Gilza_guardian_counter_GUI:set_visible(true)
				self._Gilza_guardian_counter_GUI:set_outlines_visible(true)
				self._Gilza_guardian_counter_GUI:show()
				self._Gilza_guardian_counter_GUI:set_color(Color(1, 1, 1, 1))
			else
				area.is_player_inside = false
				
				icon:set_color(Color(0.2, 0.06, 0.65, 0.27)) -- low ui transperancy while ouside the area, which is still active
				
				self._Gilza_guardian_counter_GUI:set_text(get_ricochet_text())
				self._Gilza_guardian_counter_GUI:set_visible(true)
				self._Gilza_guardian_counter_GUI:set_outlines_visible(false)
				self._Gilza_guardian_counter_GUI:show()
				self._Gilza_guardian_counter_GUI:set_color(Color(0.2, 1, 1, 1)) -- low ui transperancy while ouside the area, which is still active
			end
			if not area.is_player_inside and (Application:time() - area.last_attended_time) >= 8 then
				area.is_active = false
				self._gilza_guardian_remotepickups.last_total = 0
				
				icon:set_color(Color(0.2, 0.73, 0.24, 0))
				self._Gilza_guardian_counter_GUI:set_text(get_ricochet_text())
				self._Gilza_guardian_counter_GUI:set_outlines_visible(false)
				self._Gilza_guardian_counter_GUI:set_visible(true)
			end
		else
			if (Application:time() - area.last_attended_time) >= 16 then
				icon:set_visible(true)
				icon:set_color(Color(0.2, 1, 1, 1))
				self._Gilza_guardian_counter_GUI:set_text(get_ricochet_text())
				self._Gilza_guardian_counter_GUI:set_outlines_visible(false)
				self._Gilza_guardian_counter_GUI:set_visible(true)
				self._Gilza_guardian_counter_GUI:set_color(Color(0.2, 1, 1, 1))
			else
				icon:set_visible(true)
				icon:set_color(Color(0.2, 0.73, 0.24, 0))
				self._Gilza_guardian_counter_GUI:set_text(get_ricochet_text())
				self._Gilza_guardian_counter_GUI:set_outlines_visible(false)
				self._Gilza_guardian_counter_GUI:set_visible(true)
				self._Gilza_guardian_counter_GUI:set_color(Color(0.2, 1, 1, 1))
			end
		end
		
		-- if inactive and away for long enough, create area passively
		if not area.is_active and (Application:time() - area.last_attended_time) >= 16 then
			if self._gilza_stopped_moving and (Application:time() - self._gilza_stopped_moving_at) >= managers.player:upgrade_value("player", "guardian_area_passive_activation_timer", 10) then
				area.position = player_unit:position()
				area.is_active = true
				area.is_player_inside = true
				area.last_attended_time = Application:time()
				
				icon:set_visible(true)
				icon:set_color(Color(1, 0.06, 0.65, 0.27))
				player_unit:sound():play("perkdeck_activate", nil, false)
			end
		end
	else
		-- clear area info if player is dead or unit is somehow else unavailable
		area.position = Vector3(0,0,0)
		area.is_active = false
		area.radius = managers.player:upgrade_value("player", "guardian_area_range", 100)
		area.is_player_inside = false
		area.last_attended_time = 0
		
		if icon then
			icon:set_visible(false)
		end
	end
	
	DelayedCalls:Add("Gilza_guardian_recursive_updater", 0.1, function(self)
		managers.player:Gilza_guardian_recursive_updater()
	end)
end

-- passive healing while inside of the guardian zone
function PlayerManager:Gilza_guardian_recursive_healing()
	
	local heal_delay = 2 -- in seconds
	local player_unit = self:player_unit()
	
	if self:Gilza_is_player_in_guardian_zone() then
		if alive(player_unit) then
			local heal = managers.player:upgrade_value("player", "guardian_area_passive_health_regen", 0)
			player_unit:character_damage():restore_health(heal, true)
		end
	else
		-- if player is not inside of the zone, update loop more often, to avoid a few secs of delay before heal begins if we enter a zone again
		heal_delay = 0.05
	end
	
	DelayedCalls:Add("Gilza_guardian_recursive_heal_loop", heal_delay, function(self)
		managers.player:Gilza_guardian_recursive_healing()
	end)
end

function PlayerManager:Gilza_is_player_in_guardian_zone()
	return self.Gilza_guardian_area.is_player_inside
end

function PlayerManager:Gilza_is_guardian_zone_active()
	return self.Gilza_guardian_area.is_active
end

-- add 1 ammo box refil to a singular weapon. has to be seprated between guns because bows' pickups exist
function PlayerManager:Gilza_guardian_remote_ammo_pickup(weapon_index)
	self._gilza_guardian_remotepickups.amount[weapon_index] = (self._gilza_guardian_remotepickups.amount[weapon_index] or 0) + 1
end

-- actual ammo refil and new buff
local CABLE_TIE_GET_CHANCE = 0.2
local CABLE_TIE_GET_AMOUNT = 1
function PlayerManager:Gilza_guardian_remote_ammo_refil()
	
	if not (self:player_unit() and alive(self:player_unit())) then
		return
	end
	
	local inventory = self:player_unit():inventory()
	
	if not self:player_unit():character_damage():dead() and inventory then
		local available_selections = {}
		for i, weapon in pairs(inventory:available_selections()) do
			if inventory:is_equipped(i) then
				table.insert(available_selections, 1, weapon)
			else
				table.insert(available_selections, weapon)
			end
		end
		
		for _, weapon in ipairs(available_selections) do
			for i=1, (self._gilza_guardian_remotepickups.amount[weapon.unit:base():selection_index()] or 0) do
				weapon.unit:base():add_ammo(1)
			end
		end
		
		for id, weapon in pairs(inventory:available_selections()) do
			managers.hud:set_ammo_amount(id, weapon.unit:base():ammo_info())
		end
		
		for i=1, self._gilza_guardian_remotepickups.amount.total do
			
			local grenade_tweak = tweak_data.blackmarket.projectiles[managers.blackmarket:equipped_grenade()]
			local may_find_grenade = not grenade_tweak.base_cooldown and managers.player:has_category_upgrade("player", "regain_throwable_from_ammo")
			
			if may_find_grenade then
				local data = managers.player:upgrade_value("player", "regain_throwable_from_ammo", nil)

				if data and not managers.player:got_max_grenades() then
					managers.player:add_coroutine("regain_throwable_from_ammo", PlayerAction.FullyLoaded, managers.player, data.chance, data.chance_inc)
				end
			end
			
			local rand = math.random()

			if rand <= CABLE_TIE_GET_CHANCE then
				self:add_cable_ties(CABLE_TIE_GET_AMOUNT)
			end
			
			-- new fully loaded aced
			if self:has_category_upgrade("player", "temp_bulletstorm_from_ammo_pick_ups") then
				local skill_duration = self:upgrade_value("player", "temp_bulletstorm_from_ammo_pick_ups")
				local time_to_add = self:upgrade_value("player", "temp_bulletstorm_from_ammo_pick_ups")
				if self:has_active_temporary_property("bullet_storm") then
					local remained = self:get_property_end_time("bullet_storm") - Application:time()
					if remained >= skill_duration then
						time_to_add = 0
					elseif remained < skill_duration then
						time_to_add = skill_duration - remained
					end
				end
				if time_to_add > 0 then
					self:add_to_temporary_property("bullet_storm", time_to_add, 1)
					Gilza.NSI:updated_bulletstorm(skill_duration)
				end
			end
			
		end
		
		self:player_unit():sound():play(self._pickup_event or "pickup_ammo", nil, true)
		
	end
	
	-- reset
	self._gilza_guardian_remotepickups.last_total = self._gilza_guardian_remotepickups.amount.total
	self._gilza_guardian_remotepickups.refil_at = 0
	self._gilza_guardian_remotepickups.amount = {total = 0}
end

-- checks if refil should happen via updater
function PlayerManager:Gilza_guardian_remote_ammo_should_refil()
	self._gilza_guardian_remotepickups = self._gilza_guardian_remotepickups or {last_total = 0, refil_at = 0,amount = {total = 0}}
	if Application:time() > self._gilza_guardian_remotepickups.refil_at and self._gilza_guardian_remotepickups.amount.total > 0 then
		self:Gilza_guardian_remote_ammo_refil()
	end
end

Hooks:PostHook(PlayerManager, "update", "Gilza_post_PlayerManager_update", function(self, t, dt)
	if self:has_category_upgrade("player", "guardian_auto_ammo_pickup_on_kill") then
		self:Gilza_guardian_remote_ammo_should_refil()
	end
	if self:has_category_upgrade("player", "speed_junkie_meter") then
		self:Gilza_update_junkie()
	end
	if self:has_category_upgrade("player", "dmg_immunity_while_sprinting") and self.dmg_immunity_while_sprinting and self.dmg_immunity_while_sprinting > 0 and self:player_unit() and alive(self:player_unit()) and self:player_unit():movement():running() then
		self.dmg_immunity_while_sprinting = self.dmg_immunity_while_sprinting - dt -- reduce duration of skill by frame time
		Gilza.NSI:updated_new_aced_running_from_death(self.dmg_immunity_while_sprinting)
	end
end)

-- ui/sound updates + nearby teammates scanner
function PlayerManager:Gilza_brawler_recursive_updater()
	
	if managers.player:has_category_upgrade("player", "damage_resist_teammates_brawler") then
		self._gilza_brawler_teammates_nearby = self._gilza_brawler_teammates_nearby or 0
		local player_unit = managers.player:player_unit()
		local scan_range = 2100
		
		if player_unit and alive(player_unit) then
			local criminals = World:find_units_quick("sphere", player_unit:position(), scan_range, managers.slot:get_mask("criminals"))
			if criminals and #criminals > 0 then
				local total_teammates = 0
				for i=1, #criminals do
					if criminals[i] ~= player_unit then
						if criminals[i] and criminals[i].character_damage and criminals[i]:character_damage() then
							-- if criminal in range is converted, check if it's our minion before adding resists
							if criminals[i]:character_damage()._converted then
								for u_key, u_data in pairs(managers.groupai:state():all_player_criminals()) do
									if player_unit:key() == u_key and u_data.minions then
										for bot_key, bot_data in pairs(u_data.minions) do
											if criminals[i] == bot_data.unit then
												total_teammates = total_teammates + 1
											end
										end
									end
								end
							else
								-- if criminal in range is not converted, make sure it's not a sentry gun :D
								if not criminals[i]:base().sentry_gun then
									total_teammates = total_teammates + 1
								end
							end
						end
					end
				end
				self._gilza_brawler_teammates_nearby = total_teammates
				
				if self._gilza_brawler_teammates_nearby > 3 then -- dont think this can happen, but better safe then sorry
					self._gilza_brawler_teammates_nearby = 3
				end
			end
		end
		
		local info_hud = managers.hud:script(PlayerBase.PLAYER_INFO_HUD_PD2)
		local icon = info_hud.panel:child("Gilza_brawler_GUI_icon")
		if self._gilza_brawler_teammates_nearby == 0 then
			icon:set_color(Color(0.2, 1, 1, 1))
		elseif self._gilza_brawler_teammates_nearby == 1 then
			icon:set_color(Color(1, 1, 1, 1))
		elseif self._gilza_brawler_teammates_nearby == 2 then
			icon:set_color(Color(1, 1, 1, 0))
		elseif self._gilza_brawler_teammates_nearby == 3 then
			icon:set_color(Color(1, 0, 1, 0))
		end
	else
		-- copycat 9th
		if managers.player:has_category_upgrade("player", "armor_regen_brawler") then
			local info_hud = managers.hud:script(PlayerBase.PLAYER_INFO_HUD_PD2)
			local icon = info_hud.panel:child("Gilza_brawler_GUI_icon")
			if icon then
				icon:set_color(Color(0.2, 1, 1, 1))
			end
		end
	end
	
	if managers.player:has_category_upgrade("player", "armor_regen_brawler") then
		self._gilza_brawler_regen_count = self._gilza_brawler_regen_count or 0
		if self._Gilza_new_brawler_regen_counter_GUI and self._gilza_brawler_regen_count and self._gilza_brawler_regen_count >= 0 then
			self._Gilza_new_brawler_regen_counter_GUI:set_text(tostring(self._gilza_brawler_regen_count).."x")
			self._Gilza_new_brawler_regen_counter_GUI:set_visible(true)
			if self._gilza_brawler_regen_count == 0 then
				self._Gilza_new_brawler_regen_counter_GUI:set_color(Color(1, 1, 0.25, 0.25))
			else
				self._Gilza_new_brawler_regen_counter_GUI:set_color(Color(1, 1, 1, 1))
			end
		end
	end

	DelayedCalls:Add("Gilza_brawler_recursive_updater", 0.05, function(self)
		managers.player:Gilza_brawler_recursive_updater()
	end)
end

function PlayerManager:Gilza_melee_toggle_updater(force_to)
	
	local info_hud = managers.hud:script(PlayerBase.PLAYER_INFO_HUD_PD2)
	local icon = info_hud.panel:child("Gilza_melee_toggle_mode_GUI_icon")
	
	if not icon then
		return
	end
	
	if force_to ~= nil then
		icon:set_visible(force_to)
	else
		if Gilza.melee_toggle_state_active then
			icon:set_visible(true)
		else
			icon:set_visible(false)
		end
	end
	
end

function PlayerManager:Gilza_locknload_aced_bullet_refund_on_hit_trigger(skill_data)
	
	if skill_data and skill_data.target_hits then
		
		local hit_range = skill_data.target_hits
		
		-- create bullet timings table
		if not self._SHOCK_AND_AWE_latest_hits then
			self._SHOCK_AND_AWE_latest_hits = {}
			for i=1, hit_range do
				self._SHOCK_AND_AWE_latest_hits[i] = 0
			end
		end
		
		-- fill the table
		for i = hit_range, 1, -1 do
			self._SHOCK_AND_AWE_latest_hits[i] = self._SHOCK_AND_AWE_latest_hits[i - 1] or Application:time()
		end
		
		-- recover bullet if time between last 5 bullets is short enough
		if self._SHOCK_AND_AWE_latest_hits[hit_range] > 0 and (self._SHOCK_AND_AWE_latest_hits[1] - self._SHOCK_AND_AWE_latest_hits[hit_range]) <= skill_data.max_duration then
			
			local weapon = self:equipped_weapon_unit():base()
			local base = weapon:ammo_base()
			local ammo_in_clip = base:get_ammo_remaining_in_clip()
			base:set_ammo_remaining_in_clip(ammo_in_clip + skill_data.refund)
			weapon:add_ammo_in_bullets(skill_data.refund)
			
			-- clear timer tracking on successful refund
			for i=1, skill_data.target_hits do
				self._SHOCK_AND_AWE_latest_hits[i] = 0
			end
			
		end
	end
	
end

-- new func needed for fully loaded temporary bulletstorm buff
function PlayerManager:get_property_end_time(name)
	return self._temporary_properties:get_property_end_time(name)
end
