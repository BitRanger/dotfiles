{ den, bit, ... }:
{
  den.aspects.roles.workstation.includes = [
    bit.desktop.kde
    bit.desktop.sddm
    bit.desktop.fonts
    #bit.desktop.niri
    #bit.desktop.umbriel
    #bit.desktop.stylix
    bit.hardware.audio
    bit.hardware.bluetooth
    bit.network.network
    bit.network.globalprotect-openconnect
    bit.hardware.bluetooth
    bit.browsers.zen-browser
    bit.browsers.helium
    bit.messaging.vesktop
    bit.messaging.nixcord
    bit.messaging.whatsapp
    bit.music.spotify
    bit.apps.lunatask
    bit.apps.proton-pass
    bit.apps.localsend
    bit.apps.evolution
    bit.apps.syncthing
    bit.apps.flstudio
  ];
}
