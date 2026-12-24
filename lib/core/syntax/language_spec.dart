/// Supported languages for syntax highlighting, auto-detection, and commenting.
enum CodeLanguage {
  plainText,
  python,
  javascript,
  typescript,
  html,
  css,
  c,
  cpp,
  java,
  csharp,
  php,
  sql,
  json,
  xml,
  markdown,
  yaml,
  bash,
}

extension CodeLanguageX on CodeLanguage {
  String get key {
    switch (this) {
      case CodeLanguage.plainText:
        return 'plainText';
      case CodeLanguage.python:
        return 'python';
      case CodeLanguage.javascript:
        return 'javascript';
      case CodeLanguage.typescript:
        return 'typescript';
      case CodeLanguage.html:
        return 'html';
      case CodeLanguage.css:
        return 'css';
      case CodeLanguage.c:
        return 'c';
      case CodeLanguage.cpp:
        return 'cpp';
      case CodeLanguage.java:
        return 'java';
      case CodeLanguage.csharp:
        return 'csharp';
      case CodeLanguage.php:
        return 'php';
      case CodeLanguage.sql:
        return 'sql';
      case CodeLanguage.json:
        return 'json';
      case CodeLanguage.xml:
        return 'xml';
      case CodeLanguage.markdown:
        return 'markdown';
      case CodeLanguage.yaml:
        return 'yaml';
      case CodeLanguage.bash:
        return 'bash';
    }
  }

  String get l10nKey => 'languages.$key';

  String get badge {
    switch (this) {
      case CodeLanguage.plainText:
        return 'TXT';
      case CodeLanguage.python:
        return 'PY';
      case CodeLanguage.javascript:
        return 'JS';
      case CodeLanguage.typescript:
        return 'TS';
      case CodeLanguage.html:
        return 'HTML';
      case CodeLanguage.css:
        return 'CSS';
      case CodeLanguage.c:
        return 'C';
      case CodeLanguage.cpp:
        return 'C++';
      case CodeLanguage.java:
        return 'JAVA';
      case CodeLanguage.csharp:
        return 'C#';
      case CodeLanguage.php:
        return 'PHP';
      case CodeLanguage.sql:
        return 'SQL';
      case CodeLanguage.json:
        return 'JSON';
      case CodeLanguage.xml:
        return 'XML';
      case CodeLanguage.markdown:
        return 'MD';
      case CodeLanguage.yaml:
        return 'YAML';
      case CodeLanguage.bash:
        return 'SH';
    }
  }

  String get defaultExtension {
    switch (this) {
      case CodeLanguage.plainText:
        return 'txt';
      case CodeLanguage.python:
        return 'py';
      case CodeLanguage.javascript:
        return 'js';
      case CodeLanguage.typescript:
        return 'ts';
      case CodeLanguage.html:
        return 'html';
      case CodeLanguage.css:
        return 'css';
      case CodeLanguage.c:
        return 'c';
      case CodeLanguage.cpp:
        return 'cpp';
      case CodeLanguage.java:
        return 'java';
      case CodeLanguage.csharp:
        return 'cs';
      case CodeLanguage.php:
        return 'php';
      case CodeLanguage.sql:
        return 'sql';
      case CodeLanguage.json:
        return 'json';
      case CodeLanguage.xml:
        return 'xml';
      case CodeLanguage.markdown:
        return 'md';
      case CodeLanguage.yaml:
        return 'yaml';
      case CodeLanguage.bash:
        return 'sh';
    }
  }

  String? get lineCommentPrefix {
    switch (this) {
      case CodeLanguage.python:
      case CodeLanguage.yaml:
      case CodeLanguage.bash:
        return '#';
      case CodeLanguage.sql:
        return '--';
      case CodeLanguage.javascript:
      case CodeLanguage.typescript:
      case CodeLanguage.c:
      case CodeLanguage.cpp:
      case CodeLanguage.java:
      case CodeLanguage.csharp:
      case CodeLanguage.php:
        return '//';
      default:
        return null;
    }
  }

  /// Languages whose line comments start with `#`.
  bool get usesHashLineComment =>
      this == CodeLanguage.python ||
      this == CodeLanguage.yaml ||
      this == CodeLanguage.bash ||
      this == CodeLanguage.php;

  /// Languages whose block comments are `/* ... */`.
  bool get usesSlashBlockComment =>
      this == CodeLanguage.javascript ||
      this == CodeLanguage.typescript ||
      this == CodeLanguage.css ||
      this == CodeLanguage.c ||
      this == CodeLanguage.cpp ||
      this == CodeLanguage.java ||
      this == CodeLanguage.csharp ||
      this == CodeLanguage.php ||
      this == CodeLanguage.sql;

  /// Languages whose block comments are `<!-- ... -->`.
  bool get usesHtmlComments =>
      this == CodeLanguage.html ||
      this == CodeLanguage.xml ||
      this == CodeLanguage.markdown;

  bool get supportsPreview =>
      this == CodeLanguage.markdown || this == CodeLanguage.html;

  static CodeLanguage fromKey(String? value) {
    return CodeLanguage.values.firstWhere(
      (e) => e.key == value,
      orElse: () => CodeLanguage.plainText,
    );
  }

  static CodeLanguage detectFromFileName(String fileName) {
    final lower = fileName.toLowerCase();
    final dot = lower.lastIndexOf('.');
    if (dot < 0 || dot == lower.length - 1) return CodeLanguage.plainText;
    final ext = lower.substring(dot + 1);
    switch (ext) {
      case 'py':
      case 'pyw':
        return CodeLanguage.python;
      case 'js':
      case 'mjs':
      case 'cjs':
      case 'jsx':
        return CodeLanguage.javascript;
      case 'ts':
      case 'tsx':
        return CodeLanguage.typescript;
      case 'html':
      case 'htm':
        return CodeLanguage.html;
      case 'css':
      case 'scss':
      case 'less':
        return CodeLanguage.css;
      case 'c':
      case 'h':
        return CodeLanguage.c;
      case 'cpp':
      case 'cc':
      case 'cxx':
      case 'hpp':
        return CodeLanguage.cpp;
      case 'java':
        return CodeLanguage.java;
      case 'cs':
        return CodeLanguage.csharp;
      case 'php':
        return CodeLanguage.php;
      case 'sql':
        return CodeLanguage.sql;
      case 'json':
        return CodeLanguage.json;
      case 'xml':
      case 'svg':
      case 'plist':
        return CodeLanguage.xml;
      case 'md':
      case 'markdown':
        return CodeLanguage.markdown;
      case 'yaml':
      case 'yml':
        return CodeLanguage.yaml;
      case 'sh':
      case 'bash':
      case 'zsh':
        return CodeLanguage.bash;
      default:
        return CodeLanguage.plainText;
    }
  }
}

/// Complete keyword tables for syntax highlighting across all supported languages.
class LanguageKeywords {
  LanguageKeywords._();

  static const Set<String> python = {
    'False', 'None', 'True', 'and', 'as', 'assert', 'async', 'await', 'break',
    'class', 'continue', 'def', 'del', 'elif', 'else', 'except', 'finally',
    'for', 'from', 'global', 'if', 'import', 'in', 'is', 'lambda', 'nonlocal',
    'not', 'or', 'pass', 'raise', 'return', 'try', 'while', 'with', 'yield',
    'match', 'case', 'print', 'self', 'super', 'len', 'range', 'str', 'int',
    'float', 'list', 'dict', 'set', 'tuple', 'bool',
  };

  static const Set<String> jsTs = {
    'break', 'case', 'catch', 'class', 'const', 'continue', 'debugger',
    'default', 'delete', 'do', 'else', 'enum', 'export', 'extends', 'false',
    'finally', 'for', 'function', 'if', 'implements', 'import', 'in',
    'instanceof', 'interface', 'let', 'new', 'null', 'package', 'private',
    'protected', 'public', 'return', 'static', 'super', 'switch', 'this',
    'throw', 'true', 'try', 'type', 'typeof', 'undefined', 'var', 'void',
    'while', 'with', 'yield', 'async', 'await', 'as', 'from', 'of', 'readonly',
    'abstract', 'any', 'boolean', 'number', 'string', 'symbol', 'unknown', 'never',
  };

  static const Set<String> cCpp = {
    'auto', 'break', 'case', 'char', 'const', 'continue', 'default', 'do',
    'double', 'else', 'enum', 'extern', 'float', 'for', 'goto', 'if', 'inline',
    'int', 'long', 'register', 'return', 'short', 'signed', 'sizeof', 'static',
    'struct', 'switch', 'typedef', 'union', 'unsigned', 'void', 'volatile',
    'while', 'bool', 'catch', 'class', 'constexpr', 'delete', 'explicit',
    'false', 'friend', 'namespace', 'new', 'noexcept', 'nullptr', 'operator',
    'override', 'private', 'protected', 'public', 'template', 'this', 'throw',
    'true', 'try', 'typename', 'using', 'virtual', 'std', 'string', 'vector',
    'include', 'define', 'ifdef', 'endif', 'pragma',
  };

  static const Set<String> java = {
    'abstract', 'assert', 'boolean', 'break', 'byte', 'case', 'catch', 'char',
    'class', 'const', 'continue', 'default', 'do', 'double', 'else', 'enum',
    'extends', 'false', 'final', 'finally', 'float', 'for', 'if', 'implements',
    'import', 'instanceof', 'int', 'interface', 'long', 'native', 'new', 'null',
    'package', 'private', 'protected', 'public', 'return', 'short', 'static',
    'super', 'switch', 'synchronized', 'this', 'throw', 'throws', 'transient',
    'true', 'try', 'var', 'void', 'volatile', 'while', 'String', 'System',
  };

  static const Set<String> csharp = {
    'abstract', 'as', 'async', 'await', 'base', 'bool', 'break', 'byte', 'case',
    'catch', 'char', 'checked', 'class', 'const', 'continue', 'decimal',
    'default', 'delegate', 'do', 'double', 'else', 'enum', 'event', 'explicit',
    'extern', 'false', 'finally', 'fixed', 'float', 'for', 'foreach', 'goto',
    'if', 'implicit', 'in', 'int', 'interface', 'internal', 'is', 'lock',
    'long', 'namespace', 'new', 'null', 'object', 'operator', 'out', 'override',
    'params', 'private', 'protected', 'public', 'readonly', 'ref', 'return',
    'sbyte', 'sealed', 'short', 'sizeof', 'static', 'string', 'struct',
    'switch', 'this', 'throw', 'true', 'try', 'typeof', 'uint', 'ulong',
    'unchecked', 'unsafe', 'ushort', 'using', 'var', 'virtual', 'void',
    'volatile', 'while', 'record',
  };

  static const Set<String> php = {
    'abstract', 'and', 'array', 'as', 'break', 'callable', 'case', 'catch',
    'class', 'clone', 'const', 'continue', 'declare', 'default', 'die', 'do',
    'echo', 'else', 'elseif', 'empty', 'endfor', 'endforeach', 'endif',
    'endswitch', 'endwhile', 'eval', 'exit', 'extends', 'false', 'final',
    'finally', 'fn', 'for', 'foreach', 'function', 'global', 'goto', 'if',
    'implements', 'include', 'include_once', 'instanceof', 'interface',
    'isset', 'list', 'match', 'namespace', 'new', 'null', 'or', 'print',
    'private', 'protected', 'public', 'readonly', 'require', 'require_once',
    'return', 'static', 'switch', 'throw', 'trait', 'true', 'try', 'unset',
    'use', 'var', 'while', 'xor', 'yield',
  };

  static const Set<String> sql = {
    'SELECT', 'FROM', 'WHERE', 'INSERT', 'INTO', 'VALUES', 'UPDATE', 'SET',
    'DELETE', 'CREATE', 'TABLE', 'DROP', 'ALTER', 'ADD', 'INDEX', 'PRIMARY',
    'KEY', 'FOREIGN', 'REFERENCES', 'JOIN', 'INNER', 'LEFT', 'RIGHT', 'FULL',
    'OUTER', 'ON', 'AS', 'AND', 'OR', 'NOT', 'NULL', 'IS', 'IN', 'LIKE',
    'BETWEEN', 'ORDER', 'BY', 'ASC', 'DESC', 'GROUP', 'HAVING', 'LIMIT',
    'OFFSET', 'DISTINCT', 'UNION', 'ALL', 'CASE', 'WHEN', 'THEN', 'ELSE',
    'END', 'COUNT', 'SUM', 'AVG', 'MIN', 'MAX', 'BEGIN', 'COMMIT', 'ROLLBACK',
    'INT', 'INTEGER', 'VARCHAR', 'TEXT', 'BOOLEAN', 'DATE', 'TIMESTAMP', 'FLOAT',
  };

  static const Set<String> bash = {
    'if', 'then', 'else', 'elif', 'fi', 'case', 'esac', 'for', 'select',
    'while', 'until', 'do', 'done', 'in', 'function', 'time', 'echo', 'printf',
    'cd', 'ls', 'cp', 'mv', 'rm', 'mkdir', 'chmod', 'chown', 'grep', 'sed',
    'awk', 'cat', 'exit', 'export', 'local', 'readonly', 'return', 'set',
    'shift', 'source', 'true', 'false', 'sudo', 'apt', 'git', 'flutter', 'curl',
  };

  static Set<String> forLanguage(CodeLanguage lang) {
    switch (lang) {
      case CodeLanguage.python:
        return python;
      case CodeLanguage.javascript:
      case CodeLanguage.typescript:
        return jsTs;
      case CodeLanguage.c:
      case CodeLanguage.cpp:
        return cCpp;
      case CodeLanguage.java:
        return java;
      case CodeLanguage.csharp:
        return csharp;
      case CodeLanguage.php:
        return php;
      case CodeLanguage.sql:
        return sql;
      case CodeLanguage.bash:
        return bash;
      default:
        return const {};
    }
  }
}
