{
  lib,
  config,
  vars,
  ...
}: let
  cfg = config.my.econWeb;
in {
  # EDB web GUI (repo web/, binary `edb-web`): read-only explorer of the econ database and alerts.
  # Reachable only over the tailnet: it binds every interface, but the port is opened on tailscale0 only (as ntfy).
  # Build before enabling (static musl binary with the WASM client embedded), from the repo root:
  #   nix develop path:./web --command bash -c 'cd web/crates/ui && trunk build --release && cd ../.. && cargo build --release --target x86_64-unknown-linux-musl -p edb-web'
  options.my.econWeb = {
    enable = lib.mkEnableOption "EDB web GUI (read-only, tailnet only)";
    repoDir = lib.mkOption {
      type = lib.types.str;
      default = "/home/${vars.user}/Documents/EDB";
      description = "EDB checkout (web/ with the built binary, ingest/.env with WEB_DATABASE_URL).";
    };
    port = lib.mkOption {
      type = lib.types.port;
      default = 8790;
    };
  };

  config = lib.mkIf cfg.enable {
    networking.firewall.interfaces.tailscale0.allowedTCPPorts = [cfg.port];

    systemd.services.econ-web = {
      description = "EDB web GUI (read-only, tailnet only)";
      wantedBy = ["multi-user.target"];
      after = ["network-online.target" "econ-ingest-db.service"];
      wants = ["network-online.target"];
      environment = {
        EDB_WEB_BIND = "0.0.0.0:${toString cfg.port}";
        EDB_WEB_ENV_FILE = "${cfg.repoDir}/ingest/.env"; # the server reads only WEB_DATABASE_URL from it
        EDB_WEB_CONFIG = "${cfg.repoDir}/web/config";
        EDB_REPO = cfg.repoDir;
        RUST_LOG = "info";
      };
      serviceConfig = {
        User = vars.user;
        ExecStart = "${cfg.repoDir}/web/target/x86_64-unknown-linux-musl/release/edb-web";
        Restart = "always";
        RestartSec = 10;
        Nice = 5;
        MemoryHigh = "200M";
        MemoryMax = "256M";
        CPUQuota = "200%";
        NoNewPrivileges = true;
        PrivateTmp = true;
        ProtectSystem = "strict";
        ProtectHome = "read-only";
        ProtectKernelTunables = true;
        ProtectControlGroups = true;
        RestrictAddressFamilies = ["AF_INET" "AF_INET6" "AF_UNIX"];
      };
    };
  };
}
