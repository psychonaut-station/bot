{
  description = "psychonaut-bot";

  nixConfig = {
    extra-substituters = [
      "https://nix-community.cachix.org"
    ];
    extra-trusted-public-keys = [
      "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
    ];
  };

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-26.05";
    bun2nix = {
      url = "github:nix-community/bun2nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = {
    self,
    nixpkgs,
    bun2nix,
    ...
  }: let
    inherit (nixpkgs) lib;
    systems = ["x86_64-linux" "aarch64-linux"];
    forAllSystems = lib.genAttrs systems;

    buildTest = forAllSystems (system: {
      package-build = self.packages.${system}.default;
    });
    # NixOS VM tests need KVM, which only the x86_64 CI runner has
    moduleTest.x86_64-linux = {
      module = import ./tests/module.nix {
        pkgs = nixpkgs.legacyPackages.x86_64-linux;
        module = self.nixosModules.default;
      };
    };
  in {
    packages = forAllSystems (system: {
      default = nixpkgs.legacyPackages.${system}.callPackage ./package.nix {
        bun2nix = bun2nix.packages.${system}.default;
        version = self.shortRev or self.dirtyShortRev or "dirty";
      };
    });

    nixosModules.default = {
      lib,
      pkgs,
      ...
    }: {
      imports = [./module.nix];
      services.psychonaut-bot.package = lib.mkDefault self.packages.${pkgs.stdenv.hostPlatform.system}.default;
    };

    checks = lib.foldl' lib.recursiveUpdate {} [buildTest moduleTest];
  };
}
