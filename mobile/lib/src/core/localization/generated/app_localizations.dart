import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_bn.dart';
import 'app_localizations_en.dart';
import 'app_localizations_es.dart';
import 'app_localizations_hi.dart';
import 'app_localizations_kn.dart';
import 'app_localizations_mr.dart';
import 'app_localizations_ta.dart';
import 'app_localizations_te.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'generated/app_localizations.dart';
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

  static AppLocalizations? of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations);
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
    Locale('bn'),
    Locale('en'),
    Locale('es'),
    Locale('hi'),
    Locale('kn'),
    Locale('mr'),
    Locale('ta'),
    Locale('te')
  ];

  /// App branding name
  ///
  /// In en, this message translates to:
  /// **'SnakeCare'**
  String get appName;

  /// App tagline
  ///
  /// In en, this message translates to:
  /// **'Emergency Snakebite Decision Support'**
  String get appTagline;

  /// Portal badge label
  ///
  /// In en, this message translates to:
  /// **'Verified Clinical Portal'**
  String get verifiedPortal;

  /// Role selector title
  ///
  /// In en, this message translates to:
  /// **'Who is using SnakeCare?'**
  String get whoIsUsingSnakeCare;

  /// Role selector subtitle
  ///
  /// In en, this message translates to:
  /// **'Sign in to access mission-critical tools tailored to your operational responsibilities.'**
  String get roleSelectorSubtitle;

  /// Role label for patient
  ///
  /// In en, this message translates to:
  /// **'Patient / Bystander'**
  String get patientBystander;

  /// Role subtitle for patient
  ///
  /// In en, this message translates to:
  /// **'Immediate Help & SOS'**
  String get patientSubtitle;

  /// Role description for patient
  ///
  /// In en, this message translates to:
  /// **'Urgent emergency assistance, 1-tap SOS broadcast, step-by-step bite first aid, and locating antivenom-equipped hospitals.'**
  String get patientDesc;

  /// Role label for ambulance driver
  ///
  /// In en, this message translates to:
  /// **'Ambulance Driver / EMS'**
  String get ambulanceDriver;

  /// Role subtitle for ambulance driver
  ///
  /// In en, this message translates to:
  /// **'Emergency Dispatch & Nav'**
  String get ambulanceSubtitle;

  /// Role description for ambulance driver
  ///
  /// In en, this message translates to:
  /// **'Active dispatch alerts, QR patient scanning, real-time GPS tracking, bed availability routing, and patient pre-arrival vitals handoff.'**
  String get ambulanceDesc;

  /// Role label for hospital staff
  ///
  /// In en, this message translates to:
  /// **'Hospital Authority / Staff'**
  String get hospitalStaff;

  /// Role subtitle for hospital staff
  ///
  /// In en, this message translates to:
  /// **'ASV Stock & Triage Intake'**
  String get hospitalStaffSubtitle;

  /// Role description for hospital staff
  ///
  /// In en, this message translates to:
  /// **'Antivenom inventory logging, batch expiry tracking, emergency bed status, pre-arrival patient notifications, and admission intake triage.'**
  String get hospitalStaffDesc;

  /// Role label for doctor
  ///
  /// In en, this message translates to:
  /// **'Attending Doctor / Toxicologist'**
  String get doctorToxicologist;

  /// Role subtitle for doctor
  ///
  /// In en, this message translates to:
  /// **'Clinical & Patient Records'**
  String get doctorSubtitle;

  /// Role description for doctor
  ///
  /// In en, this message translates to:
  /// **'20WBCT clotting timer, ASV dosage calculator, neurotoxic/hemotoxic protocol trees, reaction management, and tele-toxicology consultation.'**
  String get doctorDesc;

  /// Role label for health admin
  ///
  /// In en, this message translates to:
  /// **'Regional Health Official'**
  String get governmentAdmin;

  /// Role subtitle for health admin
  ///
  /// In en, this message translates to:
  /// **'Surveillance & Supply Chain'**
  String get governmentSubtitle;

  /// Role description for health admin
  ///
  /// In en, this message translates to:
  /// **'District-wide snakebite heatmaps, antivenom supply redistribution, cold chain monitoring, high-risk cluster warnings, and mortality auditing.'**
  String get governmentDesc;

  /// Sign in button text
  ///
  /// In en, this message translates to:
  /// **'Sign in to SnakeCare'**
  String get signIn;

  /// Sign out tooltip
  ///
  /// In en, this message translates to:
  /// **'Sign Out'**
  String get signOut;

  /// Button to submit sign in
  ///
  /// In en, this message translates to:
  /// **'Sign in securely'**
  String get signInSecurely;

  /// Create account button
  ///
  /// In en, this message translates to:
  /// **'Create patient account'**
  String get createAccount;

  /// Toggle to sign in
  ///
  /// In en, this message translates to:
  /// **'Already registered? Sign in'**
  String get alreadyRegistered;

  /// Toggle to register
  ///
  /// In en, this message translates to:
  /// **'New patient? Create an account'**
  String get newPatient;

  /// Google auth button
  ///
  /// In en, this message translates to:
  /// **'Continue with Google'**
  String get continueWithGoogle;

  /// Phone auth button
  ///
  /// In en, this message translates to:
  /// **'Continue with phone'**
  String get continueWithPhone;

  /// Email field label
  ///
  /// In en, this message translates to:
  /// **'Email address'**
  String get emailAddress;

  /// Password field label
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get password;

  /// Emergency prompt text
  ///
  /// In en, this message translates to:
  /// **'Experiencing an immediate bite emergency right now?'**
  String get emergencyPrompt;

  /// Emergency 112 dial text
  ///
  /// In en, this message translates to:
  /// **'Dial 112 directly'**
  String get dial112;

  /// Emergency call button label
  ///
  /// In en, this message translates to:
  /// **'Call 112 Emergency'**
  String get emergencyCall112;

  /// Prepare call script button
  ///
  /// In en, this message translates to:
  /// **'Prepare 112 Call Script'**
  String get prepare112Call;

  /// Guardian SOS button
  ///
  /// In en, this message translates to:
  /// **'Guardian 1-Tap SOS'**
  String get guardianSosMode;

  /// Reassurance slogan
  ///
  /// In en, this message translates to:
  /// **'Stay Calm • Immobilize • Call 112'**
  String get stayCalm;

  /// Voice audio reassurance text
  ///
  /// In en, this message translates to:
  /// **'Stay calm. Keep the bitten limb completely still and below heart level. Medical assistance is ready.'**
  String get reassuranceVoice;

  /// Voice guidance button
  ///
  /// In en, this message translates to:
  /// **'Voice Assistance & Language'**
  String get voiceGuidance;

  /// Play voice reassurance button
  ///
  /// In en, this message translates to:
  /// **'Play Voice Guidance'**
  String get playVoiceGuidance;

  /// Select language modal title
  ///
  /// In en, this message translates to:
  /// **'Select Language'**
  String get selectLanguage;

  /// Change language label
  ///
  /// In en, this message translates to:
  /// **'Change Language'**
  String get changeLanguage;

  /// Elapsed time since bite
  ///
  /// In en, this message translates to:
  /// **'Bite Clock'**
  String get biteClock;

  /// First aid guide card title
  ///
  /// In en, this message translates to:
  /// **'Offline First Aid Guide'**
  String get offlineFirstAid;

  /// First aid subtitle
  ///
  /// In en, this message translates to:
  /// **'Essential DOs & DONTs for Snakebite'**
  String get firstAidDosDonts;

  /// DOs section header
  ///
  /// In en, this message translates to:
  /// **'WHAT TO DO IMMEDIATELY (DOs)'**
  String get dosTitle;

  /// DONTs section header
  ///
  /// In en, this message translates to:
  /// **'WHAT NEVER TO DO (DONTs)'**
  String get dontsTitle;

  /// Nearby hospitals label
  ///
  /// In en, this message translates to:
  /// **'Nearby ASV Hospitals'**
  String get nearbyHospitals;

  /// Medical passport navigation
  ///
  /// In en, this message translates to:
  /// **'Medical Passport & History'**
  String get medicalPassport;

  /// Ambulance booking action
  ///
  /// In en, this message translates to:
  /// **'Book ALS Ambulance'**
  String get bookAmbulance;

  /// Ambulance tracking action
  ///
  /// In en, this message translates to:
  /// **'Track Ambulance Live'**
  String get trackAmbulance;

  /// Triage assessment button
  ///
  /// In en, this message translates to:
  /// **'Emergency Triage Assessment'**
  String get triageAssessment;

  /// Medical reports button
  ///
  /// In en, this message translates to:
  /// **'Medical & Lab Reports'**
  String get medicalReports;

  /// Cancel action
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// Confirm action
  ///
  /// In en, this message translates to:
  /// **'Confirm'**
  String get confirm;

  /// Continue action
  ///
  /// In en, this message translates to:
  /// **'Continue'**
  String get continueText;

  /// Save action
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get save;

  /// Close action
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get close;

  /// Family Heritable Diseases section title
  ///
  /// In en, this message translates to:
  /// **'Family Heritable Diseases & Genetics'**
  String get familyHeritableDiseases;

  /// Heritable conditions subtitle
  ///
  /// In en, this message translates to:
  /// **'Inherited conditions & clinical genetic traits'**
  String get heritableDiseaseSubtitle;

  /// First aid video tutorial title
  ///
  /// In en, this message translates to:
  /// **'Emergency First Aid Video'**
  String get videoTutorial;

  /// YouTube video link button
  ///
  /// In en, this message translates to:
  /// **'Watch Full Video on YouTube'**
  String get watchOnYouTube;

  /// Offline video badge
  ///
  /// In en, this message translates to:
  /// **'100% Offline Video Ready'**
  String get offlineVideoReady;

  /// Video tutorial description
  ///
  /// In en, this message translates to:
  /// **'Step-by-step video demonstration of snakebite immobilization and first aid.'**
  String get videoGuideDescription;

  /// Emergency ready badge
  ///
  /// In en, this message translates to:
  /// **'Emergency Ready'**
  String get emergencyReady;

  /// Pre cleared protocol subtitle
  ///
  /// In en, this message translates to:
  /// **'Pre-cleared for antivenom triage protocols'**
  String get preClearedAntivenom;

  /// Blood group label
  ///
  /// In en, this message translates to:
  /// **'Blood Group'**
  String get bloodGroup;

  /// Allergies label
  ///
  /// In en, this message translates to:
  /// **'Allergies'**
  String get allergies;

  /// Medications label
  ///
  /// In en, this message translates to:
  /// **'Current Medications'**
  String get currentMedications;

  /// Conditions label
  ///
  /// In en, this message translates to:
  /// **'Medical Conditions'**
  String get medicalConditions;

  /// Emergency contact label
  ///
  /// In en, this message translates to:
  /// **'Emergency Contact'**
  String get emergencyContact;

  /// Insurance coverage header
  ///
  /// In en, this message translates to:
  /// **'Insurance & TPA Coverage'**
  String get insuranceCoverage;

  /// Clinical scan token title
  ///
  /// In en, this message translates to:
  /// **'Clinical Scan Token (QR)'**
  String get clinicalScanToken;

  /// WHO approved badge
  ///
  /// In en, this message translates to:
  /// **'WHO Protocol Approved'**
  String get whoApproved;

  /// First aid steps header
  ///
  /// In en, this message translates to:
  /// **'Clinical First Aid Steps'**
  String get firstAidSteps;

  /// Edit passport modal title
  ///
  /// In en, this message translates to:
  /// **'Edit Medical Passport'**
  String get editPassport;

  /// Save passport button
  ///
  /// In en, this message translates to:
  /// **'Save Passport'**
  String get savePassport;

  /// Helper text in the language selector.
  ///
  /// In en, this message translates to:
  /// **'Choose your preferred language for text and voice guidance'**
  String get choosePreferredLanguage;

  /// Patient dashboard emergency reassurance headline.
  ///
  /// In en, this message translates to:
  /// **'Snakebite? Stay Calm.'**
  String get biteEmergencyHeadline;

  /// Patient dashboard emergency reassurance instructions.
  ///
  /// In en, this message translates to:
  /// **'Keep still and breathe slowly. Medical help and guided assistance are ready.'**
  String get biteEmergencyAdvice;

  /// Elapsed time since the snakebite.
  ///
  /// In en, this message translates to:
  /// **'Time since bite'**
  String get biteElapsedClock;

  /// Short label on the emergency call button.
  ///
  /// In en, this message translates to:
  /// **'Call 112'**
  String get call112Short;

  /// Emergency service label under the 112 call button.
  ///
  /// In en, this message translates to:
  /// **'National Emergency Dispatch'**
  String get emergencyDispatch;

  /// Shown when browser or device speech output cannot start.
  ///
  /// In en, this message translates to:
  /// **'No matching voice is available for this language. Install one in your device or browser speech settings, then try again.'**
  String get voicePlaybackUnavailable;

  /// Patient dashboard label: homeTab
  ///
  /// In en, this message translates to:
  /// **'Home'**
  String get homeTab;

  /// Patient dashboard label: triageTab
  ///
  /// In en, this message translates to:
  /// **'Triage'**
  String get triageTab;

  /// Patient dashboard label: firstAidTab
  ///
  /// In en, this message translates to:
  /// **'First Aid'**
  String get firstAidTab;

  /// Patient dashboard label: hospitalsTab
  ///
  /// In en, this message translates to:
  /// **'Hospitals'**
  String get hospitalsTab;

  /// Patient dashboard label: snakesInRegion
  ///
  /// In en, this message translates to:
  /// **'Snakes in your region'**
  String get snakesInRegion;

  /// Patient dashboard label: offlineAdvisoryShortlist
  ///
  /// In en, this message translates to:
  /// **'Offline advisory shortlist'**
  String get offlineAdvisoryShortlist;

  /// Patient dashboard label: advisoryPhotoIdentification
  ///
  /// In en, this message translates to:
  /// **'Advisory photo identification'**
  String get advisoryPhotoIdentification;

  /// Patient dashboard label: stopVoiceGuidance
  ///
  /// In en, this message translates to:
  /// **'Stop voice'**
  String get stopVoiceGuidance;

  /// Patient dashboard label: drowsyUnconsciousTitle
  ///
  /// In en, this message translates to:
  /// **'Feeling drowsy or unconscious?'**
  String get drowsyUnconsciousTitle;

  /// Patient dashboard label: autoVoiceGpsDescription
  ///
  /// In en, this message translates to:
  /// **'Reads your location and symptoms aloud'**
  String get autoVoiceGpsDescription;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) => <String>[
        'bn',
        'en',
        'es',
        'hi',
        'kn',
        'mr',
        'ta',
        'te'
      ].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'bn':
      return AppLocalizationsBn();
    case 'en':
      return AppLocalizationsEn();
    case 'es':
      return AppLocalizationsEs();
    case 'hi':
      return AppLocalizationsHi();
    case 'kn':
      return AppLocalizationsKn();
    case 'mr':
      return AppLocalizationsMr();
    case 'ta':
      return AppLocalizationsTa();
    case 'te':
      return AppLocalizationsTe();
  }

  throw FlutterError(
      'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
      'an issue with the localizations generation tool. Please file an issue '
      'on GitHub with a reproducible sample app and the gen-l10n configuration '
      'that was used.');
}
