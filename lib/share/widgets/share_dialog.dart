import 'package:battle_client/battle_client.dart';
import 'package:battle_team/l10n/l10n.dart';
import 'package:battle_team/names/names.dart';
import 'package:battle_team/share/bloc/share_bloc.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

/// Opens the share menu toward the teammate commander [receiverId]
/// (decision 270): the section's commander sends money and units to him.
Future<void> showShareDialog(BuildContext context, String receiverId) {
  final share = context.read<ShareBloc>()..add(ShareOpened(receiverId));
  final names = context.read<NamesCubit>();
  return showDialog<void>(
    context: context,
    builder: (_) => MultiBlocProvider(
      providers: [
        BlocProvider.value(value: share),
        BlocProvider.value(value: names),
      ],
      child: const ShareDialog(),
    ),
  );
}

/// {@template share_dialog}
/// The share menu (decision 270): the money the section sends, and each of
/// its units with its level and fee (10 w€ a level, ECO-24), sent with a
/// tap. What the client expects the host to refuse shows beside the unit;
/// the answer to the last order shows at the bottom.
/// {@endtemplate}
class ShareDialog extends StatelessWidget {
  /// {@macro share_dialog}
  const new({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final state = context.watch<ShareBloc>().state;
    final names = context.watch<NamesCubit>().state.names;
    final receiver = state.receiver;
    final units = [
      for (final unit in state.ownUnits)
        if (state.unitChecks.containsKey(unit.unitId)) unit,
    ];
    final notice = state.notice;
    return AlertDialog(
      title: Text(
        l10n.shareTitle(
          receiver == null ? '–' : unitLabel(l10n, names, receiver),
        ),
      ),
      content: SizedBox(
        width: 360,
        child: ListView(
          shrinkWrap: true,
          children: [
            if (state.section case final section?)
              Text(l10n.shopMoney(section.money)),
            const SizedBox(height: 12),
            Text(
              l10n.shareMoneyTitle,
              style: Theme.of(context).textTheme.titleSmall,
            ),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    keyboardType: TextInputType.number,
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(ShareAmount.maxDigits),
                    ],
                    onChanged: (value) => context.read<ShareBloc>().add(
                      ShareAmountChanged(value),
                    ),
                    decoration: InputDecoration(
                      labelText: l10n.shareAmount,
                      errorText: state.amount.displayError == null
                          ? null
                          : l10n.shareAmountInvalid,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: state.amount.isValid
                      ? () => context.read<ShareBloc>().add(
                          const ShareMoneySendRequested(),
                        )
                      : null,
                  child: Text(l10n.shareSend),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Text(
              l10n.shareUnitsTitle,
              style: Theme.of(context).textTheme.titleSmall,
            ),
            if (units.isEmpty) Text(l10n.shareNoUnits),
            for (final unit in units)
              _UnitLine(
                label: unitLabel(l10n, names, unit),
                fee: switch (state.fees[unit.unitId]) {
                  final fee? => l10n.shareUnitFee(unit.level ?? 1, fee),
                  null => null,
                },
                check: state.unitChecks[unit.unitId]!,
                onSend: () => context.read<ShareBloc>().add(
                  ShareUnitSendRequested(unit.unitId),
                ),
              ),
            if (notice != null) ...[
              const SizedBox(height: 12),
              Semantics(
                liveRegion: true,
                child: Text(switch (notice.refusal) {
                  final reason? => l10n.battleRefusal(reason),
                  null => l10n.shareSent,
                }),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.placeMenuClose),
        ),
      ],
    );
  }
}

/// One unit of the section: its name, its level and fee, or what the
/// client expects the host to refuse, and its Send button.
class _UnitLine extends StatelessWidget {
  const new({
    required this.label,
    required this.fee,
    required this.check,
    required this.onSend,
  });

  final String label;
  final String? fee;
  final PreChecked check;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final subtitle = switch (check) {
      PreCheckRefused(:final reason) => l10n.battleRefusal(reason.code),
      PreCheckPassed() => fee,
    };
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(label),
      subtitle: subtitle == null ? null : Text(subtitle),
      trailing: TextButton(
        onPressed: check is PreCheckPassed ? onSend : null,
        child: Text(l10n.shareSend),
      ),
    );
  }
}
