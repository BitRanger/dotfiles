{ inputs, ... }:
{
  flake-file.inputs.x-plymouth.url = "github:x-tech-laboratories/X-Plymouth";

  bit.core.boot = {
    nixos = {
      imports = [
        inputs.x-plymouth.nixosModules.default
      ];

      x-plymouth = {
        enable = true;
        variant = "dark";
      };

      boot = {
        loader = {
          systemd-boot.enable = true;
          efi.canTouchEfiVariables = true;
          timeout = 0; # hides systemd boot menu by default, hold space to show menu
        };

        # hide console output by default
        consoleLogLevel = 3;
        kernelParams = [
          "quiet"
          "udev.log_level=3"
          "rd.udev.log_level=3"
          "rd.systemd.show_status=auto"
        ];
      };
    };
  };
}
