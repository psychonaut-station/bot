{
  lib,
  bun2nix,
  version ? "dirty",
  ...
}: let
  src = lib.fileset.toSource {
    root = ../.;
    fileset = lib.fileset.gitTracked ../.;
  };
  inherit (builtins.fromJSON (builtins.readFile ../package.json)) module;
in
  bun2nix.writeBunApplication {
    pname = "psychonaut-bot";
    inherit version src;

    dontUseBunBuild = true;
    dontUseBunCheck = true;

    startScript = ''
      exec bun ${module}
    '';

    bunDeps = bun2nix.fetchBunDeps {
      bunNix = ./bun.nix;
    };

    inherit module;

    meta.mainProgram = "psychonaut-bot";
  }
