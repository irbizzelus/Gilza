-- swap high velocity grenade indexes so that we dont send incorrect ones to a vanilla host, making us throw m67 hand grenades from the launcher
Hooks:OverrideFunction(BlackMarketTweakData, "get_index_from_projectile_id", function (self, projectile_id)
	
	local Gilza_projectiles = {
		launcher_velocity = "launcher_frag",
		launcher_velocity_china = "launcher_frag_china",
		launcher_velocity_m32 = "launcher_frag_m32",
		launcher_velocity_slap = "launcher_frag_slap",
		underbarrel_velocity_frag = "launcher_m203",
		underbarrel_velocity_frag_groza = "underbarrel_m203_groza"
	}
	if Network:is_client() and Gilza_projectiles[projectile_id] and not Gilza.peers_with_mod[1].has_Gilza then
		projectile_id = Gilza_projectiles[projectile_id]
	else
		local Gilza_projectile_throw_request_ids = {
			launcher_velocity = 127,
			launcher_velocity_china = 126,
			launcher_velocity_m32 = 125,
			launcher_velocity_slap = 124,
			underbarrel_velocity_frag = 123,
			underbarrel_velocity_frag_groza = 122,
		}
		if Gilza_projectile_throw_request_ids[projectile_id] then
			return Gilza_projectile_throw_request_ids[projectile_id]
		end
	end
	
	-- base game code
	for index, entry_name in ipairs(self._projectiles_index) do
		if entry_name == projectile_id then
			return index
		end
	end

	return 0
end)

Hooks:PostHook(BlackMarketTweakData, "_init_projectiles", "Gilza_post_BlackMarketTweakData_init_projectiles", function(self, params)
	-- Change Hacker ECM cooldown
	self.projectiles.pocket_ecm_jammer.base_cooldown = 150
	
	-- init new launcher velocity nades
	self.projectiles.launcher_velocity = deep_clone(self.projectiles.launcher_frag)
	self.projectiles.launcher_velocity_china = deep_clone(self.projectiles.launcher_velocity)
	self.projectiles.launcher_velocity_china.weapon_id = "china"
	self.projectiles.launcher_velocity_m32 = deep_clone(self.projectiles.launcher_velocity)
	self.projectiles.launcher_velocity_m32.weapon_id = "m32"
	self.projectiles.launcher_velocity_slap = deep_clone(self.projectiles.launcher_velocity)
	self.projectiles.launcher_velocity_slap.weapon_id = "slap"
	
	self.projectiles.underbarrel_velocity_frag = deep_clone(self.projectiles.launcher_m203)
	self.projectiles.underbarrel_velocity_frag_groza = deep_clone(self.projectiles.underbarrel_velocity_frag)
	self.projectiles.underbarrel_velocity_frag_groza.weapon_id = "groza"
	
	-- custom projectile indexes used by Gilza clients to send throw requests to hosts who also got Gilza installed
	-- the reason why id's are setup from 127 is because during client->host request sending the client seems to always limit the id to a number between 0 and 128
	-- i cba to fix that partiular part, so let's just hope that sidetrack don't add a fuck ton of new projectiles in the near future. currently vanilla occupies 80/128 slots
	self._projectiles_index[127] = "launcher_velocity"
	self._projectiles_index[126] = "launcher_velocity_china"
	self._projectiles_index[125] = "launcher_velocity_m32"
	self._projectiles_index[124] = "launcher_velocity_slap"
	self._projectiles_index[123] = "underbarrel_velocity_frag"
	self._projectiles_index[122] = "underbarrel_velocity_frag_groza"
end)