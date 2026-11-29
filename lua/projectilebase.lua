-- prevent sending the spawn sync of a launcher projectile if its a HV round from either us as host or from gilza client requests
-- otherwise clients would simulate projectile arc on their end, and since the detonation happens much faster because of extra velocity, and is host controlled,
-- clients see the explosion happening extremely quickly and closer to the spawn position after the projectile has spawned in.
-- this way we delay spawn sync until we fully simulate the arc on host's end, and afterwards tell clients to spawn stuff in right before it explodes.
function ProjectileBase.throw_projectile(projectile_type, pos, dir, owner_peer_id)
	if not ProjectileBase.check_time_cheat(projectile_type, owner_peer_id) then
		return
	end

	local tweak_entry = tweak_data.blackmarket.projectiles[projectile_type]
	local unit_name = Idstring(not Network:is_server() and tweak_entry.local_unit or tweak_entry.unit)

	if not PackageManager:has(IDS_UNIT, unit_name) then
		Application:error("[ProjectileBase.throw_projectile] Trying to spawn an unloaded projectile:", unit_name)

		return
	end

	local unit = World:spawn_unit(unit_name, pos, Rotation(dir, math.UP))

	if owner_peer_id and managers.network:session() then
		local peer = managers.network:session():peer(owner_peer_id)
		local thrower_unit = peer and peer:unit()

		if alive(thrower_unit) then
			unit:base():set_thrower_unit(thrower_unit, true, false)

			if not tweak_entry.throwable and thrower_unit:movement() and thrower_unit:movement():current_state() then
				unit:base():set_weapon_unit(thrower_unit:movement():current_state()._equipped_unit)
			end
		end
	end

	unit:base():throw({
		dir = dir,
		projectile_entry = projectile_type
	})

	if unit:base().set_owner_peer_id then
		unit:base():set_owner_peer_id(owner_peer_id)
	end

	local projectile_type_index = tweak_data.blackmarket:get_index_from_projectile_id(projectile_type)
	
	local Gilza_projectile_fakes = {
		launcher_velocity = "launcher_frag",
		launcher_velocity_china = "launcher_frag_china",
		launcher_velocity_m32 = "launcher_frag_m32",
		launcher_velocity_slap = "launcher_frag_slap",
		underbarrel_velocity_frag = "launcher_m203",
		underbarrel_velocity_frag_groza = "underbarrel_m203_groza"
	}
	
	if Network:is_server() and Gilza_projectile_fakes[projectile_type] then
		Gilza.HV_projectile_units = Gilza.HV_projectile_units or {}
		
		local fake_index = tweak_data.blackmarket:get_index_from_projectile_id(Gilza_projectile_fakes[projectile_type])
		
		local new_entry = {
			unit = unit:id() ~= -1 and unit or nil,
			unit_dir = dir,
			index = fake_index,
			owner_id = owner_peer_id or 0
		}
		table.insert(Gilza.HV_projectile_units, new_entry)
	else
		managers.network:session():send_to_peers_synched("sync_throw_projectile", unit:id() ~= -1 and unit or nil, pos, dir, projectile_type_index, owner_peer_id or 0)
	end

	if tweak_data.blackmarket.projectiles[projectile_type].impact_detonation then
		unit:damage():add_body_collision_callback(callback(unit:base(), unit:base(), "clbk_impact"))
		unit:base():create_sweep_data()
	end

	return unit
end

-- track HV round's "last" position to spawn it whereever it was 1 frame before the explosion
Hooks:PreHook(ProjectileBase, "update", "Gilza_pre_ProjectileBase_clbk_impact", function(self, unit, t, dt)
	if Network:is_server() and Gilza.HV_projectile_units and next(Gilza.HV_projectile_units) then
		for tbl, data in pairs(Gilza.HV_projectile_units) do
			if data.unit == unit then
				if self._sweep_data then
					data.last_pos = self._sweep_data.last_pos
				end
			end
		end
	end
end)