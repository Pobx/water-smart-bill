import 'package:app/core/config/app_config.dart';
import 'package:app/shared/ui/tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

const MethodChannel _versionChannel =
    MethodChannel('th.go.watersmartbill/bluetooth_printer');

/// Formats SemVer version with optional `(env: <env>)` suffix for non-prod builds.
///
/// Examples:
/// - `staging` -> `v1.1.1(env: staging)`
/// - `dev`     -> `v1.1.1(env: dev)`
/// - `prod`    -> `v1.1.1`
String formatMobileVersionLabel(String version, String appEnv) {
  final cleanVer = version.replaceFirst(RegExp(r'^[vV]'), '').trim();
  final ver = cleanVer.isEmpty ? '1.1.1' : cleanVer;
  final cleanEnv = appEnv.trim();
  final lower = cleanEnv.toLowerCase();
  if (cleanEnv.isEmpty || lower == 'prod' || lower == 'production') {
    return 'v$ver';
  }
  return 'v$ver(env: $cleanEnv)';
}

/// Displays the mobile application's Semantic Version (`vMAJOR.MINOR.PATCH`)
/// and non-production environment badge cleanly in screen footers.
class AppVersionFooter extends StatefulWidget {
  const AppVersionFooter({super.key});

  @override
  State<AppVersionFooter> createState() => _AppVersionFooterState();
}

class _AppVersionFooterState extends State<AppVersionFooter> {
  String _version = AppConfig.appVersion;

  @override
  void initState() {
    super.initState();
    _loadNativeVersion();
  }

  Future<void> _loadNativeVersion() async {
    try {
      final res = await _versionChannel.invokeMapMethod<String, dynamic>(
        'getAppVersion',
      );
      if (!mounted || res == null) return;
      final v = res['version']?.toString().trim();
      if (v != null && v.isNotEmpty) {
        setState(() => _version = v);
      }
    } catch (_) {
      // Fallback to compile-time AppConfig values in tests/non-Android platforms.
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppColorTokens.of(context);
    final label = formatMobileVersionLabel(_version, AppConfig.appEnv);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
      child: Center(
        child: Text(
          label,
          key: const Key('app_version_footer'),
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: tokens.mutedForeground,
                fontSize: 12,
              ),
        ),
      ),
    );
  }
}
