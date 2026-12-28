part of '../main.dart';

/// A list too long to scroll through (states, a state's thousand towns, a
/// city's areas), with a search box on top. Returns the picked name, or what
/// was typed when [allowCustom] and it is not in the list.
Future<String?> showSearchableOptionSheet(
  BuildContext context, {
  required String title,
  required List<String> options,
  String? selected,
  Map<String, String> notes = const {},
  bool allowCustom = false,
}) => showModalBottomSheet<String>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  backgroundColor: context.surfaceColor,
  builder: (_) => _SearchableOptionSheet(
    title: title,
    options: options,
    selected: selected,
    notes: notes,
    allowCustom: allowCustom,
  ),
);

class _SearchableOptionSheet extends StatefulWidget {
  const _SearchableOptionSheet({
    required this.title,
    required this.options,
    required this.selected,
    required this.notes,
    required this.allowCustom,
  });
  final String title;
  final List<String> options;
  final String? selected;

  /// A small text beside an option: how far an area is.
  final Map<String, String> notes;
  final bool allowCustom;

  @override
  State<_SearchableOptionSheet> createState() => _SearchableOptionSheetState();
}

class _SearchableOptionSheetState extends State<_SearchableOptionSheet> {
  String query = '';

  /// 0 starts with the text, 1 a word of it does, 2 holds it, 3 sounds like
  /// it ("Moosanagar" finds "Musa Nagar"); null when it does not match.
  int? _rank(String option, String typed, String sounds) {
    if (typed.isEmpty) return 0;
    final names = {option.toLowerCase(), context.tr(option).toLowerCase()};
    if (names.any((name) => name.startsWith(typed))) return 0;
    if (names.any(
      (name) => name
          .split(RegExp(r'[\s/&(),-]+'))
          .any((word) => word.startsWith(typed)),
    )) {
      return 1;
    }
    if (names.any((name) => name.contains(typed))) return 2;
    return sounds.length >= 3 && soundsLike(option).contains(sounds) ? 3 : null;
  }

  @override
  Widget build(BuildContext context) {
    final text = query.trim();
    final typed = text.toLowerCase();
    final sounds = soundsLike(typed);
    // One pass per rank keeps the list's own order inside each.
    final ranked = List.generate(4, (_) => <String>[]);
    for (final option in widget.options.toSet()) {
      final rank = _rank(option, typed, sounds);
      if (rank != null) ranked[rank].add(option);
    }
    final visible = [for (final group in ranked) ...group];
    final offerTyped =
        widget.allowCustom &&
        text.isNotEmpty &&
        !widget.options.any((option) => option.toLowerCase() == typed);
    Widget useTyped() => ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 20),
      leading: const Icon(LucideIcons.plus, color: brand),
      title: Text(
        context.trArgs('Use "{text}"', {'text': text}),
        style: const TextStyle(color: brand, fontWeight: FontWeight.w700),
      ),
      onTap: () => Navigator.pop(context, text),
    );
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * .75,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 8, 8),
              child: Row(
                children: [
                  Expanded(
                    child: AppText(
                      widget.title,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(LucideIcons.x, size: 20),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: TextField(
                // A short list is read, not searched: no keyboard over it.
                autofocus: widget.options.length > 20,
                textCapitalization: TextCapitalization.words,
                onChanged: (value) => setState(() => query = value),
                decoration: InputDecoration(
                  hintText: context.tr('Search'),
                  prefixIcon: const Icon(LucideIcons.search, size: 19),
                ),
              ),
            ),
            Expanded(
              child: visible.isEmpty && !offerTyped
                  ? const Center(child: AppText('No matching options'))
                  : ListView.builder(
                      itemCount: visible.length + (offerTyped ? 1 : 0),
                      itemBuilder: (_, index) {
                        // After the matches, so a listed name is picked first.
                        if (index == visible.length) return useTyped();
                        final option = visible[index];
                        final chosen = option == widget.selected;
                        final note = widget.notes[option];
                        return ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 20,
                          ),
                          title: AppText(
                            option,
                            style: TextStyle(
                              fontWeight: chosen
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              color: chosen ? brand : null,
                            ),
                          ),
                          trailing: chosen
                              ? const Icon(Icons.check, color: brand)
                              : note == null
                              ? null
                              : Text(
                                  note,
                                  style: TextStyle(
                                    color: context.mutedText,
                                    fontSize: 12,
                                  ),
                                ),
                          onTap: () => Navigator.pop(context, option),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A spelling-free key for Indian place names: no spaces or marks, long
/// vowels and common letter pairs folded, doubled letters once.
String soundsLike(String text) {
  var key = text.toLowerCase().replaceAll(RegExp(r'[^a-z]'), '');
  const pairs = {
    'oo': 'u',
    'ou': 'u',
    'ee': 'i',
    'aa': 'a',
    'ph': 'f',
    'sh': 's',
    'kh': 'k',
    'gh': 'g',
    'th': 't',
    'dh': 'd',
    'bh': 'b',
    'ch': 'c',
    'w': 'v',
    'z': 'j',
    'q': 'k',
    'y': 'i',
  };
  pairs.forEach((from, to) => key = key.replaceAll(from, to));
  return key.replaceAllMapped(RegExp(r'(.)\1+'), (match) => match[1]!);
}

/// A city's areas for the picker: nearest to the pin first (A–Z without
/// one), and how far each mapped one is.
class NearbyAreas {
  NearbyAreas(this.areas, double? latitude, double? longitude) {
    if (latitude == null || longitude == null) return;
    const distance = Distance();
    final pin = LatLng(latitude, longitude);
    for (final area in areas) {
      final point = pointOf(area);
      if (point != null) {
        _km['${area['name']}'] =
            distance.as(LengthUnit.Meter, pin, point) / 1000;
      }
    }
  }

  final List<Map<String, dynamic>> areas;
  final _km = <String, double>{};

  static LatLng? pointOf(Map<String, dynamic>? area) {
    final latitude = num.tryParse('${area?['latitude']}');
    final longitude = num.tryParse('${area?['longitude']}');
    return latitude == null || longitude == null
        ? null
        : LatLng(latitude.toDouble(), longitude.toDouble());
  }

  late final List<String> names = [
    ...(_km.keys.toList()..sort((a, b) => _km[a]!.compareTo(_km[b]!))),
    for (final area in areas)
      if (!_km.containsKey('${area['name']}')) '${area['name']}',
  ];

  late final Map<String, String> notes = {
    for (final entry in _km.entries)
      entry.key: '${entry.value.toStringAsFixed(entry.value < 10 ? 1 : 0)} km',
  };

  /// The few areas around the pin, offered as one-tap choices.
  late final List<String> closest = names
      .where((name) => (_km[name] ?? double.infinity) <= 10)
      .take(6)
      .toList();

  Map<String, dynamic>? find(String name) => areas
      .where((area) => '${area['name']}'.toLowerCase() == name.toLowerCase())
      .firstOrNull;

  /// Where the pin goes for [name]. A pin set by the phone stays where it is
  /// when the area is around it: it is the more exact of the two.
  LatLng? pinFor(String name, {required bool fromPhone}) {
    if (fromPhone && (_km[find(name)?['name']] ?? 0) <= 5) return null;
    return pointOf(find(name));
  }
}
