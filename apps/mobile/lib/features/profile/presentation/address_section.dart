import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/core/widgets/text_context_menu.dart';
import 'package:sheasy/features/profile/domain/address.dart';
import 'package:sheasy/l10n/app_localizations.dart';

String? addressErrorText(AppLocalizations l, AddressError? error) =>
    switch (error) {
      null => null,
      AddressError.format => l.err_address_format,
      AddressError.link => l.err_address_link,
      AddressError.tooLong => l.err_address_long,
      AddressError.tooShort => l.err_address_short,
    };

/// M11-settings → Profile: the address field and the «Hamı görsün» card.
class AddressSection extends StatelessWidget {
  const AddressSection({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.enabled,
    required this.error,
    required this.isPublic,
    required this.onChanged,
    required this.onPublicChanged,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final bool enabled;
  final AddressError? error;
  final bool isPublic;
  final ValueChanged<String> onChanged;
  final ValueChanged<bool> onPublicChanged;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final t = context.tokens;
    final value = normalizeAddress(controller.text);
    final length = value.runes.length;
    final errorText = addressErrorText(l, error);
    OutlineInputBorder border(Color c, double w) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          borderSide: BorderSide(color: c, width: w),
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(upperFor(context, l.address_label),
            style: AppTextStyles.labelSm().copyWith(color: t.textSecondary)),
        const SizedBox(height: AppSpace.s2),
        Semantics(
          hint: errorText ?? l.address_hint,
          child: TextField(
            controller: controller,
            focusNode: focusNode,
            enabled: enabled,
            // One to three lines of one logical line: no Enter, no new lines.
            minLines: 1,
            maxLines: 3,
            keyboardType: TextInputType.text,
            textInputAction: TextInputAction.done,
            textCapitalization: TextCapitalization.sentences,
            autofillHints: const [AutofillHints.fullStreetAddress],
            inputFormatters: [
              FilteringTextInputFormatter.deny(RegExp(r'[\r\n\u2028\u2029]'),
                  replacementString: ' '),
            ],
            contextMenuBuilder: flutterTextContextMenu,
            onChanged: onChanged,
            style: AppTextStyles.bodyMd().copyWith(color: t.textPrimary),
            decoration: InputDecoration(
              hintText: l.address_placeholder,
              hintMaxLines: 1,
              hintStyle: AppTextStyles.bodyMd().copyWith(
                  color: t.textSecondary, overflow: TextOverflow.ellipsis),
              filled: true,
              fillColor: t.bgSurface,
              constraints: const BoxConstraints(minHeight: AppSize.buttonHeight),
              contentPadding: const EdgeInsets.symmetric(
                  horizontal: AppSpace.s4, vertical: 18),
              enabledBorder: border(
                  errorText != null ? t.statusError : t.borderStrong,
                  errorText != null ? 2 : 1),
              focusedBorder:
                  border(errorText != null ? t.statusError : t.borderFocus, 2),
              disabledBorder: border(t.borderDefault, 1),
            ),
          ),
        ),
        const SizedBox(height: AppSpace.s1_5),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: errorText == null
                ? Text(l.address_hint,
                    style: AppTextStyles.caption()
                        .copyWith(color: t.textSecondary))
                : Semantics(
                    liveRegion: true,
                    child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(LucideIcons.circleAlert,
                              size: AppSize.iconSm, color: t.statusError),
                          const SizedBox(width: AppSpace.s1),
                          Expanded(
                            child: Text(errorText,
                                style: AppTextStyles.labelSm()
                                    .copyWith(color: t.statusError)),
                          ),
                        ]),
                  ),
          ),
          if (length >= 180) ...[
            const SizedBox(width: AppSpace.s2),
            Text('$length/$addressMaxLength',
                style: AppTextStyles.caption().copyWith(
                    color: length > addressMaxLength
                        ? t.statusError
                        : t.textSecondary)),
          ],
        ]),
        const SizedBox(height: AppSpace.s3),
        _VisibilityCard(
          // Readable but off while there is no address.
          enabled: value.isNotEmpty,
          busy: !enabled,
          on: isPublic,
          onChanged: onPublicChanged,
        ),
      ],
    );
  }
}

class _VisibilityCard extends StatelessWidget {
  const _VisibilityCard({
    required this.enabled,
    required this.busy,
    required this.on,
    required this.onChanged,
  });

  final bool enabled;
  final bool busy;
  final bool on;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final t = context.tokens;
    final duration = MediaQuery.of(context).disableAnimations
        ? Duration.zero
        : const Duration(milliseconds: 200);
    final caption = on ? l.address_vis_public : l.address_vis_after;
    final toggle = enabled && !busy
        ? () {
            onChanged(!on);
            // `sendAnnouncement` needs Flutter 3.35.
            // ignore: deprecated_member_use
            SemanticsService.announce(
                on ? l.address_vis_after : l.address_vis_public,
                Directionality.of(context));
          }
        : null;

    return Semantics(
      container: true,
      excludeSemantics: true,
      label: l.a11y_address_public,
      hint: caption,
      toggled: on,
      enabled: toggle != null,
      onTap: toggle,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: toggle,
        child: AnimatedContainer(
          duration: duration,
          padding: const EdgeInsets.symmetric(
              horizontal: AppSpace.s4, vertical: AppSpace.s3),
          decoration: BoxDecoration(
            color: on ? t.statusWarningSubtle : t.bgSurface,
            borderRadius: BorderRadius.circular(AppRadius.lg),
            border: Border.all(color: on ? t.statusWarning : t.borderDefault),
          ),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: on ? null : t.bgAccentSubtle,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                ),
                child: Icon(on ? LucideIcons.globe : LucideIcons.calendar,
                    size: AppSize.iconMd,
                    color: on ? t.statusWarning : t.textAccent),
              ),
              const SizedBox(width: AppSpace.s3),
              Expanded(
                child: Text(l.address_public,
                    style: AppTextStyles.labelLg().copyWith(
                        color: enabled ? t.textPrimary : t.textTertiary)),
              ),
              Opacity(
                opacity: enabled ? 1 : 0.5,
                child: IgnorePointer(
                  // The whole card is the switch.
                  child: Switch(
                    value: on,
                    onChanged: (_) {},
                    activeThumbColor: t.textOnAccent,
                    activeTrackColor: t.accentFill,
                    inactiveThumbColor: t.textOnAccent,
                    inactiveTrackColor: t.borderStrong,
                  ),
                ),
              ),
            ]),
            const SizedBox(height: AppSpace.s2),
            Text(caption,
                style: AppTextStyles.bodySm()
                    .copyWith(color: on ? t.textPrimary : t.textSecondary)),
          ]),
        ),
      ),
    );
  }
}
