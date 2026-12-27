// G02 toast (R-092 Stage 2): above tab bar (bottom 104), min 52,
// radius 22, one optional action, 3.2 s.
import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

class SadafToast extends StatelessWidget {
  const SadafToast({
    super.key,
    required this.message,
    this.actionLabel,
    this.onAction,
    this.icon,
  });
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;
  final IconData? icon;
  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    label: message,
    child: Container(
      constraints: const BoxConstraints(minHeight: 52),
      padding: const EdgeInsets.symmetric(
        horizontal: SadafSpace.s4,
        vertical: SadafSpace.s2,
      ),
      decoration: BoxDecoration(
        color: SadafColor.ink,
        borderRadius: BorderRadius.circular(SadafRadius.lg),
        boxShadow: const [SadafShadow.float],
      ),
      child: Row(
        children: [
          if (icon != null) ...[
            Icon(icon, size: 20, color: SadafColor.on),
            const SizedBox(width: SadafSpace.s2),
          ],
          Expanded(
            child: Text(
              message,
              style: SadafType.style(
                SadafType.body,
                FontWeight.w500,
                color: SadafColor.on,
              ),
            ),
          ),
          if (actionLabel != null)
            TextButton(
              onPressed: onAction,
              child: Text(
                actionLabel!,
                style: SadafType.style(
                  SadafType.body,
                  FontWeight.w700,
                  color: SadafColor.amb2,
                ),
              ),
            ),
        ],
      ),
    ),
  );
}

void showSadafToast(
  BuildContext context, {
  required String message,
  String? actionLabel,
  VoidCallback? onAction,
  IconData? icon,
}) {
  final messenger = ScaffoldMessenger.of(context);
  // Audit L2: 104 clears the tab bar on tab pages; pushed pages
  // and wide windows use 88 -- lower than the tab-bar offset but
  // still clear of bottom action buttons (a 24 margin covered
  // the vault editor save button).
  final onTabPage =
      MediaQuery.sizeOf(context).width < 600 &&
      (ModalRoute.of(context)?.isFirst ?? true);
  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(
    SnackBar(
      duration: const Duration(milliseconds: 3200),
      behavior: SnackBarBehavior.floating,
      backgroundColor: Colors.transparent,
      elevation: 0,
      padding: EdgeInsets.zero,
      margin: EdgeInsets.fromLTRB(16, 0, 16, onTabPage ? 104 : 88),
      // Cap the width on desktop windows; phones use margins.
      content: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: SadafToast(
            message: message,
            actionLabel: actionLabel,
            onAction: () {
              messenger.hideCurrentSnackBar();
              onAction?.call();
            },
            icon: icon,
          ),
        ),
      ),
    ),
  );
}
