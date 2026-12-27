{ the part of url.url_canon's interface that is there for both kinds of
  character. TView, CHAR and TText say which; TCanon and TRepl are the types
  that this declares. }
{$ifdef TYPES}
  { A text that grows while it is written. Not to be copied }
  TCanon = record
  private
    FBuffer: array of CHAR;
    FLen: SizeInt;
    procedure Grow(MinAdditional: SizeInt);
  public
    class operator Initialize(var A: TCanon);
    property Length: SizeInt read FLen;
    function Capacity: SizeInt;
    function At(I: SizeInt): CHAR; inline;
    { until it is written to the next time }
    function View: TView;
    function ToString: TText;
    { shorter, or longer when that much has been written behind the end }
    procedure SetLength(NewLen: SizeInt);
    procedure PushBack(Ch: CHAR); inline;
    procedure Append(const Str: TView);
    procedure Insert(Pos: SizeInt; const Str: TView);
    procedure ReserveSizeIfNeeded(EstimatedSize: SizeInt);
  end;

  { What to put into the place of parts of an address. A part whose source has
    no Data stays as it is; one with a source, but without a component, is
    taken away. The texts must stay for as long as this does }
  TRepl = record
    { the texts, each of which may be another one }
    Sources: record
      Scheme, Username, Password, Host, Port, Path, Query, Ref: TView;
    end;
    { and where in its text each part is }
    Components: TParsed;
    class operator Initialize(var A: TRepl);
    { all parts of an address }
    constructor Create(const Spec: TView; const Parsed: TParsed);
    procedure SetScheme(const S: TView; const Comp: TComponent);
    procedure SetSchemeStr(const S: TView);
    { as if it had never been set }
    procedure SetSchemeUnchanged;
    function MaybeScheme: TView;
    function IsSchemeOverridden: Boolean;
    procedure SetUsername(const S: TView; const Comp: TComponent);
    procedure SetUsernameStr(const S: TView);
    procedure ClearUsername;
    function MaybeUsername: TView;
    function IsUsernameOverridden: Boolean;
    procedure SetPassword(const S: TView; const Comp: TComponent);
    procedure SetPasswordStr(const S: TView);
    procedure ClearPassword;
    function MaybePassword: TView;
    function IsPasswordOverridden: Boolean;
    procedure SetHost(const S: TView; const Comp: TComponent);
    procedure SetHostStr(const S: TView);
    procedure ClearHost;
    function MaybeHost: TView;
    function IsHostOverridden: Boolean;
    procedure SetPort(const S: TView; const Comp: TComponent);
    procedure SetPortStr(const S: TView);
    procedure ClearPort;
    function MaybePort: TView;
    function IsPortOverridden: Boolean;
    procedure SetPath(const S: TView; const Comp: TComponent);
    procedure SetPathStr(const S: TView);
    procedure ClearPath;
    function MaybePath: TView;
    function IsPathOverridden: Boolean;
    procedure SetQuery(const S: TView; const Comp: TComponent);
    procedure SetQueryStr(const S: TView);
    procedure ClearQuery;
    function MaybeQuery: TView;
    function IsQueryOverridden: Boolean;
    procedure SetRef(const S: TView; const Comp: TComponent);
    procedure SetRefStr(const S: TView);
    procedure ClearRef;
    function MaybeRef: TView;
    function IsRefOverridden: Boolean;
    { the source of the host up to its end }
    function SpecUntilHostOrEmpty: TView;
  end;
{$else}
{ Without line feeds, carriage returns and tabs, of which there may be any in
  an address. Input itself when there are none, or else Buffer. }
function RemoveUrlWhitespace(const Input: TView; var Buffer: TCanon; var PotentiallyDanglingMarkup: Boolean): TView; overload;

{ ---- the parts ----
  Each writes its part in the one form that is the same for all addresses that
  mean the same, with the delimiter that belongs to it, and says where it is.
  They always write something, and return False when it was not right. NoView
  is a part that is not there. }

{ with the colon }
function CanonicalizeScheme(const Input: TView; var Output: TCanonOutput; out OutScheme: TComponent): Boolean; overload;
{ user:password@ }
function CanonicalizeUserInfo(const Username, Password: TView; var Output: TCanonOutput;
  out OutUsername, OutPassword: TComponent): Boolean; overload;
{ The first is the same as the one for special addresses }
function CanonicalizeHost(const Spec: TView; const Host: TComponent; var Output: TCanonOutput; out OutHost: TComponent): Boolean; overload;
function CanonicalizeSpecialHost(const Spec: TView; const Host: TComponent; var Output: TCanonOutput; out OutHost: TComponent): Boolean; overload;
function CanonicalizeFileHost(const Spec: TView; const Host: TComponent; var Output: TCanonOutput; out OutHost: TComponent): Boolean; overload;
function CanonicalizeNonSpecialHost(const Spec: TView; const Host: TComponent; var Output: TCanonOutput; out OutHost: TComponent): Boolean; overload;
{ the same, and whether it is a number }
procedure CanonicalizeHostVerbose(const Spec: TView; const Host: TComponent; var Output: TCanonOutput; var HostInfo: TCanonHostInfo); overload;
procedure CanonicalizeSpecialHostVerbose(const Spec: TView; const Host: TComponent; var Output: TCanonOutput; var HostInfo: TCanonHostInfo); overload;
procedure CanonicalizeFileHostVerbose(const Spec: TView; const Host: TComponent; var Output: TCanonOutput; var HostInfo: TCanonHostInfo); overload;
procedure CanonicalizeNonSpecialHostVerbose(const Spec: TView; const Host: TComponent; var Output: TCanonOutput; var HostInfo: TCanonHostInfo); overload;
{ a part of the name of a host: nothing in it is taken for a number }
function CanonicalizeHostSubstring(const Host: TView; var Output: TCanonOutput): Boolean; overload;
{ IPv4 or IPv6. Writes nothing if it is neither }
procedure CanonicalizeIPAddress(const Host: TView; var Output: TCanonOutput; var HostInfo: TCanonHostInfo); overload;
procedure CanonicalizeIPv6Address(const Host: TView; var Output: TCanonOutput; var HostInfo: TCanonHostInfo); overload;
{ :port, or nothing for the scheme's own }
function CanonicalizePort(const Port: TView; DefaultPortForScheme_: LongInt; var Output: TCanonOutput; out OutPort: TComponent): Boolean; overload;
{ with a slash in front; . and .. are followed }
function CanonicalizePath(const Path: TView; CanonMode: TCanonMode; var Output: TCanonOutput; out OutPath: TComponent): Boolean; overload;
function CanonicalizePath(const Path: TView; var Output: TCanonOutput; out OutPath: TComponent): Boolean; overload;
{ without one, if there is none }
function CanonicalizePartialPath(const Path: TView; var Output: TCanonOutput; out OutPath: TComponent): Boolean; overload;
{ on Windows, with the letter of a drive }
function FileCanonicalizePath(const Path: TView; var Output: TCanonOutput; out OutPath: TComponent): Boolean; overload;
{ Queries are sent in the character set of the page, which Converter has. nil
  is UTF-8 }
procedure CanonicalizeQuery(const Input: TView; Converter: TCharsetConverter; var Output: TCanonOutput; out OutQuery: TComponent); overload;
procedure CanonicalizeRef(const Input: TView; var Output: TCanonOutput; out OutRef: TComponent); overload;

{ ---- whole addresses ---- }

function CanonicalizeStandardUrl(const Spec: TView; const Parsed: TParsed; SchemeType: TSchemeType;
  QueryConverter: TCharsetConverter; var Output: TCanonOutput; var NewParsed: TParsed): Boolean; overload;
function CanonicalizeNonSpecialUrl(const Spec: TView; const Parsed: TParsed; QueryConverter: TCharsetConverter;
  var Output: TCanonOutput; var NewParsed: TParsed): Boolean; overload;
function CanonicalizeFileUrl(const Spec: TView; const Parsed: TParsed; QueryConverter: TCharsetConverter;
  var Output: TCanonOutput; var NewParsed: TParsed): Boolean; overload;
function CanonicalizeFileSystemUrl(const Spec: TView; const Parsed: TParsed; QueryConverter: TCharsetConverter;
  var Output: TCanonOutput; var NewParsed: TParsed): Boolean; overload;
function CanonicalizePathUrl(const Spec: TView; const Parsed: TParsed; var Output: TCanonOutput; var NewParsed: TParsed): Boolean; overload;
procedure CanonicalizePathUrlPath(const Source: TView; var Output: TCanonOutput; out NewComponent: TComponent); overload;
function CanonicalizeMailtoUrl(const Spec: TView; const Parsed: TParsed; var Output: TCanonOutput; var NewParsed: TParsed): Boolean; overload;

{ the same with some parts replaced. Base must be canonical }
function ReplaceStandardUrl(const Base: TStringView; const BaseParsed: TParsed; const Replacements: TRepl; SchemeType: TSchemeType;
  QueryConverter: TCharsetConverter; var Output: TCanonOutput; var NewParsed: TParsed): Boolean; overload;
function ReplaceNonSpecialUrl(const Base: TStringView; const BaseParsed: TParsed; const Replacements: TRepl;
  QueryConverter: TCharsetConverter; var Output: TCanonOutput; var NewParsed: TParsed): Boolean; overload;
function ReplaceFileSystemUrl(const Base: TStringView; const BaseParsed: TParsed; const Replacements: TRepl;
  QueryConverter: TCharsetConverter; var Output: TCanonOutput; var NewParsed: TParsed): Boolean; overload;
function ReplaceFileUrl(const Base: TStringView; const BaseParsed: TParsed; const Replacements: TRepl;
  QueryConverter: TCharsetConverter; var Output: TCanonOutput; var NewParsed: TParsed): Boolean; overload;
function ReplacePathUrl(const Base: TStringView; const BaseParsed: TParsed; const Replacements: TRepl;
  var Output: TCanonOutput; var NewParsed: TParsed): Boolean; overload;
function ReplaceMailtoUrl(const Base: TStringView; const BaseParsed: TParsed; const Replacements: TRepl;
  var Output: TCanonOutput; var NewParsed: TParsed): Boolean; overload;

{ ---- relative addresses ---- }

{ Is it one, seen from Base, and which part of Fragment counts? False when it
  is neither relative nor absolute. A base is hierarchical when its path can
  be gone up and down }
function IsRelativeUrl(const Base: TStringView; const BaseParsed: TParsed; const Fragment: TView;
  IsBaseHierarchical: Boolean; out IsRelative: Boolean; out RelativeComponent: TComponent): Boolean; overload;
function ResolveRelativeUrl(const BaseUrl: TStringView; const BaseParsed: TParsed; BaseIsFile: Boolean;
  const RelativeUrl: TView; const RelativeComponent: TComponent; QueryConverter: TCharsetConverter;
  var Output: TCanonOutput; var OutParsed: TParsed): Boolean; overload;

{ ---- url_canon_internal.h and url_canon_ip.h ---- }

{ how long a . or %2e is that Spec begins with; else 0 }
function IsDot(const Spec: TView): SizeInt; overload;
{ I goes to its last unit. False, and U+FFFD, for what is not right }
function ReadUtfCharLossy(const Str: TView; var I: SizeInt; out CodePoint: UChar32): Boolean; overload;
function AppendUtf8EscapedChar(const Str: TView; var I: SizeInt; var Output: TCanonOutput): Boolean; overload;
{ %XX at I, which goes to the last X }
function DecodeEscaped(const Spec: TView; var I: SizeInt; out Value: Byte): Boolean; overload;
{ everything that is not one of Allowed is escaped }
procedure AppendStringOfType(const Source: TView; const Allowed: TCharSet; var Output: TCanonOutput); overload;
{ for what is wrong anyway: just so that it can be seen }
procedure AppendInvalidNarrowString(const Input: TView; var Output: TCanonOutput); overload;
function CanonicalizePartialPathInternal(const Path: TView; PathBeginInOutput: SizeInt; CanonMode: TCanonMode;
  var Output: TCanonOutput): Boolean; overload;
{ where a path has the letter of a drive, with nothing but . and .. before it;
  or npos }
function FindWindowsDriveLetter(const Path: TView): SizeInt; overload;
{ Address gets 4 or 16 bytes }
function IPv4AddressToNumber(Host: TView; Address: PByte; out NumIpv4Components: LongInt): TFamily; overload;
function IPv6AddressToNumber(const Host: TView; Address: PByte): Boolean; overload;
{$endif}
