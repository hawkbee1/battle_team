import 'dart:async';

import 'package:bloc/bloc.dart';
import 'package:flutter_test/flutter_test.dart';

/// Closes [bloc] at the end of the test. A bloc made in a widget test's fake
/// time never finishes closing once the test is over, so its close is
/// started, not awaited: its subscriptions and its ticks stop all the same.
void closeAfter(BlocBase<Object?> bloc) =>
    addTearDown(() => unawaited(bloc.close()));
