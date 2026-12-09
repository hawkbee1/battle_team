import 'package:battle_team/battle/cubit/battle_cubit.dart';
import 'package:battle_team/l10n/l10n.dart';

/// What the host answered to an order, in words: accepted, or refused and
/// why.
String orderNoticeText(AppLocalizations l10n, OrderNotice notice) =>
    switch (notice.refusal) {
      null => l10n.battleOrderAccepted(l10n.battleOrderName(notice.order)),
      final reason => l10n.battleOrderRefused(
        l10n.battleOrderName(notice.order),
        l10n.battleRefusal(reason),
      ),
    };
