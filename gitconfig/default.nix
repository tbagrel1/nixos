{ lib, pkgs, writeText, mutate }:
let
  aliases = writeText "gitconfig-aliases" (lib.generators.toGitINI {
    # Git appends ` "$@"` to shell aliases called with arguments, so the trailing
    # newline of multi-line strings must go for it to land on the `f` call line
    alias = lib.mapAttrs (_: lib.removeSuffix "\n") (import ./aliases.nix { inherit pkgs; });
  });
in
{
  default = mutate ./gitconfig {
    gitignore = ./gitignore;
    inherit aliases;
  };
  tweag = mutate ./gitconfig-tweag {};
}
