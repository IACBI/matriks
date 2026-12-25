import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matriks/features/step_player/cubit/player_cubit.dart';
import 'package:matriks/features/step_player/widgets/matrix_display_grid.dart';

/// Flow tests inspect the first step by pausing the new automatic playback.
///
/// The solve runs in an isolate, which takes real time and more of it on a
/// busy machine, so this waits for the player and not for a fixed delay.
Future<void> pauseInitialPlayback(WidgetTester tester) async {
  final waited = Stopwatch()..start();
  while (find.byType(MatrixDisplayGrid).evaluate().isEmpty) {
    if (waited.elapsed > const Duration(seconds: 30)) {
      fail('The step player did not open.');
    }
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump();
  }
  await tester.pump(const Duration(milliseconds: 350));
  final player = tester
      .element(find.byType(MatrixDisplayGrid))
      .read<PlayerCubit>();
  expect(player.state.isPlaying, isTrue);
  expect(player.state.currentStepIndex, 0);
  player.pause();
  await tester.pumpAndSettle();
}
