import 'package:battle_team/names/data/names_repository.dart';
import 'package:battle_team/names/model/battle_names.dart';
import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';
import 'package:logging/logging.dart';

part 'names_state.dart';

/// {@template names_cubit}
/// The names of one battle (decisions 260, 261): [load] reads
/// those its players gave, both teams; [rename] gives one to the player's
/// section or to one of its units. Every other name is drawn.
/// {@endtemplate}
class NamesCubit extends Cubit<NamesState> {
  /// {@macro names_cubit}
  new({required this._repository, required this._battleId})
    : super(const NamesState());

  final NamesRepository _repository;
  final String _battleId;

  static final _log = Logger('battle_team.NamesCubit');

  /// Reads the names the battle's players gave.
  Future<void> load() async {
    try {
      final names = await _repository.namesOf(_battleId);
      if (isClosed) return;
      emit(NamesState(names: names));
    } on NamesFailure catch (failure, stackTrace) {
      _log.warning('names not loaded: ${failure.reason.name}');
      _fail(failure, stackTrace);
    }
  }

  /// Names the player's section [sectionId], or its unit [unitId] when
  /// given, [name]; an empty [name] gives back the drawn one. The last
  /// failure is cleared first, so each failure is a change of state that
  /// the screen hears of, the same one twice included.
  Future<void> rename({
    required String sectionId,
    required String name,
    String? unitId,
  }) async {
    emit(NamesState(names: state.names));
    try {
      final section = await _repository.rename(
        sectionId: sectionId,
        name: name,
        unitId: unitId,
      );
      if (isClosed) return;
      emit(NamesState(names: state.names.withSection(sectionId, section)));
    } on NamesFailure catch (failure, stackTrace) {
      _log.warning('name not given: ${failure.reason.name}');
      _fail(failure, stackTrace);
    }
  }

  void _fail(NamesFailure failure, StackTrace stackTrace) {
    if (isClosed) return;
    addError(failure, stackTrace);
    emit(NamesState(names: state.names, failure: failure.reason));
  }
}
