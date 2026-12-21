{ pkgs, lib, config, ... }:

{
  # dotenv.enable = true;

  # Required by arborium
  env.CC_wasm32_unknown_unknown = "${pkgs.llvmPackages.clang-unwrapped}/bin/clang";

  packages =
    with pkgs;
    [
      just
      jq

      lld
      cargo-audit
      cargo-deny
      cargo-release
      cargo-watch
    ]
    ++ lib.optionals stdenv.hostPlatform.isLinux [
      # Desktop demo (`dx serve --platform desktop` from `demo/`, see
      # testing/desktop-smoke.md). The Linux WebView is WebKitGTK: `wry` and `tao`
      # link GTK 3, WebKitGTK 4.1, libsoup 3, OpenSSL, and libxdo through
      # pkg-config. macOS and Windows use the system WebView and need none of this.
      pkg-config
      gtk3
      webkitgtk_4_1
      libsoup_3
      openssl
      xdotool
      # Runs the desktop demo without a display for the checklist's headless
      # launch step.
      xvfb-run
    ];

  browsers = {
    # The browser suite (`just test-browser`): wasm-bindgen-test-runner drives
    # Firefox through geckodriver.
    firefox.enable = true;

    # The demo's accessibility check (`just demo-accessibility`), at the
    # Playwright version demo/e2e/package-lock.json pins.
    playwright = {
      enable = true;
      packageLock = ./demo/e2e/package-lock.json;
      browsers = [ "chromium-headless-shell" ];
    };
  };

  # `dx`, wasm-bindgen and wasm-opt at the versions demo/Cargo.lock pins.
  # `devenv up` serves the demo with hot reload (process `dioxus`), next to the
  # stylesheet watcher (process `demo-css`).
  dioxus = {
    enable = true;

    cargoLock = ./demo/Cargo.lock;

    serve = {
      enable = true;
      directory = "demo";
    };
  };

  processes.demo-css = {
    exec = "npm ci && exec npm run watch";
    cwd = "${config.devenv.root}/demo";
  };

  worker-build = {
    enable = true;

    # The static demo has no `worker` crate to infer the workers-rs version from.
    version = "0.9.0";
    cargoLock = ./demo/Cargo.lock;
  };

  # Deploys the demo (`just demo-deploy`, `just demo-preview`).
  wrangler.enable = true;

  languages = {
    rust = {
      enable = true;
      channel = "stable";
      targets = [ "wasm32-unknown-unknown" ];
    };

    javascript = {
      enable = true;

      npm.enable = true;
    };

    tailwindcss = {
      enable = true;
    };
  };
}
