import 'package:app/core/config/app_config.dart';
import 'package:app/shared/ui/tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

const MethodChannel _versionChannel =
    MethodChannel('th.go.watersmartbill/bluetooth_printer');

/// Displays the mobile application's Semantic Version (`vMAJOR.MINOR.PATCH`)
/// and optional CI build number cleanly in screen footers.
class AppVersionFooter extends StatefulWidget {
  const AppVersionFooter({super.key});

  @override
  State<AppVersionFooter> createState() => _AppVersionFooterState();
}

class _AppVersionFooterState extends State<AppVersionFooter> {
  String _version = AppConfig.appVersion;
  String _buildNumber = AppConfig.appBuildNumber;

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
      final b = res['buildNumber']?.toString().trim();
      setState(() {
        if (v != null && v.isNotEmpty) _version = v;
        if (b != null && b.isNotEmpty) _buildNumber = b;
      });
    } catch (_) {
      // Fallback to compile-time AppConfig values in tests/non-Android platforms.
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppColorTokens.of(context);
    final label = _buildNumber.isNotEmpty
        ? 'Water Smart Bill v$_version (build $_buildNumber)'
        : 'Water Smart Bill v$_version';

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
