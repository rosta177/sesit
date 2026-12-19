/// Datový model sešitů a bloků podle architektury (kap. 6).
library;

/// Typ papíru sešitu. Kreslí se jako pozadí, nikdy se neukládá do kresby.
enum Paper { plain, grid, lined }

/// Typy bloků. V prototypu jsou implementované `text` a `drawing`.
enum BlockType { text, drawing, photo, table, twoColumn, form, pdf, attachment }

/// Odkud blok pochází. Bloky od AI asistenta jsou označené.
enum BlockSource { user, ai }

T _enumByName<T extends Enum>(List<T> values, Object? name, T fallback) {
  for (final v in values) {
    if (v.name == name) return v;
  }
  return fallback;
}

DateTime _time(Object? v) =>
    DateTime.fromMillisecondsSinceEpoch((v as num?)?.toInt() ?? 0);

/// Sešit: jeden nekonečný dokument k tématu nebo projektu.
class Notebook {
  const Notebook({
    required this.id,
    required this.title,
    required this.color,
    required this.order,
    required this.createdAt,
    required this.updatedAt,
    this.background,
    this.paper = Paper.grid,
    this.deleted = false,
  });

  final String id;
  final String title;

  /// Barevné označení jako ARGB číslo.
  final int color;

  /// Barva pozadí (ARGB), `null` = výchozí.
  final int? background;
  final Paper paper;

  /// Frakční index v seznamu sešitů.
  final String order;
  final DateTime createdAt;
  final DateTime updatedAt;
  final bool deleted;

  Notebook copyWith({
    String? title,
    int? color,
    int? Function()? background,
    Paper? paper,
    String? order,
    DateTime? updatedAt,
    bool? deleted,
  }) => Notebook(
    id: id,
    title: title ?? this.title,
    color: color ?? this.color,
    background: background != null ? background() : this.background,
    paper: paper ?? this.paper,
    order: order ?? this.order,
    createdAt: createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    deleted: deleted ?? this.deleted,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'title': title,
    'color': color,
    'background': background,
    'paper': paper.name,
    'order': order,
    'createdAt': createdAt.millisecondsSinceEpoch,
    'updatedAt': updatedAt.millisecondsSinceEpoch,
    'deleted': deleted,
  };

  factory Notebook.fromJson(Map<String, Object?> j) => Notebook(
    id: j['id']! as String,
    title: (j['title'] as String?) ?? '',
    color: (j['color'] as num?)?.toInt() ?? 0xFF607D8B,
    background: (j['background'] as num?)?.toInt(),
    paper: _enumByName(Paper.values, j['paper'], Paper.grid),
    order: j['order']! as String,
    createdAt: _time(j['createdAt']),
    updatedAt: _time(j['updatedAt']),
    deleted: (j['deleted'] as bool?) ?? false,
  );
}

/// Blok sešitu. Obsah podle typu je v [data].
class Block {
  const Block({
    required this.id,
    required this.notebookId,
    required this.type,
    required this.order,
    required this.createdAt,
    required this.updatedAt,
    this.data = const {},
    this.searchText = '',
    this.source = BlockSource.user,
    this.schema = currentSchema,
    this.deleted = false,
  });

  /// Verze formátu dat, aby šel model rozšiřovat bez rozbití starých záznamů.
  static const int currentSchema = 1;

  final String id;
  final String notebookId;
  final BlockType type;
  final String order;
  final DateTime createdAt;
  final DateTime updatedAt;
  final Map<String, Object?> data;
  final String searchText;
  final BlockSource source;
  final int schema;
  final bool deleted;

  /// Text textového bloku (prázdný řetězec u jiných typů).
  String get text => (data['text'] as String?) ?? '';

  Block copyWith({
    String? notebookId,
    String? order,
    DateTime? updatedAt,
    Map<String, Object?>? data,
    String? searchText,
    bool? deleted,
  }) => Block(
    id: id,
    notebookId: notebookId ?? this.notebookId,
    type: type,
    order: order ?? this.order,
    createdAt: createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    data: data ?? this.data,
    searchText: searchText ?? this.searchText,
    source: source,
    schema: schema,
    deleted: deleted ?? this.deleted,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'notebookId': notebookId,
    'type': type.name,
    'order': order,
    'createdAt': createdAt.millisecondsSinceEpoch,
    'updatedAt': updatedAt.millisecondsSinceEpoch,
    'data': data,
    'searchText': searchText,
    'source': source.name,
    'schema': schema,
    'deleted': deleted,
  };

  factory Block.fromJson(Map<String, Object?> j) => Block(
    id: j['id']! as String,
    notebookId: j['notebookId']! as String,
    type: _enumByName(BlockType.values, j['type'], BlockType.text),
    order: j['order']! as String,
    createdAt: _time(j['createdAt']),
    updatedAt: _time(j['updatedAt']),
    data: Map<String, Object?>.from((j['data'] as Map?) ?? const {}),
    searchText: (j['searchText'] as String?) ?? '',
    source: _enumByName(BlockSource.values, j['source'], BlockSource.user),
    schema: (j['schema'] as num?)?.toInt() ?? 1,
    deleted: (j['deleted'] as bool?) ?? false,
  );
}
