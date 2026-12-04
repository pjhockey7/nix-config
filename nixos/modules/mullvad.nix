{ ... }: {
  # Mullvad VPN. `mullvad` (the daemon + `mullvad` CLI + `mullvad-exclude`)
  # and `mullvad-vpn` (the Electron GUI) are separate packages in nixpkgs
  # now, so the GUI is its own option rather than a `package` override —
  # setting `package = pkgs.mullvad-vpn` trips an assertion about the
  # closure carrying no daemon.
  services.mullvad-vpn = {
    enable = true;
    gui.enable = true;

    # enableEarlyBootBlocking is deliberately left off. It installs a oneshot
    # that slams the firewall shut before basic.target so nothing can leak
    # while the network comes up — which is what Mullvad ships on the distros
    # they support, but it assumes they own the network stack. This host
    # brings up its links with systemd-networkd + iwd (see
    # ../framework/configuration.nix), and that is the "custom network
    # configuration" the NixOS module warns the option conflicts with: the
    # blocker is ordered before networkd, so a failure there strands the
    # machine with no route and no VPN. The daemon still applies its own
    # kill switch once it is up; this only gives up the boot-window gap.
  };

  # The daemon needs /dev/net/tun to exist before it can bring a tunnel up.
  # The module already adds this (boot.kernelModules = [ "tun" ]) — restated
  # here only because it is the first thing to check if a connect attempt
  # fails with a tunnel-device error.
  #
  # DNS goes through systemd-resolved, which this host already runs because
  # networking.useNetworkd pulls it in. Mullvad prefers resolved over
  # writing resolv.conf itself, so there is nothing to configure.
}
