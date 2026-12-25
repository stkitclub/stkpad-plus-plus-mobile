/// A user-defined symbol chip added to the developer toolbar.
class ToolbarCustomSymbol {
  const ToolbarCustomSymbol({
    required this.symbol,
    this.name = '',
    this.category = ToolbarSymbolCategory.other,
    this.cursorInside = false,
  });

  /// Longest symbol (in Unicode code points) accepted by the add dialog.
  static const int maxSymbolLength = 4;

  /// Text inserted into the editor when the chip is tapped.
  final String symbol;

  /// Optional short label shown in the chip tooltip.
  final String name;

  /// Grouping used in the customizer/add dialog.
  final ToolbarSymbolCategory category;

  /// When true the caret is placed in the middle of the inserted text, which
  /// is handy for pairs such as `()`, `[]` or `<>`.
  final bool cursorInside;

  String get tooltip => name.trim().isEmpty ? symbol : name.trim();

  Map<String, dynamic> toJson() => {
        'symbol': symbol,
        if (name.isNotEmpty) 'name': name,
        'category': category.name,
        'cursorInside': cursorInside,
      };

  factory ToolbarCustomSymbol.fromJson(Map<String, dynamic> json) {
    final rawSymbol = json['symbol'];
    final rawName = json['name'];
    final rawCategory = json['category'];
    return ToolbarCustomSymbol(
      symbol: rawSymbol is String ? rawSymbol : '',
      name: rawName is String ? rawName : '',
      category: ToolbarSymbolCategory.values.firstWhere(
        (c) => c.name == rawCategory,
        orElse: () => ToolbarSymbolCategory.other,
      ),
      cursorInside: json['cursorInside'] == true,
    );
  }

  ToolbarCustomSymbol copyWith({
    String? symbol,
    String? name,
    ToolbarSymbolCategory? category,
    bool? cursorInside,
  }) {
    return ToolbarCustomSymbol(
      symbol: symbol ?? this.symbol,
      name: name ?? this.name,
      category: category ?? this.category,
      cursorInside: cursorInside ?? this.cursorInside,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is ToolbarCustomSymbol &&
      other.symbol == symbol &&
      other.name == name &&
      other.category == category &&
      other.cursorInside == cursorInside;

  @override
  int get hashCode => Object.hash(symbol, name, category, cursorInside);

  @override
  String toString() => 'ToolbarCustomSymbol($symbol, $category)';
}

/// Category of a custom toolbar symbol.
enum ToolbarSymbolCategory {
  brackets,
  operators,
  punctuation,
  quotes,
  other,
}

extension ToolbarSymbolCategoryX on ToolbarSymbolCategory {
  String get l10nKey {
    switch (this) {
      case ToolbarSymbolCategory.brackets:
        return 'toolbar.categoryBrackets';
      case ToolbarSymbolCategory.operators:
        return 'toolbar.categoryOperators';
      case ToolbarSymbolCategory.punctuation:
        return 'toolbar.categoryPunctuation';
      case ToolbarSymbolCategory.quotes:
        return 'toolbar.categoryQuotes';
      case ToolbarSymbolCategory.other:
        return 'toolbar.categoryOther';
    }
  }
}
