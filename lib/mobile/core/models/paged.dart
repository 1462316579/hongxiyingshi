import 'json_utils.dart';

/// 统一分页结构，兼容 maccms-go 的平铺 list 响应。
class Paged<T> {
  const Paged({
    required this.items,
    this.total = 0,
    this.page = 1,
    this.limit = 20,
    this.pages = 0,
  });

  final List<T> items;
  final int total;
  final int page;
  final int limit;
  final int pages;

  bool get hasMore => pages > 0 ? page < pages : items.length >= limit;

  int get nextPage => page + 1;

  Paged<T> appending(Paged<T> next) {
    return Paged<T>(
      items: [...items, ...next.items],
      total: next.total > 0 ? next.total : total,
      page: next.page,
      limit: next.limit,
      pages: next.pages,
    );
  }

  static Paged<T> empty<T>({int page = 1, int limit = 20}) {
    return Paged<T>(items: const [], page: page, limit: limit);
  }

  factory Paged.fromJson(
    dynamic raw,
    T Function(Map<String, dynamic> json) mapper,
  ) {
    final map = asMap(raw);
    final items = asList(map['list'] ?? raw)
        .whereType<Map>()
        .map((item) => mapper(asMap(item)))
        .toList(growable: false);
    final total = asInt(map['total'], items.length);
    final page = asInt(map['page'], 1);
    final limit = asInt(map['limit'], items.isEmpty ? 20 : items.length);
    final pages = asInt(
      map['pages'],
      limit > 0 ? (total + limit - 1) ~/ limit : 0,
    );
    return Paged<T>(
      items: items,
      total: total,
      page: page,
      limit: limit,
      pages: pages,
    );
  }
}
