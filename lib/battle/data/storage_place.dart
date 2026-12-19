import 'package:battle_protocol/battle_protocol.dart';

/// Where the section's storage place stands among the [units] it sees: the
/// unit [storagePlaceId] the host names, its guild's camp or its team's HQ
/// (`SectionPrivate.storagePlaceId`, HQ-03, HQ-27); null while the host
/// names none or the section does not see it.
Position? storagePlaceOf(String? storagePlaceId, Map<String, UnitView> units) =>
    units[storagePlaceId]?.position;
