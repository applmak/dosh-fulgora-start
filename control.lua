local crash_site = require("crash-site")
local util = require("util")

local function correct_space_locations()
  local force = game.forces.player
  force.unlock_space_location("fulgora")
  local technology = force.technologies["planet-discovery-nauvis"]
  if technology and not technology.researched then
    force.lock_space_location("nauvis")
  end
end

script.on_init(function()
  -- Mod must be started at start of game.
  if game.tick > 0 then
    storage.init = true
    game.print{"", "[Fulgora Start]: ", {"dosh-fulgora-start.start-new-game"}}
    return
  end

  if remote.interfaces.freeplay then
    if storage.disable_crashsite == nil then
      storage.disable_crashsite = remote.call("freeplay", "get_disable_crashsite")
    end
    if storage.skip_intro == nil then
      storage.skip_intro = remote.call("freeplay", "get_skip_intro")
    end

    remote.call("freeplay", "set_disable_crashsite", true)
    remote.call("freeplay", "set_skip_intro", true)
  end

  -- Start with some handy items:
  storage.crashed_ship_items = {
    ["firearm-magazine"] = 8,
    ["personal-roboport-equipment"] = 1,
    ["solar-panel-equipment"] = 10,
    ["construction-robot"] = 10,
    ["modular-armor"] = 1,
  }
  storage.crashed_debris_items = {
    ["iron-plate"] = 8,
    ["electric-pole"] = 25
  }
  storage.crashed_ship_parts = crash_site.default_ship_parts()

  local force = game.forces.player

  -- Skip critical gated research:
  -- Requires crafting iron plates:
  force.technologies["steam-power"].researched = true
  -- Requires crafting copper plates:
  force.technologies["electronics"].researched = true
  -- Required for lightning protection, and, like, we're on Fulgora.
  force.technologies["planet-discovery-fulgora"].researched = true
  -- Requires building oil well & pumping:
  force.technologies["oil-processing"].researched = true
  -- Requires sulfur, which you can only get via cracking.
  force.technologies["advanced-oil-processing"].researched = true

  -- Disable requested chests to make it more interesting.
  force.technologies["logistic-system"].enabled = false

  -- Allow very early ice melting to get water.
  force.recipes["ice-melting"].enabled = true

  correct_space_locations()
end)

local function get_starting_message()
  if storage.custom_intro_message then
    return storage.custom_intro_message
  end
  if script.active_mods["space-age"] then
    return {"msg-intro-space-age"}
  end
  return {"msg-intro"}
end

local function show_intro_message(player)
  if storage.skip_intro then return end

  if game.is_multiplayer() then
    player.print(get_starting_message())
  else
    game.show_message_dialog{text = get_starting_message()}
  end
end


local error_format_string = [[

Could not find non-colliding position on Fulgora.

[color=red]Please ensure the planet has walkable tiles when the surface is created.[/color]
]]

local function respawn_player(player)
  local position = storage.surface.find_non_colliding_position("character", {0, 0}, 1000, 1)
  assert(position, error_format_string)

  player.teleport(position, storage.surface)
  if storage.planet ~= "none" and not storage.nauvis_visited then
    local nauvis = game.get_surface("nauvis") --[[@as LuaSurface]]
    nauvis.clear()
  end
end

script.on_event(defines.events.on_player_created, function(event)
  if not storage.init then
    storage.surface = storage.surface or game.planets["fulgora"].create_surface()
    storage.surface.request_to_generate_chunks({0, 0}, 3)
    storage.surface.force_generate_chunk_requests()

    correct_space_locations()
  end

  local player = game.get_player(event.player_index) --[[@as LuaPlayer]]
  local surface = storage.surface
  if surface then
    respawn_player(player)
  end

  if not storage.init then
    storage.init = true
    
    local r = 200
    local force = player.force
    local origin = force.get_spawn_position(surface)
    force.chart(surface, {{origin.x - r, origin.y - r}, {origin.x + r, origin.y + r}})

    if not storage.disable_crashsite then
      -- If we are running the crash cutscene, set it up, then exit, relying on events to continue the setup.
      surface.daytime = 0.7
      crash_site.create_crash_site(surface, {-5,-6}, util.copy(storage.crashed_ship_items), util.copy(storage.crashed_debris_items), util.copy(storage.crashed_ship_parts))
      util.remove_safe(player, storage.crashed_ship_items)
      util.remove_safe(player, storage.crashed_debris_items)
      player.get_main_inventory().sort_and_merge()
      if player.character then
        player.character.destructible = false
        storage.crash_site_cutscene_active = true
        crash_site.create_cutscene(player, {-5, -4})
      end
      return
    end
  end
  show_intro_message(player)
end)

script.on_event(defines.events.on_player_changed_surface, function(event)
  local player = game.get_player(event.player_index) --[[@as LuaPlayer]]
  if event.surface_index == nil and player.controller_type == defines.controllers.ghost then
    respawn_player(player)
  end
  if player.surface.name == "nauvis" then
    storage.nauvis_visited = true
  end
end)

script.on_event(defines.events.on_cutscene_waypoint_reached, function(event)
  if not storage.crash_site_cutscene_active then return end
  if not crash_site.is_crash_site_cutscene(event) then return end

  local player = game.get_player(event.player_index) --[[@as LuaPlayer]]

  player.exit_cutscene()
  show_intro_message(player)
end)

---@param event EventData.CustomInputEvent
script.on_event("crash-site-skip-cutscene", function(event)
  if not storage.crash_site_cutscene_active then return end
  if event.player_index ~= 1 then return end
  local player = game.get_player(event.player_index) --[[@as LuaPlayer]]
  if player.controller_type == defines.controllers.cutscene then
    player.exit_cutscene()
  end
end)

script.on_event(defines.events.on_cutscene_cancelled, function(event)
  if not storage.crash_site_cutscene_active then return end
  if event.player_index ~= 1 then return end
  storage.crash_site_cutscene_active = nil
  local player = game.get_player(event.player_index) --[[@as LuaPlayer]]
  if player.gui.screen.skip_cutscene_label then
    player.gui.screen.skip_cutscene_label.destroy()
  end
  if player.character then
    player.character.destructible = true
  end
  player.zoom = 1.5
end)
