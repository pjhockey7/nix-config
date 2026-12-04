# `nix-shell` (no arguments) drops you into a shell holding the tools that
# maintain this repo — currently just nixtamal, which owns ./nix/tamal.
#
#   nix-shell --run 'nixtamal refresh'
#
# It takes nixtamal from the *pinned* nixpkgs rather than `<nixpkgs>`, which is
# why the README's old `nix-shell -p nixtamal` is gone: `-p` resolves against
# the system channel, and a stable channel (25.11) has no nixtamal at all.
{ system ? builtins.currentSystem }:

let
  inputs = import ./nix/tamal { inherit system; };
  pkgs = import inputs.nixpkgs { inherit system; };
in
pkgs.mkShellNoCC {
  packages = [ pkgs.nixtamal ];
}
