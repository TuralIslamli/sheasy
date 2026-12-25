import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/theme/colors.dart';
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/l10n/app_localizations.dart';

/// «Online qeyd linkinizi paylaşın» banner (D-54). Shown until the first
/// online booking arrives; the «Sonra» button hides it for the session.
/// The «Paylaş» CTA is wired up in UI-28.
class ShareBookingBanner extends StatelessWidget {
  final VoidCallback onLater;
  final VoidCallback? onShare;

  /// False while the booking page does not work yet: the card asks to turn it on.
  final bool ready;

  const ShareBookingBanner({
    super.key,
    required this.onLater,
    this.onShare,
    this.ready = true,
    this.blocked = false,
  });

  /// Booking is on but clients cannot book (TECH-135 item 5).
  final bool blocked;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final t = context.tokens;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: t.bgAccentSubtle,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: context.surfaceBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(LucideIcons.share2, size: 20, color: context.accentBlue),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  blocked
                      ? l10n.home_blocked_title
                      : ready
                          ? l10n.home_share_title
                          : l10n.ob_readiness_title,
                  style: AppTextStyles.cardLabel()
                      .copyWith(color: t.textPrimary),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            blocked ? l10n.home_blocked_body : l10n.home_share_body,
            style: AppTextStyles.bodySm().copyWith(color: t.textPrimary),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onShare,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  decoration: BoxDecoration(
                    color: AppColors.calendarSelectedBg,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    blocked
                        ? l10n.home_blocked_cta
                        : ready
                            ? l10n.home_share_cta
                            : l10n.home_activate_cta,
                    style: AppTextStyles.buttonLabel()
                        .copyWith(color: AppColors.white),
                  ),
                ),
              ),
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onLater,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  child: Text(
                    l10n.later,
                    style: AppTextStyles.buttonLabel()
                        .copyWith(color: t.textPrimary),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
