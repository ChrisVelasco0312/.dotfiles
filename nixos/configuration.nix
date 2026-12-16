# Edit this configuration file to define what should be installed on
# your system.  Help is available in the configuration.nix(5) man page
# and in the NixOS manual (accessible by running ‘nixos-help’).
{ config, pkgs, lib, ... }:
let
  greetdSessions = pkgs.linkFarm "greetd-sessions" [
    {
      name = "hyprland-uwsm.desktop";
      path = "${config.services.displayManager.sessionData.desktops}/share/wayland-sessions/hyprland-uwsm.desktop";
    }
    {
      name = "steam.desktop";
      path = "${config.services.displayManager.sessionData.desktops}/share/wayland-sessions/steam.desktop";
    }
  ];
in
{
  imports =
    [
      /etc/nixos/hardware-configuration.nix
    ];

  # System-wide environment variables (less common for user-specific settings)
  # Moved TERMINAL to environment.sessionVariables below for user session scope.
  environment.variables = {
    # Example: MY_GLOBAL_VAR = "value";
  };

  environment.sessionVariables = {
    TERMINAL = "kitty";
  };


  # Bootloader.
  boot.loader = {
    grub.enable = true;
    grub.device = "/dev/nvme0n1";
    grub.useOSProber = true;
  };
  boot.supportedFilesystems = [ "ntfs" ];

  # Auto-mount additional storage drives
  fileSystems."/mnt/myfiles" = {
    device = "/dev/disk/by-uuid/6088266F5FF8E75C";
    fsType = "ntfs";
    options = [ "defaults" "uid=1000" "gid=100" "dmask=022" "fmask=133" ];
  };

  # Create mount point directories and swap directory
  systemd.tmpfiles.rules = [
    "d /mnt/myfiles 0755 cavelasco users -"
    "d /swap 0555 root root -"
  ];

  # Swap file (16GB) - for memory overflow and hibernation
  # To resize: adjust size below and run: sudo nixos-rebuild switch
  swapDevices = [
    { device = "/swap/swapfile"; size = 16 * 1024; }
  ];

  boot.kernelParams = [ "nvidia_drm.modeset=1" ];
  boot.kernel.sysctl."kernel.sysrq" = 1;
  boot.kernel.sysctl."kernel.sched_rt_runtime_us" = -1;
  # Metro bundler (React Native) watches thousands of files; the NixOS default
  # of 8192 inotify watches is far too low and causes "ENOSPC" errors.
  boot.kernel.sysctl."fs.inotify.max_user_watches" = 524288;

  # Ensure Xbox Wireless Controller over Bluetooth gets a proper HID driver
  boot.kernelModules = [ "pstore" "snd-seq" "snd-rawmidi" "hid_microsoft" "kvm_amd" ];

  # --- Graphics Configuration ---
  # NVIDIA VA-API for hardware video decoding (phones, etc.)
  hardware.graphics = {
    enable = true;
    enable32Bit = true;
    extraPackages = with pkgs; [
      nvidia-vaapi-driver
      libvdpau-va-gl
    ];
  };

  hardware.nvidia = {
    modesetting.enable = true;
    powerManagement.enable = false;
    powerManagement.finegrained = false;
    open = false;
    nvidiaSettings = true;
    package = config.boot.kernelPackages.nvidiaPackages.legacy_580;
  };
  # --- END NVIDIA Proprietary Driver Configuration ---
  nixpkgs.config.nvidia.acceptLicense = true;


  networking.hostName = "nixos";
  networking.networkmanager.enable = true;
  networking.interfaces.usb0.useDHCP = true;
  networking.nameservers = [ "1.1.1.1" "8.0.0.0" ];

  time.timeZone = "America/Bogota";

  i18n.defaultLocale = "en_US.UTF-8";
  i18n.extraLocaleSettings = {
    LC_ADDRESS = "es_CO.UTF-8";
    LC_IDENTIFICATION = "es_CO.UTF-8";
    LC_MEASUREMENT = "es_CO.UTF-8";
    LC_MONETARY = "es_CO.UTF-8";
    LC_NAME = "es_CO.UTF-8";
    LC_NUMERIC = "es_CO.UTF-8";
    LC_PAPER = "es_CO.UTF-8";
    LC_TELEPHONE = "es_CO.UTF-8";
    LC_TIME = "es_CO.UTF-8";
  };

  hardware.bluetooth.enable = true;
  hardware.bluetooth.powerOnBoot = true;
  services.blueman.enable = true;
  services.pulseaudio.enable = false;

  # Use xpadneo driver for Xbox Wireless Controller over Bluetooth
  hardware.xpadneo.enable = true;

  # Enable xone driver for Xbox One / Series accessories
  hardware.xone.enable = true;

  security.sudo = {
    enable = true;
    extraRules = [{
      commands = [
        {
          command = "${pkgs.systemd}/bin/systemctl suspend";
          options = [ "NOPASSWD" ];
        }
        {
          command = "${pkgs.systemd}/bin/reboot";
          options = [ "NOPASSWD" ];
        }
        {
          command = "${pkgs.systemd}/bin/poweroff";
          options = [ "NOPASSWD" ];
        }
      ];
      groups = [ "wheel" "git" ];
    }];
    extraConfig = with pkgs; ''
      Defaults:picloud secure_path="${lib.makeBinPath [
        systemd
      ]}:/nix/var/nix/profiles/default/bin:/run/current-system/sw/bin"
    '';
  };

  services.greetd = {
    enable = true;
    settings = {
      default_session = {
        user = "cavelasco";
        command = "${pkgs.tuigreet}/bin/tuigreet --time --sessions ${greetdSessions} -cmd ${pkgs.writeShellScript "hyprland-uwsm-session" ''
          export PATH="/run/current-system/sw/bin:/run/wrappers/bin:$PATH"
          exec uwsm start -F -- /run/current-system/sw/bin/Hyprland
        ''}";
      };
    };
  };

  services.xserver = {
    # Corrected typo: "nvidea" should be "nvidia".
    # This tells X.org (used by XWayland) to use the NVIDIA driver.
    videoDrivers = [ "nvidia" ];
    enable = true;
    xkb.layout = "us, es";
    xkb.options = "erosign:e, compose:menu, grp:alt_space_toggle";
    xkb.variant = "";
    wacom.enable = true;
  };
  services.libinput = {
    touchpad.naturalScrolling = true;
    enable = true;
    mouse.naturalScrolling = true;
  };

  # Enable CUPS to print documents.
  services.printing.enable = true;

  services.gvfs.enable = true;
  services.udisks2.enable = true;

  # Enable sound with pipewire
  security.rtkit.enable = true;
  security.pam.loginLimits = [
    { domain = "@audio"; item = "rtprio"; type = "-"; value = "99"; }
    { domain = "@audio"; item = "memlock"; type = "-"; value = "unlimited"; }
    { domain = "@audio"; item = "nice"; type = "-"; value = "-19"; }
  ];
  services.pipewire = {
    enable = true;
    alsa.enable = true;
    alsa.support32Bit = true;
    pulse.enable = true;
    jack.enable = true;
  };

  # JACK configuration for low-latency audio and MIDI
  # Using PipeWire's JACK emulation instead of traditional JACK daemon
  services.jack = {
    jackd.enable = false; # Disable traditional JACK since we use PipeWire's implementation
  };

  # Mumble server for phone microphone streaming
  services.murmur = {
    enable = true;
    bandwidth = 540000;
    bonjour = true;
    password = "phone_mic_password"; # Change this to your preferred password
    autobanTime = 0;
  };

  # PipeWire configuration for virtual audio devices
  services.pipewire.extraConfig.pipewire."97-null-sink" = {
    "context.objects" = [
      {
        factory = "adapter";
        args = {
          "factory.name" = "support.null-audio-sink";
          "node.name" = "Null-Sink";
          "node.description" = "Null Sink";
          "media.class" = "Audio/Sink";
          "audio.position" = "FL,FR";
        };
      }
      {
        factory = "adapter";
        args = {
          "factory.name" = "support.null-audio-sink";
          "node.name" = "Null-Source";
          "node.description" = "Null Source";
          "media.class" = "Audio/Source";
          "audio.position" = "FL,FR";
        };
      }
    ];
  };

  services.pipewire.extraConfig.pipewire."98-virtual-mic" = {
    "context.modules" = [
      {
        name = "libpipewire-module-loopback";
        args = {
          "audio.position" = "FL,FR";
          "node.description" = "Mumble as Microphone";
          "capture.props" = {
            # Mumble's output node name.
            "node.target" = "Mumble";
            "node.passive" = true;
          };
          "playback.props" = {
            "node.name" = "Virtual-Mumble-Microphone";
            "media.class" = "Audio/Source";
          };
        };
      }
    ];
  };
  # Pro audio low-latency PipeWire configuration
  services.pipewire.extraConfig.pipewire."10-pro-audio" = {
    "context.properties" = {
      "default.clock.allowed-rates" = [ 44100 48000 96000 ];
      "default.clock.quantum" = 128;
      "default.clock.min-quantum" = 32;
      "default.clock.max-quantum" = 2048;
    };
  };

  # Force smaller ALSA buffer for USB audio interfaces
  services.pipewire.extraConfig.pipewire."11-alsa-buffer" = {
    "rules" = [
      {
        matches = [
          { "node.name" = "~alsa_input.*"; }
          { "node.name" = "~alsa_output.*"; }
        ];
        actions = {
          "update-props" = {
            "api.alsa.period-size" = 128;
            "api.alsa.buffer-size" = 1024;
          };
        };
      }
    ];
  };

  services.openssh.enable = true;

  services.mysql = {
    enable = true;
    package = pkgs.mysql84;
  };
  # To disable: comment above and run: sudo nixos-rebuild switch

  # services.postgresql = {
  #   enable = true;
  #   package = pkgs.postgresql_16;
  #   authentication = lib.mkOverride 10 ''
  #     # TYPE  DATABASE  USER  ADDRESS       METHOD
  #     local   all       all                 trust
  #     host    all       all   127.0.0.1/32  trust
  #     host    all       all   ::1/128       trust
  #   '';
  #   ensureUsers = [
  #     {
  #       name = "cavelasco";
  #       ensureClauses.superuser = true;
  #     }
  #   '';
  # };
  # To re-enable: uncomment above and run: sudo nixos-rebuild switch

  # Define a user account. Don't forget to set a password with 'passwd'.
  users.users.cavelasco = {
    isNormalUser = true;
    description = "cavelasco";
    extraGroups = [ "networkmanager" "wheel" "git" "render" "video" "input" "uinput" "plugdev" "audio" "adbusers" ];
    shell = pkgs.zsh;
  };

  # Docker configuration
  virtualisation.docker = {
    enable = true;
    rootless = {
      enable = true;
      setSocketVariable = true;
    };
  };
  users.extraGroups.docker.members = [ "cavelasco" ];

  # Podman (for distrobox containers)
  virtualisation.podman.enable = true;

  # NVIDIA Container Toolkit — GPU passthrough into containers
  hardware.nvidia-container-toolkit.enable = true;

  # Allow unfree packages (necessary for NVIDIA proprietary drivers)
  nixpkgs.config.allowUnfree = true;

  # List packages installed in system profile. To search, run:
  # $ nix search wget
  environment.systemPackages = with pkgs; [
    wget
    neovim
    ranger
    git
    zsh
    gnumake
    ntfs3g

    # MIDI support packages for Wine/Proton applications
    alsa-utils # ALSA utilities including aconnect, amidi
    alsa-oss # ALSA OSS compatibility layer  
    timidity # Software synthesizer and MIDI player
    qjackctl # JACK control application
    a2jmidid # ALSA to JACK MIDI bridge
    pipewire.jack # pw-jack wrapper for JACK apps

    appimage-run
    curl
    jq

    # Gaming packages
    heroic # Heroic Games Launcher for Epic Games, GOG, and Amazon Prime Games
    winetricks # Wine configuration utility
    vulkan-tools # Vulkan utilities
    vulkan-loader # Vulkan loader
    gamemode # Optimization daemon for games
    mangohud # Performance overlay for games
    protontricks # Proton configuration utility

    # Additional gaming dependencies
    xorg.xhost # For X11 forwarding in wine
    mesa # OpenGL implementation
    openal # Audio library for games

    # Controller support packages
    linuxConsoleTools # Tools for gamepad support
    jstest-gtk # Joystick testing tool

    # Android debugging tools
    android-tools
  ];

  programs.steam = {
    enable = true;
    remotePlay.openFirewall = true; # Open ports in the firewall for Steam Remote Play
    dedicatedServer.openFirewall = true; # Open ports in the firewall for Source Dedicated Server
    localNetworkGameTransfers.openFirewall = true; # Open ports in the firewall for Steam Local Network Game Transfers
    gamescopeSession.enable = true; # Enable gamescope session for Steam
    extraCompatPackages = with pkgs; [
      proton-ge-bin
    ];
  };


  # Tailscale VPN - accessible at: https://login.tailscale.com/admin/machines
  services.tailscale.enable = true;

  # Sunshine game stream host (Moonlight clients) - LAN/Tailscale only
  services.sunshine = {
    enable = true;
    autoStart = true;
    openFirewall = false; # ports are restricted by source in extraInputRules below
    capSysAdmin = false;  # set true (with capture = "kms") if wlr capture fails
    package = pkgs.sunshine.override {
      cudaSupport = true;
      cudaPackages = pkgs.cudaPackages_12_8; # CUDA 13 drops Pascal (GTX 1060 sm_61)
    };
    settings = {
      sunshine_name = "nixos";
      upnp = "off";
      origin_web_ui_allowed = "lan";
      address_family = "ipv4";
    };
  };
  # Samba for Windows file sharing
  # To enable: uncomment below and run: sudo nixos-rebuild switch
  services.samba = {
    enable = true;
    settings = {
      global = {
        "workgroup" = "WORKGROUP";
        "server string" = "nixos";
        "netbios name" = "nixos";
        "security" = "user";
        "hosts allow" = "192.168.0.0/16 127.0.0.1 localhost";
        "hosts deny" = "0.0.0.0/0";
      };
      "myfolder" = {
        "path" = "/mnt/myfiles";
        "valid users" = "cavelasco";
        "public" = "no";
        "writeable" = "yes";
      };
    };
  };

  # Navidrome media server for streaming music
  services.navidrome = {
    enable = true;
    settings = {
      MusicFolder = "/mnt/myfiles/music";
      Port = 4533;
      Address = "0.0.0.0";
    };
    openFirewall = true;
  };

  networking.firewall.allowedTCPPorts = [
    64738 # Mumble Murmur server port
    6600
    4533
    8000
    5173
    8081 # Metro bundler (React Native dev server)
    445 # Samba
    137 # Samba
    138 # Samba
    139 # Samba
  ];
  networking.firewall = {
    enable = true;
    trustedInterfaces = [ "tailscale0" ];
    # Sunshine/Moonlight ports, reachable only from LAN and Tailscale.
    # This box uses the iptables firewall, so extraInputRules is ignored;
    # extraCommands appends these rules to the nixos-fw chain directly.
    extraCommands = ''
      iptables -A nixos-fw -s 192.168.1.0/24 -p tcp -m multiport --dports 47984:47990,48010 -j nixos-fw-accept
      iptables -A nixos-fw -s 100.64.0.0/10 -p tcp -m multiport --dports 47984:47990,48010 -j nixos-fw-accept
      iptables -A nixos-fw -s 192.168.1.0/24 -p udp -m multiport --dports 47998:48002,48010 -j nixos-fw-accept
      iptables -A nixos-fw -s 100.64.0.0/10 -p udp -m multiport --dports 47998:48002,48010 -j nixos-fw-accept
    '';
  };
  networking.firewall.allowedUDPPorts = [
    64738 # Mumble Murmur server port
    137 # Samba
    138 # Samba
  ];

  programs.zsh.enable = true;
  # Android USB debugging: `android-tools` (above in systemPackages) provides adb.
  # systemd 258 handles udev/uaccess rules automatically, so `programs.adb` is no
  # longer needed. The `adbusers` group in extraGroups is kept for compatibility.

  # Enable flatpak support
  services.flatpak.enable = true;
  # xdg.portal.enable is set in hyprland.nix

  # Gaming optimizations
  programs.gamemode.enable = true; # GameMode for performance optimization
  programs.gamescope.enable = true; # Gamescope for micro-compositor

  # Enable hardware support for game controllers
  hardware.steam-hardware.enable = true;

  programs.nix-ld.enable = true;
  programs.nix-ld.libraries = with pkgs; [
    stdenv.cc.cc
    libdrm
    mesa
    libxkbcommon
    libsecret
    gtk3
    nss
    nspr
    glib
    # Android Emulator system dependencies
    libx11
    libxcb
    libXext
    libXi
    pulseaudio
    zlib
    libpng
    expat
    dbus
    libxkbfile
    libuuid
    libbsd
    xcb-util-cursor
    libSM
    libICE
  ];

  fonts.packages = with pkgs; [
    nerd-fonts.fira-code
    fira-code-symbols
  ];

  nix.package = pkgs.nixVersions.stable;
  nix.settings = {
    # 134217728 bytes = 128 MB (to fix "download buffer is full" warnings)
    download-buffer-size = 134217728;
  };
  nix.extraOptions = ''
    experimental-features = nix-command flakes
  '';

  system.stateVersion = "26.05"; # Ensure this matches your NixOS channel

}
