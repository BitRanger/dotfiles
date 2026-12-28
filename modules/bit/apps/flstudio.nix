{
  bit.apps.flstudio = {
    nixos = { pkgs, ... }: {
      environment.systemPackages = with pkgs; [
        (bottles.override { removeWarningPopup = true; })
      ];
    };
  };
}
