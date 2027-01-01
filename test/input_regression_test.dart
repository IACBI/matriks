import 'package:flutter_test/flutter_test.dart';
import 'package:matrix_engine/matrix_engine.dart';
import 'package:matriks/features/matrix_input/matrix_input_cubit.dart';
import 'package:matriks/features/topics/models/topic_item.dart';

void main() {
  TopicItem topic(TopicType type) =>
      TopicItem.allTopics.firstWhere((t) => t.type == type);

  test('Shrinking B preserves valid focus and subsequent input', () {
    final cubit = MatrixInputCubit(topic(TopicType.multiply))
      // Start from empty 3x3 factors; the topic opens on a 2x2 example.
      ..setDimensionsA(3, 3)
      ..setDimensionsB(3, 3)
      ..selectMatrix(1)
      ..presetClear()
      ..selectMatrix(0);
    addTearDown(cubit.close);
    cubit.selectMatrix(1);
    cubit.setFocus(2, 2);
    cubit.setDimensionsB(3, 1);
    cubit.onKeyPressed('7');
    expect(cubit.state.focusedCol, 0);
    expect(cubit.state.dataB[2][0], '7');
  });

  test('Resizing A clamps focus against active B dimensions', () {
    final cubit = MatrixInputCubit(topic(TopicType.multiply))
      // Start from empty 3x3 factors; the topic opens on a 2x2 example.
      ..setDimensionsA(3, 3)
      ..setDimensionsB(3, 3)
      ..selectMatrix(1)
      ..presetClear()
      ..selectMatrix(0);
    addTearDown(cubit.close);
    cubit.setDimensionsB(3, 1);
    cubit.selectMatrix(1);
    cubit.setFocus(2, 0);
    cubit.setDimensionsA(1, 2);
    cubit.onKeyPressed('8');
    expect(cubit.state.focusedRow, 1);
    expect(cubit.state.dataB[1][0], '8');
  });

  test('Malformed fractions are never silently converted to zero', () {
    final cubit = MatrixInputCubit(topic(TopicType.rref));
    addTearDown(cubit.close);
    cubit.onKeyPressed('/');
    cubit.onKeyPressed('0');
    expect(cubit.state.toMatrixA, throwsFormatException);
  });

  test('Input rejects nonnumeric strings and bounds cell length', () {
    final cubit = MatrixInputCubit(topic(TopicType.rref));
    addTearDown(cubit.close);
    cubit.onKeyPressed('invalid');
    expect(cubit.state.dataA[0][0], '1');
    for (var i = 0; i < 100; i++) {
      cubit.onKeyPressed('9');
    }
    expect(cubit.state.dataA[0][0].length, 32);
  });

  test('Eigen editor allows only supported sizes', () {
    final cubit = MatrixInputCubit(topic(TopicType.eigen));
    addTearDown(cubit.close);
    cubit.setDimensionsA(5, 5);
    expect(cubit.state.rowsA, 3);
    cubit.setDimensionsA(1, 1);
    expect(cubit.state.rowsA, 2);
  });

  test('Undoing a preset after a resize keeps the selection inside', () {
    final cubit = MatrixInputCubit(topic(TopicType.rref));
    addTearDown(cubit.close);
    final before = cubit.state;
    cubit
      ..presetClear()
      ..setDimensionsA(before.rowsA + 1, before.colsA + 1)
      ..setFocus(before.rowsA, before.colsA)
      ..undoPreset();
    expect(cubit.state.rowsA, before.rowsA);
    expect(cubit.state.dataA, before.dataA);
    expect(cubit.state.focusedRow, before.focusedRow);
    expect(cubit.state.focusedCol, before.focusedCol);
    cubit
      ..onKeyPressed('5')
      ..onBackspace()
      ..onClear();
    expect(cubit.state.dataA[before.focusedRow][before.focusedCol], '0');
  });

  test('A point after a lone minus reads as a negative decimal', () {
    final cubit = MatrixInputCubit(TopicItem.of(TopicType.rref));
    addTearDown(cubit.close);
    cubit.onClear();
    for (final key in ['-', '.', '5']) {
      cubit.onKeyPressed(key);
    }
    expect(cubit.state.dataA[0][0], '-0.5');
    expect(cubit.state.toMatrixA().get(0, 0), Rational(-1, 2));
  });

  test('A random eigen example is never a multiple of the identity', () {
    final cubit = MatrixInputCubit(TopicItem.of(TopicType.eigen));
    addTearDown(cubit.close);
    for (final size in [2, 3]) {
      cubit.setDimensionsA(size, size);
      for (var i = 0; i < 200; i++) {
        cubit.presetRandom();
        final m = cubit.state.toMatrixA();
        final scalar = [
          for (var r = 0; r < size; r++)
            for (var c = 0; c < size; c++)
              m.get(r, c) == (r == c ? m.get(0, 0) : Rational.zero),
        ].every((same) => same);
        expect(scalar, isFalse, reason: '${m.toLatex()} on try $i');
      }
    }
  });

  test('Undoing a preset keeps edits made to the other matrix', () {
    for (final type in [TopicType.add, TopicType.multiply]) {
      for (final preset in [0, 1]) {
        final cubit = MatrixInputCubit(TopicItem.of(type));
        addTearDown(cubit.close);
        List<List<String>> data(int index) =>
            index == 0 ? cubit.state.dataA : cubit.state.dataB;
        cubit.selectMatrix(preset);
        final before = data(preset);
        cubit
          ..presetClear()
          ..selectMatrix(1 - preset)
          ..onClear()
          ..onKeyPressed('9');
        cubit.undoPreset();
        expect(data(preset), before, reason: '$type, matrix $preset');
        expect(data(1 - preset)[0][0], '9', reason: '$type, matrix $preset');
      }
    }
  });

  test('Undoing a preset after a resize keeps the operation defined', () {
    for (final type in [TopicType.add, TopicType.multiply]) {
      for (final preset in [0, 1]) {
        final cubit = MatrixInputCubit(TopicItem.of(type));
        addTearDown(cubit.close);
        final before = cubit.state;
        cubit
          ..selectMatrix(preset)
          ..presetClear()
          ..setDimensionsA(1, 1)
          ..setDimensionsA(4, 3)
          ..undoPreset();
        final s = cubit.state;
        for (final (rows, cols, data) in [
          (s.rowsA, s.colsA, s.dataA),
          (s.rowsB, s.colsB, s.dataB),
        ]) {
          expect(data, hasLength(rows));
          expect(data.every((row) => row.length == cols), isTrue);
        }
        expect(s.colsA, type == TopicType.multiply ? s.rowsB : s.colsB);
        expect(
          preset == 0 ? s.dataA : s.dataB,
          preset == 0 ? before.dataA : before.dataB,
        );
      }
    }
  });

  test('Undoing a preset keeps an edit in a row added since', () {
    for (final type in [TopicType.add, TopicType.multiply]) {
      for (final preset in [0, 1]) {
        final cubit = MatrixInputCubit(TopicItem.of(type));
        addTearDown(cubit.close);
        cubit
          ..setDimensionsA(2, 2)
          ..selectMatrix(preset);
        final before = preset == 0 ? cubit.state.dataA : cubit.state.dataB;
        cubit
          ..presetClear()
          ..setDimensionsA(3, 3);
        // The last entry along the side the two matrices share.
        final other = 1 - preset;
        final rows = other == 0 ? cubit.state.rowsA : cubit.state.rowsB;
        final cols = other == 0 ? cubit.state.colsA : cubit.state.colsB;
        cubit
          ..setFocus(rows - 1, cols - 1, other)
          ..onClear()
          ..onKeyPressed('9')
          ..undoPreset();
        final s = cubit.state;
        final edited = other == 0 ? s.dataA : s.dataB;
        final restored = preset == 0 ? s.dataA : s.dataB;
        expect(edited[rows - 1][cols - 1], '9', reason: '$type $preset');
        for (var r = 0; r < before.length; r++) {
          expect(restored[r].take(before[r].length), before[r]);
        }
        expect(s.colsA, type == TopicType.multiply ? s.rowsB : s.colsB);
      }
    }
  });
}
