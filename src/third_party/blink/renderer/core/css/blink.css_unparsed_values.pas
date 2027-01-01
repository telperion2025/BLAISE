{ blink.css_unparsed_values - values that are kept as they were written, until
  it is known what var() and its like stand for. After Chromium 150's
  third_party/blink/renderer/core/css/css_variable_data.*,
  css/css_unparsed_declaration_value.*, css/css_pending_substitution_value.*,
  css/css_invalid_variable_value.* and css/css_cyclic_variable_value.*.
  Copyright 2015-2025 The Chromium Authors. Pascal version copyright (c) 2026
  Andrew Christison. BSD licence, see LICENSE.

  What is different here:
  - A value from attr() is not marked, so url() may come from an attribute
    only when that is ported. }
unit blink.css_unparsed_values;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses blink.heap, blink.css_property_names, blink.css_tokenizer, blink.css_parser_context, blink.css_value;

const
  { longer is not allowed, also after var() }
  kMaxVariableLength = 2097152;

type
  TVariableDataFeature = (kFontUnits, kRootFontUnits, kLineHeightUnits, kDashedFunctions, kReferences);
  { what is in the text }
  TVariableDataFeatures = set of TVariableDataFeature;

  TCSSVariableData = class(TGarbageCollected)
  private
    FText: UnicodeString;
    FFeatures: TVariableDataFeatures;
    FIsAnimationTainted: Boolean;
  public
    constructor Create(const Text: UnicodeString; IsAnimationTainted: Boolean; Features: TVariableDataFeatures);
      overload;
    { looks for the features, but for the references }
    constructor Create(const Text: UnicodeString; IsAnimationTainted: Boolean = False; HasReferences:
      Boolean = False);
      overload;
    { what was left open at the end is closed }
    function Serialize: UnicodeString;
    function NeedsVariableResolution: Boolean;
    property Text: UnicodeString read FText;
    property Features: TVariableDataFeatures read FFeatures;
    { came from a keyframe, and may not change an animation }
    property IsAnimationTainted: Boolean read FIsAnimationTainted;
  end;

  { of a property that the page made, or of another one with var() in it }
  TCSSUnparsedDeclarationValue = class(TCSSValue)
  private
    FData: TCSSVariableData;
    FContext: TCSSParserContext;
  protected
    function Equals_(Other: TCSSValue): Boolean; override;
  public
    { Context: for addresses in it }
    constructor Create(Data: TCSSVariableData; Context: TCSSParserContext = nil);
    procedure Trace(Visitor: TVisitor); override;
    function CssText: UnicodeString; override;
    property Data: TCSSVariableData read FData;
    property Context: TCSSParserContext read FContext;
  end;

  { of each property that Shorthand sets, until it is known what }
  TCSSPendingSubstitutionValue = class(TCSSValue)
  private
    FShorthand: TCSSPropertyID;
    FValue: TCSSUnparsedDeclarationValue;
  protected
    function Equals_(Other: TCSSValue): Boolean; override;
  public
    constructor Create(Shorthand: TCSSPropertyID; Value: TCSSUnparsedDeclarationValue);
    procedure Trace(Visitor: TVisitor); override;
    { nothing }
    function CssText: UnicodeString; override;
    property Shorthand: TCSSPropertyID read FShorthand;
    property Value: TCSSUnparsedDeclarationValue read FValue;
  end;

  { of a property whose var() leads nowhere }
  TCSSInvalidVariableValue = class(TCSSValue)
  public
    function CssText: UnicodeString; override;
  end;

  { or back to itself }
  TCSSCyclicVariableValue = class(TCSSInvalidVariableValue);

function ExtractFeatures(const Token: TCSSParserToken): TVariableDataFeatures;
{ --name( }
function IsDashedFunctionName(const Token: TCSSParserToken): Boolean;

implementation

uses blink.string_view, blink.css_unit_type;

{ A function that the page made with @function. }
function IsDashedFunctionName(const Token: TCSSParserToken): Boolean;
var Name: UnicodeString;
begin
  if Token.GetType <> kFunctionToken then Exit(False);
  Name := Token.Value.ToString;
  Result := (Length(Name) >= 3) and (Name[1] = '-') and (Name[2] = '-');
end;

{ What a value depends on: the size of the font, for example. The cascade must know it before the value is worked out,
  to find properties that depend on themselves. }
function ExtractFeatures(const Token: TCSSParserToken): TVariableDataFeatures;
begin
  Result := [];
  if Token.GetType = kDimensionToken then
    case Token.GetUnitType of
      TUnitType.kEms, TUnitType.kChs, TUnitType.kExs, TUnitType.kIcs, TUnitType.kCaps:
        Result := [TVariableDataFeature.kFontUnits];
      TUnitType.kRems, TUnitType.kRexs, TUnitType.kRchs, TUnitType.kRics, TUnitType.kRlhs, TUnitType.kRcaps:
        Result := [TVariableDataFeature.kRootFontUnits];
      TUnitType.kLhs: Result := [TVariableDataFeature.kLineHeightUnits];
    end
  else if IsDashedFunctionName(Token) then Result := [TVariableDataFeature.kDashedFunctions];
end;

{ TCSSVariableData }

{  }
constructor TCSSVariableData.Create(const Text: UnicodeString; IsAnimationTainted: Boolean;
  Features: TVariableDataFeatures);
begin
  FText := Text;
  FIsAnimationTainted := IsAnimationTainted;
  FFeatures := Features;
end;

constructor TCSSVariableData.Create(const Text: UnicodeString; IsAnimationTainted: Boolean; HasReferences: Boolean);
var Stream: TCSSParserTokenStream; Found: TVariableDataFeatures;
begin
  Found := [];
  if HasReferences then Found := [TVariableDataFeature.kReferences];
  Stream.Init(Text);
  { Used when the text did not come through the parser, which would have found this already. }
  while not Stream.AtEnd do Found := Found + ExtractFeatures(Stream.ConsumeRaw^);
  Create(Text, IsAnimationTainted, Found);
end;

{ Is there a var(), env() or the like in it? }
function TCSSVariableData.NeedsVariableResolution: Boolean;
begin
  Result := TVariableDataFeature.kReferences in FFeatures;
end;

function TCSSVariableData.Serialize: UnicodeString;
var Stream: TCSSParserTokenStream; Kind, Last: TCSSParserTokenType;
begin
  Result := FText;
  if (Result = '') or (Result[Length(Result)] <> '\') then Exit;
  { a backslash at the end is U+FFFD, but nothing in a string }
  SetLength(Result, Length(Result) - 1);
  Stream.Init(FText);
  Last := kEOFToken;
  repeat
    Kind := Stream.ConsumeRaw.GetType;
    if Kind <> kEOFToken then Last := Kind;
  until Kind = kEOFToken;
  if Last = kStringToken then Exit(Result + '"');
  Result := Result + #$FFFD;
  if Last = kUrlToken then Result := Result + ')';
end;

{ TCSSUnparsedDeclarationValue }

constructor TCSSUnparsedDeclarationValue.Create(Data: TCSSVariableData; Context: TCSSParserContext);
begin
  inherited Create;
  FData := Data;
  FContext := Context;
end;

procedure TCSSUnparsedDeclarationValue.Trace(Visitor: TVisitor);
begin
  Visitor.Trace(FData);
  Visitor.Trace(FContext);
  inherited Trace(Visitor);
end;

{ Compared as text, as nothing else is known about it. }
function TCSSUnparsedDeclarationValue.Equals_(Other: TCSSValue): Boolean;
begin
  Result := FData.Text = TCSSUnparsedDeclarationValue(Other).FData.Text;
end;

function TCSSUnparsedDeclarationValue.CssText: UnicodeString;
begin
  Result := FData.Serialize;
end;

{ TCSSPendingSubstitutionValue }

{ What each longhand gets when its shorthand has a var() in it. Shorthand is taken apart once the value is known. }
constructor TCSSPendingSubstitutionValue.Create(Shorthand: TCSSPropertyID; Value: TCSSUnparsedDeclarationValue);
begin
  inherited Create;
  FShorthand := Shorthand;
  FValue := Value;
end;

procedure TCSSPendingSubstitutionValue.Trace(Visitor: TVisitor);
begin
  Visitor.Trace(FValue);
  inherited Trace(Visitor);
end;

function TCSSPendingSubstitutionValue.Equals_(Other: TCSSValue): Boolean;
begin
  Result := FValue.Equals_(TCSSPendingSubstitutionValue(Other).FValue);
end;

{ Scripts see nothing for a single longhand then. }
function TCSSPendingSubstitutionValue.CssText: UnicodeString;
begin
  Result := '';
end;

{ TCSSInvalidVariableValue }

function TCSSInvalidVariableValue.CssText: UnicodeString;
begin
  Result := '';
end;

end.
