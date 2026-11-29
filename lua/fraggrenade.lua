-- for some reason all standard laucnher explosive rounds go through here, so HV goes here as well
-- this tells other peers to spawn in a standard launcher projectile at the location where the round has just exploded on host's end, specifically for HV rounds
Hooks:PreHook(FragGrenade, "_detonate", "Gilza_pre_ProjectileBase_clbk_impact", function(self, tag, unit, body, other_unit, other_body, position, normal, collision_velocity, velocity, other_velocity, new_velocity, direction, damage, ...)
	if Network:is_server() and Gilza.HV_projectile_units and next(Gilza.HV_projectile_units) then
		for tbl, data in pairs(Gilza.HV_projectile_units) do
			if data.unit == unit then
				local pos = unit:position()
				local dir = data.unit_dir
				if data.last_pos then
					pos = data.last_pos
					local mvec1 = Vector3()
					mvector3.direction(mvec1, pos, unit:position())
					dir = mvec1
				end
				managers.network:session():send_to_peers_synched("sync_throw_projectile", data.unit, pos, dir, data.index, data.owner_id)
				Gilza.HV_projectile_units[tbl] = nil
			end
			if not data.unit then
				Gilza.HV_projectile_units[tbl] = nil
			end
		end
	end
end)