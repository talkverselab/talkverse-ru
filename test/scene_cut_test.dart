import 'package:flutter_test/flutter_test.dart';
import 'package:russian_universe/services/art_service.dart';

/// 회화 그림이 대사보다 앞서가지 않게 — 줄 수를 컷 수로 고르게 나눈다.
void main() {
  List<int> cuts(int total, int c) => [for (var i = 1; i <= total; i++) ArtService.cutNo(i, total, c)];

  test('8·10·12·14줄을 4컷으로 고르게', () {
    expect(cuts(8, 4), [1, 1, 2, 2, 3, 3, 4, 4]);
    expect(cuts(10, 4), [1, 1, 1, 2, 2, 3, 3, 3, 4, 4]);
    expect(cuts(12, 4), [1, 1, 1, 2, 2, 2, 3, 3, 3, 4, 4, 4]);
    expect(cuts(14, 4), [1, 1, 1, 1, 2, 2, 2, 3, 3, 3, 3, 4, 4, 4]);
  });
  test('컷이 한 장이면 끝까지 그 컷, 빠진 컷은 가장 가까운 컷', () {
    expect(cuts(16, 1).toSet(), {1});
    expect(ArtService.pickCut(const {}, 3, 8), isNull);
    expect(ArtService.pickCut(const {1: 'a', 2: 'b', 4: 'd'}, 12, 12), 'd');
    expect(ArtService.pickCut(const {1: 'a', 4: 'd'}, 4, 12), 'a');
  });
}
