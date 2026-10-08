import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/legacy.dart';

import '../../../shared/data/local_api.dart';
import 'routine_providers.dart';

final workoutHistoryProvider = ChangeNotifierProvider<WorkoutHistoryController>(
  (ref) => WorkoutHistoryController(ref.read(workoutApiProvider)),
);

class WorkoutHistoryController extends ChangeNotifier {
  WorkoutHistoryController(this.api);
  final LocalApi api;
  final List<Map<String, dynamic>> items = [];
  final Set<String> hidden = {};
  final Map<String, Map<String, dynamic>> _pendingRestore = {};
  String? category;
  String? nextBefore;
  bool loading = false;
  bool loadingMore = false;
  bool failed = false;
  bool moreFailed = false;
  bool loaded = false;
  int _generation = 0;

  Future<void> refresh({String? filter, bool preserve = false}) async {
    category = filter;
    final generation = ++_generation;
    if (!preserve) {
      items.clear();
      nextBefore = null;
    }
    failed = false;
    moreFailed = false;
    if (!preserve) loaded = false;
    loading = !preserve;
    notifyListeners();
    try {
      final targetCount = preserve ? items.length : 50;
      final refreshed = <Map<String, dynamic>>[];
      String? cursor;
      do {
        final page = await api.workoutHistory(
          category: category,
          before: cursor,
        );
        final known = refreshed.map((item) => item['id']).toSet();
        for (final raw in page['items'] as List) {
          final item = Map<String, dynamic>.from(raw as Map);
          if (known.add(item['id'])) refreshed.add(item);
        }
        cursor = page['next_before'] as String?;
      } while (preserve && cursor != null && refreshed.length < targetCount);
      if (generation != _generation) return;
      items
        ..clear()
        ..addAll(refreshed);
      for (final pending in _pendingRestore.values) {
        if ((category == null || category == pending['category']) &&
            !items.any((item) => item['id'] == pending['id'])) {
          items.add(pending);
        }
      }
      nextBefore = cursor;
      _sort();
      loaded = true;
    } catch (_) {
      if (generation == _generation && !preserve) failed = true;
    } finally {
      if (generation == _generation) {
        loading = false;
        notifyListeners();
      }
    }
  }

  Future<void> loadMore() async {
    final cursor = nextBefore;
    if (cursor == null || loading || loadingMore) return;
    final generation = _generation;
    loadingMore = true;
    moreFailed = false;
    notifyListeners();
    try {
      final page = await api.workoutHistory(category: category, before: cursor);
      if (generation != _generation) return;
      _append(page);
    } catch (_) {
      if (generation == _generation) moreFailed = true;
    } finally {
      if (generation == _generation) {
        loadingMore = false;
        notifyListeners();
      }
    }
  }

  void _append(Map<String, dynamic> page) {
    final known = items.map((item) => item['id']).toSet();
    for (final raw in page['items'] as List) {
      final item = Map<String, dynamic>.from(raw as Map);
      if (known.add(item['id'])) items.add(item);
    }
    nextBefore = page['next_before'] as String?;
    _sort();
  }

  void _sort() => items.sort((a, b) {
    final date = (b['performed_at'] as String).compareTo(
      a['performed_at'] as String,
    );
    return date != 0 ? date : (a['id'] as String).compareTo(b['id'] as String);
  });

  Map<String, dynamic>? find(String id) {
    for (final item in items) {
      if (item['id'] == id) return item;
    }
    return null;
  }

  void replace(Map<String, dynamic> item) {
    _pendingRestore.remove(item['id']);
    items.removeWhere((old) => old['id'] == item['id']);
    if (category == null || category == item['category']) items.add(item);
    _sort();
    notifyListeners();
  }

  void hide(String id) {
    final item = find(id);
    if (item != null) _pendingRestore[id] = item;
    hidden.add(id);
    notifyListeners();
  }

  void unhide(String id) {
    hidden.remove(id);
    final pending = _pendingRestore[id];
    if (pending != null &&
        find(id) == null &&
        (category == null || category == pending['category'])) {
      items.add(pending);
      _sort();
    }
    notifyListeners();
  }
}
