{
  hostConfig,
  network,
  lib,
  ...
}:

let
  vlanId = network.vlan_id or null;
  tagged = vlanId != null;
  interface = "vlan${toString vlanId}";
  resolvers = network.dns or [ ];
  addresses = {
    address = [ "${hostConfig.ip}/${toString network.prefix_length}" ];
    gateway = [ network.gateway ];
    dns =
      if resolvers != [ ] then
        resolvers
      else
        [
          "8.8.8.8"
          "1.1.1.1"
        ];
    dhcpV6Config = lib.optionalAttrs (resolvers != [ ]) { UseDNS = false; };
    ipv6AcceptRAConfig = lib.optionalAttrs (resolvers != [ ]) { UseDNS = false; };
    networkConfig = {
      DHCP = "ipv6";
      IPv6AcceptRA = true;
      KeepConfiguration = "static";
    };
  };
in
{
  assertions = [
    {
      assertion = !tagged || (builtins.isInt vlanId && vlanId >= 1 && vlanId <= 4094);
      message = "network.vlan_id must be an integer between 1 and 4094, or null for untagged networking.";
    }
  ];

  networking = {
    useDHCP = false;
    useNetworkd = true;
  };

  systemd.network = {
    netdevs = lib.optionalAttrs tagged {
      "10-vlan" = {
        netdevConfig = {
          Kind = "vlan";
          Name = interface;
        };
        vlanConfig.Id = vlanId;
      };
    };
    networks = {
      "10-uplink" = {
        matchConfig = {
          MACAddress = hostConfig.mac_address;
        }
        // lib.optionalAttrs tagged {
          # VLAN interfaces inherit the parent's MAC address.
          Kind = "!vlan";
        };
      }
      // (
        if tagged then
          {
            linkConfig.RequiredForOnline = "carrier";
            networkConfig = {
              VLAN = [ interface ];
              DHCP = "no";
              IPv6AcceptRA = false;
              LinkLocalAddressing = "no";
            };
          }
        else
          addresses
      );
    }
    // lib.optionalAttrs tagged {
      "20-vlan" = addresses // {
        matchConfig.Name = interface;
      };
    };
  };
}
