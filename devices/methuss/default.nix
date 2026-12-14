{
  pkgs,
  inputs,
  ...
}:
{
  imports = [
    ../../system/linux/desktop.nix
    inputs.disko.nixosModules.default
    inputs.x1e-nixos-config.nixosModules.x1e
  ];

  # Lenovo Yoga Slim 7x (Snapdragon X Elite X1E80100). Linux runs at EL1 under
  # the firmware's Gunyah, as PureDarwin does, so the captures for the ADSP and
  # secure world work see the same environment.
  hardware.lenovo-yoga-slim7x.enable = true;

  boot.loader.systemd-boot.enable = true;
  boot.loader.efi.canTouchEfiVariables = false;
  boot.supportedFilesystems = [ "zfs" ];
  boot.zfs.devNodes = "/dev/disk/by-partlabel";

  networking = {
    hostId = "97e61c11";
    hostName = "methuss";
    networkmanager.enable = true;
  };

  services.openssh = {
    enable = true;
    openFirewall = false;
  };
  networking.firewall.interfaces.tailscale0.allowedTCPPorts = [ 22 ];

  services.zfs = {
    trim.enable = true;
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

  environment.systemPackages = with pkgs; [
    claude-code
    magic-wormhole
    trace-cmd
    bpftrace
    pciutils
    usbutils
    dtc
  ];

  disko.devices = {
    disk.nvme = {
      device = "/dev/nvme0n1";
      type = "disk";
      content = {
        type = "gpt";
        partitions = {
          esp = {
            type = "EF00";
            size = "1G";
            content = {
              type = "filesystem";
              format = "vfat";
              mountpoint = "/boot";
              mountOptions = [ "umask=0077" ];
            };
          };
          root = {
            size = "100%";
            content = {
              type = "zfs";
              pool = "zpool";
            };
          };
        };
      };
    };
    zpool.zpool = {
      type = "zpool";
      rootFsOptions = {
        mountpoint = "none";
        compression = "zstd";
      };
      datasets = {
        root = {
          type = "zfs_fs";
          mountpoint = "/";
        };
        nix = {
          type = "zfs_fs";
          options.mountpoint = "/nix";
          mountpoint = "/nix";
        };
        home = {
          type = "zfs_fs";
          options.mountpoint = "/home";
          mountpoint = "/home";
        };
        var = {
          type = "zfs_fs";
          options.mountpoint = "/var";
          mountpoint = "/var";
        };
      };
    };
  };
}
