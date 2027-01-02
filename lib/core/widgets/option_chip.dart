import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// A [ChoiceChip] for one option of a group where exactly one is chosen
/// (theme, topic category, transformation preset), exposed to screen
/// readers as a radio button.
///
/// A chip's own node is a button, and the Windows accessibility bridge
/// picks the button role over any checked state, so UI Automation showed
/// every option as a plain button and Narrator never said which one was
/// chosen. This node carries the label, the checked state and the tap
/// instead, and mirrors the chip's keyboard focus so Narrator still
/// follows Tab.
class OptionChip extends StatefulWidget {
  final String label;
  final bool selected;
  final VoidCallback onSelected;

  const OptionChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onSelected,
  });

  @override
  State<OptionChip> createState() => _OptionChipState();
}

class _OptionChipState extends State<OptionChip> {
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(_onFocus);
  }

  void _onFocus() => setState(() {});

  @override
  void dispose() {
    _focus
      ..removeListener(_onFocus)
      ..dispose();
    super.dispose();
  }

  /// The label with its check mark. Material's own mark widens the chip, which
  /// pushed its neighbours aside and, near the end of a line, moved the chip
  /// just tapped to the next one. Here the label makes room inside the chip,
  /// and a group of up to five takes no more room than with Material's mark.
  Widget _buildLabel(BuildContext context) {
    final mark = 18 * MediaQuery.textScalerOf(context).scale(1);
    final duration = AppTheme.motion(context);
    return Stack(
      alignment: AlignmentDirectional.centerStart,
      children: [
        AnimatedOpacity(
          opacity: widget.selected ? 1 : 0,
          duration: duration,
          // Only while the label is out of its way.
          curve: widget.selected
              ? const Interval(.5, 1)
              : const Interval(0, .5),
          child: Icon(
            Icons.check_rounded,
            size: mark,
            color: Theme.of(context).colorScheme.onSecondaryContainer,
          ),
        ),
        AnimatedPadding(
          padding: widget.selected
              ? EdgeInsetsDirectional.only(start: mark + 2, end: 4)
              : EdgeInsetsDirectional.symmetric(horizontal: mark / 2 + 3),
          duration: duration,
          curve: Curves.easeInOut,
          child: Text(widget.label),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    inMutuallyExclusiveGroup: true,
    checked: widget.selected,
    focusable: true,
    focused: _focus.hasFocus,
    label: widget.label,
    onTap: widget.onSelected,
    child: ExcludeSemantics(
      child: ChoiceChip(
        focusNode: _focus,
        label: _buildLabel(context),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
        labelPadding: EdgeInsets.zero,
        showCheckmark: false,
        selected: widget.selected,
        onSelected: (_) => widget.onSelected(),
      ),
    ),
  );
}
