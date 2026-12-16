{ config, pkgs, inputs, lib, vimUtils, ... }:

let
  cursorTheme = {
    name = "capitaine-cursors";
    size = 24;
    package = pkgs.capitaine-cursors;
  };
  githubKeyPath = "${config.home.homeDirectory}/.ssh/id_ed25519_personal";
  workKeyPath = "${config.home.homeDirectory}/.ssh/id_ed25519_work";
  gitlabKeyPath = "${config.home.homeDirectory}/.ssh/id_ed25519_gitlab";

  # `make home` re-checks the registry, so the package always tracks latest
  # (nix caches the fetch for `tarball-ttl`, 1h by default).
  opencodeNpm = builtins.fromJSON (builtins.readFile (builtins.fetchurl {
    url = "https://registry.npmjs.org/@opencode/cli-linux-x64/latest";
  }));

  # Parse .env file from root
  env =
    let
      content = builtins.readFile "${config.home.homeDirectory}/.dotfiles/.env";
      lines = lib.splitString "\n" content;
      parseLine = line:
        if (builtins.match "[A-Za-z_][A-Za-z0-9_]*=.*" line) != null then
          let
            parts = lib.splitString "=" line;
            key = builtins.head parts;
            value = lib.concatStringsSep "=" (builtins.tail parts);
          in
          { name = key; value = value; }
        else null;
    in
    builtins.listToAttrs (builtins.filter (x: x != null) (map parseLine lines));

in
{
  nixpkgs = {
    overlays = [
      (final: prev: {
        # npm-published v2 binary; see `opencodeNpm` above.
        opencode = final.stdenv.mkDerivation {
          pname = "opencode";
          version = opencodeNpm.version;
          src = builtins.fetchurl {
            url = "https://registry.npmjs.org/@opencode/cli-linux-x64/-/cli-linux-x64-${opencodeNpm.version}.tgz";
          };
          dontBuild = true;
          # Bun single-file executable: stripping breaks its embedded metadata
          # (the binary then reports Bun's version instead of OpenCode's).
          dontStrip = true;
          nativeBuildInputs = [ final.makeWrapper ];
          installPhase = ''
            runHook preInstall
            install -Dm755 bin/opencode $out/bin/opencode
            # OpenTUI dlopens libwayland-client.so.0 for clipboard image paste.
            wrapProgram $out/bin/opencode \
              --prefix LD_LIBRARY_PATH : ${final.lib.makeLibraryPath [ final.wayland ]}
            runHook postInstall
          '';
          meta = {
            description = "OpenCode AI coding agent CLI (v2, npm channel)";
            homepage = "https://opencode.ai";
            license = lib.licenses.mit;
            mainProgram = "opencode";
            platforms = [ "x86_64-linux" ];
          };
        };
        vimPlugins = prev.vimPlugins // {
          own-lualine-nvim = prev.vimUtils.buildVimPlugin {
            name = "lualine";
            src = inputs.plugin-lualine;
          };
          # nixpkgs' opencode-nvim (1.0.1) speaks the v1 HTTP API; OpenCode v2
          # moved to /api/* + service.json discovery, so track upstream main.
          own-opencode-nvim = prev.vimUtils.buildVimPlugin {
            pname = "opencode-nvim";
            version = "unstable-2026-10-01";
            src = prev.fetchFromGitHub {
              owner = "nickjvandyke";
              repo = "opencode.nvim";
              rev = "06770e2e3618b82703e3e7af1f2d5dc67bde0002";
              sha256 = "0sqx7kac6fahxf78jcyh32zx38i54k1klv9hgnnwnhnd2dh7m3ki";
            };
          };
        };
        python3Packages = prev.python3Packages // {
          patool = prev.python3Packages.patool.overrideAttrs (old: {
            doCheck = false;
            doInstallCheck = false;
          });
        };
        plugdata = prev.plugdata.overrideAttrs (old: {
          postPatch = (old.postPatch or "") + ''
            cat >> Source/PluginEditor.cpp <<'NIXEOF'

            // nixpkgs fix: closeAllPatches() is defined only in the standalone
            // target (Standalone/PlugDataApp.h). VST3/LV2 are linked with
            // -Wl,--no-undefined, so provide a weak fallback here.
            __attribute__((weak)) void PlugDataWindow::closeAllPatches() {}
            NIXEOF
          '';
        });
      })
    ];
    config = {
      allowUnfree = true;
      allowUnfreePredicate = (_: true);
      permittedInsecurePackages = [
        "electron-41.10.7"
      ];
    };
  };

  imports = [
    ./programs/tmux/tmux.nix
    ./programs/rofi
    ./programs/neovim
    ./programs/firefox/firefox.nix
  ];

  home = {
    username = "cavelasco";
    homeDirectory = "/home/cavelasco";
    stateVersion = "26.05";

    pointerCursor = {
      enable = true;
      gtk.enable = true;
      x11.enable = true;
      name = cursorTheme.name;
      size = cursorTheme.size;
      package = cursorTheme.package;
    };

    sessionVariables = {
      EDITOR = "nvim";
      XCURSOR_THEME = cursorTheme.name;
      XCURSOR_SIZE = toString cursorTheme.size;
      XDG_DATA_DIRS = "$XDG_DATA_DIRS:$HOME/.local/share/flatpak/exports/share:/var/lib/flatpak/exports/share";
      JAVA_HOME = "${pkgs.jdk21}/lib/openjdk";
      MOZ_ENABLE_WAYLAND = "1";
      # React Native / Android
      ANDROID_HOME = "$HOME/Android/Sdk";
      ANDROID_SDK_ROOT = "$HOME/Android/Sdk"; # Some Gradle scripts read this in addition to ANDROID_HOME
      CHROME_EXECUTABLE = "brave";
      LASTFM_APIKEY = env.LASTFM_APIKEY or "";
      LASTFM_SECRET = env.LASTFM_SECRET or "";
      LASTFM_USER = env.LASTFM_USER or "";
    };

    sessionPath = [
      "$HOME/.local/bin"
      "$HOME/Android/Sdk/emulator"
      "$HOME/Android/Sdk/platform-tools"
      "$HOME/Android/Sdk/cmdline-tools/latest/bin"
    ];

    shellAliases = {
      l = "eza";
      ls = "eza";
      cat = "bat";
    };
  };

  gtk = {
    enable = true;
    iconTheme = {
      name = "Papirus";
      package = pkgs.papirus-icon-theme;
    };
    gtk3.extraConfig = {
      gtk-cursor-theme-name = cursorTheme.name;
      gtk-cursor-theme-size = cursorTheme.size;
      gtk-icon-theme-name = "Papirus";
    };
    gtk4.extraConfig = {
      gtk-cursor-theme-name = cursorTheme.name;
      gtk-cursor-theme-size = cursorTheme.size;
      gtk-icon-theme-name = "Papirus";
    };
  };

  programs.home-manager.enable = true;

  home.packages = with pkgs; [
    jflap
    opencode
    puredata
    plugdata
    cardinal
    reaper
    firebase-tools

    # open-webui's `serve` command tries to migrate its data dir into its own
    # package directory, which lives in the read-only /nix/store. Point DATA_DIR
    # at a writable location so it skips that step instead of dying with
    # "OSError: [Errno 30] Read-only file system".
    (writeShellScriptBin "open-webui" ''
      export DATA_DIR="''${DATA_DIR:-''${XDG_DATA_HOME:-$HOME/.local/share}/open-webui}"
      mkdir -p "$DATA_DIR"
      exec ${open-webui}/bin/open-webui "$@"
    '')

    # === GAMING / VULKAN POST-PROCESSING ===
    vkbasalt
    # === BROWSERS ===
    brave
    google-chrome

    # === CLOUD & DEPLOYMENT ===
    awscli2
    google-cloud-sdk

    # === LANGUAGES & RUNTIMES ===
    devbox
    racket
    lua-language-server
    markdown-oxide

    # === CONTAINERS ===
    docker-compose
    distrobox

    # === PYTHON ===
    (python3.withPackages (ps: with ps; [
      pip
      requests
      tidalapi
      harlequin-postgres
    ]))
    pipx
    ruff
    mypy
    black
    isort
    uv

    # === JAVA & JVM ===
    netbeans
    jdk21
    maven
    jdt-language-server
    lombok
    tmc-cli
    mysql_jdbc

    # === FLUTTER & ANDROID ===
    flutter
    android-studio
    android-tools
    libusb1
    usbutils

    # === NODE.JS & BUN ===
    nodejs_24
    pnpm
    yarn
    typescript
    prettier
    live-server
    bun
    watchman # File watcher required by React Native / Metro for fast refresh

    # === BUILD TOOLS ===
    gcc
    gnumake
    cmake
    (lib.hiPrio clang)
    lldb
    gdb

    # === DEVELOPER TOOLS ===
    direnv
    lazygit
    prettierd
    bat
    fzf
    ripgrep
    jq
    tree
    eza
    fd
    htop
    pandoc
    fish

    # === SYSTEM UTILITIES ===
    unzip
    evtest
    pavucontrol
    brightnessctl
    mission-center
    libreoffice
    hunspell
    hunspellDicts.es_CO
    hunspellDicts.es-es

    # === FONTS ===
    nerd-fonts.jetbrains-mono
    nerd-fonts.inconsolata

    # === THEMES & ICONS ===
    papirus-icon-theme
    adwaita-icon-theme
    kdePackages.breeze-icons
    capitaine-cursors

    # === DATABASE TOOLS ===
    dbeaver-bin
    mysql84
    postman
    apidog

    # === PRODUCTIVITY ===
    obsidian
    epr
    kdePackages.okular
    koodo-reader

    # === IMAGE VIEWERS & FILE MANAGEMENT ===
    feh
    gparted
    nautilus
    superfile
    ncdu

    # === VIDEO/AUDIO TOOLS ===
    kdePackages.kdenlive
    movit
    ffmpeg
    ffmpegthumbnailer
    webp-pixbuf-loader
    gst_all_1.gstreamer
    gst_all_1.gst-plugins-base
    gst_all_1.gst-plugins-good
    gst_all_1.gst-plugins-bad
    gst_all_1.gst-plugins-ugly
    gst_all_1.gst-libav

    # === MEDIA PLAYERS & STREAMING ===
    vlc
    feishin
    streamrip
    spotify
    tidal-hifi
    mpd
    mpc
    ncmpcpp
    spek
    playerctl
    alsa-scarlett-gui
    rescrobbled
    stremio-linux-shell

    # === SCREENSHOTS & RECORDING ===
    hyprshot
    satty
    grim
    slurp
    obs-studio
    hyprsunset

    # === TERMINALS ===
    ghostty
    kitty
    kitty-themes

    # === COMMUNICATION ===
    zoom-us
    mumble

    # === DOWNLOADERS & DEVICE STREAMING ===
    qbittorrent
    scrcpy
    pulseaudio

    # === FLATPAK ===
    flatpak
    warehouse
    bazaar
  ];

  # ---- GITHUB SSH -------#
  programs.ssh.enable = true;
  programs.ssh.enableDefaultConfig = false;
  services.ssh-agent.enable = true;
  programs.ssh.settings = {
    "*" = {
      AddKeysToAgent = "yes";
    };
    "github.com" = {
      User = "git";
      HostName = "github.com";
      IdentityFile = githubKeyPath;
      IdentitiesOnly = true;
    };
    "github-work" = {
      User = "git";
      HostName = "github.com";
      IdentityFile = workKeyPath;
      IdentitiesOnly = true;
    };
    "gitlab.com" = {
      User = "git";
      HostName = "gitlab.com";
      IdentityFile = gitlabKeyPath;
      IdentitiesOnly = true;
    };
  };

  systemd.user.services = {
    add-github-ssh-key = {
      Unit = {
        Description = "Add GitHub SSH key to ssh-agent";
        After = [ "ssh-agent.service" ];
      };
      Service = {
        Type = "oneshot";
        Environment = [ "SSH_AUTH_SOCK=%t/ssh-agent" ];
        ExecStart = "${pkgs.openssh}/bin/ssh-add ${githubKeyPath}";
      };
      Install = {
        WantedBy = [ "default.target" ];
      };
    };
    add-work-ssh-key = {
      Unit = {
        Description = "Add Work (GitHub Alias) SSH key to ssh-agent";
        After = [ "ssh-agent.service" ];
      };
      Service = {
        Type = "oneshot";
        Environment = [ "SSH_AUTH_SOCK=%t/ssh-agent" ];
        ExecStart = "${pkgs.openssh}/bin/ssh-add ${workKeyPath}"; # Uses workKeyPath
      };
      Install = {
        WantedBy = [ "default.target" ];
      };
    };
    add-gitlab-ssh-key = {
      Unit = {
        Description = "Add GitLab SSH key to ssh-agent";
        After = [ "ssh-agent.service" ];
      };
      Service = {
        Type = "oneshot";
        Environment = [ "SSH_AUTH_SOCK=%t/ssh-agent" ];
        ExecStart = "${pkgs.openssh}/bin/ssh-add ${gitlabKeyPath}";
      };
      Install = {
        WantedBy = [ "default.target" ];
      };
    };
    awww-hook = {
      Unit = {
        Description = "Run awww to set wallpaper";
        Requires = [ "awww-daemon.service" ];
        After = [ "awww-daemon.service" ];
        PartOf = "awww-daemon.service";
      };

      Service = {
        Type = "oneshot";
        ExecStart = "/run/current-system/sw/bin/awww-daemon";
      };

      Install = {
        WantedBy = [ "awww-daemon.service" ];
      };
    };
  };

  programs.zsh = {
    enable = true;
    enableCompletion = true;
    autosuggestion.enable = true;
    syntaxHighlighting.enable = true;
    oh-my-zsh = {
      enable = true;
      plugins = [ "git" "python" "docker" "fzf" ];
      theme = "intheloop";
    };
    initContent = ''
      function ranger-cd {
        local tmp="$(mktemp -t "ranger_cd.XXXXXXXXXX")"
        ranger --choosedir="$tmp" "$@"
        if [ -f "$tmp" ]; then
          local dir="$(cat "$tmp")"
          rm -f "$tmp"
          [ -d "$dir" ] && [ "$dir" != "$(pwd)" ] && cd "$dir"
        fi
      }
      alias ranger="ranger-cd"

      # superfile cd-on-quit: on exit, superfile writes a `cd` command to
      # $SPF_LAST_DIR; source it so the shell lands in the last browsed dir.
      function superfile {
        export SPF_LAST_DIR="''${XDG_STATE_HOME:-$HOME/.local/state}/superfile/lastdir"
        command superfile "$@"
        if [ -f "$SPF_LAST_DIR" ]; then
          . "$SPF_LAST_DIR"
          rm -f -- "$SPF_LAST_DIR"
        fi
      }

      alias update:flatpak="flatpak update"
    '';
  };

  programs.git = {
    enable = true;
    settings = {
      credential.helper = "${
        pkgs.git.override { withLibsecret = true; }
      }/bin/git-credential-libsecret";
    };
  };

  programs.fzf = {
    enable = true;
    enableZshIntegration = true;
  };

  # direnv: auto-loads per-project Nix devShells (e.g. the React Native template).
  # nix-direnv caches the shell so re-entering a project is instant.
  programs.direnv = {
    enable = true;
    enableZshIntegration = true;
    nix-direnv.enable = true;
  };

  programs.mpv = {
    enable = true;
    scripts = [ pkgs.mpvScripts.mpris ];
  };

  ## CONFIG FILES
  xdg.configFile."waybar/config".source = ../dots/waybar/config;
  xdg.configFile."waybar/style.css".source = ../dots/waybar/style.css;
  xdg.configFile."kitty/kitty.conf".source = ../dots/kitty/kitty.conf;
  xdg.configFile."hypr/hyprland.lua".source = ../dots/hypr/hyprland.lua;
  xdg.configFile."hypr/start.sh".source = ../dots/hypr/start.sh;
  xdg.configFile."hypr/background.jpg".source = ../dots/hypr/background.jpg;
  xdg.configFile."hypr/rofi-mpd.sh".source = ../dots/hypr/rofi-mpd.sh;
  xdg.configFile."hypr/rofi-tidal.py".source = ../dots/hypr/rofi-tidal.py;
  xdg.configFile."hypr/rofi-music.sh".source = ../dots/hypr/rofi-music.sh;
  xdg.configFile."hypr/rofi-buffer-size.sh".source = ../dots/hypr/rofi-buffer-size.sh;
  xdg.configFile."hypr/rofi-monitor-orientation.sh".source = ../dots/hypr/rofi-monitor-orientation.sh;
  xdg.configFile."hypr/rofi-commands.sh".source = ../dots/hypr/rofi-commands.sh;
  xdg.configFile."hypr/rofi-ai.sh".source = ../dots/hypr/rofi-ai.sh;
  xdg.configFile."eww/eww.yuck".source = ../dots/eww/eww.yuck;
  xdg.configFile."eww/eww.scss".source = ../dots/eww/eww.scss;
  xdg.configFile."eww/scripts/minimize.sh".source = ../dots/eww/scripts/minimize.sh;
  xdg.configFile."eww/scripts/restore.sh".source = ../dots/eww/scripts/restore.sh;
  xdg.configFile."eww/scripts/get-minimized.sh".source = ../dots/eww/scripts/get-minimized.sh;
  xdg.configFile."eww/scripts/rofi-minimized.sh".source = ../dots/eww/scripts/rofi-minimized.sh;
  xdg.configFile."rofi/window-switcher.rasi".source = ../dots/rofi/window-switcher.rasi;
  xdg.configFile."nvim/ftplugin/java.lua".source = ./programs/neovim/nvim-lua/ftplugin/java.lua;
  xdg.configFile."nvim/ftplugin/markdown.lua".source = ./programs/neovim/nvim-lua/ftplugin/markdown.lua;
  xdg.configFile."ncmpcpp/config".source = ../dots/ncmpcpp/config;
  xdg.configFile."ncmpcpp/bindings".source = ../dots/ncmpcpp/bindings;
  xdg.configFile."ghostty/config".source = ../dots/ghostty/config;

  xdg.configFile."superfile/config.toml".source = ../dots/superfile/config.toml;
  xdg.configFile."superfile/hotkeys.toml".source = ../dots/superfile/hotkeys.toml;

  # Apidog protocol handler for OAuth redirects
  home.file.".local/share/applications/apidog.desktop".text = ''
    [Desktop Entry]
    Name=Apidog
    Exec=apidog %U
    Terminal=false
    Type=Application
    MimeType=x-scheme-handler/apidog;
    Categories=Development;
  '';

  home.file.".local/share/applications/cardinal.desktop".text = ''
    [Desktop Entry]
    Name=Cardinal
    Comment=Virtual modular synthesizer (VCV Rack)
    Exec=${pkgs.bash}/bin/bash ${config.home.homeDirectory}/.dotfiles/dots/cardinal-jack.sh
    Terminal=false
    Type=Application
    Categories=AudioVideo;Audio;Music
    Keywords=Synth;Modular;Audio;Music
    Icon=cardinal
  '';

  home.file.".local/share/applications/pd-jack.desktop".text = ''
    [Desktop Entry]
    Name=Pure Data (JACK/PipeWire)
    Comment=Pure Data with PipeWire JACK backend
    Exec=${pkgs.bash}/bin/bash ${config.home.homeDirectory}/.dotfiles/dots/pd-jack.sh %F
    Terminal=false
    Type=Application
    Categories=AudioVideo;Audio;Development;Music;Graphics
    Keywords=Audio;Video;Programming;Synthesis;Analysis
    MimeType=text/x-puredata;application/x-puredata;
    Icon=puredata
  '';

  xdg.dataFile."applications/org.puredata.pd-gui.desktop".text = ''
    [Desktop Entry]
    Hidden=true
  '';

  xdg.mimeApps = {
    enable = true;
    defaultApplications = {
      "x-scheme-handler/apidog" = [ "apidog.desktop" ];
      "x-scheme-handler/http" = [ "firefox.desktop" ];
      "x-scheme-handler/https" = [ "firefox.desktop" ];
      "image/jpeg" = [ "feh.desktop" ];
      "image/png" = [ "feh.desktop" ];
      "image/gif" = [ "feh.desktop" ];
      "image/webp" = [ "feh.desktop" ];
      "image/bmp" = [ "feh.desktop" ];
      "image/svg+xml" = [ "org.gnome.eog.desktop" ];
      "application/pdf" = [ "org.kde.okular.desktop" ];
      "application/epub+zip" = [ "org.kde.okular.desktop" ];
    };
  };

  # Rescrobbled configuration with secrets from .env
  xdg.configFile."rescrobbled/config.toml".text = ''
    lastfm-key = "${env.LASTFM_APIKEY or ""}"
    lastfm-secret = "${env.LASTFM_SECRET or ""}"
    player-whitelist = ["mopidy", "tidal-hifi", "Feishin", "mpd", "spotify", "mpv"]
  '';

  # Optional fallback WM config
  # xdg.configFile.awesome.source = ../dots/awesome;

  services.gnome-keyring = {
    enable = true;
    components = [ "secrets" ];
  };

  services.mpd = {
    enable = false; # Disabled in favor of Mopidy
    musicDirectory = "/mnt/myfiles/music";
    network.listenAddress = "any";
    network.port = 6600;
    extraConfig = ''
      audio_output {
        type "pulse"
        name "MPD PulseAudio"
      }
      filesystem_charset "UTF-8"
      id3v1_encoding "UTF-8"
      playlist_plugin {
        name "m3u"
        enabled "yes"
      }
      auto_update "yes"
      auto_update_depth "3"
      audio_output {
        type        "httpd"
        name        "Phone Stream"
        encoder     "vorbis"          # Best balance of quality and bandwidth
        port        "8000"            # Separate port for the audio data
        bind_to_address "0.0.0.0"
        bitrate     "128"
        format      "44100:16:2"
        always_on   "yes"             # Keeps stream alive even when paused
      }
    '';
  };

  services.mopidy = {
    enable = true;
    extensionPackages = with pkgs; [
      mopidy-mpd
      mopidy-tidal
      mopidy-local
      mopidy-mpris # Required for rescrobbled/MPRIS support
    ];
    settings = {
      core = {
        restore_state = true;
      };
      mpd = {
        hostname = "0.0.0.0";
        port = 6600;
      };
      audio = {
        output = "autoaudiosink";
      };
      tidal = {
        enabled = false;
        # login details will be in ~/.config/mopidy/mopidy.conf
      };
      file = {
        enabled = true;
        media_dirs = [
          "/mnt/myfiles/music|Music"
        ];
      };
      mpris = {
        enabled = true;
      };
    };
  };

}
