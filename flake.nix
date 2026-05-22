{
  description = "Bazel Spotlight talk — build toolchain";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";

  outputs = { self, nixpkgs }: {
    devShells.x86_64-linux.default =
      let pkgs = nixpkgs.legacyPackages.x86_64-linux;
      in pkgs.mkShell {
        packages = with pkgs; [
          just
          pandoc
          pandoc-plantuml-filter
          plantuml
          pnpm
          watchexec
        ];
      };
  };
}
