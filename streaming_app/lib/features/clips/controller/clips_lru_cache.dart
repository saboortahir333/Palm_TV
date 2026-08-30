/// Simple in-memory LRU cache (disk-backed segment cache is a future step).
class ClipsLruCache<K, V> {
  ClipsLruCache({this.maxSize = 50});

  final int maxSize;
  final Map<K, V> _store = {};

  V? get(K key) {
    final value = _store.remove(key);
    if (value != null) {
      _store[key] = value;
    }
    return value;
  }

  void put(K key, V value) {
    _store.remove(key);
    _store[key] = value;
    while (_store.length > maxSize) {
      _store.remove(_store.keys.first);
    }
  }

  void remove(K key) => _store.remove(key);

  void retainOnly(Set<K> allowed) {
    _store.removeWhere((key, _) => !allowed.contains(key));
  }

  void clear() => _store.clear();

  int get length => _store.length;
}
