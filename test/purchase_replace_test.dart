import 'package:flutter_test/flutter_test.dart';
import 'package:in_app_purchase_android/billing_client_wrappers.dart';
import 'package:in_app_purchase_android/in_app_purchase_android.dart';
import 'package:russian_universe/services/purchase.dart';

/// 안드로이드에서 구독을 바꿀 때 옛 구독을 넘기는가(이중 구독 방지, uk 12-25 — tr 본보기, 프로+시험 포함).
GooglePlayPurchaseDetails _p(String id, {int time = 0, PurchaseStateWrapper state = PurchaseStateWrapper.purchased}) =>
    GooglePlayPurchaseDetails.fromPurchase(PurchaseWrapper(
      orderId: 'o_$id', packageName: 'p', purchaseTime: time, purchaseToken: 't_$id', signature: 's', products: [id],
      isAutoRenewing: true, originalJson: '{}', isAcknowledged: true, purchaseState: state)).first;

void main() {
  setUp(() => Purchase.lang = 'ru');

  test('월 → 연: 옛 월 구독을 넘긴다 — 처음 산 지 오래된(자동 갱신된) 구독도', () {
    final old = _p('lang_ru_1m', time: DateTime(2025, 1, 1).millisecondsSinceEpoch);
    expect(Purchase.subToReplace('lang_ru_1y', [old])?.productID, 'lang_ru_1m');
  });

  test('프로 ↔ 프로+시험도 옛 구독을 넘긴다', () {
    expect(Purchase.subToReplace('lang_ru_exam_1m', [_p('lang_ru_1y')])?.productID, 'lang_ru_1y');
    expect(Purchase.subToReplace('lang_ru_3m', [_p('lang_ru_exam_1m')])?.productID, 'lang_ru_exam_1m');
  });

  test('넘기지 않는 것 — 같은 상품·다른 언어·종합·평생·결제 대기', () {
    expect(Purchase.subToReplace('lang_ru_1y', const []), isNull);
    expect(Purchase.subToReplace('lang_ru_1y', [_p('lang_ru_1y')]), isNull);
    expect(Purchase.subToReplace('lang_ru_1y', [_p('lang_es_1m'), _p('lang_es_exam_1m'), _p('all_1y'), _p('lang_ru_life')]), isNull);
    expect(Purchase.subToReplace('lang_ru_1y', [_p('lang_ru_1m', state: PurchaseStateWrapper.pending)]), isNull);
    expect(Purchase.subToReplace('lang_ru_life', [_p('lang_ru_1m')]), isNull);
    expect(Purchase.subToReplace('all_1y', [_p('lang_ru_1m')]), isNull);
  });

  test('둘이면 가장 최근 것', () {
    expect(Purchase.subToReplace('lang_ru_1y', [_p('lang_ru_1m', time: 1), _p('lang_ru_exam_3m', time: 2)])?.productID, 'lang_ru_exam_3m');
  });

  test('기한: 새로 산 연 구독은 1년, 평생은 0', () {
    final now = DateTime.now().millisecondsSinceEpoch;
    expect(Purchase.expiryOf('lang_ru_1y', _p('lang_ru_1y', time: now)), greaterThan(now + const Duration(days: 360).inMilliseconds));
    expect(Purchase.expiryOf('lang_ru_life', _p('lang_ru_life', time: now)), 0);
  });
}
