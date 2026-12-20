{
  lib,
  config,
  pkgs,
  vars,
  ...
}: let
  cfg = config.my.econBriefing;
  repo = config.my.econIngest.repoDir;
  python = "${repo}/.venv/bin/python -I -m econ_briefing";
  socket = "/run/signal-cli/socket";

  common = {
    User = vars.user;
    WorkingDirectory = repo;
  };
  # claude and econ-mcp live in the user and system profiles; the bridge itself reads SIGNAL_* and the rest of its settings from .env.
  profilePath = ["/etc/profiles/per-user/${vars.user}" "/run/current-system/sw"];
  env = {LD_LIBRARY_PATH = lib.makeLibraryPath [pkgs.stdenv.cc.cc.lib pkgs.zlib];};
in {
  options.my.econBriefing = {
    enable = lib.mkEnableOption "morning briefing and follow-up chat over Signal (signal-cli, Claude Code, the econ MCP server)";
    accountFile = lib.mkOption {
      type = lib.types.str;   # a string, not a path: a path would be copied into the world-readable store
      example = "/home/me/nixos-flake/secrets/signal.env";
      description = "File read by systemd at service start, holding `SIGNAL_ACCOUNT=<number>`: the number signal-cli is registered or linked with (same value as SIGNAL_ACCOUNT in .env). Kept out of git (secrets/ is ignored) so the number never enters the flake or the store. Registration is done by hand once; see deploy/SIGNAL.md.";
    };
    time = lib.mkOption {
      type = lib.types.str;
      default = "*-*-* 06:45:00";
      description = "OnCalendar time of the morning briefing.";
    };
  };

  config = lib.mkIf cfg.enable (lib.mkMerge [{
    environment.systemPackages = [pkgs.signal-cli];

    systemd.services = {
      signal-cli = {
        onFailure = ["econ-notify@%n.service"];   # defined in econ-ingest.nix
        description = "signal-cli JSON-RPC daemon (unix socket)";
        wantedBy = ["multi-user.target"];
        after = ["network-online.target"];
        wants = ["network-online.target"];
        serviceConfig = {
          User = vars.user;
          RuntimeDirectory = "signal-cli";
          RuntimeDirectoryMode = "0700";
          EnvironmentFile = cfg.accountFile;
          ExecStart = "${pkgs.signal-cli}/bin/signal-cli --account \${SIGNAL_ACCOUNT} daemon --socket ${socket} --no-receive-stdout";
          Restart = "always";
          RestartSec = 20;
        };
      };

      econ-briefing-bridge = {
        onFailure = ["econ-notify@%n.service"];   # defined in econ-ingest.nix
        description = "Signal <-> Claude bridge (follow-up questions)";
        wantedBy = ["multi-user.target"];
        after = ["signal-cli.service" "econ-ingest-db.service"];
        requires = ["signal-cli.service"];
        environment = env;
        path = profilePath;
        serviceConfig = common // {
          ExecStart = "${python} bridge";
          Restart = "always";
          RestartSec = 20;
        };
      };

      econ-briefing = {
        onFailure = ["econ-notify@%n.service"];   # defined in econ-ingest.nix
        description = "Morning briefing sent over Signal";
        after = ["signal-cli.service" "econ-ingest-db.service"];
        requires = ["signal-cli.service" "econ-ingest-db.service"];
        environment = env;
        path = profilePath;
        serviceConfig = common // {
          Type = "oneshot";
          ExecStart = "${python} brief";
          TimeoutStartSec = 1500;
        };
      };
    };

    systemd.timers.econ-briefing = {
      description = "Morning briefing";
      wantedBy = ["timers.target"];
      # Not Persistent: a briefing sent hours late after a reboot is worse than none.
      timerConfig.OnCalendar = cfg.time;
    };
  }
  {
    systemd.services.econ-briefing.serviceConfig.MemoryHigh = "4G";
    systemd.services.econ-briefing.serviceConfig.OOMScoreAdjust = 300;
    systemd.services.econ-briefing-bridge.serviceConfig.MemoryHigh = "4G";
    systemd.services.econ-briefing-bridge.serviceConfig.OOMScoreAdjust = 300;
  }]);
}
