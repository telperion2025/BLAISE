{ url_util_unittest - ported from url/url_util_unittest.cc, Chromium
  150.0.7871.323. The names are the original's. Copyright 2013 The Chromium
  Authors; Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see
  LICENSE. }
unit url_util_unittest;

{$mode delphi}{$H+}

interface

procedure RegisterTests;

implementation

uses
  base.strings.string_view, base.strings.utf_string_conversions, url.url_parse, url.url_canon, url.url_constants,
  url.url_util, blaise.testing;

type
  TPair = record
    Input, Output: PAnsiChar;
  end;
  TUtf8DecodeCase = record
    Input: PAnsiChar;
    ExpectedIso, ExpectedUtf8: PWideChar;
  end;
  TMarkupCase = record
    Base, Rel: PAnsiChar;
    PotentiallyDanglingMarkup: Boolean;
    Expected: PAnsiChar;
  end;
  TDomainCase = record
    CanonicalizedHost, LowerAsciiDomain: PAnsiChar;
    ExpectedDomainIs: Boolean;
  end;
  { with a length, for there is a #0 in one }
  TEscapeCase = record
    Input: RawByteString;
    IsInvalid: Boolean;
  end;
  TRelativeCase = record
    Base, Rel: PAnsiChar;
    IsValid: Boolean;
    Expected: PAnsiChar;
  end;
  TUrlCase = record
    Input, Expected: PAnsiChar;
    ExpectedSuccess: Boolean;
  end;

const
  { a percent sign and two digits are a byte }
  kDecodeCases: array[0..12] of TPair = (
    (Input: 'hello, world'; Output: 'hello, world'),
    (Input: '%01%02%03%04%05%06%07%08%09%0a%0B%0C%0D%0e%0f/'; Output: #1#2#3#4#5#6#7#8#9#10#11#12#13#14#15'/'),
    (Input: '%10%11%12%13%14%15%16%17%18%19%1a%1B%1C%1D%1e%1f/'; Output: #16#17#18#19#20#21#22#23#24#25#26#27#28#29#30#31'/'),
    (Input: '%20%21%22%23%24%25%26%27%28%29%2a%2B%2C%2D%2e%2f/'; Output: ' !"#$%&''()*+,-.//'),
    (Input: '%30%31%32%33%34%35%36%37%38%39%3a%3B%3C%3D%3e%3f/'; Output: '0123456789:;<=>?/'),
    (Input: '%40%41%42%43%44%45%46%47%48%49%4a%4B%4C%4D%4e%4f/'; Output: '@ABCDEFGHIJKLMNO/'),
    (Input: '%50%51%52%53%54%55%56%57%58%59%5a%5B%5C%5D%5e%5f/'; Output: 'PQRSTUVWXYZ[\]^_/'),
    (Input: '%60%61%62%63%64%65%66%67%68%69%6a%6B%6C%6D%6e%6f/'; Output: '`abcdefghijklmno/'),
    (Input: '%70%71%72%73%74%75%76%77%78%79%7a%7B%7C%7D%7e%7f/'; Output: 'pqrstuvwxyz{|}~'#$7F'/'),
    (Input: '%e4%bd%a0%e5%a5%bd'; Output: #$E4#$BD#$A0#$E5#$A5#$BD),
    (Input: '%ef%bf%bf'; Output: #$EF#$BF#$BF),
    (Input: '%ef%b7%90'; Output: #$EF#$B7#$90),
    (Input: '%ef%bf%bd'; Output: #$EF#$BF#$BD));
  { what is no UTF-8 is either taken byte by byte or becomes the character for a
    mistake }
  kUtf8DecodeCases: array[0..2] of TUtf8DecodeCase = (
    { the byte before a character is not right, or the one behind it, or both }
    (Input: '%e4%a0%e5%a5%bd'; ExpectedIso: #$00E4#$00A0#$00E5#$00A5#$00BD; ExpectedUtf8: #$FFFD#$597D),
    (Input: '%e5%a5%bd%e4%a0'; ExpectedIso: #$00E5#$00A5#$00BD#$00E4#$00A0; ExpectedUtf8: #$597D#$FFFD),
    (Input: '%e4%a0%e5%bd'; ExpectedIso: #$00E4#$00A0#$00E5#$00BD; ExpectedUtf8: #$FFFD#$FFFD));
  { only letters, digits and a few signs stay }
  kEncodeCases: array[0..8] of TPair = (
    (Input: 'hello, world'; Output: 'hello%2C%20world'),
    (Input: #1#2#3#4#5#6#7#8#9#10#11#12#13#14#15; Output: '%01%02%03%04%05%06%07%08%09%0A%0B%0C%0D%0E%0F'),
    (Input: #16#17#18#19#20#21#22#23#24#25#26#27#28#29#30#31; Output: '%10%11%12%13%14%15%16%17%18%19%1A%1B%1C%1D%1E%1F'),
    (Input: ' !"#$%&''()*+,-./'; Output: '%20!%22%23%24%25%26%27()*%2B%2C-.%2F'),
    (Input: '0123456789:;<=>?'; Output: '0123456789%3A%3B%3C%3D%3E%3F'),
    (Input: '@ABCDEFGHIJKLMNO'; Output: '%40ABCDEFGHIJKLMNO'),
    (Input: 'PQRSTUVWXYZ[\]^_'; Output: 'PQRSTUVWXYZ%5B%5C%5D%5E_'),
    (Input: '`abcdefghijklmno'; Output: '%60abcdefghijklmno'),
    (Input: 'pqrstuvwxyz{|}~'#$7F; Output: 'pqrstuvwxyz%7B%7C%7D~%7F'));
  { an end of line and a bracket in the same address: somebody may have left out
    a quotation mark to steal a page }
  kMarkupCases: array[0..18] of TMarkupCase = (
    (Base: 'https://example.com/'; Rel: '/path<'; PotentiallyDanglingMarkup: false; Expected: 'https://example.com/path%3C'),
    (Base: 'https://example.com/'; Rel: #10'/path<'; PotentiallyDanglingMarkup: true; Expected: 'https://example.com/path%3C'),
    (Base: 'https://example.com/'; Rel: #13'/path<'; PotentiallyDanglingMarkup: true; Expected: 'https://example.com/path%3C'),
    (Base: 'https://example.com/'; Rel: #9'/path<'; PotentiallyDanglingMarkup: true; Expected: 'https://example.com/path%3C'),
    (Base: 'https://example.com/'; Rel: '/pa'#10'th<'; PotentiallyDanglingMarkup: true; Expected: 'https://example.com/path%3C'),
    (Base: 'https://example.com/'; Rel: '/pa'#13'th<'; PotentiallyDanglingMarkup: true; Expected: 'https://example.com/path%3C'),
    (Base: 'https://example.com/'; Rel: '/pa'#9'th<'; PotentiallyDanglingMarkup: true; Expected: 'https://example.com/path%3C'),
    (Base: 'https://example.com/'; Rel: '/path'#10'<'; PotentiallyDanglingMarkup: true; Expected: 'https://example.com/path%3C'),
    (Base: 'https://example.com/'; Rel: '/path'#13'<'; PotentiallyDanglingMarkup: true; Expected: 'https://example.com/path%3C'),
    (Base: 'https://example.com/'; Rel: '/path'#13'<'; PotentiallyDanglingMarkup: true; Expected: 'https://example.com/path%3C'),
    (Base: 'https://example.com/'; Rel: #10'/<path'; PotentiallyDanglingMarkup: true; Expected: 'https://example.com/%3Cpath'),
    (Base: 'https://example.com/'; Rel: #13'/<path'; PotentiallyDanglingMarkup: true; Expected: 'https://example.com/%3Cpath'),
    (Base: 'https://example.com/'; Rel: #9'/<path'; PotentiallyDanglingMarkup: true; Expected: 'https://example.com/%3Cpath'),
    (Base: 'https://example.com/'; Rel: '/<pa'#10'th'; PotentiallyDanglingMarkup: true; Expected: 'https://example.com/%3Cpath'),
    (Base: 'https://example.com/'; Rel: '/<pa'#13'th'; PotentiallyDanglingMarkup: true; Expected: 'https://example.com/%3Cpath'),
    (Base: 'https://example.com/'; Rel: '/<pa'#9'th'; PotentiallyDanglingMarkup: true; Expected: 'https://example.com/%3Cpath'),
    (Base: 'https://example.com/'; Rel: '/<path'#10; PotentiallyDanglingMarkup: true; Expected: 'https://example.com/%3Cpath'),
    (Base: 'https://example.com/'; Rel: '/<path'#13; PotentiallyDanglingMarkup: true; Expected: 'https://example.com/%3Cpath'),
    (Base: 'https://example.com/'; Rel: '/<path'#13; PotentiallyDanglingMarkup: true; Expected: 'https://example.com/%3Cpath'));
  { is the host this domain, or below it? }
  kDomainCases: array[0..14] of TDomainCase = (
    (CanonicalizedHost: 'google.com'; LowerAsciiDomain: 'google.com'; ExpectedDomainIs: true),
    (CanonicalizedHost: 'www.google.com'; LowerAsciiDomain: 'google.com'; ExpectedDomainIs: true),
    (CanonicalizedHost: 'www.google.com.cn'; LowerAsciiDomain: 'google.com'; ExpectedDomainIs: false),
    (CanonicalizedHost: 'www.google.comm'; LowerAsciiDomain: 'google.com'; ExpectedDomainIs: false),
    (CanonicalizedHost: 'www.iamnotgoogle.com'; LowerAsciiDomain: 'google.com'; ExpectedDomainIs: false),
    (CanonicalizedHost: 'www.google.com'; LowerAsciiDomain: 'Google.com'; ExpectedDomainIs: false),
    (CanonicalizedHost: 'www.google.com.'; LowerAsciiDomain: 'google.com'; ExpectedDomainIs: true),
    (CanonicalizedHost: 'www.google.com.'; LowerAsciiDomain: 'google.com.'; ExpectedDomainIs: true),
    (CanonicalizedHost: 'www.google.com.'; LowerAsciiDomain: '.com'; ExpectedDomainIs: true),
    (CanonicalizedHost: 'www.google.com.'; LowerAsciiDomain: '.com.'; ExpectedDomainIs: true),
    (CanonicalizedHost: 'www.google.com'; LowerAsciiDomain: 'google.com.'; ExpectedDomainIs: false),
    (CanonicalizedHost: 'www.google.com..'; LowerAsciiDomain: 'google.com'; ExpectedDomainIs: false),
    (CanonicalizedHost: 'www.google.com'; LowerAsciiDomain: ''; ExpectedDomainIs: false),
    (CanonicalizedHost: ''; LowerAsciiDomain: 'www.google.com'; ExpectedDomainIs: false),
    (CanonicalizedHost: ''; LowerAsciiDomain: ''; ExpectedDomainIs: false));
  { a percent sign without two digits behind it }
  kEscapeCases: array[0..53] of TEscapeCase = (
    (Input: ''; IsInvalid: false),
    (Input: '%'; IsInvalid: true),
    (Input: 'a'; IsInvalid: false),
    (Input: 'g'; IsInvalid: false),
    (Input: 'A'; IsInvalid: false),
    (Input: 'G'; IsInvalid: false),
    (Input: ':'; IsInvalid: false),
    (Input: ']'; IsInvalid: false),
    (Input: #0; IsInvalid: false),
    (Input: #1; IsInvalid: false),
    (Input: #$C2#$A3; IsInvalid: false),
    (Input: 'Hello world'; IsInvalid: false),
    (Input: 'Here: [%25] <-- a percent-encoded percent character.'; IsInvalid: false),
    (Input: '%00'; IsInvalid: false),
    (Input: '%20'; IsInvalid: false),
    (Input: '%02'; IsInvalid: false),
    (Input: '%ff'; IsInvalid: false),
    (Input: '%FF'; IsInvalid: false),
    (Input: '%0a'; IsInvalid: false),
    (Input: '%0A'; IsInvalid: false),
    (Input: 'abc%FF'; IsInvalid: false),
    (Input: '%FFabc'; IsInvalid: false),
    (Input: 'abc%FFabc'; IsInvalid: false),
    (Input: 'hello %FF world'; IsInvalid: false),
    (Input: '%20hello%20world'; IsInvalid: false),
    (Input: '%25'; IsInvalid: false),
    (Input: '%25%25'; IsInvalid: false),
    (Input: '%250'; IsInvalid: false),
    (Input: '%259'; IsInvalid: false),
    (Input: '%25A'; IsInvalid: false),
    (Input: '%25F'; IsInvalid: false),
    (Input: '%0a:'; IsInvalid: false),
    (Input: '%%'; IsInvalid: true),
    (Input: '%2'; IsInvalid: true),
    (Input: '%a'; IsInvalid: true),
    (Input: '%A'; IsInvalid: true),
    (Input: '%g'; IsInvalid: true),
    (Input: '%G'; IsInvalid: true),
    (Input: '%:'; IsInvalid: true),
    (Input: '%['; IsInvalid: true),
    (Input: '%F'; IsInvalid: true),
    (Input: '%'#$C2#$A3; IsInvalid: true),
    (Input: 'abc%'; IsInvalid: true),
    (Input: 'abc%%'; IsInvalid: true),
    (Input: 'abc%%%'; IsInvalid: true),
    (Input: 'abc%a'; IsInvalid: true),
    (Input: '%a:'; IsInvalid: true),
    (Input: '%:a'; IsInvalid: true),
    (Input: '%::'; IsInvalid: true),
    (Input: '%ag'; IsInvalid: true),
    (Input: '%ga'; IsInvalid: true),
    (Input: '%-1'; IsInvalid: true),
    (Input: '%1-'; IsInvalid: true),
    (Input: '%0'#$C2#$A3; IsInvalid: true));
  { a link on a page whose scheme is not one of the usual ones }
  kRelativeCases: array[0..18] of TRelativeCase = (
    (Base: 'scheme:opaque_data'; Rel: '/path'; IsValid: false; Expected: ''),
    (Base: 'scheme://Authority/'; Rel: '../path'; IsValid: true; Expected: 'scheme://Authority/path'),
    (Base: 'data:/Blah:Blah/'; Rel: 'file.html'; IsValid: true; Expected: 'data:/Blah:Blah/file.html'),
    (Base: 'data:/Path/../part/part2'; Rel: 'file.html'; IsValid: true; Expected: 'data:/Path/../part/file.html'),
    (Base: 'data://text/html,payload'; Rel: '//user:pass@host:33////payload22'; IsValid: true; Expected: 'data://user:pass@host:33////payload22'),
    (Base: 'custom://Authority/'; Rel: 'file.html'; IsValid: true; Expected: 'custom://Authority/file.html'),
    (Base: 'custom://Authority/'; Rel: 'other://Auth/'; IsValid: true; Expected: 'other://Auth/'),
    (Base: 'custom://Authority/'; Rel: '../../file.html'; IsValid: true; Expected: 'custom://Authority/file.html'),
    (Base: 'custom://Authority/path/'; Rel: 'file.html'; IsValid: true; Expected: 'custom://Authority/path/file.html'),
    (Base: 'custom://Authority:NoCanon/path/'; Rel: 'file.html'; IsValid: true; Expected: 'custom://Authority:NoCanon/path/file.html'),
    (Base: 'content://content.Provider/'; Rel: '//other.Provider'; IsValid: true; Expected: 'content://other.Provider'),
    (Base: 'about:blank'; Rel: 'custom://Authority'; IsValid: true; Expected: 'custom://Authority'),
    (Base: 'scheme://Authority/path'; Rel: '#fragment'; IsValid: true; Expected: 'scheme://Authority/path#fragment'),
    (Base: 'scheme://Authority/'; Rel: '#fragment'; IsValid: true; Expected: 'scheme://Authority/#fragment'),
    (Base: 'about:blank'; Rel: '#id42'; IsValid: true; Expected: 'about:blank#id42'),
    (Base: 'about:blank'; Rel: ' #id42'; IsValid: true; Expected: 'about:blank#id42'),
    (Base: 'about:blank#oldfrag'; Rel: '#newfrag'; IsValid: true; Expected: 'about:blank#newfrag'),
    (Base: 'about:blank'; Rel: ' #id:42'; IsValid: true; Expected: 'about:blank#id:42'),
    (Base: 'javascript:alert(''foo#bar'')'; Rel: '#badfrag'; IsValid: true; Expected: 'javascript:alert(''foo#badfrag'));
  { going up from the top stays at the top }
  kUrlCases: array[0..3] of TUrlCase = (
    (Input: 'git://host/..'; Expected: 'git://host/'; ExpectedSuccess: true),
    (Input: 'git:// /'; Expected: 'git:///'; ExpectedSuccess: false),
    (Input: 'git:/..'; Expected: 'git:/'; ExpectedSuccess: true),
    (Input: 'mailto:/..'; Expected: 'mailto:/'; ExpectedSuccess: true));

{ for tests that add schemes: things are as they were when it is gone }
var
  Registry: TScopedSchemeRegistryForTests;

{ the address in its usual form }
function CanonicalizeSpec(const Spec: TStringView; TrimPathEnd: Boolean; out Canonicalized: RawByteString): Boolean;
var
  Output: TCanonOutput;
  Parsed: TParsed;
begin
  Result := Canonicalize(Spec, TrimPathEnd, nil, Output, Parsed);
  Canonicalized := Output.ToString;
end;

{ Expected nil: Rel leads nowhere }
procedure CheckResolve(Base, Rel: PAnsiChar; const BaseParsed: TParsed; out Resolved: TParsed; Expected: PAnsiChar);
var Output: TCanonOutput;
begin
  EXPECT_EQ(Expected <> nil, ResolveRelative(Z(Base), BaseParsed, Z(Rel), nil, Output, Resolved), Base + ' ' + Rel);
  if Expected <> nil then EXPECT_EQ(Z(Expected), Output.ToString);
end;

{ which scheme an address has, though somebody may try to hide it }
procedure TestFindAndCompareScheme;
const
  kStr1 = 'http://www.com/';
  { with spaces and control characters, which do not count }
  kWhitespaceStr = ' '#13#10#9'jav'#13'a'#10'scri'#9'pt:alert(1)';
  { and with some that do }
  kControlStr = #2'jav'#2'scr'#3'ipt:alert(1)';
var FoundScheme: TComponent;
begin
  { it is there; with and without asking where }
  EXPECT_TRUE(FindAndCompareScheme(SV(kStr1), 'http'));
  EXPECT_TRUE(FindAndCompareScheme(SV(kStr1), 'http', FoundScheme));
  EXPECT_TRUE(FoundScheme = Component(0, 4));
  { another one is }
  EXPECT_FALSE(FindAndCompareScheme(SV(kStr1), 'https', FoundScheme));
  EXPECT_TRUE(FoundScheme = Component(0, 4));
  { none is }
  EXPECT_FALSE(FindAndCompareScheme(SV('httpfoobar'), 'http', FoundScheme));
  EXPECT_TRUE(FoundScheme = Component);
  { an empty one is one }
  EXPECT_TRUE(FindAndCompareScheme(SV(':foo.com/'), '', FoundScheme));
  EXPECT_TRUE(FoundScheme = Component(0, 0));
  { but no colon is not }
  EXPECT_FALSE(FindAndCompareScheme(SV(''), '', FoundScheme));
  EXPECT_TRUE(FoundScheme = Component);
  EXPECT_TRUE(FindAndCompareScheme(SV(kWhitespaceStr), 'javascript', FoundScheme));
  EXPECT_TRUE(FoundScheme = Component(1, 10));
  EXPECT_FALSE(FindAndCompareScheme(SV(kControlStr), 'javascript', FoundScheme));
  EXPECT_TRUE(FoundScheme = Component(1, 11));
end;

{ schemes with a host, which work as http does }
procedure TestIsStandard;
begin
  EXPECT_TRUE(IsStandard(SV('http')));
  EXPECT_FALSE(IsStandard(SV('foo')));
end;

{ those whose address is told to the page that a link leads to }
procedure TestIsReferrerScheme;
begin
  EXPECT_TRUE(IsReferrerScheme(SV('http')));
  EXPECT_FALSE(IsReferrerScheme(SV('foo')));
end;

{ a program may add its own }
procedure TestAddReferrerScheme;
begin
  EXPECT_FALSE(IsReferrerScheme(SV('foo')));
  Registry := TScopedSchemeRegistryForTests.Create;
  AddReferrerScheme('foo', TSchemeType.SCHEME_WITH_HOST);
  EXPECT_TRUE(IsReferrerScheme(SV('foo')));
  Registry.Free;
end;

{ all that was added is gone }
procedure TestShutdownCleansUpSchemes;
begin
  EXPECT_FALSE(IsReferrerScheme(SV('foo')));
  Registry := TScopedSchemeRegistryForTests.Create;
  AddReferrerScheme('foo', TSchemeType.SCHEME_WITH_HOST);
  EXPECT_TRUE(IsReferrerScheme(SV('foo')));
  Registry.Free;
  EXPECT_FALSE(IsReferrerScheme(SV('foo')));
end;

{ what comes after the scheme }
procedure TestGetStandardSchemeType;
var SchemeType: TSchemeType;
begin
  EXPECT_TRUE(GetStandardSchemeType(SV('http'), SchemeType));
  EXPECT_TRUE(SchemeType = TSchemeType.SCHEME_WITH_HOST_PORT_AND_USER_INFORMATION);
  EXPECT_TRUE(GetStandardSchemeType(SV('filesystem'), SchemeType));
  EXPECT_TRUE(SchemeType = TSchemeType.SCHEME_WITHOUT_AUTHORITY);
  EXPECT_FALSE(GetStandardSchemeType(SV('foo'), SchemeType));
end;

{ the list, with the new one at the end }
procedure TestGetStandardSchemes;
const
  kExpected: array[0..7] of PAnsiChar = (kHttpsScheme, kHttpScheme, kFileScheme, kFtpScheme, kWssScheme, kWsScheme,
    kFileSystemScheme, 'foo');
var
  Got: TStringArray;
  I: LongInt;
begin
  Registry := TScopedSchemeRegistryForTests.Create;
  AddStandardScheme('foo', TSchemeType.SCHEME_WITHOUT_AUTHORITY);
  Got := GetStandardSchemes;
  EXPECT_EQ(Length(kExpected), Length(Got));
  if Length(kExpected) = Length(Got) then
    for I := 0 to High(Got) do EXPECT_EQ(Z(kExpected[I]), Got[I]);
  Registry.Free;
end;

{ only that it comes back, whatever comes out }
procedure TestReplaceComponents;
var
  NewParsed: TParsed;
  Output: TCanonOutput;
  R: TReplacements;

  procedure Replace;
  begin
    ReplaceComponents(SV(''), Default(TParsed), R, nil, Output, NewParsed);
    EXPECT_TRUE(True, 'it has come back');
  end;

begin
  { an address without any parts, which used to be too much for it. The
    Original has the text once as NULL and once as "", which are one here }
  R.SetRefStr(SV('test'));
  Replace;
  Replace;
  R.ClearRef;
  R.SetHostStr(SV('test'));
  Replace;
  Replace;
  R.ClearHost;
  Replace;
  Replace;
  Replace;
  Replace;
end;

{ the address with another scheme }
function CheckReplaceScheme(const BaseUrl, Scheme: RawByteString): RawByteString;
var
  Original, Replaced: TCanonOutput;
  OriginalParsed, ReplacedParsed: TParsed;
  R: TReplacements;
begin
  Canonicalize(SV(BaseUrl), True, nil, Original, OriginalParsed);
  R.SetSchemeStr(SV(Scheme));
  ReplaceComponents(Original.View, OriginalParsed, R, nil, Replaced, ReplacedParsed);
  Result := Replaced.ToString;
end;

{ what fits one scheme may have to change for another }
procedure TestReplaceScheme;
begin
  EXPECT_EQ(SV('https://google.com/'), CheckReplaceScheme('http://google.com/', 'https'));
  EXPECT_EQ(SV('file://google.com/'), CheckReplaceScheme('http://google.com/', 'file'));
  EXPECT_EQ(SV('http://home/Build'), CheckReplaceScheme('file:///Home/Build', 'http'));
  EXPECT_EQ(SV('javascript:foo'), CheckReplaceScheme('about:foo', 'javascript'));
  EXPECT_EQ(SV('://google.com/'), CheckReplaceScheme('http://google.com/', ''));
  EXPECT_EQ(SV('http://google.com/'), CheckReplaceScheme('about:google.com', 'http'));
  EXPECT_EQ(SV('http:'), CheckReplaceScheme('', 'http'));
{$ifdef WINDOWS}
  EXPECT_EQ(SV('file:///E:/foo/'), CheckReplaceScheme('http://localhost/e:foo/', 'file'));
{$endif}
  EXPECT_EQ(SV('about://google.com/'), CheckReplaceScheme('http://google.com/', 'about'));
  EXPECT_EQ(SV('http://example.com/%20hello%20#%20world'), CheckReplaceScheme('myscheme:example.com/ hello # world ', 'http'));
end;

procedure TestDecodeURLEscapeSequences;
var
  C: TPair;
  U: TUtf8DecodeCase;

  { with 16 bits; the others are done with 8 }
  function Decoded(const Input: TStringView; Mode: TDecodeUrlMode): UnicodeString;
  var Output: TCanonOutputW;
  begin
    DecodeUrlEscapeSequences(Input, Mode, Output);
    Result := Output.ToString;
  end;

begin
  for C in kDecodeCases do
  begin
    EXPECT_EQ(Z(C.Output), UTF16ToUTF8(SV(Decoded(Z(C.Input), TDecodeUrlMode.kUtf8OrIsomorphic))));
    EXPECT_EQ(Z(C.Output), DecodeUrlEscapeSequences(Z(C.Input), TDecodeUrlMode.kUtf8OrIsomorphic));
    EXPECT_EQ(Z(C.Output), UTF16ToUTF8(SV(Decoded(Z(C.Input), TDecodeUrlMode.kUtf8))));
    EXPECT_EQ(Z(C.Output), DecodeUrlEscapeSequences(Z(C.Input), TDecodeUrlMode.kUtf8));
  end;
  { %00 is not one that is kept }
  EXPECT_TRUE(UTF16ToUTF8(SV(Decoded(SV('%00'), TDecodeUrlMode.kUtf8))) <> '%00');
  EXPECT_TRUE(DecodeUrlEscapeSequences(SV('%00'), TDecodeUrlMode.kUtf8) <> '%00');
  for U in kUtf8DecodeCases do
  begin
    EXPECT_EQ(Z(U.ExpectedIso), Decoded(Z(U.Input), TDecodeUrlMode.kUtf8OrIsomorphic));
    EXPECT_EQ(Z(U.ExpectedUtf8), Decoded(Z(U.Input), TDecodeUrlMode.kUtf8));
  end;
end;

{ each character that could mean something else becomes a number }
procedure TestTestEncodeURIComponent;
var C: TPair;
begin
  for C in kEncodeCases do EXPECT_EQ(Z(C.Output), EncodeUriComponent(Z(C.Input)));
end;

{ the answer goes with the address, so that whoever loads it can refuse }
procedure TestPotentiallyDanglingMarkup;
var
  C: TMarkupCase;
  BaseParsed, ResolvedParsed: TParsed;
begin
  for C in kMarkupCases do
  begin
    BaseParsed := ParseStandardUrl(Z(C.Base));
    CheckResolve(C.Base, C.Rel, BaseParsed, ResolvedParsed, C.Expected);
    EXPECT_EQ(C.PotentiallyDanglingMarkup, ResolvedParsed.PotentiallyDanglingMarkup, C.Rel);
  end;
end;

{ also when a part of the address is changed later }
procedure TestPotentiallyDanglingMarkupAfterReplacement;
var
  OriginalParsed, ReplacedParsed: TParsed;
  Original, Replaced: TCanonOutput;
  R: TReplacements;
begin
  { it is remembered through a replacement }
  Canonicalize(SV('htt'#10'ps://example.com/<path'), False, nil, Original, OriginalParsed);
  EXPECT_TRUE(OriginalParsed.PotentiallyDanglingMarkup);
  R.ClearRef;
  ReplaceComponents(Original.View, OriginalParsed, R, nil, Replaced, ReplacedParsed);
  EXPECT_TRUE(ReplacedParsed.PotentiallyDanglingMarkup);
end;

procedure TestPotentiallyDanglingMarkupAfterSchemeOnlyReplacement;
var
  OriginalParsed, ReplacedParsed: TParsed;
  Original, Replaced: TCanonOutput;
  R: TReplacements;
begin
  { it is remembered through a replacement }
  Canonicalize(SV('http://example.com/'#10'/<path'), False, nil, Original, OriginalParsed);
  EXPECT_TRUE(OriginalParsed.PotentiallyDanglingMarkup);
  R.SetSchemeStr(SV('https'));
  ReplaceComponents(Original.View, OriginalParsed, R, nil, Replaced, ReplacedParsed);
  EXPECT_TRUE(ReplacedParsed.PotentiallyDanglingMarkup);
end;

{ a name that only ends in the same letters is another one }
procedure TestTestDomainIs;
var C: TDomainCase;
begin
  for C in kDomainCases do
    EXPECT_EQ(C.ExpectedDomainIs, DomainIs(Z(C.CanonicalizedHost), Z(C.LowerAsciiDomain)),
      C.CanonicalizedHost + ' in ' + C.LowerAsciiDomain);
end;

{$ifdef WINDOWS}
procedure TestTestCanonicalizeWindowsPathWithLeadingNUL;
var S: RawByteString;
begin
  EXPECT_TRUE(CanonicalizeSpec(SV(#0'w:'), False, S));
  EXPECT_EQ(SV('file:///W:'), S);
  EXPECT_TRUE(CanonicalizeSpec(SV(#0'\\server\share'), False, S));
  EXPECT_EQ(SV('file://server/share'), S);
end;
{$endif}

{ done twice it must be the same as done once }
procedure TestTestCanonicalizeIdempotencyWithLeadingControlCharacters;
var
  C: AnsiChar;
  TrimPathEnd: Boolean;
  Spec, Once, Twice: RawByteString;
begin
  Spec := '_w:';
  for C := #0 to ' ' do
  begin
    Spec[1] := C;
    for TrimPathEnd in Boolean do
    begin
      EXPECT_TRUE(CanonicalizeSpec(SV(Spec), TrimPathEnd, Once));
      EXPECT_TRUE(CanonicalizeSpec(SV(Once), TrimPathEnd, Twice));
      EXPECT_EQ(Once, Twice);
    end;
  end;
end;

{ a percent sign without two digits behind it }
procedure TestTestHasInvalidUrlEscapeSequences;
var C: TEscapeCase;
begin
  for C in kEscapeCases do EXPECT_EQ(C.IsInvalid, HasInvalidUrlEscapeSequences(SV(C.Input)), C.Input);
end;

{ also from schemes that have no host }
procedure TestTestResolveRelativeWithNonStandardBase;
var
  C: TRelativeCase;
  Parsed: TParsed;
begin
  for C in kRelativeCases do
    if C.IsValid then CheckResolve(C.Base, C.Rel, ParseNonSpecialUrl(Z(C.Base)), Parsed, C.Expected)
    else CheckResolve(C.Base, C.Rel, ParseNonSpecialUrl(Z(C.Base)), Parsed, nil);
end;

procedure TestCannolicalize;
var
  C: TUrlCase;
  S: RawByteString;
begin
  for C in kUrlCases do
  begin
    EXPECT_EQ(C.ExpectedSuccess, CanonicalizeSpec(Z(C.Input), False, S), C.Input);
    EXPECT_EQ(Z(C.Expected), S);
  end;
end;

{ without a slash behind the host there must be one now }
procedure TestTestResolveRelativeWithNonSpecialBase;
var Parsed: TParsed;
begin
  CheckResolve('scheme://Authority', 'path', ParseNonSpecialUrl(SV('scheme://Authority')), Parsed, 'scheme://Authority/path');
end;

{ a blank in the host is a mistake for the others }
procedure TestOpaqueNonSpecialScheme;
var S: RawByteString;
begin
  { android: is one of those that stay as they are }
  EXPECT_TRUE(CanonicalizeSpec(SV('android://a b'), False, S));
  EXPECT_EQ(SV('android://a b'), S);
  EXPECT_FALSE(CanonicalizeSpec(SV('git://a b'), False, S));
end;

procedure RegisterTests;
begin
  TEST('URLUtilTest', 'FindAndCompareScheme', @TestFindAndCompareScheme);
  TEST('URLUtilTest', 'IsStandard', @TestIsStandard);
  TEST('URLUtilTest', 'IsReferrerScheme', @TestIsReferrerScheme);
  TEST('URLUtilTest', 'AddReferrerScheme', @TestAddReferrerScheme);
  TEST('URLUtilTest', 'ShutdownCleansUpSchemes', @TestShutdownCleansUpSchemes);
  TEST('URLUtilTest', 'GetStandardSchemeType', @TestGetStandardSchemeType);
  TEST('URLUtilTest', 'GetStandardSchemes', @TestGetStandardSchemes);
  TEST('URLUtilTest', 'ReplaceComponents', @TestReplaceComponents);
  TEST('URLUtilTest', 'ReplaceScheme', @TestReplaceScheme);
  TEST('URLUtilTest', 'DecodeURLEscapeSequences', @TestDecodeURLEscapeSequences);
  TEST('URLUtilTest', 'TestEncodeURIComponent', @TestTestEncodeURIComponent);
  TEST('URLUtilTest', 'PotentiallyDanglingMarkup', @TestPotentiallyDanglingMarkup);
  TEST('URLUtilTest', 'PotentiallyDanglingMarkupAfterReplacement', @TestPotentiallyDanglingMarkupAfterReplacement);
  TEST('URLUtilTest', 'PotentiallyDanglingMarkupAfterSchemeOnlyReplacement', @TestPotentiallyDanglingMarkupAfterSchemeOnlyReplacement);
  TEST('URLUtilTest', 'TestDomainIs', @TestTestDomainIs);
{$ifdef WINDOWS}
  TEST('URLUtilTest', 'TestCanonicalizeWindowsPathWithLeadingNUL', @TestTestCanonicalizeWindowsPathWithLeadingNUL);
{$endif}
  TEST('URLUtilTest', 'TestCanonicalizeIdempotencyWithLeadingControlCharacters', @TestTestCanonicalizeIdempotencyWithLeadingControlCharacters);
  TEST('URLUtilTest', 'TestHasInvalidUrlEscapeSequences', @TestTestHasInvalidUrlEscapeSequences);
  TEST('URLUtilTest', 'TestResolveRelativeWithNonStandardBase', @TestTestResolveRelativeWithNonStandardBase);
  TEST('URLUtilTest', 'Cannolicalize', @TestCannolicalize);
  TEST('URLUtilTest', 'TestResolveRelativeWithNonSpecialBase', @TestTestResolveRelativeWithNonSpecialBase);
  TEST('URLUtilTest', 'OpaqueNonSpecialScheme', @TestOpaqueNonSpecialScheme);
end;

end.
