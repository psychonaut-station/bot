{
  pkgs,
  module,
}:
pkgs.testers.runNixOSTest {
  name = "psychonaut-bot";

  nodes.machine = {lib, ...}: {
    imports = [module];

    environment.etc."bot-secrets/token" = {
      text = "test-bot-token";
      mode = "0400";
    };
    environment.etc."bot-secrets/api-key" = {
      text = "test-api-key";
      mode = "0400";
    };

    services.psychonaut-bot = {
      enable = true;
      botTokenFile = "/etc/bot-secrets/token";
      apiKeyFile = "/etc/bot-secrets/api-key";
      guessDatabase = pkgs.writeText "guesswho.db" "not really sqlite";
      config = {
        application_id = "1";
        guild_id = "1";
        log = {
          colorize = false;
          verify_channel = "1";
          submissions_channel = "1";
        };
        api.url = "http://127.0.0.1:1";
        submission = {
          questions = ["test"];
          role = "1";
          help_thread = "1";
        };
      };
    };

    # A fake discord.com that records incoming bytes. Bun reports every failed connection as
    # ConnectionRefused, even one blocked by the sandbox, so only a received TLS hello proves
    # that name resolution and sockets work under the hardening.
    networking.hosts."127.0.0.1" = ["discord.com"];
    systemd.services.fake-discord = {
      wantedBy = ["multi-user.target"];
      before = ["psychonaut-bot.service"];
      serviceConfig.ExecStart = "${pkgs.socat}/bin/socat -u TCP-LISTEN:443,fork,reuseaddr OPEN:/tmp/discord-hits,creat,append";
    };

    # Keep the generated config after the bot exits, so the test can inspect it
    systemd.services.psychonaut-bot.serviceConfig.RuntimeDirectoryPreserve = lib.mkForce "yes";
  };

  testScript = ''
    machine.wait_for_unit("multi-user.target")

    # The bot gets past config loading and its first Discord request reaches fake-discord
    machine.wait_until_succeeds("test -s /tmp/discord-hits", timeout=120)
    machine.fail("journalctl -u psychonaut-bot | grep -q 'Config:'")

    with subtest("hardening"):
        print(machine.succeed("systemd-analyze security --no-pager psychonaut-bot | tail -1"))

    with subtest("runs as a dynamic user"):
        machine.fail("grep -q ^psychonaut-bot: /etc/passwd")
        machine.succeed("systemctl show -P DynamicUser psychonaut-bot | grep -qx yes")
        machine.succeed("test -L /var/lib/psychonaut-bot")

    with subtest("secrets are substituted"):
        config = machine.succeed("cat /run/psychonaut-bot/config.toml")
        assert "test-bot-token" in config, config
        assert "test-api-key" in config, config
        assert "@BOT_TOKEN@" not in config and "@API_KEY@" not in config, config

    with subtest("guess database is copied into the state directory"):
        machine.succeed("cmp ${pkgs.writeText "guesswho.db" "not really sqlite"} /var/lib/private/psychonaut-bot/guesswho.db")
  '';
}
