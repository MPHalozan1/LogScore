//**************************************************************************
// Centralized configuration for the LogScore Web presentation site.       *
// All external release URLs, repository links, and author contact details *
// live here so they can be updated in a single place before publishing.   *
//**************************************************************************

class AppConfig {
  AppConfig._();

  // Application identity and current release label
  static const String appName = 'LogScore';
  static const String appVersion = 'v1.2';

  //************************************************************************
  // Placeholder download URLs pointing to the upcoming Releases-only      *
  // GitHub repository. Replace with final tag/asset URLs once published.  *
  //************************************************************************
  static const String releasesRepoUrl =
      'https://github.com/MPHalozan1/LogScore-Releases/releases/latest';
  static const String androidApkDownloadUrl =
      'https://github.com/MPHalozan1/LogScore-Releases/releases/latest/download/zgs-sodnik.apk';
  static const String desktopWindowsDownloadUrl =
      'https://github.com/MPHalozan1/LogScore-Releases/releases/latest/download/sk-evidenca-windows-x64.zip';
  static const String desktopLinuxDownloadUrl =
      'https://github.com/MPHalozan1/LogScore-Releases/releases/latest/download/sk-evidenca-linux-x64.tar.gz';

  // Author, source repository, and contact metadata
  static const String authorName = 'Miha Plajnšek';
  static const String githubHandle = 'MPHalozan1';
  static const String githubUrl = 'https://github.com/MPHalozan1';
  static const String sourceRepoUrl = 'https://github.com/MPHalozan1/LogScore';
  static const String contactEmail = 'miha.plajnsek7a@gmail.com';
}
