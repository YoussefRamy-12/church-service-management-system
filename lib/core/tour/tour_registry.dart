import 'package:flutter/widgets.dart';

/// Per-screen registry mapping tour target IDs to their [GlobalKey]s.
///
/// Owned by [TourRegistryScope] and cleared when the scope is disposed.
class TourRegistry {
  final Map<String, GlobalKey> _keys = {};

  /// Registers [key] for [id].
  void register(String id, GlobalKey key) {
    _keys[id] = key;
  }

  /// Unregisters [id] only if it still maps to [key].
  void unregister(String id, GlobalKey key) {
    if (_keys[id] == key) {
      _keys.remove(id);
    }
  }

  /// Returns the [GlobalKey] for [id], or `null` if not registered.
  GlobalKey? getKey(String id) => _keys[id];

  /// Returns `true` if [id] is registered and currently mounted with a context.
  bool isMounted(String id) => _keys[id]?.currentContext != null;

  /// Clears all registered keys.
  void clear() => _keys.clear();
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
  final GlobalKey _targetKey = GlobalKey();
  TourRegistry? _registry;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final nextRegistry = TourRegistryScope.maybeOf(context);
    if (_registry != nextRegistry) {
      _registry?.unregister(widget.id, _targetKey);
      _registry = nextRegistry;
      _registry?.register(widget.id, _targetKey);
    }
  }

  @override
  void didUpdateWidget(covariant TourTarget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.id != widget.id) {
      _registry?.unregister(oldWidget.id, _targetKey);
      _registry?.register(widget.id, _targetKey);
    }
  }

  @override
  void dispose() {
    _registry?.unregister(widget.id, _targetKey);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return KeyedSubtree(
      key: _targetKey,
      child: widget.child,
    );
  }
}
