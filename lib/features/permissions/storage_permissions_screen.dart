import 'package:material_ui/material_ui.dart';
import '../../core/l10n/app_localizations.dart';
import '../../core/services/saf_bridge.dart';

/// Explains and manages Android storage access:
/// * SAF document picker (no runtime permission needed) for editing originals.
/// * Optional "All files access" (Android 11+) or legacy storage permission
///   (Android 6–10) for the shared Download/STKPadWorkspace folder.
class StoragePermissionsScreen extends StatefulWidget {
  const StoragePermissionsScreen({
    super.key,
    this.bridge = const SafBridge(),
  });

  final SafBridge bridge;

  @override
  State<StoragePermissionsScreen> createState() =>
      _StoragePermissionsScreenState();
}

class _StoragePermissionsScreenState extends State<StoragePermissionsScreen>
    with WidgetsBindingObserver {
  StorageAccessStatus? _status;
  bool _working = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refresh();
    }
  }

  Future<void> _refresh() async {
    if (!widget.bridge.supportsStoragePermissions) {
      if (mounted) setState(() => _status = StorageAccessStatus.granted);
      return;
    }
    try {
      final status = await widget.bridge.storageStatus();
      if (mounted) setState(() => _status = status);
    } catch (_) {
      if (mounted) setState(() => _status = StorageAccessStatus.granted);
    }
  }

  Future<void> _grant() async {
    final status = _status;
    if (status == null || _working) return;
    setState(() => _working = true);
    try {
      if (status.needsAllFilesAccess) {
        await widget.bridge.openAllFilesAccessSettings();
      } else if (status.needsLegacyPermission) {
        await widget.bridge.requestLegacyPermissions();
      }
    } catch (_) {
      // Status refresh below reflects the real state.
    } finally {
      if (mounted) setState(() => _working = false);
    }
    await _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final status = _status;
    final granted = status?.isGranted ?? false;
    final needsAllFiles = status?.needsAllFilesAccess ?? true;

    return Scaffold(
      appBar: AppBar(title: Text(l10n.tr('permissions.title'))),
      body: SafeArea(
        top: false,
        child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Icon(
                    granted
                        ? Icons.verified_user_outlined
                        : Icons.folder_shared_outlined,
                    color: granted ? scheme.primary : scheme.error,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l10n.tr(granted
                              ? 'permissions.statusGranted'
                              : 'permissions.statusDenied'),
                          style: theme.textTheme.titleMedium,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          l10n.tr('permissions.subtitle'),
                          style: theme.textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(l10n.tr('permissions.reason'), style: theme.textTheme.bodyMedium),
          const SizedBox(height: 12),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.folder_outlined),
                  title: Text(
                    l10n.tr(needsAllFiles
                        ? 'permissions.allFiles'
                        : 'permissions.legacy'),
                  ),
                  subtitle: Text(
                    l10n.tr(needsAllFiles
                        ? 'permissions.allFilesDesc'
                        : 'permissions.legacyDesc'),
                  ),
                  trailing: Icon(
                    granted ? Icons.check_circle_outline : Icons.block,
                    color: granted ? scheme.primary : scheme.error,
                  ),
                ),
                const Divider(),
                ListTile(
                  leading: const Icon(Icons.description_outlined),
                  title: Text(l10n.tr('permissions.safTitle')),
                  subtitle: Text(l10n.tr('permissions.safDesc')),
                  trailing: Icon(
                    Icons.check_circle_outline,
                    color: scheme.primary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          if (!granted) ...[
            FilledButton.icon(
              onPressed: _working ? null : _grant,
              icon: const Icon(Icons.lock_open_rounded),
              label: Text(l10n.tr('permissions.grant')),
            ),
            const SizedBox(height: 8),
          ],
          OutlinedButton.icon(
            onPressed: _refresh,
            icon: const Icon(Icons.refresh_rounded),
            label: Text(l10n.tr('permissions.refresh')),
          ),
        ],
      ),
      ),
    );
  }
}

/// Shows a one-time explanation dialog on Android when direct storage access
/// is missing. Granting opens the system permission prompt (Android 6–10) or
/// the system "All files access" screen (Android 11+). Returns true if the
/// user chose to grant.
Future<bool> showStoragePermissionPrompt(
  BuildContext context,
  SafBridge bridge,
) async {
  if (!bridge.supportsStoragePermissions) return false;
  StorageAccessStatus status;
  try {
    status = await bridge.storageStatus();
  } catch (_) {
    return false;
  }
  if (status.isGranted || !context.mounted) return false;

  final l10n = AppLocalizations.of(context);
  final action = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      icon: const Icon(Icons.folder_shared_outlined),
      title: Text(l10n.tr('permissions.promptTitle')),
      content: Text(l10n.tr('permissions.promptBody')),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, 'later'),
          child: Text(l10n.tr('permissions.later')),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, 'grant'),
          child: Text(l10n.tr('permissions.grant')),
        ),
      ],
    ),
  );
  if (action != 'grant') return false;
  try {
    if (status.needsAllFilesAccess) {
      await bridge.openAllFilesAccessSettings();
    } else if (status.needsLegacyPermission) {
      await bridge.requestLegacyPermissions();
    }
    return true;
  } catch (_) {
    return false;
  }
}
