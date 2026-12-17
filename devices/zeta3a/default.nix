{
  config,
  pkgs,
  lib,
  inputs,
  ...
}:
let
  llamaModels = import ../../users/ross/opencode-models.nix;
  mmprojF16 = pkgs.fetchurl {
    url = "https://huggingface.co/unsloth/Qwen3.6-35B-A3B-GGUF/resolve/main/mmproj-F16.gguf";
    hash = "sha256-iXHuTzMf8KTGCTdPMphLPU5twIbAqjXx1jf60YKeiH8=";
  };
  # zeta3a-only server tuning (the 12GB RTX 5070 can't hold vision at 135k ctx).
  # Vision models get a trimmed context + smaller batch so the projector fits.
  llamaModelOverrides = {
    "qwen3.6:35b-a3b-heretic" = {
      mmproj = toString mmprojF16;
      ctx-size = 16384;
      batch-size = 1024;
      ubatch-size = 512;
    };
    # Qwen3.8-Flash-Next: the 111GB of weights do not fit the 12GB card, so
    # keep every layer on the CPU and leave the VRAM to the small models. The
    # 128K cap holds the KV cache and the n-gram table in the 512GB of RAM.
    "qwen3.8-flash-next:125b-a6b" = {
      n-gpu-layers = 0;
      ctx-size = 131072;
      batch-size = 512;
      ubatch-size = 512;
    };
    # GLM-5.3 744B: cpu-moe keeps the experts in RAM, but offloading every
    # layer's attention overflows the 12GB 5070 (~15.4GB weight buffer). Decode
    # is expert-bound on CPU, so GPU attention layers barely dent t/s, but they
    # help prefill for free. Raise n-gpu-layers until VRAM is nearly full.
    "glm5.3:744b-a40b" = {
      n-gpu-layers = 20;
      ctx-size = 32768;
      batch-size = 512;
      ubatch-size = 512;
      # Same draftless speculation as DeepSeek: decode is CPU-expert-bound,
      # while a speculative verify batch runs at prefill speed. Only helps when
      # the output repeats text already in the prompt (code rewriting).
      spec-type = "ngram-simple";
      spec-draft-n-max = 64;
    };
    # DeepSeek-V4.1-Flash: the 135k default ctx at 4096 ubatch wants a ~70GB
    # CUDA compute buffer and OOMs the 12GB card. Cap the ctx like GLM to get a
    # clean load. n-gpu-layers=0 because the router keeps the small models
    # resident, and this model's decode is CPU-expert-bound, so GPU attention
    # only helped prefill. Swap the hf-file to UD-IQ1_M or UD-Q2_K_XL if higher
    # precision matters more than decode speed.
    "deepseek-v4.1-flash:1017" = {
      n-gpu-layers = 0;
      ctx-size = 32768;
      batch-size = 512;
      ubatch-size = 512;
      # Single-token decode is compute-bound at ~3 t/s, while batched
      # prefill/verify runs ~105 t/s warm. Draftless n-gram speculation turns
      # decode into batches of drafts. ngram-simple is the variant documented
      # for code rewriting: it matches a 12-token key anywhere in the prompt
      # history and drafts the 48 tokens that followed it. ngram-mod produced
      # zero drafts on prose because it needs a 24-token repeat.
      spec-type = "ngram-simple";
      spec-draft-n-max = 64;
    };
    # GLM-4.7-Flash: the fast daily model, kept resident on the GPU with all
    # attention offloaded (n-gpu-layers=999 from the shared defaults). It uses
    # MLA (kv_lora_rank 512, 47 layers), so llama.cpp stores a compressed KV
    # cache of about 53 KiB per token. At the shared 135168 ctx that is ~7.3GB,
    # and with the attention weights (~1.8GB), the 4096-ubatch compute buffer
    # (1.68GB), and the desktop (~1.8GB) it overflows the 12GB card. It only
    # loaded before because fit auto-shrank the context. fit is off now (the big
    # cpu-moe models need it off), so this model must cap its own context. 65536
    # holds ~3.6GB of KV and leaves headroom for the compute buffer and a second
    # model. ubatch 2048 halves the compute buffer and keeps prefill fast.
    "glm4.7-flash:30b-a3b" = {
      # cpu-moe would put every expert on the CPU and cancel n-cpu-moe. Each
      # expert layer on the GPU takes about 0.4GB at this Q5 quant, so 42 keeps
      # 5 of 47 layers there. Lower it until VRAM is nearly full, and raise it
      # on an OOM.
      cpu-moe = null;
      n-cpu-moe = 42;
      ctx-size = 65536;
      batch-size = 2048;
      ubatch-size = 2048;
    };
  };
  # These are per-model tunables, deliberately NOT in services.llama-cpp.settings.
  # llama.cpp's router overlays its own CLI args on top of every child preset
  # (server-models.cpp: preset.merge(base_preset)), so anything passed on the
  # router CLI clobbers per-model INI values. Keeping them out of the router CLI
  # and injecting them as preset defaults lets the per-model overrides above win.
  llamaSharedDefaults = {
    n-gpu-layers = 999;
    ctx-size = 135168;
    batch-size = 4096;
    ubatch-size = 4096;
    cpu-moe = true;
  };
  llamaModelsPreset = pkgs.writeText "llama-models.ini" (
    lib.generators.toINI { } (
      lib.mapAttrs (
        name: m:
        lib.filterAttrs (_: v: v != null) (
          llamaSharedDefaults // m.preset // (llamaModelOverrides.${name} or { }) // { alias = name; }
        )
      ) llamaModels
    )
  );

  mcpServers = import ../../users/ross/mcp-servers.nix { inherit pkgs lib; };
  globalMcp = lib.filterAttrs (_: s: s.scope == "global") mcpServers;
  mcpUiConfig = builtins.toJSON {
    mcpServers = builtins.toJSON (
      lib.mapAttrsToList (name: _: {
        inherit name;
        url = "http://127.0.0.1:5002/servers/${name}/mcp";
        enabled = true;
        useProxy = true;
      }) globalMcp
    );
  };
  mcpProxyConfig = pkgs.writeText "mcp-proxy.json" (
    builtins.toJSON {
      mcpServers = lib.mapAttrs (name: s: {
        command = builtins.head s.command;
        args = builtins.tail s.command;
        enabled = true;
        env = lib.optionalAttrs (name == "memory") {
          MEMORY_FILE_PATH = "/var/lib/mcp-proxy/memory.json";
        };
      }) globalMcp;
    }
  );
in
{
  imports = [
    ../../system/linux/desktop.nix
  ];

  environment.systemPackages = with pkgs; [
    vlc
    sbctl
    # ykchalresp answers the passphrase on the pool's sealed TPM object. Without
    # it on the machine, a rescue shell has no way to compute that answer and no
    # network to fetch the tool. See the README.
    yubikey-personalization
    nvtop
    dsview
    openfpgaloader
    openocd
    dfu-util
    sigrok-cli
  ];

  services.llama-cpp = {
    enable = true;
    package = (pkgs.llama-cpp.override { cudaSupport = true; }).overrideAttrs (_: {
      NVCC_APPEND_FLAGS = "-ccbin ${pkgs.gcc13}/bin/g++";
    });
    settings = {
      host = "127.0.0.1";
      port = 5001;
      models-preset = llamaModelsPreset;
      parallel = 1;
      flash-attn = "on";
      jinja = true;
      # Expose the child's counters so spec acceptance is measurable.
      metrics = true;
      # llama.cpp build 11960 (v0.8.0) dropped --no-mmap in favour of
      # --load-mode; "none" is the old no-mmap behaviour.
      load-mode = "none";
      # Decode wants NUMA-node-aligned thread counts. llama-bench IQ1_S sweep:
      # tg 16->1.05, 24->1.42, 32->1.57, 48->0.99 (1.5 nodes, misaligned), 64->1.61.
      # Decode plateaus ~1.6 from 24-64, so it is NOT thread-bound past this, it
      # is NUMA-remote-bound (experts scattered over 4 nodes, 197GB can't fit one
      # node). 64 = 2 nodes ties 32 on decode but roughly doubles prefill, so use
      # it. 128 (all 4 nodes) oversubscribes the barrier and craters to ~0.5.
      # Keep the full 128 for prefill (compute-bound, scales with cores).
      threads = 64;
      threads-batch = 128;
      # 4 NUMA nodes (32 cores each). Without this, threads read expert weights
      # mostly from remote nodes and effective bandwidth (and t/s) craters.
      numa = "distribute";
      reasoning = "on";
      api-key = "local";
      temp = 0.6;
      top-p = 0.95;
      min-p = 0.0;
      top-k = 20;
      fit = "off";
      # batch-size / ubatch-size / ctx-size / n-gpu-layers / cpu-moe are set
      # per-model in the preset INI (see llamaSharedDefaults /
      # llamaModelOverrides). Passing them here would let the router override
      # every child's per-model value.
      # build 11960 removed the get_datetime built-in; get_info is the
      # read-only replacement (OS/cwd). Date/time comes from the MCP `time`
      # server declared above.
      tools = "read_file,file_glob_search,grep_search,get_info";
      ui-mcp-proxy = true;
      ui-config-file = pkgs.writeText "llama-ui-config.json" mcpUiConfig;
    };
  };

  systemd.services.mcp-proxy = {
    bindsTo = [ "llama-cpp.service" ];
    after = [ "llama-cpp.service" ];
    wantedBy = [ "llama-cpp.service" ];
    serviceConfig = {
      DynamicUser = true;
      StateDirectory = "mcp-proxy";
      Restart = "on-failure";
      ExecStart = "${lib.getExe' pkgs.mcp-proxy "mcp-proxy"} --transport streamablehttp --host 127.0.0.1 --port 5003 --named-server-config ${mcpProxyConfig}";
    };
  };

  services.caddy = {
    enable = true;
    virtualHosts.":5002".extraConfig = ''
      bind 127.0.0.1
      @get method GET
      handle @get {
        respond 405
      }
      handle {
        reverse_proxy 127.0.0.1:5003
      }
    '';
  };

  systemd.services.llama-cpp = {
    wantedBy = lib.mkForce [ ];
    unitConfig.StopWhenUnneeded = true;
    serviceConfig = {
      MemoryDenyWriteExecute = lib.mkForce false;
      TimeoutStartSec = "5min";
      ExecStartPost = pkgs.writeShellScript "llama-cpp-wait" ''
        miss=0
        for _ in $(${lib.getExe' pkgs.coreutils "seq"} 1 90); do
          status=$(${lib.getExe pkgs.curl} -s -o /dev/null -w '%{http_code}' --max-time 2 http://127.0.0.1:5001/health || true)
          [ "$status" = "200" ] && exit 0
          if [ "$status" = "000" ]; then
            miss=$((miss + 1))
            [ "$miss" -ge 10 ] && exit 1
          else
            miss=0
          fi
          ${lib.getExe' pkgs.coreutils "sleep"} 1
        done
        exit 1
      '';
    };
  };

  systemd.sockets.llama-cpp-proxy = {
    wantedBy = [ "sockets.target" ];
    socketConfig.ListenStream = "0.0.0.0:5000";
  };

  systemd.services.llama-cpp-proxy = {
    requires = [ "llama-cpp.service" ];
    after = [ "llama-cpp.service" ];
    serviceConfig.ExecStart = "${config.systemd.package}/lib/systemd/systemd-socket-proxyd --exit-idle-time=300s 127.0.0.1:5001";
  };

  networking.firewall.interfaces."tailscale0".allowedTCPPorts = [ 5000 ];

  programs.obs-studio = {
    enable = true;
    package = pkgs.obs-studio.override { cudaSupport = true; };
    plugins = with pkgs.obs-studio-plugins; [
      wlrobs
    ];
  };

  # NVENC only exists in this package when CUDA is on. The derivation sets
  # WIVRN_USE_NVENC from cudaSupport, which is false by default. The OBS patch
  # above is not necessary here, because WiVRn puts no architecture gate on
  # NVENC and builds it on aarch64.
  services.wivrn = {
    package = pkgs.wivrn.override { cudaSupport = true; };
    config = {
      # system/linux/vr.nix turns config on and sets the application. Only the
      # encoder is machine specific.
      #
      # One entry for each stream, and not a list of fallbacks. WiVRn encodes
      # the left eye, the right eye and the alpha channel as three streams, and
      # each entry sets the encoder for one of them.
      json.encoder = [
        {
          encoder = "nvenc";
          codec = "h265";
        }
        {
          encoder = "nvenc";
          codec = "h265";
        }
        {
          encoder = "nvenc";
          codec = "h265";
        }
      ];
    };
  };

  # allow matthewcroughan to do remote builds
  nix = {
    settings.trusted-users = [ "nix-ssh" ];
    sshServe = {
      protocol = "ssh-ng";
      enable = true;
      write = true;
      keys = [
        "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOq9gQxVP6k8TNYgkBR+oasyEIooP3QTPmWSkyvywic6 root@t480"
        "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIJRGo4DFyjy4qaQK+UyTECRURVVNs2ZqyVRfGAqc6t0a matthew@t480"
      ];
    };
  };

  # Bootloader
  boot.loader.efi.canTouchEfiVariables = true;
  boot.supportedFilesystems = [ "zfs" ];
  boot.zfs.devNodes = "/dev/";
  # Keep force-importing the root pool (pre-26.11 behaviour). hostId is pinned,
  # so this is safe here and avoids a manual import after an unclean shutdown.
  boot.zfs.forceImportRoot = true;

  boot.zfs.requestEncryptionCredentials = lib.mkForce [ ];

  boot.lanzaboote = {
    enable = true;
    pkiBundle = "/var/lib/sbctl";
    autoGenerateKeys.enable = true;
    autoEnrollKeys.enable = true;
    # /boot is 863MB, and one generation costs about 177MB there: a 62MB kernel
    # and an initrd of 110 to 119MB. The initrd is not shared between
    # generations that run the same kernel, because it is built from the whole
    # initrd configuration and not from the kernel version alone. There were two
    # separate 6.18.42 initrds here.
    #
    # A switch writes the new generation before it removes the old ones, so the
    # partition has to hold limit + 1 of them. Three gives a peak near 708MB and
    # keeps about 150MB spare. Four would peak near 885MB, which does not fit,
    # and that is how this partition filled to 100% with nothing set.
    configurationLimit = 3;
  };

  boot.zfs.tzpfms = {
    enable = true;
    backends = [ "TPM2" ];
    datasets = [ "zpool" ];
  };

  # dsview: DSLogic U3Pro32. openfpgaloader 99-* rules: FT2232H (KC705/Arty),
  # FT231X (ULX3S), OrangeCrab, iCESugar and more. openocd 60-* rules: FT232H
  # 0403:6014, ST-Link 0483:3748/374b, Digilent 1443:0007, CMSIS-DAP.
  services.udev.packages = [
    pkgs.dsview
    pkgs.openfpgaloader
    pkgs.openocd
  ];

  services.udev.extraRules = ''
    SUBSYSTEM=="usb", ATTR{idVendor}=="1209", GROUP="plugdev", MODE="0660"
    SUBSYSTEM=="usb", ATTRS{idVendor}=="2a0e", GROUP="plugdev", MODE="0660"
    SUBSYSTEM=="usb", ATTRS{idVendor}=="0403", ATTRS{idProduct}=="6010", GROUP="plugdev", MODE="0660", TAG+="uaccess"
    SUBSYSTEM=="usb", ATTRS{idVendor}=="0403", ATTRS{idProduct}=="6015", GROUP="plugdev", MODE="0660", TAG+="uaccess"
    # /dev/vfio/* for the user's qemu microVM PCIe passthrough.
    SUBSYSTEM=="vfio", GROUP="kvm", MODE="0660"
  '';

  # Glacier runs a raw qemu microVM here and later passes the KC705 via VFIO.
  # /dev/kvm for the user, or qemu drops to TCG. VFIO pins all guest RAM, so the
  # qemu process needs a high memlock. No hugepages.
  users.users.ross.extraGroups = [
    "kvm"
    "brackish"
  ];
  security.pam.loginLimits = [
    {
      domain = "@kvm";
      type = "soft";
      item = "memlock";
      value = "unlimited";
    }
    {
      domain = "@kvm";
      type = "hard";
      item = "memlock";
      value = "unlimited";
    }
  ];

  boot.kernelPackages = pkgs.pkgsLLVM.linuxPackages_6_18;

  boot.kernelPatches = [
    {
      name = "perf";
      patch = null;
      structuredExtraConfig = with lib.kernel; {
        ARM64_64K_PAGES = yes;
        HZ_100 = yes;
      };
    }
    {
      name = "fixes";
      patch = null;
      structuredExtraConfig = with lib.kernel; {
        COMPAT_VDSO = no;
      };
    }
  ];

  #hardware.tenstorrent.enable = true;

  virtualisation.brackish.builders.puredarwin = {
    enable = true;
    system = "aarch64-darwin";
    root = "${inputs.brackish.packages.${pkgs.stdenv.hostPlatform.system}.puredarwin-cocoa-rootfs}";
  };

  # Initrd
  boot.initrd.availableKernelModules = [
    "nvme"
    "xhci_pci"
    "ahci"
    "usbhid"
    "uas"
    "usb_storage"
    "sd_mod"
    "nvidia"
    "tpm_tis"
    "tpm_crb"
  ];

  # availableKernelModules only ships a module in the initrd, it never loads it.
  # Plymouth's DRM renderer needs KMS live during stage 1, so force-load these.
  boot.initrd.kernelModules = [
    "nvidia"
    "nvidia_modeset"
    "nvidia_drm"
  ];

  # VFIO for PCIe passthrough (KC705 to a VM). Loaded, nothing bound by default:
  # the KC705 IDs are not fixed yet (dev bitstream is Xilinx 10ee). vfio_pci
  # pulls vfio_pci_core.
  boot.kernelModules = [
    "vfio"
    "vfio_pci"
    "vfio_iommu_type1"
  ];

  # Firefox already had a profile here before Home Manager took over
  # profiles.ini, so name it. Without this Firefox opens an empty profile.
  ross.firefoxProfilePath = "8qp9adwe.default";
  ross.firefoxConfigPath = ".config/mozilla/firefox";

  # Backup
  # Appear on argama's dashboards. The exporter answers on the tailnet alone.
  ross.monitoring.enable = true;

  ross.backup = {
    enable = true;
    paths = [
      "/home"
      "/var/lib"
    ];
    # argama keeps its Vaultwarden repository here, below /var/lib. Without
    # this line, zeta3a sends argama's backup back to argama, which protects
    # nothing and grows with every snapshot argama takes.
    exclude = [ "/var/lib/restic-argama" ];
  };

  # Where argama sends its Vaultwarden backup. argama holds the backups of
  # every other machine, so it has nowhere of its own to put one, and a
  # password vault is the one thing on it that no rebuild can recreate.
  #
  # sftp needs the subsystem, and sshd starts that through the login shell, so
  # this account cannot have nologin. The key is root only on argama and this
  # account owns nothing but the repository directory.
  users.groups.resticremote = { };
  users.users.resticremote = {
    isSystemUser = true;
    group = "resticremote";
    description = "argama's restic repository";
    home = "/var/lib/restic-argama";
    createHome = true;
    shell = pkgs.bashInteractive;
    # No key is listed here, and none is needed. argama logs in with a
    # certificate that ssh-client-cert-resticremote renews every day. This
    # machine trusts the user authority, and AuthorizedPrincipalsFile is "none",
    # so sshd compares the principal "resticremote" against this account name.
    # See devices/argama/passwords.nix and modules/ssh-ca.nix.
  };

  systemd.tmpfiles.rules = [
    "d /var/lib/restic-argama 0700 resticremote resticremote -"
    # llama.cpp does not call madvise, so the default leaves its weights on 64K
    # pages. With 64K base pages a huge page is 512MB.
    "w /sys/kernel/mm/transparent_hugepage/enabled - - - - always"
  ];

  # Decode streams the weights across all four NUMA nodes. Page migration by the
  # scanner only moves pages that numa = "distribute" has placed already.
  boot.kernel.sysctl."kernel.numa_balancing" = 0;

  # schedutil let a core idle near 1GHz between the short bursts of decode.
  powerManagement.cpuFreqGovernor = "performance";

  # No ross.remoteBuild here on purpose. This machine has 128 cores and 512GB
  # against argama's 64, so a build sent there finishes later than one kept
  # here. Nix cannot be told "local first" either: with distributedBuilds on,
  # build-remote hands a job to any matching machine that has a free slot, and
  # speedFactor only ranks the remote machines against each other. So the way
  # to keep builds on the biggest machine is to give it no builders at all.

  # Networking
  networking.hostName = "zeta3a";
  networking.hostId = "f174c9ca";

  services.openssh.enable = true;

  # A host certificate from the ssh-host-signer mount, renewed daily. argama
  # reaches this machine to write its own backup, from a timer with nobody
  # present, so a host key that nobody has accepted stops that backup. See
  # devices/argama/passwords.nix and modules/ssh-ca.nix.
  #
  # Make the first certificate by hand before the rebuild that turns this on.
  # sshd refuses to start when HostCertificate names a file that is not there.
  ross.sshCa.hostCert = true;

  # Every name a person or a timer dials. A client refuses a certificate that
  # does not carry the name it asked for, and it does not fall back to the
  # plain host key. argama uses the short name, through the zeta3a-backup alias.
  ross.sshCa.hostPrincipals = [
    "zeta3a"
    "zeta3a.nix"
    "zeta3a.tailde5a8.ts.net"
  ];

  # Graphics
  services.xserver.enable = true;
  services.xserver.videoDrivers = [ "nvidia" ];

  boot.plymouth.enable = true;

  boot.kernelParams = [
    "nvidia-drm.modeset=1"
    "quiet"
    # SMMUv3 already translates and the kernel defaults to strict DMA. Pin the
    # intent so a future defconfig change cannot flip to passthrough. KC705 is
    # passed to a VM with VFIO, which needs real translation.
    "iommu.passthrough=0"
    "iommu.strict=1"
  ];

  hardware.nvidia = {
    open = true;
    modesetting.enable = false;
    # The open module takes its makeFlags from the kernel's
    # kernelModuleMakeFlags. That already names the absolute STRIP for this
    # LLVM stdenv and supplies cmd_sign (kmodigest), so do not replace it.
    # nvidia-settings is a separate build and still needs its own STRIP_CMD.
    package = config.boot.kernelPackages.nvidiaPackages.stable.overrideAttrs (
      f: p: {
        passthru = p.passthru // {
          settings = p.passthru.settings.overrideAttrs (
            f: p: {
              makeFlags = p.makeFlags ++ [
                "STRIP_CMD=${lib.getExe' pkgs.pkgsLLVM.stdenv.cc.bintools "${pkgs.pkgsLLVM.stdenv.cc.targetPrefix}strip"}"
              ];
            }
          );
        };
      }
    );
  };

  # Services
  services.irqbalance.enable = true;
  services.ananicy = {
    enable = true;
    package = pkgs.ananicy-cpp;
    # rulesProvider is a separate option and still defaults to pkgs.ananicy,
    # which nixpkgs removed. Setting only `package` leaves it dangling.
    rulesProvider = pkgs.ananicy-cpp;
  };

  services.zfs = {
    trim = {
      enable = true;
    };
    autoScrub = {
      enable = true;
      pools = [ "zpool" ];
    };
    autoSnapshot = {
      enable = true;
      frequent = 8;
      monthly = 1;
    };
  };

  # Filesystems

  fileSystems."/" = {
    device = "zpool/root";
    fsType = "zfs";
  };

  fileSystems."/boot" = {
    device = "/dev/disk/by-label/boot";
    fsType = "vfat";
  };

  fileSystems."/nix" = {
    device = "zpool/nix";
    fsType = "zfs";
  };

  fileSystems."/home" = {
    device = "zpool/home";
    fsType = "zfs";
  };

  fileSystems."/var" = {
    device = "zpool/var";
    fsType = "zfs";
  };
}
