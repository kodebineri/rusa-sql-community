import 'package:flutter/widgets.dart';

/// A dependency-free progress bar, indeterminate or determinate.
///
/// With [value] set (0.0–1.0) the filled section tracks completed work; with
/// [value] null a short segment slides back and forth. Used for long-running
/// query/import/export work. Material's `LinearProgressIndicator` is not
/// available in this app.
class CompassProgressBar extends StatefulWidget {
  final Color color;
  final Color trackColor;
  final double height;

  /// Progress in 0.0–1.0, or `null` for an indeterminate bar.
  final double? value;

  const CompassProgressBar({
    super.key,
    required this.color,
    required this.trackColor,
    this.value,
    this.height = 6.0,
  });

  @override
  State<CompassProgressBar> createState() => _CompassProgressBarState();
}

class _CompassProgressBarState extends State<CompassProgressBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  );

  @override
  void initState() {
    super.initState();
    if (widget.value == null) _controller.repeat();
  }

  @override
  void didUpdateWidget(covariant CompassProgressBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.value != null) {
      if (_controller.isAnimating) _controller.stop();
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(widget.height / 2);
    return ClipRRect(
      borderRadius: radius,
      child: SizedBox(
        height: widget.height,
        child: ColoredBox(
          color: widget.trackColor,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final fill = Container(
                decoration: BoxDecoration(
                  color: widget.color,
                  borderRadius: radius,
                ),
              );
              final value = widget.value;
              if (value != null) {
                return Align(
                  alignment: Alignment.centerLeft,
                  child: SizedBox(
                    width: constraints.maxWidth * value.clamp(0.0, 1.0),
                    child: fill,
                  ),
                );
              }
              return AnimatedBuilder(
                animation: _controller,
                builder: (context, child) => Align(
                  alignment: Alignment(_controller.value * 2.0 - 1.0, 0.0),
                  child: child,
                ),
                child: SizedBox(
                  width: constraints.maxWidth * 0.35,
                  child: fill,
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
