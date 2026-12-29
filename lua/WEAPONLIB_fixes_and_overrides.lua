-- this here is a fix that uses BLT's persist_scripts feature. this feature constantly runs this file while an assosiated global var is nil or false
-- this was done in such way because weaponLib keeps overriding functions regardless of what it's priority is set to
-- i honestly dont know why, but my suspicion lies with the way it's hooks are added in the supermod.xml file
-- regardless, this will add anything that weaponlib is preventing me from adding through normal means
if not Gilzas_weaponlib_overrides_and_fixes then
	
	-- keep track of when a user clicks their primary fire button. if they do while reloading,
	-- and having run and reload skill, they can cancel the reload manualy
	PlayerStandard = PlayerStandard or class(PlayerMovementState)
	if PlayerStandard then
		Hooks:PreHook(PlayerStandard, "_check_action_primary_attack", "Gilza_prehook_check_action_primary_attack", function(self, t, input, params)
			local action_wanted = (not params or params.action_wanted == nil or params.action_wanted) and (input.btn_primary_attack_press or self:is_shooting_count() or self:_is_charging_weapon())
			local weapon = self._equipped_unit:base()
			-- dont cancel reload if weapon is empty
			if weapon and weapon:can_reload() and weapon:clip_not_empty() and self.RUN_AND_RELOAD and action_wanted and not self:shooting() and self:_is_reloading() then
				self:_interupt_action_reload(t)
			end
		end)
		
		-- remove the god awful recoil animation on bipoded m60, it insanely kicks in every direction, and also missalisgns itself with the aim point
		Hooks:PostHook(PlayerStandard, "_check_action_primary_attack", "Gilza_posthook_check_action_primary_attack", function(self)
			local weap_base = self._equipped_unit:base()
			if self._shooting and self:_is_using_bipod() and self._equipped_unit:base()._name_id == "m60" then
				self._ext_camera:play_redirect(self:get_animation("recoil_exit"))
			end
		end)
		
		-- based on weaponlib's version. adds a check for new pistol full auto simulation skill. basically makes them fire in full auto even tho fire mode itself is single
		Hooks:OverrideFunction(PlayerStandard, "_check_action_primary_attack", function (self, t, input)
			if not self._equipped_unit then return false end

			local new_action = nil
			local action_wanted = input.btn_primary_attack_state or input.btn_primary_attack_release
			action_wanted = action_wanted or self:is_shooting_count()
			action_wanted = action_wanted or self:_is_charging_weapon()
			
			-- allow to potentially fire a shot even if we are not pressing mouse keys, if we requested a shot before
			self._requested_fire_between_single_shots = self._requested_fire_between_single_shots or {nil, self._equipped_unit:base()._name_id}
			if action_wanted or (Gilza.settings.single_fire_input_buffering and self._requested_fire_between_single_shots[1]) then
				
				local weap_base = self._equipped_unit:base()
				local weapon_tweak_data = weap_base:weapon_tweak_data()
				
				-- new automatic single fire skill. currently based purely off the trigger happy skill, cause this is a laziness driven development enviroment
				local _has_automatic_pistol_trigger_pull = false
				if managers.player:has_category_upgrade("pistol", "stacking_hit_damage_multiplier") and weap_base:is_category("pistol") then
					_has_automatic_pistol_trigger_pull = true
				end

				local action_forbidden =
					self:_is_reloading() or
					self:_changing_weapon() or
					self:_is_meleeing() or
					self._use_item_expire_t or
					self:_interacting() or
					self:_is_throwing_projectile() or
					self:_is_deploying_bipod() or
					self._menu_closed_fire_cooldown > 0 or
					self:is_switching_stances() or
					weapon_tweak_data.bipod_fire_only and not self:_is_using_bipod()

				if not action_forbidden then
					self._queue_reload_interupt = nil
					local start_shooting = false

					self._ext_inventory:equip_selected_primary(false)

					local fire_mode = weap_base:fire_mode()
					local animation_firemode = fire_mode == "auto" and "auto" or "single"
					if fire_mode ~= "auto" and weapon_tweak_data.fake_singlefire_anim then
						animation_firemode = "auto"
					elseif fire_mode == "auto" and weapon_tweak_data.fake_autofire_anim then
						animation_firemode = "single"
					end
					
					-- if we request a mouse press action with single fire weapons, while we cant shoot (either cause we already are or gun's ROF delay is not done)
					-- remember our mouse press request time. dont do this for weapons with too low ROF (<150 per min rn)
					if Gilza.settings.single_fire_input_buffering then
						if action_wanted and fire_mode == "single" and input.btn_primary_attack_press and (self._shooting or not weap_base:start_shooting_allowed()) and (weap_base:weapon_fire_rate() / weap_base:fire_rate_multiplier() < 0.4) then
							self._requested_fire_between_single_shots[1] = Application:time()
							self._requested_fire_between_single_shots[2] = weap_base._name_id
						elseif fire_mode == "single" and self._requested_fire_between_single_shots[1] and self._requested_fire_between_single_shots[2] == weap_base._name_id and weap_base:start_shooting_allowed() and not self._shooting and (weap_base:weapon_fire_rate() / weap_base:fire_rate_multiplier() < 0.4) then
							-- if we can shoot and we requested a shot when we couldnt shoot, try to fire a shot automatically. dont do this for weapons with too low ROF (<150 per min rn)
							local rof_based_delay_window = weap_base:weapon_fire_rate() / weap_base:fire_rate_multiplier() * 0.5
							-- also dont do this if we requested a shot too long ago, or if firing a shot would be too late after the ROF delay has run out
							if (weap_base._next_fire_allowed - self._requested_fire_between_single_shots[1] <= rof_based_delay_window) and (Application:time() - weap_base._next_fire_allowed <= rof_based_delay_window * 0.25) then
								self._requested_fire_between_single_shots[1] = nil
								-- to allow a shot, simulate a mouse press
								input.btn_primary_attack_press = true
							else
								-- if timing was unfortunate, ignore our shot request
								self._requested_fire_between_single_shots[1] = nil
							end
						elseif action_wanted and fire_mode == "burst" and input.btn_primary_attack_press and (self._shooting or not weap_base:start_shooting_allowed()) and (((weap_base:weapon_tweak_data().fire_mode_data.burst_cooldown or weap_base:weapon_fire_rate()) / weap_base:fire_rate_multiplier()) < 0.4) then
							self._requested_fire_between_single_shots[1] = Application:time()
							self._requested_fire_between_single_shots[2] = weap_base._name_id
						elseif fire_mode == "burst" and self._requested_fire_between_single_shots[1] and self._requested_fire_between_single_shots[2] == weap_base._name_id and weap_base:start_shooting_allowed() and not self._shooting and (((weap_base:weapon_tweak_data().fire_mode_data.burst_cooldown or weap_base:weapon_fire_rate()) / weap_base:fire_rate_multiplier()) < 0.4) and weap_base:shooting_count() == 0 then
							local rof_based_delay_window = (weap_base:weapon_tweak_data().fire_mode_data.burst_cooldown or weap_base:weapon_fire_rate()) / weap_base:fire_rate_multiplier() * 0.5
							if (weap_base._next_fire_allowed - self._requested_fire_between_single_shots[1] <= rof_based_delay_window) and (Application:time() - weap_base._next_fire_allowed <= rof_based_delay_window * 0.25) then
								self._requested_fire_between_single_shots[1] = nil
								input.btn_primary_attack_press = true
							else
								self._requested_fire_between_single_shots[1] = nil
							end
						else
							-- clear var on weapon/fire mode change
							if (fire_mode ~= "single" and fire_mode ~= "burst") or self._requested_fire_between_single_shots[2] ~= weap_base._name_id then
								self._requested_fire_between_single_shots[1] = nil
							elseif self._requested_fire_between_single_shots[1] then
								-- if its been too long since last shot - clear
								if Application:time() - self._requested_fire_between_single_shots[1] >= (weap_base:weapon_fire_rate() / weap_base:fire_rate_multiplier()) * 1.1 then
									self._requested_fire_between_single_shots[1] = nil
								end
							end
						end
					end

					local fire_on_release = weap_base:fire_on_release()

					if weap_base:out_of_ammo() then
						if input.btn_primary_attack_press then
							weap_base:dryfire()
						end
					elseif weap_base.clip_empty and weap_base:clip_empty() then
						if self:_is_using_bipod() then
							if input.btn_primary_attack_press then
								weap_base:dryfire()
							end

							self._equipped_unit:base():tweak_data_anim_stop("fire")
						elseif fire_mode == "single" then
							if input.btn_primary_attack_press or self._equipped_unit:base().should_reload_immediately and self._equipped_unit:base():should_reload_immediately() then
								self:_start_action_reload_enter(t)
							end
						else
							new_action = true

							self:_start_action_reload_enter(t)
						end
					elseif self._running and not self._equipped_unit:base():run_and_shoot_allowed() then
						self:_interupt_action_running(t)
					else
						local firing_animation_state = nil
						
						if not self._shooting then
							if weap_base:start_shooting_allowed() then
								local start = (fire_mode == "single" and input.btn_primary_attack_press) or (fire_mode == "single" and _has_automatic_pistol_trigger_pull and input.btn_primary_attack_state)
								start = start or fire_mode == "auto" and input.btn_primary_attack_state
								start = start or fire_mode == "burst" and input.btn_primary_attack_press
								start = start or fire_mode == "volley" and input.btn_primary_attack_press
								start = start and not fire_on_release
								start = start or fire_on_release and input.btn_primary_attack_release
								
								if start then
									weap_base:start_shooting()
									self._camera_unit:base():start_shooting()

									self._shooting = true
									self._shooting_t = t
									start_shooting = true

									if animation_firemode == "auto" then
										self._recoil_enter = true
										self._recoil_end_t = self._shooting_t + (weapon_tweak_data.timers and weapon_tweak_data.timers.fake_singlefire or 0.1)

										firing_animation_state = self._unit:camera():play_redirect(self:get_animation("recoil_enter"))
									end

									if fire_mode == "auto" then
										if (not weap_base.akimbo or weapon_tweak_data.allow_akimbo_autofire) and (not weap_base.third_person_important or weap_base.third_person_important and not weap_base:third_person_important()) then
											self._ext_network:send("sync_start_auto_fire_sound", 0)
										end
									end
								end
							else
								self:_check_stop_shooting()

								return false
							end
						end

						local suppression_ratio = self._unit:character_damage():effective_suppression_ratio()
						local spread_mul = math.lerp(1, tweak_data.player.suppression.spread_mul, suppression_ratio)
						local autohit_mul = math.lerp(1, tweak_data.player.suppression.autohit_chance_mul, suppression_ratio)
						local suppression_mul = managers.blackmarket:threat_multiplier()
						local dmg_mul = 1
						local primary_category = weapon_tweak_data.categories[1]

						if not weapon_tweak_data.ignore_damage_multipliers then
							dmg_mul = dmg_mul * managers.player:temporary_upgrade_value("temporary", "dmg_multiplier_outnumbered", 1)

							if managers.player:has_category_upgrade("player", "overkill_all_weapons") or weap_base:is_category("shotgun", "saw") then
								dmg_mul = dmg_mul * managers.player:temporary_upgrade_value("temporary", "overkill_damage_multiplier", 1)
							end

							local health_ratio = self._ext_damage:health_ratio()
							local damage_health_ratio = managers.player:get_damage_health_ratio(health_ratio, primary_category)

							if damage_health_ratio > 0 then
								local upgrade_name = weap_base:is_category("saw") and "melee_damage_health_ratio_multiplier" or "damage_health_ratio_multiplier"
								local damage_ratio = damage_health_ratio
								dmg_mul = dmg_mul * (1 + managers.player:upgrade_value("player", upgrade_name, 0) * damage_ratio)
							end

							dmg_mul = dmg_mul * managers.player:temporary_upgrade_value("temporary", "berserker_damage_multiplier", 1)
							dmg_mul = dmg_mul * managers.player:get_property("trigger_happy", 1)
						end

						local fired = nil

						if fire_mode == "single" then
							if input.btn_primary_attack_press and start_shooting then
								fired = weap_base:trigger_pressed(self:get_fire_weapon_position(), self:get_fire_weapon_direction(), dmg_mul, nil, spread_mul, autohit_mul, suppression_mul)
							elseif _has_automatic_pistol_trigger_pull and input.btn_primary_attack_state then
								fired = weap_base:trigger_held(self:get_fire_weapon_position(), self:get_fire_weapon_direction(), dmg_mul, nil, spread_mul, autohit_mul, suppression_mul)
							elseif fire_on_release then
								if input.btn_primary_attack_release then
									fired = weap_base:trigger_released(self:get_fire_weapon_position(), self:get_fire_weapon_direction(), dmg_mul, nil, spread_mul, autohit_mul, suppression_mul)
								elseif input.btn_primary_attack_state then
									weap_base:trigger_held(self:get_fire_weapon_position(), self:get_fire_weapon_direction(), dmg_mul, nil, spread_mul, autohit_mul, suppression_mul)
								end
							end
						elseif fire_mode == "burst" then
							fired = weap_base:trigger_held(self:get_fire_weapon_position(), self:get_fire_weapon_direction(), dmg_mul, nil, spread_mul, autohit_mul, suppression_mul)
						elseif fire_mode == "volley" then
							if self._shooting then
								fired = weap_base:trigger_held(self:get_fire_weapon_position(), self:get_fire_weapon_direction(), dmg_mul, nil, spread_mul, autohit_mul, suppression_mul)
							end
						elseif input.btn_primary_attack_state then
							fired = weap_base:trigger_held(self:get_fire_weapon_position(), self:get_fire_weapon_direction(), dmg_mul, nil, spread_mul, autohit_mul, suppression_mul)
						end

						if weap_base.manages_steelsight and weap_base:manages_steelsight() then
							if weap_base:wants_steelsight() and not self._state_data.in_steelsight then
								self:_start_action_steelsight(t)
							elseif not weap_base:wants_steelsight() and self._state_data.in_steelsight then
								self:_end_action_steelsight(t)
							end
						end

						local charging_weapon = weap_base:charging()

						if not self._state_data.charging_weapon and charging_weapon then
							self:_start_action_charging_weapon(t)
						elseif self._state_data.charging_weapon and not charging_weapon then
							self:_end_action_charging_weapon(t)
						end

						new_action = true

						if fired then
							managers.rumble:play("weapon_fire")

							local clip_empty = weap_base:ammo_base():get_ammo_remaining_in_clip() <= (weap_base.AKIMBO and 1 or 0)
							self._camera_unit:anim_state_machine():set_global("is_empty", clip_empty and 1 or 0)

							local weap_tweak_data = weap_base:weapon_tweak_data()
							local shake_tweak_data = weap_tweak_data.shake[fire_mode] or weap_tweak_data.shake
							local shake_multiplier = shake_tweak_data[self._state_data.in_steelsight and "fire_steelsight_multiplier" or "fire_multiplier"]

							self._ext_camera:play_shaker("fire_weapon_rot", 1 * shake_multiplier)
							self._ext_camera:play_shaker("fire_weapon_kick", 1 * shake_multiplier, 1, 0.15)

							if animation_firemode == "single" and weap_base:get_name_id() ~= "saw" then
								local redirect = self:get_animation("recoil")
								if self._state_data.in_steelsight and weap_tweak_data.animations.recoil_steelsight and not weap_base:is_second_sight_on() then
									redirect = self:get_animation("recoil_steelsight")
								end

								firing_animation_state = self._ext_camera:play_redirect(redirect, weap_base:fire_rate_multiplier())
							end

							local recoil_multiplier = (weap_base:recoil() + weap_base:recoil_addend()) * weap_base:recoil_multiplier()

							local kick_tweak_data = weap_tweak_data.kick[fire_mode] or weap_tweak_data.kick
							local up, down, left, right = unpack(kick_tweak_data[self._state_data.in_steelsight and "steelsight" or self._state_data.ducking and "crouching" or "standing"])

							self._camera_unit:base():recoil_kick(up * recoil_multiplier, down * recoil_multiplier, left * recoil_multiplier, right * recoil_multiplier)

							if self._shooting_t then
								local time_shooting = t - self._shooting_t
								local achievement_data = tweak_data.achievement.never_let_you_go

								if achievement_data and weap_base:get_name_id() == achievement_data.weapon_id and achievement_data.timer <= time_shooting then
									managers.achievment:award(achievement_data.award)

									self._shooting_t = nil
								end
							end

							if managers.player:has_category_upgrade(primary_category, "stacking_hit_damage_multiplier") then
								self._state_data.stacking_dmg_mul = self._state_data.stacking_dmg_mul or {}
								self._state_data.stacking_dmg_mul[primary_category] = self._state_data.stacking_dmg_mul[primary_category] or {
									nil,
									0
								}
								local stack = self._state_data.stacking_dmg_mul[primary_category]

								if fired.hit_enemy then
									stack[1] = t + managers.player:upgrade_value(primary_category, "stacking_hit_expire_t", 1)
									stack[2] = math.min(stack[2] + 1, tweak_data.upgrades.max_weapon_dmg_mul_stacks or 5)
								else
									stack[1] = nil
									stack[2] = 0
								end
							end

							if weap_base.set_recharge_clbk then
								weap_base:set_recharge_clbk(callback(self, self, "weapon_recharge_clbk_listener"))
							end

							managers.hud:set_ammo_amount(weap_base:selection_index(), weap_base:ammo_info())

							local impact = not fired.hit_enemy

							if weap_base.third_person_important and weap_base:third_person_important() then
								self._ext_network:send("shot_blank_reliable", impact, 0)
							elseif fire_mode ~= "auto" or weap_base.akimbo and not weapon_tweak_data.allow_akimbo_autofire then
								self._ext_network:send("shot_blank", impact, 0)
							end

							if fire_mode == "volley" then
								self:_check_stop_shooting()
							end
						elseif fire_mode == "single" and not _has_automatic_pistol_trigger_pull then
							new_action = false
						elseif fire_mode == "burst" then
							if weap_base:shooting_count() == 0 then
								new_action = false
							end
						elseif fire_mode == "volley" then
							new_action = self:_is_charging_weapon()
						end

						if firing_animation_state then
							self._camera_unit:anim_state_machine():set_parameter(firing_animation_state, "alt_weight", self._equipped_unit:base():alt_fire_active() and 1 or 0)
						end
					end
				elseif self:_is_reloading() and self._equipped_unit:base():reload_interuptable() and input.btn_primary_attack_press then
					self._queue_reload_interupt = true
					self._requested_fire_between_single_shots[1] = nil -- clear single fire shot buffering
				else
					self._requested_fire_between_single_shots[1] = nil
				end
			end
			
			if new_action then
				--managers.player._gilza_flag_bipod_redeploy_delay = Application:time() + (0.3 * (1 / managers.player:upgrade_value("player", "bipod_deploy_speed", 1)))
				local bipoding_forbidden = input.btn_primary_choice or input.btn_projectile_press or input.btn_projectile_release or self._state_data.projectile_idle_wanted or input.btn_jump_press or input.btn_cash_inspect_press or input.btn_run_press or self._running or input.btn_run_release or self._moving or self._state_data.on_ladder or self._state_data.in_air or self._state_data.on_zipline
				
				if not bipoding_forbidden then
					self:_check_action_deploy_bipod(t, input)
				end
			end
			
			if not new_action then
				self:_check_stop_shooting()
			end

			return new_action
		end)
		
		-- weaponlib fix #2451 - this time a reload animation issue with the rotating mag shotgun added with the "under the hammer" auction heist DLC
		-- updated the reload_anim assignemnt logic to match vanilla better and made tweak_data_anim_play play a proper anim instead of assuming the same reload all the time
		Hooks:OverrideFunction(PlayerStandard, "_start_action_reload_enter", function (self, t)
		
			local weapon = self._equipped_unit:base()

			if weapon and weapon:can_reload() then
				
				if weapon.enter_reload then
					weapon:enter_reload()
				end

				weapon:tweak_data_anim_stop("fire")

				managers.player:send_message_now(Message.OnPlayerReload, nil, self._equipped_unit)
				self:_interupt_action_steelsight(t)

				if not self.RUN_AND_RELOAD then
					self:_interupt_action_running(t)
				end

				self:_interupt_action_charging_weapon(t)

				local is_reload_not_empty = not weapon:should_do_empty_reload()
				local base_reload_enter_expire_t = weapon:reload_enter_expire_t(is_reload_not_empty)

				if base_reload_enter_expire_t and base_reload_enter_expire_t > 0 then
					weapon:cache_reload_speed_multiplier()

					local speed_multiplier = weapon:reload_speed_multiplier()
					local reload_bipod_prefix = self:_is_using_bipod() and "bipod_" or ""
					local reload_prefix = reload_bipod_prefix .. (weapon:reload_prefix() or "")
					local reload_name_id = weapon:reload_name_id()
					
					local reload_anim = "reload_enter"
					if is_reload_not_empty and weapon:weapon_tweak_data().animations and weapon:weapon_tweak_data().animations.reload_not_empty_enter then
						reload_anim = "reload_not_empty_enter"
					end

					local redirect_name = reload_prefix .. string.format("%s_%s", reload_anim, reload_name_id)
					self._ext_camera:play_redirect(Idstring(redirect_name), speed_multiplier)

					self._state_data.reload_enter_expire_t = t + base_reload_enter_expire_t / speed_multiplier

					weapon:tweak_data_anim_play(reload_anim, speed_multiplier)

					return
				end

				self:_start_action_reload(t)
			end
		
		end)
		
		-- weaponlib fix #2451 - this time a reload animation issue with the rotating mag shotgun added with the "under the hammer" auction heist DLC
		-- firstly reversed the assumption of empty reload before overriding to tactical reload like how vanilla does it (even if this makes less sense)
		-- secondly updated code that figures out the reload_expire_t to be more similar to vanilla
		-- lastly moved the VHUD+ compatibility fix to the end, since previously it was a func override that ran "vanilla" func first and then it's own code, but now since we have a full func override its now here
		Hooks:OverrideFunction(PlayerStandard, "_start_action_reload", function (self, t)
			
			local weapon = self._equipped_unit:base()

			if weapon and weapon:can_reload() then
				local should_do_empty_reload = weapon:should_do_empty_reload()

				local speed_multiplier = weapon:reload_speed_multiplier()

				local tweak_data = weapon:weapon_tweak_data()
				local reload_anim = "reload"
				
				local reload_bipod_prefix = self:_is_using_bipod() and "bipod_" or ""
				
				local reload_prefix = reload_bipod_prefix .. (weapon:reload_prefix() or "")
				local reload_name_id = weapon:reload_name_id()
				local reload_default_expire_t = 2.6
				local reload_tweak = tweak_data.timers.reload_empty
				local reload_steelsight_expire_t = tweak_data.timers.reload_steelsight

				if not should_do_empty_reload then
					reload_anim = "reload_not_empty"
					reload_default_expire_t = 2.2
					reload_tweak = tweak_data.timers.reload_not_empty
					reload_steelsight_expire_t = tweak_data.timers.reload_steelsight_not_empty
				end

				local empty_reload = should_do_empty_reload and 1 or 0
				if weapon:use_shotgun_reload() then
					empty_reload = weapon:get_ammo_max_per_clip() - weapon:get_ammo_remaining_in_clip()
					reload_tweak = weapon:reload_expire_t(should_do_empty_reload)
				end

				local reload_ids = Idstring(string.format("%s%s_%s", reload_prefix, reload_anim, reload_name_id))
				local result = self._ext_camera:play_redirect(reload_ids, speed_multiplier)
				
				self._state_data.reload_expire_t = t + (reload_tweak or weapon:reload_expire_t(not should_do_empty_reload) or reload_default_expire_t) / speed_multiplier
				if reload_steelsight_expire_t then
				
					self._state_data.reload_steelsight_expire_t = t + reload_steelsight_expire_t / speed_multiplier
				end

				weapon:start_reload()

				if not weapon:tweak_data_anim_play(reload_anim, speed_multiplier) then
					weapon:tweak_data_anim_play("reload", speed_multiplier)
				end

				self._ext_network:send("reload_weapon", empty_reload, speed_multiplier)
			end
			
			-- fix weaponlib/vhud+ compatibility issue where vhud's interaction circle during reloads wasn't showing up due to function's overrides application order
			if VHUDPlus and Gilza.VHP_enabled then
				local hide_int_state = {
					["bleed_out"] = true,
					["fatal"] = true,
					["incapacitated"] = true,
					["arrested"] = true,
					["jerry1"] = true
				}
				PlayerStandard.SHOW_RELOAD = VHUDPlus:getSetting({"INTERACTION", "SHOW_RELOAD"}, false)
				if PlayerStandard.SHOW_RELOAD and not hide_int_state[managers.player:current_state()] and not PlayerStandard.HIDE_MELEE_RELOAD_PDTH and not PD3ReviveProgressDisplay then
					if self._equipped_unit and not self._equipped_unit:base():clip_full() then
						self._state_data.show_reload = true
						managers.hud:show_interaction_bar(0, self._state_data.reload_expire_t or 0)
						self._state_data.reload_offset = t
					end
				end
			end
			
		end)
	end
	
	-- fix an issue with weaponlib where all bipoded weapons are allowed to reload while bipoded by default, instead of
	-- exiting bipod state and then begining to reload. theoretically a good feature for custom weapons that might have
	-- reload animations while reloading, but why it's defauled to true for vanilla LMG's is beyond me.
	PlayerBipod = PlayerBipod or class(PlayerStandard)
	if PlayerBipod then
		Hooks:OverrideFunction(PlayerBipod, "_check_action_reload", function (self, t, input)
			
			local melee_action_wanted = input.btn_melee_press
			if melee_action_wanted then
				if self._bipod_flag_entry_type == "entry_automatic" then
					self:_unmount_bipod()
					
					local current_state = managers.player:get_current_state()

					if current_state then
						current_state:_check_action_melee(t, input)
					end
					return
				end
			end
			
			local new_action = nil
			local action_wanted = input.btn_reload_press

			if action_wanted and self._equipped_unit and not self._equipped_unit:base():clip_full() then
				local weapon = self._equipped_unit:base()
				local weapon_tweak_data = weapon:weapon_tweak_data()
				if not (weapon_tweak_data.bipod_reload_allowed or false) then
					self:exit(nil, "standard")
					managers.player:set_player_state("standard")
				end

				self:_start_action_reload_enter(t)

				new_action = true
			end

			return new_action
		end)
	end
	
	-- blast rifle weapon support
	if tweak_data.weapon.blast then
		SyphonAmmoBase = SyphonAmmoBase or class(InstantBulletBase)
		SyphonAmmoBase.regen_cd = 1.5
		SyphonAmmoBase.regen_timer = -1
		function SyphonAmmoBase:on_collision(col_ray, weapon_unit, user_unit, damage, blank, no_sound)
			local cd = user_unit.character_damage and user_unit:character_damage() 
			if cd then
				local hit_unit = col_ray.unit
				if not (alive(hit_unit) and hit_unit.character_damage and hit_unit:character_damage()) then 
					local weaponbase = weapon_unit and weapon_unit:base()
					if weaponbase and weaponbase._blastrifle_ammocounter then 
						weaponbase._blastrifle_ammocounter:refresh_syphon_spin_timer()
					end
					
					local syphoned_amount = damage * -0.03
					if cd.restore_armor then 
						cd:restore_armor(syphoned_amount)
						cd:set_regenerate_timer_to_max() -- start armor regen
					end
					if cd.restore_health then
						cd:restore_health(syphoned_amount, true, false)
					end
				end
			end
			return SyphonAmmoBase.super.on_collision(self, col_ray, weapon_unit, user_unit, damage, blank, no_sound)
		end
		function SyphonAmmoBase:give_impact_damage(col_ray,weapon_unit,user_unit,damage,armor_piercing,shield_knock,knock_down,stagger,variant,...)
			local cd = user_unit.character_damage and user_unit:character_damage() 
			if cd then 
				local hit_unit = col_ray.unit
				if alive(hit_unit) and hit_unit.character_damage and hit_unit:character_damage() and self.regen_timer < Application:time() then 
					local hit_cd = hit_unit:character_damage()
					if hit_cd.can_kill and hit_cd:can_kill() and not hit_cd:dead() then 
						local weaponbase = weapon_unit and weapon_unit:base()
						if weaponbase and weaponbase._blastrifle_ammocounter then 
							weaponbase._blastrifle_ammocounter:refresh_syphon_spin_timer()
						end
						
						local syphoned_amount = damage * 0.15
						if cd.restore_armor then 
							cd:restore_armor(syphoned_amount)
						end
						if cd.restore_health then
							cd:restore_health(syphoned_amount, true, false)
						end
						self.regen_timer = Application:time() + self.regen_cd
					end
				end
			end
			return SyphonAmmoBase.super.give_impact_damage(self,col_ray,weapon_unit,user_unit,damage,armor_piercing,shield_knock,knock_down,stagger,variant,...)
		end
		
		InstantElectricBulletBase = InstantElectricBulletBase or class(InstantBulletBase)
		function InstantElectricBulletBase:give_impact_damage(col_ray, weapon_unit, user_unit, damage, armor_piercing)
			local hit_unit = col_ray.unit
			local action_data = {
				damage = damage,
				weapon_unit = weapon_unit,
				attacker_unit = user_unit,
				col_ray = col_ray,
				armor_piercing = armor_piercing,
				attacker_unit = user_unit,
				attack_dir = col_ray.ray,
				variant = weapon_unit:base() and weapon_unit:base().get_tase_strength and weapon_unit:base():get_tase_strength() or "light"
			}
			local defense_data = hit_unit and hit_unit:character_damage().damage_tase and hit_unit:character_damage():damage_tase(action_data)

			return defense_data
		end
	end
	
	-- keep track of tying in chat if speed junkie deck is used, cause we don't want for socialising to make the player weaker
	-- added here instead of the normal way because hud mods like to override this function a lot,
	-- so to avoid any issues we just add a hook after all higher priority mods are done with their overrides
	if HUDChat then
		Hooks:PostHook(HUDChat, "key_press", "Gilza_HUDChat_key_press_post", function(self, o, k)
			if managers.player:has_category_upgrade("player", "speed_junkie_meter") and managers.player._Gilza_junkie then
				if k == Idstring("enter") or k == Idstring("esc") then
					managers.player._Gilza_junkie.last_interacted_with_chat = 0
				else
					managers.player._Gilza_junkie.last_interacted_with_chat = Application:time()
				end
			end
		end)
	end
	
	-- dart gun crash fix for MWS
	if not ProjectileWeaponBase then
		require("lib/units/weapons/ProjectileWeaponBase")
	end
	
	_G.Gilzas_weaponlib_overrides_and_fixes = {} -- the needed global var
end