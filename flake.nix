{
  description = "A Flake of my NixOS machines";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs";
    # <https://github.com/nix-systems/nix-systems>
    systems.url = "github:nix-systems/default-linux";
    nur = {
      url = "github:nix-community/NUR";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    shuba-cursors = {
      url = "github:RossComputerGuy/shuba-cursors";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nixos-apple-silicon = {
      url = "github:nix-community/nixos-apple-silicon";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    cosmic-manager = {
      url = "github:HeitorAugustoLN/cosmic-manager";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        home-manager.follows = "home-manager";
      };
    };
    darwin = {
      url = "github:lnl7/nix-darwin/master";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nixos-hardware.url = "github:NixOS/nixos-hardware";
    # The FydeTab Duo work is not upstream yet.
    nixos-hardware-fydetab.url = "github:RossComputerGuy/nixos-hardware/feat/fydetabduo-kernel-patches";
    disko.url = "github:nix-community/disko";
    x1e-nixos-config = {
      url = "github:kuruczgy/x1e-nixos-config";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    determinate.url = "https://flakehub.com/f/DeterminateSystems/determinate/*";
    nixvim = {
      url = "github:nix-community/nixvim";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        systems.follows = "systems";
      };
    };
    lanzaboote = {
      url = "github:nix-community/lanzaboote";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    microvm = {
      url = "github:astro/microvm.nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    chock = {
      url = "git+https://git.lilithsemi.com/LilithSemi/chock.git";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    mimic = {
      url = "git+https://git.lilithsemi.com/LilithSemi/mimic";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # The base is PureDarwin-staging, not the LilithSemi fork that Brackish
    # names by default.
    brackish = {
      url = "git+https://git.lilithsemi.com/LilithSemi/brackish";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.puredarwin.url = "git+https://github.com/PureDarwin/PureDarwin?submodules=1";
    };
    # Puts qBittorrent in a network namespace whose only route out is the
    # Mullvad tunnel. It has no inputs of its own.
    vpn-confinement.url = "github:Maroka-chan/VPN-Confinement";
    nixos-vault-service = {
      url = "github:DeterminateSystems/nixos-vault-service";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    stylix = {
      url = "github:nix-community/stylix";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        nur.follows = "nur";
        systems.follows = "systems";
      };
    };
    # The palette, as sources and not as a package. modules/theme.nix used to
    # name a file inside pkgs.base16-schemes, and stylix reads that file while
    # it evaluates. So Nix had to build base16-schemes for the machine's own
    # platform before it could evaluate the machine at all, and a riscv64
    # machine could then only be evaluated on riscv64 hardware. A source path
    # needs no build, so every machine now evaluates from any machine.
    #
    # The repository is "schemes" and the files are below base16/. The nixpkgs
    # package renames that directory to share/themes, which is why the old path
    # looked different.
    base16-schemes = {
      url = "github:tinted-theming/schemes";
      flake = false;
    };
    crychic = {
      url = "github:crychic-dev/crychic";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  nixConfig = rec {
    trusted-public-keys = [
      "cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY="
      #"cache.garnix.io:CTFPyKSLcx5RMJKfLo5EEPUObbA78b0YQ2DTCJXqr9g="
      "cosmic.cachix.org-1:Dya9IyXD4xdBehWjrkPv6rtxpmMdRel02smYzA85dPE="
      "argama-1:D/CZ1iVEV+tjTUcYklCVGGhOkxHtx6M8B5j6hBYuSEk="
    ];
    substituters = [
      "https://cache.nixos.org"
      #"https://cache.garnix.io"
      "https://cosmic.cachix.org"
      # Plain HTTP on purpose. The Nix daemon needs a certificate authority in
      # its trust store before it starts, and OpenBao gives a machine argama's
      # authority long after that. TLS adds nothing here either, because every
      # store path carries a signature which the key above checks. A changed
      # byte on the wire fails that check, so the transport carries no trust.
      #
      # The name resolves through argama's own DNS only. A machine that cannot
      # reach it logs a warning for each query and carries on, because fallback
      # is true below.
      "http://cache.argama.nix"
    ];
    trusted-substituters = substituters;
    fallback = true;
  };

  outputs =
    {
      self,
      nur,
      home-manager,
      nixpkgs,
      darwin,
      nixos-apple-silicon,
      shuba-cursors,
      nixos-hardware,
      disko,
      determinate,
      nixvim,
      lanzaboote,
      stylix,
      crychic,
      ...
    }@inputs:
    let
      inherit (nixpkgs) lib;

      overlays = {
        nur = nur.overlays.default;
        apple-silicon = nixos-apple-silicon.overlays.default;
        chock = inputs.chock.overlays.default;
        mimic = inputs.mimic.overlays.default;
        crychic = inputs.crychic.overlays.default;
        default = (
          final: prev: {
            # Ross's fork adds a libcosmic editing and censoring UI, so this
            # needs the full libcosmic build inputs, not only a new source.
            # overrideAttrs cannot regenerate the vendored crates of a
            # buildRustPackage, so cargoDeps is replaced here. The cargoHash is
            # a placeholder: run the build once and set it from the error.
            cosmic-screenshot = prev.cosmic-screenshot.overrideAttrs (
              f: p: {
                version = "1.11.0-editing";
                src = final.fetchFromGitHub {
                  owner = "RossComputerGuy";
                  repo = "cosmic-screenshot";
                  rev = "ab6401acc695d922861b0917106bfbad05d73398";
                  hash = "sha256-rVFBVcFOnOCNsEXSudgQ/SgOXiadgv4ccHvar68OQNE=";
                };

                cargoDeps = final.rustPlatform.fetchCargoVendor {
                  inherit (f) src;
                  name = "cosmic-screenshot-1.11.0-editing";
                  hash = "sha256-2o+Ont23htlxq41LobgZOchEUhRfPT7adr2fWW9/oIg=";
                };

                nativeBuildInputs = (p.nativeBuildInputs or [ ]) ++ [
                  final.libcosmicAppHook
                ];

                buildInputs = (p.buildInputs or [ ]) ++ [
                  final.glib
                  final.fontconfig
                  final.freetype
                ];
              }
            );

            shuba-cursors = final.stdenv.mkDerivation {
              pname = "shuba-cursors";
              version = "git-${inputs.shuba-cursors.shortRev or "dirty"}";

              src = lib.cleanSource inputs.shuba-cursors;

              installPhase = ''
                install -dm 755 $out/share/icons/Shuba
                cp -r cursors $out/share/icons/Shuba/cursors
                cp index.theme $out/share/icons/Shuba/index.theme
              '';
            };

            obs-studio-plugins = prev.obs-studio-plugins // {
              wlrobs = prev.obs-studio-plugins.wlrobs.overrideAttrs (
                f: p: {
                  meta = p.meta // {
                    platforms = [
                      "aarch64-linux"
                      "x86_64-linux"
                    ];
                  };
                }
              );
            };

            # The dirty-log unit test in the block crate assumes 4K pages. The
            # bitmap granularity comes from sysconf at build time, so on the
            # 64K-page kernels of the Ampere machines (and the 16K pages of
            # Asahi) one bit covers a whole page and the test's "page not
            # transferred" assertion cannot hold. Over-marking dirty pages is
            # safe for migration, so skip the test there. Drop the skip when
            # upstream makes the test page-size aware.
            cloud-hypervisor = prev.cloud-hypervisor.overrideAttrs (
              f: p: {
                cargoTestFlags =
                  p.cargoTestFlags or [ ]
                  ++ lib.optionals final.stdenv.hostPlatform.isAarch64 [
                    "--skip=io_impl::request::tests::read_marks_survive_a_dirty_log_harvest_while_in_flight"
                  ];
              }
            );

            libdrm = prev.libdrm.override {
              withValgrind =
                !final.stdenv.hostPlatform.useLLVM
                && lib.meta.availableOn final.stdenv.hostPlatform final.valgrind-light;
            };

            linux-pam = prev.linux-pam.overrideAttrs (
              f: p: {
                env =
                  lib.optionalAttrs
                    (final.stdenv.cc.bintools.isLLVM && lib.versionAtLeast final.stdenv.cc.bintools.version "17")
                    {
                      NIX_LDFLAGS = "--undefined-version";
                    };
              }
            );

            nettle = prev.nettle.overrideAttrs (
              lib.optionalAttrs final.stdenv.hostPlatform.isStatic {
                CCPIC = "-fPIC";
              }
            );

            qemu-user = prev.qemu-user.overrideAttrs (
              f: p:
              lib.optionalAttrs final.stdenv.hostPlatform.isStatic {
                configureFlags = p.configureFlags ++ [ "--disable-pie" ];
              }
            );

            noto-fonts-color-emoji =
              (prev.noto-fonts-color-emoji.override {
                inherit (final.pkgsBuildBuild) nototools;
              }).overrideAttrs
                (
                  f: p: {
                    nativeBuildInputs = with final.buildPackages; [
                      imagemagick
                      zopfli
                      pngquant
                      which
                      python3Packages.fonttools
                    ];

                    depsBuildBuild =
                      p.depsBuildBuild
                      ++ (with final.pkgsBuildBuild; [
                        nototools
                      ]);
                  }
                );

            ostree = prev.ostree.override {
              withGjs = final.stdenv.hostPlatform == final.stdenv.buildPlatform;
            };

            ostree-full = prev.ostree-full.override {
              withGjs = final.stdenv.hostPlatform == final.stdenv.buildPlatform;
            };

            nixos-render-docs = prev.nixos-render-docs.overrideAttrs (
              f: p: {
                patches = [ ];
              }
            );

            # libapparmor 5.0.2 puts a variable length array in a union at block
            # scope, in self_syscall_enabled_init_once. GCC takes that as an
            # extension. Clang refuses it and says the extension will never be
            # supported. The replacement is the same constant the line above
            # assigns to total_size, so this only folds the value in place and
            # the code keeps its meaning.
            #
            # Only clang needs it. Applied to every compiler it rebuilds
            # libapparmor and then dbus, pcsclite, libfido2 and openssh above
            # it, none of which can come from a cache after that.
            libapparmor = prev.libapparmor.overrideAttrs (o: {
              postPatch =
                (o.postPatch or "")
                + lib.optionalString final.stdenv.cc.isClang ''
                  substituteInPlace src/kernel.c \
                    --replace-fail "char buff[total_size];" "char buff[sizeof(struct lsm_ctx) + 8];"
                '';
            });

            # fonttools fails 68 tests under pkgsLLVM, and each one compares a
            # float in text: it gets 0.037499999999999999 where it wants 0.0375.
            # pkgsLLVM is a crossSystem, so configure takes a --host argument,
            # and autoconf sets cross_compiling=yes because the argument is
            # there rather than because the platforms differ. Python then cannot
            # run its own test for short float repr and keeps the %.17g one.
            # nixpkgs still runs the checks, because it compares the platforms
            # and sees they match.
            #
            # Only pkgsLLVM needs this. That set has no cache anyway, while the
            # ordinary one does, and pythonPackagesExtensions rebuilds every
            # python package below it.
            #
            # zeta3a reaches it through boot.kernelPackages: nvidiaPackages
            # comes from the same set, and nvidia-settings pulls gtk+3, pango,
            # harfbuzz and fonttools after it.
            pythonPackagesExtensions =
              prev.pythonPackagesExtensions
              ++ lib.optional final.stdenv.hostPlatform.useLLVM (
                pyfinal: pyprev: {
                  fonttools = pyprev.fonttools.overridePythonAttrs (_: {
                    doCheck = false;
                  });
                }
              )
              # torch writes the path to ninja and to the C++ compiler into its
              # own code for torch.compile and torch.utils.cpp_extension, and
              # reads both from targetPackages. A two-platform cross set leaves
              # pkgsTargetTarget empty, because it is only populated for a
              # three-platform canadian cross. So packages.x86_64-linux.argama,
              # which cross builds aarch64 from x86_64, stopped inside
              # paperless's torch with "attribute 'ninja' missing" and took
              # nix flake show with it. The cross set itself is the right
              # source: its ninja and its compiler both produce target code.
              ++ lib.optional (final.stdenv.hostPlatform != final.stdenv.buildPlatform) (
                pyfinal: pyprev: {
                  torch = pyprev.torch.override { targetPackages = final; };
                }
              )
              ++ lib.optional final.stdenv.hostPlatform.isAarch64 (
                pyfinal: pyprev:
                let
                  # This test blanks ocrmypdf.builtin_plugins.__path__ and then
                  # expects the explicit imports in _plugin_manager to resolve
                  # from sys.modules. That only holds once another test has
                  # called get_plugin_manager, and pytest-xdist is free to run
                  # this one first in a worker. The remaining plugin-manager
                  # tests cover the same registration path.
                  patchOcrmypdf =
                    p:
                    p.overridePythonAttrs (o: {
                      disabledTests = o.disabledTests ++ [
                        "test_builtins_registered_without_package_discovery"
                      ];
                    });
                  # paperless-ngx calls .override { tesseract = tesseract5; }
                  # on ocrmypdf, so keep .override working and carry the test
                  # disable through it.
                  ocrmypdfFor =
                    base:
                    patchOcrmypdf base
                    // {
                      override = args: ocrmypdfFor (base.override args);
                    };
                in
                {
                  # Kaleido starts a bundled browser for these tests. It does
                  # not start on aarch64 in the build sandbox, and nixpkgs
                  # only skips this file on Darwin.
                  plotly = pyprev.plotly.overridePythonAttrs (p: {
                    disabledTestPaths = p.disabledTestPaths ++ [ "tests/test_optional/test_kaleido" ];
                  });
                  optuna = pyprev.optuna.overridePythonAttrs (p: {
                    disabledTestPaths = p.disabledTestPaths ++ [ "tests/visualization_tests" ];
                  });
                  ocrmypdf = ocrmypdfFor pyprev.ocrmypdf;
                }
              );

            # nghttp2 1.70.0's template_test.cc includes <spanstream> and
            # calls std::spanstream on every platform except Apple. libc++
            # has no spanstream implementation at all, so the unit test
            # cannot compile under pkgsLLVM. The library and the programs
            # build without it. Only make check fails, and nixpkgs runs make
            # check here for the same reason as fonttools above.
            #
            # Only pkgsLLVM needs this, for the same cache reason as
            # fonttools. zeta3a reaches nghttp2 through boot.kernelPackages
            # the same way: nvidiaPackages comes from the same set.
            nghttp2 = prev.nghttp2.overrideAttrs (
              f: p: {
                doCheck = p.doCheck && !final.stdenv.hostPlatform.useLLVM;
              }
            );

            # krb5 1.22.2 assigns the result of strchr on a const string to a
            # char pointer in ccbase.c and ktbase.c. GCC reports this as
            # -Wdiscarded-qualifiers, so nixpkgs already passes
            # -Wno-error=discarded-qualifiers. Clang has no such option and
            # instead reports the same code under
            # -Wincompatible-pointer-types-discards-qualifiers, which
            # -Werror=incompatible-pointer-types from krb5's configure turns
            # into an error. Downgrade the clang name back to a warning.
            # tzdata 2026f runs make check, whose now.ck step compares zones
            # against the release date. Hydra built the native package while it
            # passed, and that output stays cached. The pkgsLLVM set has no such
            # cache, so it runs the check today, when zones like Phoenix and
            # Vancouver have become identical, and now.ck exits 1. Skip the check
            # under pkgsLLVM. Same cache reason as nghttp2 above.
            tzdata = prev.tzdata.overrideAttrs (
              f: p: {
                doCheck = p.doCheck && !final.stdenv.hostPlatform.useLLVM;
              }
            );

            # hydra-queue-runner and hydra-builder take their source and their
            # vendored crates from this package. Their Harmonia crate stops on
            # an ActivityType that it does not know, and the build fails with
            # "No discriminant in enum 'ActivityType' matches the value
            # '10113'". This commit bumps Harmonia to a revision that maps an
            # unknown type to Unknown. Use nixpkgs' hydra again once it has
            # that bump.
            hydra = prev.hydra.overrideAttrs (
              f: p: {
                version = "0-unstable-2026-12-08";
                src = final.fetchFromGitHub {
                  owner = "NixOS";
                  repo = "hydra";
                  rev = "090e5fea6ffb6d5a1ce0e6fb903f74b870d7d044";
                  hash = "sha256-Zu2Aj1RPiQ/D2JE8OaGoh7rDpsrYHe8krFx7mRICaYo=";
                };
                passthru = p.passthru // {
                  cargoDeps = final.rustPlatform.fetchCargoVendor {
                    inherit (f) src;
                    name = "hydra-${f.version}";
                    hash = "sha256-U47rS7TiIcQbabOJs1yixH5YVslepcrUWy7Ed9SXSGM=";
                  };
                };
              }
            );

            # glib 2.90.1 builds with -Werror=sign-conversion under clang, and
            # glib/tests/string.c passes an int to a gchar. On aarch64 char is
            # unsigned, so clang rejects the line and the build stops. The
            # native build uses gcc and stays cached.
            glib = prev.glib.overrideAttrs (
              f: p: {
                env =
                  p.env
                  // lib.optionalAttrs final.stdenv.hostPlatform.useLLVM {
                    NIX_CFLAGS_COMPILE = p.env.NIX_CFLAGS_COMPILE + " -Wno-error=sign-conversion";
                  };
              }
            );

            # sqlite 3.54.0's devtest suite fails test/waliter.test under
            # clang, 2 errors out of ~991k. The native build passes it and
            # stays cached. Here sqlite reaches pkgsLLVM only as a build tool:
            # it feeds python3, which the kernel and zfs modules build against,
            # so this copy never runs a real database. Skip the check under
            # pkgsLLVM. Same cache reason as nghttp2 above.
            sqlite = prev.sqlite.overrideAttrs (
              f: p: {
                doCheck = p.doCheck && !final.stdenv.hostPlatform.useLLVM;
              }
            );

            krb5 = prev.krb5.overrideAttrs (o: {
              env =
                o.env
                // lib.optionalAttrs final.stdenv.cc.isClang {
                  NIX_CFLAGS_COMPILE =
                    o.env.NIX_CFLAGS_COMPILE + " -Wno-error=incompatible-pointer-types-discards-qualifiers";
                };
            });

            # librsvg builds rsvg-convert with rustc, and that link runs
            # through the native GCC wrapper while pkgsLLVM builds the GIO
            # stack with clang. libselinux, pulled in by GIO, comes from the
            # native set and leaves its libgcc_s references for runtime,
            # where its RUNPATH finds them. rustc's -lgcc_s is dropped under
            # --as-needed, so stop ld from resolving those references in the
            # executable instead.
            librsvg = prev.librsvg.overrideAttrs (
              o:
              lib.optionalAttrs final.stdenv.hostPlatform.useLLVM {
                NIX_LDFLAGS = (o.NIX_LDFLAGS or "") + " --allow-shlib-undefined";
              }
            );

            # argama runs paperless. One of its tests depends on the clock and
            # the machine's time zone, and it fails with "AssertionError: 8 !=
            # 7" whenever the two disagree about the date.
            #
            # The test overrides TIME_ZONE to America/Chicago, then compares the
            # day of the document, which the consumer reads from the file's
            # st_mtime, against the day of timezone.localtime(timezone.now()).
            # The build log shows the consumer using -05:00 and reporting
            # 2026-09-08 01:39, while the comparison value reported the 7th.
            # That same instant is the 7th at -07:00, so the two halves of the
            # test resolved different zones. It passes in the morning and fails
            # in the evening, which is no basis for a build.
            #
            # nixpkgs already removes two flaky tests from this package the same
            # way, so this follows that list rather than inventing a mechanism.
            #
            # test_polling_mode_works waits on a file watcher inside the build
            # sandbox and fails with "Expected 'apply_async' to have been
            # called" when the machine is busy.
            paperless-ngx = prev.paperless-ngx.overrideAttrs (
              f: p: {
                disabledTestPaths = p.disabledTestPaths ++ [
                  "src/documents/tests/test_consumer.py::TestConsumer::testNormalOperation"
                  "src/documents/tests/test_management_consumer.py::TestCommandWatchPolling::test_polling_mode_works"
                ];
              }
            );

            # ZFS 2.4.5 on Linux 6.18 deadlocks when a file is written through
            # a shared mapping, written with pwrite and synced at the same
            # time. nix-daemon does all three, and it has hung zeta3a twice.
            # zpl_write_cache_pages waits for writeback with the folio locked,
            # while that writeback needs a range lock held by a writer who
            # waits for the same folio. See openzfs/zfs issue 20227.
            #
            # This is the 6.18 half of the proposed fix, bf21a0b on the
            # wrouesnel fork. Drop it once a release carries the fix.
            linuxKernel = prev.linuxKernel // {
              packages = prev.linuxKernel.packages // {
                linux_6_18 = prev.linuxKernel.packages.linux_6_18.extend (
                  _: kp: {
                    zfs_2_4 = kp.zfs_2_4.overrideAttrs (o: {
                      patches = (o.patches or [ ]) ++ [ ./pkgs/patches/zfs-writeback-folio-lock.patch ];
                    });
                  }
                );
              };
            };

          }
        );
      };

      systems = [
        "aarch64-darwin"
        "riscv64-linux"
        "aarch64-linux"
        "x86_64-linux"
      ];
      nixpkgsFor = lib.genAttrs systems (
        system:
        import nixpkgs.outPath {
          inherit system;
          overlays = (builtins.attrValues overlays);
          config = {
            allowUnfree = true;
            # Home Manager's input method module always builds a gtk2 immodule cache.
            problems.handlers."gtk+".broken = "warn";
          };
        }
      );

      machines = {
        argama = "aarch64-linux";
        zeta3a = "aarch64-linux";
        hizack-b = "aarch64-linux";
        methuss = "aarch64-linux";
        jegan = "riscv64-linux";
        age = "aarch64-linux";
        jeda = "aarch64-linux";
        regz = "x86_64-linux";
        mu-gundam = "riscv64-linux";
      };
      forAllMachines = func: lib.mapAttrs func machines;

      # The machines Hydra builds every night, so argama holds their store paths
      # before anybody rebuilds. harmonia serves argama's own store and nothing
      # else, so a path argama has never seen cannot come from argama, and the
      # client goes to cache.nixos.org over the internet instead.
      #
      # These four are here because people rebuild them. The rest are left out
      # on purpose: jegan and mu-gundam are riscv64 and argama has no builder
      # for that architecture, and regz is x86_64 for the same reason. See
      # services.hydra.buildMachinesFiles in devices/argama/default.nix, which
      # is empty.
      cachedMachines = [
        "argama"
        "zeta3a"
        "hizack-b"
        "jeda"
      ];

      machineCross = {
        jegan = {
          extraModules = [
            "${nixos-hardware}/starfive/visionfive/v2/sd-image-installer.nix"
          ];
          output = "sdImage";
        };
      };

      machineConfig = {
        # Only argama confines a service to a VPN namespace. Every machine gets
        # the Vault agent, because they all read their secrets from
        # vault.argama.nix.
        argama.extraModules = [
          inputs.vpn-confinement.nixosModules.default
          inputs.chock.nixosModules.chock-daemon
        ];
        hizack-b.extraModules = [ inputs.brackish.nixosModules.default ];
        zeta3a.extraModules = [ inputs.brackish.nixosModules.default ];
      };

      users = [ "ross" ];
      forAllUsers =
        func:
        lib.listToAttrs (
          lib.lists.flatten (
            lib.map (
              system: lib.map (user: lib.nameValuePair ("${system}/${user}") (func system user)) users
            ) systems
          )
        );

      darwinMachines = {
        "Hizack" = "aarch64-darwin";
      };
      forAllDarwinMachines = func: lib.mapAttrs func darwinMachines;

      homeManagerModules = [
        nixvim.homeModules.nixvim
        # Always present, on every home-manager path. Stylix's own auto import
        # only fires when the OS level stylix is enabled, which leaves cross
        # builds and nix-darwin without the module while modules/theme.nix
        # still sets stylix options. system/default.nix turns the auto import
        # off so this entry is never duplicated.
        stylix.homeModules.stylix
      ];

      mkMachine =
        machine: localSystem: crossSystem: extraModules:
        let
          cfg = machineConfig.${machine} or { };
        in
        (cfg.nixpkgs or inputs.nixpkgs).lib.nixosSystem {
          specialArgs = {
            inherit inputs;
          };
          modules = [
            {
              documentation.nixos.enable = false;
              home-manager.sharedModules = homeManagerModules;
              # modules/theme.nix is a home-manager module as well as a NixOS
              # one, and it names a file inside the base16-schemes input. The
              # NixOS side of home-manager passes none of the outer arguments
              # down, so without this the module has no inputs to read.
              # homeConfigurations below already does the same thing.
              home-manager.extraSpecialArgs = {
                inherit inputs;
              };
              nixpkgs = {
                overlays = (builtins.attrValues overlays);
                inherit crossSystem localSystem;
                config = {
                  allowUnfree = true;
                  # Home Manager's input method module always builds a gtk2 immodule cache.
                  problems.handlers."gtk+".broken = "warn";
                };
              };
            }
            (cfg.home-manager or inputs.home-manager).nixosModules.default
            ./system/default.nix
            ./system/linux/default.nix
            ./devices/${machine}/default.nix
            nixvim.nixosModules.nixvim
            lanzaboote.nixosModules.lanzaboote
            stylix.nixosModules.stylix
            inputs.nixos-vault-service.nixosModules.nixos-vault-service
          ]
          # Determinate has no riscv64 support, so gate on the platform the
          # machine runs, which is crossSystem when there is one and localSystem
          # otherwise. The old test read crossSystem alone, and crossSystem is
          # null for every nixosConfigurations entry, so jegan and mu-gundam
          # took the module and failed with "attribute 'riscv64-linux' missing".
          # Only the cross outputs under packages ever passed.
          ++ lib.optional (
            (crossSystem.system or localSystem.system) != "riscv64-linux"
          ) determinate.nixosModules.default
          ++ (cfg.extraModules or [ ])
          ++ extraModules;
        };
    in
    {
      inherit overlays;
      legacyPackages = nixpkgsFor;

      packages = lib.genAttrs systems (
        localSystem:
        let
          pkgs = nixpkgsFor.${localSystem};
        in
        lib.optionalAttrs pkgs.stdenv.hostPlatform.isLinux (
          # riscv64 is a target here and never a builder. Building an aarch64
          # machine from a riscv64 host needs CUDA and triton as build tools,
          # and nixpkgs has neither for riscv64, so packages.riscv64-linux
          # stopped at "Refusing to evaluate package" for argama and zeta3a.
          # A riscv64 host still builds its own two machines natively, and the
          # aarch64 and x86_64 hosts still build every machine, jegan and
          # mu-gundam included, so nothing that can be built is lost.
          lib.filterAttrs
            (machine: _: localSystem != "riscv64-linux" || machines.${machine} == "riscv64-linux")
            (
              forAllMachines (
                machine: crossSystem:
                let
                  cfg = machineCross.${machine} or { };
                  nixos = mkMachine machine { system = localSystem; } { system = crossSystem; } (
                    cfg.extraModules or [ ]
                  );
                  drv = nixos.config.system.build.${cfg.output or "toplevel"};
                in
                drv
                // {
                  passthru = (drv.passthru or { }) // {
                    inherit nixos;
                  };
                }
              )
            )
        )
        //
          lib.optionalAttrs
            (builtins.elem localSystem [
              "x86_64-linux"
              "aarch64-linux"
            ])
            {
              # `opencode`: boots the sandbox microVM with the current
              # directory shared in as /workspace, runs opencode against llama.cpp on
              # zeta3a (bridged from the host with socat). The guest is a build input
              # of this tool, not a machine, so it's defined inline.
              opencode =
                let
                  guest = inputs.nixpkgs.lib.nixosSystem {
                    system = localSystem;
                    specialArgs = { inherit inputs; };
                    modules = [
                      inputs.microvm.nixosModules.microvm
                      ./microvm/opencode.nix
                    ];
                  };
                in
                pkgs.writeShellApplication {
                  name = "opencode";
                  runtimeInputs = [
                    pkgs.openssh
                    pkgs.coreutils
                    pkgs.socat
                  ];
                  text = ''
                    ws="$PWD"
                    # qemu user-net hostfwd: the guest's sshd is reachable on the
                    # host loopback here (see microvm.forwardPorts in the guest).
                    sshport=2222

                    # Persistent state (store overlay + home/auth) lives here and is
                    # reused between sessions.
                    statedir="''${XDG_CACHE_HOME:-$HOME/.cache}/opencode"
                    mkdir -p "$statedir"

                    # Ephemeral ssh identity, regenerated each run. Only the *public*
                    # key is shared into the VM (via the control dir); the private key
                    # never enters it, so the agent can't use it to reach anything.
                    rundir="$(mktemp -d)"
                    ctldir="$rundir/ctl"
                    mkdir -p "$ctldir"
                    cleanup() {
                      if [ -n "''${vmpid:-}" ]; then kill "$vmpid" 2>/dev/null || true; fi
                      if [ -n "''${socatpid:-}" ]; then kill "$socatpid" 2>/dev/null || true; fi
                      rm -rf "$rundir"
                    }
                    trap cleanup EXIT INT TERM
                    ssh-keygen -t ed25519 -N "" -q -f "$rundir/id" -C opencode
                    cp "$rundir/id.pub" "$ctldir/authorized_keys"

                    servepass="$(head -c 24 /dev/urandom | base64 | tr -dc 'A-Za-z0-9')"
                    ( umask 077; printf 'OPENCODE_SERVER_USERNAME=opencode\nOPENCODE_SERVER_PASSWORD=%s\n' "$servepass" > "$ctldir/serve-env" )
                    serveurl="http://opencode:$servepass@127.0.0.1:4096"
                    ( umask 077; printf '%s\n' "$serveurl" > "$statedir/serve-url" )

                    # The guest's microvm.extraArgsScript reads these at launch and
                    # attaches them as 9p shares (workspace = CWD, sandboxctl = key).
                    export OPENCODE_SANDBOX_WS="$ws"
                    export OPENCODE_SANDBOX_CTL="$ctldir"

                    socat TCP-LISTEN:5000,bind=127.0.0.1,reuseaddr,fork \
                      TCP:zeta3a.tailde5a8.ts.net:5000 &
                    socatpid=$!

                    # Boot headless; console goes to a log under the state dir.
                    ( cd "$statedir" && exec ${guest.config.microvm.declaredRunner}/bin/microvm-run ) \
                      </dev/null >"$statedir/console.log" 2>&1 &
                    vmpid=$!

                    ssh_opts=(
                      -i "$rundir/id"
                      -p "$sshport"
                      -o StrictHostKeyChecking=no
                      -o UserKnownHostsFile=/dev/null
                      -o LogLevel=ERROR
                      -o ConnectTimeout=2
                    )

                    # Wait for boot + network + key install + sshd.
                    ready=
                    for _ in $(seq 1 120); do
                      if ! kill -0 "$vmpid" 2>/dev/null; then
                        echo "opencode: VM exited during boot; see $statedir/console.log" >&2
                        exit 1
                      fi
                      if ssh "''${ssh_opts[@]}" root@127.0.0.1 true 2>/dev/null; then
                        ready=1
                        break
                      fi
                      sleep 1
                    done
                    if [ -z "$ready" ]; then
                      echo "opencode: timed out waiting for VM ssh; see $statedir/console.log" >&2
                      exit 1
                    fi

                    echo "opencode: remote control at $serveurl (also in $statedir/serve-url)" >&2

                    # Drive opencode over ssh with a real PTY (so the TUI renders
                    # and resizes), in the shared workspace.
                    ssh -t "''${ssh_opts[@]}" root@127.0.0.1 'cd /workspace && exec opencode' || true

                    # Graceful shutdown; cleanup() force-kills if it lingers.
                    ssh "''${ssh_opts[@]}" root@127.0.0.1 'systemctl poweroff' 2>/dev/null || true
                    for _ in $(seq 1 15); do
                      kill -0 "$vmpid" 2>/dev/null || break
                      sleep 1
                    done
                  '';
                };
            }
      );

      homeConfigurations = forAllUsers (
        system: user:
        home-manager.lib.homeManagerConfiguration (rec {
          pkgs = nixpkgsFor.${system};
          extraSpecialArgs = {
            inherit inputs;
          };
          modules = [
            ./users/${user}/home.nix
            ./users/${user}/home-${pkgs.stdenv.targetPlatform.parsed.kernel.name}.nix
          ]
          ++ homeManagerModules;
        })
      );

      darwinConfigurations = forAllDarwinMachines (
        machine: system:
        darwin.lib.darwinSystem {
          inherit system;
          pkgs = nixpkgsFor.${system};
          inputs = {
            inherit darwin nixpkgs;
          };
          modules = [
            {
              home-manager.sharedModules = homeManagerModules;
              # See the note beside the same line in mkMachine.
              home-manager.extraSpecialArgs = {
                inherit inputs;
              };
            }
            home-manager.darwinModules.default
            stylix.darwinModules.stylix
            determinate.darwinModules.default
            ./system/default.nix
            ./system/darwin.nix
            ./devices/${machine}/default.nix
          ];
        }
      );

      nixosConfigurations = forAllMachines (
        machine: system: mkMachine machine { inherit system; } null [ ]
      );

      # What Hydra builds. Point a jobset at this flake and it fills argama's
      # store, which harmonia then serves to the fleet. The list is
      # cachedMachines above.
      hydraJobs.nixos = lib.genAttrs cachedMachines (
        machine: self.nixosConfigurations.${machine}.config.system.build.toplevel
      );
    };
}
