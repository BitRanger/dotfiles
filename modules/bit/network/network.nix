{
  bit.network.network = {
    nixos = {
      networking.networkmanager.enable = true;
      networking.networkmanager.wifi.powersave = true;
      networking.firewall.enable = false;
    };
  };
}
