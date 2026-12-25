import 'dart:async';
import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:webview_flutter/webview_flutter.dart';
import '../../core/l10n/app_localizations.dart';
import '../../core/models/editor_tab.dart';
import '../../core/services/workspace_controller.dart';
import '../../core/syntax/language_spec.dart';
import '../../core/theme/app_themes.dart';

class _ConsoleEntry {
  const _ConsoleEntry(this.level, this.message);
  final String level; // log | warn | error
  final String message;
}

/// Live offline preview for Markdown and HTML documents with Split View and JS Console.
class PreviewScreen extends StatefulWidget {
  const PreviewScreen({
    super.key,
    required this.tab,
    this.workspace,
    this.initialSplit = false,
  });

  final EditorTab tab;
  final WorkspaceController? workspace;
  final bool initialSplit;

  @override
  State<PreviewScreen> createState() => _PreviewScreenState();
}

class _PreviewScreenState extends State<PreviewScreen> {
  static const int _maxConsoleLogs = 200;

  WebViewController? _webCtrl;
  bool _showRaw = false;
  late bool _splitView;
  bool _showConsole = true;
  final List<_ConsoleEntry> _consoleLogs = [];
  Timer? _htmlReloadDebounce;

  bool get _isHtml => widget.tab.language == CodeLanguage.html;

  static const String _consoleInjector = '''
<script>
(function() {
  if (window.__stkConsoleHooked) return;
  window.__stkConsoleHooked = true;
  function send(level, args) {
    try {
      var msg = Array.prototype.slice.call(args).map(function(a) {
        if (typeof a === 'object') {
          try { return JSON.stringify(a); } catch (e) { return String(a); }
        }
        return String(a);
      }).join(' ');
      if (window.STKConsole && window.STKConsole.postMessage) {
        window.STKConsole.postMessage(JSON.stringify({level: level, message: msg}));
      }
    } catch (e) {}
  }
  ['log', 'warn', 'error'].forEach(function(lvl) {
    var orig = console[lvl];
    console[lvl] = function() {
      send(lvl, arguments);
      if (orig) orig.apply(console, arguments);
    };
  });
  window.addEventListener('error', function(e) {
    send('error', [e.message + (e.lineno ? ' (line ' + e.lineno + ')' : '')]);
  });
})();
</script>
''';

  String _injectConsoleHook(String html) {
    final headOpen = RegExp(r'<head\b[^>]*>', caseSensitive: false).firstMatch(html);
    if (headOpen != null) {
      return '${html.substring(0, headOpen.end)}\n$_consoleInjector${html.substring(headOpen.end)}';
    }
    final headClose = RegExp(r'</head\s*>', caseSensitive: false).firstMatch(html);
    if (headClose != null) {
      return '${html.substring(0, headClose.start)}$_consoleInjector\n${html.substring(headClose.start)}';
    }
    final htmlOpen = RegExp(r'<html\b[^>]*>', caseSensitive: false).firstMatch(html);
    if (htmlOpen != null) {
      return '${html.substring(0, htmlOpen.end)}\n$_consoleInjector${html.substring(htmlOpen.end)}';
    }
    final doctype = RegExp(r'<!DOCTYPE[^>]*>', caseSensitive: false).firstMatch(html);
    if (doctype != null) {
      return '${html.substring(0, doctype.end)}\n$_consoleInjector${html.substring(doctype.end)}';
    }
    return '$_consoleInjector\n$html';
  }

  void _loadHtml() {
    _consoleLogs.clear();
    _webCtrl?.loadHtmlString(_injectConsoleHook(widget.tab.content));
  }

  @override
  void initState() {
    super.initState();
    _splitView = widget.initialSplit;
    if (_isHtml) {
      _webCtrl = WebViewController()
        ..setJavaScriptMode(JavaScriptMode.unrestricted)
        ..addJavaScriptChannel(
          'STKConsole',
          onMessageReceived: (JavaScriptMessage msg) {
            if (!mounted) return;
            try {
              final map = json.decode(msg.message) as Map<String, dynamic>;
              _addConsoleLog(
                _ConsoleEntry(
                  map['level'] as String? ?? 'log',
                  map['message'] as String? ?? '',
                ),
              );
            } catch (_) {
              _addConsoleLog(_ConsoleEntry('log', msg.message));
            }
          },
        )
        ..loadHtmlString(_injectConsoleHook(widget.tab.content));
    }
  }

  void _addConsoleLog(_ConsoleEntry entry) {
    setState(() {
      _consoleLogs.add(entry);
      if (_consoleLogs.length > _maxConsoleLogs) {
        _consoleLogs.removeRange(0, _consoleLogs.length - _maxConsoleLogs);
      }
    });
  }

  void _refresh() {
    if (_isHtml) {
      _htmlReloadDebounce?.cancel();
      _loadHtml();
    }
    setState(() {});
  }

  @override
  void dispose() {
    _htmlReloadDebounce?.cancel();
    super.dispose();
  }

  Widget _buildRendered(ThemeData theme) {
    if (_isHtml) {
      return WebViewWidget(controller: _webCtrl!);
    }
    final scheme = theme.colorScheme;
    final base = theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurface) ??
        TextStyle(fontSize: 14, color: scheme.onSurface);
    final border = theme.dividerTheme.color ?? Colors.transparent;
    final markdownStyle = MarkdownStyleSheet(
      p: base,
      h1: theme.textTheme.headlineSmall?.copyWith(color: scheme.onSurface),
      h2: theme.textTheme.titleLarge?.copyWith(color: scheme.onSurface),
      h3: theme.textTheme.titleMedium?.copyWith(color: scheme.onSurface),
      h4: base.copyWith(fontWeight: FontWeight.w700),
      h5: base.copyWith(fontWeight: FontWeight.w600),
      h6: base.copyWith(fontWeight: FontWeight.w500),
      em: base.copyWith(fontStyle: FontStyle.italic),
      strong: base.copyWith(fontWeight: FontWeight.w700),
      a: base.copyWith(
        color: scheme.primary,
        decoration: TextDecoration.underline,
      ),
      blockquote: base,
      blockquoteDecoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(6),
        border: Border(left: BorderSide(color: scheme.primary, width: 3)),
      ),
      code: TextStyle(
        fontFamily: 'monospace',
        fontSize: 13,
        color: scheme.secondary,
        backgroundColor: scheme.surface,
      ),
      codeblockDecoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: border),
      ),
      listBullet: base,
      tableHead: base.copyWith(fontWeight: FontWeight.w600),
      tableBody: base,
      tableBorder: TableBorder.all(color: border),
      horizontalRuleDecoration: BoxDecoration(
        border: Border(top: BorderSide(color: border)),
      ),
    );
    return Markdown(
      data: widget.tab.content,
      selectable: true,
      styleSheet: markdownStyle,
    );
  }

  void _onEditorChanged() {
    final tab = widget.tab;
    tab.recordChange();
    widget.workspace?.persistSession();
    widget.workspace?.notifyTabUpdated();
    if (_isHtml) {
      _htmlReloadDebounce?.cancel();
      _htmlReloadDebounce = Timer(const Duration(milliseconds: 500), () {
        if (mounted) _loadHtml();
      });
    } else if (mounted) {
      setState(() {});
    }
  }

  Widget _buildEditorPane() {
    return Container(
      padding: const EdgeInsets.all(8),
      child: TextField(
        controller: widget.tab.controller,
        readOnly: widget.tab.isReadOnly,
        maxLines: null,
        expands: true,
        style: const TextStyle(fontFamily: 'monospace', fontSize: 13, height: 1.45),
        decoration: const InputDecoration(border: InputBorder.none),
        onChanged: (_) => _onEditorChanged(),
      ),
    );
  }

  Widget _buildConsoleDrawer(AppLocalizations l10n, ThemeData theme) {
    return Container(
      height: 150,
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        border: Border(
          top: BorderSide(color: theme.dividerTheme.color ?? theme.colorScheme.outlineVariant),
        ),
      ),
      child: Column(
        children: [
          Container(
            height: 34,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Row(
              children: [
                const Icon(Icons.terminal_rounded, size: 15),
                const SizedBox(width: 6),
                Text(
                  '${l10n.tr('phase4.jsConsole')} (${_consoleLogs.length})',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                ),
                const Spacer(),
                IconButton(
                  tooltip: l10n.tr('phase4.clearConsole'),
                  icon: const Icon(Icons.delete_outline_rounded, size: 16),
                  onPressed: () => setState(() => _consoleLogs.clear()),
                ),
              ],
            ),
          ),
          const Divider(),
          Expanded(
            child: _consoleLogs.isEmpty
                ? Center(
                    child: Text(
                      l10n.tr('phase4.consoleEmpty'),
                      style: theme.textTheme.bodySmall,
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    itemCount: _consoleLogs.length,
                    itemBuilder: (_, i) {
                      final entry = _consoleLogs[i];
                      final color = entry.level == 'error'
                          ? theme.colorScheme.error
                          : entry.level == 'warn'
                              ? AppThemeTokens.of(context).warning
                              : theme.colorScheme.onSurface;
                      return Text(
                        '[${entry.level.toUpperCase()}] ${entry.message}',
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 11.5,
                          color: color,
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final titleKey = _isHtml ? 'preview.htmlPreview' : 'preview.markdownPreview';

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.tr(titleKey)),
        actions: [
          IconButton(
            tooltip: l10n.tr('phase4.splitPreview'),
            icon: Icon(_splitView ? Icons.view_agenda_rounded : Icons.splitscreen_rounded),
            onPressed: () => setState(() {
              _splitView = !_splitView;
              _showRaw = false;
            }),
          ),
          if (_isHtml)
            IconButton(
              tooltip: l10n.tr('phase4.jsConsole'),
              icon: Icon(
                Icons.terminal_rounded,
                color: _showConsole ? theme.colorScheme.secondary : null,
              ),
              onPressed: () => setState(() => _showConsole = !_showConsole),
            ),
          IconButton(
            tooltip: l10n.tr('preview.rawSource'),
            icon: Icon(_showRaw ? Icons.visibility_rounded : Icons.code_rounded),
            onPressed: () => setState(() => _showRaw = !_showRaw),
          ),
          IconButton(
            tooltip: l10n.tr('preview.refresh'),
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _refresh,
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Column(
        children: [
          Expanded(
            child: _showRaw
                ? SingleChildScrollView(
                    padding: const EdgeInsets.all(14),
                    child: SelectableText(
                      widget.tab.content,
                      style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
                    ),
                  )
                : _splitView
                    ? Column(
                        children: [
                          Expanded(child: _buildEditorPane()),
                          const Divider(height: 2, thickness: 2),
                          Expanded(child: _buildRendered(theme)),
                        ],
                      )
                    : _buildRendered(theme),
          ),
          if (_isHtml && _showConsole && !_showRaw)
            _buildConsoleDrawer(l10n, theme),
        ],
      ),
      ),
    );
  }
}
