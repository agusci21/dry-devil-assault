import 'package:dry_devil/modules/bettercap/entities/bettercap_host.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_interface.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_parameters.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_plan.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_plan_draft.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_technique.dart';

BettercapHost testHost({
  String mac = 'aa:bb:cc:dd:ee:01',
  String? ipv4 = '192.168.1.20',
  String? hostname = 'host-20',
}) {
  return BettercapHost(mac: mac, ipv4: ipv4, hostname: hostname);
}

BettercapInterface testInterface({
  String name = 'eth0',
  String ipv4 = '192.168.1.10',
}) {
  return BettercapInterface(
    name: name,
    ipv4: ipv4,
    prefixLength: 24,
    mac: 'b8:27:eb:12:34:56',
    isDefault: true,
  );
}

BettercapPlan testPlan({
  String id = '20261030-120000-abcd',
  String interfaceName = 'eth0',
  List<BettercapRunTarget>? targets,
  Set<BettercapTechnique> techniques = const {BettercapTechnique.arpSpoof},
  int durationMinutes = 5,
  ArpSpoofOptions arp = const ArpSpoofOptions(),
  NetSniffOptions sniff = const NetSniffOptions(),
  DnsSpoofOptions dns = const DnsSpoofOptions(),
  ProxyOptions http = ProxyOptions.httpDefaults,
  ProxyOptions https = ProxyOptions.httpsDefaults,
  bool exportEvents = false,
  DateTime? createdAt,
  String? interfaceIpv4 = '192.168.1.10',
  String? gatewayIpv4 = '192.168.1.1',
}) {
  return BettercapPlan(
    id: id,
    interfaceName: interfaceName,
    targets:
        targets ??
        [
          BettercapRunTarget.fromHost(
            testHost(mac: 'aa:bb:cc:dd:ee:02', ipv4: '192.168.1.30'),
          ),
          BettercapRunTarget.fromHost(
            testHost(mac: 'aa:bb:cc:dd:ee:01', ipv4: '192.168.1.20'),
          ),
        ],
    techniques: techniques,
    durationMinutes: durationMinutes,
    arp: arp,
    sniff: sniff,
    dns: dns,
    http: http,
    https: https,
    exportEvents: exportEvents,
    createdAt: createdAt ?? DateTime(2026, 10, 30, 12),
    interfaceIpv4: interfaceIpv4,
    gatewayIpv4: gatewayIpv4,
  );
}

BettercapPlanDraft testDraft({
  String? interfaceName = 'eth0',
  int durationMinutes = 5,
  Set<BettercapTechnique> techniques = const {BettercapTechnique.arpSpoof},
  ArpSpoofOptions arp = const ArpSpoofOptions(),
  NetSniffOptions sniff = const NetSniffOptions(),
  DnsSpoofOptions dns = const DnsSpoofOptions(),
  ProxyOptions http = ProxyOptions.httpDefaults,
  ProxyOptions https = ProxyOptions.httpsDefaults,
  bool exportEvents = false,
}) {
  return BettercapPlanDraft(
    interfaceName: interfaceName,
    durationMinutes: durationMinutes,
    techniques: techniques,
    arp: arp,
    sniff: sniff,
    dns: dns,
    http: http,
    https: https,
    exportEvents: exportEvents,
  );
}
