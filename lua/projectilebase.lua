-- whenever HV round spawn is requested by user host or a fellow gilza client simulate proper flying arc on client's POV by replacing the round with xm25 (arbiter) projectile.
-- sinde damage is host contolled, we can just make sure that it deals proper damage in fraggrenade.lua,
-- while the rest of properties are 1 to 1 to both standard launcher ammo and standard xm25 ammo
-- if we are playing as client we never send host any bullshit and just use standard ammunition
function ProjectileBase.throw_projectile(projectile_type, pos, dir, owner_peer_id)
	if not ProjectileBase.check_time_cheat(projectile_type, owner_peer_id) then
		return
	end

	local tweak_entry = tweak_data.blackmarket.projectiles[projectile_type]
	local unit_name = Idstring(not Network:is_server() and tweak_entry.local_unit or tweak_entry.unit)
	
	local Gilza_projectiles = {
		launcher_velocity = true,
		launcher_velocity_china = true,
		launcher_velocity_m32 = true,
		launcher_velocity_slap = true,
		underbarrel_velocity_frag = true,
		underbarrel_velocity_frag_groza = true
	}
	local is_round_a_Gilza_HV = Gilza_projectiles[projectile_type] and true or false
	if Network:is_server() and is_round_a_Gilza_HV then
		unit_name = Idstring("units/pd2_dlc_tng/weapons/wpn_arbiter_frag_grenade/wpn_arbiter_frag_grenade")
	end
	
	if not PackageManager:has(IDS_UNIT, unit_name) then
		Application:error("[ProjectileBase.throw_projectile] Trying to spawn an unloaded projectile:", unit_name)

		return
	end

	local unit = World:spawn_unit(unit_name, pos, Rotation(dir, math.UP))
	
	if Network:is_server() and is_round_a_Gilza_HV then
		Gilza.HV_projectile_units = Gilza.HV_projectile_units or {}
		local new_entry = {
			unit = unit:id() ~= -1 and unit or nil,
			proj_type = projectile_type
		}
		table.insert(Gilza.HV_projectile_units, new_entry)
	end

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
	
	if Network:is_server() and is_round_a_Gilza_HV then
		projectile_type_index = tweak_data.blackmarket:get_index_from_projectile_id("launcher_frag_arbiter")
	end
	
	managers.network:session():send_to_peers_synched("sync_throw_projectile", unit:id() ~= -1 and unit or nil, pos, dir, projectile_type_index, owner_peer_id or 0)

	if tweak_data.blackmarket.projectiles[projectile_type].impact_detonation then
		unit:damage():add_body_collision_callback(callback(unit:base(), unit:base(), "clbk_impact"))
		unit:base():create_sweep_data()
	end

	return unit
end
