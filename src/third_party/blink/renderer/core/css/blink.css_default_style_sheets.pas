{ blink.css_default_style_sheets - the rules of the browser itself, which say
  what a page looks like that says nothing. After Chromium 150's
  third_party/blink/renderer/core/css/css_default_style_sheets.*. Copyright (C)
  1999 Lars Knoll, 2004-2012 Apple Inc. All rights reserved. LGPL 2 or later,
  see licences/lgpl-2.txt. Pascal version copyright (c) 2026 Andrew Christison.

  What is different here:
  - There are none for full screen, for forced colours, for the source of a
    page and for JSON.
  - What marquee says in its hidden part about itself is here too, after
    core/html/html_marquee_element.cc. }
unit blink.css_default_style_sheets;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses blink.rule_set;

type
  TUserAgentSheet = (kHTMLSheet, kQuirksSheet, kSVGSheet, kMathMLSheet, kPseudoElementSheet, kMediaControlsSheet);

{ they are read when first they are needed, and stay }
function UserAgentRules(Sheet: TUserAgentSheet): TRuleSet;

implementation

uses
  blink.heap, blink.style_rule, blink.css_parser_mode, blink.css_parser_context, blink.css_parser, blink.media_values,
  blink.media_query_evaluator;

{$I blink.css_default_style_sheets.inc}

const
  { Chromium gives these to <marquee> from its C++ code. Here they join the other rules. }
  kMarqueeText = 'marquee { display: inline-block; overflow: hidden; text-align: initial; white-space: nowrap }' +
    'marquee[direction="up"], marquee[direction="down"] { overflow: initial; overflow-y: hidden; ' +
    'white-space: initial }';

type
  { The rules made so far, one set for each style sheet. }
  TUserAgentRules = class(TGarbageCollected)
  public
    Rules: array[TUserAgentSheet] of TRuleSet;
    procedure Trace(Visitor: TVisitor); override;
  end;

var
  Loaded: TPersistent<TUserAgentRules>;

procedure TUserAgentRules.Trace(Visitor: TVisitor);
var Sheet: TUserAgentSheet;
begin
  for Sheet in TUserAgentSheet do Visitor.Trace(Rules[Sheet]);
end;

{ The sheets are stored in pieces, since a constant string cannot be of any length. }
function Joined(const Pieces: array of PAnsiChar): UnicodeString;
var
  Text: AnsiString;
  Piece: PAnsiChar;
begin
  Text := '';
  for Piece in Pieces do Text := Text + Piece;
  Result := UnicodeString(Text);
end;

function TextOf(Sheet: TUserAgentSheet): UnicodeString;
begin
  case Sheet of
    TUserAgentSheet.kHTMLSheet: Result := Joined(kHTMLSheetText) + kMarqueeText;
    TUserAgentSheet.kQuirksSheet: Result := Joined(kQuirksSheetText);
    TUserAgentSheet.kSVGSheet: Result := Joined(kSVGSheetText);
    TUserAgentSheet.kMathMLSheet: Result := Joined(kMathMLSheetText);
    TUserAgentSheet.kPseudoElementSheet: Result := Joined(kPseudoElementSheetText);
    else Result := Joined(kMediaControlsSheetText);
  end;
end;

{ The rules that the browser itself brings along. A sheet is parsed when it is first needed and then serves all pages. }
function UserAgentRules(Sheet: TUserAgentSheet): TRuleSet;
var
  Contents: TStyleSheetContents;
  Values: TMediaValues;
  Screen: TMediaQueryEvaluator;
begin
  if Loaded.Obj = nil then Loaded.Obj := TUserAgentRules.Create;
  Result := Loaded.Obj.Rules[Sheet];
  if Result <> nil then Exit;
  Contents := TStyleSheetContents.Create(TCSSParserContext.Create(kUASheetMode));
  ParseStyleSheet(TextOf(Sheet), Contents);
  Result := TRuleSet.Create;
  { None of these sheets asks for the size of the window, so any will do. }
  Values := TMediaValues.Create(TMediaValuesData.Create(0, 0));
  Screen := TMediaQueryEvaluator.Create(Values);
  try
    Result.AddRulesFromSheet(Contents, Screen);
  finally
    Screen.Free;
    Values.Free;
  end;
  Loaded.Obj.Rules[Sheet] := Result;
end;

end.
