{
  lib,
  runCommand,
  bun2nix,
  version ? "dirty",
  ...
}: let
  src = lib.fileset.toSource {
    root = ../.;
    fileset = lib.fileset.gitTracked ../.;
  };
  lockSrc = lib.fileset.toSource {
    root = ../.;
    fileset = lib.fileset.unions [../bun.lock ../package.json];
  };
  bunNix = runCommand "bun.nix" {nativeBuildInputs = [bun2nix];} ''
    cd ${lockSrc}
    bun2nix -o $out
  '';
in
  bun2nix.writeBunApplication {
    pname = "psychonaut-bot";
    inherit version src;

    dontUseBunBuild = true;
    dontUseBunCheck = true;

    startScript = ''
      exec bun src/index.ts
    '';

    bunDeps = bun2nix.fetchBunDeps {
      inherit bunNix;
    };

    meta.mainProgram = "psychonaut-bot";
  }
