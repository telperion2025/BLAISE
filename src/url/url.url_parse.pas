{ url.url_parse - finds the parts of a web address without changing it. Ported
  from url/third_party/mozilla/url_parse.h and .cc, url/url_parse_file.cc,
  url/url_parse_internal.h and url/url_file.h, Chromium 150.0.7871.323.
  Copyright 2007-2013 The Chromium Authors; Pascal version copyright (c) 2026
  Andrew Christison. BSD licence, see LICENSE.

  Based on nsURLParsers.cc from Mozilla, of which this must be said: The
  contents of this file are subject to the Mozilla Public License Version 1.1
  (the "License"); you may not use this file except in compliance with the
  License. You may obtain a copy of the License at http://www.mozilla.org/MPL/
  Software distributed under the License is distributed on an "AS IS" basis,
  WITHOUT WARRANTY OF ANY KIND, either express or implied. See the License for
  the specific language governing rights and limitations under the License.
  The Original Code is mozilla.org code. The Initial Developer of the Original
  Code is Netscape Communications Corporation. Portions created by the Initial
  Developer are Copyright (C) 1998 the Initial Developer. All Rights Reserved.
  Contributor(s): Darin Fisher (original author); the authors above.
  Alternatively, it may be used under the GNU GPL 2 or the GNU LGPL 2.1, or
  later ones: licences/mozilla_url_parse.txt has the whole notice.

  What is different here:
  - Component is TComponent, and its begin and end() are Start and EndPos:
    both are words of Pascal's.
  - What the original writes once for all kinds of character is in
    url.url_parse.inc, which is compiled for each of the two.
  - The functions that take a pointer and a length are left out. }
unit url.url_parse;

{$mode delphi}{$H+}{$macro on}{$scopedenums on}

interface

uses base.strings.string_view;

type
  { special ones are http and its like, where \ is as good as / }
  TParserMode = (kSpecialURL, kNonSpecialURL);

  { where a part of the address is. One that is not there has Len -1, which is
    not the same as an empty one: http://host/? has an empty query }
  TComponent = record
    Start, Len: LongInt;
    { the same part, seen from a text that has Offset more characters in front }
    procedure OffsetBy(Offset: SizeInt);
    { the place behind the last character }
    function EndPos: LongInt; inline;
    function IsValid: Boolean; inline;
    { empty or not there }
    function IsEmpty: Boolean; inline;
    function IsNonempty: Boolean; inline;
    procedure Reset; inline;
    class operator Equal(const A, B: TComponent): Boolean;
    { only for one that is there }
    function AsViewOn(const Source: TStringView): TStringView; overload;
    function AsViewOn(const Source: TStringView16): TStringView16; overload;
    { NoView for one that is not }
    function MaybeAsViewOn(const Source: TStringView): TStringView; overload;
    function MaybeAsViewOn(const Source: TStringView16): TStringView16; overload;
  end;

  { in the order in which they stand in an address: CountCharactersBefore
    compares them }
  TComponentType = (SCHEME, USERNAME, PASSWORD, HOST, PORT, PATH, QUERY, REF);

  { The parts of an address, without what is between them: neither the colon
    behind the scheme nor the ? before the query belongs to one }
  TParsed = record
  private
    { none or one, which nobody changes once it is here }
    FInner: array of TParsed;
  public
    Scheme, Username, Password, Host, Port, Path, Query, Ref: TComponent;
    { there was a new line and a < in it, which looks like stolen markup }
    PotentiallyDanglingMarkup: Boolean;
    { it does not begin with a slash, like that of data: }
    HasOpaquePath: Boolean;
    class operator Initialize(var A: TParsed);
    procedure Clear;
    { how long the address is }
    function Length: LongInt;
    { how much there is before a part, whether it is there or not. The
      delimiter is the : before a port, the ? and the # }
    function CountCharactersBefore(What: TComponentType; IncludeDelimiter: Boolean): LongInt;
    { everything behind the scheme and the colon }
    function GetContent: TComponent;
    { the address inside of a filesystem: one }
    function HasInnerParsed: Boolean; inline;
    { only if HasInnerParsed }
    function InnerParsed: TParsed;
    procedure SetInnerParsed(const Inner: TParsed);
    procedure ClearInnerParsed;
  end;

const
  { there is no port, or it is empty }
  PORT_UNSPECIFIED = -1;
  { there is one, but it is no number, or one that is too big }
  PORT_INVALID = -2;

function Component: TComponent; overload; inline;
function Component(Start, Len: LongInt): TComponent; overload; inline;
{ from Start up to, but not including, EndPos }
function MakeRange(Start, EndPos: SizeInt): TComponent;

{ does it end the part with the host? }
function IsAuthorityTerminator(Ch: WideChar; ParserMode: TParserMode): Boolean;

{ The same functions are declared for both kinds of character: the macros say
  what TView and CHAR stand for while the file is read }
{$define INTERFACE_PART}
{$define TView := TStringView}{$define CHAR := AnsiChar}
{$I url.url_parse.inc}
{$define TView := TStringView16}{$define CHAR := WideChar}
{$I url.url_parse.inc}
{$undef INTERFACE_PART}

implementation

uses base.strings.string_util, url.url_constants, url.url_util;

function Component: TComponent;
begin
  Result.Start := 0;
  Result.Len := -1;
end;

function Component(Start, Len: LongInt): TComponent;
begin
  Result.Start := Start;
  Result.Len := Len;
end;

function MakeRange(Start, EndPos: SizeInt): TComponent;
begin
  CHECK((Start <= EndPos) and (EndPos <= High(LongInt)));
  Result.Start := Start;
  Result.Len := EndPos - Start;
end;

procedure TComponent.OffsetBy(Offset: SizeInt);
begin
  CHECK((Offset >= 0) and (Start + Offset <= High(LongInt)));
  Inc(Start, Offset);
end;

function TComponent.EndPos: LongInt;
begin
  Result := Start + Len;
end;

function TComponent.IsValid: Boolean;
begin
  Result := Len >= 0;
end;

function TComponent.IsEmpty: Boolean;
begin
  Result := Len <= 0;
end;

function TComponent.IsNonempty: Boolean;
begin
  Result := Len > 0;
end;

procedure TComponent.Reset;
begin
  Start := 0;
  Len := -1;
end;

class operator TComponent.Equal(const A, B: TComponent): Boolean;
begin
  Result := (A.Start = B.Start) and (A.Len = B.Len);
end;

function TComponent.AsViewOn(const Source: TStringView): TStringView;
begin
  Assert(IsValid);
  Result := Source.Substr(Start, Len);
end;

function TComponent.AsViewOn(const Source: TStringView16): TStringView16;
begin
  Assert(IsValid);
  Result := Source.Substr(Start, Len);
end;

function TComponent.MaybeAsViewOn(const Source: TStringView): TStringView;
begin
  if IsValid then Result := Source.Substr(Start, Len) else Result := TStringView.NoView;
end;

function TComponent.MaybeAsViewOn(const Source: TStringView16): TStringView16;
begin
  if IsValid then Result := Source.Substr(Start, Len) else Result := TStringView16.NoView;
end;

class operator TParsed.Initialize(var A: TParsed);
begin
  { the memory of the new record holds anything at all: to give nil to FInner in
    the normal way would free what is there }
  Pointer(A.FInner) := nil;
  A.Clear;
end;

procedure TParsed.Clear;
begin
  FInner := nil;
  Scheme.Reset;
  Username.Reset;
  Password.Reset;
  Host.Reset;
  Port.Reset;
  Path.Reset;
  Query.Reset;
  Ref.Reset;
  PotentiallyDanglingMarkup := False;
  HasOpaquePath := False;
end;

function TParsed.HasInnerParsed: Boolean;
begin
  Result := FInner <> nil;
end;

function TParsed.InnerParsed: TParsed;
begin
  Result := FInner[0];
end;

procedure TParsed.SetInnerParsed(const Inner: TParsed);
var Copy_: TParsed;
begin
  { always a new array: copies of this record may share the old one }
  Copy_ := Inner;
  FInner := nil;
  SetLength(FInner, 1);
  FInner[0] := Copy_;
end;

procedure TParsed.ClearInnerParsed;
begin
  FInner := nil;
end;

function TParsed.Length: LongInt;
begin
  { a ref is always the last part, so its end is the end of everything }
  if Ref.IsValid then Result := Ref.EndPos else Result := CountCharactersBefore(TComponentType.REF, False);
end;

function TParsed.CountCharactersBefore(What: TComponentType; IncludeDelimiter: Boolean): LongInt;
begin
  { nothing is before the scheme, whatever else is there }
  if What = TComponentType.SCHEME then Exit(Scheme.Start);
  { Result is behind the last part that is there }
  Result := 0;
  if Scheme.IsValid then Result := Scheme.EndPos + 1;        { and over the : }
  if Username.IsValid then
  begin
    if What <= TComponentType.USERNAME then Exit(Username.Start);
    Result := Username.EndPos + 1;                           { the @ or : }
  end;
  if Password.IsValid then
  begin
    if What <= TComponentType.PASSWORD then Exit(Password.Start);
    Result := Password.EndPos + 1;                           { the @ }
  end;
  if Host.IsValid then
  begin
    if What <= TComponentType.HOST then Exit(Host.Start);
    Result := Host.EndPos;
  end;
  { from here on the delimiter is in front of the part and may be asked for with
    it }
  if Port.IsValid then
  begin
    if (What < TComponentType.PORT) or ((What = TComponentType.PORT) and IncludeDelimiter) then Exit(Port.Start - 1);
    if What = TComponentType.PORT then Exit(Port.Start);
    Result := Port.EndPos;
  end;
  if Path.IsValid then
  begin
    if What <= TComponentType.PATH then Exit(Path.Start);
    Result := Path.EndPos;
  end;
  if Query.IsValid then
  begin
    if (What < TComponentType.QUERY) or ((What = TComponentType.QUERY) and IncludeDelimiter) then Exit(Query.Start - 1);
    if What = TComponentType.QUERY then Exit(Query.Start);
    Result := Query.EndPos;
  end;
  { the ref is the last one, so What cannot be behind it }
  if Ref.IsValid then
    if (What = TComponentType.REF) and not IncludeDelimiter then Result := Ref.Start
    else Result := Ref.Start - 1;
end;

function TParsed.GetContent: TComponent;
var First, Len: LongInt;
begin
  { which is the first place behind the colon, also when there is no user }
  First := CountCharactersBefore(TComponentType.USERNAME, False);
  Len := Length - First;
  { one that is empty is as good as none }
  if Len <> 0 then Result := Component(First, Len) else Result.Reset;
end;

function IsAuthorityTerminator(Ch: WideChar; ParserMode: TParserMode): Boolean;
begin
  Result := (Ch = '/') or (Ch = '?') or (Ch = '#') or ((Ch = '\') and (ParserMode = TParserMode.kSpecialURL));
end;

{$define TView := TStringView}{$define CHAR := AnsiChar}
{$I url.url_parse.inc}
{$define TView := TStringView16}{$define CHAR := WideChar}
{$I url.url_parse.inc}

end.
