// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'Sheasy';

  @override
  String get continue_btn => 'Continue';

  @override
  String get skip_btn => 'Skip →';

  @override
  String get complete_registration_btn => 'Complete registration';

  @override
  String get reg_title_step1 => 'Welcome!';

  @override
  String get reg_subtitle_step1 => 'Enter your phone number to register';

  @override
  String get reg_phone_label => 'Phone number';

  @override
  String get phone_helper => 'We will send an SMS code to this number';

  @override
  String get already_have_account => 'Already have an account? Sign in';

  @override
  String get reg_title_step2 => 'Verify your number';

  @override
  String get reg_subtitle_step2 => 'Enter the 6-digit code from SMS';

  @override
  String get sms_code_label => 'SMS code';

  @override
  String get resend_code => 'Resend code';

  @override
  String get reg_title_step3 => 'Create password';

  @override
  String get reg_subtitle_step3 => 'Minimum 8 characters — digits and letters';

  @override
  String get password_label => 'New password';

  @override
  String get confirm_password_label => 'Confirm password';

  @override
  String get strength_very_weak => 'Very weak';

  @override
  String get strength_weak => 'Weak';

  @override
  String get strength_good => 'Good';

  @override
  String get strength_strong => 'Strong';

  @override
  String get reg_title_step4 => 'Your specialization?';

  @override
  String get reg_subtitle_step4 => 'Select one or more areas';

  @override
  String get reg_subtitle_step4_badge => '✦ Optional — you can skip this';

  @override
  String get sector_manicure => 'Manicure / Pedicure';

  @override
  String get sector_hair_cut => 'Haircut / Styling';

  @override
  String get sector_hair_color => 'Hair coloring';

  @override
  String get sector_eyelash => 'Eyelashes / Brows';

  @override
  String get sector_cosmetology => 'Cosmetology';

  @override
  String get sector_massage => 'Massage / SPA';

  @override
  String get sector_makeup => 'Makeup / Visage';

  @override
  String get sector_barber => 'Barber';

  @override
  String get sector_tattoo => 'Tattoo / Piercing';

  @override
  String get sector_other => 'Other';

  @override
  String get reg_title_step5 => 'Welcome!';

  @override
  String get reg_subtitle_step5 => 'Account created 🎉';

  @override
  String get login_subtitle_step1 => 'Enter your phone number to sign in';

  @override
  String get login_password_label => 'Password';

  @override
  String get login_btn => 'Sign in';

  @override
  String get login_forgot_password => 'Forgot password?';

  @override
  String get login_no_account => 'Don\'t have an account? Register';

  @override
  String get login_title_welcome => 'Welcome back!';

  @override
  String get login_subtitle_welcome => 'You have successfully signed in';

  @override
  String get greeting_morning => 'Good morning,';

  @override
  String get greeting_afternoon => 'Good afternoon,';

  @override
  String get greeting_evening => 'Good evening,';

  @override
  String get toggle_theme => 'Toggle theme';

  @override
  String get notifications => 'Notifications';

  @override
  String get weekly_label => 'Last week';

  @override
  String get weekly_clients => 'Clients';

  @override
  String get weekly_hours => 'Hours';

  @override
  String get today_section_title => 'Today';

  @override
  String get today_finance => 'Finance';

  @override
  String get today_clients => 'Clients';

  @override
  String get upcoming_appointments_title => 'Upcoming appointments';

  @override
  String get upcoming_empty_title => 'No appointments today';

  @override
  String get upcoming_empty_hint => 'Tap + to add a new client';

  @override
  String get add_client_btn => 'Add client';

  @override
  String get add_appointment_title => 'New appointment';

  @override
  String get add_appointment_stub_hint => 'This screen will be ready soon.';

  @override
  String get nav_home => 'Home';

  @override
  String get nav_calendar => 'Calendar';

  @override
  String get nav_finance => 'Finance';

  @override
  String get nav_settings => 'Settings';

  @override
  String get settings_logout => 'Log out';

  @override
  String get cal_show_month => 'Show month';

  @override
  String get cal_collapse => 'Collapse';

  @override
  String get cal_today => 'Today';

  @override
  String get cal_add => 'Add';

  @override
  String get cal_count_unit => 'appt.';

  @override
  String get cal_status_scheduled => 'Scheduled';

  @override
  String get cal_status_completed => 'Completed';

  @override
  String get cal_status_cancelled => 'Cancelled';

  @override
  String get cal_status_no_show => 'No-show';

  @override
  String get cal_filter_all => 'All';

  @override
  String get cal_call => 'Call';

  @override
  String get cal_sms => 'SMS';

  @override
  String get cal_empty_title => 'No appointments';

  @override
  String get cal_empty_hint => 'Tap the “+ Add” button';

  @override
  String get cal_weekday_short => 'Mon,Tue,Wed,Thu,Fri,Sat,Sun';

  @override
  String get cal_month_names =>
      'January,February,March,April,May,June,July,August,September,October,November,December';

  @override
  String get error_generic => 'Something went wrong. Try again';

  @override
  String get offline => 'No internet connection';

  @override
  String get session_expired => 'Session expired. Log in again';

  @override
  String get err_rate_limited => 'Too many requests. Try again later';

  @override
  String get err_otp_invalid => 'Incorrect code';

  @override
  String get err_otp_expired => 'The code has expired. Send again';

  @override
  String get err_otp_attempts => 'Too many attempts. Try again in 10 minutes';

  @override
  String get err_otp_send_limit => 'Too many codes requested. Try again later';

  @override
  String get err_email_send_failed => 'We could not send the email. Try again';

  @override
  String get err_social_failed => 'Sign-in failed. Try again';

  @override
  String get err_social_email_unverified => 'This account\'s email is not verified. Continue with email';

  @override
  String get err_email_sign_in_required => 'An account with this email already exists. Continue with email';

  @override
  String get err_email_taken => 'This email is used by another account';

  @override
  String get err_reauth_failed => 'Confirmation failed. Try again or get a code by email';

  @override
  String get err_legal_version => 'The terms have been updated. Please review them again';

  @override
  String get err_phone_not_allowed => 'Only Azerbaijani mobile numbers are accepted';

  @override
  String get err_service_exists => 'A service with this name already exists';

  @override
  String get err_day_off_overlap => 'These dates are already in your days off';

  @override
  String get err_day_off_limit => 'Too many day-off periods';

  @override
  String get appt_overlap_confirm => 'There is already an appointment at this time. Save anyway?';

  @override
  String get slug_taken => 'This link is taken';

  @override
  String get slug_invalid => '3–30 characters: latin letters, digits, “-”';

  @override
  String get slug_reserved => 'This link cannot be used';

  @override
  String get err_slug_limit => 'You can change the link up to 3 times in 30 days';
}
