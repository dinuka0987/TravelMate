class PackingList {
  const PackingList({
    required this.id,
    required this.title,
    required this.participants,
    this.planId = '',
    this.deleting = false,
    this.memberUids = const [],
    this.itemOrder = const [],
    this.listOrder,
  });
  final String id, title, planId;
  final int participants;
  final bool deleting;
  final List<String> memberUids;
  final List<String> itemOrder;
  final int? listOrder;
  bool get followsPlan => planId == id && planId.isNotEmpty;
  static List<PackingList> ordered(List<PackingList> lists) {
    final positions = {for (var i = 0; i < lists.length; i++) lists[i].id: i};
    return [...lists]..sort((a, b) {
      final order = (a.listOrder ?? 1000).compareTo(b.listOrder ?? 1000);
      return order != 0 ? order : positions[a.id]!.compareTo(positions[b.id]!);
    });
  }

  List<PackingItem> orderedItems(List<PackingItem> items) {
    final byId = {for (final item in items) item.id: item};
    return [
      for (final id in itemOrder)
        if (byId.containsKey(id)) byId.remove(id)!,
      ...byId.values,
    ];
  }

  String get participantLabel =>
      '$participants participant${participants == 1 ? '' : 's'}';
  factory PackingList.fromMap(String id, Map<String, dynamic> data) =>
      PackingList(
        id: id,
        title: data['title'] as String,
        participants: (data['memberUids'] as List? ?? const []).length + 1,
        planId: data['planId'] as String,
        deleting: data['deleting'] == true,
        listOrder: data['listOrder'] as int?,
        memberUids: List<String>.from(data['memberUids'] as List? ?? const []),
        itemOrder: (data['itemOrder'] as List? ?? const [])
            .whereType<String>()
            .toList(),
      );
  static void validate(String title, int participants, String planId) {
    if (title.trim().isEmpty ||
        title.trim().length > 80 ||
        participants < 1 ||
        participants > 1000 ||
        planId.length > 128) {
      throw const FormatException(
        'Check the list name and linked plan. List names can have up to 80 characters.',
      );
    }
  }
}

enum QuantityMode {
  shared('For the whole group'),
  perPerson('Per person'),
  capacity('People per item');

  const QuantityMode(this.label);
  final String label;
}

class PackingItem {
  const PackingItem({
    required this.id,
    required this.name,
    required this.category,
    required this.quantity,
    required this.mode,
    this.unit = 'items',
    this.notes = '',
    this.packedFor = 0,
  });
  static const categories = [
    'Camping',
    'Transport',
    'Lighting',
    'Food',
    'Snacks',
    'Clothing',
    'Health',
    'Documents',
    'Other',
  ];
  final String id, name, category, unit, notes;
  final double quantity;
  final QuantityMode mode;
  final int packedFor;
  double total(int participants) => switch (mode) {
    QuantityMode.shared => quantity,
    QuantityMode.perPerson => quantity * participants,
    QuantityMode.capacity => (participants / quantity).ceilToDouble(),
  };
  bool isPacked(int participants) =>
      packedFor > 0 &&
      (mode == QuantityMode.shared || packedFor == participants);
  static String amount(double value) => value == value.roundToDouble()
      ? value.toInt().toString()
      : value.toStringAsFixed(2).replaceFirst(RegExp(r'0+$'), '');
  String totalLabel(int participants) => '${amount(total(participants))} $unit';
  String get calculationLabel => switch (mode) {
    QuantityMode.shared => 'For the whole group',
    QuantityMode.perPerson => '${amount(quantity)} $unit per person',
    QuantityMode.capacity => '${amount(quantity)} people per item',
  };
  void validate() {
    if (name.trim().isEmpty ||
        name.trim().length > 120 ||
        !categories.contains(category) ||
        !quantity.isFinite ||
        quantity < .01 ||
        quantity > 10000 ||
        (mode == QuantityMode.capacity &&
            (quantity < 1 || quantity != quantity.roundToDouble())) ||
        unit.trim().isEmpty ||
        unit.trim().length > 20 ||
        notes.trim().length > 1000 ||
        packedFor < 0 ||
        packedFor > 1000) {
      throw const FormatException(
        'Check the item name, quantity, unit and notes. Capacity must be a whole number of people.',
      );
    }
  }

  Map<String, dynamic> toMap() => {
    'name': name.trim(),
    'category': category,
    'quantity': mode == QuantityMode.capacity ? quantity.toInt() : quantity,
    'mode': mode.name,
    'unit': unit.trim(),
    'notes': notes.trim(),
    'packedFor': packedFor,
  };
  factory PackingItem.fromMap(String id, Map<String, dynamic> data) =>
      PackingItem(
        id: id,
        name: data['name'] as String,
        category: data['category'] as String,
        quantity: (data['quantity'] as num).toDouble(),
        mode: QuantityMode.values.byName(data['mode'] as String),
        unit: data['unit'] as String,
        notes: data['notes'] as String,
        packedFor: data['packedFor'] as int,
      );
}
