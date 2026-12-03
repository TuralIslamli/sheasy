import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_az.dart';
import 'app_localizations_en.dart';
import 'app_localizations_ru.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
      : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
    delegate,
    GlobalMaterialLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
  ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('az'),
    Locale('en'),
    Locale('ru')
  ];

  /// Application title
  ///
  /// In az, this message translates to:
  /// **'Sheasy'**
  String get appTitle;

  /// No description provided for @continue_btn.
  ///
  /// In az, this message translates to:
  /// **'Davam et'**
  String get continue_btn;

  /// No description provided for @skip_btn.
  ///
  /// In az, this message translates to:
  /// **'Keç →'**
  String get skip_btn;

  /// No description provided for @complete_registration_btn.
  ///
  /// In az, this message translates to:
  /// **'Qeydiyyatı tamamla'**
  String get complete_registration_btn;

  /// No description provided for @reg_title_step1.
  ///
  /// In az, this message translates to:
  /// **'Xoş gəldiniz!'**
  String get reg_title_step1;

  /// No description provided for @reg_subtitle_step1.
  ///
  /// In az, this message translates to:
  /// **'Qeydiyyat üçün telefon nömrənizi daxil edin'**
  String get reg_subtitle_step1;

  /// No description provided for @reg_phone_label.
  ///
  /// In az, this message translates to:
  /// **'Telefon nömrəsi'**
  String get reg_phone_label;

  /// No description provided for @phone_helper.
  ///
  /// In az, this message translates to:
  /// **'Nömrənizə SMS kodu göndəriləcək'**
  String get phone_helper;

  /// No description provided for @already_have_account.
  ///
  /// In az, this message translates to:
  /// **'Hesabınız var? Daxil olun'**
  String get already_have_account;

  /// No description provided for @reg_title_step2.
  ///
  /// In az, this message translates to:
  /// **'Nömrəni təsdiq edin'**
  String get reg_title_step2;

  /// No description provided for @reg_subtitle_step2.
  ///
  /// In az, this message translates to:
  /// **'SMS-dən 6 rəqəmli kodu daxil edin'**
  String get reg_subtitle_step2;

  /// No description provided for @sms_code_label.
  ///
  /// In az, this message translates to:
  /// **'SMS kodu'**
  String get sms_code_label;

  /// No description provided for @resend_code.
  ///
  /// In az, this message translates to:
  /// **'Yenidən göndər'**
  String get resend_code;

  /// No description provided for @reg_title_step3.
  ///
  /// In az, this message translates to:
  /// **'Şifrə yaradın'**
  String get reg_title_step3;

  /// No description provided for @reg_subtitle_step3.
  ///
  /// In az, this message translates to:
  /// **'Minimum 8 simvol — rəqəm və hərflər'**
  String get reg_subtitle_step3;

  /// No description provided for @password_label.
  ///
  /// In az, this message translates to:
  /// **'Yeni şifrə'**
  String get password_label;

  /// No description provided for @confirm_password_label.
  ///
  /// In az, this message translates to:
  /// **'Şifrəni təsdiqləyin'**
  String get confirm_password_label;

  /// No description provided for @strength_very_weak.
  ///
  /// In az, this message translates to:
  /// **'Çox zəif'**
  String get strength_very_weak;

  /// No description provided for @strength_weak.
  ///
  /// In az, this message translates to:
  /// **'Zəif'**
  String get strength_weak;

  /// No description provided for @strength_good.
  ///
  /// In az, this message translates to:
  /// **'Yaxşı'**
  String get strength_good;

  /// No description provided for @strength_strong.
  ///
  /// In az, this message translates to:
  /// **'Güclü'**
  String get strength_strong;

  /// No description provided for @reg_title_step4.
  ///
  /// In az, this message translates to:
  /// **'İxtisasınız nədir?'**
  String get reg_title_step4;

  /// No description provided for @reg_subtitle_step4.
  ///
  /// In az, this message translates to:
  /// **'Bir və ya bir neçə sahə seçin'**
  String get reg_subtitle_step4;

  /// No description provided for @reg_subtitle_step4_badge.
  ///
  /// In az, this message translates to:
  /// **'✦ İstəyə bağlı — keçmək olar'**
  String get reg_subtitle_step4_badge;

  /// No description provided for @sector_manicure.
  ///
  /// In az, this message translates to:
  /// **'Manikür / Pedikür'**
  String get sector_manicure;

  /// No description provided for @sector_hair_cut.
  ///
  /// In az, this message translates to:
  /// **'Saç kəsmə / Düzəltmə'**
  String get sector_hair_cut;

  /// No description provided for @sector_hair_color.
  ///
  /// In az, this message translates to:
  /// **'Saç boyama'**
  String get sector_hair_color;

  /// No description provided for @sector_eyelash.
  ///
  /// In az, this message translates to:
  /// **'Kirpik / Qaş'**
  String get sector_eyelash;

  /// No description provided for @sector_cosmetology.
  ///
  /// In az, this message translates to:
  /// **'Kosmetologiya'**
  String get sector_cosmetology;

  /// No description provided for @sector_massage.
  ///
  /// In az, this message translates to:
  /// **'Masaj / SPA'**
  String get sector_massage;

  /// No description provided for @sector_makeup.
  ///
  /// In az, this message translates to:
  /// **'Makiyaj / Vizaj'**
  String get sector_makeup;

  /// No description provided for @sector_barber.
  ///
  /// In az, this message translates to:
  /// **'Bərbər'**
  String get sector_barber;

  /// No description provided for @sector_tattoo.
  ///
  /// In az, this message translates to:
  /// **'Döymə / Piersinq'**
  String get sector_tattoo;

  /// No description provided for @sector_other.
  ///
  /// In az, this message translates to:
  /// **'Digər'**
  String get sector_other;

  /// No description provided for @reg_title_step5.
  ///
  /// In az, this message translates to:
  /// **'Xoş gəldiniz!'**
  String get reg_title_step5;

  /// No description provided for @reg_subtitle_step5.
  ///
  /// In az, this message translates to:
  /// **'Hesab yaradıldı 🎉'**
  String get reg_subtitle_step5;

  /// No description provided for @login_subtitle_step1.
  ///
  /// In az, this message translates to:
  /// **'Daxil olmaq üçün telefon nömrənizi daxil edin'**
  String get login_subtitle_step1;

  /// No description provided for @login_password_label.
  ///
  /// In az, this message translates to:
  /// **'Şifrə'**
  String get login_password_label;

  /// No description provided for @login_btn.
  ///
  /// In az, this message translates to:
  /// **'Daxil ol'**
  String get login_btn;

  /// No description provided for @login_forgot_password.
  ///
  /// In az, this message translates to:
  /// **'Şifrəni unutmusunuz?'**
  String get login_forgot_password;

  /// No description provided for @login_no_account.
  ///
  /// In az, this message translates to:
  /// **'Hesabınız yoxdur? Qeydiyyatdan keçin'**
  String get login_no_account;

  /// No description provided for @login_title_welcome.
  ///
  /// In az, this message translates to:
  /// **'Xoş gəldiniz!'**
  String get login_title_welcome;

  /// No description provided for @login_subtitle_welcome.
  ///
  /// In az, this message translates to:
  /// **'Uğurla daxil oldunuz'**
  String get login_subtitle_welcome;

  /// No description provided for @greeting_morning.
  ///
  /// In az, this message translates to:
  /// **'Sabahınız xeyir,'**
  String get greeting_morning;

  /// No description provided for @greeting_afternoon.
  ///
  /// In az, this message translates to:
  /// **'Günortanız xeyir,'**
  String get greeting_afternoon;

  /// No description provided for @greeting_evening.
  ///
  /// In az, this message translates to:
  /// **'Axşamınız xeyir,'**
  String get greeting_evening;

  /// No description provided for @toggle_theme.
  ///
  /// In az, this message translates to:
  /// **'Mövzunu dəyişdir'**
  String get toggle_theme;

  /// No description provided for @notifications.
  ///
  /// In az, this message translates to:
  /// **'Bildirişlər'**
  String get notifications;

  /// No description provided for @weekly_label.
  ///
  /// In az, this message translates to:
  /// **'Keçən həftə'**
  String get weekly_label;

  /// No description provided for @weekly_clients.
  ///
  /// In az, this message translates to:
  /// **'Müştəri'**
  String get weekly_clients;

  /// No description provided for @weekly_hours.
  ///
  /// In az, this message translates to:
  /// **'Saat'**
  String get weekly_hours;

  /// No description provided for @today_section_title.
  ///
  /// In az, this message translates to:
  /// **'Bu gün'**
  String get today_section_title;

  /// No description provided for @today_finance.
  ///
  /// In az, this message translates to:
  /// **'Maliyyə'**
  String get today_finance;

  /// No description provided for @today_clients.
  ///
  /// In az, this message translates to:
  /// **'Müştərilər'**
  String get today_clients;

  /// No description provided for @upcoming_appointments_title.
  ///
  /// In az, this message translates to:
  /// **'Gözləyən qeydlər'**
  String get upcoming_appointments_title;

  /// No description provided for @upcoming_empty_title.
  ///
  /// In az, this message translates to:
  /// **'Bu gün qeyd yoxdur'**
  String get upcoming_empty_title;

  /// No description provided for @upcoming_empty_hint.
  ///
  /// In az, this message translates to:
  /// **'Yeni müştəri əlavə etmək üçün + düyməsini basın'**
  String get upcoming_empty_hint;

  /// No description provided for @add_client_btn.
  ///
  /// In az, this message translates to:
  /// **'Müştəri əlavə et'**
  String get add_client_btn;

  /// No description provided for @add_appointment_title.
  ///
  /// In az, this message translates to:
  /// **'Yeni qeyd'**
  String get add_appointment_title;

  /// No description provided for @add_appointment_stub_hint.
  ///
  /// In az, this message translates to:
  /// **'Bu ekran tezliklə hazır olacaq.'**
  String get add_appointment_stub_hint;

  /// No description provided for @nav_home.
  ///
  /// In az, this message translates to:
  /// **'Əsas'**
  String get nav_home;

  /// No description provided for @nav_calendar.
  ///
  /// In az, this message translates to:
  /// **'Təqvim'**
  String get nav_calendar;

  /// No description provided for @nav_finance.
  ///
  /// In az, this message translates to:
  /// **'Maliyyə'**
  String get nav_finance;

  /// No description provided for @nav_settings.
  ///
  /// In az, this message translates to:
  /// **'Ayarlar'**
  String get nav_settings;

  /// No description provided for @settings_logout.
  ///
  /// In az, this message translates to:
  /// **'Çıxış'**
  String get settings_logout;

  /// No description provided for @cal_show_month.
  ///
  /// In az, this message translates to:
  /// **'Ayı göstər'**
  String get cal_show_month;

  /// No description provided for @cal_collapse.
  ///
  /// In az, this message translates to:
  /// **'Yığ'**
  String get cal_collapse;

  /// No description provided for @cal_today.
  ///
  /// In az, this message translates to:
  /// **'Bu gün'**
  String get cal_today;

  /// No description provided for @cal_add.
  ///
  /// In az, this message translates to:
  /// **'Qeyd'**
  String get cal_add;

  /// No description provided for @cal_count_unit.
  ///
  /// In az, this message translates to:
  /// **'qeyd'**
  String get cal_count_unit;

  /// No description provided for @cal_status_scheduled.
  ///
  /// In az, this message translates to:
  /// **'Gözlənilir'**
  String get cal_status_scheduled;

  /// No description provided for @cal_status_completed.
  ///
  /// In az, this message translates to:
  /// **'Tamamlandı'**
  String get cal_status_completed;

  /// No description provided for @cal_status_cancelled.
  ///
  /// In az, this message translates to:
  /// **'Ləğv edildi'**
  String get cal_status_cancelled;

  /// No description provided for @cal_status_no_show.
  ///
  /// In az, this message translates to:
  /// **'Gəlmədi'**
  String get cal_status_no_show;

  /// No description provided for @cal_filter_all.
  ///
  /// In az, this message translates to:
  /// **'Hamısı'**
  String get cal_filter_all;

  /// No description provided for @cal_call.
  ///
  /// In az, this message translates to:
  /// **'Zəng et'**
  String get cal_call;

  /// No description provided for @cal_sms.
  ///
  /// In az, this message translates to:
  /// **'SMS göndər'**
  String get cal_sms;

  /// No description provided for @cal_empty_title.
  ///
  /// In az, this message translates to:
  /// **'Qeyd yoxdur'**
  String get cal_empty_title;

  /// No description provided for @cal_empty_hint.
  ///
  /// In az, this message translates to:
  /// **'«+ Qeyd» düyməsinə basın'**
  String get cal_empty_hint;

  /// No description provided for @cal_weekday_short.
  ///
  /// In az, this message translates to:
  /// **'Be,Ça,Çə,Ca,Cü,Şə,Ba'**
  String get cal_weekday_short;

  /// No description provided for @cal_month_names.
  ///
  /// In az, this message translates to:
  /// **'Yanvar,Fevral,Mart,Aprel,May,İyun,İyul,Avqust,Sentyabr,Oktyabr,Noyabr,Dekabr'**
  String get cal_month_names;

  /// No description provided for @error_generic.
  ///
  /// In az, this message translates to:
  /// **'Xəta baş verdi. Yenidən cəhd edin'**
  String get error_generic;

  /// No description provided for @offline.
  ///
  /// In az, this message translates to:
  /// **'İnternet bağlantısı yoxdur'**
  String get offline;

  /// No description provided for @session_expired.
  ///
  /// In az, this message translates to:
  /// **'Sessiyanın vaxtı bitib. Yenidən daxil olun'**
  String get session_expired;

  /// No description provided for @err_rate_limited.
  ///
  /// In az, this message translates to:
  /// **'Çox sayda sorğu. Sonra yenidən cəhd edin'**
  String get err_rate_limited;

  /// No description provided for @err_otp_invalid.
  ///
  /// In az, this message translates to:
  /// **'Kod yanlışdır'**
  String get err_otp_invalid;

  /// No description provided for @err_otp_expired.
  ///
  /// In az, this message translates to:
  /// **'Kodun vaxtı bitib. Yenidən göndərin'**
  String get err_otp_expired;

  /// No description provided for @err_otp_attempts.
  ///
  /// In az, this message translates to:
  /// **'Çox sayda cəhd. 10 dəqiqə sonra yenidən cəhd edin'**
  String get err_otp_attempts;

  /// No description provided for @err_otp_send_limit.
  ///
  /// In az, this message translates to:
  /// **'Çox sayda kod istənilib. Bir az sonra yenidən cəhd edin'**
  String get err_otp_send_limit;

  /// No description provided for @err_email_send_failed.
  ///
  /// In az, this message translates to:
  /// **'Məktubu göndərmək alınmadı. Yenidən cəhd edin'**
  String get err_email_send_failed;

  /// No description provided for @err_social_failed.
  ///
  /// In az, this message translates to:
  /// **'Giriş alınmadı. Yenidən cəhd edin'**
  String get err_social_failed;

  /// No description provided for @err_social_email_unverified.
  ///
  /// In az, this message translates to:
  /// **'Bu hesabın e-poçtu təsdiqlənməyib. E-poçt ilə daxil olun'**
  String get err_social_email_unverified;

  /// No description provided for @err_email_sign_in_required.
  ///
  /// In az, this message translates to:
  /// **'Bu e-poçtla hesab artıq var. E-poçt ilə daxil olun'**
  String get err_email_sign_in_required;

  /// No description provided for @err_email_taken.
  ///
  /// In az, this message translates to:
  /// **'Bu e-poçt başqa hesabda istifadə olunur'**
  String get err_email_taken;

  /// No description provided for @err_reauth_failed.
  ///
  /// In az, this message translates to:
  /// **'Təsdiq alınmadı. Yenidən cəhd edin və ya kodu e-poçta göndərin'**
  String get err_reauth_failed;

  /// No description provided for @err_legal_version.
  ///
  /// In az, this message translates to:
  /// **'Şərtlər yeniləndi. Zəhmət olmasa yenidən baxın'**
  String get err_legal_version;

  /// No description provided for @err_phone_not_allowed.
  ///
  /// In az, this message translates to:
  /// **'Yalnız Azərbaycan mobil nömrələri qəbul edilir'**
  String get err_phone_not_allowed;

  /// No description provided for @err_service_exists.
  ///
  /// In az, this message translates to:
  /// **'Bu adda xidmət artıq var'**
  String get err_service_exists;

  /// No description provided for @err_day_off_overlap.
  ///
  /// In az, this message translates to:
  /// **'Bu tarixlər artıq istirahət günlərinə daxildir'**
  String get err_day_off_overlap;

  /// No description provided for @err_day_off_limit.
  ///
  /// In az, this message translates to:
  /// **'İstirahət günlərinin sayı çox böyükdür'**
  String get err_day_off_limit;

  /// No description provided for @appt_overlap_confirm.
  ///
  /// In az, this message translates to:
  /// **'Bu vaxtda artıq qeyd var. Yenə də saxlansın?'**
  String get appt_overlap_confirm;

  /// No description provided for @slug_taken.
  ///
  /// In az, this message translates to:
  /// **'Bu link artıq tutulub'**
  String get slug_taken;

  /// No description provided for @slug_invalid.
  ///
  /// In az, this message translates to:
  /// **'3–30 simvol: latın hərfləri, rəqəmlər, «-»'**
  String get slug_invalid;

  /// No description provided for @slug_reserved.
  ///
  /// In az, this message translates to:
  /// **'Bu link istifadə edilə bilməz'**
  String get slug_reserved;

  /// No description provided for @err_slug_limit.
  ///
  /// In az, this message translates to:
  /// **'Linki 30 gündə 3 dəfədən çox dəyişmək olmaz'**
  String get err_slug_limit;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['az', 'en', 'ru'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'az':
      return AppLocalizationsAz();
    case 'en':
      return AppLocalizationsEn();
    case 'ru':
      return AppLocalizationsRu();
  }

  throw FlutterError(
      'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
      'an issue with the localizations generation tool. Please file an issue '
      'on GitHub with a reproducible sample app and the gen-l10n configuration '
      'that was used.');
}
