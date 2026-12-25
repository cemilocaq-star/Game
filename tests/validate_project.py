from pathlib import Path
import re
import struct

ROOT = Path(__file__).resolve().parents[1]
errors = []

required = [
    "project.godot", "main.tscn", "scripts/main.gd", "scripts/player.gd", "scripts/weapon_model.gd", "scripts/weapon_catalog.gd", "tools/build_weapon_icons.gd", "assets/weapons/models/CREDITS.md", "scripts/character_visuals.gd", "scripts/character_motion_rig.gd", "scripts/map_world_builder.gd", "scripts/maps/map_citadel.gd", "scripts/combat_fx.gd",
    "scripts/oxenwar_supabase.gd", "scripts/oxenwar_menu.gd", "scripts/oxenwar_i18n.gd", "supabase/migrations/20261115120000_oxenwar_server_directory.sql", "scripts/fps_ui.gd", "tests/test_menu_ui.gd", "scripts/net_sync.gd", "scripts/weapon_feel.gd", "tests/test_net_sync.gd", "tests/test_event_scheduling.gd", "tests/test_third_person_view.gd", "scripts/sfx_bank.gd", "scripts/sfx_director.gd", "tests/test_sfx_bank.gd", "scripts/weapon_audio.gd", "scripts/sound_occlusion.gd", "tests/test_weapon_audio.gd", "tests/test_weapon_feel.gd", "tests/test_counter_strafe.gd", "scripts/face_expression.gd", "scripts/face_rig.gd", "tests/test_face_expression.gd", "tests/test_face_sync.gd", "tools/qa/measure_faces.gd", "tools/qa/capture_gameplay_faces.gd", "tests/test_server_spread.gd", "tests/test_ghost_rig_animation.gd", "scripts/sound_paths.gd", "scripts/world_audio.gd", "scripts/footstep_audio.gd", "scripts/audio_buses.gd", "scripts/room_acoustics.gd", "scripts/room_acoustics_driver.gd", "tests/test_sound_paths.gd", "tests/test_footsteps.gd", "tests/test_room_acoustics.gd", "scripts/ui/ui_theme.gd", "scripts/ui/ui_icons.gd", "scripts/ui/ui_platform.gd", "scripts/ui/scaled_root.gd", "scripts/ui/icon_button.gd", "scripts/ui/hud_plate.gd", "scripts/ui/stat_bar.gd", "scripts/ui/game_hud.gd", "scripts/ui/lobby_panel.gd", "scripts/ui/scoreboard_panel.gd", "scripts/ui/kill_feed_entry.gd", "tests/test_ui_foundation.gd", "tests/test_ui_hud.gd", "tests/test_pause_menu_layout.gd", "tests/test_menu_phone_layout.gd", "assets/ui/ICON_CREDITS.md", "assets/ui/fonts/Rajdhani-Bold.ttf", "assets/ui/icons/jump.svg", "assets/ui/icons/w_assault_rifle.png", "scripts/look_control.gd", "tests/test_look_control.gd", "tests/run_online_test.sh", "scripts/net_guard.gd", "tests/test_net_guard.gd", "scripts/player_reports.gd", "scripts/spectator.gd", "scripts/spectate_view.gd", "tests/test_player_reports.gd", "tests/test_spectator.gd", "tests/test_spectate_view.gd", "tests/test_scoreboard_panel.gd", "tests/test_killcam_integration.gd", "scripts/map_vote.gd", "scripts/time_of_day.gd", "scripts/ui/vote_panel.gd", "tests/test_map_vote.gd", "tests/test_vote_panel.gd", "scripts/weapon_skins.gd", "shaders/weapon_skin.gdshader", "tests/test_weapon_skins.gd", "tests/test_skins_ui.gd", "scripts/maps/citadel_callouts.gd", "tests/test_map_competitive.gd", "tools/qa/capture_sites.gd", "tools/qa/capture_skins.gd", "tools/qa/capture_time_of_day.gd", "supabase/migrations/20261203120000_oxenwar_player_reports.sql", "tests/run_abuse_test.sh", "tests/online/abuse_server.gd", "tests/online/abuse_client.gd", "tests/online/online_server.gd", "tests/online/online_client.gd", "tests/online/network_under_test.gd", "tests/online/stub_player.gd", "scripts/weapon_viewmodel_anim.gd", "tests/test_weapon_viewmodel_anim.gd", "tests/test_weapon_view_integration.gd", "scripts/weapon_hold.gd", "tests/test_weapon_hold.gd", "scripts/map_flow_analysis.gd", "tests/test_map_flow_analysis.gd", "tests/test_map_flow.gd", "scripts/maps/citadel/citadel_kit.gd", "scripts/maps/citadel/models/banner_model.gd", "scripts/maps/citadel/models/bell_tower_model.gd", "scripts/maps/citadel/models/bridge_model.gd", "scripts/maps/citadel/models/cart_model.gd", "scripts/maps/citadel/models/crate_model.gd", "scripts/maps/citadel/models/door_frame_model.gd", "scripts/maps/citadel/models/hoarding_model.gd", "scripts/maps/citadel/models/house_model.gd", "scripts/maps/citadel/models/inn_model.gd", "scripts/maps/citadel/models/lamp_model.gd", "scripts/maps/citadel/models/rock_model.gd", "scripts/maps/citadel/models/stall_model.gd", "scripts/maps/citadel/models/torch_model.gd", "scripts/maps/citadel/models/town_hall_model.gd", "scripts/maps/citadel/models/tree_model.gd", "scripts/maps/citadel/models/window_model.gd", "scripts/maps/citadel/zones/avenue_zone.gd", "scripts/maps/citadel/zones/base_zone.gd", "scripts/maps/citadel/zones/bomb_sites_zone.gd", "scripts/maps/citadel/zones/canal_zone.gd", "scripts/maps/citadel/zones/details_more_zone.gd", "scripts/maps/citadel/zones/details_props_zone.gd", "scripts/maps/citadel/zones/details_zone.gd", "scripts/maps/citadel/zones/market_zone.gd", "scripts/maps/citadel/zones/mid_blocks_zone.gd", "scripts/maps/citadel/zones/north_lane_zone.gd", "scripts/maps/citadel/zones/perimeter_zone.gd", "scripts/maps/citadel/zones/plaza_zone.gd", "scripts/maps/citadel/zones/props_zone.gd", "scripts/maps/citadel/zones/south_district_zone.gd", "tools/qa/citadel_fingerprint.gd", "tools/qa/citadel_extents.gd", "tests/test_touch_multitouch.gd", "tools/qa/capture_phone_hud.gd",
    "scripts/competitive_match.gd", "scripts/competitive_hud.gd", "tests/test_competitive_match.gd", "tests/test_competitive_room.gd", "tests/test_competitive_hud.gd", "tests/run_competitive_test.sh", "scripts/objective/energy_core_model.gd", "scripts/objective/energy_core_visual.gd", "shaders/energy_core.gdshader", "shaders/energy_core_fx.gdshader", "shaders/energy_core_beam.gdshader", "tests/test_energy_core.gd", "scripts/viewmodel_fx.gd", "scripts/viewmodel_arms.gd", "shaders/viewmodel_surface.gdshader", "tests/test_viewmodel.gd", "tools/qa/capture_viewmodel.gd", "scripts/viewmodel_arm_rig.gd", "tests/test_viewmodel_rig.gd", "tools/qa/capture_viewmodel_states.gd", "docs/overhaul/ART_DIRECTION.md", "tests/test_art_direction.gd", "scripts/objective/bomb_carry.gd", "tests/test_bomb_carry.gd", "scripts/maps/trim_visuals.gd", "tests/test_trim_visuals.gd", "scripts/maps/relief_visuals.gd", "tests/test_relief_visuals.gd", "docs/overhaul/practice_bots.md", "docs/overhaul/SERVER_247.md", "tests/test_server_status.gd", "tests/test_server_compat.gd", "scripts/server_status.gd", "scripts/bots/bot_nav.gd", "scripts/bots/bot_ballistics.gd", "scripts/bots/practice_bots.gd", "maps/citadel/bot_nav.json", "tools/qa/build_bot_nav.gd", "tools/qa/capture_practice.gd", "tests/test_practice_bots.gd", "tests/test_practice_integration.gd", "tools/qa/relief_stats.gd", "scripts/maps/water_effects.gd", "tests/test_water_effects.gd", "tests/test_lod_chains.gd", "tools/qa/capture_lod_figures.gd", "tools/qa/compare_render.py", "tools/qa/measure_tiers.sh", "tools/qa/trim_stats.gd", "tools/qa/measure_characters.gd", "tools/map_audit/map_audit.py", "tools/map_audit/audit_probe.gd", "tests/test_map_audit.py", "maps/citadel/audit.json", "scripts/maps/wall_textures.gd", "tests/test_wall_textures.gd", "scripts/maps/water_visuals.gd", "shaders/water_surface.gdshader", "shaders/waterfall.gdshader", "shaders/water_splash.gdshader", "tests/test_water_visuals.gd", "tests/test_quality_profiles.gd", "scripts/perf_probe.gd", "tests/test_perf_probe.gd", "tools/map_audit/classify.py", "tests/test_map_classify.py", "tests/test_zfight_bias.gd", "scripts/maps/citadel/zfight_bias.gd", "maps/citadel/findings.json", "tests/test_perf_probe_game.gd", "tools/qa/capture_water.gd", "tools/qa/make_water_sheet.py", "tools/qa/capture_map_views.gd", "tools/verify_invariants/verify_invariants.py", "tools/verify_invariants/probe.gd", "tests/online/competitive_client.gd", "tests/online/drain_client.gd", "tests/run_drain_test.sh",
    "scripts/oxenwar_network.gd", "scripts/oxenwar_remote_player.gd", "scripts/oxenwar_server_player.gd", "server/README.md", "Dockerfile", "fly.toml", "render.yaml",
    "export_presets.cfg", "README.md", "docs/MIGRATION_AUDIT_AZ.md",
    "supabase/migrations/20261109114619_oxenwar_social_foundation.sql",
    "supabase/migrations/20261109114653_oxenwar_permissions_hardening.sql",
    "supabase/migrations/20261109123936_oxenwar_server_authoritative_stats.sql",
    "supabase/migrations/20261109124756_oxenwar_one_time_game_tickets.sql",
    "supabase/migrations/20261109125313_oxenwar_deny_client_ticket_access.sql",
    "supabase/config.toml",
    "supabase/functions/oxenwar-server-sync/index.ts",
    "supabase/functions/oxenwar-username-auth/index.ts",
    "supabase/migrations/20261109185916_oxenwar_username_only_auth.sql",
    "supabase/migrations/20261109114858_oxenwar_free_accessories.sql",
    "supabase/migrations/20261109143000_oxenwar_hero_inspired_outfits.sql",
    "supabase/migrations/20261109170000_oxenwar_career_statistics.sql",
    "assets/DuckBeacon_Mascot.glb", "assets/CosmicHalo_Cosmetic.glb",
    "assets/audio/event-start.ogg", "assets/audio/event-freeze.ogg",
    "assets/audio/event-reward.ogg", "assets/audio/event-bonk.ogg",
    "assets/audio/event-end.ogg", "assets/audio/sfx/hit-light.ogg", "assets/audio/sfx/hit-medium.ogg", "assets/audio/sfx/hit-heavy.ogg", "assets/audio/sfx/land.ogg", "assets/audio/sfx/menu-move.ogg", "assets/audio/sfx/menu-confirm.ogg", "assets/audio/sfx/menu-back.ogg", "assets/audio/sfx/respawn.ogg", "assets/audio/sfx/throw.ogg", "assets/audio/event-music-loop.ogg",
    "tools/fetch_open_audio_assets.py", "docs/EVENT_AUDIO_ASSETS.md",
    "scripts/progression.gd", "scripts/graphics_manager.gd", "scripts/oxenwar_event_fx.gd", "shaders/neon_surface.gdshader",
    "tools/set_android_version.py", "tests/test_android_version.py",
    "tests/test_live_websocket_proxy.py", "tests/test_character_motion_rig.gd",
    "scripts/lan_discovery.gd", "scripts/server_list.gd", "scripts/skeletal_avatar.gd", "scripts/soldier_builder.gd", "tools/qa/capture_soldiers.gd", "tools/qa/capture_wide.gd", "tests/test_skeletal_avatar.gd", "assets/characters/kaykit/Rogue.glb", "assets/characters/kaykit/CREDITS.md", "tests/test_server_list.gd", "servers.json", "scripts/lan_host.gd", "tests/test_lan_discovery.gd", "tests/test_open_host.gd",
    "tests/test_guest_menu.gd", "scripts/emote_catalog.gd", "tests/run_open_server_test.sh", "tests/online/open_client.gd", "Evidence/.gdignore", "baseline/.gdignore", "tests/net_proxy.py", "tests/run_netcond_test.sh", "docs/overhaul/network_conditions.md",
]
for rel in required:
    if not (ROOT / rel).is_file():
        errors.append(f"missing: {rel}")

for rel in [
    "assets/DuckBeacon_Mascot.glb", "assets/CosmicHalo_Cosmetic.glb",
]:
    path = ROOT / rel
    if path.exists():
        data = path.read_bytes()
        if len(data) < 12 or data[:4] != b"glTF" or struct.unpack_from("<I", data, 8)[0] != len(data):
            errors.append(f"invalid GLB header/length: {rel}")

def read(rel):
    path = ROOT / rel
    return path.read_text(encoding="utf-8") if path.exists() else ""

project = read("project.godot")
main = read("scripts/main.gd")
player = read("scripts/player.gd")
backend = read("scripts/oxenwar_supabase.gd")
network = read("scripts/oxenwar_network.gd")
menu = read("scripts/oxenwar_menu.gd")
i18n = read("scripts/oxenwar_i18n.gd")
workflow = read(".github/workflows/godot-ci.yml")
presets = read("export_presets.cfg")
readme = read("README.md")
map_builder = read("scripts/map_world_builder.gd")
character_visuals = read("scripts/character_visuals.gd")
character_rig = read("scripts/character_motion_rig.gd")

checks = [
    ('config/name="OxenWar"', project, "OxenWar application name"),
    ("textures/vram_compression/import_etc2_astc=true", project, "Android ETC2/ASTC texture import required by Godot export"),
    ("OxenWarMainMenu", main, "OxenWar menu integration"),
    ('const MAP_WORLD_SCRIPT = preload("res://scripts/map_world_builder.gd")', main, "procedural exploration map builder integration"),
    ("CITADEL DISTRICT", read("scripts/arena_layout.gd"), "Citadel District is the arena map"),
    ("static func base_boxes() -> Array[Dictionary]", read("scripts/maps/map_citadel.gd"), "Citadel base collision"),
    ("static func spawn_position(team_id: String, slot: int)", read("scripts/maps/map_citadel.gd"), "Citadel team spawns"),
    ("static func objective_site(site_id: String)", read("scripts/maps/map_citadel.gd"), "Citadel demolition sites"),
    ("HeadPivot", character_visuals, "oversized animated troll head"),
    ("EyeWhite_", character_visuals, "expressive troll face geometry"),
    ("FriendlyBadge", character_visuals, "non-combat character costume details"),
    ('get_node_or_null("CharacterDetailPass")', character_rig, "head animation linked to motion rig"),
    ("OnlinePresenceHeartbeat", main, "presence heartbeat"),
    ('get_cmdline_user_args().has("--server")', main, "dedicated server entry point"),
    ("_start_multiplayer_client", main, "multiplayer client startup"),
    ("SCRIPT ERROR: (Parse Error|Compile Error)", workflow, "CI import fails on GDScript parse/compile errors"),
    ("ERROR: Failed to load script", workflow, "CI import fails on unloaded GDScript resources"),
    ("func _configured_server_host() -> String:", main, "server host configuration resolver"),
    ('ProjectSettings.get_setting("oxenwar/server_host", "")', main, "no implicit localhost multiplayer fallback"),
    ("MULTIPLAYER • Finding a server...", main, "explicit server discovery status"),
    ("_on_remote_player_state", main, "remote player rendering"),
    ('@rpc("any_peer", "call_remote", "unreliable_ordered")', read("scripts/oxenwar_network.gd"), "server movement RPC"),
    ("MAX_CLIENTS := 32", read("scripts/oxenwar_network.gd"), "dedicated server capacity"),
    ("_server_submit_input", read("scripts/oxenwar_network.gd"), "server-owned input handling"),
    ("move_and_slide()", read("scripts/oxenwar_server_player.gd"), "server-side physics simulation"),
    ("FREEZE_FRAME", read("scripts/oxenwar_network.gd"), "server-scheduled freeze event"),
    ("_build_event_artifact", read("scripts/oxenwar_event_fx.gd"), "event-specific animated 3D centerpiece"),
    ("event-freeze.ogg", read("scripts/oxenwar_event_fx.gd"), "freeze event sound cue"),
    ("event-reward.ogg", read("scripts/oxenwar_event_fx.gd"), "reward event sound cue"),
    ("event-music-loop.ogg", read("scripts/oxenwar_event_fx.gd"), "licensed event music loop"),
    ("FOOTSTEPS.detect", player, "surface-aware footstep detection"),
    ("_make_stream", read("scripts/footstep_audio.gd"), "procedural surface footstep SFX"),
    ("SurfaceFootstepAudio", player, "3D positional footstep audio"),
    ("OriginalEventSynth", read("scripts/oxenwar_event_fx.gd"), "original synthesized event audio"),
    ("FREEZE_FRAME", read("scripts/oxenwar_server_player.gd"), "server-authoritative freeze event"),
    ("FrostedArenaFloor", read("scripts/oxenwar_event_fx.gd"), "ice event visuals"),
    ("_start_synth_music", read("scripts/oxenwar_event_fx.gd"), "original event audio"),
    ("_redeem_game_ticket", read("scripts/oxenwar_network.gd"), "one-time ticket redemption"),
    ('# The client sends its selected lobby action after receiving this result.', read("scripts/oxenwar_network.gd"), "server waits for selected lobby action instead of creating a phantom match"),

    ("issue_ticket", read("scripts/oxenwar_network.gd"), "HTTPS game ticket issuance"),
    ("HMAC", read("supabase/functions/oxenwar-server-sync/index.ts"), "signed one-time ticket validation"),
    ("oxenwar_game_tickets", read("supabase/migrations/20261109124756_oxenwar_one_time_game_tickets.sql"), "single-use ticket storage"),
    ("using (false)", read("supabase/migrations/20261109125313_oxenwar_deny_client_ticket_access.sql"), "explicit client denial on ticket tables"),
    ("check_friend", read("supabase/functions/oxenwar-server-sync/index.ts"), "server-side friendship check"),
    ("sync_result", read("supabase/functions/oxenwar-server-sync/index.ts"), "server-only result sync"),
    ("_server_join_room", read("scripts/oxenwar_network.gd"), "friend room join RPC"),
    ("_server_quick_match", read("scripts/oxenwar_network.gd"), "public matchmaking"),

    ("session_restored_on_auth", network, "client receives reconnect restoration state"),
    ("actions/cache@v4", workflow, "persistent Android debug signing key cache"),
    ("if: github.event_name != 'pull_request'", workflow, "signing cache is not exposed to pull request builds"),
    ("oxenwar-android-debug-keystore-v1", workflow, "stable Android signing cache key"),
    ("set_android_version.py", workflow, "unique Android version code per CI build"),
    ('"team_id": str(_server_players[peer_id].team_id)', network, "reconnect session stores team assignment"),
    ('player.team_id = restored_team if restored_team in ["red", "blue"] else ""', network, "reconnect restores validated team assignment"),
    ('"kill_streak": int(_server_players[peer_id].kill_streak)', network, "reconnect session stores kill streak"),
    ('player.stamina = clampf(float(restored.get("stamina", 100.0)), 0.0, 100.0)', network, "reconnect restores bounded stamina"),
    ('"secret_404_found": bool(_server_players[peer_id].secret_404_found)', network, "reconnect session stores secret collectible state"),
    ("if pending_launch_action.is_empty():", main, "reconnect does not blindly start a second match"),
    ("if not network.session_restored_on_auth:", main, "only new sessions are auto-queued after reconnect"),
    ("ROOM_GRACE_SECONDS := 30.0", read("scripts/oxenwar_network.gd"), "reconnect reservation"),
    ("player_stats", read("supabase/migrations/20261109123936_oxenwar_server_authoritative_stats.sql"), "server-owned stats schema"),
    ("total_kills", read("supabase/migrations/20261109170000_oxenwar_career_statistics.sql"), "career kill aggregates"),
    ("matches_won", read("supabase/migrations/20261109170000_oxenwar_career_statistics.sql"), "career win/loss aggregates"),
    ("best_damage", read("supabase/migrations/20261109170000_oxenwar_career_statistics.sql"), "best match damage record"),
    ("get_player_stats", read("scripts/oxenwar_supabase.gd"), "career stats read API"),
    ("_render_stats", read("scripts/oxenwar_menu.gd"), "career statistics profile tab"),
    ("_rank_for_xp", read("scripts/oxenwar_menu.gd"), "XP-derived competitive rank"),
    ('"minimum":12000', read("scripts/oxenwar_menu.gd"), "Master rank XP threshold"),
    ("_render_rank_progress", read("scripts/oxenwar_menu.gd"), "rank progression UI"),
    ("match_xp", read("scripts/oxenwar_network.gd"), "server-authoritative per-match XP snapshot"),
    ("_rank_for_total_xp", read("scripts/main.gd"), "post-match rank transition calculation"),
    ("_add_match_xp_card", read("scripts/main.gd"), "match XP reward and rank badge UI"),
    ("RANK UP!", read("scripts/main.gd"), "rank-up celebration state"),
    ("rank_diamond", read("scripts/oxenwar_i18n.gd"), "localized rank labels"),

    ("p_playtime_seconds", read("supabase/functions/oxenwar-server-sync/index.ts"), "validated playtime persistence"),
    ("match_outcome = outcome", read("scripts/oxenwar_network.gd"), "server-derived win/loss outcome"),
    ("var match_outcome := \"abandoned\"", read("scripts/oxenwar_server_player.gd"), "per-match outcome state"),
    ("_persist_result_values", read("scripts/oxenwar_network.gd"), "server-side career result persistence"),

    ("oxenwar_apply_server_result", read("supabase/functions/oxenwar-server-sync/index.ts"), "server result persistence function"),
    ("OXENWAR_SERVER_SECRET", read("scripts/oxenwar_network.gd"), "server-only persistence secret"),
    ('if _server_secret.is_empty():', read("scripts/oxenwar_network.gd"), "dedicated server refuses missing authentication secret"),
    ('OXENWAR_SERVER_SECRET is required; refusing to start dedicated server.', read("scripts/oxenwar_network.gd"), "clear fail-closed server configuration error"),
    ('OS.get_environment("OXENWAR_TRANSPORT")', read("scripts/oxenwar_network.gd"), "configurable UDP or WebSocket transport"),
    ("WebSocketMultiplayerPeer.new()", read("scripts/oxenwar_network.gd"), "WebSocket multiplayer transport"),
    ('websocket_port := int(OS.get_environment("OXENWAR_PORT"))', read("scripts/oxenwar_network.gd"), "private Godot WebSocket port avoids Render public port conflict"),
    ('"GET /health "', read("server/render_entrypoint.py"), "Render HTTP health endpoint"),
    ("OXENWAR_GAME_PATH", read("server/render_entrypoint.py"), "Render entrypoint supports local CI project path"),
    ("asyncio.start_server(_handle_client, \"0.0.0.0\", PUBLIC_PORT)", read("server/render_entrypoint.py"), "public Render port bound on all interfaces"),
    ('"python3", "/game/server/render_entrypoint.py"', read("Dockerfile"), "container runs Render health and WebSocket proxy"),
    ("healthCheckPath: /health", read("render.yaml"), "Render blueprint checks the health endpoint"),

    ('websocket_peer.create_server(websocket_port, bind_address)', read("scripts/oxenwar_network.gd"), "hosted WebSocket server binds injected port"),
    ('bind_address = "0.0.0.0"', read("scripts/oxenwar_network.gd"), "hosted WebSocket server listens on all interfaces unless told otherwise"),
    ("websocket_peer.create_client(_last_host)", read("scripts/oxenwar_network.gd"), "client supports ws/wss URL"),

    ('Verify dedicated server rejects missing secret', workflow, "CI negative test for missing server secret"),
    ('ci-smoke-test-only-not-production', workflow, "CI server smoke test uses a non-production test secret"),
    ("FREEZE FRAME — MOVEMENT PAUSED", main, "freeze event localization label"),
    ("cosmetic_accessory", main, "player accessory integration"),
    ("_add_selected_accessory", player, "visible accessory customization"),
    ("friend_requests", backend, "friend request API"),
    ("refresh_token", backend, "session refresh"),
    ("PUBLISHABLE_KEY", backend, "Supabase publishable-key client"),
    ("/functions/v1/oxenwar-username-auth", backend, "username-only auth Edge Function client"),
    ('"action": "register"', backend, "username-only registration request"),
    ('"action": "login"', backend, "username-only login request"),
    ("oxenwar_lookup_auth_email", read("supabase/functions/oxenwar-username-auth/index.ts"), "server-side username-to-auth lookup"),
    ("oxenwar_consume_username_auth_attempt", read("supabase/functions/oxenwar-username-auth/index.ts"), "database-backed auth rate limiting"),
    ("createUser", read("supabase/functions/oxenwar-username-auth/index.ts"), "server-side account creation"),
    ("signInWithPassword", read("supabase/functions/oxenwar-username-auth/index.ts"), "server-side password verification"),
    ("accounts.oxenwar.invalid", read("supabase/functions/oxenwar-username-auth/index.ts"), "non-routable internal auth alias"),
    ("accessory_id", menu, "accessory selection"),
    ("outfit_iron_vanguard", player, "Iron Vanguard hero-inspired skin"),
    ("outfit_web_sentinel", player, "Web Sentinel hero-inspired skin"),
    ("outfit_id", read("scripts/oxenwar_network.gd"), "remote cosmetic replication"),
    ("team_deathmatch", read("scripts/oxenwar_network.gd"), "server-assigned team deathmatch mode"),
    ("king_of_the_hill", read("scripts/oxenwar_network.gd"), "server-authoritative King of the Hill mode"),
    ("hill_control", read("scripts/oxenwar_network.gd"), "server-side capture progress"),
    ("hill_points_red", read("scripts/oxenwar_network.gd"), "server-side red objective score"),
    ("hill_points_blue", read("scripts/oxenwar_network.gd"), "server-side blue objective score"),
    ("var kills := 0", read("scripts/oxenwar_server_player.gd"), "server-owned kill counter"),
    ("shooter.kills += 1", read("scripts/oxenwar_network.gd"), "kill credited on blaster elimination"),
    ("_server_players[owner_peer].kills += 1", read("scripts/oxenwar_network.gd"), "kill credited on grenade elimination"),
    ("kill_streak += 1", read("scripts/oxenwar_network.gd"), "server-owned consecutive kill counter"),
    ("best_kill_streak", read("scripts/oxenwar_server_player.gd"), "best match kill streak tracking"),
    ("_award_killstreak", read("scripts/oxenwar_network.gd"), "server-validated killstreak score bonuses"),
    ("_client_killstreak", read("scripts/oxenwar_network.gd"), "reliable killstreak announcement RPC"),
    ("KILL STREAK  x%d", read("scripts/main.gd"), "local killstreak HUD display"),
    ("DOMINATING", read("scripts/main.gd"), "killstreak milestone announcement"),
    ("blaster_mastery_xp", read("scripts/oxenwar_server_player.gd"), "server-owned blaster mastery XP"),
    ("grenade_mastery_xp", read("scripts/oxenwar_server_player.gd"), "server-owned grenade mastery XP"),
    ("_award_weapon_mastery", read("scripts/oxenwar_network.gd"), "mastery XP awarded only from validated combat events"),
    ("FIREARMS %s  •  GRENADE %s", read("scripts/main.gd"), "weapon mastery on the scoreboard"),
    ("_weapon_mastery_rank", read("scripts/main.gd"), "mastery rank thresholds"),
    ("WEAPON_STATS", read("scripts/oxenwar_network.gd"), "server-side arcade weapon registry"),
    ("_server_select_weapon", read("scripts/oxenwar_network.gd"), "server-validated weapon selection"),
    ("pellets", read("scripts/oxenwar_network.gd"), "server-side shotgun pellets"),
    ("request_select_weapon", read("scripts/main.gd"), "weapon selection UI integration"),
    ("weapon_next", read("scripts/main.gd"), "mobile and keyboard weapon cycling"),
    ("oxenwar_apply_weapon_mastery", read("supabase/migrations/20261109193000_oxenwar_weapon_mastery.sql"), "service-role-only persistent weapon mastery RPC"),
    ("player_weapon_mastery", read("supabase/migrations/20261109193000_oxenwar_weapon_mastery.sql"), "persistent weapon mastery table"),
    ("get_weapon_mastery", read("scripts/oxenwar_supabase.gd"), "authenticated persistent mastery read API"),
    ("_render_weapon_mastery", read("scripts/oxenwar_menu.gd"), "career mastery panel"),
    ("weapon_mastery_persistence_failed", read("supabase/functions/oxenwar-server-sync/index.ts"), "mastery persistence failure surfaced"),
    ("\"kills\": player.kills", read("scripts/oxenwar_network.gd"), "authoritative kill leaderboard snapshots"),
    ("MATCH RESULTS", main, "unified FFA, Team Deathmatch and King of the Hill results screen"),
    ("KING OF THE HILL", main, "King of the Hill lobby selector"),
    ("objective_label.text", main, "live hill objective HUD"),
    ("WINNER  %s  •  %d KILLS", main, "highest-kill winner announcement"),
    ("EMOTE_CATALOG.IDS", player, "emote key triggers from the shared catalog"),
    ("\"salute\"", read("scripts/emote_catalog.gd"), "extended emote list"),
    ("_make_emote_music", player, "original synthesized emote music"),
    ("LOOP_FORWARD", player, "looped original dance beat"),
    ("request_emote", read("scripts/oxenwar_network.gd"), "network emote request"),
    ("emote_id", read("scripts/oxenwar_network.gd"), "replicated emote state"),
    
    
    
    
    ("emote_robot", read("scripts/input_bindings.gd"), "robot emote input"),
    ("emote_wave", read("scripts/input_bindings.gd"), "wave emote input"),
    ('net.request_emote("")', player, "server receives emote stop state"),
    ("EMOTE_CATALOG.is_valid", read("scripts/oxenwar_network.gd"), "server validates robot emote"),
    ("EMOTE_CATALOG.sanitize", read("scripts/oxenwar_network.gd"), "server validates wave emote"),
    ('state["collections"] = player.collection_counts.duplicate(true)', read("scripts/oxenwar_network.gd"), "authoritative collectible count snapshot"),
    ('state["secret_404_found"] = player.secret_404_found', read("scripts/oxenwar_network.gd"), "authoritative secret discovery snapshot"),
    ("_server_throw_grenade", read("scripts/oxenwar_network.gd"), "server-validated grenade throw"),
    ("_server_detonate_grenade", read("scripts/oxenwar_network.gd"), "server-authoritative grenade blast"),
    ("_server_step_grenades", read("scripts/oxenwar_network.gd"), "server grenade fuse and movement"),
    ("get_friend_presence", menu, "friend online/offline display"),
    ('"az"', i18n, "Azerbaijani localization"),
    ('"en"', i18n, "English localization"),
    ('"tr"', i18n, "Turkish localization"),
    ('"ru"', i18n, "Russian localization"),
    ("_setup_blaster", player, "first-person weapon model setup"),
    ("Marker3D.new()", read("scripts/weapon_model.gd"), "weapon models carry grip, support hand, muzzle and sight markers"),
    ("ADS_SIGHT_DROP", read("scripts/weapon_viewmodel_anim.gd"), "ADS aligned to each weapon's own sight line"),
    ("_view_anim.fire", player, "short visual blaster recoil animation"),
    ("request_reload", player, "reload animation"),
    ("WeaponPivot", player, "first-person weapon pivot layer"),
    ("make_weapon_stream(weapon_id: String)", player, "original weapon-specific synthesized audio"),
    ("_fire_blaster", player, "local blaster firing"),
    ("MOUSE_BUTTON_LEFT", main, "desktop blaster input"),
    ('_add_touch_button(root, "fire"', main, "mobile primary-action control"),
    ("_server_blaster_fire", read("scripts/oxenwar_network.gd"), "server-validated blaster fire"),
    ("_client_blaster_fx", read("scripts/oxenwar_network.gd"), "multiplayer blaster visual replication"),
    ("_last_blaster_ms", read("scripts/oxenwar_network.gd"), "server fire-rate validation"),
    ("apply_damage", read("scripts/oxenwar_server_player.gd"), "server health and death state"),
    ("respawn_at", read("scripts/oxenwar_server_player.gd"), "automatic respawn"),
    ('"health": player.health', read("scripts/oxenwar_network.gd"), "authoritative health snapshots"),
    ("health_bar", main, "health HUD bar"),
    ("K.O.", main, "local death and respawn notice"),
    ('WORLD_AUDIO.play_at(self, WEAPON_AUDIO.stream', main, "remote positional blaster audio starts a spatial stream"),
    ("RemoteWeaponAudio", main, "3D remote blaster sound source"),
    ("OxenWar.exe", presets, "OxenWar Windows export name"),
    ("OxenWar.apk", presets, "OxenWar Android export name"),
    ("OxenWar-Windows-x86_64", workflow, "OxenWar Windows artifact"),
    ("OxenWar-Android-arm64-debug", workflow, "OxenWar Android artifact"),
    ("multiplayer", readme.lower(), "multiplayer scope documented"),
    ("CharacterBody3D movement", read("server/README.md"), "authoritative physics documented"),
    ("friendship", read("server/README.md"), "friend-only room admission documented"),
    ("OXENWAR_SERVER_SECRET", read("server/README.md"), "persistence secret setup documented"),
]
checks.extend([
    ('window/stretch/aspect="expand"', project, "mobile ultrawide aspect expansion"),
    ("window/handheld/orientation=4", project, "sensor-locked landscape mobile orientation"),
    ("DisplayServer.screen_set_orientation(DisplayServer.SCREEN_LANDSCAPE)", main, "fixed runtime landscape orientation lock"),
    ("window/energy_saving/keep_screen_on=true", project, "keep phone display awake during play"),
    ("window/frame_pacing/android/enable_frame_pacing=true", project, "Android frame pacing"),
    ('Verify Android package, architecture and debug signature', workflow, "post-export Android APK verification"),
    ('"$AAPT" dump badging build/OxenWar.apk', workflow, "APK package metadata inspection"),
    ('"$APKSIGNER" verify --verbose --print-certs build/OxenWar.apk', workflow, "APK signature and certificate fingerprint verification"),
    ("native-code: 'arm64-v8a'", workflow, "ARM64 APK architecture check"),
    ("build/OxenWar.apk.sha256", workflow, "APK SHA-256 sidecar artifact"),
    ("_build_touch_controls(root)", main, "mobile touch controls integration"),
    ("_render_play_tab()", menu, "pre-game lobby and matchmaking menu"),
    ("_is_server_address_valid", menu, "server address validation before matchmaking"),
    ("_is_valid_room_code", menu, "room code alphabet and length validation"),
    ('_t("start_match")', menu, "localized start-match action label"),
    ('_t("create_room")', menu, "localized room creation action label"),
    ('_t("join_room")', menu, "localized room joining action label"),
    ('_launch_game.bind("quick_match")', menu, "start action launches public quick matchmaking"),
    ('_launch_game.bind("create_room")', menu, "create room reaches the room creation flow"),
    ('_launch_game.bind("join_room")', menu, "join room reaches the room joining flow"),
    ('_t("auto_none_hint")', menu, "menu explains when no online server is found"),

    ('_t("mode_ffa")', menu, "localized matchmaking game mode"),
    ('_t("server_auto_none")', menu, "localized no-online-server state"),




    ("_launch_game.bind(\"quick_match\")", menu, "menu quick-match intent is passed into gameplay"),
    ("pending_launch_action", main, "game applies the selected menu matchmaking action after server authentication"),
    ("network.request_create_room(true, selected_game_mode, selected_map_index)", main, "main menu room creation reaches the authoritative server with the chosen map"),
    ("network.request_quick_match(selected_game_mode, selected_map_index)", main, "main menu matchmaking reaches the authoritative server with the chosen map"),
    ('"map_index": selected_map_index', menu, "menu sends the chosen map to the game"),
    ('"map_index": map_index', read("scripts/oxenwar_network.gd"), "rooms store their own map"),
    ('"map_index": int(room.get("map_index", 0))', read("scripts/oxenwar_network.gd"), "room state tells clients which map to build"),
    ("viewport.own_world_3d = true", read("scripts/oxenwar_network.gd"), "every server room has its own physics world"),
    ("ARENA_LAYOUT.build_collision(viewport", read("scripts/oxenwar_network.gd"), "server builds the room map collision"),
    ("_room_space(room_code)", read("scripts/oxenwar_network.gd"), "grenades use the physics world of their room"),
    ("ARENA_LAYOUT.base_boxes(active_map_index)", main, "client draws the same base boxes as the server"),
    ("room_map != active_map_index", main, "client rebuilds the map announced by the room"),


    ("class MobileJoystick extends Control", main, "custom circular analog movement joystick"),
    ("StandoffStyleMovementJoystick", main, "Standoff-style joystick UI"),
    ("_set_mobile_move_input", main, "analog joystick maps to analog movement actions"),
    ("NOTIFICATION_APPLICATION_FOCUS_OUT", main, "mobile focus loss resets active touch input"),
    ("func _release_all_touch_actions() -> void:", main, "all touch actions released on app focus loss"),
    ('Input.action_release("move_right")', main, "joystick releases old horizontal direction before reversing"),
    ('Input.action_release("move_left")', main, "joystick releases opposite horizontal direction before pressing"),
    ('Input.action_release("move_back")', main, "joystick releases old vertical direction before reversing"),
    ('func _exit_tree() -> void:', main, "joystick releases movement actions when removed from scene"),
    ('event.canceled', main, "joystick handles cancelled touch input without sticking"),

    ("func _build_emote_wheel", main, "mobile radial emote menu"),
    ("EmoteRadialWheel", main, "radial emote wheel instead of separate square buttons"),
    ("func _add_touch_button", main, "rounded mobile action button construction"),
    ("Input.action_press(action)", main, "touch hold press maps to gameplay action"),
    ("Input.action_release(action)", main, "touch release clears gameplay action"),
    ("InputEventScreenDrag", player, "touch-drag camera look"),
    ("Input.get_gyroscope()", player, "optional Android gyro camera look"),
    ("SCOREBOARD", main, "mobile scoreboard control"),
    ("CharacterVisuals.build(_body_mesh", player, "shared local character detail model"),
    ("_set_visual_layer_recursive(self, 2)", player, "hide local avatar from first-person camera"),
    ("_camera.cull_mask = 1", player, "first-person camera renders world and weapon but not local avatar"),
    ("_add_selected_accessory()", player, "accessories visible with every outfit"),
    ("_build_character_preview_stage", menu, "live 3D character customization viewport"),
    ("_refresh_character_preview", menu, "real-time cosmetic preview updates"),
    ("CHARACTER_VISUALS.build(body, outfit_id, avatar_color)", menu, "preview reuses actual in-game character model details"),
    ("preview_spin.rotation.y += delta", menu, "rotating character showcase"),
    ("SubViewportContainer", menu, "character customization 3D preview container"),
    ("CharacterVisuals.build(_visual", read("scripts/oxenwar_remote_player.gd"), "shared remote character detail model"),
    ("TunicFrontPanel", read("scripts/character_visuals.gd"), "layered cartoon tunic detail"),
    ("SmileTooth_", read("scripts/character_visuals.gd"), "expressive troll face detail"),
    ("PilotCap", read("scripts/character_visuals.gd"), "distinct pilot character outfit"),
    ("render_character_previews.gd", read(".github/workflows/godot-ci.yml"), "CI renders character costume screenshots"),
    ("CharacterVisuals.apply_body_shape(_body_mesh, cosmetic_outfit)", player, "local avatar uses the slim troll body"),
    ("CharacterVisuals.apply_body_shape(_visual, _outfit_id)", read("scripts/oxenwar_remote_player.gd"), "remote avatar body shape follows the outfit"),
    ("CHARACTER_VISUALS.apply_body_shape(body, outfit_id)", menu, "customization preview uses the slim troll body"),
    ("static func add_accessory", read("scripts/character_visuals.gd"), "cap and headphones are fitted to the head by one shared function"),
    ("CharacterVisuals.add_accessory(_body_mesh, cosmetic_accessory, cosmetic_color)", player, "local accessories follow the head"),
    ("CHARACTER_VISUALS.add_accessory(body, accessory_id, avatar_color)", menu, "customization preview accessories match the game"),
    ("static func set_clothing_visible", read("scripts/character_visuals.gd"), "swimming hides clothes but keeps the head"),
    ("CharacterVisuals.set_clothing_visible(_character_detail_root, not enabled)", player, "local swimming keeps the head visible"),
    ("CharacterVisuals.set_clothing_visible(_character_detail_root, not swimming)", read("scripts/oxenwar_remote_player.gd"), "remote swimming keeps the head visible"),
    ("static func in_swim_zone", read("scripts/map_world_builder.gd"), "swim zone is defined per map"),
    ("MapWorldBuilder.in_swim_zone(swim_map_index, global_position)", read("scripts/oxenwar_server_player.gd"), "server swimming uses the per-map swim zone"),
    ("MapWorldBuilder.in_swim_zone(swim_map_index, global_position)", player, "local swimming uses the per-map swim zone"),
    ("func _rebuild_arena", read("scripts/main.gd"), "switching maps rebuilds the arena base"),
    ("CharacterMovement.step_horizontal", read("scripts/oxenwar_server_player.gd"), "server player uses the shared movement model"),
    ("CharacterMovement.step_horizontal", player, "local player uses the same movement model as the server"),
    ("GRENADE_PHYSICS.step", read("scripts/oxenwar_network.gd"), "server grenades use the shared bounce model"),
    ("GRENADE_PHYSICS.step", read("scripts/main.gd"), "client grenade visuals use the same bounce model as the server"),
    ("static func add_hero_details", read("scripts/character_visuals.gd"), "hero skin armor is built by one shared function"),
    ("CharacterVisuals.add_hero_details(_body_mesh, cosmetic_outfit)", player, "local hero skin armor fits the slim body"),
    ("CharacterVisuals.add_hero_details(_visual, _outfit_id)", read("scripts/oxenwar_remote_player.gd"), "remote players show hero skin armor"),
    ("CHARACTER_VISUALS.add_hero_details(body, outfit_id)", menu, "customization preview shows the same hero armor as the game"),
    ("PilotScarf", read("scripts/character_visuals.gd"), "Golden Pilot Troll scarf and bomber-jacket kit"),
    ("GhostBalaclava", read("scripts/character_visuals.gd"), "Ghost-Ops Troll balaclava hood"),
    ("SkullJawPatch", read("scripts/character_visuals.gd"), "Ghost-Ops Troll skull mask"),
    ("RiotHelmet", read("scripts/character_visuals.gd"), "Neon Cyan Riot Troll helmet"),
    ("RiotShield", read("scripts/character_visuals.gd"), "Neon Cyan Riot Troll shield"),
    ("FlipFlopSole", read("scripts/character_motion_rig.gd"), "Ghost-Ops mismatched flip-flop footwear"),
    ("RiotKneePad", read("scripts/character_motion_rig.gd"), "Riot Troll knee pads"),
    ("CharacterMotionRig.build(_body_mesh, suit_color, cosmetic_outfit)", player, "local avatar limbs follow the outfit costume"),
    ("CharacterMotionRig.build(_visual, _base_color, _outfit_id)", read("scripts/oxenwar_remote_player.gd"), "remote avatar limbs follow the outfit costume"),
    ("CHARACTER_MOTION_RIG.build(body, suit_color, outfit_id)", menu, "customization preview shows the full costumed figure"),
    ("outfit_ghost_ops", read("supabase/migrations/20261110210000_oxenwar_ghost_ops_outfit.sql"), "Ghost-Ops outfit catalog migration"),
    ("grenade_explosion", read("scripts/combat_fx.gd"), "layered grenade explosion visual"),
    ("_server_objective_interact", network, "server-authoritative plant/defuse interaction"),
    ("_server_step_objective", network, "server-side objective progress and fuse"),
    ("_server_objective_drop", network, "server-authoritative Energy Core drop request"),
    ("BOMB_CARRY.may_plant", network, "only the carrier may plant"),
    ("tests/test_bomb_carry.gd", workflow, "CI runs the Energy Core carry rules and fuzz test"),
    ("tests/test_trim_visuals.gd", workflow, "CI runs the wall trim (plinth/cornice) test"),
    ("tests/test_relief_visuals.gd", workflow, "CI runs the brick/ashlar/paving relief test"),
    ("tests/test_server_compat.gd", workflow, "CI runs the server compatibility test"),
    ("tests/test_server_status.gd", workflow, "CI runs the server status test"),
    ("tests/run_drain_test.sh", workflow, "CI runs the planned-shutdown (drain) online test"),
    ("OXENWAR_BIND", network, "the WebSocket listener can be bound to loopback only"),
    ("OXENWAR_OFFLINE", main, "the game can be told never to look for a server (hermetic tests)"),
    ("_server_refuse_while_draining", network, "new rooms and joins are refused while the server drains"),
    ("tests/test_practice_bots.gd", workflow, "CI runs the practice bots test (hit maths, walking graph, fight)"),
    ("tests/test_practice_integration.gd", workflow, "CI runs the practice bots integration test"),
    ("tests/test_water_effects.gd", workflow, "CI runs the water sound and pooled spray test"),
    ("tests/test_lod_chains.gd", workflow, "CI runs the water / particle LOD chain test"),
    ("objective_winner_team", network, "team objective win resolution"),
    ("BOMB RUSH • PLANT / DEFUSE", read("scripts/oxenwar_menu.gd"), "bomb objective game mode selection"),
    ("_build_objective_sites(root, map_index)", read("scripts/map_world_builder.gd"), "A/B sites on every generated map"),
    ("ObjectiveSite_%s_EnergyRing", read("scripts/map_world_builder.gd"), "A/B site energy ring visuals"),
    ("objective_interact", read("scripts/main.gd"), "keyboard/mobile plant and defuse input"),
    ("ENERGY_CORE_VISUAL.new()", read("scripts/main.gd"), "planted energy core is created from the room snapshot"),
    ("func _process", read("scripts/objective/energy_core_visual.gd"), "animated planted energy core (LED beat, fuse digits, light column)"),
    ("static func phase_of", read("scripts/objective/energy_core_visual.gd"), "energy core look is derived from server state only"),
    ("tests/test_energy_core.gd", workflow, "CI runs the energy core budget and state test"),
    ("tests/test_viewmodel.gd", workflow, "CI runs the viewmodel projection, arms and material test"),
    ("tests/test_viewmodel_rig.gd", workflow, "CI runs the first-person arm rig test"),
    ("tests/test_art_direction.gd", workflow, "CI runs the character art-direction budget/team/pose test"),
    ("tests/test_wall_textures.gd", workflow, "CI runs the masonry texture test"),
    ("tests/test_water_visuals.gd", workflow, "CI runs the water and waterfall visuals test"),
    ("tests/test_quality_profiles.gd", workflow, "CI runs the quality profile test"),
    ("tests/test_perf_probe_game.gd", workflow, "CI runs the perf probe tests"),
    ("water_visuals.gd\").apply(map_root", read("scripts/main.gd"), "water look is applied to the built map (render only)"),
    ("CORE DETONATED", read("scripts/main.gd"), "objective-specific detonation VFX trigger"),
    ("ExpandingShockRing", read("scripts/combat_fx.gd"), "grenade shockwave ring"),
    ("ImpactSpark_", read("scripts/combat_fx.gd"), "bullet impact sparks"),
    ("COMBAT_FX_SCRIPT.grenade_explosion", main, "grenade explosion FX integration"),
    ("COMBAT_FX_SCRIPT.hit_impact", main, "remote blaster impact FX integration"),
    ("ProceduralMotionRig", read("scripts/character_motion_rig.gd"), "procedural animated limb rig"),
    ("ElbowPivot", read("scripts/character_motion_rig.gd"), "articulated elbow animation pivot"),
    ("KneePivot", read("scripts/character_motion_rig.gd"), "articulated knee animation pivot"),
    ("tests/test_character_motion_rig.gd", workflow, "CI runs character motion regression test"),
    ("ArmPivot_L", read("scripts/character_motion_rig.gd"), "left arm animation pivot"),
    ("LegPivot_R", read("scripts/character_motion_rig.gd"), "right leg animation pivot"),
    ("CharacterMotionRig.animate", player, "local procedural movement animation"),
    ("ScorePlate", read("scripts/ui/game_hud.gd"), "framed combat HUD panel"),
    ("VitalsPanel", read("scripts/ui/game_hud.gd"), "framed health and stamina HUD panel"),
    ("LobbyPanel", read("scripts/ui/lobby_panel.gd"), "framed lobby HUD panel"),
    ("_trail_hold", read("scripts/ui/stat_bar.gd"), "custom HUD bar with damage trail"),
    ("SCOREBOARD", read("scripts/ui/scoreboard_panel.gd"), "in-game match scoreboard"),
    ("_refresh_scoreboard", main, "live scoreboard refresh"),
    ("_on_kill_feed_received", main, "client kill feed display"),
    ("KEY_TAB", main, "desktop scoreboard toggle"),
    ("var deaths := 0", read("scripts/oxenwar_server_player.gd"), "server-owned death counter"),
    ("\"deaths\": player.deaths", read("scripts/oxenwar_network.gd"), "authoritative death snapshots"),
    ("_broadcast_kill_feed", read("scripts/oxenwar_network.gd"), "server-authoritative elimination event"),
    ("_client_kill_feed", read("scripts/oxenwar_network.gd"), "reliable kill feed RPC"),
    ("var shots_fired := 0", read("scripts/oxenwar_server_player.gd"), "server-owned blaster shot counter"),
    ("shooter.shots_hit += 1", read("scripts/oxenwar_network.gd"), "server-confirmed hit accuracy"),
    ("damage_dealt", read("scripts/oxenwar_network.gd"), "server-authoritative damage statistics"),
    ("shots_fired", read("scripts/oxenwar_network.gd"), "authoritative combat statistics snapshots"),
    ("MATCH RESULTS", main, "expanded end-of-match results screen"),
    ("\"ACCURACY\"", read("scripts/ui/results_screen.gd"), "personal accuracy calculation across the expanded weapon roster"),
    ("MVP  •", read("scripts/ui/results_screen.gd"), "match MVP announcement"),
    ("RED TEAM WINS", main, "team deathmatch team result"),
    ("CharacterMotionRig.animate", read("scripts/oxenwar_remote_player.gd"), "remote procedural movement animation"),
    ("TONE_MAPPER_FILMIC", read("scripts/graphics_manager.gd"), "filmic graphics tonemapping"),
    ("glow_enabled", read("scripts/graphics_manager.gd"), "quality-scaled glow"),
    ("surface_detail", read("shaders/neon_surface.gdshader"), "procedural surface microdetail"),
    ("BeachSwimwear", player, "local beach outfit visual"),
    ("SwimShorts", player, "swim shorts mesh"),
    ("set_swimming", player, "local swimwear state toggle"),
    ("is_swimming", read("scripts/oxenwar_server_player.gd"), "server-authoritative swim-zone state"),
    ("is_swimming", read("scripts/oxenwar_network.gd"), "multiplayer swimwear replication"),
    ("_build_remote_swimwear", read("scripts/oxenwar_remote_player.gd"), "remote beach outfit visual"),
])

checks.extend([
    ("func inspect_weapon() -> void:", player, "weapon inspect animation action"),
    ("make_weapon_stream(weapon_id: String)", player, "weapon-specific synthetic audio generator"),
    ('"sniper": [105.0, 30.0, 210.0, 0.12]', read("scripts/weapon_audio.gd"), "sniper rifle audio profile"),
    ('"double_barrel": [88.0, 24.0, 176.0, 0.18]', read("scripts/weapon_audio.gd"), "double barrel audio profile"),
    ("KEY_H", main, "keyboard weapon inspect shortcut"),
    ("RotatePreview", main, "arsenal weapon inspect control"),
    ("_inspect_current_weapon", main, "inspect UI action routing"),
    ('"SecondaryEnergyHalo"', read("scripts/combat_fx.gd"), "second-stage arcade explosion halo"),
    ('"SoftShoulderPad_%s"', read("scripts/character_visuals.gd"), "rounded layered troll shoulder costume"),
    ('"BeltPouch_%s"', read("scripts/character_visuals.gd"), "rounded character costume pouches"),
    ("BulletImpactFX_", read("scripts/combat_fx.gd"), "bullet impact effects"),
    ("weapon_id, beam_color", main, "impact receives authoritative weapon identity and palette"),
])
catalog = read("scripts/weapon_catalog.gd")
weapon_ids = ["pistol", "revolver", "smg", "carbine", "assault_rifle", "pump_shotgun", "combat_shotgun", "double_barrel", "marksman", "sniper"]
for weapon_id in weapon_ids:
    checks.append((f'"{weapon_id}"', catalog, f"weapon catalog entry: {weapon_id}"))
    checks.append((f'"{weapon_id}"', read("scripts/weapon_audio.gd"), f"weapon sound profile: {weapon_id}"))
    if not (ROOT / f"assets/weapons/models/{weapon_id}.glb").exists():
        errors.append(f"missing weapon model: {weapon_id}")
    if not (ROOT / f"assets/ui/icons/w_{weapon_id}.png").exists():
        errors.append(f"missing weapon icon: {weapon_id}")
if 'WEAPONS" % WEAPON_ORDER.size()' not in main or "_build_arsenal_panel" not in main:
    errors.append("arcade arsenal selection screen (weapon-count button) is missing")
if "set_selected_weapon" not in player or "WEAPON_MODEL.build" not in player:
    errors.append("weapon equip flow does not rebuild the selected first-person model")

for label, source, function_name in [
    ("hero outfit", player, "func _add_hero_skin_details()"),
    ("local swimwear", player, "func _build_swimwear()"),
    ("remote swimwear", read("scripts/oxenwar_remote_player.gd"), "func _build_remote_swimwear()"),
]:
    start = source.find(function_name)
    end = source.find("\nfunc ", start + 1) if start >= 0 else -1
    body = source[start:end] if start >= 0 and end > start else source[start:]
    if "BoxMesh.new()" in body:
        errors.append(f"{label} still contains block-shaped character geometry")

net_source = read("scripts/oxenwar_network.gd")
checks.extend([
    ("WORLD_AUDIO.play_at", read("scripts/main.gd"), "wall occlusion and sound paths for other players' gunfire"),
    ("WEAPON_AUDIO.stream", read("scripts/player.gd"), "layered weapon audio variants"),
    ("SFX_DIRECTOR", read("scripts/main.gd"), "match feedback audio director"),
    ("attach_sounds", read("scripts/fps_ui.gd"), "menu hover and click sounds"),
    ("_update_camera_view", read("scripts/player.gd"), "character intro and third-person camera"),
    ("toggle_view", read("scripts/main.gd"), "view toggle key and touch button"),
    ("choose_for_room", read("scripts/meme_events.gd"), "eligibility-based event picker"),
    ("activation_probability", read("scripts/meme_events.gd"), "probability-based event activation"),
    ("ray_capsule_distance", net_source, "lag-compensated server hit test"),
    ("_record_position_history", net_source, "server position history for lag compensation"),
    ("clamp_rewind", net_source, "rewind window is clamped to a fairness limit"),
    ("reconcile_local_player", net_source, "client reconciliation instead of position snapping"),
    ("_input_seq", net_source, "input sequence numbers"),
    ("FULL_STATE_EVERY", net_source, "partial snapshots"),
    ("_client_state_cache", net_source, "client merges partial snapshots"),
    ("_server_ping", net_source, "round-trip measurement for lag compensation"),
    ("SnapshotBuffer", read("scripts/oxenwar_remote_player.gd"), "remote players use snapshot interpolation"),
    ("reconcile_local_player", read("scripts/main.gd"), "main uses reconciliation for the local player"),
    ("WEAPON_FEEL", read("scripts/player.gd"), "weapon spread and recoil in the player"),
])
# Hermetic tests: a test that runs the real game script (menu, server lookup) must switch the lookup off,
# otherwise CI (which has internet) would join the live server.
for test_file in sorted((ROOT / "tests").glob("*.gd")):
    text = test_file.read_text(encoding="utf-8")
    if "play_requested.emit" in text and "OXENWAR_OFFLINE" not in text:
        errors.append(f"{test_file.name} starts the real game but does not set OXENWAR_OFFLINE (it could join the live server)")

# A test that starts a real dedicated server with a throwaway secret must not call the live Supabase project.
for test_file in sorted((ROOT / "tests").glob("run_*")):
    text = test_file.read_text(encoding="utf-8")
    if re.search(r"OXENWAR_SERVER_SECRET=", text) and "OXENWAR_OFFLINE" not in text:
        errors.append(f"{test_file.name} starts a server with a test secret but does not set OXENWAR_OFFLINE")

for needle, source, label in checks:
    if needle not in source:
        errors.append(f"missing {label}")

if 'ProjectSettings.get_setting("oxenwar/server_host", "127.0.0.1")' in main or 'else "127.0.0.1"' in main:
    errors.append("multiplayer client must not default to localhost when no dedicated server is configured")
if "find_room_server" not in main or "find_server" not in main:
    errors.append("main.gd must resolve the server automatically (room code lookup and best-server lookup)")
if "sync_directory" not in network or "sync_directory" not in read("supabase/functions/oxenwar-server-sync/index.ts"):
    errors.append("dedicated server must register itself in the server directory")
if "email_input" in menu:
    errors.append("email field remains in the account UI")
# The lobby action buttons must never be silently disabled; they explain what is missing instead.
for disabled_button in ("start.disabled", "create.disabled", "join.disabled", "start_button.disabled", "create_button.disabled", "join_button.disabled"):
    if disabled_button in menu:
        errors.append(f"lobby button is disabled again: {disabled_button}")
for needle, label in (
    ("auto_server_state", "automatic server lookup in the lobby"),
    ("LAN_DISCOVERY.scan", "lobby looks for open servers on the local network"),
    ("_on_guest_play", "guest entry without an account"),
    ("FPS_UI.MenuBackdrop", "FPS-style animated menu backdrop"),
    ("_build_hero", "3D hero character in the play lobby"),
):
    if needle not in menu:
        errors.append(f"missing menu behavior: {label}")
if "/auth/v1/signup" in backend or "/auth/v1/token?grant_type=password" in backend:
    errors.append("game client still calls email-based Supabase Auth endpoints directly")
if "service_role" in backend.lower() or "sb_secret_" in backend:
    errors.append("secret/service-role credential must never be present in the game client")
if "ADMIN_CODE_SHA256" in main or "ADMIN_PLAYER_NAME" in main:
    errors.append("obsolete client-side admin password/name authorization remains")


if (ROOT / "scripts/arcade_weapon_visuals.gd").exists():
    errors.append("the old procedural arcade weapon builder is still present")
for leftover in ("aether", "minicore", "star_piercer", "rubber_chicken"):
    if f'"{leftover}"' in network or f'"{leftover}"' in player:
        errors.append(f"old arcade weapon id still referenced: {leftover}")

if errors:
    print("VALIDATION FAILED")
    print("\n".join(f"- {error}" for error in errors))
    raise SystemExit(1)

print(f"VALIDATION PASSED: {len(required)} required files, 4 GLB headers, OxenWar identity, authenticated authoritative multiplayer, social/cosmetic/localization hooks and export configuration checked")
print("NOTE: structural validation is not a Godot parse, runtime, online service, multiplayer or device test.")
