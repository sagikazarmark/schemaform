{ config, lib, pkgs, ... }:

let
  cwd = "${config.git.root}/demo";
in
{
  env = {
    PLAYWRIGHT_BASE_URL = "http://127.0.0.1:${toString config.processes."demo:serve".ports.http.value}";

    CF_SEND_TELEMETRY = "false";
    WRANGLER_SEND_METRICS = "false";
  };

  # WebKitGTK and the headless launch step in testing/desktop-smoke.md.
  packages = with pkgs; [ caddy ] ++ lib.optionals stdenv.hostPlatform.isLinux [
    pkg-config
    gtk3
    webkitgtk_4_1
    libsoup_3
    openssl
    xdotool
    xvfb-run
  ];

  browsers.playwright = {
    enable = true;
    packageLock = ./package-lock.json;
    browsers = [
      "chromium"
      "chromium-headless-shell"
      "ffmpeg"
    ];
  };

  dioxus = {
    enable = true;

    cargoLock = ./Cargo.lock;
  };

  languages.javascript = {
    enable = true;

    npm.enable = true;
  };

  tasks = {
    "demo:assets" = {
      inherit cwd;

      description = "Build the demo's stylesheet";
      exec = "just build-assets";
    };
  };

  processes = {
    "demo:assets" = {
      inherit cwd;

      after = [ "demo:assets" ];

      exec = "just watch-assets";
    };

    "demo:serve" = {
      inherit cwd;

      after = [ "devenv:processes:demo:assets@started" ];
      ports.http.allocate = 8080;

      exec = "just serve --port ${toString config.processes."demo:serve".ports.http.value}";
    };
  };
}
