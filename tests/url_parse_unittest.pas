{ url_parse_unittest - ported from url/url_parse_unittest.cc, Chromium
  150.0.7871.323. The names are the original's. Copyright 2013 The Chromium
  Authors; Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see
  LICENSE. }
unit url_parse_unittest;

{$mode delphi}{$H+}

interface

procedure RegisterTests;

implementation

uses base.strings.string_view, url.url_parse, blaise.testing;

type
  { nil is a part that is not there }
  TUrlParseCase = record
    Input, Scheme, Username, Password, Host: PAnsiChar;
    Port: LongInt;
    Path, Query, Ref: PAnsiChar;
  end;
  TPathUrlParseCase = record
    Input, Scheme, Path: PAnsiChar;
  { an address that is only a scheme and a path }
  end;
  TMailtoUrlParseCase = record
    Input, Scheme, Path, Query: PAnsiChar;
  { a mail has a question, but no host }
  end;
  TFileSystemUrlParseCase = record
    Input, InnerScheme, InnerUsername, InnerPassword, InnerHost: PAnsiChar;
    { one address stands within another, and each has parts of its own }
    InnerPort: LongInt;
    InnerPath, Path, Query, Ref: PAnsiChar;
  end;
  TCountCase = record
    Url: PAnsiChar;
    { how many characters come before a part, with its sign or without }
    Component: TComponentType;
    IncludeDelimiter: Boolean;
    ExpectedCount: LongInt;
  end;
  TFileNameCase = record
    Input, Expected: PAnsiChar;
  { the last part of a path }
  end;

const
  { each one is a bit shorter than the one before }
  LengthCases: array[0..12] of PAnsiChar = (
    'http://user:pass@host:99/foo?bar#baz',
    '',
    'http://user:pass@host:99/foo?bar#',
    'http://user:pass@host:99/foo?bar',
    'http://user:pass@host:99/foo?',
    'http://user:pass@host:99/foo',
    'http://user:pass@host:99/',
    'http://user:pass@host:99',
    'http://user:pass@host:',
    'http://user:pass@host',
    'http://host',
    'http://user@',
    'http:');

  CountCases: array[0..30] of TCountCase = (
    (Url: 'http://u:p@h:8/p?q#r'; Component: TComponentType.SCHEME; IncludeDelimiter: true; ExpectedCount: 0),
    (Url: 'http://u:p@h:8/p?q#r'; Component: TComponentType.SCHEME; IncludeDelimiter: false; ExpectedCount: 0),
    (Url: 'http://u:p@h:8/p?q#r'; Component: TComponentType.USERNAME; IncludeDelimiter: true; ExpectedCount: 7),
    (Url: 'http://u:p@h:8/p?q#r'; Component: TComponentType.USERNAME; IncludeDelimiter: false; ExpectedCount: 7),
    (Url: 'http://u:p@h:8/p?q#r'; Component: TComponentType.PASSWORD; IncludeDelimiter: true; ExpectedCount: 9),
    (Url: 'http://u:p@h:8/p?q#r'; Component: TComponentType.PASSWORD; IncludeDelimiter: false; ExpectedCount: 9),
    (Url: 'http://u:p@h:8/p?q#r'; Component: TComponentType.HOST; IncludeDelimiter: true; ExpectedCount: 11),
    (Url: 'http://u:p@h:8/p?q#r'; Component: TComponentType.HOST; IncludeDelimiter: false; ExpectedCount: 11),
    (Url: 'http://u:p@h:8/p?q#r'; Component: TComponentType.PORT; IncludeDelimiter: true; ExpectedCount: 12),
    (Url: 'http://u:p@h:8/p?q#r'; Component: TComponentType.PORT; IncludeDelimiter: false; ExpectedCount: 13),
    (Url: 'http://u:p@h:8/p?q#r'; Component: TComponentType.PATH; IncludeDelimiter: false; ExpectedCount: 14),
    (Url: 'http://u:p@h:8/p?q#r'; Component: TComponentType.PATH; IncludeDelimiter: true; ExpectedCount: 14),
    (Url: 'http://u:p@h:8/p?q#r'; Component: TComponentType.QUERY; IncludeDelimiter: true; ExpectedCount: 16),
    (Url: 'http://u:p@h:8/p?q#r'; Component: TComponentType.QUERY; IncludeDelimiter: false; ExpectedCount: 17),
    (Url: 'http://u:p@h:8/p?q#r'; Component: TComponentType.REF; IncludeDelimiter: true; ExpectedCount: 18),
    (Url: 'http://u:p@h:8/p?q#r'; Component: TComponentType.REF; IncludeDelimiter: false; ExpectedCount: 19),
    (Url: 'http://u:p@h:8/p?'; Component: TComponentType.REF; IncludeDelimiter: true; ExpectedCount: 17),
    (Url: 'http://u:p@h:8/p?q'; Component: TComponentType.REF; IncludeDelimiter: true; ExpectedCount: 18),
    (Url: 'http://u:p@h:8/p#r'; Component: TComponentType.QUERY; IncludeDelimiter: true; ExpectedCount: 16),
    (Url: 'http://u:p@h:8#r'; Component: TComponentType.PATH; IncludeDelimiter: true; ExpectedCount: 14),
    (Url: 'http://u:p@h/'; Component: TComponentType.PORT; IncludeDelimiter: true; ExpectedCount: 12),
    (Url: 'http://u:p@/'; Component: TComponentType.HOST; IncludeDelimiter: true; ExpectedCount: 11),
    (Url: 'http://u@h/'; Component: TComponentType.PASSWORD; IncludeDelimiter: true; ExpectedCount: 9),
    (Url: 'http://h/'; Component: TComponentType.USERNAME; IncludeDelimiter: true; ExpectedCount: 7),
    (Url: 'http:'; Component: TComponentType.USERNAME; IncludeDelimiter: true; ExpectedCount: 5),
    (Url: ''; Component: TComponentType.SCHEME; IncludeDelimiter: true; ExpectedCount: 0),
    (Url: ''; Component: TComponentType.REF; IncludeDelimiter: true; ExpectedCount: 0),
    (Url: 'file:///c:/foo'; Component: TComponentType.USERNAME; IncludeDelimiter: true; ExpectedCount: 7),
    (Url: 'file:///c:/foo'; Component: TComponentType.PASSWORD; IncludeDelimiter: true; ExpectedCount: 7),
    (Url: 'file:///c:/foo'; Component: TComponentType.HOST; IncludeDelimiter: true; ExpectedCount: 7),
    (Url: 'file:///c:/foo'; Component: TComponentType.PATH; IncludeDelimiter: true; ExpectedCount: 7));

  Cases: array[0..67] of TUrlParseCase = (
    (Input: 'http://user:pass@foo:21/bar;par?b#c'; Scheme: 'http'; Username: 'user'; Password: 'pass'; Host: 'foo'; Port: 21; Path: '/bar;par'; Query: 'b'; Ref: 'c'),
    (Input: 'http:foo.com'; Scheme: 'http'; Username: nil; Password: nil; Host: 'foo.com'; Port: -1; Path: nil; Query: nil; Ref: nil),
    (Input: #9'   :foo.com   '#10; Scheme: ''; Username: nil; Password: nil; Host: 'foo.com'; Port: -1; Path: nil; Query: nil; Ref: nil),
    (Input: ' foo.com  '; Scheme: nil; Username: nil; Password: nil; Host: 'foo.com'; Port: -1; Path: nil; Query: nil; Ref: nil),
    (Input: 'a:'#9' foo.com'; Scheme: 'a'; Username: nil; Password: nil; Host: #9' foo.com'; Port: -1; Path: nil; Query: nil; Ref: nil),
    (Input: 'http://f:21/ b ? d # e '; Scheme: 'http'; Username: nil; Password: nil; Host: 'f'; Port: 21; Path: '/ b '; Query: ' d '; Ref: ' e'),
    (Input: 'http://f:/c'; Scheme: 'http'; Username: nil; Password: nil; Host: 'f'; Port: -1; Path: '/c'; Query: nil; Ref: nil),
    (Input: 'http://f:0/c'; Scheme: 'http'; Username: nil; Password: nil; Host: 'f'; Port: 0; Path: '/c'; Query: nil; Ref: nil),
    (Input: 'http://f:00000000000000/c'; Scheme: 'http'; Username: nil; Password: nil; Host: 'f'; Port: 0; Path: '/c'; Query: nil; Ref: nil),
    (Input: 'http://f:00000000000000000000080/c'; Scheme: 'http'; Username: nil; Password: nil; Host: 'f'; Port: 80; Path: '/c'; Query: nil; Ref: nil),
    (Input: 'http://f:b/c'; Scheme: 'http'; Username: nil; Password: nil; Host: 'f'; Port: -2; Path: '/c'; Query: nil; Ref: nil),
    (Input: 'http://f: /c'; Scheme: 'http'; Username: nil; Password: nil; Host: 'f'; Port: -2; Path: '/c'; Query: nil; Ref: nil),
    (Input: 'http://f:'#10'/c'; Scheme: 'http'; Username: nil; Password: nil; Host: 'f'; Port: -2; Path: '/c'; Query: nil; Ref: nil),
    (Input: 'http://f:fifty-two/c'; Scheme: 'http'; Username: nil; Password: nil; Host: 'f'; Port: -2; Path: '/c'; Query: nil; Ref: nil),
    (Input: 'http://f:999999/c'; Scheme: 'http'; Username: nil; Password: nil; Host: 'f'; Port: -2; Path: '/c'; Query: nil; Ref: nil),
    (Input: 'http://f: 21 / b ? d # e '; Scheme: 'http'; Username: nil; Password: nil; Host: 'f'; Port: -2; Path: '/ b '; Query: ' d '; Ref: ' e'),
    (Input: ''; Scheme: nil; Username: nil; Password: nil; Host: nil; Port: -1; Path: nil; Query: nil; Ref: nil),
    (Input: '  '#9; Scheme: nil; Username: nil; Password: nil; Host: nil; Port: -1; Path: nil; Query: nil; Ref: nil),
    (Input: ':foo.com/'; Scheme: ''; Username: nil; Password: nil; Host: 'foo.com'; Port: -1; Path: '/'; Query: nil; Ref: nil),
    (Input: ':foo.com\'; Scheme: ''; Username: nil; Password: nil; Host: 'foo.com'; Port: -1; Path: '\'; Query: nil; Ref: nil),
    (Input: ':'; Scheme: ''; Username: nil; Password: nil; Host: nil; Port: -1; Path: nil; Query: nil; Ref: nil),
    (Input: ':a'; Scheme: ''; Username: nil; Password: nil; Host: 'a'; Port: -1; Path: nil; Query: nil; Ref: nil),
    (Input: ':/'; Scheme: ''; Username: nil; Password: nil; Host: nil; Port: -1; Path: nil; Query: nil; Ref: nil),
    (Input: ':\'; Scheme: ''; Username: nil; Password: nil; Host: nil; Port: -1; Path: nil; Query: nil; Ref: nil),
    (Input: ':#'; Scheme: ''; Username: nil; Password: nil; Host: nil; Port: -1; Path: nil; Query: nil; Ref: ''),
    (Input: '#'; Scheme: nil; Username: nil; Password: nil; Host: nil; Port: -1; Path: nil; Query: nil; Ref: ''),
    (Input: '#/'; Scheme: nil; Username: nil; Password: nil; Host: nil; Port: -1; Path: nil; Query: nil; Ref: '/'),
    (Input: '#\'; Scheme: nil; Username: nil; Password: nil; Host: nil; Port: -1; Path: nil; Query: nil; Ref: '\'),
    (Input: '#;?'; Scheme: nil; Username: nil; Password: nil; Host: nil; Port: -1; Path: nil; Query: nil; Ref: ';?'),
    (Input: '?'; Scheme: nil; Username: nil; Password: nil; Host: nil; Port: -1; Path: nil; Query: ''; Ref: nil),
    (Input: '/'; Scheme: nil; Username: nil; Password: nil; Host: nil; Port: -1; Path: nil; Query: nil; Ref: nil),
    (Input: ':23'; Scheme: ''; Username: nil; Password: nil; Host: '23'; Port: -1; Path: nil; Query: nil; Ref: nil),
    (Input: '/:23'; Scheme: '/'; Username: nil; Password: nil; Host: '23'; Port: -1; Path: nil; Query: nil; Ref: nil),
    (Input: '//'; Scheme: nil; Username: nil; Password: nil; Host: nil; Port: -1; Path: nil; Query: nil; Ref: nil),
    (Input: '::'; Scheme: ''; Username: nil; Password: nil; Host: nil; Port: -1; Path: nil; Query: nil; Ref: nil),
    (Input: '::23'; Scheme: ''; Username: nil; Password: nil; Host: nil; Port: 23; Path: nil; Query: nil; Ref: nil),
    (Input: 'foo://'; Scheme: 'foo'; Username: nil; Password: nil; Host: nil; Port: -1; Path: nil; Query: nil; Ref: nil),
    (Input: 'http://a:b@c:29/d'; Scheme: 'http'; Username: 'a'; Password: 'b'; Host: 'c'; Port: 29; Path: '/d'; Query: nil; Ref: nil),
    (Input: 'http://a@c:29/d'; Scheme: 'http'; Username: 'a'; Password: nil; Host: 'c'; Port: 29; Path: '/d'; Query: nil; Ref: nil),
    (Input: 'http://@c:29/d'; Scheme: 'http'; Username: ''; Password: nil; Host: 'c'; Port: 29; Path: '/d'; Query: nil; Ref: nil),
    (Input: 'http::@c:29'; Scheme: 'http'; Username: ''; Password: ''; Host: 'c'; Port: 29; Path: nil; Query: nil; Ref: nil),
    (Input: 'http://&a:foo(b]c@d:2/'; Scheme: 'http'; Username: '&a'; Password: 'foo(b]c'; Host: 'd'; Port: 2; Path: '/'; Query: nil; Ref: nil),
    (Input: 'http://::@c@d:2'; Scheme: 'http'; Username: ''; Password: ':@c'; Host: 'd'; Port: 2; Path: nil; Query: nil; Ref: nil),
    (Input: 'http://foo.com:b@d/'; Scheme: 'http'; Username: 'foo.com'; Password: 'b'; Host: 'd'; Port: -1; Path: '/'; Query: nil; Ref: nil),
    (Input: 'http://foo.com/\@'; Scheme: 'http'; Username: nil; Password: nil; Host: 'foo.com'; Port: -1; Path: '/\@'; Query: nil; Ref: nil),
    (Input: 'http:\\foo.com\'; Scheme: 'http'; Username: nil; Password: nil; Host: 'foo.com'; Port: -1; Path: '\'; Query: nil; Ref: nil),
    (Input: 'http:\\a\b:c\d@foo.com\'; Scheme: 'http'; Username: nil; Password: nil; Host: 'a'; Port: -1; Path: '\b:c\d@foo.com\'; Query: nil; Ref: nil),
    (Input: 'foo:/'; Scheme: 'foo'; Username: nil; Password: nil; Host: nil; Port: -1; Path: nil; Query: nil; Ref: nil),
    (Input: 'foo:/bar.com/'; Scheme: 'foo'; Username: nil; Password: nil; Host: 'bar.com'; Port: -1; Path: '/'; Query: nil; Ref: nil),
    (Input: 'foo://///////'; Scheme: 'foo'; Username: nil; Password: nil; Host: nil; Port: -1; Path: nil; Query: nil; Ref: nil),
    (Input: 'foo://///////bar.com/'; Scheme: 'foo'; Username: nil; Password: nil; Host: 'bar.com'; Port: -1; Path: '/'; Query: nil; Ref: nil),
    (Input: 'foo:////://///'; Scheme: 'foo'; Username: nil; Password: nil; Host: nil; Port: -1; Path: '/////'; Query: nil; Ref: nil),
    (Input: 'c:/foo'; Scheme: 'c'; Username: nil; Password: nil; Host: 'foo'; Port: -1; Path: nil; Query: nil; Ref: nil),
    (Input: '//foo/bar'; Scheme: nil; Username: nil; Password: nil; Host: 'foo'; Port: -1; Path: '/bar'; Query: nil; Ref: nil),
    (Input: 'http://foo/path;a??e#f#g'; Scheme: 'http'; Username: nil; Password: nil; Host: 'foo'; Port: -1; Path: '/path;a'; Query: '?e'; Ref: 'f#g'),
    (Input: 'http://foo/abcd?efgh?ijkl'; Scheme: 'http'; Username: nil; Password: nil; Host: 'foo'; Port: -1; Path: '/abcd'; Query: 'efgh?ijkl'; Ref: nil),
    (Input: 'http://foo/abcd#foo?bar'; Scheme: 'http'; Username: nil; Password: nil; Host: 'foo'; Port: -1; Path: '/abcd'; Query: nil; Ref: 'foo?bar'),
    (Input: '[61:24:74]:98'; Scheme: '[61'; Username: nil; Password: nil; Host: '24:74]'; Port: 98; Path: nil; Query: nil; Ref: nil),
    (Input: 'http://[61:27]:98'; Scheme: 'http'; Username: nil; Password: nil; Host: '[61:27]'; Port: 98; Path: nil; Query: nil; Ref: nil),
    (Input: 'http:[61:27]/:foo'; Scheme: 'http'; Username: nil; Password: nil; Host: '[61:27]'; Port: -1; Path: '/:foo'; Query: nil; Ref: nil),
    (Input: 'http://[1::2]:3:4'; Scheme: 'http'; Username: nil; Password: nil; Host: '[1::2]:3'; Port: 4; Path: nil; Query: nil; Ref: nil),
    (Input: 'http://2001::1'; Scheme: 'http'; Username: nil; Password: nil; Host: '2001:'; Port: 1; Path: nil; Query: nil; Ref: nil),
    (Input: 'http://[2001::1'; Scheme: 'http'; Username: nil; Password: nil; Host: '[2001::1'; Port: -1; Path: nil; Query: nil; Ref: nil),
    (Input: 'http://2001::1]'; Scheme: 'http'; Username: nil; Password: nil; Host: '2001::1]'; Port: -1; Path: nil; Query: nil; Ref: nil),
    (Input: 'http://2001::1]:80'; Scheme: 'http'; Username: nil; Password: nil; Host: '2001::1]'; Port: 80; Path: nil; Query: nil; Ref: nil),
    (Input: 'http://[2001::1]'; Scheme: 'http'; Username: nil; Password: nil; Host: '[2001::1]'; Port: -1; Path: nil; Query: nil; Ref: nil),
    (Input: 'http://[2001::1]:80'; Scheme: 'http'; Username: nil; Password: nil; Host: '[2001::1]'; Port: 80; Path: nil; Query: nil; Ref: nil),
    (Input: 'http://[[::]]'; Scheme: 'http'; Username: nil; Password: nil; Host: '[[::]]'; Port: -1; Path: nil; Query: nil; Ref: nil));

  PathCases: array[0..8] of TPathUrlParseCase = (
    (Input: ''; Scheme: nil; Path: nil),
    (Input: ':'; Scheme: ''; Path: nil),
    (Input: ':/'; Scheme: ''; Path: '/'),
    (Input: '/'; Scheme: nil; Path: '/'),
    (Input: ' This is \interesting// '#9; Scheme: nil; Path: 'This is \interesting// '#9),
    (Input: 'about:'; Scheme: 'about'; Path: nil),
    (Input: 'about:blank'; Scheme: 'about'; Path: 'blank'),
    (Input: '  about: blank '; Scheme: 'about'; Path: ' blank '),
    (Input: 'javascript :alert("He:/l\l#o?foo"); '; Scheme: 'javascript '; Path: 'alert("He:/l\l#o?foo"); '));

  {$ifdef WINDOWS}
  FileCases: array[0..21] of TUrlParseCase = (
    (Input: 'file:server'; Scheme: 'file'; Username: nil; Password: nil; Host: 'server'; Port: -1; Path: nil; Query: nil; Ref: nil),
    (Input: '  file: server  '#9; Scheme: 'file'; Username: nil; Password: nil; Host: ' server'; Port: -1; Path: nil; Query: nil; Ref: nil),
    (Input: 'FiLe:c|'; Scheme: 'FiLe'; Username: nil; Password: nil; Host: nil; Port: -1; Path: 'c|'; Query: nil; Ref: nil),
    (Input: 'FILE:/\\/server/file'; Scheme: 'FILE'; Username: nil; Password: nil; Host: 'server'; Port: -1; Path: '/file'; Query: nil; Ref: nil),
    (Input: 'file://server/'; Scheme: 'file'; Username: nil; Password: nil; Host: 'server'; Port: -1; Path: '/'; Query: nil; Ref: nil),
    (Input: 'file://localhost/c:/'; Scheme: 'file'; Username: nil; Password: nil; Host: 'localhost'; Port: -1; Path: '/c:/'; Query: nil; Ref: nil),
    (Input: 'file://127.0.0.1/c|\'; Scheme: 'file'; Username: nil; Password: nil; Host: '127.0.0.1'; Port: -1; Path: '/c|\'; Query: nil; Ref: nil),
    (Input: 'file:/'; Scheme: 'file'; Username: nil; Password: nil; Host: nil; Port: -1; Path: nil; Query: nil; Ref: nil),
    (Input: 'file:'; Scheme: 'file'; Username: nil; Password: nil; Host: nil; Port: -1; Path: nil; Query: nil; Ref: nil),
    (Input: 'file:c:\fo\b'; Scheme: 'file'; Username: nil; Password: nil; Host: nil; Port: -1; Path: 'c:\fo\b'; Query: nil; Ref: nil),
    (Input: 'file:/c:\foo/bar'; Scheme: 'file'; Username: nil; Password: nil; Host: nil; Port: -1; Path: '/c:\foo/bar'; Query: nil; Ref: nil),
    (Input: 'file://c:/f\b'; Scheme: 'file'; Username: nil; Password: nil; Host: nil; Port: -1; Path: '/c:/f\b'; Query: nil; Ref: nil),
    (Input: 'file:///C:/foo'; Scheme: 'file'; Username: nil; Password: nil; Host: nil; Port: -1; Path: '/C:/foo'; Query: nil; Ref: nil),
    (Input: 'file://///\/\/c:\f\b'; Scheme: 'file'; Username: nil; Password: nil; Host: nil; Port: -1; Path: '/c:\f\b'; Query: nil; Ref: nil),
    (Input: 'file:server/file'; Scheme: 'file'; Username: nil; Password: nil; Host: 'server'; Port: -1; Path: '/file'; Query: nil; Ref: nil),
    (Input: 'file:/server/file'; Scheme: 'file'; Username: nil; Password: nil; Host: 'server'; Port: -1; Path: '/file'; Query: nil; Ref: nil),
    (Input: 'file://server/file'; Scheme: 'file'; Username: nil; Password: nil; Host: 'server'; Port: -1; Path: '/file'; Query: nil; Ref: nil),
    (Input: 'file:///server/file'; Scheme: 'file'; Username: nil; Password: nil; Host: nil; Port: -1; Path: '/server/file'; Query: nil; Ref: nil),
    (Input: 'file://\server/file'; Scheme: 'file'; Username: nil; Password: nil; Host: nil; Port: -1; Path: '\server/file'; Query: nil; Ref: nil),
    (Input: 'file:////server/file'; Scheme: 'file'; Username: nil; Password: nil; Host: 'server'; Port: -1; Path: '/file'; Query: nil; Ref: nil),
    (Input: 'file:///C:/foo.html?#'; Scheme: 'file'; Username: nil; Password: nil; Host: nil; Port: -1; Path: '/C:/foo.html'; Query: ''; Ref: ''),
    (Input: 'file:///C:/foo.html?query=yes#ref'; Scheme: 'file'; Username: nil; Password: nil; Host: nil; Port: -1; Path: '/C:/foo.html'; Query: 'query=yes'; Ref: 'ref'));
  {$else}
  FileCases: array[0..36] of TUrlParseCase = (
    (Input: 'file:'; Scheme: 'file'; Username: nil; Password: nil; Host: nil; Port: -1; Path: nil; Query: nil; Ref: nil),
    (Input: 'file:path'; Scheme: 'file'; Username: nil; Password: nil; Host: nil; Port: -1; Path: 'path'; Query: nil; Ref: nil),
    (Input: 'file:path/'; Scheme: 'file'; Username: nil; Password: nil; Host: nil; Port: -1; Path: 'path/'; Query: nil; Ref: nil),
    (Input: 'file:path/f.txt'; Scheme: 'file'; Username: nil; Password: nil; Host: nil; Port: -1; Path: 'path/f.txt'; Query: nil; Ref: nil),
    (Input: 'file:/'; Scheme: 'file'; Username: nil; Password: nil; Host: nil; Port: -1; Path: '/'; Query: nil; Ref: nil),
    (Input: 'file:/path'; Scheme: 'file'; Username: nil; Password: nil; Host: nil; Port: -1; Path: '/path'; Query: nil; Ref: nil),
    (Input: 'file:/path/'; Scheme: 'file'; Username: nil; Password: nil; Host: nil; Port: -1; Path: '/path/'; Query: nil; Ref: nil),
    (Input: 'file:/path/f.txt'; Scheme: 'file'; Username: nil; Password: nil; Host: nil; Port: -1; Path: '/path/f.txt'; Query: nil; Ref: nil),
    (Input: 'file://'; Scheme: 'file'; Username: nil; Password: nil; Host: nil; Port: -1; Path: nil; Query: nil; Ref: nil),
    (Input: 'file://server'; Scheme: 'file'; Username: nil; Password: nil; Host: 'server'; Port: -1; Path: nil; Query: nil; Ref: nil),
    (Input: 'file://server/'; Scheme: 'file'; Username: nil; Password: nil; Host: 'server'; Port: -1; Path: '/'; Query: nil; Ref: nil),
    (Input: 'file://server/f.txt'; Scheme: 'file'; Username: nil; Password: nil; Host: 'server'; Port: -1; Path: '/f.txt'; Query: nil; Ref: nil),
    (Input: 'file:///'; Scheme: 'file'; Username: nil; Password: nil; Host: nil; Port: -1; Path: '/'; Query: nil; Ref: nil),
    (Input: 'file:///path'; Scheme: 'file'; Username: nil; Password: nil; Host: nil; Port: -1; Path: '/path'; Query: nil; Ref: nil),
    (Input: 'file:///path/'; Scheme: 'file'; Username: nil; Password: nil; Host: nil; Port: -1; Path: '/path/'; Query: nil; Ref: nil),
    (Input: 'file:///path/f.txt'; Scheme: 'file'; Username: nil; Password: nil; Host: nil; Port: -1; Path: '/path/f.txt'; Query: nil; Ref: nil),
    (Input: 'file:////'; Scheme: 'file'; Username: nil; Password: nil; Host: nil; Port: -1; Path: '/'; Query: nil; Ref: nil),
    (Input: 'file:////path'; Scheme: 'file'; Username: nil; Password: nil; Host: nil; Port: -1; Path: '/path'; Query: nil; Ref: nil),
    (Input: 'file:////path/'; Scheme: 'file'; Username: nil; Password: nil; Host: nil; Port: -1; Path: '/path/'; Query: nil; Ref: nil),
    (Input: 'file:////path/f.txt'; Scheme: 'file'; Username: nil; Password: nil; Host: nil; Port: -1; Path: '/path/f.txt'; Query: nil; Ref: nil),
    (Input: 'path/f.txt'; Scheme: nil; Username: nil; Password: nil; Host: nil; Port: -1; Path: 'path/f.txt'; Query: nil; Ref: nil),
    (Input: 'path:80/f.txt'; Scheme: 'path'; Username: nil; Password: nil; Host: nil; Port: -1; Path: '80/f.txt'; Query: nil; Ref: nil),
    (Input: 'path/f.txt:80'; Scheme: 'path/f.txt'; Username: nil; Password: nil; Host: nil; Port: -1; Path: '80'; Query: nil; Ref: nil),
    (Input: '/path/f.txt'; Scheme: nil; Username: nil; Password: nil; Host: nil; Port: -1; Path: '/path/f.txt'; Query: nil; Ref: nil),
    (Input: '/path:80/f.txt'; Scheme: nil; Username: nil; Password: nil; Host: nil; Port: -1; Path: '/path:80/f.txt'; Query: nil; Ref: nil),
    (Input: '/path/f.txt:80'; Scheme: nil; Username: nil; Password: nil; Host: nil; Port: -1; Path: '/path/f.txt:80'; Query: nil; Ref: nil),
    (Input: '//server/f.txt'; Scheme: nil; Username: nil; Password: nil; Host: 'server'; Port: -1; Path: '/f.txt'; Query: nil; Ref: nil),
    (Input: '//server:80/f.txt'; Scheme: nil; Username: nil; Password: nil; Host: 'server:80'; Port: -1; Path: '/f.txt'; Query: nil; Ref: nil),
    (Input: '//server/f.txt:80'; Scheme: nil; Username: nil; Password: nil; Host: 'server'; Port: -1; Path: '/f.txt:80'; Query: nil; Ref: nil),
    (Input: '///path/f.txt'; Scheme: nil; Username: nil; Password: nil; Host: nil; Port: -1; Path: '/path/f.txt'; Query: nil; Ref: nil),
    (Input: '///path:80/f.txt'; Scheme: nil; Username: nil; Password: nil; Host: nil; Port: -1; Path: '/path:80/f.txt'; Query: nil; Ref: nil),
    (Input: '///path/f.txt:80'; Scheme: nil; Username: nil; Password: nil; Host: nil; Port: -1; Path: '/path/f.txt:80'; Query: nil; Ref: nil),
    (Input: '////path/f.txt'; Scheme: nil; Username: nil; Password: nil; Host: nil; Port: -1; Path: '/path/f.txt'; Query: nil; Ref: nil),
    (Input: '////path:80/f.txt'; Scheme: nil; Username: nil; Password: nil; Host: nil; Port: -1; Path: '/path:80/f.txt'; Query: nil; Ref: nil),
    (Input: '////path/f.txt:80'; Scheme: nil; Username: nil; Password: nil; Host: nil; Port: -1; Path: '/path/f.txt:80'; Query: nil; Ref: nil),
    (Input: 'file:///foo.html?#'; Scheme: 'file'; Username: nil; Password: nil; Host: nil; Port: -1; Path: '/foo.html'; Query: ''; Ref: ''),
    (Input: 'file:///foo.html?q=y#ref'; Scheme: 'file'; Username: nil; Password: nil; Host: nil; Port: -1; Path: '/foo.html'; Query: 'q=y'; Ref: 'ref'));
  {$endif}

  { the last part of the path, without what follows a semicolon }
  ExtractCases: array[0..14] of TFileNameCase = (
    (Input: 'http://www.google.com'; Expected: nil),
    (Input: 'http://www.google.com/'; Expected: ''),
    (Input: 'http://www.google.com/search'; Expected: 'search'),
    (Input: 'http://www.google.com/search/'; Expected: ''),
    (Input: 'http://www.google.com/foo/bar.html?baz=22'; Expected: 'bar.html'),
    (Input: 'http://www.google.com/foo/bar.html#ref'; Expected: 'bar.html'),
    (Input: 'http://www.google.com/search/;param'; Expected: ''),
    (Input: 'http://www.google.com/foo/bar.html;param#ref'; Expected: 'bar.html'),
    (Input: 'http://www.google.com/foo/bar.html;foo;param#ref'; Expected: 'bar.html'),
    (Input: 'http://www.google.com/foo/bar.html?query#ref'; Expected: 'bar.html'),
    (Input: 'http://www.google.com/foo;/bar.html'; Expected: 'bar.html'),
    (Input: 'http://www.google.com/foo;/'; Expected: ''),
    (Input: 'http://www.google.com/foo;'; Expected: 'foo'),
    (Input: 'http://www.google.com/;'; Expected: ''),
    (Input: 'http://www.google.com/foo;bar;html'; Expected: 'foo'));

  { mailto has no host }
  MailtoCases: array[0..9] of TMailtoUrlParseCase = (
    (Input: 'mailto:foo@gmail.com'; Scheme: 'mailto'; Path: 'foo@gmail.com'; Query: nil),
    (Input: '  mailto: to  '#9; Scheme: 'mailto'; Path: ' to'; Query: nil),
    (Input: 'mailto:addr1%2C%20addr2 '; Scheme: 'mailto'; Path: 'addr1%2C%20addr2'; Query: nil),
    (Input: 'Mailto:addr1, addr2 '; Scheme: 'Mailto'; Path: 'addr1, addr2'; Query: nil),
    (Input: 'mailto:addr1:addr2 '; Scheme: 'mailto'; Path: 'addr1:addr2'; Query: nil),
    (Input: 'mailto:?to=addr1,addr2'; Scheme: 'mailto'; Path: nil; Query: 'to=addr1,addr2'),
    (Input: 'mailto:?to=addr1%2C%20addr2'; Scheme: 'mailto'; Path: nil; Query: 'to=addr1%2C%20addr2'),
    (Input: 'mailto:addr1?to=addr2'; Scheme: 'mailto'; Path: 'addr1'; Query: 'to=addr2'),
    (Input: 'mailto:?body=#foobar#'; Scheme: 'mailto'; Path: nil; Query: 'body=#foobar#'),
    (Input: 'mailto:#?body=#foobar#'; Scheme: 'mailto'; Path: '#'; Query: 'body=#foobar#'));

  { with another address in it }
  FileSystemCases: array[0..5] of TFileSystemUrlParseCase = (
    (Input: 'filesystem:http://user:pass@foo:21/temporary/bar;par?b#c'; InnerScheme: 'http'; InnerUsername: 'user'; InnerPassword: 'pass'; InnerHost: 'foo'; InnerPort: 21; InnerPath: '/temporary'; Path: '/bar;par'; Query: 'b'; Ref: 'c'),
    (Input: 'filesystem:https://foo/persistent/bar;par/'; InnerScheme: 'https'; InnerUsername: nil; InnerPassword: nil; InnerHost: 'foo'; InnerPort: -1; InnerPath: '/persistent'; Path: '/bar;par/'; Query: nil; Ref: nil),
    (Input: 'filesystem:file:///persistent/bar;par/'; InnerScheme: 'file'; InnerUsername: nil; InnerPassword: nil; InnerHost: nil; InnerPort: -1; InnerPath: '/persistent'; Path: '/bar;par/'; Query: nil; Ref: nil),
    (Input: 'filesystem:file:///persistent/bar;par/?query#ref'; InnerScheme: 'file'; InnerUsername: nil; InnerPassword: nil; InnerHost: nil; InnerPort: -1; InnerPath: '/persistent'; Path: '/bar;par/'; Query: 'query'; Ref: 'ref'),
    (Input: 'filesystem:file:///persistent'; InnerScheme: 'file'; InnerUsername: nil; InnerPassword: nil; InnerHost: nil; InnerPort: -1; InnerPath: '/persistent'; Path: ''; Query: nil; Ref: nil),
    (Input: 'filesystem:'; InnerScheme: nil; InnerUsername: nil; InnerPassword: nil; InnerHost: nil; InnerPort: -1; InnerPath: nil; Path: nil; Query: nil; Ref: nil));

  { schemes that nobody has written rules for }
  NonSpecialCases: array[0..12] of TUrlParseCase = (
    (Input: 'git://user:pass@foo:21/bar;par?b#c'; Scheme: 'git'; Username: 'user'; Password: 'pass'; Host: 'foo'; Port: 21; Path: '/bar;par'; Query: 'b'; Ref: 'c'),
    (Input: 'git://host'; Scheme: 'git'; Username: nil; Password: nil; Host: 'host'; Port: -1; Path: nil; Query: nil; Ref: nil),
    (Input: 'git://host/a/../b'; Scheme: 'git'; Username: nil; Password: nil; Host: 'host'; Port: -1; Path: '/a/../b'; Query: nil; Ref: nil),
    (Input: 'git://host/a b'; Scheme: 'git'; Username: nil; Password: nil; Host: 'host'; Port: -1; Path: '/a b'; Query: nil; Ref: nil),
    (Input: 'git://ho\st/'; Scheme: 'git'; Username: nil; Password: nil; Host: 'ho\st'; Port: -1; Path: '/'; Query: nil; Ref: nil),
    (Input: 'git://@host'; Scheme: 'git'; Username: ''; Password: nil; Host: 'host'; Port: -1; Path: nil; Query: nil; Ref: nil),
    (Input: 'git://@'; Scheme: 'git'; Username: ''; Password: nil; Host: nil; Port: -1; Path: nil; Query: nil; Ref: nil),
    (Input: 'git://:80'; Scheme: 'git'; Username: nil; Password: nil; Host: nil; Port: 80; Path: nil; Query: nil; Ref: nil),
    (Input: 'git://'; Scheme: 'git'; Username: nil; Password: nil; Host: ''; Port: -1; Path: nil; Query: nil; Ref: nil),
    (Input: 'git:///'; Scheme: 'git'; Username: nil; Password: nil; Host: ''; Port: -1; Path: '/'; Query: nil; Ref: nil),
    (Input: 'git:////'; Scheme: 'git'; Username: nil; Password: nil; Host: ''; Port: -1; Path: '//'; Query: nil; Ref: nil),
    (Input: 'git:/'; Scheme: 'git'; Username: nil; Password: nil; Host: nil; Port: -1; Path: '/'; Query: nil; Ref: nil),
    (Input: 'git:/trailing-space '; Scheme: 'git'; Username: nil; Password: nil; Host: nil; Port: -1; Path: '/trailing-space'; Query: nil; Ref: nil));

  { where the path does not begin with a slash, it is only some text }
  NonSpecialOpaquePathCases: array[0..4] of TUrlParseCase = (
    (Input: 'git:'; Scheme: 'git'; Username: nil; Password: nil; Host: nil; Port: -1; Path: nil; Query: nil; Ref: nil),
    (Input: 'git:opaque'; Scheme: 'git'; Username: nil; Password: nil; Host: nil; Port: -1; Path: 'opaque'; Query: nil; Ref: nil),
    (Input: 'git:opaque?a=b#c'; Scheme: 'git'; Username: nil; Password: nil; Host: nil; Port: -1; Path: 'opaque'; Query: 'a=b'; Ref: 'c'),
    (Input: 'git: o p a q u e '; Scheme: 'git'; Username: nil; Password: nil; Host: nil; Port: -1; Path: ' o p a q u e'; Query: nil; Ref: nil),
    (Input: 'git:opa\que'; Scheme: 'git'; Username: nil; Password: nil; Host: nil; Port: -1; Path: 'opa\que'; Query: nil; Ref: nil));

{ nil is a part that is not there, which is not the same as an empty one }
procedure ExpectComponent(const Input: TStringView; Reference: PAnsiChar; const Component: TComponent; const What: string);
begin
  EXPECT_TRUE(Component.IsValid or (Component.Len = -1), Input.ToString + ', ' + What + ': -1 is the only negative length');
  EXPECT_TRUE(Component.Start >= 0, Input.ToString + ', ' + What + ': where it begins');
  EXPECT_EQ(Z(Reference), Component.MaybeAsViewOn(Input), Input.ToString + ', ' + What);
end;

{ not there: from 0, and with a length of -1 }
procedure ExpectInvalidComponent(const Component: TComponent);
begin
  EXPECT_EQ(0, Component.Start);
  EXPECT_EQ(-1, Component.Len);
end;

procedure ExpectRange(Start, Len: LongInt; const Component: TComponent);
begin
  EXPECT_EQ(Start, Component.Start);
  EXPECT_EQ(Len, Component.Len);
end;

{ not there, empty, or with something in it }
procedure TestComponentPredicates;
var Invalid, Empty, Nonempty: TComponent;
begin
  Invalid := Component;
  EXPECT_FALSE(Invalid.IsValid);
  EXPECT_TRUE(Invalid.IsEmpty);
  EXPECT_FALSE(Invalid.IsNonempty);
  Empty := Component(3, 0);
  EXPECT_TRUE(Empty.IsValid);
  EXPECT_TRUE(Empty.IsEmpty);
  EXPECT_FALSE(Empty.IsNonempty);
  Nonempty := Component(3, 1);
  EXPECT_TRUE(Nonempty.IsValid);
  EXPECT_FALSE(Nonempty.IsEmpty);
  EXPECT_TRUE(Nonempty.IsNonempty);
end;

{ a name without a password }
procedure TestUsernameOnlyUserInfoUTF16;
var Url: TStringView16; Parsed: TParsed;
begin
  Url := u('http://a@c:29/d');
  Parsed := ParseStandardUrl(Url);
  ExpectRange(7, 1, Parsed.Username);
  ExpectInvalidComponent(Parsed.Password);
  ExpectRange(9, 1, Parsed.Host);
  EXPECT_EQ(29, ParsePort(Url, Parsed.Port));
  ExpectRange(13, 2, Parsed.Path);
end;

{ the sign is there, but no name before it }
procedure TestEmptyUsernameUserInfoUTF16;
var Url: TStringView16; Parsed: TParsed;
begin
  Url := u('http://@c:29/d');
  Parsed := ParseStandardUrl(Url);
  ExpectRange(7, 0, Parsed.Username);
  ExpectInvalidComponent(Parsed.Password);
  ExpectRange(8, 1, Parsed.Host);
  EXPECT_EQ(29, ParsePort(Url, Parsed.Port));
  ExpectRange(12, 2, Parsed.Path);
end;

{ the sign before the part does not belong to it, and must not be seen }
procedure TestParseAuthorityDoesNotInspectBeforeComponent;
var Spec: TStringView; Username, Password, HostName, PortNum: TComponent;
begin
  Spec := SV('@host:29');
  ParseAuthority(Spec, Component(1, 7), TParserMode.kSpecialURL, Username, Password, HostName, PortNum);
  ExpectInvalidComponent(Username);
  ExpectInvalidComponent(Password);
  ExpectRange(1, 4, HostName);
  ExpectRange(6, 2, PortNum);
  EXPECT_EQ(29, ParsePort(Spec, PortNum));
end;

{ all parts of one address }
procedure UrlParseCaseMatches(const Expected: TUrlParseCase; const Parsed: TParsed);
var Url: TStringView;
begin
  Url := Z(Expected.Input);
  ExpectComponent(Url, Expected.Scheme, Parsed.Scheme, 'scheme');
  ExpectComponent(Url, Expected.Username, Parsed.Username, 'username');
  ExpectComponent(Url, Expected.Password, Parsed.Password, 'password');
  ExpectComponent(Url, Expected.Host, Parsed.Host, 'host');
  EXPECT_EQ(Expected.Port, ParsePort(Url, Parsed.Port), Url.ToString + ', port');
  ExpectComponent(Url, Expected.Path, Parsed.Path, 'path');
  ExpectComponent(Url, Expected.Query, Parsed.Query, 'query');
  ExpectComponent(Url, Expected.Ref, Parsed.Ref, 'ref');
end;

{ the length is up to the end of the last part }
procedure TestLength;
var C: PAnsiChar;
begin
  for C in LengthCases do EXPECT_EQ(Z(C).Len, ParseStandardUrl(Z(C)).Length, C);
end;

{ how many characters come before a part }
procedure TestCountCharactersBefore;
var C: TCountCase; Parsed: TParsed;
begin
  for C in CountCases do
  begin
    { a simple way to tell which it is }
    if C.Url^ = 'f' then Parsed := ParseFileUrl(Z(C.Url)) else Parsed := ParseStandardUrl(Z(C.Url));
    EXPECT_EQ(C.ExpectedCount, Parsed.CountCharactersBefore(C.Component, C.IncludeDelimiter), C.Url);
  end;
end;

procedure TestStandard;
var C: TUrlParseCase;
begin
  for C in Cases do UrlParseCaseMatches(C, ParseStandardUrl(Z(C.Input)));
end;

{ only a scheme and the rest }
procedure TestPathUrl;
var C: TPathUrlParseCase; Parsed: TParsed;
begin
  for C in PathCases do
  begin
    Parsed := ParsePathUrl(Z(C.Input), False);
    ExpectComponent(Z(C.Input), C.Scheme, Parsed.Scheme, 'scheme');
    ExpectComponent(Z(C.Input), C.Path, Parsed.GetContent, 'path');
    { these are never used }
    ExpectInvalidComponent(Parsed.Username);
    ExpectInvalidComponent(Parsed.Password);
    ExpectInvalidComponent(Parsed.Host);
    ExpectInvalidComponent(Parsed.Port);
  end;
end;

procedure TestParseFileUrl;
var C: TUrlParseCase; Parsed: TParsed;
begin
  for C in FileCases do
  begin
    Parsed := ParseFileUrl(Z(C.Input));
    UrlParseCaseMatches(C, Parsed);
    EXPECT_FALSE(Parsed.HasOpaquePath);
  end;
end;

{ the name of the file }
procedure TestExtractFileName;
var C: TFileNameCase; FileName: TComponent;
begin
  for C in ExtractCases do
  begin
    ExtractFileName(Z(C.Input), ParseStandardUrl(Z(C.Input)).Path, FileName);
    ExpectComponent(Z(C.Input), C.Expected, FileName, 'name');
  end;
end;

{ is the parameter there, with this name and value? With nil: is it not? }
function NthParameterIs(const Url: TStringView; Parameter: LongInt; ExpectedKey, ExpectedValue: PAnsiChar): Boolean;
var Query, Key, Value: TComponent; I: LongInt;
begin
  Query := ParseStandardUrl(Url).Query;
  for I := 1 to Parameter do
  begin
    if not ExtractQueryKeyValue(Url, Query, Key, Value) then Exit(ExpectedKey = nil);
    if I = Parameter then
      Exit((ExpectedKey <> nil) and (Key.AsViewOn(Url) = Z(ExpectedKey)) and (Value.AsViewOn(Url) = Z(ExpectedValue)));
  end;
  Result := ExpectedKey = nil;
end;

{ names and values behind the question mark }
procedure TestExtractQueryKeyValue;
var A, B, C, D, E, F: TStringView;
begin
  EXPECT_TRUE(NthParameterIs(SV('http://www.google.com'), 1, nil, nil));
  A := SV('http://www.google.com?arg1=1&arg2=2&bar');
  EXPECT_TRUE(NthParameterIs(A, 1, 'arg1', '1'));
  EXPECT_TRUE(NthParameterIs(A, 2, 'arg2', '2'));
  EXPECT_TRUE(NthParameterIs(A, 3, 'bar', ''));
  EXPECT_TRUE(NthParameterIs(A, 4, nil, nil));
  { an empty one at the end }
  B := SV('http://www.google.com?foo=bar&');
  EXPECT_TRUE(NthParameterIs(B, 1, 'foo', 'bar'));
  EXPECT_TRUE(NthParameterIs(B, 2, nil, nil));
  { and at the beginning }
  C := SV('http://www.google.com?&foo=bar');
  EXPECT_TRUE(NthParameterIs(C, 1, '', ''));
  EXPECT_TRUE(NthParameterIs(C, 2, 'foo', 'bar'));
  EXPECT_TRUE(NthParameterIs(C, 3, nil, nil));
  { without a name }
  D := SV('http://www.google.com?=foo');
  EXPECT_TRUE(NthParameterIs(D, 1, '', 'foo'));
  EXPECT_TRUE(NthParameterIs(D, 2, nil, nil));
  { without a value }
  E := SV('http://www.google.com?foo=');
  EXPECT_TRUE(NthParameterIs(E, 1, 'foo', ''));
  EXPECT_TRUE(NthParameterIs(E, 2, nil, nil));
  { several empty ones, and one whose value is a sign }
  F := SV('http://www.google.com?&&==&=');
  EXPECT_TRUE(NthParameterIs(F, 1, '', ''));
  EXPECT_TRUE(NthParameterIs(F, 2, '', ''));
  EXPECT_TRUE(NthParameterIs(F, 3, '', '='));
  EXPECT_TRUE(NthParameterIs(F, 4, '', ''));
  EXPECT_TRUE(NthParameterIs(F, 5, nil, nil));
end;

{ the addresses are the path }
procedure TestMailtoUrl;
var C: TMailtoUrlParseCase; Parsed: TParsed; Url: TStringView;
begin
  for C in MailtoCases do
  begin
    Url := Z(C.Input);
    Parsed := ParseMailtoUrl(Url);
    ExpectComponent(Url, C.Scheme, Parsed.Scheme, 'scheme');
    ExpectComponent(Url, C.Path, Parsed.Path, 'path');
    ExpectComponent(Url, C.Query, Parsed.Query, 'query');
    EXPECT_EQ(PORT_UNSPECIFIED, ParsePort(Url, Parsed.Port));
    EXPECT_FALSE(Parsed.HasOpaquePath);
    { these are never used }
    ExpectInvalidComponent(Parsed.Username);
    ExpectInvalidComponent(Parsed.Password);
    ExpectInvalidComponent(Parsed.Port);
    ExpectInvalidComponent(Parsed.Ref);
  end;
end;

{ the scheme, and then a whole address }
procedure TestFileSystemUrl;
var C: TFileSystemUrlParseCase; Parsed, Inner: TParsed; Url: TStringView;
begin
  for C in FileSystemCases do
  begin
    Url := Z(C.Input);
    Parsed := ParseFileSystemUrl(Url);
    ExpectComponent(Url, 'filesystem', Parsed.Scheme, 'scheme');
    EXPECT_TRUE((C.InnerScheme <> nil) = Parsed.HasInnerParsed, C.Input);
    { the one within has a scheme and a host of its own }
    if Parsed.HasInnerParsed then
    begin
      Inner := Parsed.InnerParsed;
      ExpectComponent(Url, C.InnerScheme, Inner.Scheme, 'inner scheme');
      ExpectComponent(Url, C.InnerUsername, Inner.Username, 'inner username');
      ExpectComponent(Url, C.InnerPassword, Inner.Password, 'inner password');
      ExpectComponent(Url, C.InnerHost, Inner.Host, 'inner host');
      EXPECT_EQ(C.InnerPort, ParsePort(Url, Inner.Port), C.Input);
      { these are never used }
      ExpectInvalidComponent(Inner.Query);
      ExpectInvalidComponent(Inner.Ref);
    end;
    ExpectComponent(Url, C.Path, Parsed.Path, 'path');
    ExpectComponent(Url, C.Query, Parsed.Query, 'query');
    ExpectComponent(Url, C.Ref, Parsed.Ref, 'ref');
    EXPECT_FALSE(Parsed.HasOpaquePath);
    ExpectInvalidComponent(Parsed.Username);
    ExpectInvalidComponent(Parsed.Password);
    ExpectInvalidComponent(Parsed.Host);
    ExpectInvalidComponent(Parsed.Port);
  end;
end;

{ with a host or a path that can be taken apart }
procedure TestNonSpecial;
var C: TUrlParseCase; Parsed: TParsed;
begin
  for C in NonSpecialCases do
  begin
    Parsed := ParseNonSpecialUrl(Z(C.Input));
    UrlParseCaseMatches(C, Parsed);
    EXPECT_FALSE(Parsed.HasOpaquePath, C.Input);
  end;
end;

{ with a path that is only text }
procedure TestNonSpecialOpaquePath;
var C: TUrlParseCase; Parsed: TParsed;
begin
  for C in NonSpecialOpaquePathCases do
  begin
    Parsed := ParseNonSpecialUrl(Z(C.Input));
    UrlParseCaseMatches(C, Parsed);
    EXPECT_TRUE(Parsed.HasOpaquePath, C.Input);
  end;
end;

procedure RegisterTests;
begin
  TEST('URLParser', 'ComponentPredicates', @TestComponentPredicates);
  TEST('URLParser', 'UsernameOnlyUserInfoUTF16', @TestUsernameOnlyUserInfoUTF16);
  TEST('URLParser', 'EmptyUsernameUserInfoUTF16', @TestEmptyUsernameUserInfoUTF16);
  TEST('URLParser', 'ParseAuthorityDoesNotInspectBeforeComponent', @TestParseAuthorityDoesNotInspectBeforeComponent);
  TEST('URLParser', 'Length', @TestLength);
  TEST('URLParser', 'CountCharactersBefore', @TestCountCharactersBefore);
  TEST('URLParser', 'Standard', @TestStandard);
  TEST('URLParser', 'PathUrl', @TestPathUrl);
  TEST('URLParser', 'ParseFileUrl', @TestParseFileUrl);
  TEST('URLParser', 'ExtractFileName', @TestExtractFileName);
  TEST('URLParser', 'ExtractQueryKeyValue', @TestExtractQueryKeyValue);
  TEST('URLParser', 'MailtoUrl', @TestMailtoUrl);
  TEST('URLParser', 'FileSystemUrl', @TestFileSystemUrl);
  TEST('URLParser', 'NonSpecial', @TestNonSpecial);
  TEST('URLParser', 'NonSpecialOpaquePath', @TestNonSpecialOpaquePath);
end;

end.
