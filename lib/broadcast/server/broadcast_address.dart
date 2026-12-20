import 'dart:io';

/// An empty host selects the automatically detected network address.
/// The local server currently listens on IPv4.
String? normalizeBroadcastHost(String input) {
  final host = input.trim().toLowerCase();
  if (host.isEmpty) return '';

  final address = InternetAddress.tryParse(host);
  if (address != null) {
    return address.type == InternetAddressType.IPv4 &&
            address.address != '0.0.0.0'
        ? address.address
        : null;
  }

  // Reject malformed numeric addresses and URL components such as schemes,
  // paths, ports and user info. DNS names may contain multiple labels.
  if (host.length > 253 || RegExp(r'^[0-9.]+$').hasMatch(host)) return null;
  final label = RegExp(r'^[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?$');
  return host.split('.').every(label.hasMatch) ? host : null;
}

Uri broadcastEndpoint(String host, int port, String path) =>
    Uri(scheme: 'http', host: host, port: port, path: path);

/// Returns usable IPv4 addresses, preferring ordinary LAN adapters over
/// virtual adapters. All detected addresses remain available for selection.
Future<List<String>> discoverBroadcastAddresses() async {
  final interfaces = await NetworkInterface.list(
    type: InternetAddressType.IPv4,
  );
  final virtualAdapter = RegExp(
    r'vethernet|virtual|vmware|vbox|docker|wsl|vpn|tunnel|tailscale|zerotier',
    caseSensitive: false,
  );
  final lan = <String>[];
  final virtual = <String>[];
  for (final interface in interfaces) {
    final target = virtualAdapter.hasMatch(interface.name) ? virtual : lan;
    for (final address in interface.addresses) {
      if (!address.isLoopback && address.address != '0.0.0.0') {
        target.add(address.address);
      }
    }
  }
  return {...lan, ...virtual}.toList(growable: false);
}
