import 'package:battle_rules/battle_rules.dart' show drawnUnitName;
import 'package:battle_stats/battle_stats.dart';
import 'package:battle_team/battle_log/battle_log.dart';
import 'package:battle_team/l10n/l10n.dart';
import 'package:battle_team/names/names.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Future<LogLineTexts> _texts(String language) async {
  final locale = Locale(language);
  // The date symbols of the language, as the app's delegates load them.
  await GlobalMaterialLocalizations.delegate.load(locale);
  return LogLineTexts(
    await AppLocalizations.delegate.load(locale),
    locale: language,
    ownSectionId: 's-1',
  );
}

void main() {
  group(LogLineTexts, () {
    test(
      'M7.18 dates a line in the local time, or by its battle time',
      () async {
        final texts = await _texts('en');
        final at = DateTime.utc(2026, 12, 1, 9, 2, 3);

        expect(
          texts.time(LogLine(at: Duration.zero, time: at)),
          contains(at.toLocal().second.toString().padLeft(2, '0')),
        );
        expect(
          texts.time(const LogLine(at: Duration(seconds: 3723))),
          '1:02:03',
        );
      },
    );

    test('copies lines one a row, without their empty cells', () async {
      final texts = await _texts('en');

      expect(
        texts.copyOf(const [
          LogLine(at: Duration(seconds: 1)),
          LogLine(
            at: Duration(seconds: 2),
            sectionId: 's-1',
            player: 'Camille',
            action: LogAction('move', target: '10, 20'),
            results: [
              LogResult('moving', detail: '0:02:00'),
              LogResult('captured', subject: 'relic-1', detail: 'red'),
            ],
          ),
        ]),
        equals(
          '0:00:01\n'
          '0:00:02 · Camille (you) · Move to 10, 20 · '
          'Moving, arrives at 0:02:00 · relic-1 captured by red',
        ),
      );
    });

    test('UNIT-32 names a section by its player, marks the own one, and '
        'never shows an account', () async {
      final texts = await _texts('en');

      expect(
        texts.section(
          const LogLine(at: Duration.zero, sectionId: 's-1', player: 'Camille'),
        ),
        'Camille (you)',
      );
      expect(
        texts.section(
          const LogLine(at: Duration.zero, sectionId: 's-2', player: 'Lou'),
        ),
        'Lou',
      );
      expect(
        texts.section(
          const LogLine(at: Duration.zero, sectionId: 's-2', player: ''),
        ),
        'A player',
      );
      expect(texts.section(const LogLine(at: Duration.zero)), '');
    });

    test('UNIT-45 names a unit by its drawn name and its type', () async {
      final texts = await _texts('fr');

      expect(
        texts.unit(
          const LogLine(
            at: Duration.zero,
            unitId: 'mortar-1',
            unitType: 'mortar',
          ),
        ),
        equals('${drawnUnitName('mortar-1')} (Mortier)'),
      );
      expect(
        texts.unit(const LogLine(at: Duration.zero, unitId: 'x-1')),
        equals(drawnUnitName('x-1')),
      );
      expect(texts.unit(const LogLine(at: Duration.zero)), isEmpty);
    });

    test('UNIT-45 names a unit by the name its player gave it', () async {
      final l10n = await AppLocalizations.delegate.load(const Locale('en'));
      final texts = LogLineTexts(
        l10n,
        locale: 'en',
        ownSectionId: 's-1',
        names: const BattleNames({
          's-2': SectionNames(units: {'mortar-1': 'Big Joe'}),
        }),
      );

      expect(
        texts.unit(
          const LogLine(
            at: Duration.zero,
            sectionId: 's-2',
            unitId: 'mortar-1',
            unitType: 'mortar',
          ),
        ),
        equals('Big Joe (Mortar)'),
      );
    });

    test(
      'M7.18 says the action and its results, in English and French',
      () async {
        final en = await _texts('en');
        final fr = await _texts('fr');
        const line = LogLine(
          at: Duration.zero,
          action: LogAction('fire', target: 'soldier-2'),
          results: [
            LogResult('hit', subject: 'rifle'),
            LogResult(
              'hit',
              subject: 'soldier-2',
              damage: 12,
              detail: 'killed',
            ),
          ],
        );

        expect(en.action(line), 'Fire at soldier-2');
        expect(fr.action(line), 'Tirer sur soldier-2');
        expect(en.action(const LogLine(at: Duration.zero)), '');
        expect(
          en.action(
            const LogLine(at: Duration.zero, action: LogAction('reload')),
          ),
          'Reload',
        );
        expect(
          fr.action(
            const LogLine(at: Duration.zero, action: LogAction('move_hq')),
          ),
          'Déplacer le QG',
        );
        expect(
          en.action(
            const LogLine(at: Duration.zero, action: LogAction('hq_heal')),
          ),
          'Heal with the HQ',
        );
        expect(
          fr.action(
            const LogLine(at: Duration.zero, action: LogAction('transfer_hq')),
          ),
          'Confier le QG à une section',
        );
        expect(
          en.action(
            const LogLine(at: Duration.zero, action: LogAction('new_order')),
          ),
          'new_order',
        );
        expect(en.results(line), ['Hit (Rifle)', 'soldier-2: −12 HP, killed']);
        expect(fr.results(line), ['Touché (Fusil)', 'soldier-2 : −12 PV, tué']);
      },
    );

    test('M7.18 names every other event in French too', () async {
      final fr = await _texts('fr');

      expect(
        fr.result(const LogResult('battle_started')),
        'La bataille commence',
      );
      expect(
        fr.result(const LogResult('section_joined')),
        'A rejoint la bataille',
      );
      expect(
        fr.result(
          const LogResult('hit_by_unseen', damage: 12, detail: 'damaged'),
        ),
        'Touché par un tireur invisible : −12 PV, blessé',
      );
      expect(fr.result(const LogResult('new_event')), 'new_event');
    });

    test('M7.18 says every kind of result', () async {
      final en = await _texts('en');

      expect(
        [
          const LogResult('missed', subject: 'rifle'),
          const LogResult('fired_unknown', subject: 'mortar'),
          const LogResult('hit_by_unseen', damage: 30, detail: 'damaged'),
          const LogResult('hit_by_unseen'),
          const LogResult('moving', detail: '0:01:00'),
          const LogResult('stopped', detail: '3, 4'),
          const LogResult('refused', detail: 'not_enough_ap'),
          const LogResult('waiting', detail: '0:00:20'),
          const LogResult('capturing', subject: 'relic-1'),
          const LogResult('captured', subject: 'relic-1', detail: 'red'),
          const LogResult('unit_stored'),
          const LogResult('hit'),
          const LogResult('moving'),
          const LogResult('stopped'),
          const LogResult('refused'),
          const LogResult('waiting'),
          const LogResult('capturing'),
          const LogResult('captured'),
          const LogResult('hit', damage: 1),
        ].map(en.result),
        [
          'Missed (Rifle)',
          'Fired, outcome unknown (Mortar)',
          'Hit by an unseen shooter: −30 HP, damaged',
          'Hit by an unseen shooter: −0 HP, ',
          'Moving, arrives at 0:01:00',
          'Stopped at 3, 4',
          'Refused: Not enough AP',
          'Waits for its weapon until 0:00:20',
          'Capturing relic-1',
          'relic-1 captured by red',
          'Stored',
          'Hit ()',
          'Moving, arrives at ',
          'Stopped at ',
          'Refused: ',
          'Waits for its weapon until ',
          'Capturing ',
          ' captured by ',
          ': −1 HP, ',
        ],
      );
    });
  });
}
