import 'package:flutter/material.dart';

/// Paints the action across the whole card, including the revealed swipe gap.
class SwipeActionCard extends StatefulWidget {
  const SwipeActionCard({
    super.key,
    required this.dismissibleKey,
    required this.enabled,
    required this.editBackground,
    required this.deleteBackground,
    required this.onEdit,
    this.onDelete,
    required this.child,
  });

  final Key dismissibleKey;
  final bool enabled;
  final Widget editBackground, deleteBackground, child;
  final VoidCallback onEdit;
  final Future<void> Function()? onDelete;

  @override
  State<SwipeActionCard> createState() => _SwipeActionCardState();
}

class _SwipeActionCardState extends State<SwipeActionCard> {
  bool _active = false;
  bool _right = false;

  bool _swipeRight(DismissDirection direction) =>
      (direction == DismissDirection.startToEnd) ==
      (Directionality.of(context) == TextDirection.ltr);

  @override
  Widget build(BuildContext context) => SizedBox(
    width: double.infinity,
    child: ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Stack(
        children: [
          if (_active)
            Positioned.fill(
              child: IgnorePointer(
                child: ExcludeSemantics(
                  child: _right
                      ? widget.editBackground
                      : widget.deleteBackground,
                ),
              ),
            ),
          Dismissible(
            key: widget.dismissibleKey,
            direction: !widget.enabled
                ? DismissDirection.none
                : widget.onDelete != null
                ? DismissDirection.horizontal
                : Directionality.of(context) == TextDirection.ltr
                ? DismissDirection.startToEnd
                : DismissDirection.endToStart,
            onUpdate: (details) {
              final active = details.progress > 0;
              final right = _swipeRight(details.direction);
              if (_active != active || _right != right) {
                setState(() {
                  _active = active;
                  _right = right;
                });
              }
            },
            confirmDismiss: (direction) async {
              if (widget.enabled) {
                if (_swipeRight(direction)) {
                  widget.onEdit();
                } else {
                  await widget.onDelete?.call();
                }
              }
              // Deletion comes from the repository; edit/cancel restores the card.
              return false;
            },
            child: SizedBox(width: double.infinity, child: widget.child),
          ),
        ],
      ),
    ),
  );
}
