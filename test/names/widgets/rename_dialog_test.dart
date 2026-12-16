import 'package:battle_team/names/names.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

import '../../helpers/helpers.dart';

void main() {
  group(RenameDialog, () {
    late List<String?> answers;

    setUp(() => answers = []);

    Future<void> open(WidgetTester tester, {Locale? locale}) async {
      await tester.pumpApp(
        Builder(
          builder: (context) => TextButton(
            onPressed: () async => answers.add(
              await showRenameDialog(context, title: 'Rename', current: 'Joe'),
            ),
            child: const Text('open'),
          ),
        ),
        locale: locale,
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
    }

    testWidgets('starts from the current name, trims and saves a new one', (
      tester,
    ) async {
      await open(tester);
      expect(find.text('Joe'), findsOneWidget);

      await tester.enterText(find.byType(TextField), '  Big Joe ');
      await tester.tap(find.text(tester.l10n.namesSave));
      await tester.pumpAndSettle();

      expect(answers, equals(['Big Joe']));
      expect(find.byType(RenameDialog), findsNothing);
    });

    testWidgets('Enter saves', (tester) async {
      await open(tester);

      await tester.enterText(find.byType(TextField), 'Tiny');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      expect(answers, equals(['Tiny']));
    });

    testWidgets('Q-UNIT-34 an empty name or a control character cannot be '
        'saved', (tester) async {
      await open(tester);
      FilledButton save() => tester.widget(find.byType(FilledButton));

      await tester.enterText(find.byType(TextField), '   ');
      await tester.pump();
      expect(save().onPressed, isNull);

      await tester.enterText(find.byType(TextField), 'a\tb');
      await tester.pump();
      expect(save().onPressed, isNull);

      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(find.byType(RenameDialog), findsOneWidget);
    });

    testWidgets('Q-UNIT-34 the field takes 24 characters at most', (
      tester,
    ) async {
      await open(tester);

      final field = tester.widget<TextField>(find.byType(TextField));

      expect(field.maxLength, equals(24));
    });

    testWidgets('UNIT-45 Random name gives back the drawn name', (
      tester,
    ) async {
      await open(tester);

      await tester.tap(find.text(tester.l10n.namesRandom));
      await tester.pumpAndSettle();

      expect(answers, equals(['']));
    });

    testWidgets('Cancel gives nothing', (tester) async {
      await open(tester);

      await tester.tap(find.text(tester.l10n.namesCancel));
      await tester.pumpAndSettle();

      expect(answers, equals([null]));
    });

    testWidgets('is in French', (tester) async {
      await open(tester, locale: const Locale('fr'));

      expect(find.text('Nom au hasard'), findsOneWidget);
      expect(find.text('Annuler'), findsOneWidget);
      expect(find.text('Enregistrer'), findsOneWidget);
    });
  });

  group(RenameButton, () {
    late MockNamesCubit cubit;

    setUp(() {
      cubit = namesCubit();
      when(
        () => cubit.rename(
          sectionId: any(named: 'sectionId'),
          name: any(named: 'name'),
          unitId: any(named: 'unitId'),
        ),
      ).thenAnswer((_) async {});
    });

    Future<void> pump(WidgetTester tester, RenameButton button) =>
        tester.pumpApp(
          BlocProvider<NamesCubit>.value(
            value: cubit,
            child: Scaffold(body: button),
          ),
        );

    testWidgets('UNIT-45 renames the unit with the name typed', (tester) async {
      await pump(
        tester,
        const RenameButton(sectionId: 's-1', unitId: 'u-1', current: 'Joe'),
      );

      await tester.tap(find.byTooltip(tester.l10n.namesRenameUnit('Joe')));
      await tester.pumpAndSettle();
      expect(find.text(tester.l10n.namesRenameUnit('Joe')), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Big Joe');
      await tester.tap(find.text(tester.l10n.namesSave));
      await tester.pumpAndSettle();

      verify(
        () => cubit.rename(sectionId: 's-1', unitId: 'u-1', name: 'Big Joe'),
      ).called(1);
    });

    testWidgets('UNIT-46 renames the section', (tester) async {
      await pump(
        tester,
        const RenameButton(sectionId: 's-1', current: 'Falcon'),
      );

      await tester.tap(find.byTooltip(tester.l10n.namesRenameSection));
      await tester.pumpAndSettle();
      await tester.tap(find.text(tester.l10n.namesRandom));
      await tester.pumpAndSettle();

      verify(() => cubit.rename(sectionId: 's-1', name: '')).called(1);
    });

    testWidgets('a cancelled dialog renames nothing', (tester) async {
      await pump(
        tester,
        const RenameButton(sectionId: 's-1', current: 'Falcon'),
      );

      await tester.tap(find.byTooltip(tester.l10n.namesRenameSection));
      await tester.pumpAndSettle();
      await tester.tap(find.text(tester.l10n.namesCancel));
      await tester.pumpAndSettle();

      verifyNever(
        () => cubit.rename(
          sectionId: any(named: 'sectionId'),
          name: any(named: 'name'),
          unitId: any(named: 'unitId'),
        ),
      );
    });
  });
}
