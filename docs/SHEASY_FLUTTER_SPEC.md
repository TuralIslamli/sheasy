# 📱 Sheasy — Flutter Development Specification

> **Mobile app for beauty/service professionals**  
> **Primary language:** Azerbaijani (AZ) with RU/EN support  
> **Date:** May 7, 2026

---

## 📋 Table of Contents

1. [Overview](#overview)
2. [Design System](#design-system)
3. [App Architecture](#app-architecture)
4. [Screen Specifications](#screen-specifications)
5. [Components Library](#components-library)
6. [Data Models](#data-models)
7. [User Flows](#user-flows)
8. [Localization](#localization)
9. [Pro Plan Features](#pro-plan-features)

---

## 🎯 Overview

### App Purpose
Sheasy is a mobile CRM for beauty/service professionals (nail technicians, hairdressers, barbers) to manage appointments, track finances, and communicate with clients.

### Tech Stack
- Flutter 3.22+
- Dart 3.4+
- Riverpod 2
- Dio
- Hive
- freezed
- go_router
- intl
- flutter_secure_storage

### Implementation Guardrails

- Product source of truth: `docs/SHEASY_PRD.md`.
- API source of truth: `specs/api.openapi.yaml`.
- Design source of truth: Figma + `docs/BRAND_GUIDELINES.md`.
- No hardcoded user-facing strings or colors in widgets.
- Store auth tokens only in `flutter_secure_storage`.
- Support AZ, RU, EN and light/dark themes.

## 🎨 Design System

### Color Palette

#### Primary Colors
```dart
// Light Mode
primary: Color(0xFF3B82F6),        // blue-500
secondary: Color(0xFF06B6D4),      // cyan-600
gradient: LinearGradient(
  colors: [Color(0xFF3B82F6), Color(0xFF06B6D4)],
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
),

// Dark Mode (default)
background: Color(0xFF000000),     // black
surface: Color(0xFF0A0A0A),        // gray-950
card: Color(0xFF171717),           // gray-900
```

#### Semantic Colors
```dart
success: Color(0xFF10B981),        // emerald-500
warning: Color(0xFFF59E0B),        // amber-500
error: Color(0xEF4444),            // red-500
info: Color(0xFF3B82F6),           // blue-500
```

#### Pro Plan Colors
```dart
proPrimary: Color(0xFFF59E0B),     // amber-500
proSecondary: Color(0xFFF97316),   // orange-500
proGradient: LinearGradient(
  colors: [
    Color(0xFFFDE68A),             // amber-200
    Color(0xFFF59E0B),             // amber-500
    Color(0xFFD97706),             // amber-600
  ],
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
),
```

### Typography

```dart
// Font Family: System default (SF Pro on iOS, Roboto on Android)

// Headers
h1: TextStyle(fontSize: 28, fontWeight: FontWeight.w700), // Bold
h2: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
h3: TextStyle(fontSize: 18, fontWeight: FontWeight.w600), // Semibold

// Body
bodyLarge: TextStyle(fontSize: 16, fontWeight: FontWeight.w400),
bodyMedium: TextStyle(fontSize: 15, fontWeight: FontWeight.w400),
bodySmall: TextStyle(fontSize: 13, fontWeight: FontWeight.w400),

// Labels
labelLarge: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
labelMedium: TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
labelSmall: TextStyle(fontSize: 11, fontWeight: FontWeight.w500),
caption: TextStyle(fontSize: 9, fontWeight: FontWeight.w600),    // Nav labels
```

### Spacing System

```dart
const spacing = {
  xs: 4.0,
  sm: 8.0,
  md: 12.0,
  lg: 16.0,
  xl: 20.0,
  xxl: 24.0,
  xxxl: 32.0,
};
```

### Border Radius

```dart
const borderRadius = {
  small: 12.0,      // Buttons, inputs
  medium: 16.0,     // Small cards
  large: 20.0,      // Large cards
  full: 999.0,      // Pills, avatars
};
```

### Shadows

```dart
// Light Mode
cardShadow: BoxShadow(
  color: Color(0x0F000000),  // rgba(0,0,0,0.06)
  blurRadius: 12,
  offset: Offset(0, 2),
),

// Dark Mode
cardShadowDark: BoxShadow(
  color: Color(0x4D000000),  // rgba(0,0,0,0.3)
  blurRadius: 12,
  offset: Offset(0, 2),
),

// Blue glow (for gradient cards)
blueShadow: BoxShadow(
  color: Color(0x4D3B82F6),  // blue-500 at 30%
  blurRadius: 16,
  offset: Offset(0, 4),
),
```

### Icons
- **Library:** lucide_flutter or flutter_feather_icons
- **Default size:** 20-24px
- **Active color:** Blue-600 (light) / Blue-400 (dark)
- **Inactive color:** Gray-400

---

## 🏗️ App Architecture

### Navigation Structure

```
App Root
├── Splash Screen (3s logo animation)
├── Auth Flow
│   ├── Registration (5 steps)
│   │   ├── 1. Phone Number (+994)
│   │   ├── 2. OTP Verification (6 digits)
│   │   ├── 3. Password Creation
│   │   ├── 4. Sector Selection (optional, skippable)
│   │   └── 5. Welcome Screen (confetti)
│   └── Login (3 steps)
│       ├── 1. Phone Number
│       ├── 2. Password
│       └── 3. Welcome Screen
└── Main App (Bottom Nav)
    ├── Home Tab
    ├── Calendar Tab
    ├── Finance Tab
    └── Settings Tab
```

### State Management

Use Riverpod 2 only. Do not mix Provider/Bloc into the app architecture.

Core providers:

1. `localeProvider`
   - current locale: `az` | `ru` | `en`
   - persisted locally
2. `themeModeProvider`
   - light/dark/system mode
   - persisted locally
3. `subscriptionProvider`
   - Free/Pro state from backend, cached locally
4. `authControllerProvider`
   - access token lifecycle, refresh, logout
5. `userProfileProvider`
   - profile, onboarding state, profession, work settings

### Local Storage

```dart
// Secure storage
'sheasy_access_token'
'sheasy_refresh_token'

// Hive boxes
- settings
- user_profile_cache
- appointments_cache
- clients_cache
- services_cache
- finance_records_cache
```

---

## 📱 Screen Specifications

### 1. Splash Screen

**Duration:** 3 seconds  
**Animation:** Logo fade-in + scale (0.9→1.0)  
**Background:** Gradient (blue-500 → cyan-600)  
**Auto-navigate:** → AuthFlow (if not authenticated) or Home (if authenticated)

---

### 2. Auth Flow — Registration

#### Step 1: Phone Number
- **Title:** "Xoş\ngəldiniz!" (Welcome!)
- **Subtitle:** "Qeydiyyat üçün telefon nömrənizi daxil edin"
- **Input:**
  - Label: "Telefon nömrəsi"
  - Prefix: +994 flag 🇦🇿
  - Format: `+994 XX XXX-XX-XX`
  - Validation: 9 digits after +994
- **Button:** "Davam et" (disabled until valid)
- **Footer:** "Artıq hesabınız var? Daxil ol" → Switch to Login

#### Step 2: OTP Verification
- **Title:** "Nömrəni\ntəsdiq edin"
- **Subtitle:** "SMS-dən 6 rəqəmli kodu daxil edin"
- **Input:** 6 separate digit boxes (auto-focus next)
- **Paste support:** Yes
- **Resend:** "Yenidən göndər" (after 60s countdown)
- **Auto-submit:** When 6 digits filled

#### Step 3: Password Creation
- **Title:** "Şifrə\nyaradın"
- **Subtitle:** "Minimum 8 simvol — rəqəm və hərflər"
- **Input:**
  - Password field with show/hide toggle
  - Confirm password field
- **Strength indicator:** 4-level bar
  - 0-5 chars: Red "Çox zəif"
  - 6-7 chars: Yellow "Zəif"
  - 8-11 chars: Blue "Yaxşı"
  - 12+ chars: Green "Güclü"
- **Validation:**
  - Min 8 characters
  - Passwords must match

#### Step 4: Sector Selection (Optional)
- **Title:** "Xidmət sahəsi"
- **Subtitle:** "İstəyə bağlı — keçmək olar"
- **Options:** Grid of 8 sectors with emojis
  - 💅 Manikür / Pedikür
  - ✂️ Saç ustası
  - 🧔 Bərbər (Barber)
  - 💆 Kosmetoloq
  - 💄 Vizajist (Make-up)
  - 💪 Fitnes məşqçi
  - 📸 Fotoqraf
  - 🎓 Digər
- **Buttons:**
  - "Keç" (skip)
  - "Saxla və davam et" (save & continue)

#### Step 5: Welcome Screen
- **Animation:** Confetti particles (18 pieces, radial explosion)
- **Text:** "Xoş gəlmisiniz, [FirstName]!"
- **Subtitle:** "Hesabınız yaradıldı"
- **Duration:** 3s → Auto navigate to Home
- **Icon:** Sparkles (animated)

---

### 3. Auth Flow — Login

#### Step 1: Phone Number
- Same as Registration Step 1
- **Footer:** "Hesabınız yoxdur? Qeydiyyatdan keçin"

#### Step 2: Password
- **Title:** "Şifrəni daxil edin"
- **Subtitle:** "Hesabınıza daxil olmaq üçün şifrə"
- **Input:** Password with show/hide
- **Link:** "Şifrəni unutmusunuz?" (Forgot password)
- **Button:** "Daxil ol"

#### Step 3: Welcome
- **Text:** "Xoş gəldiniz, [FirstName]!"
- **Duration:** 1.5s → Auto navigate to Home

---

### 4. Home Screen

#### Header (visible only on Home)
- **Left:**
  - Profile photo (48×48px, rounded)
  - Greeting: "Sabahınız xeyir," / "Günortanız xeyir," / "Axşamınız xeyir,"
  - Name: "Əli M." + Pro badge (if isPro)
- **Right:**
  - Dark/Light toggle button
  - Notification bell (red dot indicator)

#### Weekly Stats Card (Gradient)
- **Background:** Blue-500 → Cyan-600 gradient
- **Content:**
  - Label: "Keçən həftə"
  - Amount: "4 580 ₼"
  - Badge: "+12%" (growth indicator)
  - Bottom row:
    - Clients: "24"
    - Divider
    - Hours: "38.5"
    - Chevron right

#### Today's Stats (2-column grid)
- **Card 1 — Finance:**
  - Icon: Wallet (emerald)
  - Label: "Maliyyə"
  - Value: "1 250 ₼"
- **Card 2 — Clients:**
  - Icon: Users (blue)
  - Label: "Müştərilər"
  - Value: "4 nəf."

#### Upcoming Appointments
- **Header:** "Gözləyən qeydlər"
- **Empty state:**
  - Icon: Calendar (64×64, blue-50 background)
  - Text: "Bu gün qeyd yoxdur"
  - Hint: "Yeni müştəri əlavə etmək üçün + düyməsini basın"
  - Button: "+ Müştəri əlavə et" → Open AddClient modal
- **Client cards:**
  - Avatar (48×48)
  - Name (bold, 15px)
  - Service (13px, gray)
  - Time: Clock icon + "14:00 - 15:30" (blue)
  - Actions (if Pro):
    - Phone button (blue)
    - SMS button (green)
  - Actions (if Free):
    - More vertical menu

---

### 5. Calendar Screen

#### Header
- **Title:** "Təqvim"
- **View toggle:** Week / Month

#### Week View (default)
- **Top:** Month/Year + Left/Right arrows
- **Week grid:** 7 days (Mon-Sun)
  - Selected day: Blue highlight
  - Today: Blue border
  - Has appointments: Dot indicator
- **"Bu gün" button:** Jump to today

#### Day Appointments List
- **Header:** Date + count (e.g., "23 aprel · 3 qeyd")
- **Status tabs:**
  - "Hamısı" (default)
  - "Tamamlandı"
  - "Gözlənilir"
- **Appointment card:**
  - Time badge (left, colored by status)
  - Avatar or initials
  - Name + Service
  - Duration + Price
  - Status icon (checkmark if completed)
  - Phone/SMS buttons (if Pro)

#### Month View
- **Grid:** 7×5 or 7×6 calendar
- **Selected day:** Blue background
- **Days with appointments:** Small dot
- **Expand/collapse:** Show selected day's appointments below

#### Empty State
- Icon: Calendar
- Text: "Qeyd yoxdur"
- Hint: "«+ Qeyd» düyməsinə basın"

---

### 6. Finance Screen

#### Header
- **Title:** "Maliyyə"
- **Badge:** "Pro" (amber) or "Free" (gray)

#### Weekly Revenue Card (Gradient)
- **Label:** "Bu həftə"
- **Amount:** "3 160 ₼"
- **Badges:**
  - "+18%" (green arrow up)
  - "Orta çek: 132 ₼"

#### Weekly Bar Chart
- **7 bars:** Be, Ça, Çə, Ca, Cü, Şə, Ba
- **Gradient bars:** Blue-500 → Cyan-400
- **Height:** Relative to max value

#### Top Services (Pro Feature)
- **Header:** "Ən populyar xidmətlər" + Crown icon (if Free)
- **If Free:** Blur overlay + "Pro-ya keç" button
- **If Pro:** 4 service cards
  - Service name
  - Amount: "1 240 ₼"
  - Percentage: "38%"
  - Progress bar (gradient)

---

### 7. Settings Screen

**iOS-style grouped list (4 groups)**

#### Group 1: Profile
- **Avatar + Name:** Tap to edit
  - Edit modal:
    - First Name input
    - Last Name input
    - Phone input (formatted)
    - Sector dropdown
    - Work hours picker
    - Save/Cancel buttons

#### Group 2: Account
- **Language:**
  - Label: "Dil / Язык / Language"
  - Value: "🇦🇿 Azərbaycan" (chevron right)
  - Modal: 3 radio options (AZ/RU/EN)
- **Subscription:**
  - Label: "Pro üzvlük"
  - Value: Badge (Pro/Free)
  - Toggle Pro (for testing)

#### Group 3: Appearance
- **Dark Mode:**
  - Label: "Qaranlıq rejim"
  - Toggle switch (default: ON)

#### Group 4: Account Actions
- **Sign Out:**
  - Red text
  - Icon: LogOut
  - Confirmation alert

---

### 8. Bottom Navigation

**Height:** 72px  
**Items:** 4 + Center FAB  
**Background:** White (light) / Gray-900 (dark)  
**Border top:** Gray-200 / Gray-800

#### Nav Items
1. **Home**
   - Icon: Home (22px)
   - Label: "Əsas" (visible when active)
   - Active color: Blue-600/400
2. **Calendar**
   - Icon: Calendar
   - Label: "Təqvim"
3. **FAB (Center)**
   - Size: 56×56px
   - Elevation: 8
   - Gradient: Blue or Amber (if Pro)
   - Icon: Plus or Mic (if Pro)
   - Border: 3.5px white/black
   - **Interactions:**
     - Short press: Open AddClient modal
     - Long press (2s): Open VoiceWidget (if Pro)
   - **Pro animation:** Pulsing ring (1 ring, 3.2s duration)
4. **Finance**
   - Icon: FileText
   - Label: "Maliyyə"
5. **Settings**
   - Icon: Settings
   - Label: "Ayarlar"

**Tab transitions:** Slide animation (left/right based on direction)

---

## 🧩 Components Library

### 1. Buttons

#### Primary Button
```dart
Container(
  height: 48,
  decoration: BoxDecoration(
    gradient: LinearGradient(
      colors: [Color(0xFF60A5FA), Color(0xFF3B82F6), Color(0xFF1D4ED8)],
    ),
    borderRadius: BorderRadius.circular(24),
    boxShadow: [
      BoxShadow(
        color: Color(0x8C3B82F6),  // blue-500/55%
        blurRadius: 28,
        offset: Offset(0, 8),
      ),
    ],
  ),
  child: Text('Davam et'),
)
```

#### Secondary Button
```dart
// Outline style, no fill
border: Border.all(color: Colors.blue, width: 1.5),
```

#### Icon Button
```dart
// 36×36 or 40×40
// Circular
// Light background for dark mode
```

### 2. Input Fields

#### Text Input
```dart
TextField(
  decoration: InputDecoration(
    labelText: 'Telefon nömrəsi',
    prefixText: '+994 ',
    filled: true,
    fillColor: isDark ? Color(0xFF1F2937) : Colors.white,
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(16),
      borderSide: BorderSide(color: Color(0xFFE5E7EB)),
    ),
  ),
)
```

#### OTP Input
- 6 separate boxes (48×48px)
- Auto-focus next on input
- Paste support
- Active border: Blue-500

#### Work Hours Picker
- Start/end time controls for default work day
- Optional weekday selector
- 15-minute increments
- Clear empty state when skipped

### 3. Cards

#### Gradient Card (Stats)
```dart
Container(
  decoration: BoxDecoration(
    gradient: LinearGradient(
      colors: [Color(0xFF3B82F6), Color(0xFF06B6D4)],
    ),
    borderRadius: BorderRadius.circular(20),
    boxShadow: [
      BoxShadow(
        color: Color(0x4D60A5FA),
        blurRadius: 16,
        offset: Offset(0, 4),
      ),
    ],
  ),
)
```

#### White Card (Appointments)
```dart
Container(
  decoration: BoxDecoration(
    color: isDark ? Color(0xFF171717) : Colors.white,
    borderRadius: BorderRadius.circular(20),
    boxShadow: [
      BoxShadow(
        color: isDark ? Color(0x4D000000) : Color(0x0F000000),
        blurRadius: 12,
        offset: Offset(0, 2),
      ),
    ],
  ),
)
```

### 4. Modals

#### AddClient Modal
- **Full screen overlay:** Semi-transparent backdrop
- **Sheet:** Bottom-up animation, rounded top corners (24px)
- **Content:**
  - Name input (autocomplete from existing clients)
  - Service input (autocomplete from services)
  - Date/Time picker
  - Duration input
  - Price input
  - Phone input (optional)
  - Notes textarea (optional)
- **Buttons:** Cancel / Save

#### VoiceWidget (Pro only)
- **Recording UI:**
  - Waveform visualization
  - Timer: 5 seconds max
  - "Recording..." text
  - Cancel button
- **Processing:**
  - Spinner + "AI-nin təhlili..."
- **Result:**
  - Auto-fill AddClient form
  - Show extracted data with edit options

### 5. Avatars

#### Profile Photo
```dart
// 48×48px (header)
// 64×64px (settings)
ClipRRect(
  borderRadius: BorderRadius.circular(999),
  child: Image.network(url, fit: BoxFit.cover),
)
```

#### Initials Avatar
```dart
// When no photo
Container(
  width: 48,
  height: 48,
  decoration: BoxDecoration(
    color: Color(0xFFA78BFA), // Random from palette
    borderRadius: BorderRadius.circular(999),
  ),
  child: Text('AH', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
)
```

### 6. Badges

#### Pro Badge
```dart
Container(
  padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
  decoration: BoxDecoration(
    gradient: LinearGradient(
      colors: [Color(0xFFF59E0B), Color(0xFFF97316)],
    ),
    borderRadius: BorderRadius.circular(999),
    boxShadow: [
      BoxShadow(
        color: Color(0x73F97316),
        blurRadius: 8,
        offset: Offset(0, 2),
      ),
    ],
  ),
  child: Row(
    children: [
      Icon(Icons.star, size: 9, color: Colors.white),
      SizedBox(width: 2),
      Text('PRO', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w900, color: Colors.white)),
    ],
  ),
)
```

---

## 📊 Data Models

### User Profile
```dart
class UserProfile {
  String firstName;
  String lastName;
  String phone;           // +994551234567
  String? sector;         // Optional
  String? workStart;      // HH:mm, optional
  String? workEnd;        // HH:mm, optional
  String? avatar;         // URL or local path
}
```

### Appointment
```dart
class Appointment {
  int id;
  String clientName;
  String service;
  DateTime startTime;
  DateTime endTime;
  String duration;        // "1s 30d" (1 saat 30 dəqiqə)
  double price;           // in Manat (₼)
  String status;          // 'upcoming' | 'completed'
  String? phone;
  String? avatar;
  String? initials;       // If no avatar
  Color? color;           // For initials background
}
```

### Service
```dart
class Service {
  int id;
  String name;            // "Manikür", "Saç boyama"
  String? nameRu;
  String? nameEn;
  double defaultPrice;
  int defaultDuration;    // in minutes
}
```

### Finance Record
```dart
class FinanceRecord {
  int id;
  DateTime date;
  double amount;
  String service;
  String? clientName;
  String category;        // Auto-categorized
}
```

---

## 🔄 User Flows

### Flow 1: First-time Registration
```
Splash (3s)
  → Registration Step 1 (Phone)
  → Registration Step 2 (OTP)
  → Registration Step 3 (Password)
  → Registration Step 4 (Sector - skippable)
  → Welcome Screen (3s confetti)
  → Home Screen
```

### Flow 2: Returning User Login
```
Splash (3s)
  → Login Step 1 (Phone)
  → Login Step 2 (Password)
  → Welcome Screen (1.5s)
  → Home Screen
```

### Flow 3: Add Appointment (Free)
```
Home Screen
  → Tap FAB
  → AddClient Modal
  → Fill form manually
  → Save
  → Calendar auto-updates
```

### Flow 4: Add Appointment (Pro - Voice)
```
Home Screen
  → Long-press FAB (2s)
  → VoiceWidget opens
  → Record 5s audio
  → AI processing (2s)
  → AddClient Modal pre-filled
  → Edit/confirm
  → Save
```

### Flow 5: View Calendar
```
Home → Calendar Tab
  → Week view (default)
  → Tap day → See appointments
  → Tap appointment → Details
  → Call/SMS client (if Pro)
```

### Flow 6: Check Finance
```
Home → Finance Tab
  → See weekly revenue
  → Bar chart
  → Top services (blur if Free)
  → Tap "Pro-ya keç" → Upgrade modal
```

### Flow 7: Change Language
```
Home → Settings Tab
  → Tap "Dil / Язык / Language"
  → Modal with 3 options
  → Select 🇷🇺 Русский
  → Save
  → Entire app re-renders in Russian
```

---

## 🌍 Localization

### Supported Languages
- **Azerbaijani (az)** — Primary, default
- **Russian (ru)** — Secondary
- **English (en)** — Tertiary

### Translation Files Structure
```dart
// lib/l10n/intl_az.arb
{
  "currency": "₼",
  "welcome_back": "Xoş gəldiniz,",
  "master_name": "Əli M.",
  "today": "Bu gün",
  "finance": "Maliyyə",
  "clients": "Müştərilər",
  "upcoming": "Gözləyən qeydlər",
  // ... 150+ strings
}

// lib/l10n/intl_ru.arb
{
  "currency": "₼",
  "welcome_back": "Добро пожаловать,",
  // ...
}

// lib/l10n/intl_en.arb
{
  "currency": "₼",
  "welcome_back": "Welcome back,",
  // ...
}
```

### Phone Formatting
```dart
// Azerbaijan format: +994 XX XXX-XX-XX
String formatPhoneAZ(String raw) {
  // Remove all non-digits
  final digits = raw.replaceAll(RegExp(r'\D'), '');
  
  if (digits.length < 3) return '+994 $digits';
  if (digits.length < 6) return '+994 ${digits.substring(0, 2)} ${digits.substring(2)}';
  if (digits.length < 8) return '+994 ${digits.substring(0, 2)} ${digits.substring(2, 5)}-${digits.substring(5)}';
  
  return '+994 ${digits.substring(0, 2)} ${digits.substring(2, 5)}-${digits.substring(5, 7)}-${digits.substring(7, 9)}';
}
```

### Date Formatting
```dart
// Azerbaijani months (genitive case)
const azMonths = [
  'yanvar', 'fevral', 'mart', 'aprel', 'may', 'iyun',
  'iyul', 'avqust', 'sentyabr', 'oktyabr', 'noyabr', 'dekabr'
];

// Example: "23 aprel" (no year if current year)
String formatDate(DateTime date, String lang) {
  if (lang == 'az') {
    return '${date.day} ${azMonths[date.month - 1]}';
  }
  // ... RU/EN formats
}
```

### Time-based Greetings
```dart
String getGreeting(String lang) {
  final hour = DateTime.now().hour;
  
  if (lang == 'az') {
    if (hour < 12) return 'Sabahınız xeyir,';
    if (hour < 17) return 'Günortanız xeyir,';
    return 'Axşamınız xeyir,';
  }
  
  if (lang == 'ru') {
    if (hour < 12) return 'Доброе утро,';
    if (hour < 17) return 'Добрый день,';
    return 'Добрый вечер,';
  }
  
  // EN
  if (hour < 12) return 'Good morning,';
  if (hour < 17) return 'Good afternoon,';
  return 'Good evening,';
}
```

---

## 🌟 Pro Plan Features

### Free Plan
- ✅ Basic appointment management
- ✅ Calendar view (week/month)
- ✅ Manual client entry
- ✅ Weekly finance stats
- ❌ Voice input
- ❌ SMS/Call shortcuts
- ❌ Service analytics
- ❌ Export reports

### Pro Plan (15 AZN/month or 100 AZN/year)
- ✅ All Free features
- ✅ **Voice input** — 5s recording → AI auto-fill
- ✅ **Quick actions** — Call/SMS buttons on client cards
- ✅ **Service analytics** — Top services, revenue breakdown
- ✅ **Export** — PDF/Excel reports
- ✅ **Priority support**
- ✅ **Pro badge** — Amber gradient badge

### Visual Differences

#### FAB Button
- **Free:** Blue gradient, Plus icon
- **Pro:** Amber gradient, Mic icon, pulsing ring animation

#### Client Cards
- **Free:** MoreVertical menu (3 dots)
- **Pro:** Phone + SMS icon buttons

#### Finance Tab
- **Free:** Top services section blurred + "Pro-ya keç" button
- **Pro:** Full analytics visible

#### Header Badge
- **Free:** No badge
- **Pro:** Amber "PRO" badge next to name

---

## 🎬 Animations

### 1. Splash Screen
```dart
// Logo fade + scale
AnimationController(duration: Duration(milliseconds: 1500))
  ..forward();

opacity: Tween<double>(begin: 0, end: 1),
scale: Tween<double>(begin: 0.9, end: 1.0),
```

### 2. Auth Flow Transitions
```dart
// Slide left/right based on direction
PageRouteBuilder(
  transitionDuration: Duration(milliseconds: 260),
  pageBuilder: (context, animation, secondaryAnimation) => nextStep,
  transitionsBuilder: (context, animation, secondaryAnimation, child) {
    final offset = direction == 'forward'
      ? Tween<Offset>(begin: Offset(0.15, 0), end: Offset.zero)
      : Tween<Offset>(begin: Offset(-0.15, 0), end: Offset.zero);
    
    return SlideTransition(
      position: animation.drive(offset.chain(CurveTween(curve: Curves.easeOut))),
      child: FadeTransition(opacity: animation, child: child),
    );
  },
)
```

### 3. Confetti (Registration Success)
```dart
// 18 particles, radial explosion from center
// Each particle:
// - Random X/Y offset from center
// - Random rotation (0-360°)
// - Random size (7-12px)
// - Random color (blue, green, pink, yellow, purple)
// - Random delay (0-200ms)
// - Animation: scale 0→1, translateY -200→0, rotate 0→360°, opacity 0→1→0
// - Duration: 1.8s
// - Cubic bezier easing
```

### 4. Tab Transitions
```dart
// Slide animation when switching bottom nav tabs
// - Left swipe: slide from right
// - Right swipe: slide from left
// - Duration: 260ms
// - Curve: cubic-bezier(0.25, 0.46, 0.45, 0.94)
```

### 5. Pro FAB Pulse
```dart
// Single ring pulsing animation (only for Pro)
AnimationController(
  duration: Duration(milliseconds: 3200),
  repeat: true,
)

scale: Tween<double>(begin: 1.0, end: 1.6),
opacity: Tween<double>(begin: 0.45, end: 0),
// Ease-out curve
```

### 6. Modal Sheets
```dart
// Bottom sheet slide-up
showModalBottomSheet(
  transitionAnimationController: AnimationController(
    duration: Duration(milliseconds: 300),
    curve: Curves.easeOutCubic,
  ),
)
```

---

## 🔧 Implementation Notes

### Critical Features for MVP

1. **Offline-friendly:**
   - Cache appointments, clients, services, and finance summaries in Hive
   - Backend remains the source of truth
   - Queue/retry writes where practical for unstable mobile networks

2. **Performance:**
   - List virtualization for calendar (1000+ appointments)
   - Image caching for avatars
   - Lazy loading for finance charts

3. **Accessibility:**
   - Min touch target: 44×44px (iOS HIG)
   - Color contrast ratio ≥ 4.5:1
   - Screen reader support

4. **Error Handling:**
   - Network errors (if/when backend added)
   - Form validation with clear messages
   - Graceful degradation for missing data

5. **Testing:**
   - Unit tests for date/phone formatters
   - Widget tests for all components
   - Integration tests for user flows

---

## 📦 Flutter Packages Needed

```yaml
dependencies:
  flutter:
    sdk: flutter
  
  # State Management
  flutter_riverpod: ^2.5.0
  
  # Local Storage
  hive: ^2.2.3
  hive_flutter: ^1.1.0
  flutter_secure_storage: ^9.0.0

  # Networking
  dio: ^5.4.0
  freezed_annotation: ^2.4.0
  json_annotation: ^4.9.0
  go_router: ^14.0.0
  
  # UI/UX
  lucide_icons_flutter: ^1.0.0
  intl: ^0.19.0              # Date/number formatting
  flutter_localizations:
    sdk: flutter
  
  # Utilities
  url_launcher: ^6.2.0       # For tel:/sms: links
  permission_handler: ^11.0.0
  record: ^5.0.0
  firebase_messaging: ^14.0.0
```

---

## 🎯 Next Steps for Flutter Developer

1. **Set up project:**
   ```bash
   cd apps/mobile
   flutter pub get
   ```

2. **Create folder structure:**
   ```
   lib/
   ├── main.dart
   ├── app.dart
   ├── core/
   │   ├── network/
   │   ├── router/
   │   ├── storage/
   │   └── theme/
   ├── features/
   │   ├── auth/
   │   ├── home/
   │   ├── calendar/
   │   ├── finance/
   │   ├── clients/
   │   └── settings/
   ├── l10n/
   │   ├── intl_az.arb
   │   ├── intl_ru.arb
   │   └── intl_en.arb
   ```

3. **Implement in order:**
   - [ ] Theme system (colors, typography)
   - [ ] Riverpod setup + localization
   - [ ] Splash screen
   - [ ] Auth flow (registration + login)
   - [ ] Bottom navigation shell
   - [ ] Home screen
   - [ ] Calendar screen
   - [ ] Finance screen
   - [ ] Settings screen
   - [ ] AddClient modal
   - [ ] Pro feature gates (voice, analytics, reminders)

4. **Test on devices:**
   - iOS (iPhone 12+)
   - Android (Pixel 6+)
   - Different screen sizes
   - Dark/light themes
   - All 3 languages

---

## 📞 Support & Questions

If something conflicts with the PRD or OpenAPI contract, open a spec issue before implementing.

---

**Last updated:** May 7, 2026  
**Version:** 1.0  
**Author:** Sheasy Team
