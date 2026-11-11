import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/integrations/audit_tools/audit_tool_platform.dart';

void main() {
  test('maps Debian architectures to release assets', () {
    const resolver = AuditToolPlatformResolver();
    expect(resolver.fromUnameMachine('x86_64'), AuditToolPlatform.amd64);
    expect(resolver.fromUnameMachine('amd64'), AuditToolPlatform.amd64);
    expect(resolver.fromUnameMachine('aarch64'), AuditToolPlatform.arm64);
    expect(resolver.fromUnameMachine('arm64'), AuditToolPlatform.arm64);
    expect(resolver.fromUnameMachine('armv7l'), AuditToolPlatform.armv7);
    expect(resolver.fromUnameMachine('armv6l'), AuditToolPlatform.armv7);
    expect(resolver.fromUnameMachine('riscv64'), isNull);
  });

  test('chooses the correct ProjectDiscovery asset suffixes', () {
    expect(AuditToolPlatform.amd64.nucleiAssetSuffix, 'amd64');
    expect(AuditToolPlatform.arm64.nucleiAssetSuffix, 'arm64');
    expect(AuditToolPlatform.armv7.nucleiAssetSuffix, 'arm');
    expect(AuditToolPlatform.amd64.naabuAssetSuffix, 'amd64');
    expect(AuditToolPlatform.arm64.naabuAssetSuffix, 'arm64');
    expect(AuditToolPlatform.armv7.naabuAssetSuffix, 'armv7_musl');
  });
}
