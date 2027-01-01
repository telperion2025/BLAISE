{ v8.intl_unittest - tests of Intl: what a page sees of numbers, dates, words and their order in many languages. Written
  for BLAISE. What is expected was written by Chromium 150 itself for the same scripts. Copyright (c) 2026
  Andrew Christison. BSD licence, see LICENSE. }
unit v8.intl_unittest;

{$mode delphi}{$H+}{$scopedenums on}{$pointermath on}{$modeswitch nestedprocvars}

interface

procedure RegisterTests;

implementation

uses
  blaise.testing, v8.bootstrapper, v8.execution, v8.heap, v8.isolate, v8.messages, v8.object_, v8.objects, v8.string_;

{ the value of a script as text, with \uXXXX for all characters outside of ASCII. This file has no such characters
  either, so that no setting of the compiler can change them }
function TextOf(const Script: RawByteString): RawByteString;
const
  kStart = '(s => String(s).replace(/[^ -~]/g, c => "\\u" + c.charCodeAt(0).toString(16).toUpperCase()' +
    '.padStart(4, "0")))(';
var
  Source: RawByteString;
  Value: TTagged;

  procedure Run;
  begin
    Value := RunScript(AsciiString(PAnsiChar(Source)), AsciiString('intl.js'));
  end;

begin
  Source := kStart + Script + ')';
  Value := 0;
  if TryRun(Run) and IsString(Value) then
    Result := ToUtf8(Value)
  else
    Result := '(it threw)';
end;

procedure Check(const Script, Expected: RawByteString);
begin
  EXPECT_EQ(Expected, TextOf(Script), Script);
end;

procedure Reset;
begin
  InitializeV8;
  CreateNativeContext;
end;

{ the order of words }
procedure Collator;
begin
  Reset;
  Check('[''z'', ''a'', ''\u00E4'', ''Z'', ''\u00E9'', ''e''].sort(new Intl.Collator(''de'').compare).join()',
    'a,\u00E4,e,\u00E9,z,Z');
  Check('[''z'', ''a'', ''\u00E4'', ''\u00E5'', ''\u00F6''].sort(new Intl.Collator(''sv'').compare).join()',
    'a,z,\u00E5,\u00E4,\u00F6');
  Check('[''chleb'', ''cena'', ''hrad'', ''duha''].sort(new Intl.Collator(''cs'').compare).join()',
    'cena,duha,hrad,chleb');
  Check('[''llama'', ''lluvia'', ''luz'', ''lz''].sort(new Intl.Collator(''es-u-co-trad'').compare).join()',
    'luz,lz,llama,lluvia');
  Check('[''cot\u00E9'', ''c\u00F4te'', ''cote'', ''c\u00F4t\u00E9''].sort(new ' +
    'Intl.Collator(''fr-CA'').compare).join()',
    'cote,c\u00F4te,cot\u00E9,c\u00F4t\u00E9');
  Check('[''v10'', ''v9'', ''v1''].sort(new Intl.Collator(''en'', {numeric: true}).compare).join()',
    'v1,v9,v10');
  Check('[''a'', ''A'', ''b'', ''B''].sort(new Intl.Collator(''en'', {caseFirst: ''upper''}).compare).join()',
    'A,a,B,b');
  Check('[''base'', ''accent'', ''case'', ''variant''].map(s => new Intl.Collator(''en'', {sensitivity: s})).map(c ' +
    '=> [c.compare(''a'', ''\u00E1''), c.compare(''a'', ''A'')]).join()',
    '0,0,-1,0,0,-1,-1,-1');
  Check('new Intl.Collator(''en'', {ignorePunctuation: true}).compare(''co-op'', ''coop'')',
    '0');
  Check('[''\u4E2D'', ''\u4E00'', ''\u6587''].sort(new Intl.Collator(''zh'').compare).join() + [''\u4E2D'', ' +
    '''\u4E00'', ''\u6587''].sort(new Intl.Collator(''zh-Hant'').compare).join()',
    '\u6587,\u4E00,\u4E2D\u4E00,\u4E2D,\u6587');
  Check('Object.values(new Intl.Collator(''de'', {collation: ''phonebk'', numeric: true}).resolvedOptions()).join()',
    'de-u-co-phonebk,sort,variant,false,phonebk,true,false');
  Check('[''\u05D0'', ''\u03B1'', ''\u0430'', ''a'', ''1'', ''_'', ''\u{1F600}''].sort(new ' +
    'Intl.Collator(''ru'').compare).join()',
    '_,\uD83D\uDE00,1,\u0430,a,\u03B1,\u05D0');
  Check('''a''.localeCompare(''B'') + '' '' + ''x''.localeCompare(''X'') + '' '' + ' +
    '''\u1E69''.localeCompare(''s\u0307\u0323'')',
    '-1 -1 0');
end;

{ numbers and the forms of words behind them }
procedure NumberFormat;
begin
  Reset;
  Check('new Intl.NumberFormat(''en-IN'').format(12345678.9)',
    '1,23,45,678.9');
  Check('new Intl.NumberFormat(''de'', {style: ''currency'', currency: ''EUR''}).format(-1234.5)',
    '-1.234,50\u00A0\u20AC');
  Check('new Intl.NumberFormat(''ar-EG'').format(1234.5)',
    '\u0661\u066C\u0662\u0663\u0664\u066B\u0665');
  Check('new Intl.NumberFormat(''en'', {notation: ''compact''}).format(1234567)',
    '1.2M');
  Check('new Intl.NumberFormat(''fr'', {style: ''unit'', unit: ''kilometer-per-hour'', unitDisplay: ' +
    '''long''}).format(50)',
    '50\u00A0kilom\u00E8tres par heure');
  Check('new Intl.NumberFormat(''en'', {maximumSignificantDigits: 3}).formatRange(1234, 5678)',
    '1,230\u20135,680');
  Check('JSON.stringify(new Intl.NumberFormat(''en'', {style: ''percent''}).formatToParts(0.5))',
    '[{"type":"integer","value":"50"},{"type":"percentSign","value":"%"}]');
  Check('(123456789012345678901234567890n).toLocaleString(''de'')',
    '123.456.789.012.345.678.901.234.567.890');
  Check('[''en'', ''ru'', ''ar'', ''cy''].map(l => [0, 1, 2, 3, 5, 6, 11, 21].map(n => new ' +
    'Intl.PluralRules(l).select(n)).join(''/'')).join()',
    'other/one/other/other/other/other/other/other,many/one/few/few/many/many/many/one,zero/one/two/few/few/f' +
    'ew/many/many,zero/one/two/few/other/many/other/other');
  Check('new Intl.PluralRules(''en'', {type: ''ordinal''}).select(23)',
    'few');
end;

{ dates, times and lengths of time }
procedure DateTimeFormat;
begin
  Reset;
  Check('new Date(0).toLocaleString(''en-US'', {timeZone: ''UTC''})',
    '1/1/1970, 12:00:00 AM');
  Check('new Date(1e12).toLocaleDateString(''de'', {dateStyle: ''full'', timeZone: ''Europe/Berlin''})',
    'Sonntag, 9. September 2001');
  Check('new Date(1e12).toLocaleString(''ja-JP-u-ca-japanese'', {dateStyle: ''long'', timeStyle: ''short'', ' +
    'timeZone: ''Asia/Tokyo''})',
    '\u5E73\u621013\u5E749\u67089\u65E5 10:46');
  Check('new Date(1e12).toLocaleString(''ar-SA-u-ca-islamic-umalqura'', {dateStyle: ''medium'', timeZone: ''UTC''})',
    '\u0662\u0661 \u062C\u0645\u0627\u062F\u0649 \u0627\u0644\u0622\u062E\u0631\u0629 ' +
    '\u0661\u0664\u0662\u0662 \u0647\u0640');
  Check('new Date(1e12).toLocaleTimeString(''en'', {timeZone: ''America/New_York'', timeZoneName: ''long''})',
    '9:46:40 PM Eastern Daylight Time');
  Check('new Intl.DateTimeFormat(''en'', {month: ''short'', day: ''numeric'', timeZone: ''UTC''}).formatRange(0, ' +
    '864e6)',
    'Jan 1 \u2013 11');
  Check('new Intl.DateTimeFormat(''fr'', {weekday: ''long'', hour: ''numeric'', timeZone: ' +
    '''UTC''}).formatToParts(0).map(p => p.type).join()',
    'weekday,literal,hour,literal');
  Check('Temporal.PlainDate.from(''2026-12-27'').toLocaleString(''pl'', {month: ''long'', day: ''numeric''})',
    '27 grudnia');
  Check('Temporal.Duration.from(''PT1H30M'').toLocaleString(''de'')',
    '1 Std., 30 Min.');
end;

{ lists, names, words of a text, and errors }
procedure OtherServices;
begin
  Reset;
  Check('new Intl.ListFormat(''en'').format([''a'', ''b'', ''c'']) + new Intl.ListFormat(''es'').format([''padre'',' +
    ' ''hijo'', ''iglesia''])',
    'a, b, and cpadre, hijo e iglesia');
  Check('new Intl.RelativeTimeFormat(''de'', {numeric: ''auto''}).format(-1, ''day'') + new ' +
    'Intl.RelativeTimeFormat(''ru'').format(5, ''hour'')',
    'gestern\u0447\u0435\u0440\u0435\u0437 5 \u0447\u0430\u0441\u043E\u0432');
  Check('new Intl.DurationFormat(''en'', {style: ''digital''}).format({hours: 1, minutes: 5, seconds: 7, ' +
    'milliseconds: 80})',
    '1:05:07.08');
  Check('new Intl.DurationFormat(''fi'', {style: ''long''}).format({days: 2, minutes: 1})',
    '2 p\u00E4iv\u00E4\u00E4 ja 1 minuutti');
  Check('new Intl.DisplayNames(''fr'', {type: ''region''}).of(''DE'') + new Intl.DisplayNames(''en'', {type: ' +
    '''language''}).of(''pt-BR'')',
    'AllemagneBrazilian Portuguese');
  Check('new Intl.DisplayNames(''ja'', {type: ''currency''}).of(''EUR'')',
    '\u30E6\u30FC\u30ED');
  Check('[...new Intl.Segmenter(''en'', {granularity: ''word''}).segment(''It\''s 3.5 cm.'')].map(s => s.segment + ' +
    's.isWordLike).join()',
    'It''strue, false,3.5true, false,cmtrue,.false');
  Check('[...new Intl.Segmenter(''th'', {granularity: ''word''}).segment(''\u0E2A\u0E27\u0E31\u0E2A\u0E14\u0E35\u0E' +
    '04\u0E23\u0E31\u0E1A'')].length',
    '2');
  Check('[...new Intl.Segmenter(''en'').segment(''e\u0301\u{1F1E9}\u{1F1EA}a'')].map(s => s.index).join()',
    '0,2,6');
  Check('new Intl.Locale(''zh-TW'').maximize().toString() + Intl.getCanonicalLocales(''EN-us-u-CA-gregory'')',
    'zh-Hant-TWen-US-u-ca-gregory');
  Check('Object.values(new Intl.NumberFormat(''th-u-nu-thai'').resolvedOptions()).slice(0, 3).join()',
    'th-u-nu-thai,thai,decimal');
  Check('[() => Intl.NumberFormat(''x''), () => new Intl.DateTimeFormat(''en'', {timeZone: ''x''}), () => ' +
    'Intl.ListFormat()].map(f => { try { f(); } catch (e) { return e; } }).join()',
    'RangeError: Invalid language tag: x,RangeError: Invalid time zone specified: x,TypeError: Constructor ' +
    'Intl.ListFormat requires ''new''');
end;

procedure RegisterTests;
begin
  TEST('IntlTest', 'Collator', Collator);
  TEST('IntlTest', 'NumberFormat', NumberFormat);
  TEST('IntlTest', 'DateTimeFormat', DateTimeFormat);
  TEST('IntlTest', 'OtherServices', OtherServices);
end;

end.
