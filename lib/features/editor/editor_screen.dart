import 'dart:async';
import 'dart:isolate';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:stkpad_core/stkpad_core.dart' show EditingOps;
import '../../core/constants/app_brand.dart';
import '../../core/diagnostics/diagnostics_engine.dart';
import '../../core/encoding/text_encodings.dart';
import '../../core/formatters/code_formatters.dart';
import '../../core/l10n/app_localizations.dart';
import '../../core/l10n/app_settings_controller.dart';
import '../../core/models/editor_tab.dart';
import '../../core/models/toolbar_custom_symbol.dart';
import '../../core/services/workspace_controller.dart';
import '../../core/snippets/code_snippets.dart';
import '../../core/syntax/language_spec.dart';
import '../../core/theme/app_themes.dart';
import '../about/about_screen.dart';
import '../devtools/dev_tools_sheet.dart';
import '../diff/diff_screen.dart';
import '../palette/command_palette_sheet.dart';
import '../files/file_browser_screen.dart';
import '../files/saf_tree_screen.dart';
import '../permissions/storage_permissions_screen.dart';
import '../preview/preview_screen.dart';
import '../search/find_replace_sheet.dart';
import '../settings/settings_screen.dart';
import 'widgets/custom_symbol_dialog.dart';
import 'widgets/dev_toolbar.dart';
import 'widgets/tab_bar_strip.dart';

/// Trailing end of the leading window shown when a background isolate is
/// unavailable for a very large document. Prefers a complete-line boundary.
String _diagnosticsWindow(String text) {
  const cap = DiagnosticsEngine.largeFileThreshold;
  if (text.length <= cap) return text;
  final cut = text.lastIndexOf('\n', cap);
  return text.substring(0, cut > 0 ? cut + 1 : cap);
}

/// Analyses [text] for [language]. Very large documents run in a background
/// isolate so typing stays responsive; if the isolate cannot start, the scan
/// degrades to the leading visible window instead of blocking or crashing.
Future<DiagnosticsResult> _analyzeDiagnostics(
  CodeLanguage language,
  String text,
) async {
  if (text.length <= DiagnosticsEngine.largeFileThreshold) {
    return DiagnosticsEngine.analyze(language, text);
  }
  try {
    return await Isolate.run(() => DiagnosticsEngine.analyze(language, text));
  } catch (_) {
    return DiagnosticsEngine.analyze(language, _diagnosticsWindow(text));
  }
}

/// Main STKPad++ Phase 3 multi-tab IDE screen.
/// Includes inline code folding, smart auto-indent, auto-close pairs, pinch-to-zoom,
/// active search highlights, line-ending converter, customizable dev toolbar, and snippets.
class EditorScreen extends StatefulWidget {
  const EditorScreen({super.key});

  @override
  State<EditorScreen> createState() => _EditorScreenState();
}

class _EditorScreenState extends State<EditorScreen> with WidgetsBindingObserver {
  final ScrollController _editorVerticalCtrl = ScrollController();
  final ScrollController _gutterVerticalCtrl = ScrollController();
  final ScrollController _horizontalCtrl = ScrollController();
  final FocusNode _editorFocus = FocusNode();

  bool _syncingScroll = false;
  bool _applyingAutoEdit = false;
  String _lastObservedText = '';
  String? _activeTabId;
  TextEditingController? _listenedController;
  double _pinchBaseFontSize = 14.0;

  // Live syntax diagnostics for the active tab. Results are keyed by the
  // exact tab/content/language snapshot they were produced for; any edit or
  // tab switch invalidates them immediately and bumps the request id so a
  // late isolate/scanner result can never paint stale markers.
  DiagnosticsResult? _diagnostics;
  String? _diagnosticsTabId;
  String? _diagnosticsText;
  CodeLanguage? _diagnosticsLanguage;
  bool _diagnosticsEnabled = false;
  bool _diagnosticsChecking = false;
  int _diagnosticsRequest = 0;
  Timer? _diagnosticsDebounce;

  void _onActiveControllerChanged() {
    if (mounted) setState(() {});
  }

  void _listenToTab(EditorTab tab) {
    if (_listenedController == tab.controller) return;
    _listenedController?.removeListener(_onActiveControllerChanged);
    _listenedController = tab.controller;
    _listenedController!.addListener(_onActiveControllerChanged);
  }

  static const Map<String, String> _autoPairs = {
    '(': ')',
    '[': ']',
    '{': '}',
    '"': '"',
    "'": "'",
  };

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _editorVerticalCtrl.addListener(() {
      if (_syncingScroll) return;
      _syncingScroll = true;
      if (_gutterVerticalCtrl.hasClients) {
        _gutterVerticalCtrl.jumpTo(
          _editorVerticalCtrl.offset.clamp(
            0.0,
            _gutterVerticalCtrl.position.maxScrollExtent,
          ),
        );
      }
      _syncingScroll = false;
    });
    // Ask for direct storage access once per launch on Android (no-op on
    // other platforms). SAF picker flows work even if the user declines.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final ws = context.read<WorkspaceController>();
      showStoragePermissionPrompt(context, ws.bridge);
      _maybePromptRecoveryDrafts(ws);
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      // Warm "Open with"/"Share" intents arrive while the app is backgrounded;
      // drain them when the activity resumes.
      context.read<WorkspaceController>().consumeIncomingDocuments();
    }
  }

  /// Back / predictive-back handling. When nothing is dirty the route can pop
  /// normally (so Android 13+ predictive back animations run). With unsaved
  /// tabs the system back gesture is intercepted and the user chooses between
  /// saving all, discarding, or staying.
  Future<void> _confirmExitWithUnsaved(WorkspaceController ws) async {
    final l10n = AppLocalizations.of(context);
    final dirty = ws.tabs.where((t) => t.isDirty).toList();
    if (dirty.isEmpty) {
      await SystemNavigator.pop();
      return;
    }
    final choice = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.tr('editor.unsavedExitTitle')),
        content: Text(l10n.tr('files.unsavedPrompt')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'cancel'),
            child: Text(l10n.tr('common.cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'discard'),
            child: Text(l10n.tr('common.discard')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, 'save'),
            child: Text(l10n.tr('files.saveAll')),
          ),
        ],
      ),
    );
    if (!mounted || choice == null || choice == 'cancel') return;
    if (choice == 'save') {
      try {
        await ws.saveAllTabs();
      } catch (e) {
        if (mounted) {
          _showSnack('${l10n.tr('common.error')}: $e', isError: true);
        }
        return;
      }
      if (!mounted) return;
      // A cancelled "Save as" leaves the tab dirty: stay in the editor.
      if (ws.tabs.any((t) => t.isDirty)) return;
    }
    await SystemNavigator.pop();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _diagnosticsDebounce?.cancel();
    _diagnosticsRequest++;
    _listenedController?.removeListener(_onActiveControllerChanged);
    _editorVerticalCtrl.dispose();
    _gutterVerticalCtrl.dispose();
    _horizontalCtrl.dispose();
    _editorFocus.dispose();
    super.dispose();
  }

  /// Smart Enter auto-indent and bracket/quote auto-close pairs.
  void _handleTextChanged(
    String newText,
    EditorTab tab,
    WorkspaceController ws,
    AppSettingsController settings,
  ) {
    if (_applyingAutoEdit) return;
    final prevText = _lastObservedText;
    final sel = tab.controller.selection;

    if (!tab.isReadOnly &&
        sel.isValid &&
        sel.isCollapsed &&
        newText.length == prevText.length + 1) {
      final insertedPos = sel.baseOffset - 1;
      // Only run auto features when the edit is a pure single-char insertion
      // matching the cached snapshot; stale caches (find/replace, preview edits)
      // must never trigger an auto-edit at the wrong offset.
      final consistent = insertedPos >= 0 &&
          insertedPos <= prevText.length &&
          newText.substring(0, insertedPos) ==
              prevText.substring(0, insertedPos) &&
          newText.substring(insertedPos + 1) ==
              prevText.substring(insertedPos);
      if (consistent) {
        final ch = newText[insertedPos];

        // 1. Live Smart Auto-Indent on Enter
        if (ch == '\n' && settings.autoIndent) {
          final lineStart =
              insertedPos > 0 ? prevText.lastIndexOf('\n', insertedPos - 1) : -1;
          final start = lineStart == -1 ? 0 : lineStart + 1;
          final beforeNl = prevText.substring(start, insertedPos.clamp(0, prevText.length));
          final indentMatch = RegExp(r'^[ \t]*').firstMatch(beforeNl);
          var indent = indentMatch?.group(0) ?? '';
          final trimmed = beforeNl.trimRight();
          final unit = settings.useSpaces ? ' ' * settings.tabSize : '\t';
          if (trimmed.endsWith('{') ||
              trimmed.endsWith('[') ||
              trimmed.endsWith('(') ||
              (trimmed.endsWith(':') &&
                  (tab.language == CodeLanguage.python ||
                      tab.language == CodeLanguage.yaml))) {
            indent += unit;
          }
          if (indent.isNotEmpty) {
            _applyingAutoEdit = true;
            final updated = newText.replaceRange(sel.baseOffset, sel.baseOffset, indent);
            tab.controller.value = TextEditingValue(
              text: updated,
              selection: TextSelection.collapsed(offset: sel.baseOffset + indent.length),
            );
            _lastObservedText = updated;
            _applyingAutoEdit = false;
            tab.recordChange();
            ws.persistSession();
            ws.notifyTabUpdated();
            return;
          }
        }

        // 2. Type-over closing bracket/quote when the next character matches.
        const closingChars = {')', ']', '}', '"', "'"};
        if (settings.autoClosePairs &&
            closingChars.contains(ch) &&
            insertedPos < prevText.length &&
            prevText[insertedPos] == ch) {
          _applyingAutoEdit = true;
          final updated =
              newText.replaceRange(insertedPos, insertedPos + 1, '');
          tab.controller.value = TextEditingValue(
            text: updated,
            selection: TextSelection.collapsed(offset: insertedPos + 1),
          );
          _lastObservedText = updated;
          _applyingAutoEdit = false;
          tab.recordChange();
          ws.persistSession();
          ws.notifyTabUpdated();
          return;
        }

        // 3. Auto-Close Brackets & Quotes
        if (settings.autoClosePairs && _autoPairs.containsKey(ch)) {
          final closing = _autoPairs[ch]!;
          final nextChar = sel.baseOffset < newText.length ? newText[sel.baseOffset] : '';
          if (nextChar != closing) {
            _applyingAutoEdit = true;
            final updated = newText.replaceRange(sel.baseOffset, sel.baseOffset, closing);
            tab.controller.value = TextEditingValue(
              text: updated,
              selection: TextSelection.collapsed(offset: sel.baseOffset),
            );
            _lastObservedText = updated;
            _applyingAutoEdit = false;
            tab.recordChange();
            ws.persistSession();
            ws.notifyTabUpdated();
            return;
          }
        }
      }
    }

    _lastObservedText = newText;
    tab.recordChange();
    ws.persistSession();
    ws.notifyTabUpdated();
  }

  /// Ensures diagnostics are scheduled for the exact active snapshot. Called
  /// from [build] without notifying: mutating cache fields mid-build is safe
  /// because the next frame is driven by the debounce timer's [setState].
  void _ensureDiagnostics(EditorTab tab, AppSettingsController settings) {
    final enabled = settings.lintEnabled && DiagnosticsEngine.supports(tab.language);
    final content = tab.content;
    final sameSnapshot = _diagnosticsTabId == tab.id &&
        _diagnosticsText == content &&
        _diagnosticsLanguage == tab.language &&
        _diagnosticsEnabled == enabled;
    if (sameSnapshot) return;
    _diagnosticsDebounce?.cancel();
    final request = ++_diagnosticsRequest;
    _diagnosticsTabId = tab.id;
    _diagnosticsText = content;
    _diagnosticsLanguage = tab.language;
    _diagnosticsEnabled = enabled;
    // Typing clears stale markers right away instead of showing old errors.
    _diagnostics = null;
    if (!enabled) {
      _diagnosticsChecking = false;
      return;
    }
    _diagnosticsChecking = true;
    _diagnosticsDebounce = Timer(const Duration(milliseconds: 250), () {
      _startDiagnostics(request, tab.language, content);
    });
  }

  Future<void> _startDiagnostics(
    int request,
    CodeLanguage language,
    String content,
  ) async {
    if (!mounted || request != _diagnosticsRequest) return;
    final result = await _analyzeDiagnostics(language, content);
    if (!mounted || request != _diagnosticsRequest) return;
    setState(() {
      _diagnostics = result;
      _diagnosticsChecking = false;
    });
  }

  void _applyFix(EditorTab tab, WorkspaceController ws, Diagnostic diagnostic) {
    if (tab.isReadOnly || !diagnostic.hasFix) return;
    final fixed = diagnostic.applyFix(tab.content);
    if (fixed == tab.content) return;
    tab.replaceText(fixed, cursorOffset: diagnostic.offset.clamp(0, fixed.length));
    _afterMutation(tab, ws);
    _showSnack(AppLocalizations.of(context).tr('diagnostics.fixApplied'));
  }

  Widget _problemsPlaceholder(IconData icon, Color color, String message) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 28, 24, 32),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(width: 10),
          Flexible(
            child: Text(message, textAlign: TextAlign.center),
          ),
        ],
      ),
    );
  }

  void _showProblemsPanel(
    EditorTab tab,
    WorkspaceController ws,
    AppSettingsController settings,
  ) {
    final l10n = AppLocalizations.of(context);
    final result = _diagnostics;
    final checking = _diagnosticsChecking;
    final supported = DiagnosticsEngine.supports(tab.language);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) {
        final scheme = Theme.of(ctx).colorScheme;
        final tokens = AppThemeTokens.of(ctx);
        final items = result?.diagnostics ?? const <Diagnostic>[];
        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(ctx).height * 0.72,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
                  child: Row(
                    children: [
                      Icon(Icons.fact_check_outlined,
                          color: scheme.primary, size: 20),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          l10n.tr('diagnostics.panelTitle'),
                          style: Theme.of(ctx).textTheme.titleMedium,
                        ),
                      ),
                    ],
                  ),
                ),
                if (result != null && result.truncated)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 2),
                    child: Text(
                      l10n.tr('diagnostics.truncated',
                          params: {'count': items.length}),
                      style: Theme.of(ctx).textTheme.bodySmall,
                    ),
                  ),
                const Divider(height: 1),
                if (!supported)
                  _problemsPlaceholder(
                    Icons.info_outline_rounded,
                    scheme.onSurfaceVariant,
                    l10n.tr('diagnostics.unsupported'),
                  )
                else if (checking && result == null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 28, 24, 32),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                        const SizedBox(width: 12),
                        Text(l10n.tr('diagnostics.checking')),
                      ],
                    ),
                  )
                else if (items.isEmpty)
                  _problemsPlaceholder(
                    Icons.check_circle_outline_rounded,
                    scheme.primary,
                    l10n.tr('diagnostics.noProblems'),
                  )
                else
                  Flexible(
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: items.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (_, i) {
                        final d = items[i];
                        final isError = d.severity == DiagnosticSeverity.error;
                        final isWarning =
                            d.severity == DiagnosticSeverity.warning;
                        final color = isError
                            ? scheme.error
                            : isWarning
                                ? tokens.warning
                                : scheme.primary;
                        final icon = isError
                            ? Icons.error_outline_rounded
                            : isWarning
                                ? Icons.warning_amber_rounded
                                : Icons.info_outline_rounded;
                        return ListTile(
                          dense: true,
                          leading: Icon(icon, color: color, size: 20),
                          title: Text(
                            l10n.tr(d.messageKey, params: d.params),
                          ),
                          subtitle: Text(
                            'L${d.line}:${d.column} · ${d.ruleId}',
                            style: const TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 11,
                            ),
                          ),
                          trailing: d.hasFix
                              ? TextButton(
                                  onPressed: () {
                                    Navigator.pop(ctx);
                                    _applyFix(tab, ws, d);
                                  },
                                  child: Text(l10n.tr('diagnostics.fixAction')),
                                )
                              : null,
                          onTap: () {
                            Navigator.pop(ctx);
                            _jumpToOffset(tab, d.offset);
                          },
                        );
                      },
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _navigateProblem(
    EditorTab tab,
    WorkspaceController ws,
    AppSettingsController settings,
    int direction,
  ) {
    final l10n = AppLocalizations.of(context);
    if (!settings.lintEnabled || !DiagnosticsEngine.supports(tab.language)) {
      _showSnack(l10n.tr('diagnostics.unsupported'));
      return;
    }
    final result = _diagnostics;
    if (_diagnosticsChecking && result == null) {
      _showSnack(l10n.tr('diagnostics.checking'));
      return;
    }
    final items = result?.diagnostics ?? const <Diagnostic>[];
    if (items.isEmpty) {
      _showSnack(l10n.tr('diagnostics.noProblems'));
      return;
    }
    final cursor = tab.controller.selection.isValid
        ? tab.controller.selection.baseOffset
        : -1;
    int next;
    if (direction >= 0) {
      next = items.indexWhere((d) => d.offset > cursor);
      if (next < 0) next = 0;
    } else {
      next = items.lastIndexWhere((d) => d.offset < cursor);
      if (next < 0) next = items.length - 1;
    }
    final d = items[next];
    _jumpToOffset(tab, d.offset);
    _showSnack(
      '${l10n.tr(d.messageKey, params: d.params)} · L${d.line}:${d.column}',
    );
  }

  void _jumpToOffset(EditorTab tab, int offset) {
    tab.foldedStartLines.clear();
    final safe = offset.clamp(0, tab.content.length);
    tab.controller.selection = TextSelection.collapsed(offset: safe);
    _editorFocus.requestFocus();
  }

  void _showSnack(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? Theme.of(context).colorScheme.error : null,
        duration: const Duration(milliseconds: 1600),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // v1.1: custom symbols, keyboard shortcuts & hardware-keyboard actions
  // ---------------------------------------------------------------------------

  /// Inserts a custom toolbar symbol at the caret. When the symbol is a pair
  /// configured with [ToolbarCustomSymbol.cursorInside], the caret lands in
  /// its middle so the user can type the inner part right away.
  void _insertCustomSymbol(EditorTab tab, WorkspaceController ws,
      ToolbarCustomSymbol symbol) {
    if (tab.isReadOnly) return;
    final sel = tab.controller.selection;
    final start =
        sel.isValid ? sel.start.clamp(0, tab.content.length) : tab.content.length;
    final end = sel.isValid ? sel.end.clamp(start, tab.content.length) : start;
    final text = tab.content.replaceRange(start, end, symbol.symbol);
    final cursor = symbol.cursorInside
        ? start + (symbol.symbol.length ~/ 2)
        : start + symbol.symbol.length;
    tab.replaceText(text, cursorOffset: cursor);
    _afterMutation(tab, ws);
    _editorFocus.requestFocus();
  }

  Future<void> _addCustomSymbol(
    AppSettingsController settings,
    WorkspaceController ws,
  ) async {
    final entry = await showAddCustomSymbolDialog(context, settings: settings);
    if (entry == null) return;
    final added = await settings.addCustomToolbarSymbol(entry);
    if (!mounted) return;
    final l10n = AppLocalizations.of(context);
    if (added) {
      _showSnack(l10n.tr('toolbar.customAdded'));
    } else {
      _showSnack(l10n.tr('toolbar.symbolExists'), isError: true);
    }
  }

  Future<void> _removeCustomSymbol(
    AppSettingsController settings,
    ToolbarCustomSymbol symbol,
  ) async {
    await settings.removeCustomToolbarSymbol(symbol.symbol);
    if (mounted) _showSnack(AppLocalizations.of(context).tr('toolbar.saved'));
  }

  Future<void> _saveActiveTab(EditorTab tab, WorkspaceController ws) async {
    final l10n = AppLocalizations.of(context);
    try {
      final saved = await ws.saveTab(tab);
      if (!mounted) return;
      if (saved) {
        _showSnack(l10n.tr('common.success'));
      } else if (tab.isReadOnly) {
        _showSnack(l10n.tr('editor.readOnly'), isError: true);
      }
    } on ExternalChangeConflict {
      await _promptExternalConflict(tab, ws);
    } catch (e) {
      if (!mounted) return;
      _showSnack('${l10n.tr('common.error')}: $e', isError: true);
    }
  }

  Future<void> _maybePromptRecoveryDrafts(WorkspaceController ws) async {
    if (!mounted || ws.pendingRecoveryDrafts.isEmpty) return;
    final l10n = AppLocalizations.of(context);
    final count = ws.pendingRecoveryDrafts.length;
    final restore = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.tr('drafts.recoveryTitle')),
        content: Text(
          l10n.tr('drafts.recoveryBody', params: {'count': count}),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(l10n.tr('drafts.discard')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(l10n.tr('drafts.restore')),
          ),
        ],
      ),
    );
    if (!mounted) return;
    if (restore == true) {
      ws.restoreRecoveryDrafts();
      _lastObservedText = ws.activeTab?.content ?? '';
    } else {
      ws.discardRecoveryDrafts();
    }
  }

  Future<void> _promptExternalConflict(
    EditorTab tab,
    WorkspaceController ws,
  ) async {
    if (!mounted) return;
    final l10n = AppLocalizations.of(context);
    final choice = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.tr('files.externalChangeTitle')),
        content: Text(
          l10n.tr('files.externalChangeBody', params: {'name': tab.title}),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'cancel'),
            child: Text(l10n.tr('common.cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'reload'),
            child: Text(l10n.tr('files.reloadFromDisk')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, 'overwrite'),
            child: Text(l10n.tr('files.overwrite')),
          ),
        ],
      ),
    );
    if (!mounted || choice == null || choice == 'cancel') return;
    if (choice == 'reload') {
      final ok = await ws.reloadTabFromDisk(tab);
      if (!mounted) return;
      if (ok) {
        _lastObservedText = tab.content;
        _showSnack(l10n.tr('common.success'));
      } else {
        _showSnack(l10n.tr('common.error'), isError: true);
      }
      return;
    }
    try {
      final saved = await ws.saveTab(tab, force: true);
      if (!mounted) return;
      if (saved) _showSnack(l10n.tr('common.success'));
    } catch (e) {
      if (mounted) {
        _showSnack('${l10n.tr('common.error')}: $e', isError: true);
      }
    }
  }

  Future<void> _saveAsActiveTab(EditorTab tab, WorkspaceController ws) async {
    try {
      final saved = await ws.exportViaSaf(tab);
      if (!mounted) return;
      if (saved) _showSnack(AppLocalizations.of(context).tr('common.success'));
    } catch (e) {
      if (mounted) {
        _showSnack('${AppLocalizations.of(context).tr('common.error')}: $e',
            isError: true);
      }
    }
  }

  Future<void> _saveAllTabs(WorkspaceController ws) async {
    try {
      await ws.saveAllTabs();
      if (mounted) _showSnack(AppLocalizations.of(context).tr('common.success'));
    } on ExternalChangeConflict catch (conflict) {
      if (!mounted) return;
      EditorTab? conflicting;
      for (final t in ws.tabs) {
        if (t.filePath == conflict.path) {
          conflicting = t;
          break;
        }
      }
      if (conflicting != null) {
        await _promptExternalConflict(conflicting, ws);
      }
    } catch (e) {
      if (mounted) {
        _showSnack('${AppLocalizations.of(context).tr('common.error')}: $e',
            isError: true);
      }
    }
  }

  Future<void> _openFileFromShortcut(WorkspaceController ws) async {
    try {
      final imported = await ws.importViaSaf();
      if (imported != null && mounted) {
        _lastObservedText = imported.content;
        ws.notifyTabUpdated();
      }
    } catch (e) {
      if (mounted) {
        _showSnack('${AppLocalizations.of(context).tr('common.error')}: $e',
            isError: true);
      }
    }
  }

  void _switchTabBy(WorkspaceController ws, int delta) {
    if (ws.tabs.length < 2) return;
    final next = (ws.activeIndex + delta) % ws.tabs.length;
    ws.selectTab(next < 0 ? next + ws.tabs.length : next);
  }

  Future<void> _closeActiveTab(EditorTab tab, WorkspaceController ws) async {
    final index = ws.tabs.indexOf(tab);
    if (index < 0) return;
    if (!tab.isDirty) {
      ws.closeTab(index);
      return;
    }
    final l10n = AppLocalizations.of(context);
    final choice = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tab.title),
        content: Text(l10n.tr('files.unsavedPrompt')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'cancel'),
            child: Text(l10n.tr('common.cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'discard'),
            child: Text(l10n.tr('common.discard')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, 'save'),
            child: Text(l10n.tr('common.save')),
          ),
        ],
      ),
    );
    if (!mounted || choice == null) return;
    if (choice == 'save') {
      try {
        final saved = await ws.saveTab(tab);
        if (!saved) return;
      } catch (e) {
        if (mounted) {
          _showSnack('${l10n.tr('common.error')}: $e', isError: true);
        }
        return;
      }
    }
    final currentIndex = ws.tabs.indexOf(tab);
    if (currentIndex >= 0) ws.closeTab(currentIndex);
  }

  void _toggleCommentAction(
    EditorTab tab,
    WorkspaceController ws,
    AppSettingsController settings,
  ) {
    if (tab.isReadOnly) return;
    tab.toggleComment(settings.tabSize, settings.useSpaces);
    _afterMutation(tab, ws);
  }

  void _undoAction(EditorTab tab, WorkspaceController ws) {
    if (tab.isReadOnly) return;
    tab.undo();
    _afterMutation(tab, ws);
  }

  void _redoAction(EditorTab tab, WorkspaceController ws) {
    if (tab.isReadOnly) return;
    tab.redo();
    _afterMutation(tab, ws);
  }

  Map<ShortcutActivator, VoidCallback> _shortcutBindings(
    EditorTab tab,
    WorkspaceController ws,
    AppSettingsController settings,
  ) {
    SingleActivator key(
      LogicalKeyboardKey key, {
      bool control = true,
      bool shift = false,
      bool alt = false,
    }) =>
        SingleActivator(key, control: control, shift: shift, alt: alt);

    return <ShortcutActivator, VoidCallback>{
      key(LogicalKeyboardKey.keyS): () => _saveActiveTab(tab, ws),
      key(LogicalKeyboardKey.keyS, shift: true): () =>
          _saveAsActiveTab(tab, ws),
      key(LogicalKeyboardKey.keyS, alt: true): () => _saveAllTabs(ws),
      key(LogicalKeyboardKey.keyN): () => ws.newTab(),
      key(LogicalKeyboardKey.keyN, shift: true): () => _showNewTabPicker(ws),
      key(LogicalKeyboardKey.keyO): () => _openFileFromShortcut(ws),
      key(LogicalKeyboardKey.keyW): () => _closeActiveTab(tab, ws),
      key(LogicalKeyboardKey.tab): () => _switchTabBy(ws, 1),
      key(LogicalKeyboardKey.tab, shift: true): () => _switchTabBy(ws, -1),
      key(LogicalKeyboardKey.keyF): () => _openFindReplace(ws),
      key(LogicalKeyboardKey.keyH): () => _openFindReplace(ws),
      key(LogicalKeyboardKey.keyP): () =>
          _openCommandPalette(tab, ws, settings),
      key(LogicalKeyboardKey.keyP, shift: true): () =>
          _openCommandPalette(tab, ws, settings),
      key(LogicalKeyboardKey.keyZ): () => _undoAction(tab, ws),
      key(LogicalKeyboardKey.keyY): () => _redoAction(tab, ws),
      key(LogicalKeyboardKey.keyZ, shift: true): () => _redoAction(tab, ws),
      key(LogicalKeyboardKey.equal): () =>
          settings.setFontSize(settings.fontSize + 2),
      key(LogicalKeyboardKey.equal, shift: true): () =>
          settings.setFontSize(settings.fontSize + 2),
      key(LogicalKeyboardKey.add): () =>
          settings.setFontSize(settings.fontSize + 2),
      key(LogicalKeyboardKey.numpadAdd): () =>
          settings.setFontSize(settings.fontSize + 2),
      key(LogicalKeyboardKey.minus): () =>
          settings.setFontSize(settings.fontSize - 2),
      key(LogicalKeyboardKey.numpadSubtract): () =>
          settings.setFontSize(settings.fontSize - 2),
      key(LogicalKeyboardKey.digit0): () => settings.setFontSize(14),
      key(LogicalKeyboardKey.keyZ, alt: true, control: false): () =>
          settings.toggleWordWrap(),
      key(LogicalKeyboardKey.keyG): () => _showGotoLine(tab),
      key(LogicalKeyboardKey.slash): () =>
          _toggleCommentAction(tab, ws, settings),
      key(LogicalKeyboardKey.keyD): () {
        if (tab.duplicateSelectedLines()) {
          if (mounted) setState(() {});
        }
      },
      key(LogicalKeyboardKey.keyK, shift: true): () {
        if (tab.deleteSelectedLines()) {
          if (mounted) setState(() {});
        }
      },
      key(LogicalKeyboardKey.arrowUp, control: false, alt: true): () {
        if (tab.moveSelectedLinesUp()) {
          if (mounted) setState(() {});
        }
      },
      key(LogicalKeyboardKey.arrowDown, control: false, alt: true): () {
        if (tab.moveSelectedLinesDown()) {
          if (mounted) setState(() {});
        }
      },
      const SingleActivator(LogicalKeyboardKey.f2, control: true): () {
        tab.toggleBookmarkAtCursor();
        if (mounted) setState(() {});
      },
      const SingleActivator(LogicalKeyboardKey.f2): () {
        tab.nextBookmark();
        if (mounted) setState(() {});
      },
      const SingleActivator(LogicalKeyboardKey.f2, shift: true): () {
        tab.previousBookmark();
        if (mounted) setState(() {});
      },
      key(LogicalKeyboardKey.keyO, shift: true): () => _showOutlineSheet(tab),
      const SingleActivator(LogicalKeyboardKey.f8): () =>
          _navigateProblem(tab, ws, settings, 1),
      const SingleActivator(LogicalKeyboardKey.f8, shift: true): () =>
          _navigateProblem(tab, ws, settings, -1),
      const SingleActivator(LogicalKeyboardKey.f1): _showShortcutsHelp,
    };
  }

  Future<void> _showOutlineSheet(EditorTab tab) async {
    final entries = EditingOps.outline(tab.language, tab.content);
    final l10n = AppLocalizations.of(context);
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) {
        final scheme = Theme.of(ctx).colorScheme;
        return SafeArea(
          child: SizedBox(
            height: 360,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  child: Text(
                    '${l10n.tr('outline.title')} — '
                    '${l10n.tr('outline.entries', params: {'count': entries.length})}',
                    style: Theme.of(ctx).textTheme.titleMedium,
                  ),
                ),
                const Divider(height: 1),
                Expanded(
                  child: entries.isEmpty
                      ? Center(
                          child: Text(
                            l10n.tr('outline.empty'),
                            style: TextStyle(color: scheme.onSurfaceVariant),
                          ),
                        )
                      : ListView.builder(
                          itemCount: entries.length,
                          itemBuilder: (_, i) {
                            final e = entries[i];
                            return ListTile(
                              dense: true,
                              contentPadding: EdgeInsets.only(
                                left: 16.0 + (e.depth.clamp(0, 4) * 14.0),
                                right: 16,
                              ),
                              title: Text(
                                e.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              subtitle: Text(e.kind),
                              trailing: Text(
                                ':${e.line}',
                                style: TextStyle(
                                  fontFamily: 'monospace',
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                              onTap: () {
                                Navigator.pop(ctx);
                                final offset = EditingOps.lineStartOffset(
                                  tab.content,
                                  (e.line - 1).clamp(0, 1 << 30),
                                );
                                tab.controller.selection =
                                    TextSelection.collapsed(offset: offset);
                                _editorFocus.requestFocus();
                                if (mounted) setState(() {});
                              },
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _showShortcutsHelp() async {
    final l10n = AppLocalizations.of(context);
    final groups = <(String, List<(String, String)>)>[
      (
        l10n.tr('shortcuts.file'),
        [
          ('Ctrl + S', l10n.tr('files.save')),
          ('Ctrl + Shift + S', l10n.tr('files.saveAs')),
          ('Ctrl + Alt + S', l10n.tr('files.saveAll')),
          ('Ctrl + N', l10n.tr('tabs.newTab')),
          ('Ctrl + Shift + N', l10n.tr('phase3.newFromTemplate')),
          ('Ctrl + O', l10n.tr('shortcuts.openFile')),
          ('Ctrl + W', l10n.tr('tabs.close')),
        ]
      ),
      (
        l10n.tr('shortcuts.edit'),
        [
          ('Ctrl + Z', l10n.tr('editor.undo')),
          ('Ctrl + Y', l10n.tr('editor.redo')),
          ('Ctrl + F', l10n.tr('search.title')),
          ('Ctrl + H', l10n.tr('search.title')),
          ('Ctrl + /', l10n.tr('editor.toggleComment')),
          ('Ctrl + G', l10n.tr('editor.gotoLine')),
          ('Ctrl + P', l10n.tr('phase4.commandPalette')),
          ('Ctrl + Shift + P', l10n.tr('phase4.commandPalette')),
          ('F8', l10n.tr('shortcuts.nextProblem')),
          ('Shift + F8', l10n.tr('shortcuts.previousProblem')),
        ]
      ),
      (
        l10n.tr('shortcuts.view'),
        [
          ('Ctrl + +', l10n.tr('editor.zoomIn')),
          ('Ctrl + -', l10n.tr('editor.zoomOut')),
          ('Ctrl + 0', l10n.tr('editor.resetZoom')),
          ('Alt + Z', l10n.tr('editor.wordWrap')),
        ]
      ),
      (
        l10n.tr('shortcuts.navigation'),
        [
          ('Ctrl + Tab', l10n.tr('shortcuts.switchTab')),
          ('Ctrl + Shift + Tab', l10n.tr('shortcuts.switchTab')),
          ('F1', l10n.tr('shortcuts.title')),
        ]
      ),
    ];

    await showDialog<void>(
      context: context,
      builder: (ctx) {
        final theme = Theme.of(ctx);
        final scheme = theme.colorScheme;
        return AlertDialog(
          title: Row(
            children: [
              Icon(Icons.keyboard_alt_outlined, color: scheme.primary, size: 22),
              const SizedBox(width: 8),
              Expanded(child: Text(l10n.tr('shortcuts.title'))),
            ],
          ),
          content: SizedBox(
            width: 480,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  l10n.tr('shortcuts.hint'),
                  style: theme.textTheme.bodySmall,
                ),
                const SizedBox(height: 10),
                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      for (final (heading, rows) in groups) ...[
                        Padding(
                          padding: const EdgeInsets.only(top: 8, bottom: 4),
                          child: Text(
                            heading.toUpperCase(),
                            style: theme.textTheme.labelSmall
                                ?.copyWith(color: scheme.primary),
                          ),
                        ),
                        for (final (keys, label) in rows)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 3),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(label,
                                      style: theme.textTheme.bodyMedium),
                                ),
                                const SizedBox(width: 12),
                                _KeyHint(label: keys),
                              ],
                            ),
                          ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(l10n.tr('common.close')),
            ),
          ],
        );
      },
    );
  }

  /// Keeps auto-pair snapshots in sync and schedules debounced persistence.
  void _afterMutation(EditorTab tab, WorkspaceController ws) {
    _lastObservedText = tab.content;
    ws.persistSession();
    ws.notifyTabUpdated();
  }

  void _runJsonFormat(EditorTab tab, WorkspaceController ws, AppSettingsController settings,
      {required bool minify}) {
    if (tab.isReadOnly || tab.language != CodeLanguage.json) return;
    final res = minify
        ? JsonTools.minify(tab.content)
        : JsonTools.prettyPrint(tab.content, indentSize: settings.tabSize);
    if (res.isOk) {
      tab.replaceText(res.output!, cursorOffset: 0);
      _lastObservedText = tab.content;
      ws.persistSession();
      ws.notifyTabUpdated();
      _showSnack(AppLocalizations.of(context).tr('phase4.formattedOk'));
    } else if (res.issue != null) {
      final issue = res.issue!;
      _jumpToOffset(tab, issue.offset);
      _showSnack(
        AppLocalizations.of(context).tr(
          'phase4.diagnosticsIssue',
          params: {'line': issue.line, 'col': issue.column, 'msg': issue.message},
        ),
        isError: true,
      );
    }
  }

  void _runJsonValidate(EditorTab tab) {
    if (tab.language != CodeLanguage.json) return;
    final l10n = AppLocalizations.of(context);
    final result = DiagnosticsEngine.analyze(CodeLanguage.json, tab.content);
    if (result.isEmpty) {
      _showSnack(l10n.tr('phase4.jsonValid'));
      return;
    }
    final issue = result.diagnostics.first;
    _jumpToOffset(tab, issue.offset);
    _showSnack(
      l10n.tr(
        'phase4.diagnosticsIssue',
        params: {
          'line': issue.line,
          'col': issue.column,
          'msg': l10n.tr(issue.messageKey, params: issue.params),
        },
      ),
      isError: true,
    );
  }

  void _runMarkupFormat(EditorTab tab, WorkspaceController ws, AppSettingsController settings) {
    if (tab.isReadOnly ||
        (tab.language != CodeLanguage.html && tab.language != CodeLanguage.xml)) {
      return;
    }
    final formatted = MarkupFormatter.format(
      tab.content,
      indentSize: settings.tabSize,
      isHtml: tab.language != CodeLanguage.xml,
    );
    tab.replaceText(formatted, cursorOffset: 0);
    _lastObservedText = tab.content;
    ws.persistSession();
    ws.notifyTabUpdated();
    _showSnack(AppLocalizations.of(context).tr('phase4.formattedOk'));
  }

  void _runSqlFormat(EditorTab tab, WorkspaceController ws) {
    if (tab.isReadOnly || tab.language != CodeLanguage.sql) return;
    final formatted = SqlFormatter.format(tab.content);
    tab.replaceText(formatted, cursorOffset: 0);
    _lastObservedText = tab.content;
    ws.persistSession();
    ws.notifyTabUpdated();
    _showSnack(AppLocalizations.of(context).tr('phase4.formattedOk'));
  }

  void _openDevTools(EditorTab tab, WorkspaceController ws) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => DevToolsSheet(
        tab: tab,
        onApplyResult: () => _afterMutation(tab, ws),
      ),
    );
  }

  void _openCommandPalette(
    EditorTab tab,
    WorkspaceController ws,
    AppSettingsController settings,
  ) {
    final l10n = AppLocalizations.of(context);
    final commands = <PaletteCommand>[
      PaletteCommand(
        icon: Icons.note_add_outlined,
        title: l10n.tr('tabs.newTab'),
        keywords: 'new file create template',
        onRun: () => _showNewTabPicker(ws),
      ),
      PaletteCommand(
        icon: Icons.folder_outlined,
        title: l10n.tr('phase4.workspaceExplorer'),
        subtitle: ws.workspaceDisplayPath,
        keywords: 'files folder explorer workspace download',
        onRun: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => FileBrowserScreen(workspace: ws)),
        ),
      ),
      PaletteCommand(
        icon: Icons.save_rounded,
        title: l10n.tr('files.save'),
        keywords: 'save write file',
        onRun: () async {
          try {
            final saved = await ws.saveTab(tab);
            if (!context.mounted) return;
            if (saved) {
              _showSnack(l10n.tr('common.success'));
            } else if (tab.isReadOnly) {
              _showSnack(l10n.tr('editor.readOnly'), isError: true);
            }
          } catch (e) {
            _showSnack('${l10n.tr('common.error')}: $e', isError: true);
          }
        },
      ),
      PaletteCommand(
        icon: Icons.search_rounded,
        title: l10n.tr('search.title'),
        keywords: 'find replace regex',
        onRun: () => _openFindReplace(ws),
      ),
      if (tab.language == CodeLanguage.json) ...[
        PaletteCommand(
          icon: Icons.auto_fix_high_rounded,
          title: l10n.tr('phase4.formatJson'),
          keywords: 'json pretty beautify format',
          onRun: () => _runJsonFormat(tab, ws, settings, minify: false),
        ),
        PaletteCommand(
          icon: Icons.compress_rounded,
          title: l10n.tr('phase4.minifyJson'),
          keywords: 'json minify compact',
          onRun: () => _runJsonFormat(tab, ws, settings, minify: true),
        ),
        PaletteCommand(
          icon: Icons.verified_outlined,
          title: l10n.tr('phase4.validateJson'),
          keywords: 'json check validate lint error',
          onRun: () => _runJsonValidate(tab),
        ),
      ],
      if (tab.language == CodeLanguage.html || tab.language == CodeLanguage.xml)
        PaletteCommand(
          icon: Icons.code_rounded,
          title: l10n.tr('phase4.formatMarkup'),
          keywords: 'html xml beautify format indent',
          onRun: () => _runMarkupFormat(tab, ws, settings),
        ),
      if (tab.language == CodeLanguage.sql)
        PaletteCommand(
          icon: Icons.storage_rounded,
          title: l10n.tr('phase4.formatSql'),
          keywords: 'sql format uppercase query',
          onRun: () => _runSqlFormat(tab, ws),
        ),
      PaletteCommand(
        icon: Icons.fact_check_outlined,
        title: l10n.tr('diagnostics.panelTitle'),
        keywords: 'problems diagnostics errors warnings lint syntax',
        onRun: () => _showProblemsPanel(tab, ws, settings),
      ),
      PaletteCommand(
        icon: Icons.handyman_outlined,
        title: l10n.tr('phase4.devTools'),
        keywords: 'base64 url hash sha256 md5 hex color picker',
        onRun: () => _openDevTools(tab, ws),
      ),
      if (tab.language.supportsPreview)
        PaletteCommand(
          icon: Icons.splitscreen_rounded,
          title: l10n.tr('phase4.splitPreview'),
          keywords: 'preview markdown html split console',
          onRun: () => Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => PreviewScreen(
                tab: tab,
                workspace: ws,
                initialSplit: true,
              ),
            ),
          ),
        ),
      if (ws.tabs.length >= 2)
        PaletteCommand(
          icon: Icons.compare_arrows_rounded,
          title: l10n.tr('diff.title'),
          keywords: 'diff compare tabs',
          onRun: () => Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => DiffScreen(workspace: ws, initialLeftIndex: ws.activeIndex),
            ),
          ),
        ),
      PaletteCommand(
        icon: Icons.unfold_less_rounded,
        title: l10n.tr('editor.codeFolding'),
        keywords: 'fold unfold collapse',
        onRun: () => _showCodeFoldingSheet(tab, ws),
      ),
      PaletteCommand(
        icon: Icons.snippet_folder_outlined,
        title: l10n.tr('phase3.insertSnippet'),
        keywords: 'snippet boilerplate template',
        onRun: () => _showInsertSnippetSheet(tab, ws),
      ),
      PaletteCommand(
        icon: Icons.wrap_text_rounded,
        title: l10n.tr('editor.wordWrap'),
        keywords: 'wrap soft',
        onRun: () => settings.toggleWordWrap(),
      ),
      PaletteCommand(
        icon: Icons.lock_outline_rounded,
        title: l10n.tr('editor.readOnly'),
        keywords: 'readonly lock edit',
        onRun: () {
          tab.isReadOnly = !tab.isReadOnly;
          ws.notifyTabUpdated();
        },
      ),
      PaletteCommand(
        icon: Icons.keyboard_return_rounded,
        title: l10n.tr('phase3.lineEndingConvert'),
        keywords: 'lf crlf cr line ending',
        onRun: () => _showLineEndingPicker(tab, ws),
      ),
      PaletteCommand(
        icon: Icons.text_fields_rounded,
        title: l10n.tr('files.encoding'),
        keywords: 'utf8 utf16 windows1251 windows1254 iso encoding',
        onRun: () => _showEncodingPicker(tab, ws),
      ),
      PaletteCommand(
        icon: Icons.data_object_rounded,
        title: l10n.tr('languages.selector'),
        keywords: 'language syntax highlight',
        onRun: () => _showLanguagePicker(tab, ws),
      ),
      PaletteCommand(
        icon: Icons.keyboard_alt_outlined,
        title: l10n.tr('shortcuts.title'),
        keywords: 'keyboard shortcuts hotkeys keys f1',
        onRun: _showShortcutsHelp,
      ),
      PaletteCommand(
        icon: Icons.settings_outlined,
        title: l10n.tr('nav.settings'),
        keywords: 'settings theme font language az tr en ru',
        onRun: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const SettingsScreen()),
        ),
      ),
      PaletteCommand(
        icon: Icons.info_outline_rounded,
        title: l10n.tr('nav.about'),
        keywords: 'about it club stk cahandar',
        onRun: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const AboutScreen()),
        ),
      ),
    ];

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => CommandPaletteSheet(commands: commands),
    );
  }

  void _openFindReplace(WorkspaceController ws) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => FindReplaceSheet(
        workspace: ws,
        onJumpToMatch: (tabIdx, start, end) {
          ws.selectTab(tabIdx);
          final tab = ws.tabs[tabIdx];
          tab.foldedStartLines.clear();
          tab.controller.selection = TextSelection(
            baseOffset: start.clamp(0, tab.content.length),
            extentOffset: end.clamp(0, tab.content.length),
          );
          _editorFocus.requestFocus();
        },
      ),
    );
  }

  void _showNewTabPicker(WorkspaceController ws) {
    final l10n = AppLocalizations.of(context);
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: Text(
                l10n.tr('phase3.newFromTemplate'),
                style: Theme.of(ctx).textTheme.titleMedium,
              ),
            ),
            ...CodeLanguage.values.map(
              (lang) => ListTile(
                leading: Chip(
                  label: Text(lang.badge, style: const TextStyle(fontSize: 10)),
                  visualDensity: VisualDensity.compact,
                ),
                title: Text(l10n.tr(lang.l10nKey)),
                trailing: const Icon(Icons.add_rounded, size: 18),
                onTap: () {
                  ws.newTab(
                    language: lang,
                    content: CodeSnippets.templateFor(lang),
                  );
                  Navigator.pop(ctx);
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showInsertSnippetSheet(EditorTab tab, WorkspaceController ws) {
    final l10n = AppLocalizations.of(context);
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: Text(
                l10n.tr('phase3.snippets'),
                style: Theme.of(ctx).textTheme.titleMedium,
              ),
            ),
            ...CodeLanguage.values
                .where((l) => l != CodeLanguage.plainText)
                .map((lang) => ListTile(
                      leading: Chip(
                        label: Text(lang.badge, style: const TextStyle(fontSize: 10)),
                        visualDensity: VisualDensity.compact,
                      ),
                      title: Text(l10n.tr(lang.l10nKey)),
                      onTap: () {
                        tab.insertSnippet(CodeSnippets.templateFor(lang));
                        _afterMutation(tab, ws);
                        Navigator.pop(ctx);
                      },
                    )),
          ],
        ),
      ),
    );
  }

  void _showLanguagePicker(EditorTab tab, WorkspaceController ws) {
    final l10n = AppLocalizations.of(context);
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: CodeLanguage.values.map((lang) {
            final selected = tab.language == lang;
            return ListTile(
              leading: Icon(
                selected ? Icons.check_circle_rounded : Icons.code_rounded,
                color: selected ? Theme.of(ctx).colorScheme.primary : null,
              ),
              title: Text(l10n.tr(lang.l10nKey)),
              trailing: Text(lang.badge, style: Theme.of(ctx).textTheme.bodySmall),
              onTap: () {
                tab.setLanguage(lang);
                _afterMutation(tab, ws);
                Navigator.pop(ctx);
              },
            );
          }).toList(),
        ),
      ),
    );
  }

  void _showLineEndingPicker(EditorTab tab, WorkspaceController ws) {
    final l10n = AppLocalizations.of(context);
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: Text(
                l10n.tr('phase3.lineEndingConvert'),
                style: Theme.of(ctx).textTheme.titleMedium,
              ),
            ),
            ...['LF', 'CRLF', 'CR'].map((ending) => ListTile(
                  leading: Icon(
                    tab.lineEnding == ending
                        ? Icons.check_circle_rounded
                        : Icons.keyboard_return_rounded,
                    color: tab.lineEnding == ending
                        ? Theme.of(ctx).colorScheme.primary
                        : null,
                  ),
                  title: Text(ending),
                  subtitle: Text(
                    ending == 'LF'
                        ? 'Unix / Linux / Android (\\n)'
                        : ending == 'CRLF'
                            ? 'Windows (\\r\\n)'
                            : 'Classic Mac (\\r)',
                  ),
                  onTap: () {
                    ws.convertLineEnding(tab, ending);
                    Navigator.pop(ctx);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          l10n.tr('phase3.lineEndingUpdated', params: {'value': ending}),
                        ),
                      ),
                    );
                  },
                )),
          ],
        ),
      ),
    );
  }

  void _showEncodingPicker(EditorTab tab, WorkspaceController ws) {
    final l10n = AppLocalizations.of(context);
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: Text(
                l10n.tr('files.encoding'),
                style: Theme.of(ctx).textTheme.titleMedium,
              ),
            ),
            ...AppEncoding.values.map((enc) {
              final active = tab.encoding == enc;
              return ListTile(
                leading: Icon(
                  active ? Icons.check_circle_rounded : Icons.text_fields_rounded,
                  color: active ? Theme.of(ctx).colorScheme.primary : null,
                ),
                title: Text(l10n.tr(enc.l10nKey)),
                onTap: () async {
                  Navigator.pop(ctx);
                  try {
                    await ws.convertEncoding(tab, enc);
                  } catch (e) {
                    _showSnack('${l10n.tr('common.error')}: $e', isError: true);
                  }
                },
                trailing: IconButton(
                  tooltip: l10n.tr('encodings.reopenWithEncoding'),
                  icon: const Icon(Icons.refresh_rounded, size: 20),
                  onPressed: () async {
                    Navigator.pop(ctx);
                    try {
                      await ws.reopenWithEncoding(tab, enc);
                      _lastObservedText = tab.content;
                    } catch (e) {
                      _showSnack('${l10n.tr('common.error')}: $e', isError: true);
                    }
                  },
                ),
              );
            }),
          ],
        ),
      ),
    );
  }

  void _showFileStats(EditorTab tab) {
    final l10n = AppLocalizations.of(context);
    final stats = tab.computeStats();
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.tr('files.fileStats')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _StatRow(l10n.tr('files.lines'), '${stats.lines}'),
            _StatRow(l10n.tr('files.words'), '${stats.words}'),
            _StatRow(l10n.tr('files.characters'), '${stats.characters}'),
            _StatRow(l10n.tr('files.bytes'), '${stats.bytes}'),
            _StatRow(l10n.tr('files.selection'), '${stats.selectionLength}'),
            _StatRow(l10n.tr('files.encoding'), l10n.tr(tab.encoding.l10nKey)),
            _StatRow(l10n.tr('files.lineEnding'), stats.lineEnding),
            _StatRow(l10n.tr('languages.selector'), l10n.tr(tab.language.l10nKey)),
          ],
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(l10n.tr('common.ok')),
          ),
        ],
      ),
    );
  }

  void _showCodeFoldingSheet(EditorTab tab, WorkspaceController ws) {
    final l10n = AppLocalizations.of(context);
    final blocks = tab.detectFoldBlocks();
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        l10n.tr('editor.codeFolding'),
                        style: Theme.of(ctx).textTheme.titleMedium,
                      ),
                    ),
                    TextButton(
                      onPressed: () {
                        setState(() {
                          tab.foldedStartLines
                            ..clear()
                            ..addAll(blocks.map((b) => b.startLine));
                        });
                        setSheetState(() {});
                        ws.notifyTabUpdated();
                      },
                      child: Text(l10n.tr('editor.foldAll')),
                    ),
                    TextButton(
                      onPressed: () {
                        setState(() => tab.foldedStartLines.clear());
                        setSheetState(() {});
                        ws.notifyTabUpdated();
                      },
                      child: Text(l10n.tr('editor.unfoldAll')),
                    ),
                  ],
                ),
              ),
              Flexible(
                child: blocks.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(l10n.tr('search.noMatches')),
                      )
                    : ListView.builder(
                        shrinkWrap: true,
                        itemCount: blocks.length,
                        itemBuilder: (_, i) {
                          final b = blocks[i];
                          final folded = tab.foldedStartLines.contains(b.startLine);
                          return ListTile(
                            leading: Icon(
                              folded
                                  ? Icons.chevron_right_rounded
                                  : Icons.expand_more_rounded,
                            ),
                            title: Text(
                              b.preview,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
                            ),
                            subtitle: Text(
                              '${l10n.tr('files.lines')}: ${b.startLine + 1}–${b.endLine + 1}',
                            ),
                            onTap: () {
                              setState(() {
                                if (folded) {
                                  tab.foldedStartLines.remove(b.startLine);
                                } else {
                                  tab.foldedStartLines.add(b.startLine);
                                }
                              });
                              setSheetState(() {});
                              ws.notifyTabUpdated();
                            },
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showGotoLine(EditorTab tab) async {
    final l10n = AppLocalizations.of(context);
    final ctrl = TextEditingController();
    final lineStr = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.tr('editor.gotoLine')),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          keyboardType: TextInputType.number,
          textInputAction: TextInputAction.done,
          onSubmitted: (value) => Navigator.pop(ctx, value),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(l10n.tr('common.cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text),
            child: Text(l10n.tr('common.ok')),
          ),
        ],
      ),
    );
    ctrl.dispose();
    final parsed = int.tryParse(lineStr ?? '');
    if (parsed != null && parsed > 0) {
      tab.foldedStartLines.clear();
      final offset = tab.offsetForLine(parsed);
      tab.controller.selection = TextSelection.collapsed(offset: offset);
      _editorFocus.requestFocus();
    }
  }

  /// Leaves folded view, moves the caret to [offset] and focuses the editor so
  /// the user can edit immediately instead of being stuck in a read-only view.
  void _unfoldAndEdit(EditorTab tab, int offset) {
    final safe = offset.clamp(0, tab.content.length);
    setState(() {
      tab.foldedStartLines.clear();
      tab.controller.selection = TextSelection.collapsed(offset: safe);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _editorFocus.requestFocus();
    });
  }

  /// Renders the interactive inline folded view whenever blocks are collapsed.
  Widget _buildInlineFoldedView({
    required EditorTab tab,
    required List<FoldBlock> blocks,
    required TextStyle monoStyle,
    required CodeSyntaxPalette syntax,
    required AppLocalizations l10n,
  }) {
    final lines = tab.content.split('\n');
    final blockByStart = {for (final b in blocks) b.startLine: b};
    final tokens = AppThemeTokens.of(context);
    final scheme = Theme.of(context).colorScheme;
    final rows = <Widget>[];
    var i = 0;
    while (i < lines.length) {
      final b = blockByStart[i];
      final isFolded = b != null && tab.foldedStartLines.contains(i);
      if (isFolded) {
        final hiddenCount = b.endLine - b.startLine;
        rows.add(
          InkWell(
            onTap: () => _unfoldAndEdit(tab, tab.offsetForLine(i + 1)),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              color: syntax.activeLine,
              child: Row(
                children: [
                  SizedBox(
                    width: 40,
                    child: Text(
                      '${i + 1}',
                      textAlign: TextAlign.right,
                      style: monoStyle.copyWith(color: syntax.gutterText),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Icon(Icons.chevron_right_rounded, size: 16, color: syntax.keyword),
                  Expanded(
                    child: Text(
                      '${lines[i]}  … ($hiddenCount ${l10n.tr('phase3.foldedIndicator')})',
                      overflow: TextOverflow.ellipsis,
                      style: monoStyle.copyWith(color: syntax.keyword),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
        i = b.endLine + 1;
      } else {
        rows.add(
          InkWell(
            onTap: () => _unfoldAndEdit(tab, tab.offsetForLine(i + 1)),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 40,
                    child: Text(
                      '${i + 1}',
                      textAlign: TextAlign.right,
                      style: monoStyle.copyWith(color: syntax.gutterText),
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (b != null)
                    Icon(Icons.expand_more_rounded, size: 16, color: syntax.keyword)
                  else
                    const SizedBox(width: 16),
                  Expanded(
                    child: Text(lines[i], style: monoStyle),
                  ),
                ],
              ),
            ),
          ),
        );
        i++;
      }
    }

    return Column(
      children: [
        Container(
          decoration: BoxDecoration(
            color: tokens.foldBannerBackground,
            border: Border(
              bottom: BorderSide(color: tokens.foldBannerBorder, width: 1),
            ),
          ),
          padding: const EdgeInsets.fromLTRB(12, 6, 8, 6),
          child: Row(
            children: [
              Icon(Icons.unfold_more_rounded, size: 16, color: scheme.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${tab.foldedStartLines.length} ${l10n.tr('editor.codeFolding')} · ${l10n.tr('editor.tapLineToEdit')}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    color: scheme.onSurface,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              TextButton(
                onPressed: () => _unfoldAndEdit(
                  tab,
                  tab.controller.selection.isValid
                      ? tab.controller.selection.baseOffset
                      : 0,
                ),
                child: Text(l10n.tr('editor.editAction')),
              ),
              TextButton(
                onPressed: () => setState(() => tab.foldedStartLines.clear()),
                child: Text(l10n.tr('editor.unfoldAll')),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.symmetric(vertical: 6),
            children: rows,
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final settings = context.watch<AppSettingsController>();
    final ws = context.watch<WorkspaceController>();
    final theme = Theme.of(context);
    final syntax = theme.extension<CodeSyntaxPalette>()!;
    final tab = ws.activeTab;

    if (tab == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    if (_activeTabId != tab.id) {
      _activeTabId = tab.id;
      _lastObservedText = tab.content;
    }
    _listenToTab(tab);

    tab.controller.syntaxPalette = syntax;
    _ensureDiagnostics(tab, settings);
    final diagnostics = _diagnostics;
    final diagnosticsChecking = _diagnosticsChecking;
    final foldBlocks = tab.detectFoldBlocks();
    final hasActiveFolds = tab.foldedStartLines.isNotEmpty;

    final lineCount = tab.content.isEmpty ? 1 : tab.content.split('\n').length;
    final monoStyle = TextStyle(
      fontFamily: 'monospace',
      fontSize: settings.fontSize,
      height: 1.48,
      color: syntax.plainText,
    );

    final cursorPos = tab.controller.selection.isValid
        ? tab.controller.selection.baseOffset.clamp(0, tab.content.length)
        : 0;
    final beforeCursor = tab.content.substring(0, cursorPos);
    final curLine = beforeCursor.split('\n').length;
    final lastNl = beforeCursor.lastIndexOf('\n');
    final curCol =
        (lastNl == -1 ? beforeCursor.length : beforeCursor.length - lastNl - 1) + 1;

    final viewportWidth = MediaQuery.sizeOf(context).width;
    final wideLayout = viewportWidth >= 640;
    // Tablets / foldables and landscape large phones get a permanent workspace
    // explorer beside the editor instead of pushing it as a separate route.
    final twoPane = viewportWidth >= 840;
    final hasUnsavedTabs = ws.tabs.any((t) => t.isDirty);

    return CallbackShortcuts(
      bindings: _shortcutBindings(tab, ws, settings),
      child: Focus(
        autofocus: true,
        child: PopScope(
          canPop: !hasUnsavedTabs,
          onPopInvokedWithResult: (didPop, result) {
            if (didPop) return;
            _confirmExitWithUnsaved(ws);
          },
          child: Scaffold(
      appBar: AppBar(
        titleSpacing: 10,
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(2),
              decoration: BoxDecoration(
                color: AppThemeTokens.of(context).logoPlate,
                borderRadius: BorderRadius.circular(AppRadii.sm + 2),
                border: Border.all(color: theme.colorScheme.outlineVariant),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(AppRadii.sm - 1),
                child: Image.asset(AppBrand.appIcon, width: 24, height: 24, fit: BoxFit.cover),
              ),
            ),
            const SizedBox(width: 9),
            Flexible(
              child: Text(
                l10n.tr('app.shortName'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleLarge?.copyWith(fontSize: 16.5),
              ),
            ),
            if (wideLayout) ...[
              const SizedBox(width: 10),
              Container(width: 1, height: 16, color: theme.colorScheme.outlineVariant),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  '${tab.isDirty ? '● ' : ''}${tab.title}',
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: tab.isDirty
                        ? theme.colorScheme.secondary
                        : theme.colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ],
        ),
        actions: [
          IconButton(
            tooltip: l10n.tr('phase4.commandPalette'),
            icon: const Icon(Icons.bolt_rounded),
            onPressed: () => _openCommandPalette(tab, ws, settings),
          ),
          IconButton(
            tooltip: l10n.tr('phase4.workspaceExplorer'),
            icon: const Icon(Icons.folder_outlined),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => FileBrowserScreen(workspace: ws)),
            ),
          ),
          IconButton(
            tooltip: l10n.tr('search.title'),
            icon: const Icon(Icons.search_rounded),
            onPressed: () => _openFindReplace(ws),
          ),
          IconButton(
            tooltip: l10n.tr('files.save'),
            icon: Icon(
              tab.isDirty ? Icons.save_rounded : Icons.save_outlined,
              color: tab.isDirty ? theme.colorScheme.secondary : null,
            ),
            onPressed: () => _saveActiveTab(tab, ws),
          ),
          PopupMenuButton<String>(
            onSelected: (value) async {
              switch (value) {
                case 'shortcuts':
                  await _showShortcutsHelp();
                  break;
                case 'saveAll':
                  try {
                    await ws.saveAllTabs();
                    _showSnack(l10n.tr('common.success'));
                  } catch (e) {
                    _showSnack('${l10n.tr('common.error')}: $e', isError: true);
                  }
                  break;
                case 'importSaf':
                  try {
                    final imported = await ws.importViaSaf();
                    if (imported != null) {
                      _lastObservedText = imported.content;
                      ws.notifyTabUpdated();
                    }
                  } catch (e) {
                    _showSnack('${l10n.tr('common.error')}: $e', isError: true);
                  }
                  break;
                case 'deviceFolders':
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => SafTreeScreen(workspace: ws),
                    ),
                  );
                  break;
                case 'exportSaf':
                  try {
                    final exported = await ws.exportViaSaf(tab);
                    if (exported) _showSnack(l10n.tr('common.success'));
                  } catch (e) {
                    _showSnack('${l10n.tr('common.error')}: $e', isError: true);
                  }
                  break;
                case 'snippet':
                  _showInsertSnippetSheet(tab, ws);
                  break;
                case 'wordWrap':
                  await settings.toggleWordWrap();
                  break;
                case 'readOnly':
                  tab.isReadOnly = !tab.isReadOnly;
                  _afterMutation(tab, ws);
                  break;
                case 'zoomIn':
                  await settings.setFontSize(settings.fontSize + 2);
                  break;
                case 'zoomOut':
                  await settings.setFontSize(settings.fontSize - 2);
                  break;
                case 'zoomReset':
                  await settings.setFontSize(14);
                  break;
                case 'fold':
                  _showCodeFoldingSheet(tab, ws);
                  break;
                case 'gotoLine':
                  await _showGotoLine(tab);
                  break;
                case 'problems':
                  _showProblemsPanel(tab, ws, settings);
                  break;
                case 'comment':
                  tab.toggleComment(settings.tabSize, settings.useSpaces);
                  _afterMutation(tab, ws);
                  break;
                case 'indent':
                  tab.indentSelection(settings.tabSize, settings.useSpaces);
                  _afterMutation(tab, ws);
                  break;
                case 'outdent':
                  tab.indentSelection(settings.tabSize, settings.useSpaces, outdent: true);
                  _afterMutation(tab, ws);
                  break;
                case 'sort':
                  tab.sortLines();
                  _afterMutation(tab, ws);
                  break;
                case 'dedupe':
                  tab.removeDuplicateLines();
                  _afterMutation(tab, ws);
                  break;
                case 'trim':
                  tab.trimTrailingWhitespace();
                  _afterMutation(tab, ws);
                  break;
                case 'upper':
                  tab.transformCase(upper: true);
                  _afterMutation(tab, ws);
                  break;
                case 'lower':
                  tab.transformCase(upper: false);
                  _afterMutation(tab, ws);
                  break;
                case 'duplicateLine':
                  if (tab.duplicateSelectedLines()) _afterMutation(tab, ws);
                  break;
                case 'deleteLine':
                  if (tab.deleteSelectedLines()) _afterMutation(tab, ws);
                  break;
                case 'moveLineUp':
                  if (tab.moveSelectedLinesUp()) _afterMutation(tab, ws);
                  break;
                case 'moveLineDown':
                  if (tab.moveSelectedLinesDown()) _afterMutation(tab, ws);
                  break;
                case 'bookmark':
                  tab.toggleBookmarkAtCursor();
                  if (mounted) setState(() {});
                  break;
                case 'nextBookmark':
                  tab.nextBookmark();
                  if (mounted) setState(() {});
                  break;
                case 'previousBookmark':
                  tab.previousBookmark();
                  if (mounted) setState(() {});
                  break;
                case 'preview':
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => PreviewScreen(tab: tab, workspace: ws),
                    ),
                  );
                  break;
                case 'diff':
                  if (ws.tabs.length >= 2) {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => DiffScreen(
                          workspace: ws,
                          initialLeftIndex: ws.activeIndex,
                        ),
                      ),
                    );
                  }
                  break;
                case 'stats':
                  _showFileStats(tab);
                  break;
                case 'encoding':
                  _showEncodingPicker(tab, ws);
                  break;
                case 'language':
                  _showLanguagePicker(tab, ws);
                  break;
                case 'lineEnding':
                  _showLineEndingPicker(tab, ws);
                  break;
                case 'settings':
                  Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const SettingsScreen()),
                  );
                  break;
                case 'about':
                  Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const AboutScreen()),
                  );
                  break;
              }
            },
            itemBuilder: (_) => [
              PopupMenuItem(value: 'importSaf', child: Text(l10n.tr('files.importSaf'))),
              PopupMenuItem(
                value: 'deviceFolders',
                child: Text(l10n.tr('files.deviceFolders')),
              ),
              PopupMenuItem(value: 'exportSaf', child: Text(l10n.tr('files.exportSaf'))),
              PopupMenuItem(value: 'saveAll', child: Text(l10n.tr('files.saveAll'))),
              PopupMenuItem(value: 'snippet', child: Text(l10n.tr('phase3.insertSnippet'))),
              const PopupMenuDivider(),
              PopupMenuItem(
                value: 'wordWrap',
                child: Text('${settings.wordWrap ? "✓ " : ""}${l10n.tr('editor.wordWrap')}'),
              ),
              PopupMenuItem(
                value: 'readOnly',
                child: Text('${tab.isReadOnly ? "✓ " : ""}${l10n.tr('editor.readOnly')}'),
              ),
              PopupMenuItem(value: 'fold', child: Text(l10n.tr('editor.codeFolding'))),
              PopupMenuItem(value: 'gotoLine', child: Text(l10n.tr('editor.gotoLine'))),
              PopupMenuItem(value: 'problems', child: Text(l10n.tr('diagnostics.panelTitle'))),
              const PopupMenuDivider(),
              PopupMenuItem(value: 'zoomIn', child: Text(l10n.tr('editor.zoomIn'))),
              PopupMenuItem(value: 'zoomOut', child: Text(l10n.tr('editor.zoomOut'))),
              PopupMenuItem(value: 'zoomReset', child: Text(l10n.tr('editor.resetZoom'))),
              const PopupMenuDivider(),
              PopupMenuItem(value: 'comment', child: Text(l10n.tr('editor.toggleComment'))),
              PopupMenuItem(value: 'indent', child: Text(l10n.tr('editor.indent'))),
              PopupMenuItem(value: 'outdent', child: Text(l10n.tr('editor.outdent'))),
              PopupMenuItem(value: 'sort', child: Text(l10n.tr('editor.sortLines'))),
              PopupMenuItem(value: 'dedupe', child: Text(l10n.tr('editor.removeDuplicates'))),
              PopupMenuItem(value: 'trim', child: Text(l10n.tr('editor.trimWhitespace'))),
              PopupMenuItem(value: 'upper', child: Text(l10n.tr('editor.uppercase'))),
              PopupMenuItem(value: 'lower', child: Text(l10n.tr('editor.lowercase'))),
              const PopupMenuDivider(),
              PopupMenuItem(
                value: 'duplicateLine',
                child: Text(l10n.tr('editor.duplicateLine')),
              ),
              PopupMenuItem(
                value: 'deleteLine',
                child: Text(l10n.tr('editor.deleteLine')),
              ),
              PopupMenuItem(
                value: 'moveLineUp',
                child: Text(l10n.tr('editor.moveLineUp')),
              ),
              PopupMenuItem(
                value: 'moveLineDown',
                child: Text(l10n.tr('editor.moveLineDown')),
              ),
              const PopupMenuDivider(),
              PopupMenuItem(
                value: 'bookmark',
                child: Text(l10n.tr('editor.bookmark')),
              ),
              PopupMenuItem(
                value: 'nextBookmark',
                child: Text(l10n.tr('editor.nextBookmark')),
              ),
              PopupMenuItem(
                value: 'previousBookmark',
                child: Text(l10n.tr('editor.previousBookmark')),
              ),
              const PopupMenuDivider(),
              if (tab.language.supportsPreview)
                PopupMenuItem(value: 'preview', child: Text(l10n.tr('preview.title'))),
              if (ws.tabs.length >= 2)
                PopupMenuItem(value: 'diff', child: Text(l10n.tr('diff.title'))),
              PopupMenuItem(value: 'stats', child: Text(l10n.tr('files.fileStats'))),
              PopupMenuItem(value: 'encoding', child: Text(l10n.tr('files.encoding'))),
              PopupMenuItem(value: 'lineEnding', child: Text(l10n.tr('phase3.lineEndingConvert'))),
              PopupMenuItem(value: 'language', child: Text(l10n.tr('languages.selector'))),
              const PopupMenuDivider(),
              PopupMenuItem(
                value: 'shortcuts',
                child: Text(l10n.tr('shortcuts.title')),
              ),
              PopupMenuItem(value: 'settings', child: Text(l10n.tr('nav.settings'))),
              PopupMenuItem(value: 'about', child: Text(l10n.tr('nav.about'))),
            ],
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Column(
        children: [
          TabBarStrip(
            workspace: ws,
            onNewTab: () => _showNewTabPicker(ws),
            onCompareWith: (idx) => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => DiffScreen(workspace: ws, initialLeftIndex: idx),
              ),
            ),
          ),
          Expanded(
            child: GestureDetector(
              onScaleStart: settings.pinchZoom
                  ? (_) => _pinchBaseFontSize = settings.fontSize
                  : null,
              onScaleUpdate: settings.pinchZoom
                  ? (details) {
                      if (details.pointerCount >= 2) {
                        settings.setFontSize(_pinchBaseFontSize * details.scale);
                      }
                    }
                  : null,
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeInCubic,
                transitionBuilder: (child, animation) => FadeTransition(
                  opacity: animation,
                  child: ScaleTransition(
                    scale: Tween<double>(begin: 0.992, end: 1.0)
                        .animate(animation),
                    child: child,
                  ),
                ),
                child: Container(
                  key: ValueKey('editor-surface-${hasActiveFolds ? 'folded' : 'edit'}'),
                  color: syntax.editorBackground,
                  child: hasActiveFolds
                    ? _buildInlineFoldedView(
                        tab: tab,
                        blocks: foldBlocks,
                        monoStyle: monoStyle,
                        syntax: syntax,
                        l10n: l10n,
                      )
                    : Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (settings.showLineNumbers)
                            Container(
                              width: (lineCount.toString().length * settings.fontSize * 0.68) + 22,
                              color: syntax.gutterBackground,
                              child: ListView.builder(
                                controller: _gutterVerticalCtrl,
                                physics: const NeverScrollableScrollPhysics(),
                                padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
                                itemCount: lineCount,
                                itemBuilder: (_, i) {
                                  final isCurrent = (i + 1) == curLine;
                                  final isFoldStart =
                                      foldBlocks.any((b) => b.startLine == i);
                                  return GestureDetector(
                                    onTap: isFoldStart
                                        ? () => setState(
                                            () => tab.foldedStartLines.add(i))
                                        : null,
                                    child: Text(
                                      isFoldStart ? '▾${i + 1}' : '${i + 1}',
                                      textAlign: TextAlign.right,
                                      style: monoStyle.copyWith(
                                        color: isCurrent
                                            ? theme.colorScheme.secondary
                                            : isFoldStart
                                                ? syntax.keyword
                                                : syntax.gutterText,
                                        fontWeight: (isCurrent || isFoldStart)
                                            ? FontWeight.w700
                                            : FontWeight.normal,
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ),
                          Expanded(
                            child: _buildEditorField(
                              tab: tab,
                              ws: ws,
                              settings: settings,
                              monoStyle: monoStyle,
                              placeholder: l10n.tr('editor.placeholder'),
                            ),
                          ),
                        ],
                      ),
              ),
              ),
            ),
          ),
          if (settings.showKeyboardToolbar)
            DevToolbar(
              symbols: settings.toolbarSymbols,
              customSymbols: settings.customSymbols,
              onInsert: (s) {
                tab.insertSnippet(s);
                _afterMutation(tab, ws);
              },
              onInsertCustom: (sym) => _insertCustomSymbol(tab, ws, sym),
              onAddCustom: () => _addCustomSymbol(settings, ws),
              onRemoveCustom: (sym) => _removeCustomSymbol(settings, sym),
              onTab: () {
                tab.insertSnippet(settings.useSpaces ? ' ' * settings.tabSize : '\t');
                _afterMutation(tab, ws);
              },
              onUndo: () {
                tab.undo();
                _afterMutation(tab, ws);
              },
              onRedo: () {
                tab.redo();
                _afterMutation(tab, ws);
              },
              canUndo: tab.canUndo,
              canRedo: tab.canRedo,
              isReadOnly: tab.isReadOnly,
              hapticsEnabled: settings.hapticFeedback,
            ),
          _StatusBar(
            tab: tab,
            line: curLine,
            column: curCol,
            diagnostics: diagnostics,
            diagnosticsChecking: diagnosticsChecking,
            lintEnabled: settings.lintEnabled,
            onTapDiagnostics: () => _showProblemsPanel(tab, ws, settings),
            hasHighlights: tab.controller.hasSearchHighlight,
            onClearHighlights: () {
              tab.controller.clearSearchHighlight();
              ws.notifyTabUpdated();
            },
            onTapLanguage: () => _showLanguagePicker(tab, ws),
            onTapEncoding: () => _showEncodingPicker(tab, ws),
            onTapLineEnding: () => _showLineEndingPicker(tab, ws),
            onTapStats: () => _showFileStats(tab),
          ),
        ],
              ),
            ),
            if (twoPane) ...[
              const VerticalDivider(width: 1),
              SizedBox(
                width: 320,
                child: FileBrowserScreen(workspace: ws, embedded: true),
              ),
            ],
          ],
        ),
      ),
          ),
        ),
      ),
    );
  }

  Widget _buildEditorField({
    required EditorTab tab,
    required WorkspaceController ws,
    required AppSettingsController settings,
    required TextStyle monoStyle,
    required String placeholder,
  }) {
    final l10n = AppLocalizations.of(context);
    final field = TextField(
      controller: tab.controller,
      focusNode: _editorFocus,
      scrollController: _editorVerticalCtrl,
      readOnly: tab.isReadOnly,
      maxLines: null,
      expands: settings.wordWrap,
      keyboardType: TextInputType.multiline,
      textInputAction: TextInputAction.newline,
      autocorrect: false,
      enableSuggestions: false,
      style: monoStyle,
      decoration: InputDecoration(
        border: InputBorder.none,
        contentPadding: const EdgeInsets.all(10),
        hintText: placeholder,
        hintStyle: monoStyle.copyWith(
          color: monoStyle.color?.withValues(alpha: 0.35),
        ),
      ),
      onChanged: (val) => _handleTextChanged(val, tab, ws, settings),
    );
    // TalkBack announces the editor as "Edit: <file>" before reading content.
    final labelled = Semantics(
      label: '${l10n.tr('editor.editAction')}: ${tab.title}',
      child: field,
    );

    if (settings.wordWrap) return labelled;

    final maxLineChars = tab.content
        .split('\n')
        .fold<int>(0, (max, line) => line.length > max ? line.length : max);
    final contentWidth = maxLineChars * settings.fontSize * 0.62 + 48;

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = contentWidth > constraints.maxWidth
            ? contentWidth
            : constraints.maxWidth;
        return Scrollbar(
          controller: _horizontalCtrl,
          child: SingleChildScrollView(
            controller: _horizontalCtrl,
            scrollDirection: Axis.horizontal,
            child: SizedBox(
              width: width,
              height: constraints.maxHeight.isFinite ? constraints.maxHeight : null,
              child: labelled,
            ),
          ),
        );
      },
    );
  }
}

class _StatusBar extends StatelessWidget {
  const _StatusBar({
    required this.tab,
    required this.line,
    required this.column,
    required this.diagnostics,
    required this.diagnosticsChecking,
    required this.lintEnabled,
    required this.onTapDiagnostics,
    required this.hasHighlights,
    required this.onClearHighlights,
    required this.onTapLanguage,
    required this.onTapEncoding,
    required this.onTapLineEnding,
    required this.onTapStats,
  });

  final EditorTab tab;
  final int line;
  final int column;
  final DiagnosticsResult? diagnostics;
  final bool diagnosticsChecking;
  final bool lintEnabled;
  final VoidCallback onTapDiagnostics;
  final bool hasHighlights;
  final VoidCallback onClearHighlights;
  final VoidCallback onTapLanguage;
  final VoidCallback onTapEncoding;
  final VoidCallback onTapLineEnding;
  final VoidCallback onTapStats;

  String _diagnosticsSummary(AppLocalizations l10n, DiagnosticsResult result) {
    final parts = <String>[];
    if (result.errorCount > 0) {
      parts.add(l10n.tr('diagnostics.statusErrors',
          params: {'count': result.errorCount}));
    }
    if (result.warningCount > 0) {
      parts.add(l10n.tr('diagnostics.statusWarnings',
          params: {'count': result.warningCount}));
    }
    if (parts.isEmpty) parts.add(l10n.tr('diagnostics.panelTitle'));
    return parts.join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final l10n = AppLocalizations.of(context);
    final tokens = AppThemeTokens.of(context);
    final border = theme.dividerTheme.color ?? scheme.outlineVariant;

    return Container(
      constraints: const BoxConstraints(minHeight: 36),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: scheme.surface,
        border: Border(top: BorderSide(color: border, width: 1)),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _StatusPill(
              icon: Icons.my_location_rounded,
              label: 'Ln $line, Col $column',
              tooltip: l10n.tr('files.fileStats'),
              onTap: onTapStats,
            ),
            if (tab.isReadOnly) ...[
              const SizedBox(width: 6),
              _StatusPill(
                icon: Icons.lock_outline_rounded,
                label: l10n.tr('editor.readOnly'),
                foreground: scheme.onSecondaryContainer,
                background: scheme.secondaryContainer,
                borderColor: scheme.secondary.withValues(alpha: 0.45),
              ),
            ],
            if (hasHighlights) ...[
              const SizedBox(width: 6),
              _StatusPill(
                icon: Icons.highlight_off_rounded,
                label: l10n.tr('phase3.clearHighlights'),
                tooltip: l10n.tr('phase3.clearHighlights'),
                onTap: onClearHighlights,
              ),
            ],
            if (tab.bookmarks.isNotEmpty) ...[
              const SizedBox(width: 6),
              _StatusPill(
                icon: Icons.bookmark_rounded,
                label: '${tab.bookmarks.length}',
                tooltip: l10n.tr('outline.bookmarks'),
              ),
            ],
            if (lintEnabled && diagnosticsChecking) ...[
              const SizedBox(width: 6),
              _StatusPill(
                icon: Icons.hourglass_top_rounded,
                label: l10n.tr('diagnostics.statusChecking'),
                tooltip: l10n.tr('diagnostics.panelTitle'),
                onTap: onTapDiagnostics,
              ),
            ],
            if (lintEnabled &&
                diagnostics != null &&
                !diagnostics!.isEmpty) ...[
              const SizedBox(width: 6),
              _StatusPill(
                icon: diagnostics!.hasErrors
                    ? Icons.error_outline_rounded
                    : Icons.warning_amber_rounded,
                label: _diagnosticsSummary(l10n, diagnostics!),
                tooltip: l10n.tr('diagnostics.panelTitle'),
                foreground: diagnostics!.hasErrors
                    ? scheme.onErrorContainer
                    : tokens.warning,
                background: diagnostics!.hasErrors
                    ? scheme.errorContainer
                    : scheme.surfaceContainerHigh,
                borderColor: (diagnostics!.hasErrors
                        ? scheme.error
                        : tokens.warning)
                    .withValues(alpha: 0.45),
                onTap: onTapDiagnostics,
              ),
            ],
            const SizedBox(width: 12),
            _StatusPill(
              icon: Icons.keyboard_return_rounded,
              label: tab.lineEnding,
              tooltip: l10n.tr('files.lineEnding'),
              onTap: onTapLineEnding,
            ),
            const SizedBox(width: 6),
            _StatusPill(
              icon: Icons.text_fields_rounded,
              label: tab.encoding.shortLabel,
              tooltip: l10n.tr('files.encoding'),
              onTap: onTapEncoding,
            ),
            const SizedBox(width: 6),
            _StatusPill(
              label: tab.language.badge,
              tooltip: l10n.tr('languages.selector'),
              foreground: tokens.badgeForeground,
              background: tokens.badgeBackground,
              borderColor: scheme.primary.withValues(alpha: 0.45),
              onTap: onTapLanguage,
            ),
          ],
        ),
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({
    required this.label,
    this.icon,
    this.tooltip,
    this.onTap,
    this.foreground,
    this.background,
    this.borderColor,
  });

  final String label;
  final IconData? icon;
  final String? tooltip;
  final VoidCallback? onTap;
  final Color? foreground;
  final Color? background;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final fg = foreground ?? scheme.onSurfaceVariant;
    final bg = background ?? scheme.surfaceContainerHigh;
    final border = borderColor ?? scheme.outlineVariant;
    final pill = Container(
      constraints: const BoxConstraints(minHeight: 24),
      padding: EdgeInsets.symmetric(horizontal: icon == null ? 8 : 6),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(AppRadii.sm),
        border: Border.all(color: border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: fg),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: TextStyle(
              fontFamily: 'monospace',
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: fg,
            ),
          ),
        ],
      ),
    );
    final tappable = onTap == null
        ? pill
        : InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(AppRadii.sm),
            child: pill,
          );
    final withTooltip =
        tooltip == null ? tappable : Tooltip(message: tooltip!, child: tappable);
    // One TalkBack node per pill: "<tooltip>: <value>" (or just the value when
    // there is no tooltip), with the tap action kept for actionable pills.
    final semanticsLabel = tooltip == null || tooltip == label
        ? label
        : '$tooltip: $label';
    return Semantics(
      container: true,
      button: onTap != null,
      label: semanticsLabel,
      onTap: onTap,
      excludeSemantics: true,
      child: withTooltip,
    );
  }
}

class _KeyHint extends StatelessWidget {
  const _KeyHint({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final parts = label.split(' + ');
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < parts.length; i++) ...[
          if (i > 0)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3),
              child: Text(
                '+',
                style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
              ),
            ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(4),
              border: Border.all(color: scheme.outlineVariant),
            ),
            child: Text(
              parts[i],
              style: TextStyle(
                fontFamily: 'monospace',
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: scheme.onSurface,
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _StatRow extends StatelessWidget {
  const _StatRow(this.label, this.value);
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(child: Text(label, style: Theme.of(context).textTheme.bodySmall)),
          Text(
            value,
            style: const TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}
