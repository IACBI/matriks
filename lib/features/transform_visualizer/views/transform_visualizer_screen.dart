import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/math_colors.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../settings/cubit/settings_cubit.dart';
import '../../settings/widgets/preference_actions.dart';
import '../widgets/transform_grid_painter.dart';
import '../widgets/coefficient_field.dart';
import '../models/quadratic_surd.dart';
import '../models/transform_matrix.dart';
import '../../../core/widgets/slider_while_shown.dart';
import '../../../core/widgets/option_chip.dart';
import '../../../core/widgets/reserved_room.dart';

class TransformVisualizerScreen extends StatefulWidget {
  /// Opens with this matrix instead of the shear preset, for example from a
  /// 2×2 eigen result.
  final TransformMatrix? initial;

  const TransformVisualizerScreen({super.key, this.initial});

  @override
  State<TransformVisualizerScreen> createState() =>
      _TransformVisualizerScreenState();
}

class _TransformVisualizerScreenState extends State<TransformVisualizerScreen>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late String? _selectedPreset = widget.initial == null ? 'shear' : null;

  /// Held exactly; its doubles only draw the canvas.
  late TransformMatrix _target =
      widget.initial?.toExact() ?? TransformMatrix.preset('shear');
  QuadraticSurd get a => _target.exactA;
  QuadraticSurd get b => _target.exactB;
  QuadraticSurd get c => _target.exactC;
  QuadraticSurd get d => _target.exactD;

  late AnimationController _animController;
  late CurvedAnimation _animation;
  TransformMatrix _start = TransformMatrix.identity;
  int _coefficientRevision = 0;
  TransformMatrix get _current => _start.interpolate(_target, _animation.value);

  static double _radiusFor(TransformMatrix m) => math.max(
    3.5,
    1.4 * math.max(m.a.abs() + m.b.abs(), m.c.abs() + m.d.abs()),
  );

  /// The view at the moment the target last changed.
  double _startRadius = _radiusFor(TransformMatrix.identity);

  /// Units from the centre to the shorter canvas edge, wide enough that a
  /// large coefficient does not leave the canvas empty. The view holds both
  /// ends of the animation while the grid moves; where one of them needs less
  /// room, it zooms there over the slow first or last part of the movement
  /// and never jumps. A very large target outgrows that zoom, so the view
  /// always holds the vectors as they stand.
  double get _viewRadius {
    final end = _radiusFor(_target);
    final widest = math.max(math.max(_startRadius, end), _radiusFor(_start));
    final time = _animController.value;
    final (rest, distance) = time < .5 ? (_startRadius, time) : (end, 1 - time);
    final zoom = Curves.easeInOut.transform(math.min(distance / .3, 1));
    return math.max(
      rest * math.pow(widest / rest, zoom).toDouble(),
      _radiusFor(_current),
    );
  }

  /// Unit directions (canvas orientation, y down) of the target's real
  /// eigenvectors. None for complex eigenvalues or a multiple of the
  /// identity, where every direction qualifies.
  List<Offset> get _eigenDirections {
    final spread = a - d;
    if (b.isZero && c.isZero) {
      return spread.isZero ? const [] : const [Offset(1, 0), Offset(0, -1)];
    }
    // Decided exactly: rounding made the double root of a defective matrix
    // look complex and left its line out.
    final disc = spread * spread + QuadraticSurd.fromInt(4) * b * c;
    if (disc.sign < 0) return const [];
    final root = math.sqrt(math.max(disc.toDouble(), 0));
    final gap = spread.toDouble();
    final directions = <Offset>[];
    for (final r in {root, -root}) {
      // From the rows of A − λI, with λ = (a + d + r) / 2. Both describe the
      // same line, but r and the gap can cancel in one of them and leave
      // rounding error or zero, so the longer vector is used.
      final first = Offset(_target.b, (r - gap) / 2);
      final second = Offset((gap + r) / 2, _target.c);
      final v = first.distance >= second.distance ? first : second;
      final unit = Offset(v.dx, -v.dy) / v.distance;
      if (directions.every(
        (u) => (u.dx * unit.dy - u.dy * unit.dx).abs() > 1e-6,
      )) {
        directions.add(unit);
      }
    }
    return directions;
  }

  final FocusNode _focusNode = FocusNode();
  bool _wasShown = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    );
    _animation = CurvedAnimation(
      parent: _animController,
      curve: Curves.easeInOutCubic,
    );
    // Opened with a matrix (from an eigen result): show it acting on the
    // plane right away instead of waiting on the identity.
    if (widget.initial != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _playAnimation();
      });
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Muting a ticker alone still counts elapsed time while the page is hidden.
    final shown = TickerMode.valuesOf(context).enabled;
    if (!shown) _animController.stop();
    // The tab was opened, or returned to: the focus is still on the tab bar
    // or on another page, where the shortcuts do nothing.
    if (shown && !_wasShown) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _focusNode.requestFocus();
      });
    }
    _wasShown = shown;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed && _animController.isAnimating) {
      setState(() => _animController.stop());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _focusNode.dispose();
    _animation.dispose();
    _animController.dispose();
    super.dispose();
  }

  /// Watching a transformation completes this topic on the learning path.
  void _markWatched() =>
      context.read<SettingsCubit?>()?.completeTopic('transform2d');

  void _playAnimation() {
    _markWatched();
    if (MediaQuery.disableAnimationsOf(context)) {
      setState(
        () => _animController.value = _animController.value == 1 ? 0 : 1,
      );
      return;
    }
    setState(() {
      if (_animController.isAnimating) {
        _animController.stop();
      } else if (_animController.isCompleted ||
          _animController.status == AnimationStatus.reverse) {
        _animController.reverse();
      } else {
        _animController.forward();
      }
    });
  }

  void _applyPreset(String name) {
    final target = TransformMatrix.preset(name);
    _changeTarget(target, preset: name);
  }

  void _changeTarget(TransformMatrix target, {String? preset}) {
    final visible = _current;
    final radius = _viewRadius;
    _animController.stop();
    setState(() {
      _start = visible;
      _startRadius = radius;
      _target = target.toExact();
      _selectedPreset = preset;
      if (preset != null) _coefficientRevision++;
    });
    // Reset only puts the plane back.
    if (preset != 'identity') _markWatched();
    _animateTransform();
  }

  void _animateTransform() {
    if (MediaQuery.disableAnimationsOf(context)) {
      _animController.value = 1;
    } else {
      _animController.forward(from: 0);
    }
  }

  KeyEventResult _handleKeyEvent(KeyEvent event) {
    if (event is! KeyDownEvent ||
        HardwareKeyboard.instance.isControlPressed ||
        HardwareKeyboard.instance.isMetaPressed ||
        HardwareKeyboard.instance.isAltPressed) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;

    if (key == LogicalKeyboardKey.space) {
      _playAnimation();
    } else if (key == LogicalKeyboardKey.keyR) {
      _applyPreset('identity');
    } else if (key == LogicalKeyboardKey.keyS) {
      _applyPreset('shear');
    } else if (key == LogicalKeyboardKey.keyP) {
      _applyPreset('projection');
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final colors = MathColors.of(context);

    return Focus(
      focusNode: _focusNode,
      autofocus: true,
      onKeyEvent: (node, event) {
        if (!node.hasPrimaryFocus) return KeyEventResult.ignored;
        return _handleKeyEvent(event);
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(l10n.transformScreenTitle),
          actions: const [PreferenceActions()],
        ),
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final isLandscape =
                  MediaQuery.of(context).orientation == Orientation.landscape;
              final isMobileLandscape =
                  isLandscape && constraints.maxHeight < 480;

              Widget buildCanvas() {
                return Container(
                  margin: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surface,
                    borderRadius: BorderRadius.circular(AppTheme.radiusLg),
                    border: Border.all(color: theme.colorScheme.outlineVariant),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(AppTheme.radiusLg),
                    child: AnimatedBuilder(
                      animation: _animation,
                      builder: (context, child) {
                        final current = _current;
                        return RepaintBoundary(
                          child: CustomPaint(
                            size: Size.infinite,
                            painter: TransformGridPainter(
                              a: current.a,
                              b: current.b,
                              c: current.c,
                              d: current.d,
                              // Doubles can agree where the exact entries
                              // differ, so a matrix the learner chose
                              // decides for itself at either end.
                              basisCoincides: current.isExact
                                  ? current.exactA == current.exactB &&
                                        current.exactC == current.exactD
                                  : null,
                              flipped: current.isExact
                                  ? current.exactDeterminant.sign < 0
                                  : null,
                              surface: theme.colorScheme.surface,
                              colors: colors,
                              gridColor: theme.colorScheme.outlineVariant,
                              axisColor: theme.colorScheme.outline,
                              ink: theme.colorScheme.onSurface,
                              textScale: MediaQuery.textScalerOf(context)
                                  .scale(1),
                              viewRadius: _viewRadius,
                              // Same colours as the basis vector labels.
                              iColor: colors.basis,
                              jColor: colors.positive,
                              eigenDirections: _eigenDirections,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                );
              }

              Widget buildControls() {
                return AnimatedBuilder(
                  animation: _animation,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Presets row
                      // Start-aligned with the readout above it rather than
                      // centred in the panel.
                      Container(
                        alignment: AlignmentDirectional.centerStart,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 6,
                        ),
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            _buildPresetChip(l10n.presetShear, 'shear'),
                            _buildPresetChip(l10n.presetRotation, 'rotation'),
                            _buildPresetChip(l10n.presetScale, 'scale'),
                            _buildPresetChip(
                              l10n.presetReflection,
                              'reflection',
                            ),
                            _buildPresetChip(
                              l10n.presetProjection,
                              'projection',
                            ),
                            _buildPresetChip(l10n.presetReset, 'identity'),
                          ],
                        ),
                      ),

                      // 2x2 Matrix numeric editor
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 8,
                        ),
                        margin: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: colors.field,
                          borderRadius: BorderRadius.circular(
                            AppTheme.radiusMd,
                          ),
                          border: Border.all(
                            color: theme.colorScheme.outlineVariant,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Wrap(
                              spacing: 8,
                              runSpacing: 4,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(
                                  l10n.transformCoefficients,
                                  style: theme.textTheme.titleMedium,
                                ),
                                if (_selectedPreset == null)
                                  Text(
                                    l10n.customTransform,
                                    style: theme.textTheme.labelMedium,
                                  ),
                              ],
                            ),
                            const SizedBox(height: 16),
                            Row(
                              // Top-aligned: an error under one field must not
                              // push its neighbour down.
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: _buildCellControl(
                                    'a',
                                    a,
                                    (v) => _changeTarget(
                                      TransformMatrix.exact(v, b, c, d),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: _buildCellControl(
                                    'b',
                                    b,
                                    (v) => _changeTarget(
                                      TransformMatrix.exact(a, v, c, d),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: _buildCellControl(
                                    'c',
                                    c,
                                    (v) => _changeTarget(
                                      TransformMatrix.exact(a, b, v, d),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: _buildCellControl(
                                    'd',
                                    d,
                                    (v) => _changeTarget(
                                      TransformMatrix.exact(a, b, c, v),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  builder: (context, child) {
                    // The target's exact entries, never an interpolated
                    // frame: mid-animation numbers are not the matrix.
                    return Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                l10n.basisVectors,
                                style: theme.textTheme.labelMedium,
                              ),
                              const SizedBox(height: 6),
                              Stack(
                                children: [
                                  // The preset with the longest entries. On
                                  // a phone it takes a second line, which
                                  // would move the presets while one of them
                                  // is being pressed.
                                  ReservedRoom(
                                    child: _buildBasisVectors(
                                      TransformMatrix.preset('rotation'),
                                    ),
                                  ),
                                  _buildBasisVectors(_target),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Text(
                                '${l10n.targetDeterminant}: ${_target.exactDeterminant}',
                                style: theme.textTheme.bodyMedium,
                              ),
                            ],
                          ),
                        ),

                        const SizedBox(height: 8),

                        // Slider & Play/Pause controls
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16.0),
                          child: Row(
                            children: [
                              IconButton(
                                tooltip: _animController.isAnimating
                                    ? (l10n.pause)
                                    : (l10n.play),
                                onPressed: _playAnimation,
                                icon: Icon(
                                  _animController.isAnimating
                                      ? Icons.pause_circle_filled_rounded
                                      : Icons.play_circle_fill_rounded,
                                  size: 36,
                                  color: Theme.of(context).colorScheme.primary,
                                ),
                              ),
                              Expanded(
                                child: SliderTheme(
                                  data: SliderTheme.of(context).copyWith(
                                    activeTrackColor: Theme.of(context)
                                        .colorScheme
                                        .primary,
                                    inactiveTrackColor:
                                        theme.colorScheme.outlineVariant,
                                    thumbColor: Theme.of(context)
                                        .colorScheme
                                        .primary,
                                  ),
                                  child: SliderWhileShown(
                                    // Merged, so the name is the slider's
                                    // own and not its parent group's.
                                    child: MergeSemantics(
                                      child: Semantics(
                                        label: l10n.transformProgress,
                                        child: Slider(
                                          semanticFormatterCallback: (value) =>
                                              l10n.progressPercent(
                                                (value * 100).round(),
                                              ),
                                          value: _animController.value,
                                          min: 0.0,
                                          max: 1.0,
                                          onChanged: (val) {
                                            _animController.stop();
                                            _animController.value = val;
                                          },
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              // The slider's value already says it.
                              ExcludeSemantics(
                                child: Stack(
                                  alignment: AlignmentDirectional.centerEnd,
                                  children: [
                                    // Or the track would change its length
                                    // with the number of digits.
                                    ReservedRoom(
                                      child: Text(
                                        l10n.progressPercent(100),
                                        style: theme.textTheme.labelLarge,
                                      ),
                                    ),
                                    Text(
                                      l10n.progressPercent(
                                        (_animController.value * 100).round(),
                                      ),
                                      style: theme.textTheme.labelLarge,
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),

                        child!,
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                l10n.transformLegendOriginal,
                                style: theme.textTheme.bodySmall,
                              ),
                              if (_eigenDirections.isNotEmpty)
                                Text(
                                  l10n.transformLegendEigen,
                                  style: theme.textTheme.bodySmall,
                                ),
                              const SizedBox(height: 8),
                              Text(
                                l10n.transformTransitionHint,
                                style: theme.textTheme.bodySmall,
                              ),
                              const SizedBox(height: 4),
                              Text(
                                l10n.transformShortcutsHint,
                                style: theme.textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                      ],
                    );
                  },
                );
              }

              if ((constraints.maxWidth >= 960 ||
                      (constraints.maxWidth >= 600 && isMobileLandscape)) &&
                  MediaQuery.textScalerOf(context).scale(1) <= 1.5) {
                return Row(
                  children: [
                    Expanded(flex: 5, child: buildCanvas()),
                    VerticalDivider(
                      width: 1,
                      color: theme.colorScheme.outlineVariant,
                    ),
                    Expanded(
                      flex: 4,
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.symmetric(vertical: 8.0),
                        child: buildControls(),
                      ),
                    ),
                  ],
                );
              }

              // Keep the operation visible while reaching presets on phones.
              // Short screens and large text retain the full scrolling layout.
              if (constraints.maxHeight >= 500 &&
                  MediaQuery.textScalerOf(context).scale(1) <= 1.5) {
                return Column(
                  children: [
                    SizedBox(
                      height: (constraints.maxHeight * .4).clamp(200.0, 320.0),
                      child: buildCanvas(),
                    ),
                    Expanded(
                      child: SingleChildScrollView(child: buildControls()),
                    ),
                  ],
                );
              }

              return ListView(
                children: [
                  SizedBox(
                    height: constraints.maxWidth.clamp(260.0, 460.0),
                    child: buildCanvas(),
                  ),
                  buildControls(),
                  const SizedBox(height: 24),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildBasisVectors(TransformMatrix m) {
    final l10n = AppLocalizations.of(context)!;
    final colors = MathColors.of(context);
    return Wrap(
      spacing: 16,
      runSpacing: 8,
      children: [
        _buildBadge(
          label: l10n.basisVectorI('${m.exactA}', '${m.exactC}'),
          color: colors.basis,
        ),
        _buildBadge(
          label: l10n.basisVectorJ('${m.exactB}', '${m.exactD}'),
          color: colors.positive,
        ),
      ],
    );
  }

  Widget _buildBadge({required String label, required Color color}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        border: Border(left: BorderSide(color: color, width: 3)),
      ),
      child: Text(label, style: Theme.of(context).textTheme.bodyMedium),
    );
  }

  Widget _buildPresetChip(String title, String name) {
    return OptionChip(
      label: title,
      selected: _selectedPreset == name,
      onSelected: () => _applyPreset(name),
    );
  }

  Widget _buildCellControl(
    String name,
    QuadraticSurd val,
    ValueChanged<QuadraticSurd> onChanged,
  ) => CoefficientField(
    name: name,
    exact: val,
    revision: _coefficientRevision,
    onChanged: onChanged,
  );
}
