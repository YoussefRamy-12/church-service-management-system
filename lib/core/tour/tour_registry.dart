import 'package:flutter/widgets.dart';

/// Per-screen registry mapping tour target IDs to their [GlobalKey]s.
///
/// Owned by [TourRegistryScope] and cleared when the scope is disposed.
class TourRegistry {
  final Map<String, GlobalKey> _keys = {};
  final Map<String, GlobalKey> _reservedKeys = {};
  final Map<String, List<GlobalKey>> _liveKeys = {};

  /// Registers [key] for [id].
  void register(String id, GlobalKey key) {
    final live = _liveKeys.putIfAbsent(id, () => <GlobalKey>[]);
    if (!live.contains(key)) live.add(key);
    _keys[id] = key;
    _reservedKeys[id] = key;
  }

  /// Unregisters [id] only if it still maps to [key].
  void unregister(String id, GlobalKey key) {
    final live = _liveKeys[id];
    live?.remove(key);
    if (_keys[id] == key) {
      if (live != null && live.isNotEmpty) {
        final promoted = live.first;
        _keys[id] = promoted;
        _reservedKeys[id] = promoted;
      } else {
        _keys.remove(id);
      }
    }
    if (live != null && live.isEmpty) {
      _liveKeys.remove(id);
    }
  }

  /// Returns an existing or reserved [GlobalKey] for [id], creating one if
  /// needed so targets that mount lazily inside `beforeStep` or lists can
  /// adopt the exact key referenced by [TargetFocus].
  GlobalKey reserveKey(String id) {
    final active = _keys[id];
    if (active != null) return active;
    return _reservedKeys.putIfAbsent(id, GlobalKey.new);
  }

  /// Claims the reserved [GlobalKey] for [id] when mounting a [TourTarget],
  /// or tracks a distinct live key if another widget currently holds it
  /// (promoting it automatically if the prior holder disposes on rebuild).
  GlobalKey claimOrCreateKey(String id) {
    final live = _liveKeys.putIfAbsent(id, () => <GlobalKey>[]);
    final active = _keys[id];
    if (active != null && active.currentContext != null) {
      final fresh = GlobalKey();
      live.add(fresh);
      return fresh;
    }
    final reserved = _reservedKeys[id];
    if (reserved != null && reserved.currentContext == null) {
      if (!live.contains(reserved)) live.add(reserved);
      _keys[id] = reserved;
      return reserved;
    }
    final created = GlobalKey();
    live.add(created);
    _keys[id] = created;
    _reservedKeys[id] = created;
    return created;
  }

  /// Returns the [GlobalKey] for [id], or `null` if not registered.
  GlobalKey? getKey(String id) => _keys[id];

  /// Returns `true` if [id] is registered and currently mounted with a context.
  bool isMounted(String id) => _keys[id]?.currentContext != null;

  /// Clears all registered keys.
  void clear() {
    _keys.clear();
    _reservedKeys.clear();
    _liveKeys.clear();
  }
}

class _TourRegistryInherited extends InheritedWidget {
  const _TourRegistryInherited({
    required this.registry,
    required super.child,
  });

  final TourRegistry registry;

  @override
  bool updateShouldNotify(_TourRegistryInherited oldWidget) =>
      registry != oldWidget.registry;
}

/// Provides a per-screen [TourRegistry] to its descendant [TourTarget]s.
///
/// Released automatically when the scope is disposed; never uses a global
/// singleton.
class TourRegistryScope extends StatefulWidget {
  const TourRegistryScope({
    super.key,
    required this.child,
  });

  final Widget child;

  /// Returns the nearest [TourRegistry], or `null` if none is in scope.
  static TourRegistry? maybeOf(BuildContext context) {
    return context
        .dependOnInheritedWidgetOfExactType<_TourRegistryInherited>()
        ?.registry;
  }

  /// Returns the nearest [TourRegistry]. Throws if none is in scope.
  static TourRegistry of(BuildContext context) {
    final registry = maybeOf(context);
    assert(registry != null, 'No TourRegistryScope found in context');
    return registry!;
  }

  @override
  State<TourRegistryScope> createState() => _TourRegistryScopeState();
}

class _TourRegistryScopeState extends State<TourRegistryScope> {
  final TourRegistry _registry = TourRegistry();

  @override
  void dispose() {
    _registry.clear();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return _TourRegistryInherited(
      registry: _registry,
      child: widget.child,
    );
  }
}

/// Marks [child] as a tour target identified by [id] within the nearest
/// [TourRegistryScope].
///
/// Owns its own [GlobalKey] on an internal [KeyedSubtree] so any existing [Key]
/// on [child] is never replaced.
class TourTarget extends StatefulWidget {
  const TourTarget({
    super.key,
    required this.id,
    required this.child,
  });

  final String id;
  final Widget child;

  @override
  State<TourTarget> createState() => _TourTargetState();
}

class _TourTargetState extends State<TourTarget> {
  GlobalKey? _targetKey;
  TourRegistry? _registry;

  GlobalKey get _effectiveKey => _targetKey ??= GlobalKey();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final nextRegistry = TourRegistryScope.maybeOf(context);
    if (_registry != nextRegistry) {
      final oldKey = _targetKey;
      if (oldKey != null) {
        _registry?.unregister(widget.id, oldKey);
      }
      _registry = nextRegistry;
      if (nextRegistry != null) {
        if (_targetKey == null) {
          _targetKey = nextRegistry.claimOrCreateKey(widget.id);
        } else {
          nextRegistry.register(widget.id, _targetKey!);
        }
      }
    }
  }

  @override
  void didUpdateWidget(covariant TourTarget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.id != widget.id) {
      _registry?.unregister(oldWidget.id, _effectiveKey);
      _registry?.register(widget.id, _effectiveKey);
    }
  }

  @override
  void dispose() {
    final key = _targetKey;
    if (key != null) {
      _registry?.unregister(widget.id, key);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return KeyedSubtree(
      key: _effectiveKey,
      child: widget.child,
    );
  }
}
