import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_ar.dart';
import 'app_localizations_en.dart';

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
    Locale('ar'),
    Locale('en')
  ];

  /// The title of the application
  ///
  /// In en, this message translates to:
  /// **'Shadow Studio'**
  String get appTitle;

  /// Action to create a new project
  ///
  /// In en, this message translates to:
  /// **'New Project'**
  String get newProject;

  /// Action to open an existing project
  ///
  /// In en, this message translates to:
  /// **'Open Project'**
  String get openProject;

  /// Action to save the current project
  ///
  /// In en, this message translates to:
  /// **'Save Project'**
  String get saveProject;

  /// Action to save the current project to a new file
  ///
  /// In en, this message translates to:
  /// **'Save Project As…'**
  String get saveProjectAs;

  /// Action to open the video export dialog
  ///
  /// In en, this message translates to:
  /// **'Export Video'**
  String get exportVideo;

  /// Generic export button
  ///
  /// In en, this message translates to:
  /// **'Export'**
  String get export;

  /// Generic cancel button
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// Generic apply button
  ///
  /// In en, this message translates to:
  /// **'Apply'**
  String get apply;

  /// Generic OK button
  ///
  /// In en, this message translates to:
  /// **'OK'**
  String get ok;

  /// Undo the last action
  ///
  /// In en, this message translates to:
  /// **'Undo'**
  String get undo;

  /// Redo the undone action
  ///
  /// In en, this message translates to:
  /// **'Redo'**
  String get redo;

  /// Timeline panel label
  ///
  /// In en, this message translates to:
  /// **'Timeline'**
  String get timeline;

  /// Inspector panel label
  ///
  /// In en, this message translates to:
  /// **'Inspector'**
  String get inspector;

  /// Media bin panel label
  ///
  /// In en, this message translates to:
  /// **'Media Bin'**
  String get mediaBin;

  /// AI Studio title
  ///
  /// In en, this message translates to:
  /// **'AI Studio'**
  String get aiStudio;

  /// AI Co-Editor title
  ///
  /// In en, this message translates to:
  /// **'AI Co-Editor'**
  String get aiCoEditor;

  /// Action to run an AI task
  ///
  /// In en, this message translates to:
  /// **'Run Task'**
  String get runTask;

  /// Action to stop a running AI task
  ///
  /// In en, this message translates to:
  /// **'Stop'**
  String get stopTask;

  /// Task input label
  ///
  /// In en, this message translates to:
  /// **'TASK'**
  String get task;

  /// Settings button label
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settings;

  /// AI Provider label
  ///
  /// In en, this message translates to:
  /// **'Provider'**
  String get provider;

  /// AI Model label
  ///
  /// In en, this message translates to:
  /// **'Model'**
  String get model;

  /// API Key label
  ///
  /// In en, this message translates to:
  /// **'API Key'**
  String get apiKey;

  /// Test connection button label
  ///
  /// In en, this message translates to:
  /// **'Test Connection'**
  String get testConnection;

  /// In-flight connection test status
  ///
  /// In en, this message translates to:
  /// **'Testing connection…'**
  String get testingConnection;

  /// Button to grant egress consent
  ///
  /// In en, this message translates to:
  /// **'Grant Consent'**
  String get grantConsent;

  /// Header for actions needing user approval
  ///
  /// In en, this message translates to:
  /// **'Pending Approval'**
  String get pendingApproval;

  /// Approve action button
  ///
  /// In en, this message translates to:
  /// **'Approve'**
  String get approve;

  /// Reject action button
  ///
  /// In en, this message translates to:
  /// **'Reject'**
  String get reject;

  /// Preview panel label
  ///
  /// In en, this message translates to:
  /// **'Preview'**
  String get preview;

  /// Play action
  ///
  /// In en, this message translates to:
  /// **'Play'**
  String get play;

  /// Pause action
  ///
  /// In en, this message translates to:
  /// **'Pause'**
  String get pause;

  /// Studio tab for templates and motion
  ///
  /// In en, this message translates to:
  /// **'Montage & Motion Studio'**
  String get montageStudio;

  /// Templates subtab
  ///
  /// In en, this message translates to:
  /// **'Templates'**
  String get templatesTab;

  /// Motion graphics subtab
  ///
  /// In en, this message translates to:
  /// **'Motion Graphics'**
  String get motionTab;

  /// Montage suite subtab
  ///
  /// In en, this message translates to:
  /// **'Montage Science'**
  String get montageSuiteTab;

  /// AI audit subtab
  ///
  /// In en, this message translates to:
  /// **'AI Rhythm Audit'**
  String get auditTab;

  /// Auto-cut silence feature
  ///
  /// In en, this message translates to:
  /// **'Auto-Cut Silence'**
  String get autoCutSilence;

  /// Audio ducking feature
  ///
  /// In en, this message translates to:
  /// **'Audio Ducking'**
  String get audioDucking;

  /// Color grading presets
  ///
  /// In en, this message translates to:
  /// **'Cinematic Color Grade'**
  String get colorGrading;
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
      <String>['ar', 'en'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'ar':
      return AppLocalizationsAr();
    case 'en':
      return AppLocalizationsEn();
  }

  throw FlutterError(
      'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
      'an issue with the localizations generation tool. Please file an issue '
      'on GitHub with a reproducible sample app and the gen-l10n configuration '
      'that was used.');
}
