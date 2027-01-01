{ url.url_constants - ported from url/url_constants.h, Chromium
  150.0.7871.323. Copyright 2013 The Chromium Authors; Pascal version
  copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  What is different here: there are no second ones in UTF-16, because a
  constant of Pascal's is both. }
unit url.url_constants;

{$mode delphi}{$H+}

interface

const
  kAboutBlankURL = 'about:blank';
  kAboutSrcdocURL = 'about:srcdoc';

  kAboutBlankPath = 'blank';
  kAboutSrcdocPath = 'srcdoc';

  kAboutScheme = 'about';
  kAndroidScheme = 'android';
  kBlobScheme = 'blob';
  { a file in a guest of ChromeOS's }
  kChromeosSteamScheme = 'chromeos-steam';
  { the contents of Android's storage }
  kContentScheme = 'content';
  { a part of an MHTML file }
  kContentIDScheme = 'cid';
  kDataScheme = 'data';
  kDrivefsScheme = 'drivefs';
  kFileScheme = 'file';
  kFileSystemScheme = 'filesystem';
  kFtpScheme = 'ftp';
  kHttpScheme = 'http';
  kHttpsScheme = 'https';
  kJavaScriptScheme = 'javascript';
  kMailToScheme = 'mailto';
  kMaterializedViewScheme = 'materialized-view';
  kSteamScheme = 'steam';
  kTelScheme = 'tel';
  { a name without a place, like urn:isbn:0451450523 }
  kUrnScheme = 'urn';
  { a page inside of a web bundle }
  kUuidInPackageScheme = 'uuid-in-package';
  { shows the source of the address behind it }
  kViewSourceScheme = 'view-source';
  kWebcalScheme = 'webcal';
  kWsScheme = 'ws';
  kWssScheme = 'wss';

  kStandardSchemeSeparator = '://';

  { longer ones are not sent from one process to another }
  kMaxURLChars = 2 * 1024 * 1024;

implementation

end.
