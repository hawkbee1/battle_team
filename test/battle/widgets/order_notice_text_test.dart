import 'package:battle_team/battle/cubit/battle_cubit.dart';
import 'package:battle_team/battle/widgets/order_notice_text.dart';
import 'package:battle_team/l10n/l10n.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('orderNoticeText for the HQ orders (HQ-50, HQ-51)', () {
    for (final locale in const [Locale('en'), Locale('fr')]) {
      group(locale.languageCode, () {
        final l10n = lookupAppLocalizations(locale);

        // The HQ heals as a unit does (decision 265).
        for (final order in const ['heal', 'transfer_hq']) {
          test('names $order, never the generic order', () {
            final name = l10n.battleOrderName(order);

            expect(name, isNot(l10n.battleOrderName('unknown_order')));
            expect(
              orderNoticeText(l10n, OrderNotice(order: order, unitId: 'hq')),
              l10n.battleOrderAccepted(name),
            );
          });
        }

        for (final code in const ['not_manager', 'not_in_team', 'too_far']) {
          test('gives the reason of the refusal $code in words', () {
            final reason = l10n.battleRefusal(code);

            expect(reason, isNot(code));
            expect(
              orderNoticeText(
                l10n,
                OrderNotice(order: 'heal', unitId: 'hq', refusal: code),
              ),
              l10n.battleOrderRefused(l10n.battleOrderName('heal'), reason),
            );
          });
        }
      });
    }
  });
}
