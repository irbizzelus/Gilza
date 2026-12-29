-- swap damage stats for HV rounds to deal standard round damage instead of using xm25 damage, who's projectile we use to simulate projectile flying behavoir for client's POV
Hooks:PreHook(FragGrenade, "_detonate", "Gilza_pre_FragGrenade__detonate", function(self, tag, unit, body, other_unit, other_body, position, normal, collision_velocity, velocity, other_velocity, new_velocity, direction, damage, ...)
	if Network:is_server() and Gilza.HV_projectile_units and next(Gilza.HV_projectile_units) then
		for entry, HV_data in pairs(Gilza.HV_projectile_units) do
			if HV_data.unit == unit or HV_data.unit == self._unit then
				local tweak_entry = tweak_data.projectiles[HV_data.proj_type]
				self._damage = tweak_entry.damage
				Gilza.HV_projectile_units[entry] = nil
			end
			if not HV_data.unit or not alive(HV_data.unit) then
				Gilza.HV_projectile_units[entry] = nil
			end
		end
	end
end)
