import 'models.dart';

/// Selection belongs to one device. Filtering never drops checked packages.
class AppSelection {
  final ids = <String>{};
  final query = AppQuery();
  String? _anchor;

  void reset() {
    clear();

    query
      ..filter = PackageFilter.all
      ..search = '';
  }

  void clear() {
    ids.clear();
    query.selectedOnly = false;
    _anchor = null;
  }

  void filter(PackageFilter value) {
    query
      ..filter = value
      ..selectedOnly = false;

    _anchor = null;
  }

  void check(
    String id,
    List<AppEntry> visible, {
    bool range = false,
    bool? checked,
  }) {
    final value = checked ?? !ids.contains(id);
    final start = visible.indexWhere((app) => app.id == _anchor);
    final end = visible.indexWhere((app) => app.id == id);

    if (range && start >= 0 && end >= 0) {
      final first = start < end ? start : end;
      final last = start > end ? start : end;

      setAll(visible.getRange(first, last + 1), value);
    } else {
      _anchor = id;

      if (value) {
        ids.add(id);
      } else {
        ids.remove(id);
      }
    }

    _resetIfEmpty();
  }

  void setAll(Iterable<AppEntry> apps, bool checked) {
    final names = apps.map((app) => app.id);

    if (checked) {
      ids.addAll(names);
    } else {
      ids.removeAll(names);
    }

    _resetIfEmpty();
  }

  void retain(List<AppEntry> apps) {
    ids.retainAll(apps.map((app) => app.id));
    _resetIfEmpty();
  }

  Set<String> loadPreset(Set<String> packages, List<AppEntry> apps) {
    final available = apps.map((app) => app.id).toSet();
    final known = packages.intersection(available);

    if (known.isNotEmpty) {
      reset();
      ids.addAll(known);
      query.selectedOnly = true;
    }

    return packages.difference(known);
  }

  void _resetIfEmpty() {
    if (ids.isEmpty) {
      query.selectedOnly = false;
    }
  }
}
