{
  bit.network.tailscale =
    { user, ... }:
    {
      nixos = {
        services.tailscale = {
          enable = true;
          extraSetFlags = [ "--operator=${user.userName}" ];
        };
      };
      homeManager = {
        services.trayscale.enable = true;
      };
    };
}
