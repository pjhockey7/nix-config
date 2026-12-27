# Home Assistant — the home automation hub.
#
# Deliberately a standalone module rather than something folded into a host:
# it currently rides along on the bedroom TV because that Pi is the one box
# that is always on, but it has no business being tied to a TV appliance
# long-term. Moving it is meant to be one line — drop the import from
# nixos/tv/hosts/bedroom and add it to whichever host takes over.
#
# Nothing here is TV-specific, and nothing in nixos/modules/tv knows this
# exists. The only coupling is the resource note at the bottom.
#
# State lives in /var/lib/hass (services.home-assistant.configDir). That is
# what to copy when this moves — see "Relocating" below.

{ config, lib, pkgs, ... }:

let
  # The "Remotes" sidebar dashboard: one universal-remote-card per streaming
  # device. Kept in Nix (a YAML-mode dashboard) so the remotes survive a move
  # or a wiped /var/lib/hass; it is read-only in the UI as a result. JSON is
  # valid YAML, which is why toJSON is fine here.
  samsung = {
    media_player = "media_player.living_room_tv";
    remote = "remote.living_room_tv";
  };

  lg = {
    media_player = "media_player.master_bedroom_master_tv";
  };

  remotesDashboard = pkgs.writeText "remotes-dashboard.yaml" (
    builtins.toJSON {
      views = [
        {
          title = "Couch";
          path = "bedroom";
          cards = [
            {
              type = "custom:universal-remote-card";
              platform = "Samsung TV";
              media_player_id = samsung.media_player;
              remote_id = samsung.remote;
              # A nested list is a column, so volume sits beside the d-pad.
              rows = [
                [ "power" "back" "home" "menu" "keyboard" ]
                [ "dpad" [ "volume_buttons" ] ]
                [ "rewind" "play_pause" "fast_forward" ]
              ];
              custom_actions = [
                {
                  # The card's stock power button sends KEY_POWER through the
                  # remote entity, which cannot reach a TV that is off. Toggle
                  # the media player instead: "on" goes through the
                  # Wake-on-LAN automation further down.
                  type = "button";
                  name = "power";
                  icon = "mdi:power";
                  tap_action = {
                    action = "perform-action";
                    perform_action = "media_player.toggle";
                    target.entity_id = samsung.media_player;
                  };
                }
              ];
            }
          ];
        }
        {
          title = "Master";
          path = "lg";
          cards = [
            {
              type = "custom:universal-remote-card";
              platform = "LG webOS";
              media_player_id = lg.media_player;
              rows = [
                [ "power" "back" "home" "menu" "keyboard" ]
                [ "dpad" [ "volume_buttons" ] ]
                [ "rewind" "play_pause" "fast_forward" ]
              ];
            }
          ];
        }
      ];
    }
  );
in
{
  services.home-assistant = {
    enable = true;

    # Components are parsed out of `config` below automatically, but ones that
    # are only ever configured through the web UI have to be named here or
    # their Python dependencies are not in the closure and the integration
    # simply will not appear in the UI's "Add integration" list.
    extraComponents = [
      # The discovery bundle: ssdp, zeroconf, dhcp, usb and friends. This is
      # what finds wifi devices on the LAN without you typing IP addresses,
      # so it is the single most important entry here for a wifi-only setup.
      "default_config"

      # Both of these are pulled in at runtime by default_config / the
      # onboarding wizard, but nixpkgs' dependency list for "default_config"
      # does NOT cascade to them — it carries zeroconf, bleak, sqlalchemy and
      # the rest, but not these two. Omit them and Home Assistant still comes
      # up fine, then throws ModuleNotFoundError ('radios', 'gtts') on every
      # start as the integrations fail to load.
      #
      # That is the general shape of this trap: a "No module named X" in the
      # journal means the component owning X needs naming here, even when
      # something else already enabled it.
      "radio_browser" # -> pycountry, radios
      "google_translate" # -> gtts; the default TTS engine onboarding sets up

      # Devices actually on this LAN. Discovery finds them without any of
      # this — they show up in the UI on their own — but clicking "Configure"
      # fails with "Config flow could not be loaded: Invalid handler
      # specified" until the integration's Python deps are named here.
      #
      # This is the standing workflow, not a one-off: every new *kind* of
      # device needs a line here plus a rebuild. Find the name by reading
      # the journal for the module it is missing:
      #
      #   journalctl -u home-assistant -b | grep -oP "No module named .\K[a-z0-9_]+"
      #   journalctl -u home-assistant -b | grep -oP "flow for integration \K[a-z_]+"
      "apple_tv" # -> pyatv
      "shelly" # -> aioshelly
      "seventeentrack" # -> pyseventeentrack
      "samsungtv" # -> samsungtvws, samsungctl, async-upnp-client
      "androidtv" # -> androidtv, adb-shell; this is the Fire TV integration
      "roku" # -> rokuecp
      "webostv" # -> aiowebostv; LG webOS TVs

      # Weather without an API key, used by the default dashboard.
      "met"

      # Speeds up the websocket connection to the frontend.
      "isal"
    ];

    # Dashboard cards, served from /local/nixos-lovelace-modules. A non-empty
    # list flips lovelace.resource_mode to "yaml", so resources added through
    # the UI (Settings -> Dashboards -> Resources) stop loading — add cards
    # here instead. Dashboards themselves stay editable in the UI.
    customLovelaceModules = with pkgs.home-assistant-custom-lovelace-modules; [
      # A real remote (d-pad, keypad, app buttons) for the media_player /
      # remote entities that samsungtv, androidtv (Fire TV), roku and webostv create.
      # Their stock media card only offers power and play/pause.
      universal-remote-card
    ];

    config = {
      # Pulls in the discovery/automation/history machinery named above.
      default_config = { };

      homeassistant = {
        name = "Home";
        unit_system = "us_customary";
        country = "US";
        # No time_zone here on purpose: the NixOS module already writes it
        # from config.time.timeZone. Setting it by hand is not just
        # redundant — Nix attribute names go into the YAML verbatim, so a
        # camelCase `timeZone` reaches Home Assistant as an unknown key, the
        # whole `homeassistant:` block fails validation, and HA boots into
        # recovery mode with no integrations at all (every "add device" then
        # fails with "Invalid handler specified"). Keys here must be written
        # exactly as Home Assistant spells them, in snake_case.
      };

      # Latitude/longitude, and everything else, are set by the onboarding
      # wizard on first visit and stored in /var/lib/hass/.storage — which
      # stays writable. Only the keys written here are fixed declaratively;
      # keeping this block small is what leaves the UI usable.

      # The recorder is the reason this needs thought on a Pi: it writes
      # every state change to SQLite, committing once a second by default,
      # forever. On an SD card that is the dominant wear source.
      #
      #   commit_interval  one fsync every 30s instead of every 1s — far
      #                    fewer write operations, at the cost of losing
      #                    under 30s of history if the box loses power.
      #   purge_keep_days  7 instead of the default 10, to keep the database
      #                    smaller. Raise it once this lives on real storage.
      recorder = {
        commit_interval = 30;
        purge_keep_days = 7;
      };

      # Dashboard url paths must contain a hyphen.
      lovelace.dashboards.tv-remotes = {
        mode = "yaml";
        title = "Remotes";
        icon = "mdi:remote-tv";
        show_in_sidebar = true;
        filename = "${remotesDashboard}";
      };

      # Registers the wake_on_lan.send_magic_packet action used below.
      wake_on_lan = { };

      # Two automation blocks: the declarative ones here, plus whatever the UI
      # writes to automations.yaml (created empty by the tmpfiles rule below —
      # HA refuses to start if an !include target is missing). Without the
      # "ui" include, automations made in the web UI are not loaded at all.
      "automation ui" = "!include automations.yaml";
      "automation manual" = [
        {
          # Samsung TVs drop off the network when off, so "turn on" can only
          # be a Wake-on-LAN packet. Home Assistant used to send it implicitly
          # whenever the config entry had a MAC; 2026.11 removed that, and the
          # samsungtv entities now refuse turn_on ("does not have an
          # automation configured") — and the media player goes unavailable
          # while the TV is off — unless an automation like this one
          # listens for the turn-on request. Needs "Power On with Mobile"
          # enabled on the TV.
          alias = "Bedroom Samsung TV: turn on via Wake-on-LAN";
          triggers = [
            {
              platform = "samsungtv.turn_on";
              entity_id = samsung.media_player;
            }
          ];
          actions = [
            {
              action = "wake_on_lan.send_magic_packet";
              data.mac = "94:e6:ba:a2:9f:4b";
            }
          ];
        }
      ];
    };
  };

  # After a nixpkgs bump, pyseventeentrack's test suite fails at collection
  # (pytest-asyncio 0.26 vs the newer pytest: no `_arg2fixturedefs`), which
  # takes the whole home-assistant closure down with it. The package itself
  # is fine; skip its tests until nixpkgs catches up, then delete this.
  nixpkgs.overlays = [
    (final: prev: {
      pythonPackagesExtensions = prev.pythonPackagesExtensions ++ [
        (pyFinal: pyPrev: {
          pyseventeentrack = pyPrev.pyseventeentrack.overridePythonAttrs { doCheck = false; };
        })
      ];
    })
  ];

  systemd.tmpfiles.rules = [
    "f ${config.services.home-assistant.configDir}/automations.yaml 0644 hass hass"
  ];

  # The frontend. `services.home-assistant.openFirewall` was REMOVED upstream
  # ("the frontend port is not configured in YAML any more and therefore
  # cannot be determined at eval time"), so this is not redundant — without
  # it the service runs happily and the web UI is simply unreachable from
  # anywhere else on the LAN, which looks like a broken install.
  networking.firewall.allowedTCPPorts = [ 8123 ];

  # Discovery of wifi devices needs mDNS (5353/udp) and SSDP (1900/udp)
  # inbound. On the TV hosts both are already open — avahi opens 5353 and
  # nixos/tv/services/casting.nix opens 1900 for DLNA — but this module must
  # not depend on that, or it breaks the moment it moves to a host without
  # them. Listing them here is idempotent; NixOS merges the lists.
  networking.firewall.allowedUDPPorts = [
    1900
    5353
  ];

  # Relocating this service
  # -----------------------
  # HA keeps everything — the onboarding answers, every integration's
  # credentials, the dashboards and the history database — under
  # /var/lib/hass. To move to another host:
  #
  #   systemctl stop home-assistant                      # on the old host
  #   rsync -aH --info=progress2 /var/lib/hass/ newhost:/var/lib/hass/
  #   # then move this import and rebuild both hosts
  #
  # Do not copy it while the service is running: the SQLite recorder
  # database will be mid-write and the copy can arrive corrupt.
  #
  # Resource note while it shares the Pi with the TV session
  # -------------------------------------------------------
  # HA idles around 500MB-1GB RSS, Chrome in kiosk mode wants about the same,
  # and the Pi 4 has 4GB. zram (see nixos/tv/hardware-pi4.nix) absorbs the
  # overlap, but heavy use of both at once is the first thing to suspect if
  # video starts stuttering.
}
