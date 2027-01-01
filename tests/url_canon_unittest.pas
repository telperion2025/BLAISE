{ url_canon_unittest - ported from url/url_canon_unittest.cc, Chromium
  150.0.7871.323. The names are the original's. Copyright 2013 The Chromium
  Authors; Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see
  LICENSE.

  Left out: DoAppendUTF8Invalid, which wants a program to end in a debug
  build. }
unit url_canon_unittest;

{$mode delphi}{$H+}

interface

procedure RegisterTests;

implementation

uses
  base.strings.string_view, base.strings.string_number_conversions, base.strings.utf_string_conversions, url.url_parse,
  url.url_canon, url.url_idna, blaise.testing;

type
  { nil is a part that is not there, or an input that there is only for the
    other kind of character }
  TUtf8Case = record
    Input: LongWord;
    Output: PAnsiChar;
  end;
  TUtfCase = record
    Input8: PAnsiChar;
    Input16: PWideChar;
    ExpectedSuccess: Boolean;
    Output: PAnsiChar;
  end;
  TComponentCase = record
    Input, Expected: PAnsiChar;
    ExpectedComponent: TComponent;
    ExpectedSuccess: Boolean;
  end;
  TDualComponentCase = record
    Input8: PAnsiChar;
    Input16: PWideChar;
    Expected: PAnsiChar;
    ExpectedComponent: TComponent;
    ExpectedSuccess: Boolean;
  end;
  { ExpectedNumIpv4Components only counts for IPV4 }
  TIPAddressCase = record
    Input8: PAnsiChar;
    Input16: PWideChar;
    Expected: PAnsiChar;
    ExpectedComponent: TComponent;
    ExpectedFamily: TFamily;
    ExpectedNumIpv4Components: LongInt;
    ExpectedAddressHex: PAnsiChar;
  end;
  { nil leaves a part as it is, and kDeleteComp takes it away }
  TReplaceCase = record
    Base, Scheme, Username, Password, Host, Port, Path, Query, Ref, Expected: PAnsiChar;
  end;
  TUserComponentCase = record
    Input, Expected: PAnsiChar;
    ExpectedUsername, ExpectedPassword: TComponent;
    ExpectedSuccess: Boolean;
  end;
  TPortCase = record
    Input: PAnsiChar;
    DefaultPort: LongInt;
    Expected: PAnsiChar;
    ExpectedComponent: TComponent;
    ExpectedSuccess: Boolean;
  end;
  TQueryCase = record
    Input8: PAnsiChar;
    Input16: PWideChar;
    Expected: PAnsiChar;
  end;
  TUrlCase = record
    Input, Expected: PAnsiChar;
    ExpectedSuccess: Boolean;
  end;
  TOutputParsedCase = record
    Input: PAnsiChar;
    ExpectedHost: TComponent;
    ExpectedLength: LongInt;
  end;
  TFileUrlCase = record
    Input, Expected: PAnsiChar;
    ExpectedSuccess: Boolean;
    ExpectedHost, ExpectedPath: TComponent;
  end;
  TPathCase = record
    Input, Expected: PAnsiChar;
  end;
  TPathUrlCase = record
    Input: PAnsiChar;
    Input16: PWideChar;
    Expected: PAnsiChar;
  end;
  TMailtoCase = record
    Input, Expected: PAnsiChar;
    ExpectedSuccess: Boolean;
    ExpectedPath, ExpectedQuery: TComponent;
  end;
  TRelativeCase = record
    { it is a hierarchical one, like http }
    Base: PAnsiChar;
    IsBaseHier, IsBaseFile: Boolean;
    Test: PAnsiChar;
    { of IsRelativeUrl }
    SucceedRelative, IsRel: Boolean;
    { of ResolveRelativeUrl }
    SucceedResolve: Boolean;
    Resolved: PAnsiChar;
  end;
  TDefaultPortCase = record
    Scheme: PAnsiChar;
    ExpectedPort: LongInt;
  end;
  TDriveCase = record
    Spec: PAnsiChar;
    First, EndPos: LongInt;
    ExpectedDriveLetterPos: SizeInt;
  end;
  TStringToUint64Case = record
    Input: PAnsiChar;
    Base: Byte;
    Expected: QWord;
  end;

const
  kDeleteComp = '|';

  Utf8Cases: array[0..4] of TUtf8Case = (
    (Input: $24; Output: #$24),
    (Input: $A2; Output: #$C2#$A2),
    (Input: $20AC; Output: #$E2#$82#$AC),
    (Input: $24B62; Output: #$F0#$A4#$AD#$A2),
    (Input: $10FFFF; Output: #$F4#$8F#$BF#$BF));

  UtfCases: array[0..7] of TUtfCase = (
    (Input8: #$E4#$BD#$A0#$E5#$A5#$BD; Input16: #$4F60#$597D; ExpectedSuccess: true; Output: '%E4%BD%A0%E5%A5%BD'),
    (Input8: #$F0#$90#$8C#$80; Input16: #$D800#$DF00; ExpectedSuccess: true; Output: '%F0%90%8C%80'),
    (Input8: #$F0#$84#$BD#$A0#$E5#$A5#$BD; Input16: nil; ExpectedSuccess: false; Output: '%EF%BF%BD%EF%BF%BD%EF%BF%BD%EF%BF%BD%E5%A5%BD'),
    (Input8: #$E4#$A0#$E5#$A5#$BD; Input16: #$D800#$597D; ExpectedSuccess: false; Output: '%EF%BF%BD%E5%A5%BD'),
    (Input8: #$E4#$BD#$A0#$E5#$A5; Input16: #$4F60#$D800; ExpectedSuccess: false; Output: '%E4%BD%A0%EF%BF%BD'),
    (Input8: nil; Input16: #$DC00; ExpectedSuccess: false; Output: '%EF%BF%BD'),
    (Input8: #$ED#$A0#$80; Input16: nil; ExpectedSuccess: false; Output: '%EF%BF%BD%EF%BF%BD%EF%BF%BD'),
    (Input8: #$ED#$A0#$80#$ED#$B0#$80; Input16: nil; ExpectedSuccess: false; Output: '%EF%BF%BD%EF%BF%BD%EF%BF%BD%EF%BF%BD%EF%BF%BD%EF%BF%BD'));

  SchemeCases: array[0..6] of TComponentCase = (
    (Input: 'http'; Expected: 'http:'; ExpectedComponent: (Start: 0; Len: 4); ExpectedSuccess: true),
    (Input: 'HTTP'; Expected: 'http:'; ExpectedComponent: (Start: 0; Len: 4); ExpectedSuccess: true),
    (Input: ' HTTP '; Expected: '%20http%20:'; ExpectedComponent: (Start: 0; Len: 10); ExpectedSuccess: false),
    (Input: 'htt: '; Expected: 'htt%3A%20:'; ExpectedComponent: (Start: 0; Len: 9); ExpectedSuccess: false),
    (Input: #$E4#$BD#$A0#$E5#$A5#$BD'http'; Expected: '%E4%BD%A0%E5%A5%BDhttp:'; ExpectedComponent: (Start: 0; Len: 22); ExpectedSuccess: false),
    (Input: 'ht%3Atp'; Expected: 'ht%3atp:'; ExpectedComponent: (Start: 0; Len: 7); ExpectedSuccess: false),
    (Input: ''; Expected: ':'; ExpectedComponent: (Start: 0; Len: 0); ExpectedSuccess: false));

  HostCases: array[0..60] of TIPAddressCase = (
    (Input8: 'GoOgLe.CoM'; Input16: 'GoOgLe.CoM'; Expected: 'google.com'; ExpectedComponent: (Start: 0; Len: 10); ExpectedFamily: TFamily.NEUTRAL; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: 'Goo%20 goo.com'; Input16: 'Goo%20 goo.com'; Expected: 'goo%20%20goo.com'; ExpectedComponent: (Start: 0; Len: 16); ExpectedFamily: TFamily.BROKEN; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: 'Goo%2a*goo.com'; Input16: 'Goo%2a*goo.com'; Expected: 'goo%2A%2Agoo.com'; ExpectedComponent: (Start: 0; Len: 16); ExpectedFamily: TFamily.NEUTRAL; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: nil; Input16: 'GOO'#$00A0#$3000'goo.com'; Expected: 'goo%20%20goo.com'; ExpectedComponent: (Start: 0; Len: 16); ExpectedFamily: TFamily.BROKEN; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: nil; Input16: 'GOO'#$200B#$2060#$FEFF'goo.com'; Expected: 'googoo.com'; ExpectedComponent: (Start: 0; Len: 10); ExpectedFamily: TFamily.NEUTRAL; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: nil; Input16: 'www.foo'#$3002'bar.com'; Expected: 'www.foo.bar.com'; ExpectedComponent: (Start: 0; Len: 15); ExpectedFamily: TFamily.NEUTRAL; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: #$EF#$B7#$90'zyx.com'; Input16: #$FDD0'zyx.com'; Expected: '%EF%B7%90zyx.com'; ExpectedComponent: (Start: 0; Len: 16); ExpectedFamily: TFamily.BROKEN; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: '%ef%b7%90zyx.com'; Input16: '%ef%b7%90zyx.com'; Expected: '%EF%B7%90zyx.com'; ExpectedComponent: (Start: 0; Len: 16); ExpectedFamily: TFamily.BROKEN; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: #$EF#$BC#$A7#$EF#$BD#$8F'.com'; Input16: #$FF27#$FF4F'.com'; Expected: 'go.com'; ExpectedComponent: (Start: 0; Len: 6); ExpectedFamily: TFamily.NEUTRAL; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: #$EF#$BC#$85#$EF#$BC#$94#$EF#$BC#$91'.com'; Input16: #$FF05#$FF14#$FF11'.com'; Expected: 'a.com'; ExpectedComponent: (Start: 0; Len: 5); ExpectedFamily: TFamily.NEUTRAL; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: '%ef%bc%85%ef%bc%94%ef%bc%91.com'; Input16: '%ef%bc%85%ef%bc%94%ef%bc%91.com'; Expected: 'a.com'; ExpectedComponent: (Start: 0; Len: 5); ExpectedFamily: TFamily.NEUTRAL; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: #$EF#$BC#$85#$EF#$BC#$90#$EF#$BC#$90'.com'; Input16: #$FF05#$FF10#$FF10'.com'; Expected: '%00.com'; ExpectedComponent: (Start: 0; Len: 7); ExpectedFamily: TFamily.BROKEN; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: '%ef%bc%85%ef%bc%90%ef%bc%90.com'; Input16: '%ef%bc%85%ef%bc%90%ef%bc%90.com'; Expected: '%00.com'; ExpectedComponent: (Start: 0; Len: 7); ExpectedFamily: TFamily.BROKEN; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: #$EF#$B9#$AA'41.com'; Input16: #$FE6A'41.com'; Expected: 'a.com'; ExpectedComponent: (Start: 0; Len: 5); ExpectedFamily: TFamily.NEUTRAL; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: '%ef%b9%aa41.com'; Input16: #$FE6A'41.com'; Expected: 'a.com'; ExpectedComponent: (Start: 0; Len: 5); ExpectedFamily: TFamily.NEUTRAL; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: #$EF#$B9#$AA'81.com'; Input16: #$FE6A'81.com'; Expected: '%81.com'; ExpectedComponent: (Start: 0; Len: 7); ExpectedFamily: TFamily.BROKEN; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: '%ef%b9%aa81.com'; Input16: #$FE6A'81.com'; Expected: '%81.com'; ExpectedComponent: (Start: 0; Len: 7); ExpectedFamily: TFamily.BROKEN; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: #$E4#$BD#$A0#$E5#$A5#$BD#$E4#$BD#$A0#$E5#$A5#$BD; Input16: #$4F60#$597D#$4F60#$597D; Expected: 'xn--6qqa088eba'; ExpectedComponent: (Start: 0; Len: 14); ExpectedFamily: TFamily.NEUTRAL; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: 'fu'#$C3#$9F'ball.de'; Input16: 'fu'#$00DF'ball.de'; Expected: 'xn--fuball-cta.de'; ExpectedComponent: (Start: 0; Len: 17); ExpectedFamily: TFamily.NEUTRAL; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: #$CF#$83#$CF#$8C#$CE#$BB#$CE#$BF#$CF#$82; Input16: #$03C3#$03CC#$03BB#$03BF#$03C2; Expected: 'xn--wxaijb9b'; ExpectedComponent: (Start: 0; Len: 12); ExpectedFamily: TFamily.NEUTRAL; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: 'a'#$E2#$80#$8C'b'#$E2#$80#$8D'c'; Input16: 'a'#$200C'b'#$200D'c'; Expected: 'a%E2%80%8Cb%E2%80%8Dc'; ExpectedComponent: (Start: 0; Len: 21); ExpectedFamily: TFamily.BROKEN; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: #$E0#$A4#$95#$E0#$A5#$8D#$E2#$80#$8D#$E0#$A4#$9C; Input16: #$0915#$094D#$200D#$091C; Expected: 'xn--11bo0mv54g'; ExpectedComponent: (Start: 0; Len: 14); ExpectedFamily: TFamily.NEUTRAL; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: 'wow'#$EF#$BC#$81; Input16: 'wow'#$FF01; Expected: 'wow!'; ExpectedComponent: (Start: 0; Len: 4); ExpectedFamily: TFamily.NEUTRAL; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: #$E2#$84#$B2'oo'; Input16: #$2132'oo'; Expected: 'xn--oo-3tu'; ExpectedComponent: (Start: 0; Len: 10); ExpectedFamily: TFamily.NEUTRAL; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: #$F0#$AF#$A1#$A8#$E5#$A7#$BB'.cn'; Input16: #$D87E#$DC68#$59FB'.cn'; Expected: 'xn--snl080h.cn'; ExpectedComponent: (Start: 0; Len: 14); ExpectedFamily: TFamily.NEUTRAL; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: 'M'#$C3#$9C'NCHEN'; Input16: 'M'#$00DC'NCHEN'; Expected: 'xn--mnchen-3ya'; ExpectedComponent: (Start: 0; Len: 14); ExpectedFamily: TFamily.NEUTRAL; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: 'xn--mnchen-3ya'; Input16: 'xn--mnchen-3ya'; Expected: 'xn--mnchen-3ya'; ExpectedComponent: (Start: 0; Len: 14); ExpectedFamily: TFamily.NEUTRAL; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: #$E2#$99#$A5'ny.us'; Input16: #$2665'ny.us'; Expected: 'xn--ny-s0x.us'; ExpectedComponent: (Start: 0; Len: 13); ExpectedFamily: TFamily.NEUTRAL; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: #$F0#$91#$80#$93'.com'; Input16: #$D804#$DC13'.com'; Expected: 'xn--n00d.com'; ExpectedComponent: (Start: 0; Len: 12); ExpectedFamily: TFamily.NEUTRAL; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: #$D8#$82'.eg'; Input16: #$0602'.eg'; Expected: '%D8%82.eg'; ExpectedComponent: (Start: 0; Len: 9); ExpectedFamily: TFamily.BROKEN; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: #$E2#$82#$B7'.com'; Input16: #$20B7'.com'; Expected: 'xn--wzg.com'; ExpectedComponent: (Start: 0; Len: 11); ExpectedFamily: TFamily.NEUTRAL; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: 'bc'#$C8#$BA'.com'; Input16: 'bc'#$023A'.com'; Expected: 'xn--bc-is1a.com'; ExpectedComponent: (Start: 0; Len: 15); ExpectedFamily: TFamily.NEUTRAL; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: 'ab'#$EF#$BD#$83'.xyz'; Input16: 'ab'#$FF43'.xyz'; Expected: 'abc.xyz'; ExpectedComponent: (Start: 0; Len: 7); ExpectedFamily: TFamily.NEUTRAL; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: 'ab'#$F0#$9D#$9A#$8C'.xyz'; Input16: 'ab'#$D835#$DE8C'.xyz'; Expected: 'abc.xyz'; ExpectedComponent: (Start: 0; Len: 7); ExpectedFamily: TFamily.NEUTRAL; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: #$DE#$8B#$DE#$A8#$DE#$88#$DE#$AC#$DE#$80#$DE#$A8; Input16: #$078B#$07A8#$0788#$07AC#$0780#$07A8; Expected: 'xn--hqbpi0jcw'; ExpectedComponent: (Start: 0; Len: 13); ExpectedFamily: TFamily.NEUTRAL; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: #$D8#$AC#$D8#$A7#$D8#$B1'xyz'; Input16: #$062C#$0627#$0631'xyz'; Expected: '%D8%AC%D8%A7%D8%B1xyz'; ExpectedComponent: (Start: 0; Len: 21); ExpectedFamily: TFamily.BROKEN; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: #$D8#$AC#$D8#$A7#$D8#$B1'2'; Input16: #$062C#$0627#$0631'2'; Expected: 'xn--2-ymcov'; ExpectedComponent: (Start: 0; Len: 11); ExpectedFamily: TFamily.NEUTRAL; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: #$D8#$AC#$D8#$A7#$D8#$B1'xy2'; Input16: #$062C#$0627#$0631'xy2'; Expected: '%D8%AC%D8%A7%D8%B1xy2'; ExpectedComponent: (Start: 0; Len: 21); ExpectedFamily: TFamily.BROKEN; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: #$D8#$AC#$D8#$A7#$D8#$B1#$D9#$A2; Input16: #$062C#$0627#$0631#$0662; Expected: 'xn--mgbjq0r'; ExpectedComponent: (Start: 0; Len: 11); ExpectedFamily: TFamily.NEUTRAL; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: #$D8#$AC#$D8#$A7#$D8#$B1'xy'#$D9#$A2; Input16: #$062C#$0627#$0631'xy'#$0662; Expected: '%D8%AC%D8%A7%D8%B1xy%D9%A2'; ExpectedComponent: (Start: 0; Len: 26); ExpectedFamily: TFamily.BROKEN; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: #$D8#$AC#$D8#$A7#$D8#$B1'xy2'#$D9#$A2; Input16: #$062C#$0627#$0631'xy2'#$0662; Expected: '%D8%AC%D8%A7%D8%B1xy2%D9%A2'; ExpectedComponent: (Start: 0; Len: 27); ExpectedFamily: TFamily.BROKEN; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: #$E2#$83#$8F'.com'; Input16: #$20CF'.com'; Expected: '%E2%83%8F.com'; ExpectedComponent: (Start: 0; Len: 13); ExpectedFamily: TFamily.BROKEN; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: #$C2#$80'.com'; Input16: #$0080'.com'; Expected: '%C2%80.com'; ExpectedComponent: (Start: 0; Len: 10); ExpectedFamily: TFamily.BROKEN; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: '%E4%BD%A0%E5%A5%BD'#$E4#$BD#$A0#$E5#$A5#$BD; Input16: '%E4%BD%A0%E5%A5%BD'#$4F60#$597D; Expected: 'xn--6qqa088eba'; ExpectedComponent: (Start: 0; Len: 14); ExpectedFamily: TFamily.NEUTRAL; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: '%zz%66%a'; Input16: '%zz%66%a'; Expected: '%25zzf%25a'; ExpectedComponent: (Start: 0; Len: 10); ExpectedFamily: TFamily.BROKEN; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: '%25'; Input16: '%25'; Expected: '%25'; ExpectedComponent: (Start: 0; Len: 3); ExpectedFamily: TFamily.BROKEN; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: 'hello%00'; Input16: 'hello%00'; Expected: 'hello%00'; ExpectedComponent: (Start: 0; Len: 8); ExpectedFamily: TFamily.BROKEN; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: '%30%78%63%30%2e%30%32%35%30.01'; Input16: '%30%78%63%30%2e%30%32%35%30.01'; Expected: '192.168.0.1'; ExpectedComponent: (Start: 0; Len: 11); ExpectedFamily: TFamily.IPV4; ExpectedNumIpv4Components: 3; ExpectedAddressHex: 'C0A80001'),
    (Input8: '%30%78%63%30%2e%30%32%35%30.01%2e'; Input16: '%30%78%63%30%2e%30%32%35%30.01%2e'; Expected: '192.168.0.1'; ExpectedComponent: (Start: 0; Len: 11); ExpectedFamily: TFamily.IPV4; ExpectedNumIpv4Components: 3; ExpectedAddressHex: 'C0A80001'),
    (Input8: '%3g%78%63%30%2e%30%32%35%30%2E.01'; Input16: '%3g%78%63%30%2e%30%32%35%30%2E.01'; Expected: '%253gxc0.0250..01'; ExpectedComponent: (Start: 0; Len: 17); ExpectedFamily: TFamily.BROKEN; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: '192.168.0.1 hello'; Input16: '192.168.0.1 hello'; Expected: '192.168.0.1%20hello'; ExpectedComponent: (Start: 0; Len: 19); ExpectedFamily: TFamily.BROKEN; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: #$EF#$BC#$90'%Ef%bc'#$B8'%ef%Bd%83'#$EF#$BC#$90'%EF%BC%8E'#$EF#$BC#$90#$EF#$BC#$92#$EF#$BC#$95#$EF#$BC#$90#$EF#$BC'%8E'#$EF#$BC#$90#$EF#$BC#$91; Input16: #$FF10#$FF38#$FF43#$FF10#$FF0E#$FF10#$FF12#$FF15#$FF10#$FF0E#$FF10#$FF11; Expected: '192.168.0.1'; ExpectedComponent: (Start: 0; Len: 11); ExpectedFamily: TFamily.IPV4; ExpectedNumIpv4Components: 3; ExpectedAddressHex: 'C0A80001'),
    (Input8: '192.168.0.257'; Input16: '192.168.0.257'; Expected: '192.168.0.257'; ExpectedComponent: (Start: 0; Len: 13); ExpectedFamily: TFamily.BROKEN; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: '[google.com]'; Input16: '[google.com]'; Expected: '[google.com]'; ExpectedComponent: (Start: 0; Len: 12); ExpectedFamily: TFamily.BROKEN; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: #$D1#$82'('; Input16: #$0442'('; Expected: 'xn--(-8tb'; ExpectedComponent: (Start: 0; Len: 9); ExpectedFamily: TFamily.NEUTRAL; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: '12345678912345.de'; Input16: '12345678912345.de'; Expected: '12345678912345.de'; ExpectedComponent: (Start: 0; Len: 17); ExpectedFamily: TFamily.NEUTRAL; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: '1.12345678912345.de'; Input16: '1.12345678912345.de'; Expected: '1.12345678912345.de'; ExpectedComponent: (Start: 0; Len: 19); ExpectedFamily: TFamily.NEUTRAL; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: '12345678912345.12345678912345.de'; Input16: '12345678912345.12345678912345.de'; Expected: '12345678912345.12345678912345.de'; ExpectedComponent: (Start: 0; Len: 32); ExpectedFamily: TFamily.NEUTRAL; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: '1.2.0xB3A73CE5B59.de'; Input16: '1.2.0xB3A73CE5B59.de'; Expected: '1.2.0xb3a73ce5b59.de'; ExpectedComponent: (Start: 0; Len: 20); ExpectedFamily: TFamily.NEUTRAL; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: '12345678912345.0xde'; Input16: '12345678912345.0xde'; Expected: '12345678912345.0xde'; ExpectedComponent: (Start: 0; Len: 19); ExpectedFamily: TFamily.BROKEN; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: 'xn--m'#$C3#$BC'nchen'; Input16: 'xn--m'#$00FC'nchen'; Expected: 'xn--m%C3%BCnchen'; ExpectedComponent: (Start: 0; Len: 16); ExpectedFamily: TFamily.BROKEN; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''));

  { up to four numbers, also to the base 8 or 16, or something that only looks
    like them }
  IPv4Cases: array[0..75] of TIPAddressCase = (
    (Input8: ''; Input16: ''; Expected: ''; ExpectedComponent: (Start: 0; Len: -1); ExpectedFamily: TFamily.NEUTRAL; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: '.'; Input16: '.'; Expected: ''; ExpectedComponent: (Start: 0; Len: -1); ExpectedFamily: TFamily.NEUTRAL; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: '192.168.0.1'; Input16: '192.168.0.1'; Expected: '192.168.0.1'; ExpectedComponent: (Start: 0; Len: 11); ExpectedFamily: TFamily.IPV4; ExpectedNumIpv4Components: 4; ExpectedAddressHex: 'C0A80001'),
    (Input8: '0300.0250.00.01'; Input16: '0300.0250.00.01'; Expected: '192.168.0.1'; ExpectedComponent: (Start: 0; Len: 11); ExpectedFamily: TFamily.IPV4; ExpectedNumIpv4Components: 4; ExpectedAddressHex: 'C0A80001'),
    (Input8: '0xC0.0Xa8.0x0.0x1'; Input16: '0xC0.0Xa8.0x0.0x1'; Expected: '192.168.0.1'; ExpectedComponent: (Start: 0; Len: 11); ExpectedFamily: TFamily.IPV4; ExpectedNumIpv4Components: 4; ExpectedAddressHex: 'C0A80001'),
    (Input8: '192.168.9.com'; Input16: '192.168.9.com'; Expected: ''; ExpectedComponent: (Start: 0; Len: -1); ExpectedFamily: TFamily.NEUTRAL; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: '19a.168.0.1'; Input16: '19a.168.0.1'; Expected: ''; ExpectedComponent: (Start: 0; Len: -1); ExpectedFamily: TFamily.BROKEN; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: '19a.168.0.1.'; Input16: '19a.168.0.1.'; Expected: ''; ExpectedComponent: (Start: 0; Len: -1); ExpectedFamily: TFamily.BROKEN; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: '0308.0250.00.01'; Input16: '0308.0250.00.01'; Expected: ''; ExpectedComponent: (Start: 0; Len: -1); ExpectedFamily: TFamily.BROKEN; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: '0308.0250.00.01.'; Input16: '0308.0250.00.01.'; Expected: ''; ExpectedComponent: (Start: 0; Len: -1); ExpectedFamily: TFamily.BROKEN; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: '0xCG.0xA8.0x0.0x1'; Input16: '0xCG.0xA8.0x0.0x1'; Expected: ''; ExpectedComponent: (Start: 0; Len: -1); ExpectedFamily: TFamily.BROKEN; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: '0xCG.0xA8.0x0.0x1.'; Input16: '0xCG.0xA8.0x0.0x1.'; Expected: ''; ExpectedComponent: (Start: 0; Len: -1); ExpectedFamily: TFamily.BROKEN; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: '19.168.0.1a'; Input16: '19.168.0.1a'; Expected: ''; ExpectedComponent: (Start: 0; Len: -1); ExpectedFamily: TFamily.NEUTRAL; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: '0xC.0xA8.0x0.0x1G'; Input16: '0xC.0xA8.0x0.0x1G'; Expected: ''; ExpectedComponent: (Start: 0; Len: -1); ExpectedFamily: TFamily.NEUTRAL; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: '19a.168.0.1..'; Input16: '19a.168.0.1..'; Expected: ''; ExpectedComponent: (Start: 0; Len: -1); ExpectedFamily: TFamily.NEUTRAL; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: '0308.0250.00.01..'; Input16: '0308.0250.00.01..'; Expected: ''; ExpectedComponent: (Start: 0; Len: -1); ExpectedFamily: TFamily.NEUTRAL; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: '0xCG.0xA8.0x0.0x1..'; Input16: '0xCG.0xA8.0x0.0x1..'; Expected: ''; ExpectedComponent: (Start: 0; Len: -1); ExpectedFamily: TFamily.NEUTRAL; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: '1.2.3.08'; Input16: '1.2.3.08'; Expected: ''; ExpectedComponent: (Start: 0; Len: -1); ExpectedFamily: TFamily.BROKEN; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: '1.2.3.08.'; Input16: '1.2.3.08.'; Expected: ''; ExpectedComponent: (Start: 0; Len: -1); ExpectedFamily: TFamily.BROKEN; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: '192'; Input16: '192'; Expected: '0.0.0.192'; ExpectedComponent: (Start: 0; Len: 9); ExpectedFamily: TFamily.IPV4; ExpectedNumIpv4Components: 1; ExpectedAddressHex: '000000C0'),
    (Input8: '0xC0a80001'; Input16: '0xC0a80001'; Expected: '192.168.0.1'; ExpectedComponent: (Start: 0; Len: 11); ExpectedFamily: TFamily.IPV4; ExpectedNumIpv4Components: 1; ExpectedAddressHex: 'C0A80001'),
    (Input8: '030052000001'; Input16: '030052000001'; Expected: '192.168.0.1'; ExpectedComponent: (Start: 0; Len: 11); ExpectedFamily: TFamily.IPV4; ExpectedNumIpv4Components: 1; ExpectedAddressHex: 'C0A80001'),
    (Input8: '000030052000001'; Input16: '000030052000001'; Expected: '192.168.0.1'; ExpectedComponent: (Start: 0; Len: 11); ExpectedFamily: TFamily.IPV4; ExpectedNumIpv4Components: 1; ExpectedAddressHex: 'C0A80001'),
    (Input8: '192.168'; Input16: '192.168'; Expected: '192.0.0.168'; ExpectedComponent: (Start: 0; Len: 11); ExpectedFamily: TFamily.IPV4; ExpectedNumIpv4Components: 2; ExpectedAddressHex: 'C00000A8'),
    (Input8: '192.0x00A80001'; Input16: '192.0x000A80001'; Expected: '192.168.0.1'; ExpectedComponent: (Start: 0; Len: 11); ExpectedFamily: TFamily.IPV4; ExpectedNumIpv4Components: 2; ExpectedAddressHex: 'C0A80001'),
    (Input8: '0xc0.052000001'; Input16: '0xc0.052000001'; Expected: '192.168.0.1'; ExpectedComponent: (Start: 0; Len: 11); ExpectedFamily: TFamily.IPV4; ExpectedNumIpv4Components: 2; ExpectedAddressHex: 'C0A80001'),
    (Input8: '192.168.1'; Input16: '192.168.1'; Expected: '192.168.0.1'; ExpectedComponent: (Start: 0; Len: 11); ExpectedFamily: TFamily.IPV4; ExpectedNumIpv4Components: 3; ExpectedAddressHex: 'C0A80001'),
    (Input8: '192.168.0.0.1'; Input16: '192.168.0.0.1'; Expected: ''; ExpectedComponent: (Start: 0; Len: -1); ExpectedFamily: TFamily.BROKEN; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: '192.168.0.1.'; Input16: '192.168.0.1.'; Expected: '192.168.0.1'; ExpectedComponent: (Start: 0; Len: 11); ExpectedFamily: TFamily.IPV4; ExpectedNumIpv4Components: 4; ExpectedAddressHex: 'C0A80001'),
    (Input8: '192.168.0.1. hello'; Input16: '192.168.0.1. hello'; Expected: ''; ExpectedComponent: (Start: 0; Len: -1); ExpectedFamily: TFamily.NEUTRAL; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: '192.168.0.1..'; Input16: '192.168.0.1..'; Expected: ''; ExpectedComponent: (Start: 0; Len: -1); ExpectedFamily: TFamily.NEUTRAL; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: '192.168..1'; Input16: '192.168..1'; Expected: ''; ExpectedComponent: (Start: 0; Len: -1); ExpectedFamily: TFamily.BROKEN; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: '192.168..1.'; Input16: '192.168..1.'; Expected: ''; ExpectedComponent: (Start: 0; Len: -1); ExpectedFamily: TFamily.BROKEN; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: '0x100.0'; Input16: '0x100.0'; Expected: ''; ExpectedComponent: (Start: 0; Len: -1); ExpectedFamily: TFamily.BROKEN; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: '0x100.0.0'; Input16: '0x100.0.0'; Expected: ''; ExpectedComponent: (Start: 0; Len: -1); ExpectedFamily: TFamily.BROKEN; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: '0x100.0.0.0'; Input16: '0x100.0.0.0'; Expected: ''; ExpectedComponent: (Start: 0; Len: -1); ExpectedFamily: TFamily.BROKEN; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: '0.0x100.0.0'; Input16: '0.0x100.0.0'; Expected: ''; ExpectedComponent: (Start: 0; Len: -1); ExpectedFamily: TFamily.BROKEN; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: '0.0.0x100.0'; Input16: '0.0.0x100.0'; Expected: ''; ExpectedComponent: (Start: 0; Len: -1); ExpectedFamily: TFamily.BROKEN; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: '0.0.0.0x100'; Input16: '0.0.0.0x100'; Expected: ''; ExpectedComponent: (Start: 0; Len: -1); ExpectedFamily: TFamily.BROKEN; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: '0.0.0x10000'; Input16: '0.0.0x10000'; Expected: ''; ExpectedComponent: (Start: 0; Len: -1); ExpectedFamily: TFamily.BROKEN; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: '0.0x1000000'; Input16: '0.0x1000000'; Expected: ''; ExpectedComponent: (Start: 0; Len: -1); ExpectedFamily: TFamily.BROKEN; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: '0x100000000'; Input16: '0x100000000'; Expected: ''; ExpectedComponent: (Start: 0; Len: -1); ExpectedFamily: TFamily.BROKEN; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: '0xFF.0'; Input16: '0xFF.0'; Expected: '255.0.0.0'; ExpectedComponent: (Start: 0; Len: 9); ExpectedFamily: TFamily.IPV4; ExpectedNumIpv4Components: 2; ExpectedAddressHex: 'FF000000'),
    (Input8: '0xFF.0.0'; Input16: '0xFF.0.0'; Expected: '255.0.0.0'; ExpectedComponent: (Start: 0; Len: 9); ExpectedFamily: TFamily.IPV4; ExpectedNumIpv4Components: 3; ExpectedAddressHex: 'FF000000'),
    (Input8: '0xFF.0.0.0'; Input16: '0xFF.0.0.0'; Expected: '255.0.0.0'; ExpectedComponent: (Start: 0; Len: 9); ExpectedFamily: TFamily.IPV4; ExpectedNumIpv4Components: 4; ExpectedAddressHex: 'FF000000'),
    (Input8: '0.0xFF.0.0'; Input16: '0.0xFF.0.0'; Expected: '0.255.0.0'; ExpectedComponent: (Start: 0; Len: 9); ExpectedFamily: TFamily.IPV4; ExpectedNumIpv4Components: 4; ExpectedAddressHex: '00FF0000'),
    (Input8: '0.0.0xFF.0'; Input16: '0.0.0xFF.0'; Expected: '0.0.255.0'; ExpectedComponent: (Start: 0; Len: 9); ExpectedFamily: TFamily.IPV4; ExpectedNumIpv4Components: 4; ExpectedAddressHex: '0000FF00'),
    (Input8: '0.0.0.0xFF'; Input16: '0.0.0.0xFF'; Expected: '0.0.0.255'; ExpectedComponent: (Start: 0; Len: 9); ExpectedFamily: TFamily.IPV4; ExpectedNumIpv4Components: 4; ExpectedAddressHex: '000000FF'),
    (Input8: '0.0.0xFFFF'; Input16: '0.0.0xFFFF'; Expected: '0.0.255.255'; ExpectedComponent: (Start: 0; Len: 11); ExpectedFamily: TFamily.IPV4; ExpectedNumIpv4Components: 3; ExpectedAddressHex: '0000FFFF'),
    (Input8: '0.0xFFFFFF'; Input16: '0.0xFFFFFF'; Expected: '0.255.255.255'; ExpectedComponent: (Start: 0; Len: 13); ExpectedFamily: TFamily.IPV4; ExpectedNumIpv4Components: 2; ExpectedAddressHex: '00FFFFFF'),
    (Input8: '0xFFFFFFFF'; Input16: '0xFFFFFFFF'; Expected: '255.255.255.255'; ExpectedComponent: (Start: 0; Len: 15); ExpectedFamily: TFamily.IPV4; ExpectedNumIpv4Components: 1; ExpectedAddressHex: 'FFFFFFFF'),
    (Input8: '276.256.0xf1a2.077777'; Input16: '276.256.0xf1a2.077777'; Expected: ''; ExpectedComponent: (Start: 0; Len: -1); ExpectedFamily: TFamily.BROKEN; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: '192.168.0.257'; Input16: '192.168.0.257'; Expected: ''; ExpectedComponent: (Start: 0; Len: -1); ExpectedFamily: TFamily.BROKEN; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: '192.168.0xa20001'; Input16: '192.168.0xa20001'; Expected: ''; ExpectedComponent: (Start: 0; Len: -1); ExpectedFamily: TFamily.BROKEN; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: '192.015052000001'; Input16: '192.015052000001'; Expected: ''; ExpectedComponent: (Start: 0; Len: -1); ExpectedFamily: TFamily.BROKEN; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: '0X12C0a80001'; Input16: '0X12C0a80001'; Expected: ''; ExpectedComponent: (Start: 0; Len: -1); ExpectedFamily: TFamily.BROKEN; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: '276.1.2'; Input16: '276.1.2'; Expected: ''; ExpectedComponent: (Start: 0; Len: -1); ExpectedFamily: TFamily.BROKEN; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: '255.255.255.255.255'; Input16: '255.255.255.255.255'; Expected: ''; ExpectedComponent: (Start: 0; Len: -1); ExpectedFamily: TFamily.BROKEN; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: '256.256.256.256.256'; Input16: '256.256.256.256.256'; Expected: ''; ExpectedComponent: (Start: 0; Len: -1); ExpectedFamily: TFamily.BROKEN; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: '192.168.0.1 hello'; Input16: '192.168.0.1 hello'; Expected: ''; ExpectedComponent: (Start: 0; Len: -1); ExpectedFamily: TFamily.NEUTRAL; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: '0000000000000300.0x00000000000000fF.00000000000000001'; Input16: '0000000000000300.0x00000000000000fF.00000000000000001'; Expected: '192.255.0.1'; ExpectedComponent: (Start: 0; Len: 11); ExpectedFamily: TFamily.IPV4; ExpectedNumIpv4Components: 3; ExpectedAddressHex: 'C0FF0001'),
    (Input8: '0000000000000300.0xffffffffFFFFFFFF.3022415481470977'; Input16: '0000000000000300.0xffffffffFFFFFFFF.3022415481470977'; Expected: ''; ExpectedComponent: (Start: 0; Len: 11); ExpectedFamily: TFamily.BROKEN; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: '00000000000000000001'; Input16: '00000000000000000001'; Expected: '0.0.0.1'; ExpectedComponent: (Start: 0; Len: 7); ExpectedFamily: TFamily.IPV4; ExpectedNumIpv4Components: 1; ExpectedAddressHex: '00000001'),
    (Input8: '0000000000000000100000000000000001'; Input16: '0000000000000000100000000000000001'; Expected: ''; ExpectedComponent: (Start: 0; Len: -1); ExpectedFamily: TFamily.BROKEN; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: '0.0.0.000000000000000000z'; Input16: '0.0.0.000000000000000000z'; Expected: ''; ExpectedComponent: (Start: 0; Len: -1); ExpectedFamily: TFamily.NEUTRAL; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: '0.0.0.100000000000000000z'; Input16: '0.0.0.100000000000000000z'; Expected: ''; ExpectedComponent: (Start: 0; Len: -1); ExpectedFamily: TFamily.NEUTRAL; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: '0.00.0x.0x0'; Input16: '0.00.0x.0x0'; Expected: '0.0.0.0'; ExpectedComponent: (Start: 0; Len: 7); ExpectedFamily: TFamily.IPV4; ExpectedNumIpv4Components: 4; ExpectedAddressHex: '00000000'),
    (Input8: '1.2.3.'#$F0#$9F#$92#$A9; Input16: '1.2.3.'#$D83D#$DCA9; Expected: ''; ExpectedComponent: (Start: 0; Len: -1); ExpectedFamily: TFamily.NEUTRAL; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: '1.2.3.4'#$F0#$9F#$92#$A9; Input16: '1.2.3.4'#$D83D#$DCA9; Expected: ''; ExpectedComponent: (Start: 0; Len: -1); ExpectedFamily: TFamily.NEUTRAL; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: '1.2.3.0x'#$F0#$9F#$92#$A9; Input16: '1.2.3.0x'#$D83D#$DCA9; Expected: ''; ExpectedComponent: (Start: 0; Len: -1); ExpectedFamily: TFamily.NEUTRAL; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: '1.2.3.0'#$F0#$9F#$92#$A9; Input16: '1.2.3.0'#$D83D#$DCA9; Expected: ''; ExpectedComponent: (Start: 0; Len: -1); ExpectedFamily: TFamily.NEUTRAL; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: '1.2.'#$F0#$9F#$92#$A9'.4'; Input16: '1.2.'#$D83D#$DCA9'.4'; Expected: ''; ExpectedComponent: (Start: 0; Len: -1); ExpectedFamily: TFamily.BROKEN; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: '1.2.3'#$F0#$9F#$92#$A9'.4'; Input16: '1.2.3'#$D83D#$DCA9'.4'; Expected: ''; ExpectedComponent: (Start: 0; Len: -1); ExpectedFamily: TFamily.BROKEN; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: '1.2.0x'#$F0#$9F#$92#$A9'.4'; Input16: '1.2.0x'#$D83D#$DCA9'.4'; Expected: ''; ExpectedComponent: (Start: 0; Len: -1); ExpectedFamily: TFamily.BROKEN; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: '1.2.0'#$F0#$9F#$92#$A9'.4'; Input16: '1.2.0'#$D83D#$DCA9'.4'; Expected: ''; ExpectedComponent: (Start: 0; Len: -1); ExpectedFamily: TFamily.BROKEN; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: #$F0#$9F#$92#$A9'.2.3.4'; Input16: #$D83D#$DCA9'.2.3.4'; Expected: ''; ExpectedComponent: (Start: 0; Len: -1); ExpectedFamily: TFamily.BROKEN; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''));

  { in square brackets; the longest row of zeroes is left out }
  IPv6Cases: array[0..51] of TIPAddressCase = (
    (Input8: ''; Input16: ''; Expected: ''; ExpectedComponent: (Start: 0; Len: -1); ExpectedFamily: TFamily.NEUTRAL; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: ':'; Input16: ':'; Expected: ''; ExpectedComponent: (Start: 0; Len: -1); ExpectedFamily: TFamily.BROKEN; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: '['; Input16: '['; Expected: ''; ExpectedComponent: (Start: 0; Len: -1); ExpectedFamily: TFamily.BROKEN; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: '[:'; Input16: '[:'; Expected: ''; ExpectedComponent: (Start: 0; Len: -1); ExpectedFamily: TFamily.BROKEN; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: ']'; Input16: ']'; Expected: ''; ExpectedComponent: (Start: 0; Len: -1); ExpectedFamily: TFamily.BROKEN; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: ':]'; Input16: ':]'; Expected: ''; ExpectedComponent: (Start: 0; Len: -1); ExpectedFamily: TFamily.BROKEN; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: '[]'; Input16: '[]'; Expected: ''; ExpectedComponent: (Start: 0; Len: -1); ExpectedFamily: TFamily.BROKEN; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: '[:]'; Input16: '[:]'; Expected: ''; ExpectedComponent: (Start: 0; Len: -1); ExpectedFamily: TFamily.BROKEN; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: '2001:db8::1'; Input16: '2001:db8::1'; Expected: ''; ExpectedComponent: (Start: 0; Len: -1); ExpectedFamily: TFamily.BROKEN; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: '[2001:db8::1'; Input16: '[2001:db8::1'; Expected: ''; ExpectedComponent: (Start: 0; Len: -1); ExpectedFamily: TFamily.BROKEN; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: '2001:db8::1]'; Input16: '2001:db8::1]'; Expected: ''; ExpectedComponent: (Start: 0; Len: -1); ExpectedFamily: TFamily.BROKEN; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: '[::]'; Input16: '[::]'; Expected: '[::]'; ExpectedComponent: (Start: 0; Len: 4); ExpectedFamily: TFamily.IPV6; ExpectedNumIpv4Components: -1; ExpectedAddressHex: '00000000000000000000000000000000'),
    (Input8: '[::1]'; Input16: '[::1]'; Expected: '[::1]'; ExpectedComponent: (Start: 0; Len: 5); ExpectedFamily: TFamily.IPV6; ExpectedNumIpv4Components: -1; ExpectedAddressHex: '00000000000000000000000000000001'),
    (Input8: '[1::]'; Input16: '[1::]'; Expected: '[1::]'; ExpectedComponent: (Start: 0; Len: 5); ExpectedFamily: TFamily.IPV6; ExpectedNumIpv4Components: -1; ExpectedAddressHex: '00010000000000000000000000000000'),
    (Input8: '[000:01:02:003:004:5:6:007]'; Input16: '[000:01:02:003:004:5:6:007]'; Expected: '[0:1:2:3:4:5:6:7]'; ExpectedComponent: (Start: 0; Len: 17); ExpectedFamily: TFamily.IPV6; ExpectedNumIpv4Components: -1; ExpectedAddressHex: '00000001000200030004000500060007'),
    (Input8: '[A:b:c:DE:fF:0:1:aC]'; Input16: '[A:b:c:DE:fF:0:1:aC]'; Expected: '[a:b:c:de:ff:0:1:ac]'; ExpectedComponent: (Start: 0; Len: 20); ExpectedFamily: TFamily.IPV6; ExpectedNumIpv4Components: -1; ExpectedAddressHex: '000A000B000C00DE00FF0000000100AC'),
    (Input8: '[1:0:0:2::3:0]'; Input16: '[1:0:0:2::3:0]'; Expected: '[1::2:0:0:3:0]'; ExpectedComponent: (Start: 0; Len: 14); ExpectedFamily: TFamily.IPV6; ExpectedNumIpv4Components: -1; ExpectedAddressHex: '00010000000000020000000000030000'),
    (Input8: '[1::2:0:0:3:0]'; Input16: '[1::2:0:0:3:0]'; Expected: '[1::2:0:0:3:0]'; ExpectedComponent: (Start: 0; Len: 14); ExpectedFamily: TFamily.IPV6; ExpectedNumIpv4Components: -1; ExpectedAddressHex: '00010000000000020000000000030000'),
    (Input8: '[::192.168.0.1]'; Input16: '[::192.168.0.1]'; Expected: '[::c0a8:1]'; ExpectedComponent: (Start: 0; Len: 10); ExpectedFamily: TFamily.IPV6; ExpectedNumIpv4Components: -1; ExpectedAddressHex: '000000000000000000000000C0A80001'),
    (Input8: '[::ffff:192.168.0.1]'; Input16: '[::ffff:192.168.0.1]'; Expected: '[::ffff:c0a8:1]'; ExpectedComponent: (Start: 0; Len: 15); ExpectedFamily: TFamily.IPV6; ExpectedNumIpv4Components: -1; ExpectedAddressHex: '00000000000000000000FFFFC0A80001'),
    (Input8: '[::eeee:192.168.0.1]'; Input16: '[::eeee:192.168.0.1]'; Expected: '[::eeee:c0a8:1]'; ExpectedComponent: (Start: 0; Len: 15); ExpectedFamily: TFamily.IPV6; ExpectedNumIpv4Components: -1; ExpectedAddressHex: '00000000000000000000EEEEC0A80001'),
    (Input8: '[2001::192.168.0.1]'; Input16: '[2001::192.168.0.1]'; Expected: '[2001::c0a8:1]'; ExpectedComponent: (Start: 0; Len: 14); ExpectedFamily: TFamily.IPV6; ExpectedNumIpv4Components: -1; ExpectedAddressHex: '200100000000000000000000C0A80001'),
    (Input8: '[1:2:192.168.0.1:5:6]'; Input16: '[1:2:192.168.0.1:5:6]'; Expected: ''; ExpectedComponent: (Start: 0; Len: -1); ExpectedFamily: TFamily.BROKEN; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: '[::ffff:192.1.2]'; Input16: '[::ffff:192.1.2]'; Expected: '[::ffff:c001:2]'; ExpectedComponent: (Start: 0; Len: -1); ExpectedFamily: TFamily.BROKEN; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: '[::ffff:192.1]'; Input16: '[::ffff:192.1]'; Expected: '[::ffff:c000:1]'; ExpectedComponent: (Start: 0; Len: -1); ExpectedFamily: TFamily.BROKEN; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: '[::ffff:192.1.2.3.4]'; Input16: '[::ffff:192.1.2.3.4]'; Expected: ''; ExpectedComponent: (Start: 0; Len: -1); ExpectedFamily: TFamily.BROKEN; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: '[::ffff:0xC0.0Xa8.0x0.0x1]'; Input16: '[::ffff:0xC0.0Xa8.0x0.0x1]'; Expected: '[::ffff:c0a8:1]'; ExpectedComponent: (Start: 0; Len: 15); ExpectedFamily: TFamily.IPV6; ExpectedNumIpv4Components: -1; ExpectedAddressHex: '00000000000000000000FFFFC0A80001'),
    (Input8: '[0:0::0:0:8]'; Input16: '[0:0::0:0:8]'; Expected: '[::8]'; ExpectedComponent: (Start: 0; Len: 5); ExpectedFamily: TFamily.IPV6; ExpectedNumIpv4Components: -1; ExpectedAddressHex: '00000000000000000000000000000008'),
    (Input8: '[2001:db8::1]'; Input16: '[2001:db8::1]'; Expected: '[2001:db8::1]'; ExpectedComponent: (Start: 0; Len: 13); ExpectedFamily: TFamily.IPV6; ExpectedNumIpv4Components: -1; ExpectedAddressHex: '20010DB8000000000000000000000001'),
    (Input8: '[2001::db8::1]'; Input16: '[2001::db8::1]'; Expected: ''; ExpectedComponent: (Start: 0; Len: -1); ExpectedFamily: TFamily.BROKEN; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: '[2001:db8:::1]'; Input16: '[2001:db8:::1]'; Expected: ''; ExpectedComponent: (Start: 0; Len: -1); ExpectedFamily: TFamily.BROKEN; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: '[:::]'; Input16: '[:::]'; Expected: ''; ExpectedComponent: (Start: 0; Len: -1); ExpectedFamily: TFamily.BROKEN; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: '[2001::.com]'; Input16: '[2001::.com]'; Expected: ''; ExpectedComponent: (Start: 0; Len: -1); ExpectedFamily: TFamily.BROKEN; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: '[::192.168.0.0.1]'; Input16: '[::192.168.0.0.1]'; Expected: ''; ExpectedComponent: (Start: 0; Len: -1); ExpectedFamily: TFamily.BROKEN; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: '[::ffff:192.168.0.0.1]'; Input16: '[::ffff:192.168.0.0.1]'; Expected: ''; ExpectedComponent: (Start: 0; Len: -1); ExpectedFamily: TFamily.BROKEN; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: '[1:2:3:4:5:6:7:8:9]'; Input16: '[1:2:3:4:5:6:7:8:9]'; Expected: ''; ExpectedComponent: (Start: 0; Len: -1); ExpectedFamily: TFamily.BROKEN; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: '[0:0:0:0:0:0:0:192.168.0.1]'; Input16: '[0:0:0:0:0:0:0:192.168.0.1]'; Expected: ''; ExpectedComponent: (Start: 0; Len: -1); ExpectedFamily: TFamily.BROKEN; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: '[1:2:3:4:5:6::192.168.0.1]'; Input16: '[1:2:3:4:5:6::192.168.0.1]'; Expected: ''; ExpectedComponent: (Start: 0; Len: -1); ExpectedFamily: TFamily.BROKEN; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: '[1:2:3:4:5:6::8]'; Input16: '[1:2:3:4:5:6::8]'; Expected: '[1:2:3:4:5:6:0:8]'; ExpectedComponent: (Start: 0; Len: 17); ExpectedFamily: TFamily.IPV6; ExpectedNumIpv4Components: -1; ExpectedAddressHex: '00010002000300040005000600000008'),
    (Input8: '[1:2:3:4:5:6:7:8:]'; Input16: '[1:2:3:4:5:6:7:8:]'; Expected: ''; ExpectedComponent: (Start: 0; Len: -1); ExpectedFamily: TFamily.BROKEN; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: '[1:2:3:4:5:6:192.168.0.1:]'; Input16: '[1:2:3:4:5:6:192.168.0.1:]'; Expected: ''; ExpectedComponent: (Start: 0; Len: -1); ExpectedFamily: TFamily.BROKEN; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: '[-1:2:3:4:5:6:7:8]'; Input16: '[-1:2:3:4:5:6:7:8]'; Expected: ''; ExpectedComponent: (Start: 0; Len: -1); ExpectedFamily: TFamily.BROKEN; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: '[1::%1]'; Input16: '[1::%1]'; Expected: ''; ExpectedComponent: (Start: 0; Len: -1); ExpectedFamily: TFamily.BROKEN; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: '[1::%eth0]'; Input16: '[1::%eth0]'; Expected: ''; ExpectedComponent: (Start: 0; Len: -1); ExpectedFamily: TFamily.BROKEN; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: '[1::%]'; Input16: '[1::%]'; Expected: ''; ExpectedComponent: (Start: 0; Len: -1); ExpectedFamily: TFamily.BROKEN; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: '[%]'; Input16: '[%]'; Expected: ''; ExpectedComponent: (Start: 0; Len: -1); ExpectedFamily: TFamily.BROKEN; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: '[::%:]'; Input16: '[::%:]'; Expected: ''; ExpectedComponent: (Start: 0; Len: -1); ExpectedFamily: TFamily.BROKEN; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: '[:0:0::0:0:8]'; Input16: '[:0:0::0:0:8]'; Expected: ''; ExpectedComponent: (Start: 0; Len: -1); ExpectedFamily: TFamily.BROKEN; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: '[0:0::0:0:8:]'; Input16: '[0:0::0:0:8:]'; Expected: ''; ExpectedComponent: (Start: 0; Len: -1); ExpectedFamily: TFamily.BROKEN; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: '[:0:0::0:0:8:]'; Input16: '[:0:0::0:0:8:]'; Expected: ''; ExpectedComponent: (Start: 0; Len: -1); ExpectedFamily: TFamily.BROKEN; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: '[::192.168..1]'; Input16: '[::192.168..1]'; Expected: ''; ExpectedComponent: (Start: 0; Len: -1); ExpectedFamily: TFamily.BROKEN; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: '[::1 hello]'; Input16: '[::1 hello]'; Expected: ''; ExpectedComponent: (Start: 0; Len: -1); ExpectedFamily: TFamily.BROKEN; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''));

  { a name and a password in front of the host }
  UserInfoCases: array[0..8] of TUserComponentCase = (
    (Input: 'http://user:pass@host.com/'; Expected: 'user:pass@'; ExpectedUsername: (Start: 0; Len: 4); ExpectedPassword: (Start: 5; Len: 4); ExpectedSuccess: true),
    (Input: 'http://@host.com/'; Expected: ''; ExpectedUsername: (Start: 0; Len: -1); ExpectedPassword: (Start: 0; Len: -1); ExpectedSuccess: true),
    (Input: 'http://:@host.com/'; Expected: ''; ExpectedUsername: (Start: 0; Len: -1); ExpectedPassword: (Start: 0; Len: -1); ExpectedSuccess: true),
    (Input: 'http://foo:@host.com/'; Expected: 'foo@'; ExpectedUsername: (Start: 0; Len: 3); ExpectedPassword: (Start: 0; Len: -1); ExpectedSuccess: true),
    (Input: 'http://:foo@host.com/'; Expected: ':foo@'; ExpectedUsername: (Start: 0; Len: 0); ExpectedPassword: (Start: 1; Len: 3); ExpectedSuccess: true),
    (Input: 'http://^ :$'#9'@host.com/'; Expected: '%5E%20:$%09@'; ExpectedUsername: (Start: 0; Len: 6); ExpectedPassword: (Start: 7; Len: 4); ExpectedSuccess: true),
    (Input: 'http://user:pass@/'; Expected: 'user:pass@'; ExpectedUsername: (Start: 0; Len: 4); ExpectedPassword: (Start: 5; Len: 4); ExpectedSuccess: true),
    (Input: 'http://%2540:bar@domain.com/'; Expected: '%2540:bar@'; ExpectedUsername: (Start: 0; Len: 5); ExpectedPassword: (Start: 6; Len: 3); ExpectedSuccess: true),
    (Input: 'ftp://me\mydomain:pass@foo.com/'; Expected: ''; ExpectedUsername: (Start: 0; Len: -1); ExpectedPassword: (Start: 0; Len: -1); ExpectedSuccess: true));

  { the port that everybody expects is left out }
  PortCases: array[0..4] of TPortCase = (
    (Input: 'as df'; DefaultPort: 80; Expected: ':as%20df'; ExpectedComponent: (Start: 1; Len: 7); ExpectedSuccess: false),
    (Input: '-2'; DefaultPort: 80; Expected: ':-2'; ExpectedComponent: (Start: 1; Len: 2); ExpectedSuccess: false),
    (Input: '80'; DefaultPort: 80; Expected: ''; ExpectedComponent: (Start: 0; Len: -1); ExpectedSuccess: true),
    (Input: '8080'; DefaultPort: 80; Expected: ':8080'; ExpectedComponent: (Start: 1; Len: 4); ExpectedSuccess: true),
    (Input: '80'; DefaultPort: PORT_UNSPECIFIED; Expected: ':80'; ExpectedComponent: (Start: 1; Len: 2); ExpectedSuccess: true));

  { with dots that go up a folder, and with characters that must be written as
    numbers }
  CommonPathCases: array[0..43] of TDualComponentCase = (
    (Input8: '/././foo'; Input16: '/././foo'; Expected: '/foo'; ExpectedComponent: (Start: 0; Len: 4); ExpectedSuccess: true),
    (Input8: '/./.foo'; Input16: '/./.foo'; Expected: '/.foo'; ExpectedComponent: (Start: 0; Len: 5); ExpectedSuccess: true),
    (Input8: '/foo/.'; Input16: '/foo/.'; Expected: '/foo/'; ExpectedComponent: (Start: 0; Len: 5); ExpectedSuccess: true),
    (Input8: '/foo/./'; Input16: '/foo/./'; Expected: '/foo/'; ExpectedComponent: (Start: 0; Len: 5); ExpectedSuccess: true),
    (Input8: '/foo/bar/..'; Input16: '/foo/bar/..'; Expected: '/foo/'; ExpectedComponent: (Start: 0; Len: 5); ExpectedSuccess: true),
    (Input8: '/foo/bar/../'; Input16: '/foo/bar/../'; Expected: '/foo/'; ExpectedComponent: (Start: 0; Len: 5); ExpectedSuccess: true),
    (Input8: '/foo/..bar'; Input16: '/foo/..bar'; Expected: '/foo/..bar'; ExpectedComponent: (Start: 0; Len: 10); ExpectedSuccess: true),
    (Input8: '/foo/bar/../ton'; Input16: '/foo/bar/../ton'; Expected: '/foo/ton'; ExpectedComponent: (Start: 0; Len: 8); ExpectedSuccess: true),
    (Input8: '/foo/bar/../ton/../../a'; Input16: '/foo/bar/../ton/../../a'; Expected: '/a'; ExpectedComponent: (Start: 0; Len: 2); ExpectedSuccess: true),
    (Input8: '/foo/../../..'; Input16: '/foo/../../..'; Expected: '/'; ExpectedComponent: (Start: 0; Len: 1); ExpectedSuccess: true),
    (Input8: '/foo/../../../ton'; Input16: '/foo/../../../ton'; Expected: '/ton'; ExpectedComponent: (Start: 0; Len: 4); ExpectedSuccess: true),
    (Input8: '/foo/%2e'; Input16: '/foo/%2e'; Expected: '/foo/'; ExpectedComponent: (Start: 0; Len: 5); ExpectedSuccess: true),
    (Input8: '/foo/%2e%2'; Input16: '/foo/%2e%2'; Expected: '/foo/%2e%2'; ExpectedComponent: (Start: 0; Len: 10); ExpectedSuccess: true),
    (Input8: '/foo/%2e./%2e%2e/.%2e/%2e.bar'; Input16: '/foo/%2e./%2e%2e/.%2e/%2e.bar'; Expected: '/%2e.bar'; ExpectedComponent: (Start: 0; Len: 8); ExpectedSuccess: true),
    (Input8: '/foo%2Ebar'; Input16: '/foo%2Ebar'; Expected: '/foo%2Ebar'; ExpectedComponent: (Start: 0; Len: 10); ExpectedSuccess: true),
    (Input8: '/foo%2ehtml'; Input16: '/foo%2ehtml'; Expected: '/foo%2ehtml'; ExpectedComponent: (Start: 0; Len: 11); ExpectedSuccess: true),
    (Input8: '////../..'; Input16: '////../..'; Expected: '//'; ExpectedComponent: (Start: 0; Len: 2); ExpectedSuccess: true),
    (Input8: '/foo'; Input16: '/foo'; Expected: '/foo'; ExpectedComponent: (Start: 0; Len: 4); ExpectedSuccess: true),
    (Input8: '/%20foo'; Input16: '/%20foo'; Expected: '/%20foo'; ExpectedComponent: (Start: 0; Len: 7); ExpectedSuccess: true),
    (Input8: '/foo%'; Input16: '/foo%'; Expected: '/foo%'; ExpectedComponent: (Start: 0; Len: 5); ExpectedSuccess: true),
    (Input8: '/foo%2'; Input16: '/foo%2'; Expected: '/foo%2'; ExpectedComponent: (Start: 0; Len: 6); ExpectedSuccess: true),
    (Input8: '/foo%2zbar'; Input16: '/foo%2zbar'; Expected: '/foo%2zbar'; ExpectedComponent: (Start: 0; Len: 10); ExpectedSuccess: true),
    (Input8: '/foo%2'#$C2#$A9'zbar'; Input16: nil; Expected: '/foo%2%C2%A9zbar'; ExpectedComponent: (Start: 0; Len: 16); ExpectedSuccess: true),
    (Input8: nil; Input16: '/foo%2'#$00C2#$00A9'zbar'; Expected: '/foo%2%C3%82%C2%A9zbar'; ExpectedComponent: (Start: 0; Len: 22); ExpectedSuccess: true),
    (Input8: '/foo%41%7a'; Input16: '/foo%41%7a'; Expected: '/foo%41%7a'; ExpectedComponent: (Start: 0; Len: 10); ExpectedSuccess: true),
    (Input8: '/foo'#9#$91'%91'; Input16: nil; Expected: '/foo%09%91%91'; ExpectedComponent: (Start: 0; Len: 13); ExpectedSuccess: true),
    (Input8: nil; Input16: '/foo'#9#$0091'%91'; Expected: '/foo%09%C2%91%91'; ExpectedComponent: (Start: 0; Len: 16); ExpectedSuccess: true),
    (Input8: '/foo%00%51'; Input16: '/foo%00%51'; Expected: '/foo%00%51'; ExpectedComponent: (Start: 0; Len: 10); ExpectedSuccess: true),
    (Input8: '/(%28:%3A%29)'; Input16: '/(%28:%3A%29)'; Expected: '/(%28:%3A%29)'; ExpectedComponent: (Start: 0; Len: 13); ExpectedSuccess: true),
    (Input8: '/%3A%3a%3C%3c'; Input16: '/%3A%3a%3C%3c'; Expected: '/%3A%3a%3C%3c'; ExpectedComponent: (Start: 0; Len: 13); ExpectedSuccess: true),
    (Input8: '/foo'#9'bar'; Input16: '/foo'#9'bar'; Expected: '/foo%09bar'; ExpectedComponent: (Start: 0; Len: 10); ExpectedSuccess: true),
    (Input8: '/foo#bar'; Input16: '/foo#bar'; Expected: '/foo%23bar'; ExpectedComponent: (Start: 0; Len: 10); ExpectedSuccess: true),
    (Input8: '/%7Ffp3%3Eju%3Dduvgw%3Dd'; Input16: '/%7Ffp3%3Eju%3Dduvgw%3Dd'; Expected: '/%7Ffp3%3Eju%3Dduvgw%3Dd'; ExpectedComponent: (Start: 0; Len: 24); ExpectedSuccess: true),
    (Input8: '/@asdf%40'; Input16: '/@asdf%40'; Expected: '/@asdf%40'; ExpectedComponent: (Start: 0; Len: 9); ExpectedSuccess: true),
    (Input8: '/%A%42'; Input16: '/%A%42'; Expected: '/%A%42'; ExpectedComponent: (Start: 0; Len: 6); ExpectedSuccess: true),
    (Input8: '/%%41B'; Input16: '/%%41B'; Expected: '/%%41B'; ExpectedComponent: (Start: 0; Len: 6); ExpectedSuccess: true),
    (Input8: '/%%41%42'; Input16: '/%%41%42'; Expected: '/%%41%42'; ExpectedComponent: (Start: 0; Len: 8); ExpectedSuccess: true),
    (Input8: '/%%41'; Input16: '/%%41'; Expected: '/%%41'; ExpectedComponent: (Start: 0; Len: 5); ExpectedSuccess: true),
    (Input8: '/%%470'; Input16: '/%%470'; Expected: '/%%470'; ExpectedComponent: (Start: 0; Len: 6); ExpectedSuccess: true),
    (Input8: '/%%2D%41'; Input16: '/%%2D%41'; Expected: '/%%2D%41'; ExpectedComponent: (Start: 0; Len: 8); ExpectedSuccess: true),
    (Input8: nil; Input16: '/%%41'#$0130; Expected: '/%%41%C4%B0'; ExpectedComponent: (Start: 0; Len: 11); ExpectedSuccess: true),
    (Input8: '/'#$E4#$BD#$A0#$E5#$A5#$BD#$E4#$BD#$A0#$E5#$A5#$BD; Input16: '/'#$4F60#$597D#$4F60#$597D; Expected: '/%E4%BD%A0%E5%A5%BD%E4%BD%A0%E5%A5%BD'; ExpectedComponent: (Start: 0; Len: 37); ExpectedSuccess: true),
    (Input8: '/'#$EF#$B7#$90'zyx'; Input16: nil; Expected: '/%EF%B7%90zyx'; ExpectedComponent: (Start: 0; Len: 13); ExpectedSuccess: true),
    (Input8: nil; Input16: '/'#$FDD0'zyx'; Expected: '/%EF%B7%90zyx'; ExpectedComponent: (Start: 0; Len: 13); ExpectedSuccess: true));

  { for http and the like a backslash is a slash }
  SpecialPathCases: array[0..3] of TDualComponentCase = (
    (Input8: ''; Input16: ''; Expected: '/'; ExpectedComponent: (Start: 0; Len: 1); ExpectedSuccess: true),
    (Input8: '\a\b'; Input16: '\a\b'; Expected: '/a/b'; ExpectedComponent: (Start: 0; Len: 4); ExpectedSuccess: true),
    (Input8: '/a\..\b'; Input16: '/a\..\b'; Expected: '/b'; ExpectedComponent: (Start: 0; Len: 2); ExpectedSuccess: true),
    (Input8: '/a\.\b'; Input16: '/a\.\b'; Expected: '/a/b'; ExpectedComponent: (Start: 0; Len: 4); ExpectedSuccess: true));

  { for all others it is a character like any other }
  NonSpecialPathCases: array[0..2] of TDualComponentCase = (
    (Input8: ''; Input16: ''; Expected: ''; ExpectedComponent: (Start: 0; Len: 0); ExpectedSuccess: true),
    (Input8: '/a\..\b'; Input16: '/a\..\b'; Expected: '/a\..\b'; ExpectedComponent: (Start: 0; Len: 7); ExpectedSuccess: true),
    (Input8: '/a\./b'; Input16: '/a\./b'; Expected: '/a\./b'; ExpectedComponent: (Start: 0; Len: 6); ExpectedSuccess: true));

  { a path that need not begin with a slash }
  PartialPathCases: array[0..1] of TDualComponentCase = (
    (Input8: '.html'; Input16: '.html'; Expected: '.html'; ExpectedComponent: (Start: 0; Len: 5); ExpectedSuccess: true),
    (Input8: ''; Input16: ''; Expected: ''; ExpectedComponent: (Start: 0; Len: 0); ExpectedSuccess: true));

  { a dot that is written as a number is still a dot }
  PercentDotCases: array[0..3] of TDualComponentCase = (
    (Input8: '/foo%2Ebar'; Input16: '/foo%2Ebar'; Expected: '/foo.bar'; ExpectedComponent: (Start: 0; Len: 8); ExpectedSuccess: true),
    (Input8: '/foo%2ehtml'; Input16: '/foo%2ehtml'; Expected: '/foo.html'; ExpectedComponent: (Start: 0; Len: 9); ExpectedSuccess: true),
    (Input8: '/foo/%2e%2'; Input16: '/foo/%2e%2'; Expected: '/foo/.%2'; ExpectedComponent: (Start: 0; Len: 8); ExpectedSuccess: true),
    (Input8: '/foo/%2e./%2e%2e/.%2e/%2e.bar'; Input16: '/foo/%2e./%2e%2e/.%2e/%2e.bar'; Expected: '/..bar'; ExpectedComponent: (Start: 0; Len: 6); ExpectedSuccess: true));

  { behind the question mark }
  QueryCases: array[0..8] of TQueryCase = (
    (Input8: 'foo=bar'; Input16: 'foo=bar'; Expected: '?foo=bar'),
    (Input8: 'as?df'; Input16: 'as?df'; Expected: '?as?df'),
    (Input8: 'as#df'; Input16: 'as#df'; Expected: '?as%23df'),
    (Input8: #2'hello'#$7F' bye'; Input16: #2'hello'#$007F' bye'; Expected: '?%02hello%7F%20bye'),
    (Input8: '%40%41123'; Input16: '%40%41123'; Expected: '?%40%41123'),
    (Input8: 'q='#$E4#$BD#$A0#$E5#$A5#$BD; Input16: 'q='#$4F60#$597D; Expected: '?q=%E4%BD%A0%E5%A5%BD'),
    (Input8: 'q='#$ED#$ED; Input16: 'q='#$D800#$D800; Expected: '?q=%EF%BF%BD%EF%BF%BD'),
    (Input8: 'q=<asdf>'; Input16: 'q=<asdf>'; Expected: '?q=%3Casdf%3E'),
    (Input8: 'q="asdf"'; Input16: 'q="asdf"'; Expected: '?q=%22asdf%22'));

  { behind the number sign }
  RefCases: array[0..13] of TDualComponentCase = (
    (Input8: 'hello!'; Input16: 'hello!'; Expected: '#hello!'; ExpectedComponent: (Start: 1; Len: 6); ExpectedSuccess: true),
    (Input8: 'hello, world'; Input16: 'hello, world'; Expected: '#hello,%20world'; ExpectedComponent: (Start: 1; Len: 14); ExpectedSuccess: true),
    (Input8: 'hello,"world'; Input16: 'hello,"world'; Expected: '#hello,%22world'; ExpectedComponent: (Start: 1; Len: 14); ExpectedSuccess: true),
    (Input8: 'hello,<world'; Input16: 'hello,<world'; Expected: '#hello,%3Cworld'; ExpectedComponent: (Start: 1; Len: 14); ExpectedSuccess: true),
    (Input8: 'hello,>world'; Input16: 'hello,>world'; Expected: '#hello,%3Eworld'; ExpectedComponent: (Start: 1; Len: 14); ExpectedSuccess: true),
    (Input8: 'hello,`world'; Input16: 'hello,`world'; Expected: '#hello,%60world'; ExpectedComponent: (Start: 1; Len: 14); ExpectedSuccess: true),
    (Input8: #$C2#$A9; Input16: #$00A9; Expected: '#%C2%A9'; ExpectedComponent: (Start: 1; Len: 6); ExpectedSuccess: true),
    (Input8: #$F0#$90#$8C#$80'ss'; Input16: #$D800#$DF00'ss'; Expected: '#%F0%90%8C%80ss'; ExpectedComponent: (Start: 1; Len: 14); ExpectedSuccess: true),
    (Input8: '%41%a'; Input16: '%41%a'; Expected: '#%41%a'; ExpectedComponent: (Start: 1; Len: 5); ExpectedSuccess: true),
    (Input8: #$C2; Input16: nil; Expected: '#%EF%BF%BD'; ExpectedComponent: (Start: 1; Len: 9); ExpectedSuccess: true),
    (Input8: nil; Input16: #$D800#$597D; Expected: '#%EF%BF%BD%E5%A5%BD'; ExpectedComponent: (Start: 1; Len: 18); ExpectedSuccess: true),
    (Input8: 'a'#$EF#$B7#$90; Input16: 'a'#$FDD0; Expected: '#a%EF%B7%90'; ExpectedComponent: (Start: 1; Len: 10); ExpectedSuccess: true),
    (Input8: 'asdf#qwer'; Input16: 'asdf#qwer'; Expected: '#asdf#qwer'; ExpectedComponent: (Start: 1; Len: 9); ExpectedSuccess: true),
    (Input8: '#asdf'; Input16: '#asdf'; Expected: '##asdf'; ExpectedComponent: (Start: 1; Len: 5); ExpectedSuccess: true));

  { whole addresses of the usual kind }
  StandardUrlCases: array[0..22] of TUrlCase = (
    (Input: 'http://www.google.com/foo?bar=baz#'; Expected: 'http://www.google.com/foo?bar=baz#'; ExpectedSuccess: true),
    (Input: 'http:\\www.google.com\foo'; Expected: 'http://www.google.com/foo'; ExpectedSuccess: true),
    (Input: 'http://www.google.com/asdf#'#$C2; Expected: 'http://www.google.com/asdf#%EF%BF%BD'; ExpectedSuccess: true),
    (Input: 'http://foo:80/'; Expected: 'http://foo/'; ExpectedSuccess: true),
    (Input: 'http://foo:81/'; Expected: 'http://foo:81/'; ExpectedSuccess: true),
    (Input: 'httpa://foo:80/'; Expected: 'httpa://foo:80/'; ExpectedSuccess: true),
    (Input: 'http://foo:-80/'; Expected: 'http://foo:-80/'; ExpectedSuccess: false),
    (Input: 'https://foo:443/'; Expected: 'https://foo/'; ExpectedSuccess: true),
    (Input: 'https://foo:80/'; Expected: 'https://foo:80/'; ExpectedSuccess: true),
    (Input: 'ftp://foo:21/'; Expected: 'ftp://foo/'; ExpectedSuccess: true),
    (Input: 'ftp://foo:80/'; Expected: 'ftp://foo:80/'; ExpectedSuccess: true),
    (Input: 'gopher://foo:70/'; Expected: 'gopher://foo:70/'; ExpectedSuccess: true),
    (Input: 'gopher://foo:443/'; Expected: 'gopher://foo:443/'; ExpectedSuccess: true),
    (Input: 'ws://foo:80/'; Expected: 'ws://foo/'; ExpectedSuccess: true),
    (Input: 'ws://foo:81/'; Expected: 'ws://foo:81/'; ExpectedSuccess: true),
    (Input: 'ws://foo:443/'; Expected: 'ws://foo:443/'; ExpectedSuccess: true),
    (Input: 'ws://foo:815/'; Expected: 'ws://foo:815/'; ExpectedSuccess: true),
    (Input: 'wss://foo:80/'; Expected: 'wss://foo:80/'; ExpectedSuccess: true),
    (Input: 'wss://foo:81/'; Expected: 'wss://foo:81/'; ExpectedSuccess: true),
    (Input: 'wss://foo:443/'; Expected: 'wss://foo/'; ExpectedSuccess: true),
    (Input: 'wss://foo:815/'; Expected: 'wss://foo:815/'; ExpectedSuccess: true),
    (Input: 'ws:)W'#30'W'#$EF#$B9#$AA'81:80/'; Expected: 'ws://)w%1ew%81/'; ExpectedSuccess: false),
    (Input: 'HTTP:S/5%\../>%41'; Expected: 'http://s/%3E%41'; ExpectedSuccess: true));

  { and of kinds that nobody has written rules for }
  NonSpecialUrlCases: array[0..49] of TUrlCase = (
    (Input: 'git://host:80/path?a=b#ref'; Expected: 'git://host:80/path?a=b#ref'; ExpectedSuccess: true),
    (Input: 'git://host'; Expected: 'git://host'; ExpectedSuccess: true),
    (Input: 'git://host/'; Expected: 'git://host/'; ExpectedSuccess: true),
    (Input: 'git://HosT/'; Expected: 'git://HosT/'; ExpectedSuccess: true),
    (Input: 'git://..'; Expected: 'git://..'; ExpectedSuccess: true),
    (Input: 'git://../'; Expected: 'git://../'; ExpectedSuccess: true),
    (Input: 'git://../..'; Expected: 'git://../'; ExpectedSuccess: true),
    (Input: 'git://'; Expected: 'git://'; ExpectedSuccess: true),
    (Input: 'git:///'; Expected: 'git:///'; ExpectedSuccess: true),
    (Input: 'git:////'; Expected: 'git:////'; ExpectedSuccess: true),
    (Input: 'git:///a'; Expected: 'git:///a'; ExpectedSuccess: true),
    (Input: 'git:///a/../b'; Expected: 'git:///b'; ExpectedSuccess: true),
    (Input: 'git:///..'; Expected: 'git:///'; ExpectedSuccess: true),
    (Input: 'git:/'; Expected: 'git:/'; ExpectedSuccess: true),
    (Input: 'git:/a'; Expected: 'git:/a'; ExpectedSuccess: true),
    (Input: 'git:/a/../b'; Expected: 'git:/b'; ExpectedSuccess: true),
    (Input: 'git:/..'; Expected: 'git:/'; ExpectedSuccess: true),
    (Input: 'git:/../'; Expected: 'git:/'; ExpectedSuccess: true),
    (Input: 'git:/../..'; Expected: 'git:/'; ExpectedSuccess: true),
    (Input: 'git:/.//a'; Expected: 'git:/.//a'; ExpectedSuccess: true),
    (Input: 'git://@host'; Expected: 'git://host'; ExpectedSuccess: true),
    (Input: 'git:// @host'; Expected: 'git://%20@host'; ExpectedSuccess: true),
    (Input: 'git://\@host'; Expected: 'git://%5C@host'; ExpectedSuccess: true),
    (Input: 'git://host/path'; Expected: 'git://host/path'; ExpectedSuccess: true),
    (Input: 'git://host/p ath'; Expected: 'git://host/p%20ath'; ExpectedSuccess: true),
    (Input: 'git://host/a/../b'; Expected: 'git://host/b'; ExpectedSuccess: true),
    (Input: 'git://host/..'; Expected: 'git://host/'; ExpectedSuccess: true),
    (Input: 'git://host/../'; Expected: 'git://host/'; ExpectedSuccess: true),
    (Input: 'git://host/../..'; Expected: 'git://host/'; ExpectedSuccess: true),
    (Input: 'git://host/.'; Expected: 'git://host/'; ExpectedSuccess: true),
    (Input: 'git://host/./'; Expected: 'git://host/'; ExpectedSuccess: true),
    (Input: 'git://host/./.'; Expected: 'git://host/'; ExpectedSuccess: true),
    (Input: 'git://host/a\..\b'; Expected: 'git://host/a\..\b'; ExpectedSuccess: true),
    (Input: 'git://[1:2:0:0:5:0:0:0]'; Expected: 'git://[1:2:0:0:5::]'; ExpectedSuccess: true),
    (Input: 'git://[1:2:0:0:5:0:0:0]/'; Expected: 'git://[1:2:0:0:5::]/'; ExpectedSuccess: true),
    (Input: 'git://[1:2:0:0:5:0:0:0]/path'; Expected: 'git://[1:2:0:0:5::]/path'; ExpectedSuccess: true),
    (Input: 'git://127.00.0.1'; Expected: 'git://127.00.0.1'; ExpectedSuccess: true),
    (Input: 'git://127.1000.0.1'; Expected: 'git://127.1000.0.1'; ExpectedSuccess: true),
    (Input: 'git://@'; Expected: 'git://'; ExpectedSuccess: false),
    (Input: 'git://<'; Expected: 'git://'; ExpectedSuccess: false),
    (Input: 'git:// /'; Expected: 'git:///'; ExpectedSuccess: false),
    (Input: 'git://host\a/../b'; Expected: 'git://host/b'; ExpectedSuccess: false),
    (Input: 'git:'; Expected: 'git:'; ExpectedSuccess: true),
    (Input: 'git:opaque'; Expected: 'git:opaque'; ExpectedSuccess: true),
    (Input: 'git:o p a q u e'; Expected: 'git:o p a q u e'; ExpectedSuccess: true),
    (Input: 'git: <'; Expected: 'git: <'; ExpectedSuccess: true),
    (Input: 'git:opaque/a/../b'; Expected: 'git:opaque/a/../b'; ExpectedSuccess: true),
    (Input: 'git:opaque\a\..\b'; Expected: 'git:opaque\a\..\b'; ExpectedSuccess: true),
    (Input: 'git:\a'; Expected: 'git:\a'; ExpectedSuccess: true),
    (Input: 'git:a:b:c:123'; Expected: 'git:a:b:c:123'; ExpectedSuccess: true));

  { where the host is in the new text, and how long that is }
  OutputParsedCases: array[0..5] of TOutputParsedCase = (
    (Input: 'git:'; ExpectedHost: (Start: 0; Len: -1); ExpectedLength: 4),
    (Input: 'git:opaque'; ExpectedHost: (Start: 0; Len: -1); ExpectedLength: 10),
    (Input: 'git:/'; ExpectedHost: (Start: 0; Len: -1); ExpectedLength: 5),
    (Input: 'git://'; ExpectedHost: (Start: 6; Len: 0); ExpectedLength: 6),
    (Input: 'git:///'; ExpectedHost: (Start: 6; Len: 0); ExpectedLength: 7),
    (Input: 'git://[1:2:0:0:5:0:0:0]/'; ExpectedHost: (Start: 6; Len: 13); ExpectedLength: 20));

  { an address, what is to be changed in it, and what comes out }
  ReplaceStandardCases: array[0..3] of TReplaceCase = (
    (Base: 'http://www.google.com/foo?bar=baz#ref'; Scheme: nil; Username: nil; Password: nil; Host: nil; Port: nil; Path: '/'; Query: kDeleteComp; Ref: kDeleteComp; Expected: 'http://www.google.com/'),
    (Base: 'http://a:b@google.com:22/foo;bar?baz@cat'; Scheme: 'https'; Username: 'me'; Password: 'pw'; Host: 'host.com'; Port: '99'; Path: '/path'; Query: 'query'; Ref: 'ref'; Expected: 'https://me:pw@host.com:99/path?query#ref'),
    (Base: 'http://a:b@google.com:22/foo?baz@cat'; Scheme: nil; Username: nil; Password: nil; Host: nil; Port: nil; Path: nil; Query: nil; Ref: nil; Expected: 'http://a:b@google.com:22/foo?baz@cat'),
    (Base: 'http://a:b@google.com:22/foo?baz@cat'; Scheme: 'filesystem'; Username: nil; Password: nil; Host: nil; Port: nil; Path: nil; Query: nil; Ref: nil; Expected: 'filesystem://a:b@google.com:22/foo?baz@cat'));

  ReplaceFileCases: array[0..12] of TReplaceCase = (
    (Base: 'file:///C:/gaba?query#ref'; Scheme: nil; Username: nil; Password: nil; Host: 'filer'; Port: nil; Path: '/foo'; Query: 'b'; Ref: 'c'; Expected: 'file://filer/foo?b#c'),
    (Base: 'file:///C:/gaba?query#ref'; Scheme: nil; Username: nil; Password: nil; Host: nil; Port: nil; Path: nil; Query: nil; Ref: nil; Expected: 'file:///C:/gaba?query#ref'),
    (Base: 'file:///Y:'; Scheme: nil; Username: nil; Password: nil; Host: nil; Port: nil; Path: nil; Query: nil; Ref: nil; Expected: 'file:///Y:'),
    (Base: 'file:///Y:/'; Scheme: nil; Username: nil; Password: nil; Host: nil; Port: nil; Path: nil; Query: nil; Ref: nil; Expected: 'file:///Y:/'),
    (Base: 'file:///./Y'; Scheme: nil; Username: nil; Password: nil; Host: nil; Port: nil; Path: nil; Query: nil; Ref: nil; Expected: 'file:///Y'),
    (Base: 'file:///./Y:'; Scheme: nil; Username: nil; Password: nil; Host: nil; Port: nil; Path: nil; Query: nil; Ref: nil; Expected: 'file:///Y:'),
    (Base: 'file:///C:/gaba?query#ref'; Scheme: nil; Username: nil; Password: nil; Host: nil; Port: nil; Path: nil; Query: kDeleteComp; Ref: kDeleteComp; Expected: 'file:///C:/gaba'),
    (Base: 'file:///C:/gaba'; Scheme: nil; Username: nil; Password: nil; Host: nil; Port: nil; Path: 'interesting/'; Query: nil; Ref: nil; Expected: 'file:///interesting/'),
    (Base: 'file:///home/gaba?query#ref'; Scheme: nil; Username: nil; Password: nil; Host: 'filer'; Port: nil; Path: '/foo'; Query: 'b'; Ref: 'c'; Expected: 'file://filer/foo?b#c'),
    (Base: 'file:///home/gaba?query#ref'; Scheme: nil; Username: nil; Password: nil; Host: nil; Port: nil; Path: nil; Query: nil; Ref: nil; Expected: 'file:///home/gaba?query#ref'),
    (Base: 'file:///home/gaba?query#ref'; Scheme: nil; Username: nil; Password: nil; Host: nil; Port: nil; Path: nil; Query: kDeleteComp; Ref: kDeleteComp; Expected: 'file:///home/gaba'),
    (Base: 'file:///home/gaba'; Scheme: nil; Username: nil; Password: nil; Host: nil; Port: nil; Path: 'interesting/'; Query: nil; Ref: nil; Expected: 'file:///interesting/'),
    (Base: 'file:///C:/gaba?query#ref'; Scheme: 'http'; Username: nil; Password: nil; Host: nil; Port: nil; Path: nil; Query: nil; Ref: nil; Expected: 'file:///C:/gaba?query#ref'));

  ReplaceFileSystemCases: array[0..8] of TReplaceCase = (
    (Base: 'filesystem:file:///temporary/gaba?query#ref'; Scheme: nil; Username: nil; Password: nil; Host: nil; Port: nil; Path: '/foo'; Query: 'b'; Ref: 'c'; Expected: 'filesystem:file:///temporary/foo?b#c'),
    (Base: 'filesystem:file:///temporary/gaba?query#ref'; Scheme: nil; Username: nil; Password: nil; Host: nil; Port: nil; Path: nil; Query: nil; Ref: nil; Expected: 'filesystem:file:///temporary/gaba?query#ref'),
    (Base: 'filesystem:file:///temporary/gaba?query#ref'; Scheme: nil; Username: nil; Password: nil; Host: nil; Port: nil; Path: nil; Query: kDeleteComp; Ref: kDeleteComp; Expected: 'filesystem:file:///temporary/gaba'),
    (Base: 'filesystem:file:///temporary/gaba?query#ref'; Scheme: nil; Username: nil; Password: nil; Host: nil; Port: nil; Path: 'interesting/'; Query: nil; Ref: nil; Expected: 'filesystem:file:///temporary/interesting/?query#ref'),
    (Base: 'filesystem:http://u:p@bar.com/t/gaba?query#ref'; Scheme: 'http'; Username: nil; Password: nil; Host: nil; Port: nil; Path: nil; Query: nil; Ref: nil; Expected: 'filesystem:http://bar.com/t/gaba?query#ref'),
    (Base: 'filesystem:http://u:p@bar.com/t/gaba?query#ref'; Scheme: nil; Username: 'u2'; Password: nil; Host: nil; Port: nil; Path: nil; Query: nil; Ref: nil; Expected: 'filesystem:http://bar.com/t/gaba?query#ref'),
    (Base: 'filesystem:http://u:p@bar.com/t/gaba?query#ref'; Scheme: nil; Username: nil; Password: 'pw2'; Host: nil; Port: nil; Path: nil; Query: nil; Ref: nil; Expected: 'filesystem:http://bar.com/t/gaba?query#ref'),
    (Base: 'filesystem:http://u:p@bar.com:80/t/gaba?query#ref'; Scheme: nil; Username: nil; Password: nil; Host: 'foo.com'; Port: nil; Path: nil; Query: nil; Ref: nil; Expected: 'filesystem:http://bar.com/t/gaba?query#ref'),
    (Base: 'filesystem:http://u:p@bar.com:40/t/gaba?query#ref'; Scheme: nil; Username: nil; Password: nil; Host: nil; Port: '41'; Path: nil; Query: nil; Ref: nil; Expected: 'filesystem:http://bar.com:40/t/gaba?query#ref'));

  ReplacePathCases: array[0..4] of TReplaceCase = (
    (Base: 'data:foo'; Scheme: 'javascript'; Username: nil; Password: nil; Host: nil; Port: nil; Path: 'alert(''foo?'');'; Query: nil; Ref: nil; Expected: 'javascript:alert(''foo?'');'),
    (Base: 'data:foo'; Scheme: nil; Username: nil; Password: nil; Host: nil; Port: nil; Path: nil; Query: nil; Ref: nil; Expected: 'data:foo'),
    (Base: 'data:foo'; Scheme: 'javascript'; Username: nil; Password: nil; Host: nil; Port: nil; Path: nil; Query: nil; Ref: nil; Expected: 'javascript:foo'),
    (Base: 'data:foo'; Scheme: nil; Username: nil; Password: nil; Host: nil; Port: nil; Path: 'bar'; Query: nil; Ref: nil; Expected: 'data:bar'),
    (Base: 'data:foo'; Scheme: nil; Username: nil; Password: nil; Host: nil; Port: nil; Path: kDeleteComp; Query: nil; Ref: nil; Expected: 'data:'));

  ReplaceMailtoCases: array[0..9] of TReplaceCase = (
    (Base: 'mailto:jon@foo.com?body=sup'; Scheme: 'mailto'; Username: nil; Password: nil; Host: nil; Port: nil; Path: 'addr1'; Query: 'to=tony'; Ref: nil; Expected: 'mailto:addr1?to=tony'),
    (Base: 'mailto:jon@foo.com?body=sup'; Scheme: nil; Username: nil; Password: nil; Host: nil; Port: nil; Path: nil; Query: nil; Ref: nil; Expected: 'mailto:jon@foo.com?body=sup'),
    (Base: 'mailto:jon@foo.com?body=sup'; Scheme: nil; Username: nil; Password: nil; Host: nil; Port: nil; Path: 'jason'; Query: nil; Ref: nil; Expected: 'mailto:jason?body=sup'),
    (Base: 'mailto:jon@foo.com?body=sup'; Scheme: nil; Username: nil; Password: nil; Host: nil; Port: nil; Path: nil; Query: 'custom=1'; Ref: nil; Expected: 'mailto:jon@foo.com?custom=1'),
    (Base: 'mailto:jon@foo.com?body=sup'; Scheme: nil; Username: nil; Password: nil; Host: nil; Port: nil; Path: 'jason'; Query: 'custom=1'; Ref: nil; Expected: 'mailto:jason?custom=1'),
    (Base: 'mailto:jon@foo.com?body=sup'; Scheme: nil; Username: nil; Password: nil; Host: nil; Port: nil; Path: nil; Query: ''; Ref: nil; Expected: 'mailto:jon@foo.com?'),
    (Base: 'mailto:jon@foo.com?body=sup'; Scheme: nil; Username: nil; Password: nil; Host: nil; Port: nil; Path: nil; Query: '|'; Ref: nil; Expected: 'mailto:jon@foo.com'),
    (Base: 'mailto:jon@foo.com?body=sup'; Scheme: nil; Username: nil; Password: nil; Host: nil; Port: nil; Path: '|'; Query: nil; Ref: nil; Expected: 'mailto:?body=sup'),
    (Base: 'mailto:'; Scheme: nil; Username: nil; Password: nil; Host: nil; Port: nil; Path: '|'; Query: '|'; Ref: nil; Expected: 'mailto:'),
    (Base: 'mailto:addr1'; Scheme: nil; Username: nil; Password: nil; Host: nil; Port: nil; Path: nil; Query: nil; Ref: 'BLAH'; Expected: 'mailto:addr1'));

  {$ifdef WINDOWS}
  FileUrlCases: array[0..18] of TFileUrlCase = (
    (Input: 'file:c:\foo\bar.html'; Expected: 'file:///C:/foo/bar.html'; ExpectedSuccess: true; ExpectedHost: (Start: 0; Len: -1); ExpectedPath: (Start: 7; Len: 16)),
    (Input: '  File:c|////foo\bar.html'; Expected: 'file:///C:////foo/bar.html'; ExpectedSuccess: true; ExpectedHost: (Start: 0; Len: -1); ExpectedPath: (Start: 7; Len: 19)),
    (Input: 'file:'; Expected: 'file:///'; ExpectedSuccess: true; ExpectedHost: (Start: 0; Len: -1); ExpectedPath: (Start: 7; Len: 1)),
    (Input: 'file:UNChost/path'; Expected: 'file://unchost/path'; ExpectedSuccess: true; ExpectedHost: (Start: 7; Len: 7); ExpectedPath: (Start: 14; Len: 5)),
    (Input: 'c:\foo\bar'; Expected: 'file:///C:/foo/bar'; ExpectedSuccess: true; ExpectedHost: (Start: 0; Len: -1); ExpectedPath: (Start: 7; Len: 11)),
    (Input: 'C|/foo/bar'; Expected: 'file:///C:/foo/bar'; ExpectedSuccess: true; ExpectedHost: (Start: 0; Len: -1); ExpectedPath: (Start: 7; Len: 11)),
    (Input: '/C|\foo\bar'; Expected: 'file:///C:/foo/bar'; ExpectedSuccess: true; ExpectedHost: (Start: 0; Len: -1); ExpectedPath: (Start: 7; Len: 11)),
    (Input: '//C|/foo/bar'; Expected: 'file:///C:/foo/bar'; ExpectedSuccess: true; ExpectedHost: (Start: 0; Len: -1); ExpectedPath: (Start: 7; Len: 11)),
    (Input: '//server/file'; Expected: 'file://server/file'; ExpectedSuccess: true; ExpectedHost: (Start: 7; Len: 6); ExpectedPath: (Start: 13; Len: 5)),
    (Input: '\\server\file'; Expected: 'file://server/file'; ExpectedSuccess: true; ExpectedHost: (Start: 7; Len: 6); ExpectedPath: (Start: 13; Len: 5)),
    (Input: '/\server/file'; Expected: 'file://server/file'; ExpectedSuccess: true; ExpectedHost: (Start: 7; Len: 6); ExpectedPath: (Start: 13; Len: 5)),
    (Input: 'file:c:foo/bar.html'; Expected: 'file:///C:/foo/bar.html'; ExpectedSuccess: true; ExpectedHost: (Start: 0; Len: -1); ExpectedPath: (Start: 7; Len: 16)),
    (Input: 'file:/\/\C:\\//foo\bar.html'; Expected: 'file:///C:////foo/bar.html'; ExpectedSuccess: true; ExpectedHost: (Start: 0; Len: -1); ExpectedPath: (Start: 7; Len: 19)),
    (Input: 'file:///foo/bar.txt'; Expected: 'file:///foo/bar.txt'; ExpectedSuccess: true; ExpectedHost: (Start: 0; Len: -1); ExpectedPath: (Start: 7; Len: 12)),
    (Input: 'FILE:/\/\7:\\//foo\bar.html'; Expected: 'file://7:////foo/bar.html'; ExpectedSuccess: false; ExpectedHost: (Start: 7; Len: 2); ExpectedPath: (Start: 9; Len: 16)),
    (Input: 'file:filer/home\me'; Expected: 'file://filer/home/me'; ExpectedSuccess: true; ExpectedHost: (Start: 7; Len: 5); ExpectedPath: (Start: 12; Len: 8)),
    (Input: 'file:///C:/foo/../../../bar.html'; Expected: 'file:///C:/bar.html'; ExpectedSuccess: true; ExpectedHost: (Start: 0; Len: -1); ExpectedPath: (Start: 7; Len: 12)),
    (Input: 'file:///C:/asdf#'#$C2; Expected: 'file:///C:/asdf#%EF%BF%BD'; ExpectedSuccess: true; ExpectedHost: (Start: 0; Len: -1); ExpectedPath: (Start: 7; Len: 8)),
    (Input: 'file:///./s:'; Expected: 'file:///S:'; ExpectedSuccess: true; ExpectedHost: (Start: 0; Len: -1); ExpectedPath: (Start: 7; Len: 3)));
  {$else}
  FileUrlCases: array[0..10] of TFileUrlCase = (
    (Input: 'file:///home/me'; Expected: 'file:///home/me'; ExpectedSuccess: true; ExpectedHost: (Start: 0; Len: -1); ExpectedPath: (Start: 7; Len: 8)),
    (Input: 'file:c:\foo\bar.html'; Expected: 'file:///c:/foo/bar.html'; ExpectedSuccess: true; ExpectedHost: (Start: 0; Len: -1); ExpectedPath: (Start: 7; Len: 16)),
    (Input: 'file:c|//foo\bar.html'; Expected: 'file:///c%7C//foo/bar.html'; ExpectedSuccess: true; ExpectedHost: (Start: 0; Len: -1); ExpectedPath: (Start: 7; Len: 19)),
    (Input: 'file:///./s:'; Expected: 'file:///s:'; ExpectedSuccess: true; ExpectedHost: (Start: 0; Len: -1); ExpectedPath: (Start: 7; Len: 3)),
    (Input: '//'; Expected: 'file:///'; ExpectedSuccess: true; ExpectedHost: (Start: 0; Len: -1); ExpectedPath: (Start: 7; Len: 1)),
    (Input: '///'; Expected: 'file:///'; ExpectedSuccess: true; ExpectedHost: (Start: 0; Len: -1); ExpectedPath: (Start: 7; Len: 1)),
    (Input: '///test'; Expected: 'file:///test'; ExpectedSuccess: true; ExpectedHost: (Start: 0; Len: -1); ExpectedPath: (Start: 7; Len: 5)),
    (Input: 'file://test'; Expected: 'file://test/'; ExpectedSuccess: true; ExpectedHost: (Start: 7; Len: 4); ExpectedPath: (Start: 11; Len: 1)),
    (Input: 'file://localhost'; Expected: 'file://localhost/'; ExpectedSuccess: true; ExpectedHost: (Start: 7; Len: 9); ExpectedPath: (Start: 16; Len: 1)),
    (Input: 'file://localhost/'; Expected: 'file://localhost/'; ExpectedSuccess: true; ExpectedHost: (Start: 7; Len: 9); ExpectedPath: (Start: 16; Len: 1)),
    (Input: 'file://localhost/test'; Expected: 'file://localhost/test'; ExpectedSuccess: true; ExpectedHost: (Start: 7; Len: 9); ExpectedPath: (Start: 16; Len: 5)));
  {$endif}

  { an address within another one }
  FileSystemUrlCases: array[0..7] of TUrlCase = (
    (Input: 'Filesystem:htTp://www.Foo.com:80/tempoRary'; Expected: 'filesystem:http://www.foo.com/tempoRary/'; ExpectedSuccess: true),
    (Input: 'filesystem:httpS://www.foo.com/temporary/'; Expected: 'filesystem:https://www.foo.com/temporary/'; ExpectedSuccess: true),
    (Input: 'filesystem:http://www.foo.com//'; Expected: 'filesystem:http://www.foo.com//'; ExpectedSuccess: false),
    (Input: 'filesystem:http://www.foo.com/persistent/bob?query#ref'; Expected: 'filesystem:http://www.foo.com/persistent/bob?query#ref'; ExpectedSuccess: true),
    (Input: 'filesystem:fIle://\temporary/'; Expected: 'filesystem:file:///temporary/'; ExpectedSuccess: true),
    (Input: 'filesystem:fiLe:///temporary'; Expected: 'filesystem:file:///temporary/'; ExpectedSuccess: true),
    (Input: 'filesystem:File:///temporary/Bob?qUery#reF'; Expected: 'filesystem:file:///temporary/Bob?qUery#reF'; ExpectedSuccess: true),
    (Input: 'FilEsysteM:htTp:E=/.'; Expected: 'filesystem:http://e=//'; ExpectedSuccess: false));

  { only a scheme and some text, as javascript has it }
  PathUrlCases: array[0..3] of TPathCase = (
    (Input: 'javascript:'; Expected: 'javascript:'),
    (Input: 'JavaScript:Foo'; Expected: 'javascript:Foo'),
    (Input: 'Foo:":This /is interesting;?#'; Expected: 'foo:":This /is interesting;?#'),
    (Input: 'javascript:'#$EF#$BF#$BF; Expected: 'javascript:%EF%BF%BF'));

  PathUrlPathCases: array[0..2] of TPathUrlCase = (
    (Input: 'Foo'; Input16: 'Foo'; Expected: 'Foo'),
    (Input: '":This /is interesting;?#'; Input16: '":This /is interesting;?#'; Expected: '":This /is interesting;?#'),
    (Input: #$EF#$BF#$BF; Input16: #$FFFF; Expected: '%EF%BF%BF'));

  { the first has a #0 in it }
  MailtoCases: array[0..12] of TMailtoCase = (
    (Input: 'mailto:addr1'#0'addr2?foo'; Expected: 'mailto:addr1%00addr2?foo'; ExpectedSuccess: true; ExpectedPath: (Start: 7; Len: 13); ExpectedQuery: (Start: 21; Len: 3)),
    (Input: 'mailto:addr1'; Expected: 'mailto:addr1'; ExpectedSuccess: true; ExpectedPath: (Start: 7; Len: 5); ExpectedQuery: (Start: 0; Len: -1)),
    (Input: 'mailto:addr1@foo.com'; Expected: 'mailto:addr1@foo.com'; ExpectedSuccess: true; ExpectedPath: (Start: 7; Len: 13); ExpectedQuery: (Start: 0; Len: -1)),
    (Input: 'MaIlTo:addr1 '#9' '; Expected: 'mailto:addr1'; ExpectedSuccess: true; ExpectedPath: (Start: 7; Len: 5); ExpectedQuery: (Start: 0; Len: -1)),
    (Input: 'MaIlTo:addr1?to=jon'; Expected: 'mailto:addr1?to=jon'; ExpectedSuccess: true; ExpectedPath: (Start: 7; Len: 5); ExpectedQuery: (Start: 13; Len: 6)),
    (Input: 'mailto:addr1,addr2'; Expected: 'mailto:addr1,addr2'; ExpectedSuccess: true; ExpectedPath: (Start: 7; Len: 11); ExpectedQuery: (Start: 0; Len: -1)),
    (Input: 'mailto:addr1, addr2'; Expected: 'mailto:addr1,%20addr2'; ExpectedSuccess: true; ExpectedPath: (Start: 7; Len: 14); ExpectedQuery: (Start: 0; Len: -1)),
    (Input: 'mailto:addr1, addr2?subject=one two '; Expected: 'mailto:addr1,%20addr2?subject=one%20two'; ExpectedSuccess: true; ExpectedPath: (Start: 7; Len: 14); ExpectedQuery: (Start: 22; Len: 17)),
    (Input: 'mailto:addr1%2caddr2'; Expected: 'mailto:addr1%2caddr2'; ExpectedSuccess: true; ExpectedPath: (Start: 7; Len: 13); ExpectedQuery: (Start: 0; Len: -1)),
    (Input: 'mailto:'#$F0#$90#$8C#$80; Expected: 'mailto:%F0%90%8C%80'; ExpectedSuccess: true; ExpectedPath: (Start: 7; Len: 12); ExpectedQuery: (Start: 0; Len: -1)),
    (Input: 'mailto:'#$ED#$A0#$80; Expected: 'mailto:%EF%BF%BD%EF%BF%BD%EF%BF%BD'; ExpectedSuccess: false; ExpectedPath: (Start: 7; Len: 27); ExpectedQuery: (Start: 0; Len: -1)),
    (Input: 'mailto:addr1?'; Expected: 'mailto:addr1?'; ExpectedSuccess: true; ExpectedPath: (Start: 7; Len: 5); ExpectedQuery: (Start: 13; Len: 0)),
    (Input: 'mailto:! '#$22'$&()+,-./09:;<=>@AZ[\]&_`az{|}~'#$7F'?Query! '#$22'$&()+,-./09:;<=>@AZ[\]&_`az{|}~'; Expected: 'mailto:!%20%22$&()+,-./09:;%3C=%3E@AZ[\]&_%60az%7B%7C%7D~%7F?Query!%20%22$&()+,-./09:;%3C=%3E@AZ[\]&_`az{|}~'; ExpectedSuccess: true; ExpectedPath: (Start: 7; Len: 53); ExpectedQuery: (Start: 61; Len: 47)));

  { with drive letters }
  {$ifdef WINDOWS}
  RelativeCases: array[0..87] of TRelativeCase = (
    (Base: 'http://host/a'; IsBaseHier: true; IsBaseFile: false; Test: 'http://another/'; SucceedRelative: true; IsRel: false; SucceedResolve: false; Resolved: nil),
    (Base: 'http://host/a'; IsBaseHier: true; IsBaseFile: false; Test: 'http:////another/'; SucceedRelative: true; IsRel: false; SucceedResolve: false; Resolved: nil),
    (Base: 'http://foo/bar'; IsBaseHier: true; IsBaseFile: false; Test: ''; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'http://foo/bar'),
    (Base: 'http://foo/bar#ref'; IsBaseHier: true; IsBaseFile: false; Test: ''; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'http://foo/bar'),
    (Base: 'http://foo/bar#'; IsBaseHier: true; IsBaseFile: false; Test: ''; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'http://foo/bar'),
    (Base: 'http://foo/bar'; IsBaseHier: true; IsBaseFile: false; Test: '  another  '; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'http://foo/another'),
    (Base: 'http://foo/bar'; IsBaseHier: true; IsBaseFile: false; Test: '  .  '; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'http://foo/'),
    (Base: 'http://foo/bar'; IsBaseHier: true; IsBaseFile: false; Test: ' '#9' '; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'http://foo/bar'),
    (Base: 'http://host/a'; IsBaseHier: true; IsBaseFile: false; Test: 'http:path'; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'http://host/path'),
    (Base: 'http://host/a/'; IsBaseHier: true; IsBaseFile: false; Test: 'http:path'; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'http://host/a/path'),
    (Base: 'http://host/a'; IsBaseHier: true; IsBaseFile: false; Test: 'http:/path'; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'http://host/path'),
    (Base: 'http://host/a'; IsBaseHier: true; IsBaseFile: false; Test: 'HTTP:/path'; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'http://host/path'),
    (Base: 'http://host/a'; IsBaseHier: true; IsBaseFile: false; Test: 'https:host2'; SucceedRelative: true; IsRel: false; SucceedResolve: false; Resolved: nil),
    (Base: 'http://host/a'; IsBaseHier: true; IsBaseFile: false; Test: 'htto:/host2'; SucceedRelative: true; IsRel: false; SucceedResolve: false; Resolved: nil),
    (Base: 'http://host/a'; IsBaseHier: true; IsBaseFile: false; Test: '/b/c/d'; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'http://host/b/c/d'),
    (Base: 'http://host/a'; IsBaseHier: true; IsBaseFile: false; Test: '\b\c\d'; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'http://host/b/c/d'),
    (Base: 'http://host/a'; IsBaseHier: true; IsBaseFile: false; Test: '/b/../c'; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'http://host/c'),
    (Base: 'http://host/a?b#c'; IsBaseHier: true; IsBaseFile: false; Test: '/b/../c'; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'http://host/c'),
    (Base: 'http://host/a'; IsBaseHier: true; IsBaseFile: false; Test: '\b/../c?x#y'; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'http://host/c?x#y'),
    (Base: 'http://host/a?b#c'; IsBaseHier: true; IsBaseFile: false; Test: '/b/../c?x#y'; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'http://host/c?x#y'),
    (Base: 'http://host/a'; IsBaseHier: true; IsBaseFile: false; Test: 'b'; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'http://host/b'),
    (Base: 'http://host/a'; IsBaseHier: true; IsBaseFile: false; Test: 'bc/de'; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'http://host/bc/de'),
    (Base: 'http://host/a/'; IsBaseHier: true; IsBaseFile: false; Test: 'bc/de?query#ref'; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'http://host/a/bc/de?query#ref'),
    (Base: 'http://host/a/'; IsBaseHier: true; IsBaseFile: false; Test: '.'; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'http://host/a/'),
    (Base: 'http://host/a/'; IsBaseHier: true; IsBaseFile: false; Test: '..'; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'http://host/'),
    (Base: 'http://host/a/'; IsBaseHier: true; IsBaseFile: false; Test: './..'; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'http://host/'),
    (Base: 'http://host/a/'; IsBaseHier: true; IsBaseFile: false; Test: '../.'; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'http://host/'),
    (Base: 'http://host/a/'; IsBaseHier: true; IsBaseFile: false; Test: '././.'; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'http://host/a/'),
    (Base: 'http://host/a?query#ref'; IsBaseHier: true; IsBaseFile: false; Test: '../../../foo'; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'http://host/foo'),
    (Base: 'http://host/a'; IsBaseHier: true; IsBaseFile: false; Test: '?foo=bar'; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'http://host/a?foo=bar'),
    (Base: 'http://host/a?x=y#z'; IsBaseHier: true; IsBaseFile: false; Test: '?'; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'http://host/a?'),
    (Base: 'http://host/a?x=y#z'; IsBaseHier: true; IsBaseFile: false; Test: '?foo=bar#com'; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'http://host/a?foo=bar#com'),
    (Base: 'http://host/a'; IsBaseHier: true; IsBaseFile: false; Test: '#ref'; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'http://host/a#ref'),
    (Base: 'http://host/a#b'; IsBaseHier: true; IsBaseFile: false; Test: '#'; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'http://host/a#'),
    (Base: 'http://host/a?foo=bar#hello'; IsBaseHier: true; IsBaseFile: false; Test: '#bye'; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'http://host/a?foo=bar#bye'),
    (Base: 'data:foobar'; IsBaseHier: false; IsBaseFile: false; Test: 'baz.html'; SucceedRelative: false; IsRel: false; SucceedResolve: false; Resolved: nil),
    (Base: 'data:foobar'; IsBaseHier: false; IsBaseFile: false; Test: 'data:baz'; SucceedRelative: true; IsRel: false; SucceedResolve: false; Resolved: nil),
    (Base: 'data:foobar'; IsBaseHier: false; IsBaseFile: false; Test: 'data:/base'; SucceedRelative: true; IsRel: false; SucceedResolve: false; Resolved: nil),
    (Base: 'data:foobar'; IsBaseHier: false; IsBaseFile: false; Test: 'http://host/'; SucceedRelative: true; IsRel: false; SucceedResolve: false; Resolved: nil),
    (Base: 'data:foobar'; IsBaseHier: false; IsBaseFile: false; Test: 'http:host'; SucceedRelative: true; IsRel: false; SucceedResolve: false; Resolved: nil),
    (Base: 'data:foobar'; IsBaseHier: false; IsBaseFile: false; Test: ''; SucceedRelative: false; IsRel: false; SucceedResolve: false; Resolved: nil),
    (Base: 'http://foo/bar'; IsBaseHier: true; IsBaseFile: false; Test: './asd:fgh'; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'http://foo/asd:fgh'),
    (Base: 'http://foo/bar'; IsBaseHier: true; IsBaseFile: false; Test: ':foo'; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'http://foo/:foo'),
    (Base: 'http://foo/bar'; IsBaseHier: true; IsBaseFile: false; Test: ' hello world'; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'http://foo/hello%20world'),
    (Base: 'data:asdf'; IsBaseHier: false; IsBaseFile: false; Test: ':foo'; SucceedRelative: false; IsRel: false; SucceedResolve: false; Resolved: nil),
    (Base: 'data:asdf'; IsBaseHier: false; IsBaseFile: false; Test: 'bad('':foo'')'; SucceedRelative: false; IsRel: false; SucceedResolve: false; Resolved: nil),
    (Base: 'http://host/a'; IsBaseHier: true; IsBaseFile: false; Test: ';foo'; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'http://host/;foo'),
    (Base: 'http://host/a;'; IsBaseHier: true; IsBaseFile: false; Test: ';foo'; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'http://host/;foo'),
    (Base: 'http://host/a'; IsBaseHier: true; IsBaseFile: false; Test: ';/../bar'; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'http://host/bar'),
    (Base: 'http://host/a'; IsBaseHier: true; IsBaseFile: false; Test: '//another'; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'http://another/'),
    (Base: 'http://host/a'; IsBaseHier: true; IsBaseFile: false; Test: '//another/path?query#ref'; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'http://another/path?query#ref'),
    (Base: 'http://host/a'; IsBaseHier: true; IsBaseFile: false; Test: '///another/path'; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'http://another/path'),
    (Base: 'http://host/a'; IsBaseHier: true; IsBaseFile: false; Test: '//Another\path'; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'http://another/path'),
    (Base: 'http://host/a'; IsBaseHier: true; IsBaseFile: false; Test: '//'; SucceedRelative: true; IsRel: true; SucceedResolve: false; Resolved: 'http:'),
    (Base: 'http://host/a'; IsBaseHier: true; IsBaseFile: false; Test: '\/another/path'; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'http://another/path'),
    (Base: 'http://host/a'; IsBaseHier: true; IsBaseFile: false; Test: '/\Another\path'; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'http://another/path'),
    (Base: 'file:///C:/foo'; IsBaseHier: true; IsBaseFile: true; Test: 'http://host/'; SucceedRelative: true; IsRel: false; SucceedResolve: false; Resolved: nil),
    (Base: 'file:///C:/foo'; IsBaseHier: true; IsBaseFile: true; Test: 'bar'; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'file:///C:/bar'),
    (Base: 'file:///C:/foo'; IsBaseHier: true; IsBaseFile: true; Test: '../../../bar.html'; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'file:///C:/bar.html'),
    (Base: 'file:///C:/foo'; IsBaseHier: true; IsBaseFile: true; Test: '/../bar.html'; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'file:///C:/bar.html'),
    (Base: 'http://host/a'; IsBaseHier: true; IsBaseFile: false; Test: '\\another\path'; SucceedRelative: true; IsRel: false; SucceedResolve: false; Resolved: nil),
    (Base: 'file:///C:/something'; IsBaseHier: true; IsBaseFile: true; Test: '//c:/foo'; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'file:///C:/foo'),
    (Base: 'file:///C:/something'; IsBaseHier: true; IsBaseFile: true; Test: '//localhost/c:/foo'; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'file:///C:/foo'),
    (Base: 'file:///C:/foo'; IsBaseHier: true; IsBaseFile: true; Test: 'c:'; SucceedRelative: true; IsRel: false; SucceedResolve: false; Resolved: nil),
    (Base: 'file:///C:/foo'; IsBaseHier: true; IsBaseFile: true; Test: 'c:/foo'; SucceedRelative: true; IsRel: false; SucceedResolve: false; Resolved: nil),
    (Base: 'http://host/a'; IsBaseHier: true; IsBaseFile: false; Test: 'c:\foo'; SucceedRelative: true; IsRel: false; SucceedResolve: false; Resolved: nil),
    (Base: 'file:///C:/foo'; IsBaseHier: true; IsBaseFile: true; Test: '/z:/bar'; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'file:///Z:/bar'),
    (Base: 'file:///C:/foo'; IsBaseHier: true; IsBaseFile: true; Test: '/bar'; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'file:///C:/bar'),
    (Base: 'file://localhost/C:/foo'; IsBaseHier: true; IsBaseFile: true; Test: '/bar'; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'file://localhost/C:/bar'),
    (Base: 'file:///C:/foo/com/'; IsBaseHier: true; IsBaseFile: true; Test: '/bar'; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'file:///C:/bar'),
    (Base: 'file:///C:/something'; IsBaseHier: true; IsBaseFile: true; Test: '//somehost/path'; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'file://somehost/path'),
    (Base: 'file:///C:/something'; IsBaseHier: true; IsBaseFile: true; Test: '/\//somehost/path'; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'file://somehost/path'),
    (Base: 'http://host/a'; IsBaseHier: true; IsBaseFile: false; Test: '/c:\foo'; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'http://host/c:/foo'),
    (Base: 'http://host/a'; IsBaseHier: true; IsBaseFile: false; Test: '//c:\foo'; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'http://c/foo'),
    (Base: 'file://host/a'; IsBaseHier: true; IsBaseFile: true; Test: '/'; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'file://host/'),
    (Base: 'file://host/a'; IsBaseHier: true; IsBaseFile: true; Test: '//'; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'file:///'),
    (Base: 'file://host/a'; IsBaseHier: true; IsBaseFile: true; Test: '/b'; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'file://host/b'),
    (Base: 'file://host/a'; IsBaseHier: true; IsBaseFile: true; Test: '//b'; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'file://b/'),
    (Base: 'file:///foo.txt'; IsBaseHier: true; IsBaseFile: true; Test: '//host:80/bar.txt'; SucceedRelative: true; IsRel: true; SucceedResolve: false; Resolved: 'file://host:80/bar.txt'),
    (Base: 'filesystem:http://host/t/path'; IsBaseHier: true; IsBaseFile: false; Test: 'filesystem:http://host/t/path2'; SucceedRelative: true; IsRel: false; SucceedResolve: false; Resolved: nil),
    (Base: 'filesystem:http://host/t/path'; IsBaseHier: true; IsBaseFile: false; Test: 'filesystem:https://host/t/path2'; SucceedRelative: true; IsRel: false; SucceedResolve: false; Resolved: nil),
    (Base: 'filesystem:http://host/t/path'; IsBaseHier: true; IsBaseFile: false; Test: 'http://host/t/path2'; SucceedRelative: true; IsRel: false; SucceedResolve: false; Resolved: nil),
    (Base: 'http://host/t/path'; IsBaseHier: true; IsBaseFile: false; Test: 'filesystem:http://host/t/path2'; SucceedRelative: true; IsRel: false; SucceedResolve: false; Resolved: nil),
    (Base: 'filesystem:http://host/t/path'; IsBaseHier: true; IsBaseFile: false; Test: './path2'; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'filesystem:http://host/t/path2'),
    (Base: 'filesystem:http://host/t/path/'; IsBaseHier: true; IsBaseFile: false; Test: 'path2'; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'filesystem:http://host/t/path/path2'),
    (Base: 'filesystem:http://host/t/path'; IsBaseHier: true; IsBaseFile: false; Test: 'filesystem:http:path2'; SucceedRelative: true; IsRel: false; SucceedResolve: false; Resolved: nil),
    (Base: 'about:blank'; IsBaseHier: false; IsBaseFile: false; Test: 'http://X/A'; SucceedRelative: true; IsRel: false; SucceedResolve: true; Resolved: ''),
    (Base: 'about:blank'; IsBaseHier: false; IsBaseFile: false; Test: 'content://content.Provider/'; SucceedRelative: true; IsRel: false; SucceedResolve: true; Resolved: ''));
  {$else}
  RelativeCases: array[0..72] of TRelativeCase = (
    (Base: 'http://host/a'; IsBaseHier: true; IsBaseFile: false; Test: 'http://another/'; SucceedRelative: true; IsRel: false; SucceedResolve: false; Resolved: nil),
    (Base: 'http://host/a'; IsBaseHier: true; IsBaseFile: false; Test: 'http:////another/'; SucceedRelative: true; IsRel: false; SucceedResolve: false; Resolved: nil),
    (Base: 'http://foo/bar'; IsBaseHier: true; IsBaseFile: false; Test: ''; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'http://foo/bar'),
    (Base: 'http://foo/bar#ref'; IsBaseHier: true; IsBaseFile: false; Test: ''; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'http://foo/bar'),
    (Base: 'http://foo/bar#'; IsBaseHier: true; IsBaseFile: false; Test: ''; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'http://foo/bar'),
    (Base: 'http://foo/bar'; IsBaseHier: true; IsBaseFile: false; Test: '  another  '; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'http://foo/another'),
    (Base: 'http://foo/bar'; IsBaseHier: true; IsBaseFile: false; Test: '  .  '; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'http://foo/'),
    (Base: 'http://foo/bar'; IsBaseHier: true; IsBaseFile: false; Test: ' '#9' '; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'http://foo/bar'),
    (Base: 'http://host/a'; IsBaseHier: true; IsBaseFile: false; Test: 'http:path'; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'http://host/path'),
    (Base: 'http://host/a/'; IsBaseHier: true; IsBaseFile: false; Test: 'http:path'; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'http://host/a/path'),
    (Base: 'http://host/a'; IsBaseHier: true; IsBaseFile: false; Test: 'http:/path'; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'http://host/path'),
    (Base: 'http://host/a'; IsBaseHier: true; IsBaseFile: false; Test: 'HTTP:/path'; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'http://host/path'),
    (Base: 'http://host/a'; IsBaseHier: true; IsBaseFile: false; Test: 'https:host2'; SucceedRelative: true; IsRel: false; SucceedResolve: false; Resolved: nil),
    (Base: 'http://host/a'; IsBaseHier: true; IsBaseFile: false; Test: 'htto:/host2'; SucceedRelative: true; IsRel: false; SucceedResolve: false; Resolved: nil),
    (Base: 'http://host/a'; IsBaseHier: true; IsBaseFile: false; Test: '/b/c/d'; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'http://host/b/c/d'),
    (Base: 'http://host/a'; IsBaseHier: true; IsBaseFile: false; Test: '\b\c\d'; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'http://host/b/c/d'),
    (Base: 'http://host/a'; IsBaseHier: true; IsBaseFile: false; Test: '/b/../c'; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'http://host/c'),
    (Base: 'http://host/a?b#c'; IsBaseHier: true; IsBaseFile: false; Test: '/b/../c'; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'http://host/c'),
    (Base: 'http://host/a'; IsBaseHier: true; IsBaseFile: false; Test: '\b/../c?x#y'; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'http://host/c?x#y'),
    (Base: 'http://host/a?b#c'; IsBaseHier: true; IsBaseFile: false; Test: '/b/../c?x#y'; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'http://host/c?x#y'),
    (Base: 'http://host/a'; IsBaseHier: true; IsBaseFile: false; Test: 'b'; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'http://host/b'),
    (Base: 'http://host/a'; IsBaseHier: true; IsBaseFile: false; Test: 'bc/de'; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'http://host/bc/de'),
    (Base: 'http://host/a/'; IsBaseHier: true; IsBaseFile: false; Test: 'bc/de?query#ref'; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'http://host/a/bc/de?query#ref'),
    (Base: 'http://host/a/'; IsBaseHier: true; IsBaseFile: false; Test: '.'; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'http://host/a/'),
    (Base: 'http://host/a/'; IsBaseHier: true; IsBaseFile: false; Test: '..'; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'http://host/'),
    (Base: 'http://host/a/'; IsBaseHier: true; IsBaseFile: false; Test: './..'; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'http://host/'),
    (Base: 'http://host/a/'; IsBaseHier: true; IsBaseFile: false; Test: '../.'; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'http://host/'),
    (Base: 'http://host/a/'; IsBaseHier: true; IsBaseFile: false; Test: '././.'; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'http://host/a/'),
    (Base: 'http://host/a?query#ref'; IsBaseHier: true; IsBaseFile: false; Test: '../../../foo'; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'http://host/foo'),
    (Base: 'http://host/a'; IsBaseHier: true; IsBaseFile: false; Test: '?foo=bar'; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'http://host/a?foo=bar'),
    (Base: 'http://host/a?x=y#z'; IsBaseHier: true; IsBaseFile: false; Test: '?'; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'http://host/a?'),
    (Base: 'http://host/a?x=y#z'; IsBaseHier: true; IsBaseFile: false; Test: '?foo=bar#com'; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'http://host/a?foo=bar#com'),
    (Base: 'http://host/a'; IsBaseHier: true; IsBaseFile: false; Test: '#ref'; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'http://host/a#ref'),
    (Base: 'http://host/a#b'; IsBaseHier: true; IsBaseFile: false; Test: '#'; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'http://host/a#'),
    (Base: 'http://host/a?foo=bar#hello'; IsBaseHier: true; IsBaseFile: false; Test: '#bye'; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'http://host/a?foo=bar#bye'),
    (Base: 'data:foobar'; IsBaseHier: false; IsBaseFile: false; Test: 'baz.html'; SucceedRelative: false; IsRel: false; SucceedResolve: false; Resolved: nil),
    (Base: 'data:foobar'; IsBaseHier: false; IsBaseFile: false; Test: 'data:baz'; SucceedRelative: true; IsRel: false; SucceedResolve: false; Resolved: nil),
    (Base: 'data:foobar'; IsBaseHier: false; IsBaseFile: false; Test: 'data:/base'; SucceedRelative: true; IsRel: false; SucceedResolve: false; Resolved: nil),
    (Base: 'data:foobar'; IsBaseHier: false; IsBaseFile: false; Test: 'http://host/'; SucceedRelative: true; IsRel: false; SucceedResolve: false; Resolved: nil),
    (Base: 'data:foobar'; IsBaseHier: false; IsBaseFile: false; Test: 'http:host'; SucceedRelative: true; IsRel: false; SucceedResolve: false; Resolved: nil),
    (Base: 'data:foobar'; IsBaseHier: false; IsBaseFile: false; Test: ''; SucceedRelative: false; IsRel: false; SucceedResolve: false; Resolved: nil),
    (Base: 'http://foo/bar'; IsBaseHier: true; IsBaseFile: false; Test: './asd:fgh'; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'http://foo/asd:fgh'),
    (Base: 'http://foo/bar'; IsBaseHier: true; IsBaseFile: false; Test: ':foo'; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'http://foo/:foo'),
    (Base: 'http://foo/bar'; IsBaseHier: true; IsBaseFile: false; Test: ' hello world'; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'http://foo/hello%20world'),
    (Base: 'data:asdf'; IsBaseHier: false; IsBaseFile: false; Test: ':foo'; SucceedRelative: false; IsRel: false; SucceedResolve: false; Resolved: nil),
    (Base: 'data:asdf'; IsBaseHier: false; IsBaseFile: false; Test: 'bad('':foo'')'; SucceedRelative: false; IsRel: false; SucceedResolve: false; Resolved: nil),
    (Base: 'http://host/a'; IsBaseHier: true; IsBaseFile: false; Test: ';foo'; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'http://host/;foo'),
    (Base: 'http://host/a;'; IsBaseHier: true; IsBaseFile: false; Test: ';foo'; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'http://host/;foo'),
    (Base: 'http://host/a'; IsBaseHier: true; IsBaseFile: false; Test: ';/../bar'; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'http://host/bar'),
    (Base: 'http://host/a'; IsBaseHier: true; IsBaseFile: false; Test: '//another'; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'http://another/'),
    (Base: 'http://host/a'; IsBaseHier: true; IsBaseFile: false; Test: '//another/path?query#ref'; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'http://another/path?query#ref'),
    (Base: 'http://host/a'; IsBaseHier: true; IsBaseFile: false; Test: '///another/path'; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'http://another/path'),
    (Base: 'http://host/a'; IsBaseHier: true; IsBaseFile: false; Test: '//Another\path'; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'http://another/path'),
    (Base: 'http://host/a'; IsBaseHier: true; IsBaseFile: false; Test: '//'; SucceedRelative: true; IsRel: true; SucceedResolve: false; Resolved: 'http:'),
    (Base: 'http://host/a'; IsBaseHier: true; IsBaseFile: false; Test: '\/another/path'; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'http://another/path'),
    (Base: 'http://host/a'; IsBaseHier: true; IsBaseFile: false; Test: '/\Another\path'; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'http://another/path'),
    (Base: 'http://host/a'; IsBaseHier: true; IsBaseFile: false; Test: '\\Another\path'; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'http://another/path'),
    (Base: 'http://host/a'; IsBaseHier: true; IsBaseFile: false; Test: '/c:\foo'; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'http://host/c:/foo'),
    (Base: 'http://host/a'; IsBaseHier: true; IsBaseFile: false; Test: '//c:\foo'; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'http://c/foo'),
    (Base: 'file://host/a'; IsBaseHier: true; IsBaseFile: true; Test: '/'; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'file://host/'),
    (Base: 'file://host/a'; IsBaseHier: true; IsBaseFile: true; Test: '//'; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'file:///'),
    (Base: 'file://host/a'; IsBaseHier: true; IsBaseFile: true; Test: '/b'; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'file://host/b'),
    (Base: 'file://host/a'; IsBaseHier: true; IsBaseFile: true; Test: '//b'; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'file://b/'),
    (Base: 'file:///foo.txt'; IsBaseHier: true; IsBaseFile: true; Test: '//host:80/bar.txt'; SucceedRelative: true; IsRel: true; SucceedResolve: false; Resolved: 'file://host:80/bar.txt'),
    (Base: 'filesystem:http://host/t/path'; IsBaseHier: true; IsBaseFile: false; Test: 'filesystem:http://host/t/path2'; SucceedRelative: true; IsRel: false; SucceedResolve: false; Resolved: nil),
    (Base: 'filesystem:http://host/t/path'; IsBaseHier: true; IsBaseFile: false; Test: 'filesystem:https://host/t/path2'; SucceedRelative: true; IsRel: false; SucceedResolve: false; Resolved: nil),
    (Base: 'filesystem:http://host/t/path'; IsBaseHier: true; IsBaseFile: false; Test: 'http://host/t/path2'; SucceedRelative: true; IsRel: false; SucceedResolve: false; Resolved: nil),
    (Base: 'http://host/t/path'; IsBaseHier: true; IsBaseFile: false; Test: 'filesystem:http://host/t/path2'; SucceedRelative: true; IsRel: false; SucceedResolve: false; Resolved: nil),
    (Base: 'filesystem:http://host/t/path'; IsBaseHier: true; IsBaseFile: false; Test: './path2'; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'filesystem:http://host/t/path2'),
    (Base: 'filesystem:http://host/t/path/'; IsBaseHier: true; IsBaseFile: false; Test: 'path2'; SucceedRelative: true; IsRel: true; SucceedResolve: true; Resolved: 'filesystem:http://host/t/path/path2'),
    (Base: 'filesystem:http://host/t/path'; IsBaseHier: true; IsBaseFile: false; Test: 'filesystem:http:path2'; SucceedRelative: true; IsRel: false; SucceedResolve: false; Resolved: nil),
    (Base: 'about:blank'; IsBaseHier: false; IsBaseFile: false; Test: 'http://X/A'; SucceedRelative: true; IsRel: false; SucceedResolve: true; Resolved: ''),
    (Base: 'about:blank'; IsBaseHier: false; IsBaseFile: false; Test: 'content://content.Provider/'; SucceedRelative: true; IsRel: false; SucceedResolve: true; Resolved: ''));
  {$endif}

  { the port of each scheme }
  DefaultPortCases: array[0..10] of TDefaultPortCase = (
    (Scheme: 'http'; ExpectedPort: 80),
    (Scheme: 'https'; ExpectedPort: 443),
    (Scheme: 'ftp'; ExpectedPort: 21),
    (Scheme: 'ws'; ExpectedPort: 80),
    (Scheme: 'wss'; ExpectedPort: 443),
    (Scheme: 'fake-scheme'; ExpectedPort: PORT_UNSPECIFIED),
    (Scheme: 'HTTP'; ExpectedPort: PORT_UNSPECIFIED),
    (Scheme: 'HTTPS'; ExpectedPort: PORT_UNSPECIFIED),
    (Scheme: 'FTP'; ExpectedPort: PORT_UNSPECIFIED),
    (Scheme: 'WS'; ExpectedPort: PORT_UNSPECIFIED),
    (Scheme: 'WSS'; ExpectedPort: PORT_UNSPECIFIED));

  { where a drive letter stands, if there is one }
  DriveCases: array[0..13] of TDriveCase = (
    (Spec: '/'; First: 0; EndPos: -1; ExpectedDriveLetterPos: npos),
    (Spec: 'c:/foo'; First: 0; EndPos: -1; ExpectedDriveLetterPos: 0),
    (Spec: '/c:/foo'; First: 0; EndPos: -1; ExpectedDriveLetterPos: 1),
    (Spec: '//c:/foo'; First: 0; EndPos: -1; ExpectedDriveLetterPos: npos),
    (Spec: '\C|\foo'; First: 0; EndPos: -1; ExpectedDriveLetterPos: 1),
    (Spec: '/cd:/foo'; First: 0; EndPos: -1; ExpectedDriveLetterPos: npos),
    (Spec: '/./c:/foo'; First: 0; EndPos: -1; ExpectedDriveLetterPos: 3),
    (Spec: '/.//c:/foo'; First: 0; EndPos: -1; ExpectedDriveLetterPos: npos),
    (Spec: '/././c:/foo'; First: 0; EndPos: -1; ExpectedDriveLetterPos: 5),
    (Spec: '/abc/c:/foo'; First: 0; EndPos: -1; ExpectedDriveLetterPos: npos),
    (Spec: '/abc/./../c:/foo'; First: 0; EndPos: -1; ExpectedDriveLetterPos: 10),
    (Spec: '/c:/c:/foo'; First: 3; EndPos: -1; ExpectedDriveLetterPos: 1),
    (Spec: '/c:/foo'; First: 3; EndPos: -1; ExpectedDriveLetterPos: npos),
    (Spec: '/c:/foo'; First: 0; EndPos: 1; ExpectedDriveLetterPos: npos));

  { a host that nobody takes apart }
  OpaqueHostCases: array[0..8] of TDualComponentCase = (
    (Input8: ''; Input16: ''; Expected: ''; ExpectedComponent: (Start: 0; Len: -1); ExpectedSuccess: true),
    (Input8: 'google.com'; Input16: 'google.com'; Expected: 'google.com'; ExpectedComponent: (Start: 0; Len: 10); ExpectedSuccess: true),
    (Input8: 'gooGle.com'; Input16: 'gooGle.com'; Expected: 'gooGle.com'; ExpectedComponent: (Start: 0; Len: 10); ExpectedSuccess: true),
    (Input8: #$41; Input16: #$0041; Expected: 'A'; ExpectedComponent: (Start: 0; Len: 1); ExpectedSuccess: true),
    (Input8: #$61; Input16: #$0061; Expected: 'a'; ExpectedComponent: (Start: 0; Len: 1); ExpectedSuccess: true),
    (Input8: #16; Input16: #16; Expected: '%10'; ExpectedComponent: (Start: 0; Len: 3); ExpectedSuccess: true),
    (Input8: '%41'; Input16: '%41'; Expected: '%41'; ExpectedComponent: (Start: 0; Len: 3); ExpectedSuccess: true),
    (Input8: '%zz'; Input16: '%zz'; Expected: '%zz'; ExpectedComponent: (Start: 0; Len: 3); ExpectedSuccess: true),
    (Input8: #$E3#$81#$82; Input16: #$3042; Expected: '%E3%81%82'; ExpectedComponent: (Start: 0; Len: 9); ExpectedSuccess: true));

  NonSpecialIPv6Cases: array[0..10] of TIPAddressCase = (
    (Input8: '192.168.0.1'; Input16: '192.168.0.1'; Expected: '192.168.0.1'; ExpectedComponent: (Start: 0; Len: 11); ExpectedFamily: TFamily.NEUTRAL; ExpectedNumIpv4Components: 0; ExpectedAddressHex: ''),
    (Input8: '192'; Input16: '192'; Expected: '192'; ExpectedComponent: (Start: 0; Len: 3); ExpectedFamily: TFamily.NEUTRAL; ExpectedNumIpv4Components: 0; ExpectedAddressHex: ''),
    (Input8: '192.168.0.257'; Input16: '192.168.0.257'; Expected: '192.168.0.257'; ExpectedComponent: (Start: 0; Len: 13); ExpectedFamily: TFamily.NEUTRAL; ExpectedNumIpv4Components: 0; ExpectedAddressHex: ''),
    (Input8: '[1:0:0:2::3:0]'; Input16: '[1:0:0:2::3:0]'; Expected: '[1::2:0:0:3:0]'; ExpectedComponent: (Start: 0; Len: 14); ExpectedFamily: TFamily.IPV6; ExpectedNumIpv4Components: -1; ExpectedAddressHex: '00010000000000020000000000030000'),
    (Input8: '[::]'; Input16: '[::]'; Expected: '[::]'; ExpectedComponent: (Start: 0; Len: 4); ExpectedFamily: TFamily.IPV6; ExpectedNumIpv4Components: -1; ExpectedAddressHex: '00000000000000000000000000000000'),
    (Input8: '#[::]'; Input16: '#[::]'; Expected: ''; ExpectedComponent: (Start: 0; Len: -1); ExpectedFamily: TFamily.BROKEN; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: '[]'; Input16: '[]'; Expected: '[]'; ExpectedComponent: (Start: 0; Len: -1); ExpectedFamily: TFamily.BROKEN; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: 'a]'; Input16: 'a]'; Expected: 'a]'; ExpectedComponent: (Start: 0; Len: -1); ExpectedFamily: TFamily.BROKEN; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: '[a'; Input16: '[a'; Expected: '[a'; ExpectedComponent: (Start: 0; Len: -1); ExpectedFamily: TFamily.BROKEN; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: 'a[]'; Input16: 'a[]'; Expected: 'a[]'; ExpectedComponent: (Start: 0; Len: -1); ExpectedFamily: TFamily.BROKEN; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''),
    (Input8: '[]a'; Input16: '[]a'; Expected: '[]a'; ExpectedComponent: (Start: 0; Len: -1); ExpectedFamily: TFamily.BROKEN; ExpectedNumIpv4Components: -1; ExpectedAddressHex: ''));

  { numbers to the base 8, 10 or 16 }
  StringToUint64Cases: array[0..32] of TStringToUint64Case = (
    (Input: '1'; Base: 10; Expected: 1),
    (Input: '-1'; Base: 10; Expected: 0),
    (Input: 'a'; Base: 10; Expected: 0),
    (Input: 'a'; Base: 16; Expected: 10),
    (Input: '123'; Base: 10; Expected: 123),
    (Input: '0'; Base: 10; Expected: 0),
    (Input: '18446744073709551615'; Base: 10; Expected: QWord($FFFFFFFFFFFFFFFF)),
    (Input: '1A'; Base: 16; Expected: 26),
    (Input: 'FF'; Base: 16; Expected: 255),
    (Input: 'FFFFFFFFFFFFFFFF'; Base: 16; Expected: QWord($FFFFFFFFFFFFFFFF)),
    (Input: '10'; Base: 8; Expected: 8),
    (Input: '77'; Base: 8; Expected: 63),
    (Input: '1010'; Base: 2; Expected: 10),
    (Input: '1111'; Base: 2; Expected: 15),
    (Input: '1000000000000000000000000000000000000000000000000000000000000000'; Base: 2; Expected: QWord($8000000000000000)),
    (Input: '123Z'; Base: 10; Expected: 123),
    (Input: '1G'; Base: 16; Expected: 1),
    (Input: '08'; Base: 8; Expected: 0),
    (Input: ''; Base: 10; Expected: 0),
    (Input: ' 1'; Base: 10; Expected: 0),
    (Input: '+2'; Base: 10; Expected: 0),
    (Input: '0644'; Base: 10; Expected: 644),
    (Input: '0xFF'; Base: 10; Expected: 0),
    (Input: '0xFF'; Base: 16; Expected: 0),
    (Input: '1e10'; Base: 10; Expected: 1),
    (Input: 'eF'; Base: 16; Expected: 239),
    (Input: '1z'; Base: 36; Expected: 71),
    (Input: '1 001'; Base: 10; Expected: 1),
    (Input: '1,001'; Base: 10; Expected: 1),
    (Input: '1_001'; Base: 10; Expected: 1),
    (Input: '1''001'; Base: 10; Expected: 1),
    (Input: '1.001'; Base: 10; Expected: 1),
    (Input: '1000000000000000F'; Base: 16; Expected: 15));

{ the original's tests have this one on }
procedure Setup;
begin
  kDisallowSpaceCharacterInURLHostParsing := True;
end;

procedure TearDown;
begin
  kDisallowSpaceCharacterInURLHostParsing := False;
end;

{ a name for the message when a case fails }
function Name(Input8: PAnsiChar; Input16: PWideChar): string;
begin
  if Input8 <> nil then Result := Input8 else Result := UTF16ToUTF8(Z(Input16));
end;

{ where a part begins and how long it is }
procedure ExpectComponent(const Wanted, Got: TComponent; const What: string);
begin
  EXPECT_EQ(Wanted.Start, Got.Start, What + ': where it begins');
  EXPECT_EQ(Wanted.Len, Got.Len, What + ': its length');
end;

procedure ExpectOutput(Wanted: PAnsiChar; const Got: TCanonOutput; const What: string);
begin
  EXPECT_EQ(Z(Wanted), Got.View, What);
end;

{ the bytes of the address, so that they can be compared as text }
function AddressHex(const HostInfo: TCanonHostInfo): RawByteString;
begin
  Result := HexEncode(SV(PAnsiChar(@HostInfo.Address), HostInfo.AddressLength));
end;

{ one to four bytes, and the last character that there is }
procedure TestDoAppendUTF8;
var C: TUtf8Case; Output: TCanonOutput;
begin
  for C in Utf8Cases do
  begin
    Output.SetLength(0);
    AppendUtf8Value(C.Input, Output);
    ExpectOutput(C.Output, Output, C.Output);
  end;
end;

{ what is not right becomes the character for that, and the answer is no }
procedure TestUTF;
var C: TUtfCase; Output: TCanonOutput; Success: Boolean; I: SizeInt;
begin
  for C in UtfCases do
  begin
    if C.Input8 <> nil then
    begin
      Output.SetLength(0);
      Success := True;
      I := 0;
      while I < Z(C.Input8).Len do
      begin
        Success := AppendUtf8EscapedChar(Z(C.Input8), I, Output) and Success;
        Inc(I);
      end;
      EXPECT_TRUE(Success = C.ExpectedSuccess, C.Output);
      ExpectOutput(C.Output, Output, C.Output);
    end;
    if C.Input16 <> nil then
    begin
      Output.SetLength(0);
      Success := True;
      I := 0;
      while I < Z(C.Input16).Len do
      begin
        Success := AppendUtf8EscapedChar(Z(C.Input16), I, Output) and Success;
        Inc(I);
      end;
      EXPECT_TRUE(Success = C.ExpectedSuccess, C.Output);
      ExpectOutput(C.Output, Output, C.Output);
    end;
    if (C.Input8 <> nil) and (C.Input16 <> nil) and C.ExpectedSuccess then
    begin
      { and are the two the same? }
      EXPECT_EQ(Z(C.Input8), UTF16ToUTF8(Z(C.Input16)));
      EXPECT_EQ(Z(C.Input16), UTF8ToUTF16(Z(C.Input8)));
    end;
  end;
end;

{ in small letters, with a colon behind it }
procedure TestScheme;
var C: TComponentCase; Output, Output2, Output3: TCanonOutput; OutComp: TComponent;
begin
  for C in SchemeCases do
  begin
    Output.SetLength(0);
    EXPECT_TRUE(CanonicalizeScheme(Z(C.Input), Output, OutComp) = C.ExpectedSuccess, C.Input);
    ExpectOutput(C.Expected, Output, C.Input);
    ExpectComponent(C.ExpectedComponent, OutComp, C.Input);
    { and the same in UTF-16 }
    Output2.SetLength(0);
    EXPECT_TRUE(CanonicalizeScheme(SV(UTF8ToUTF16(Z(C.Input))), Output2, OutComp) = C.ExpectedSuccess, C.Input);
    ExpectOutput(C.Expected, Output2, C.Input);
    ExpectComponent(C.ExpectedComponent, OutComp, C.Input);
  end;
  { one that is not there }
  EXPECT_FALSE(CanonicalizeScheme(TStringView.NoView, Output3, OutComp));
  ExpectOutput(':', Output3, 'none');
  ExpectComponent(Component(0, 0), OutComp, 'none');
end;

procedure TestHost;
var C: TIPAddressCase; Wide: Boolean; Output, Output2: TCanonOutput; OutComp: TComponent; Success: Boolean; HostInfo: TCanonHostInfo; What: string;
begin
  Setup;
  { with 8 and with 16 bits, if the case has both }
  for C in HostCases do
    for Wide := False to True do
    begin
      if Wide and (C.Input16 = nil) or not Wide and (C.Input8 = nil) then Continue;
      What := Name(C.Input8, C.Input16);
      if Wide then What := What + ' (UTF-16)';
      Output.SetLength(0);
      if Wide then Success := CanonicalizeHost(Z(C.Input16), Component(0, Z(C.Input16).Len), Output, OutComp)
      else Success := CanonicalizeHost(Z(C.Input8), Component(0, Z(C.Input8).Len), Output, OutComp);
      EXPECT_TRUE(Success = (C.ExpectedFamily <> TFamily.BROKEN), What);
      ExpectOutput(C.Expected, Output, What);
      ExpectComponent(C.ExpectedComponent, OutComp, What);
      { the same again, with more to say }
      Output2.SetLength(0);
      if Wide then CanonicalizeHostVerbose(Z(C.Input16), Component(0, Z(C.Input16).Len), Output2, HostInfo)
      else CanonicalizeHostVerbose(Z(C.Input8), Component(0, Z(C.Input8).Len), Output2, HostInfo);
      EXPECT_EQ(Ord(C.ExpectedFamily), Ord(HostInfo.Family), What);
      ExpectOutput(C.Expected, Output2, What);
      ExpectComponent(C.ExpectedComponent, HostInfo.OutHost, What);
      EXPECT_EQ(Z(C.ExpectedAddressHex), AddressHex(HostInfo), What);
      if C.ExpectedFamily = TFamily.IPV4 then EXPECT_EQ(C.ExpectedNumIpv4Components, HostInfo.NumIpv4Components, What);
    end;
  TearDown;
end;

{ which signs may be a host by themselves }
procedure TestSpecialHostPuncutationChar;
const
  AllowedHostChars: array[0..17] of AnsiChar = ('!', '"', '$', '&', #39, '(', ')', '+', ',', '-', '.', ';', '=', '_', '`',
    '{', '}', '~');
  ForbiddenHostChars: array[0..12] of AnsiChar = (' ', '#', '/', ':', '<', '>', '?', '@', '[', '\', ']', '^', '|');
var C: AnsiChar; Output: TCanonOutput; OutComp: TComponent;
begin
  Setup;
  { with * it is another thing: it stays, but escaped, where the standard has
    it as it is }
  for C in AllowedHostChars do
  begin
    Output.SetLength(0);
    EXPECT_TRUE(CanonicalizeSpecialHost(SV(@C, 1), Component(0, 1), Output, OutComp), C);
    EXPECT_EQ(RawByteString(C), Output.ToString);
  end;
  for C in ForbiddenHostChars do
  begin
    Output.SetLength(0);
    EXPECT_FALSE(CanonicalizeSpecialHost(SV(@C, 1), Component(0, 1), Output, OutComp), C);
  end;
  Output.SetLength(0);
  EXPECT_TRUE(CanonicalizeSpecialHost(SV('*'), Component(0, 1), Output, OutComp));
  ExpectOutput('%2A', Output, '*');
  TearDown;
end;

{ for the other schemes also those that would be removed before }
procedure TestForbiddenHostCodePoint;
const
  ForbiddenHostChars: array[0..15] of AnsiChar = (#9, #10, #13, ' ', '#', '/', ':', '<', '>', '?', '@', '[', '\', ']', '^', '|');
var C: AnsiChar; Output: TCanonOutput; OutComp: TComponent;
begin
  Setup;
  for C in ForbiddenHostChars do
  begin
    Output.SetLength(0);
    EXPECT_FALSE(CanonicalizeNonSpecialHost(SV(@C, 1), Component(0, 1), Output, OutComp), C);
  end;
  EXPECT_FALSE(CanonicalizeNonSpecialHost(SV('a'#0'b'), Component(0, 3), Output, OutComp));
  TearDown;
end;

procedure TestIPv4;
var C: TIPAddressCase; Wide: Boolean; Output: TCanonOutput; HostInfo: TCanonHostInfo; What: string;
begin
  for C in IPv4Cases do
    for Wide := False to True do
    begin
      What := Name(C.Input8, nil);
      if Wide then What := What + ' (UTF-16)';
      Output.SetLength(0);
      if Wide then CanonicalizeIPAddress(Z(C.Input16), Output, HostInfo)
      else CanonicalizeIPAddress(Z(C.Input8), Output, HostInfo);
      EXPECT_EQ(Ord(C.ExpectedFamily), Ord(HostInfo.Family), What);
      EXPECT_EQ(Z(C.ExpectedAddressHex), AddressHex(HostInfo), What);
      if HostInfo.Family = TFamily.IPV4 then
      begin
        ExpectOutput(C.Expected, Output, What);
        ExpectComponent(C.ExpectedComponent, HostInfo.OutHost, What);
        EXPECT_EQ(C.ExpectedNumIpv4Components, HostInfo.NumIpv4Components, What);
      end;
    end;
end;

{ as with four numbers, but without counting them }
procedure TestIPv6;
var C: TIPAddressCase; Wide: Boolean; Output: TCanonOutput; HostInfo: TCanonHostInfo; What: string;
begin
  for C in IPv6Cases do
    for Wide := False to True do
    begin
      What := Name(C.Input8, nil);
      if Wide then What := What + ' (UTF-16)';
      Output.SetLength(0);
      if Wide then CanonicalizeIPAddress(Z(C.Input16), Output, HostInfo)
      else CanonicalizeIPAddress(Z(C.Input8), Output, HostInfo);
      EXPECT_EQ(Ord(C.ExpectedFamily), Ord(HostInfo.Family), What);
      EXPECT_EQ(Z(C.ExpectedAddressHex), AddressHex(HostInfo), What);
      if HostInfo.Family = TFamily.IPV6 then
      begin
        ExpectOutput(C.Expected, Output, What);
        ExpectComponent(C.ExpectedComponent, HostInfo.OutHost, What);
      end;
    end;
end;

{ no text at all }
procedure TestIPEmpty;
var Output: TCanonOutput; HostInfo: TCanonHostInfo;
begin
  { these must not end the program }
  CanonicalizeIPAddress(SV(nil, 0), Output, HostInfo);
  EXPECT_FALSE(HostInfo.IsIPAddress);
  CanonicalizeIPAddress(SV(''), Output, HostInfo);
  EXPECT_FALSE(HostInfo.IsIPAddress);
end;

{ This is a part of a host: IP addresses are not made canonical }
procedure TestCanonicalizeHostSubstring;
var A, B, C, D: TCanonOutput;
begin
  EXPECT_TRUE(CanonicalizeHostSubstring(SV('M'#$C3#$9C'NCHEN.com'), A));
  ExpectOutput('xn--mnchen-3ya.com', A, 'München');
  EXPECT_FALSE(CanonicalizeHostSubstring(u(#$FDD0'zyx.com'), B));
  ExpectOutput('%EF%B7%90zyx.com', B, 'not a character');
  EXPECT_TRUE(CanonicalizeHostSubstring(SV(''), C));
  ExpectOutput('', C, 'nothing');
  EXPECT_TRUE(CanonicalizeHostSubstring(SV('01.02.03.04'), D));
  ExpectOutput('01.02.03.04', D, '01.02.03.04');
end;

{ found by the parser first, as in real use }
procedure TestUserInfo;
var C: TUserComponentCase; Parsed: TParsed; Output: TCanonOutput; OutUser, OutPass: TComponent; Wide: UnicodeString; What: string;
begin
  for C in UserInfoCases do
  begin
    What := C.Input;
    Parsed := ParseStandardUrl(Z(C.Input));
    Output.SetLength(0);
    EXPECT_TRUE(CanonicalizeUserInfo(Parsed.Username.MaybeAsViewOn(Z(C.Input)), Parsed.Password.MaybeAsViewOn(Z(C.Input)),
      Output, OutUser, OutPass) = C.ExpectedSuccess, What);
    ExpectOutput(C.Expected, Output, What);
    ExpectComponent(C.ExpectedUsername, OutUser, What);
    ExpectComponent(C.ExpectedPassword, OutPass, What);
    { and the same in UTF-16 }
    Wide := UTF8ToUTF16(Z(C.Input));
    Output.SetLength(0);
    EXPECT_TRUE(CanonicalizeUserInfo(Parsed.Username.MaybeAsViewOn(SV(Wide)), Parsed.Password.MaybeAsViewOn(SV(Wide)),
      Output, OutUser, OutPass) = C.ExpectedSuccess, What);
    ExpectOutput(C.Expected, Output, What);
    ExpectComponent(C.ExpectedUsername, OutUser, What);
    ExpectComponent(C.ExpectedPassword, OutPass, What);
  end;
end;

procedure TestPort;
var C: TPortCase; Output: TCanonOutput; OutComp: TComponent;
begin
  for C in PortCases do
  begin
    Output.SetLength(0);
    EXPECT_TRUE(CanonicalizePort(Z(C.Input), C.DefaultPort, Output, OutComp) = C.ExpectedSuccess, C.Input);
    ExpectOutput(C.Expected, Output, C.Input);
    ExpectComponent(C.ExpectedComponent, OutComp, C.Input);
    { and the same in UTF-16 }
    Output.SetLength(0);
    EXPECT_TRUE(CanonicalizePort(SV(UTF8ToUTF16(Z(C.Input))), C.DefaultPort, Output, OutComp) = C.ExpectedSuccess, C.Input);
    ExpectOutput(C.Expected, Output, C.Input);
    ExpectComponent(C.ExpectedComponent, OutComp, C.Input);
  end;
end;

type
  TPathKind = (pkSpecial, pkNonSpecial, pkPartial);

{ for each of the three kinds of paths }
procedure DoPathTest(const Cases: array of TDualComponentCase; Kind: TPathKind);
var C: TDualComponentCase; Output: TCanonOutput; OutComp: TComponent; Success: Boolean; What: string;
begin
  for C in Cases do
  begin
    What := Name(C.Input8, C.Input16);
    if C.Input8 <> nil then
    begin
      Output.SetLength(0);
      case Kind of
        pkSpecial: Success := CanonicalizePath(Z(C.Input8), TCanonMode.kSpecialURL, Output, OutComp);
        pkNonSpecial: Success := CanonicalizePath(Z(C.Input8), TCanonMode.kNonSpecialURL, Output, OutComp);
      else
        Success := CanonicalizePartialPath(Z(C.Input8), Output, OutComp);
      end;
      EXPECT_TRUE(Success = C.ExpectedSuccess, What);
      ExpectComponent(C.ExpectedComponent, OutComp, What);
      ExpectOutput(C.Expected, Output, What);
    end;
    { the same with 16 bits }
    if C.Input16 <> nil then
    begin
      Output.SetLength(0);
      case Kind of
        pkSpecial: Success := CanonicalizePath(Z(C.Input16), TCanonMode.kSpecialURL, Output, OutComp);
        pkNonSpecial: Success := CanonicalizePath(Z(C.Input16), TCanonMode.kNonSpecialURL, Output, OutComp);
      else
        Success := CanonicalizePartialPath(Z(C.Input16), Output, OutComp);
      end;
      EXPECT_TRUE(Success = C.ExpectedSuccess, What);
      ExpectComponent(C.ExpectedComponent, OutComp, What);
      ExpectOutput(C.Expected, Output, What);
    end;
  end;
end;

procedure TestSpecialPath;
var Output: TCanonOutput; OutComp: TComponent;
begin
  DoPathTest(CommonPathCases, pkSpecial);
  { with a #0 in it }
  EXPECT_TRUE(CanonicalizePath(SV('/ab'#0'c'), TCanonMode.kSpecialURL, Output, OutComp));
  ExpectOutput('/ab%00c', Output, '#0');
  DoPathTest(SpecialPathCases, pkSpecial);
end;

procedure TestNonSpecialPath;
begin
  DoPathTest(CommonPathCases, pkNonSpecial);
  DoPathTest(NonSpecialPathCases, pkNonSpecial);
end;

procedure TestPartialPath;
begin
  DoPathTest(CommonPathCases, pkPartial);
  DoPathTest(PartialPathCases, pkPartial);
end;

{ the switch is as in the original only for this test }
procedure TestDecodesPercentDot;
begin
  kPreservePercentEncodedDotInPath := False;
  DoPathTest(PercentDotCases, pkSpecial);
  kPreservePercentEncodedDotInPath := True;
end;

{ without a set of characters it is taken as UTF-8 }
procedure TestQuery;
var C: TQueryCase; Output, Output2: TCanonOutput; OutComp: TComponent;
begin
  for C in QueryCases do
  begin
    if C.Input8 <> nil then
    begin
      Output.SetLength(0);
      CanonicalizeQuery(Z(C.Input8), nil, Output, OutComp);
      ExpectOutput(C.Expected, Output, Name(C.Input8, C.Input16));
    end;
    if C.Input16 <> nil then
    begin
      Output.SetLength(0);
      CanonicalizeQuery(Z(C.Input16), nil, Output, OutComp);
      ExpectOutput(C.Expected, Output, Name(C.Input8, C.Input16) + ' (UTF-16)');
    end;
  end;
  CanonicalizeQuery(SV('a '#0'z'#1), nil, Output2, OutComp);
  ExpectOutput('?a%20%00z%01', Output2, '#0');
end;

procedure TestRef;
var C: TDualComponentCase; Output, Output2: TCanonOutput; OutComp: TComponent; What: string;
begin
  for C in RefCases do
  begin
    What := Name(C.Input8, C.Input16);
    if C.Input8 <> nil then
    begin
      Output.SetLength(0);
      CanonicalizeRef(Z(C.Input8), Output, OutComp);
      ExpectComponent(C.ExpectedComponent, OutComp, What);
      ExpectOutput(C.Expected, Output, What);
    end;
    if C.Input16 <> nil then
    begin
      Output.SetLength(0);
      CanonicalizeRef(Z(C.Input16), Output, OutComp);
      ExpectComponent(C.ExpectedComponent, OutComp, What);
      ExpectOutput(C.Expected, Output, What);
    end;
  end;
  CanonicalizeRef(SV('ab'#0'z'), Output2, OutComp);
  ExpectComponent(Component(1, 6), OutComp, '#0');
  ExpectOutput('#ab%00z', Output2, '#0');
end;

{ all the parts together }
procedure TestCanonicalizeStandardUrl;
var C: TUrlCase; Output: TCanonOutput; OutParsed: TParsed;
begin
  Setup;
  for C in StandardUrlCases do
  begin
    Output.SetLength(0);
    EXPECT_TRUE(CanonicalizeStandardUrl(Z(C.Input), ParseStandardUrl(Z(C.Input)),
      TSchemeType.SCHEME_WITH_HOST_PORT_AND_USER_INFORMATION, nil, Output, OutParsed) = C.ExpectedSuccess, C.Input);
    ExpectOutput(C.Expected, Output, C.Input);
  end;
  TearDown;
end;

procedure TestCanonicalizeNonSpecialUrl;
var C: TUrlCase; Output: TCanonOutput; OutParsed: TParsed;
begin
  for C in NonSpecialUrlCases do
  begin
    Output.SetLength(0);
    OutParsed.Clear;
    EXPECT_TRUE(CanonicalizeNonSpecialUrl(Z(C.Input), ParseNonSpecialUrl(Z(C.Input)), nil, Output, OutParsed) =
      C.ExpectedSuccess, C.Input);
    ExpectOutput(C.Expected, Output, C.Input);
  end;
end;

procedure TestCanonicalizeNonSpecialUrlOutputParsed;
var C: TOutputParsedCase; Output: TCanonOutput; OutParsed: TParsed;
begin
  for C in OutputParsedCases do
  begin
    Output.SetLength(0);
    OutParsed.Clear;
    EXPECT_TRUE(CanonicalizeNonSpecialUrl(Z(C.Input), ParseNonSpecialUrl(Z(C.Input)), nil, Output, OutParsed), C.Input);
    ExpectComponent(C.ExpectedHost, OutParsed.Host, C.Input);
    EXPECT_EQ(C.ExpectedLength, OutParsed.Length, C.Input);
  end;
end;

{ a part that is to be taken away }
function IsDeleted(Part: PAnsiChar): Boolean;
begin
  Result := Part^ = kDeleteComp;
end;

{ C's parts as replacements }
procedure SetupReplacements(const C: TReplaceCase; out R: TReplacements);
begin
  R := Default(TReplacements);
  if C.Scheme <> nil then R.SetSchemeStr(Z(C.Scheme));
  if C.Username <> nil then if IsDeleted(C.Username) then R.ClearUsername else R.SetUsernameStr(Z(C.Username));
  if C.Password <> nil then if IsDeleted(C.Password) then R.ClearPassword else R.SetPasswordStr(Z(C.Password));
  if C.Host <> nil then if IsDeleted(C.Host) then R.ClearHost else R.SetHostStr(Z(C.Host));
  if C.Port <> nil then if IsDeleted(C.Port) then R.ClearPort else R.SetPortStr(Z(C.Port));
  if C.Path <> nil then if IsDeleted(C.Path) then R.ClearPath else R.SetPathStr(Z(C.Path));
  if C.Query <> nil then if IsDeleted(C.Query) then R.ClearQuery else R.SetQueryStr(Z(C.Query));
  if C.Ref <> nil then if IsDeleted(C.Ref) then R.ClearRef else R.SetRefStr(Z(C.Ref));
end;

procedure TestReplaceStandardUrl;
const Src = 'http://www.google.com/here_is_the_path';
var C: TReplaceCase; R, R2: TReplacements; Output, Output1, Output2: TCanonOutput; OutParsed: TParsed;
begin
  { the parts that are not named stay as they were }
  for C in ReplaceStandardCases do
  begin
    SetupReplacements(C, R);
    Output.SetLength(0);
    ReplaceStandardUrl(Z(C.Base), ParseStandardUrl(Z(C.Base)), R, TSchemeType.SCHEME_WITH_HOST_PORT_AND_USER_INFORMATION, nil,
      Output, OutParsed);
    ExpectOutput(C.Expected, Output, C.Base);
  end;
  { The pointer of an empty path points to nowhere, and must not be used }
  R2.SetPath(SV(PAnsiChar(1), 1), Component(0, 0));
  ReplaceStandardUrl(SV(Src), ParseStandardUrl(SV(Src)), R2, TSchemeType.SCHEME_WITH_HOST_PORT_AND_USER_INFORMATION, nil,
    Output1, OutParsed);
  ExpectOutput('http://www.google.com/', Output1, 'an empty path');
  { nor that of one that is not there }
  R2.SetPath(SV(PAnsiChar(1), 1), Component);
  ReplaceStandardUrl(SV(Src), ParseStandardUrl(SV(Src)), R2, TSchemeType.SCHEME_WITH_HOST_PORT_AND_USER_INFORMATION, nil,
    Output2, OutParsed);
  ExpectOutput('http://www.google.com/', Output2, 'no path');
end;

procedure TestReplaceFileUrl;
var C: TReplaceCase; R: TReplacements; Output: TCanonOutput; OutParsed: TParsed;
begin
  for C in ReplaceFileCases do
  begin
    SetupReplacements(C, R);
    Output.SetLength(0);
    ReplaceFileUrl(Z(C.Base), ParseFileUrl(Z(C.Base)), R, nil, Output, OutParsed);
    ExpectOutput(C.Expected, Output, C.Base);
  end;
end;

procedure TestReplaceFileSystemUrl;
var C: TReplaceCase; R: TReplacements; Output: TCanonOutput; OutParsed: TParsed;
begin
  for C in ReplaceFileSystemCases do
  begin
    SetupReplacements(C, R);
    Output.SetLength(0);
    ReplaceFileSystemUrl(Z(C.Base), ParseFileSystemUrl(Z(C.Base)), R, nil, Output, OutParsed);
    ExpectOutput(C.Expected, Output, C.Base);
  end;
end;

procedure TestReplacePathUrl;
var C: TReplaceCase; R: TReplacements; Output: TCanonOutput; OutParsed: TParsed;
begin
  for C in ReplacePathCases do
  begin
    SetupReplacements(C, R);
    Output.SetLength(0);
    ReplacePathUrl(Z(C.Base), ParsePathUrl(Z(C.Base), False), R, Output, OutParsed);
    ExpectOutput(C.Expected, Output, C.Base);
  end;
end;

procedure TestReplaceMailtoUrl;
var C: TReplaceCase; R: TReplacements; Output: TCanonOutput; OutParsed: TParsed;
begin
  for C in ReplaceMailtoCases do
  begin
    SetupReplacements(C, R);
    Output.SetLength(0);
    ReplaceMailtoUrl(Z(C.Base), ParseMailtoUrl(Z(C.Base)), R, Output, OutParsed);
    ExpectOutput(C.Expected, Output, C.Base);
  end;
end;

{ with and without a host }
procedure TestCanonicalizeFileUrl;
var C: TFileUrlCase; Output: TCanonOutput; OutParsed: TParsed;
begin
  for C in FileUrlCases do
  begin
    Output.SetLength(0);
    EXPECT_TRUE(CanonicalizeFileUrl(Z(C.Input), ParseFileUrl(Z(C.Input)), nil, Output, OutParsed) = C.ExpectedSuccess, C.Input);
    ExpectOutput(C.Expected, Output, C.Input);
    { the scheme is always file }
    ExpectComponent(Component(0, 4), OutParsed.Scheme, C.Input);
    ExpectComponent(C.ExpectedHost, OutParsed.Host, C.Input);
    ExpectComponent(C.ExpectedPath, OutParsed.Path, C.Input);
  end;
end;

procedure TestCanonicalizeFileSystemUrl;
var C: TUrlCase; Output: TCanonOutput; OutParsed: TParsed; Success: Boolean;
begin
  for C in FileSystemUrlCases do
  begin
    Output.SetLength(0);
    Success := CanonicalizeFileSystemUrl(Z(C.Input), ParseFileSystemUrl(Z(C.Input)), nil, Output, OutParsed);
    EXPECT_TRUE(Success = C.ExpectedSuccess, C.Input);
    ExpectOutput(C.Expected, Output, C.Input);
    ExpectComponent(Component(0, 10), OutParsed.Scheme, C.Input);
    if Success then EXPECT_TRUE(OutParsed.Path.Len > 0, C.Input);
  end;
end;

{ there is no host, and the text stays nearly as it is }
procedure TestCanonicalizePathUrl;
var C: TPathCase; Output: TCanonOutput; OutParsed: TParsed;
begin
  for C in PathUrlCases do
  begin
    Output.SetLength(0);
    OutParsed.Clear;
    EXPECT_TRUE(CanonicalizePathUrl(Z(C.Input), ParsePathUrl(Z(C.Input), True), Output, OutParsed), C.Input);
    ExpectOutput(C.Expected, Output, C.Input);
    ExpectComponent(Component, OutParsed.Host, C.Input);
    { with nothing behind the colon there is no content }
    if Z(C.Input).EndsWith(SV(':')) then ExpectComponent(Component, OutParsed.GetContent, C.Input);
  end;
end;

procedure TestCanonicalizePathUrlPath;
var C: TPathUrlCase; Output: TCanonOutput; OutComp: TComponent;
begin
  for C in PathUrlPathCases do
  begin
    Output.SetLength(0);
    CanonicalizePathUrlPath(Z(C.Input), Output, OutComp);
    ExpectOutput(C.Expected, Output, C.Input);
    ExpectComponent(Component(0, Z(C.Expected).Len), OutComp, C.Input);
    Output.SetLength(0);
    CanonicalizePathUrlPath(Z(C.Input16), Output, OutComp);
    ExpectOutput(C.Expected, Output, C.Input);
    ExpectComponent(Component(0, Z(C.Expected).Len), OutComp, C.Input);
  end;
end;

{ the addresses of the mail, and then the questions }
procedure TestCanonicalizeMailtoUrl;
var I: LongInt; C: TMailtoCase; Input: TStringView; Output: TCanonOutput; OutParsed: TParsed;
begin
  for I := 0 to High(MailtoCases) do
  begin
    C := MailtoCases[I];
    { the first is longer than it seems }
    if I = 0 then Input := SV(C.Input, 22) else Input := Z(C.Input);
    Output.SetLength(0);
    EXPECT_TRUE(CanonicalizeMailtoUrl(Input, ParseMailtoUrl(Input), Output, OutParsed) = C.ExpectedSuccess, C.Input);
    ExpectOutput(C.Expected, Output, C.Input);
    ExpectComponent(Component(0, 6), OutParsed.Scheme, C.Input);
    ExpectComponent(C.ExpectedPath, OutParsed.Path, C.Input);
    ExpectComponent(C.ExpectedQuery, OutParsed.Query, C.Input);
  end;
end;

{ all parts must be at the same places }
procedure ExpectParsed(const Wanted, Got: TParsed; const What: string);
begin
  ExpectComponent(Wanted.Scheme, Got.Scheme, What + ', scheme');
  ExpectComponent(Wanted.Username, Got.Username, What + ', username');
  ExpectComponent(Wanted.Password, Got.Password, What + ', password');
  ExpectComponent(Wanted.Host, Got.Host, What + ', host');
  ExpectComponent(Wanted.Port, Got.Port, What + ', port');
  ExpectComponent(Wanted.Path, Got.Path, What + ', path');
  ExpectComponent(Wanted.Query, Got.Query, What + ', query');
  ExpectComponent(Wanted.Ref, Got.Ref, What + ', ref');
end;

{ a link on a page, which may leave out what is the same as in the address of
  the page }
procedure TestResolveRelativeUrl;
var C: TRelativeCase;

  { each kind of address has its own parser }
  function Parse(const Url: TStringView): TParsed;
  begin
    if C.IsBaseFile then Result := ParseFileUrl(Url)
    else if C.IsBaseHier then Result := ParseStandardUrl(Url)
    else Result := ParsePathUrl(Url, False);
  end;

var Parsed, ResolvedParsed: TParsed; Success, IsRelative: Boolean; RelativeComponent: TComponent; Output: TCanonOutput; What: string;
begin
  for C in RelativeCases do
  begin
    What := C.Test + string(' on ') + C.Base;
    Parsed := Parse(Z(C.Base));
    Success := IsRelativeUrl(Z(C.Base), Parsed, Z(C.Test), C.IsBaseHier, IsRelative, RelativeComponent);
    EXPECT_TRUE(Success = C.SucceedRelative, What + ', does it succeed');
    EXPECT_TRUE(IsRelative = C.IsRel, What + ', is it relative');
    if Success and IsRelative and C.IsRel then
    begin
      Output.SetLength(0);
      ResolvedParsed.Clear;
      EXPECT_TRUE(ResolveRelativeUrl(Z(C.Base), Parsed, C.IsBaseFile, Z(C.Test), RelativeComponent, nil, Output,
        ResolvedParsed) = C.SucceedResolve, What);
      ExpectOutput(C.Resolved, Output, What);
      { are the parts where they would be found? }
      ExpectParsed(Parse(Output.View), ResolvedParsed, What);
    end;
  end;
end;

{ also for a scheme that is not known }
procedure TestNonSpecialResolveRelativeUrl;
var Parsed, ResolvedParsed: TParsed; Base: TStringView; IsRelative: Boolean; RelativeComponent: TComponent; Output: TCanonOutput;
begin
  Base := SV('git://host');
  Parsed := ParseNonSpecialUrl(Base);
  EXPECT_TRUE(IsRelativeUrl(Base, Parsed, SV('path'), True, IsRelative, RelativeComponent));
  EXPECT_TRUE(IsRelative);
  EXPECT_TRUE(ResolveRelativeUrl(Base, Parsed, True, SV('path'), RelativeComponent, nil, Output, ResolvedParsed));
  ExpectOutput('git://host/path', Output, 'path');
end;

{ It used to be possible that a buffer which grows takes the parts that are in
  it already with it }
procedure TestReplacementOverflow;
const Src = 'file:///C:/foo/bar';
var Repl: TReplacementsW; NewQuery, NewPath: UnicodeString; Output: TCanonOutput; Parsed: TParsed;
begin
  NewQuery := StringOfChar(WideChar('a'), 4800);
  NewPath := '/foo';
  Repl.SetPathStr(SV(NewPath));
  Repl.SetQueryStr(SV(NewQuery));
  ReplaceFileUrl(SV(Src), ParseFileUrl(SV(Src)), Repl, nil, Output, Parsed);
  EXPECT_TRUE(Output.ToString = 'file:///foo?' + StringOfChar(AnsiChar('a'), 4800));
end;

{ or none, if the scheme is not known }
procedure TestDefaultPortForScheme;
var C: TDefaultPortCase;
begin
  for C in DefaultPortCases do EXPECT_EQ(C.ExpectedPort, DefaultPortForScheme(Z(C.Scheme)), C.Scheme);
end;

procedure TestFindWindowsDriveLetter;
var C: TDriveCase; EndPos: SizeInt; Spec16: UnicodeString;
begin
  { with 8 and with 16 bits }
  for C in DriveCases do
  begin
    EndPos := C.EndPos;
    if EndPos = -1 then EndPos := Z(C.Spec).Len;
    EXPECT_EQ(C.ExpectedDriveLetterPos, FindWindowsDriveLetter(MakeRange(C.First, EndPos).MaybeAsViewOn(Z(C.Spec))), C.Spec);
    Spec16 := UTF8ToUTF16(Z(C.Spec));
    EXPECT_EQ(C.ExpectedDriveLetterPos, FindWindowsDriveLetter(MakeRange(C.First, EndPos).MaybeAsViewOn(SV(Spec16))), C.Spec);
  end;
end;

{ names in other scripts are written with ASCII letters, behind xn-- }
procedure TestIDNToASCII;
var Output: TCanonOutputW;
begin
  { what is ASCII stays }
  EXPECT_TRUE(IDNToASCII(u('hello'), Output));
  EXPECT_EQ(u('hello'), Output.View);
  { one letter that is not }
  Output.SetLength(0);
  EXPECT_TRUE(IDNToASCII(u('hell'#$00F6), Output));
  EXPECT_EQ(u('xn--hell-8qa'), Output.View);
  { none that is }
  Output.SetLength(0);
  EXPECT_TRUE(IDNToASCII(u(#$4F60#$597D), Output));
  EXPECT_EQ(u('xn--6qq79v'), Output.View);
  { ¼ is 1, U+2044 and 4 }
  Output.SetLength(0);
  EXPECT_TRUE(IDNToASCII(u(#$00BC), Output));
  EXPECT_EQ(u('xn--14-c6t'), Output.View);
  { what is Punycode already stays }
  Output.SetLength(0);
  EXPECT_TRUE(IDNToASCII(u('xn--hell-8qa'), Output));
  EXPECT_EQ(u('xn--hell-8qa'), Output.View);
  { with a letter that cannot be in it }
  Output.SetLength(0);
  EXPECT_FALSE(IDNToASCII(u('xn--hell'#$00F6), Output));
  Output.SetLength(0);
  EXPECT_FALSE(IDNToASCII(u('xn--1'#$2044'4'), Output));
end;

{ a host that nobody takes apart, with 8 and with 16 bits }
procedure TestOpaqueHost;
var C: TDualComponentCase; Output: TCanonOutput; OutComp: TComponent;
begin
  for C in OpaqueHostCases do
  begin
    Output.SetLength(0);
    EXPECT_TRUE(CanonicalizeNonSpecialHost(Z(C.Input8), Component(0, Z(C.Input8).Len), Output, OutComp) = C.ExpectedSuccess, C.Input8);
    ExpectOutput(C.Expected, Output, C.Input8);
    ExpectComponent(C.ExpectedComponent, OutComp, C.Input8);
    Output.SetLength(0);
    EXPECT_TRUE(CanonicalizeNonSpecialHost(Z(C.Input16), Component(0, Z(C.Input16).Len), Output, OutComp) = C.ExpectedSuccess, C.Input8);
    ExpectOutput(C.Expected, Output, C.Input8);
    ExpectComponent(C.ExpectedComponent, OutComp, C.Input8);
  end;
end;

{ an address in brackets is still taken apart, also for a scheme that is not
  known }
procedure TestNonSpecialHostIPv6Address;
var C: TIPAddressCase; Wide: Boolean; Output: TCanonOutput; HostInfo: TCanonHostInfo;
begin
  for C in NonSpecialIPv6Cases do
    for Wide := False to True do
    begin
      Output.SetLength(0);
      if Wide then CanonicalizeNonSpecialHostVerbose(Z(C.Input16), Component(0, Z(C.Input16).Len), Output, HostInfo)
      else CanonicalizeNonSpecialHostVerbose(Z(C.Input8), Component(0, Z(C.Input8).Len), Output, HostInfo);
      EXPECT_EQ(Ord(C.ExpectedFamily), Ord(HostInfo.Family), C.Input8);
      ExpectOutput(C.Expected, Output, C.Input8);
      EXPECT_EQ(Z(C.ExpectedAddressHex), AddressHex(HostInfo), C.Input8);
      { how many numbers there were is only known for the short kind }
      if C.ExpectedFamily = TFamily.IPV4 then EXPECT_EQ(C.ExpectedNumIpv4Components, HostInfo.NumIpv4Components, C.Input8);
    end;
end;

{ the base is given, not found out from the text }
procedure TestStringToUint64WithBase;
var C: TStringToUint64Case;
begin
  for C in StringToUint64Cases do EXPECT_TRUE(StringToUint64WithBase(Z(C.Input), C.Base) = C.Expected, C.Input);
end;

procedure RegisterTests;
begin
  TEST('URLCanonTest', 'DoAppendUTF8', @TestDoAppendUTF8);
  TEST('URLCanonTest', 'UTF', @TestUTF);
  TEST('URLCanonTest', 'Scheme', @TestScheme);
  TEST('URLCanonHostTest', 'Host', @TestHost);
  TEST('URLCanonTest', 'SpecialHostPuncutationChar', @TestSpecialHostPuncutationChar);
  TEST('URLCanonTest', 'ForbiddenHostCodePoint', @TestForbiddenHostCodePoint);
  TEST('URLCanonTest', 'IPv4', @TestIPv4);
  TEST('URLCanonTest', 'IPv6', @TestIPv6);
  TEST('URLCanonTest', 'IPEmpty', @TestIPEmpty);
  TEST('URLCanonTest', 'CanonicalizeHostSubstring', @TestCanonicalizeHostSubstring);
  TEST('URLCanonTest', 'UserInfo', @TestUserInfo);
  TEST('URLCanonTest', 'Port', @TestPort);
  TEST('URLCanonTest', 'SpecialPath', @TestSpecialPath);
  TEST('URLCanonTest', 'NonSpecialPath', @TestNonSpecialPath);
  TEST('URLCanonTest', 'PartialPath', @TestPartialPath);
  TEST('URLCanonPathPreservePercentEncodedDotDisabledTest', 'DecodesPercentDot', @TestDecodesPercentDot);
  TEST('URLCanonTest', 'Query', @TestQuery);
  TEST('URLCanonTest', 'Ref', @TestRef);
  TEST('URLCanonTest', 'CanonicalizeStandardUrl', @TestCanonicalizeStandardUrl);
  TEST('URLCanonTest', 'CanonicalizeNonSpecialUrl', @TestCanonicalizeNonSpecialUrl);
  TEST('URLCanonTest', 'CanonicalizeNonSpecialUrlOutputParsed', @TestCanonicalizeNonSpecialUrlOutputParsed);
  TEST('URLCanonTest', 'ReplaceStandardUrl', @TestReplaceStandardUrl);
  TEST('URLCanonTest', 'ReplaceFileUrl', @TestReplaceFileUrl);
  TEST('URLCanonTest', 'ReplaceFileSystemUrl', @TestReplaceFileSystemUrl);
  TEST('URLCanonTest', 'ReplacePathUrl', @TestReplacePathUrl);
  TEST('URLCanonTest', 'ReplaceMailtoUrl', @TestReplaceMailtoUrl);
  TEST('URLCanonTest', 'CanonicalizeFileUrl', @TestCanonicalizeFileUrl);
  TEST('URLCanonTest', 'CanonicalizeFileSystemUrl', @TestCanonicalizeFileSystemUrl);
  TEST('URLCanonTest', 'CanonicalizePathUrl', @TestCanonicalizePathUrl);
  TEST('URLCanonTest', 'CanonicalizePathUrlPath', @TestCanonicalizePathUrlPath);
  TEST('URLCanonTest', 'CanonicalizeMailtoUrl', @TestCanonicalizeMailtoUrl);
  TEST('URLCanonTest', 'ResolveRelativeUrl', @TestResolveRelativeUrl);
  TEST('URLCanonTest', 'NonSpecialResolveRelativeUrl', @TestNonSpecialResolveRelativeUrl);
  TEST('URLCanonTest', 'ReplacementOverflow', @TestReplacementOverflow);
  TEST('URLCanonTest', 'DefaultPortForScheme', @TestDefaultPortForScheme);
  TEST('URLCanonTest', 'FindWindowsDriveLetter', @TestFindWindowsDriveLetter);
  TEST('URLCanonTest', 'IDNToASCII', @TestIDNToASCII);
  TEST('URLCanonTest', 'OpaqueHost', @TestOpaqueHost);
  TEST('URLCanonTest', 'NonSpecialHostIPv6Address', @TestNonSpecialHostIPv6Address);
  TEST('URLCanonTest', 'StringToUint64WithBase', @TestStringToUint64WithBase);
end;

end.
