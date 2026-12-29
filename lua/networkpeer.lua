if not Gilza then
	dofile("mods/Gilza/lua/1_GilzaBase.lua")
end

Hooks:PostHook(NetworkPeer, "set_loading", "Gilza_set_loading", function(self, state)
	if managers.network and managers.network._session and Network:is_server() and state == false then
		Gilza:SendSyncToPeer(self:id())
	end
end)

Hooks:Add("NetworkManagerOnPeerAdded", "Gilza_onpeeradded", function(peer, peer_id)
	Gilza:SendSyncToPeer(peer_id)
end)
