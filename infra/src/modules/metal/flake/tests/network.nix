{ nixpkgs }:

let
  system = "x86_64-linux";
  inherit (nixpkgs) lib;
  network = {
    prefix_length = 24;
    gateway = "10.100.121.1";
  };
  hostConfig = {
    ip = "10.100.121.11";
    mac_address = "02:00:00:00:00:01";
  };
  evaluate =
    network:
    (lib.nixosSystem {
      inherit system;
      specialArgs = {
        inherit network hostConfig;
      };
      modules = [ ../profiles/network.nix ];
    }).config;
  flat = (evaluate network).systemd.network;
  untagged = (evaluate (network // { vlan_id = null; })).systemd.network;
  tagged =
    (evaluate (
      network
      // {
        vlan_id = 121;
        dns = [ "10.100.121.1" ];
      }
    )).systemd.network;
  failures = lib.runTests {
    testTaggedNetwork = {
      expr = {
        inherit (tagged.netdevs."10-vlan") netdevConfig vlanConfig;
        uplink = {
          inherit (tagged.networks."10-uplink") address gateway dns;
          inherit (tagged.networks."10-uplink".matchConfig) MACAddress Kind;
          inherit (tagged.networks."10-uplink".networkConfig)
            VLAN
            DHCP
            IPv6AcceptRA
            LinkLocalAddressing
            ;
        };
        vlan = {
          inherit (tagged.networks."20-vlan")
            address
            gateway
            dns
            networkConfig
            ;
          inherit (tagged.networks."20-vlan".matchConfig) Name;
        };
      };
      expected = {
        netdevConfig = {
          Kind = "vlan";
          Name = "vlan121";
        };
        vlanConfig.Id = 121;
        uplink = {
          address = [ ];
          gateway = [ ];
          dns = [ ];
          MACAddress = "02:00:00:00:00:01";
          Kind = "!vlan";
          VLAN = [ "vlan121" ];
          DHCP = "no";
          IPv6AcceptRA = false;
          LinkLocalAddressing = "no";
        };
        vlan = {
          Name = "vlan121";
          address = [ "10.100.121.11/24" ];
          gateway = [ "10.100.121.1" ];
          dns = [ "10.100.121.1" ];
          networkConfig = {
            DHCP = "ipv6";
            IPv6AcceptRA = true;
            KeepConfiguration = "static";
          };
        };
      };
    };
    testUntaggedNetwork = {
      expr = {
        inherit (flat) netdevs;
        networks = builtins.attrNames flat.networks;
        inherit (flat.networks."10-uplink")
          address
          gateway
          dns
          networkConfig
          ;
      };
      expected = {
        netdevs = { };
        networks = [ "10-uplink" ];
        address = [ "10.100.121.11/24" ];
        gateway = [ "10.100.121.1" ];
        dns = [
          "8.8.8.8"
          "1.1.1.1"
        ];
        networkConfig = {
          DHCP = "ipv6";
          IPv6AcceptRA = true;
          KeepConfiguration = "static";
        };
      };
    };
    testNullVlanIsUntagged = {
      expr = {
        inherit (untagged) netdevs;
        networks = builtins.attrNames untagged.networks;
        inherit (untagged.networks."10-uplink")
          address
          gateway
          dns
          networkConfig
          ;
      };
      expected = {
        inherit (flat) netdevs;
        networks = builtins.attrNames flat.networks;
        inherit (flat.networks."10-uplink")
          address
          gateway
          dns
          networkConfig
          ;
      };
    };
    testVlanValidation = {
      expr =
        map
          (
            vlan_id:
            lib.all (entry: entry.assertion) (
              (import ../profiles/network.nix {
                inherit lib hostConfig;
                network = network // {
                  inherit vlan_id;
                };
              }).assertions
            )
          )
          [
            null
            1
            121
            4094
            0
            4095
            1.5
            "121"
          ];
      expected = [
        true
        true
        true
        true
        false
        false
        false
        false
      ];
    };
  };
in
assert lib.assertMsg (failures == [ ]) (builtins.toJSON failures);
nixpkgs.legacyPackages.${system}.runCommand "network-tests" { } ''
  touch "$out"
''
