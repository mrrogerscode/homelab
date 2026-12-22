{
  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-26.05";
    disko = {
      url = "github:nix-community/disko";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nixie = {
      url = "github:khuedoan/nixie/master";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    {
      nixpkgs,
      disko,
      nixie,
      ...
    }:
    {
      checks.x86_64-linux.network = import ./tests/network.nix { inherit nixpkgs; };

      nixosConfigurations = import ./. {
        inherit nixpkgs disko nixie;
        hosts = builtins.fromJSON (builtins.readFile ./hosts.json);
        cluster = builtins.fromJSON (builtins.readFile ./cluster.json);
      };
    };
}
