{ config, pkgs, inputs, lib, vimUtils, ... }:

let
  cursorTheme = {
    name = "capitaine-cursors";
    size = 24;
    package = pkgs.capitaine-cursors;
  };
  githubKeyPath = "${config.home.homeDirectory}/.ssh/id_ed25519_personal";
  workKeyPath = "${config.home.homeDirectory}/.ssh/id_ed25519_work";
  serverKeyPath = "${config.home.homeDirectory}/.ssh/id_ed25519_server";

  # `make home` re-checks the registry, so the package always tracks latest
  # (nix caches the fetch for `tarball-ttl`, 1h by default).
  opencodeNpm = builtins.fromJSON (builtins.readFile (builtins.fetchurl {
    url = "https://registry.npmjs.org/@opencode/cli-linux-x64/latest";
  }));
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
        };
        # Custom gemini-cli package that automatically fetches the latest version
      })
    ];
    config = {
      allowUnfree = true;
      allowUnfreePredicate = (_: true);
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
      # React Native / Android
      ANDROID_HOME = "$HOME/Android/Sdk";
      ANDROID_SDK_ROOT = "$HOME/Android/Sdk"; # Some Gradle scripts read this in addition to ANDROID_HOME
      CHROME_EXECUTABLE = "brave";
      # Wayland: run Electron apps native (avoids XWayland blur)
      NIXOS_OZONE_WL = "1";
      ELECTRON_OZONE_PLATFORM_HINT = "auto";
      QT_AUTO_SCREEN_SCALE_FACTOR = "1";
    };

    sessionPath = [
      "$HOME/.local/bin"
      "$HOME/Android/Sdk/emulator"
      "$HOME/Android/Sdk/platform-tools"
      "$HOME/Android/Sdk/cmdline-tools/latest/bin"
    ];

    # Seed the persisted UI scale used by ~/.config/hypr/rofi-scale.sh.
    activation.initUiScale = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
      run mkdir -p "$HOME/.config/hypr"
      if [ ! -s "$HOME/.config/hypr/ui-scale.conf" ]; then
        run bash -c 'printf "%s\n" "\$uiScale = 1" > "$HOME/.config/hypr/ui-scale.conf"'
      fi
    '';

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

  qt = {
    enable = true;
    platformTheme = "gtk";
  };

  wayland.windowManager.hyprland.settings = {
    env = [
      "XCURSOR_THEME,${cursorTheme.name}"
      "XCURSOR_SIZE,${toString cursorTheme.size}"
    ];
  };

  programs.home-manager.enable = true;

  home.packages = with pkgs; [
    libreoffice
    brave
    opencode
    moonlight-qt
    hypridle
    hyprlock
    # LANGUAGES
    devbox
    racket
    lua-language-server
    markdown-oxide
    #virtualization
    virt-manager #GUI for virtual machines
    qemu # Core QEMU tools
    libvirt # Libvirt tools
    virt-viewer # remote viewing
    spice-gtk # Spice support
    dnsmasq # Virtual network bridges
    #java
    docker-compose
    python312Packages.pylsp-mypy
    python312Packages.python-lsp-black
    python312Packages.python-lsp-ruff
    python312Packages.pyls-isort
    python312Packages.pylsp-rope
    ruff
    mypy
    black
    isort
    # java
    jdt-language-server
    jdk21
    lombok
    maven
    tmc-cli

    # === FLUTTER & ANDROID ===
    flutter
    android-studio
    android-tools
    libusb1
    usbutils

    # NODE
    nodejs_24
    pnpm
    yarn
    typescript
    prettier
    live-server
    bun
    watchman # File watcher required by React Native / Metro for fast refresh
    # PYTHON
    python312
    python312Packages.pip
    # TOOLS
    direnv
    lazygit
    prettierd
    evtest
    unzip
    bat
    fzf
    ripgrep
    jq
    tree
    eza
    gcc
    gnumake
    cmake
    (lib.hiPrio clang)
    lldb
    gdb
    pandoc
    fish
    fd
    htop
    pavucontrol
    brightnessctl
    mission-center
    # Fonts & Cursors
    # (nerdfonts.override {
    #   fonts = [ "JetBrainsMono" "Inconsolata" ];
    # })
    capitaine-cursors
    hunspell
    hunspellDicts.es_CO
    hunspellDicts.es-es
    # Fonts
    nerd-fonts.jetbrains-mono
    nerd-fonts.inconsolata
    # APPS
    apidog
    anki # spaced repetition cards
    ardour # audio editing
    zotero # research management
    xournalpp # handwritten note taking
    kdePackages.okular
    feh #image viewer
    gparted # Partition editor
    vlc # Cross-platform media player
    nautilus
    # GNOME/GTK theming and thumbnails
    papirus-icon-theme # Modern icon theme
    adwaita-icon-theme # Default GNOME icons (fallback)
    gst_all_1.gstreamer # Video thumbnail generation
    gst_all_1.gst-plugins-base
    gst_all_1.gst-plugins-good
    gst_all_1.gst-plugins-bad
    gst_all_1.gst-plugins-ugly
    gst_all_1.gst-libav # FFmpeg integration for GStreamer
    ffmpegthumbnailer # Video thumbnail generator
    webp-pixbuf-loader # WebP image support
    spotify # music stream
    #--OBSIDIAN--
    obsidian
    hyprshot # screenshot
    zotero
    qbittorrent
    feh
    gparted
    spotify
    obsidian
    hyprshot
    kitty
    kitty-themes
    ffmpeg
    # Phone microphone streaming
    mumble
    pulseaudio
    # DAW
    reaper
    # Cloud
    google-cloud-sdk
    scrcpy
    android-tools
    firebase-tools
  ];

  # ---- GITHUB SSH -------#
  programs.ssh.enable = true;
  services.ssh-agent.enable = true;
  programs.ssh.matchBlocks = {
    "github.com" = {
      user = "git";
      hostname = "github.com";
      identityFile = githubKeyPath;
      identitiesOnly = true;
    };
    "github-work" = {
      user = "git";
      hostname = "github.com";
      identityFile = workKeyPath;
      identitiesOnly = true;
    };
    "homeserver" = {
      hostname = "192.168.1.9";
      user = "cavelasco";
      identityFile = serverKeyPath;
      identitiesOnly = true;
    };
  };
  programs.ssh.addKeysToAgent = "yes";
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
    '';
  };

  programs.git = {
    enable = true;
    extraConfig = {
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

  ## CONFIG FILES
  xdg.configFile."waybar/config".source = ../dots/waybar/config;
  xdg.configFile."waybar/style.css".source = ../dots/waybar/style.css;
  xdg.configFile."kitty/kitty.conf".source = ../dots/kitty/kitty.conf;
  xdg.configFile."hypr/hyprland.conf".force = true;
  xdg.configFile."hypr/hyprland.conf".source = ../dots/hypr/hyprland.conf;
  xdg.configFile."hypr/start.sh".source = ../dots/hypr/start.sh;
  xdg.configFile."hypr/hypridle.conf".source = ../dots/hypr/hypridle.conf;
  xdg.configFile."hypr/hyprlock.conf".source = ../dots/hypr/hyprlock.conf;
  xdg.configFile."hypr/background.jpg".source = ../dots/hypr/background.jpg;
  xdg.configFile."hypr/scripts/monitor-setup.sh".source = ../dots/hypr/scripts/monitor-setup.sh;
  xdg.configFile."hypr/scripts/battery-alert.sh".source = ../dots/hypr/scripts/battery-alert.sh;
  xdg.configFile."hypr/rofi-scale.sh".source = ../dots/hypr/rofi-scale.sh;
  xdg.configFile."nvim/ftplugin/java.lua".source = ./programs/neovim/nvim-lua/ftplugin/java.lua;
  xdg.configFile."dunst/dunstrc".source = ../dots/dunst/dunstrc;

  # VIRTUALIZATION
  dconf.settings = {
    "org/virt-manager/virt-manager/connections" = {
      autoconnect = [ "qemu:///system" ];
      uris = [ "qemu:///system" ];
    };
  };
}
