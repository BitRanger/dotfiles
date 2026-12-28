{ inputs, ... }:
{
  flake-file.inputs.disko = {
    url = "github:nix-community/disko";
    inputs.nixpkgs.follows = "nixpkgs";
  };

  bit.core.disko =
    { host, ... }:
    {
      nixos =
        { host, ... }:
        {
          imports = [
            inputs.disko.nixosModules.disko
          ];

          # ----------------------------------------------------------------------
          # Disko storage configuration
          # ----------------------------------------------------------------------

          disko.devices = {
            disk = {
              main = {
                type = "disk";

                device = "/dev/disk/by-id/${host.hardware.disk.id}";

                content = {
                  type = "gpt";

                  partitions = {
                    # --------------------------------------------------------------
                    # EFI System Partition
                    # --------------------------------------------------------------

                    ESP = {
                      size = "1G";
                      type = "EF00";

                      content = {
                        type = "filesystem";
                        format = "vfat";

                        mountpoint = "/boot";

                        mountOptions = [
                          "umask=0077"
                        ];
                      };
                    };

                    # --------------------------------------------------------------
                    # Root partition (btrfs)
                    # --------------------------------------------------------------

                    root = {
                      size = host.hardware.disk.main-partition-size;

                      content = {
                        type = "btrfs";

                        extraArgs = [
                          "-f"
                        ];

                        subvolumes = {
                          # ------------------------------------------------------
                          # Root
                          # ------------------------------------------------------

                          "/root" = {
                            mountpoint = "/";

                            mountOptions = [
                              "compress=zstd"
                              "noatime"
                            ];
                          };

                          # ------------------------------------------------------
                          # Home
                          # ------------------------------------------------------

                          "/home" = {
                            mountpoint = "/home";

                            mountOptions = [
                              "compress=zstd"
                              "noatime"
                            ];
                          };

                          # ------------------------------------------------------
                          # Nix
                          # ------------------------------------------------------

                          "/nix" = {
                            mountpoint = "/nix";

                            mountOptions = [
                              "compress=zstd"
                              "noatime"
                            ];
                          };

                          # ------------------------------------------------------
                          # Swap
                          # ------------------------------------------------------

                          "/swap" = {
                            mountpoint = "/.swapvol";

                            swap.swapfile.size = host.hardware.ram;
                          };
                        };
                      };
                    };
                  };
                };
              };
            };
          };
        };
    };
}
