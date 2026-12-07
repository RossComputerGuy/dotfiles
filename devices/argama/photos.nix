{ ... }:
{
  services.immich = {
    enable = true;
    # Caddy is the only way in, so bind the loopback.
    host = "127.0.0.1";
    port = 2283;
    # The first account to register in the web interface becomes the
    # administrator, so no secret comes from OpenBao.
    settings.server.externalDomain = "https://immich.argama.nix";
  };

  # No port is open here. Caddy publishes immich.argama.nix. See web.nix.
}
