-- keep track of tying in chat if speed junkie deck is used, cause we don't want for socialising to make the player weaker
Hooks:PostHook(HUDChat, "key_press", "Gilza_HUDChat_key_press_post", function(self, o, k)
	if managers.player:has_category_upgrade("player", "speed_junkie_meter") and managers.player._Gilza_junkie then
		if k == Idstring("enter") or k == Idstring("esc") then
			managers.player._Gilza_junkie.last_interacted_with_chat = 0
		else
			managers.player._Gilza_junkie.last_interacted_with_chat = Application:time()
		end
	end
end)
