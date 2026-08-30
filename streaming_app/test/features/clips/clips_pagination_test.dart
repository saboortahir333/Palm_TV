import 'package:flutter_test/flutter_test.dart';
import 'package:palm_tv/core/services/media_service.dart';
import 'package:palm_tv/features/clips/provider/clips_provider.dart';

void main() {
  group('clips pagination', () {
    test('parseClipsHasMore uses API meta.has_more', () {
      expect(
        parseClipsHasMore({'has_more': true, 'page': 2, 'per_page': 30}),
        isTrue,
      );
      expect(
        parseClipsHasMore({'has_more': false, 'page': 3, 'per_page': 30}),
        isFalse,
      );
    });

    test('partial last page 21-29 items still paginates when has_more true', () {
      // Server returns 25 items on page 2 with has_more: true — must not stop.
      expect(
        MediaService.parseClipsHasMore({
          'has_more': true,
          'page': 2,
          'per_page': 30,
          'total': 55,
        }),
        isTrue,
      );
    });

    test('batch length heuristic would wrongly stop at 21 items', () {
      const batchLength = 21;
      const apiHasMore = true;
      // Old bug: batchLength >= 20 => hasMore false incorrectly for 21-item page
      final oldHeuristic = batchLength >= 20;
      expect(oldHeuristic, isTrue);
      expect(apiHasMore, isTrue);
      expect(MediaService.parseClipsHasMore({'has_more': apiHasMore}), isTrue);
    });
  });
}
