{
  lib,
  config,
  pkgs,
  ...
}: let
  inherit (lib) mkOption mkIf types;
  cfg = config.services.psychonaut-bot;
  toml = pkgs.formats.toml {};
  stateDir = "/var/lib/psychonaut-bot";
  config-base = toml.generate "bot-config.toml" cfg.config;
in {
  options = {
    services.psychonaut-bot = {
      enable = mkOption {
        type = types.bool;
        default = false;
        description = "Whether to enable the psychonaut-bot service.";
      };

      package = mkOption {
        type = types.package;
        description = "The psychonaut-bot package to run. Defaults to the package built by this flake.";
      };

      user = mkOption {
        type = types.str;
        default = "psychonaut-bot";
        description = "The user to run the psychonaut-bot service as.";
      };

      group = mkOption {
        type = types.str;
        default = "psychonaut-bot";
        description = "The group to run the psychonaut-bot service as.";
      };

      botTokenFile = mkOption {
        type = types.str;
        description = ''
          Runtime path of the decrypted bot token file (for example `config.age.secrets.<name>.path`).
          Its content replaces the `@BOT_TOKEN@` placeholder, the default of `config.bot_token`.
        '';
      };

      apiKeyFile = mkOption {
        type = types.str;
        description = ''
          Runtime path of the decrypted API key file (for example `config.age.secrets.<name>.path`).
          Its content replaces the `@API_KEY@` placeholder, the default of `config.api.token`.
        '';
      };

      guessDatabase = mkOption {
        type = types.nullOr types.path;
        default = null;
        description = ''
          guesswho.db built with tools/build-db.ts. It is copied into `config.data_dir`
          on every start, because the bot opens it from there.
        '';
      };

      config = mkOption {
        type = types.submodule {
          freeformType = toml.type;
          options = {
            data_dir = mkOption {
              type = types.str;
              default = stateDir;
              description = "Writable data directory of the bot. The service's StateDirectory by default; any other path is created with tmpfiles.";
            };
            bot_token = mkOption {
              type = types.str;
              default = "@BOT_TOKEN@";
              description = "Placeholder replaced at start with the contents of `botTokenFile`.";
            };
            api = mkOption {
              type = types.submodule {
                freeformType = toml.type;
                options.token = mkOption {
                  type = types.str;
                  default = "@API_KEY@";
                  description = "Placeholder replaced at start with the contents of `apiKeyFile`.";
                };
              };
              default = {};
              description = "`[api]` section of config.toml.";
            };
          };
        };
        description = ''
          config.toml configuration for the bot. `log.path` is always /dev/null; logs go to the journal.
          `bot_token` and `api.token` default to placeholders filled from `botTokenFile` and `apiKeyFile`.
        '';
      };
    };
  };
  config = mkIf cfg.enable {
    services.psychonaut-bot.config.log.path = lib.mkForce "/dev/null";

    users.users."${cfg.user}" = {
      isSystemUser = true;
      group = cfg.group;
    };
    users.groups."${cfg.group}" = {};

    systemd.tmpfiles.settings."10-psychonaut-bot" = mkIf (cfg.config.data_dir != stateDir) {
      ${cfg.config.data_dir}.d = {
        inherit (cfg) user group;
        mode = "0750";
      };
    };

    systemd.services.psychonaut-bot = {
      description = "Psychonaut Discord Bot";
      wantedBy = ["multi-user.target"];
      wants = ["network-online.target"];
      after = ["network-online.target"];
      environment.CONFIG_FILE = "/run/psychonaut-bot/config.toml";
      preStart = ''
        install -m 0600 ${config-base} "$CONFIG_FILE"
        ${pkgs.replace-secret}/bin/replace-secret @BOT_TOKEN@ "$CREDENTIALS_DIRECTORY/bot-token" "$CONFIG_FILE"
        ${pkgs.replace-secret}/bin/replace-secret @API_KEY@ "$CREDENTIALS_DIRECTORY/api-key" "$CONFIG_FILE"
      ''
      + lib.optionalString (cfg.guessDatabase != null) ''
        src=${lib.escapeShellArg "${cfg.guessDatabase}"}
        dst=${lib.escapeShellArg "${cfg.config.data_dir}/guesswho.db"}
        if ! ${pkgs.diffutils}/bin/cmp -s "$src" "$dst"; then
          rm -f "$dst" "$dst-wal" "$dst-shm"
          install -m 0644 "$src" "$dst"
        fi
      '';
      serviceConfig = {
        User = cfg.user;
        Group = cfg.group;
        ExecStart = lib.getExe cfg.package;
        Restart = "on-failure";
        RestartSec = "10s";
        RuntimeDirectory = "psychonaut-bot";
        StateDirectory = "psychonaut-bot";
        LoadCredential = [ "bot-token:${cfg.botTokenFile}" "api-key:${cfg.apiKeyFile}" ];
      };
      restartTriggers = [config-base];
    };
  };
}
