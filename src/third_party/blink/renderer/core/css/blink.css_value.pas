{ blink.css_value - what stands behind the colon of a declaration: words, strings
  and lists of them. After Chromium 150's third_party/blink/renderer/core/css/
  css_value.h, .cc, css_identifier_value.h, .cc, css_custom_ident_value.h, .cc,
  css_string_value.h, .cc, css_value_list.h, .cc, css_value_pair.h, .cc,
  css_function_value.h, .cc, css_inherited_value.h, css_initial_value.h,
  css_unset_value.h, css_revert_value.h, css_revert_layer_value.h and
  css_value_pool.h.
  (C) 1999-2003 Lars Knoll, (C) 2004-2012 Apple Inc., Copyright (c) 2011, 2012,
  2015 Google Inc. Pascal version copyright (c) 2026 Andrew Christison. LGPL 2 or
  later, see licences/lgpl-2.txt.

  What is different here:
  - Each kind of value overrides CssText and SameAs, where the original looks
    the kind up in a list of all. Use "is" to ask what a value is.
  - The names of a style sheet do not know the shadow tree they are from.
  - inherit, initial and the like are one class, TCSSWideKeywordValue.
  - A value never changes once it is in a list or a declaration. }
unit blink.css_value;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses blink.heap, blink.atomic_string, blink.css_value_keywords, blink.css_property_names, blink.length;

type
  TCSSValue = class;

  { makes one value of another. See TCSSValue.Mapped }
  TCSSValueMap = class
  public
    { Value may be nil, and then so is what it becomes }
    function Map(Value: TCSSValue): TCSSValue; virtual; abstract;
  end;

  TCSSValue = class(TGarbageCollected)
  protected
    { Other is of the same class }
    function Equals_(Other: TCSSValue): Boolean; virtual; abstract;
    { for Mapped: all of Source, which is of the same class, that the parts do not hold }
    procedure TakeFrom(Source: TCSSValue; Map: TCSSValueMap); virtual;
  public
    { the same with each of its parts put through Map. Self if it has none, or none changes }
    function Mapped(Map: TCSSValueMap): TCSSValue; virtual;
    { as it is written in a style sheet }
    function CssText: UnicodeString; virtual; abstract;
    { nil is equal to nil only }
    class function Same(A, B: TCSSValue): Boolean; static;
    function SameAs(Other: TCSSValue): Boolean;
    function HasRandomFunctions: Boolean; virtual;
    function MayContainUrl: Boolean; virtual;
  end;

  TCSSValues = array of TCSSValue;

  { a word that CSS knows }
  TCSSIdentifierValue = class(TCSSValue)
  private
    FValueID: TCSSValueID;
    FWasQuirky: Boolean;
  protected
    function Equals_(Other: TCSSValue): Boolean; override;
  public
    { the same object for the same word, unless it is quirky }
    class function Create(ValueID: TCSSValueID): TCSSIdentifierValue; overload; static;
    class function Create(const Length: TLength): TCSSIdentifierValue; overload; static;
    constructor CreateNew(ValueID: TCSSValueID; WasQuirky: Boolean = False);
    function CssText: UnicodeString; override;
    property ValueID: TCSSValueID read FValueID;
    { a colour that only quirks mode takes }
    property WasQuirky: Boolean read FWasQuirky;
  end;

  { a word of the author's, such as the name of an animation; or that of a property }
  TCSSCustomIdentValue = class(TCSSValue)
  private
    FValue: TAtomicString;
    FPropertyID: TCSSPropertyID;
  protected
    function Equals_(Other: TCSSValue): Boolean; override;
  public
    constructor Create(const Value: TAtomicString); overload;
    constructor Create(PropertyID: TCSSPropertyID); overload;
    function CssText: UnicodeString; override;
    function IsKnownPropertyID: Boolean;
    property Value: TAtomicString read FValue;
    property PropertyID: TCSSPropertyID read FPropertyID;
  end;

  TCSSStringValue = class(TCSSValue)
  private
    FValue: UnicodeString;
  protected
    function Equals_(Other: TCSSValue): Boolean; override;
  public
    constructor Create(const Value: UnicodeString);
    function CssText: UnicodeString; override;
    property Value: UnicodeString read FValue;
  end;

  TCSSWideKeyword = (kInherit, kInitial, kUnset, kRevert, kRevertLayer, kRevertRule);

  TCSSWideKeywordValue = class(TCSSValue)
  private
    FKeyword: TCSSWideKeyword;
  protected
    function Equals_(Other: TCSSValue): Boolean; override;
  public
    constructor CreateNew(Keyword: TCSSWideKeyword);
    { one object for each }
    class function Create(Keyword: TCSSWideKeyword): TCSSWideKeywordValue; static;
    function CssText: UnicodeString; override;
    property Keyword: TCSSWideKeyword read FKeyword;
  end;

  TCSSValueListSeparator = (kSpace, kComma, kSlash);

  TCSSValueList = class(TCSSValue)
  private
    FValues: TCSSValues;
    FCount: SizeInt;
    FSeparator: TCSSValueListSeparator;
    function GetItem(Index: SizeInt): TCSSValue; inline;
  protected
    function Equals_(Other: TCSSValue): Boolean; override;
  public
    function Mapped(Map: TCSSValueMap): TCSSValue; override;
    constructor Create(Separator: TCSSValueListSeparator);
    class function CreateSpaceSeparated: TCSSValueList; static;
    class function CreateCommaSeparated: TCSSValueList; static;
    class function CreateSlashSeparated: TCSSValueList; static;
    { of those that are not nil }
    class function SpaceSeparatedOf(const Values: array of TCSSValue): TCSSValueList; static;
    procedure Trace(Visitor: TVisitor); override;
    procedure Append(Value: TCSSValue);
    { was there one? }
    function RemoveAll(Value: TCSSValue): Boolean;
    function HasValue(Value: TCSSValue): Boolean;
    function Copy: TCSSValueList;
    function CssText: UnicodeString; override;
    function HasRandomFunctions: Boolean; override;
    function MayContainUrl: Boolean; override;
    property Count: SizeInt read FCount;
    property Items[Index: SizeInt]: TCSSValue read GetItem; default;
    property Separator: TCSSValueListSeparator read FSeparator;
  end;

  { such as blur(2px): the name and what is between the parentheses }
  TCSSFunctionValue = class(TCSSValueList)
  private
    FFunctionType: TCSSValueID;
  protected
    procedure TakeFrom(Source: TCSSValue; Map: TCSSValueMap); override;
    function Equals_(Other: TCSSValue): Boolean; override;
  public
    constructor Create(FunctionType: TCSSValueID; Separator: TCSSValueListSeparator = TCSSValueListSeparator.kComma);
    function CssText: UnicodeString; override;
    property FunctionType: TCSSValueID read FFunctionType;
  end;

  { a value that is made of others, of which some may be nil. Where a class adds more, it extends Equals_ }
  TCSSCompoundValue = class(TCSSValue)
  private
    FParts: TCSSValues;
  protected
    function Equals_(Other: TCSSValue): Boolean; override;
    function GetPart(Index: LongInt): TCSSValue; inline;
    procedure SetPart(Index: LongInt; Value: TCSSValue); inline;
    constructor CreateOf(const Parts: array of TCSSValue);
  public
    function Mapped(Map: TCSSValueMap): TCSSValue; override;
    procedure Trace(Visitor: TVisitor); override;
    function HasRandomFunctions: Boolean; override;
  end;

  TIdenticalValuesPolicy = (kDropIdenticalValues, kKeepIdenticalValues);

  { two, of which one is written if they are the same and may be dropped }
  TCSSValuePair = class(TCSSValue)
  private
    FFirst, FSecond: TCSSValue;
    FPolicy: TIdenticalValuesPolicy;
  protected
    function Equals_(Other: TCSSValue): Boolean; override;
  public
    function Mapped(Map: TCSSValueMap): TCSSValue; override;
    constructor Create(First, Second: TCSSValue; Policy: TIdenticalValuesPolicy);
    procedure Trace(Visitor: TVisitor); override;
    function CssText: UnicodeString; override;
    function HasRandomFunctions: Boolean; override;
    property First: TCSSValue read FFirst;
    property Second: TCSSValue read FSecond;
    property Policy: TIdenticalValuesPolicy read FPolicy;
  end;

implementation

uses blink.css_markup;

{ TCSSValue }

{ Are two values equal? Each class compares only its own fields in Equals_. }
class function TCSSValue.Same(A, B: TCSSValue): Boolean;
begin
  if (A = nil) or (B = nil) then Result := A = B
  else Result := (A = B) or (A.ClassType = B.ClassType) and A.Equals_(B);
end;

function TCSSValue.SameAs(Other: TCSSValue): Boolean;
begin
  Result := Same(Self, Other);
end;

function TCSSValue.HasRandomFunctions: Boolean;
begin
  Result := False;
end;

function TCSSValue.MayContainUrl: Boolean;
begin
  Result := False;
end;

{ Copies what a class has besides its parts. For Mapped. }
procedure TCSSValue.TakeFrom(Source: TCSSValue; Map: TCSSValueMap);
begin
end;

{ The same value with something changed deep within it, by Map. If nothing was changed it is the same object. }
function TCSSValue.Mapped(Map: TCSSValueMap): TCSSValue;
begin
  Result := Self;
end;

{ TCSSIdentifierValue }

var
  Identifiers: array[TCSSValueID] of TPersistent<TCSSIdentifierValue>;
  WideKeywords: array[TCSSWideKeyword] of TPersistent<TCSSWideKeywordValue>;

{ There is one object for each word, which is made when it is needed for the first time. }
class function TCSSIdentifierValue.Create(ValueID: TCSSValueID): TCSSIdentifierValue;
begin
  Result := Identifiers[ValueID].Obj;
  if Result <> nil then Exit;
  Result := TCSSIdentifierValue.CreateNew(ValueID);
  Identifiers[ValueID].Obj := Result;
end;

class function TCSSIdentifierValue.Create(const Length: TLength): TCSSIdentifierValue;
begin
  case Length.LengthType of
    TLengthType.kAuto: Result := Create(TCSSValueID.kAuto);
    TLengthType.kMinContent: Result := Create(TCSSValueID.kMinContent);
    TLengthType.kMaxContent: Result := Create(TCSSValueID.kMaxContent);
    TLengthType.kStretch: Result := Create(TCSSValueID.kStretch);
    TLengthType.kFitContent: Result := Create(TCSSValueID.kFitContent);
    TLengthType.kContent: Result := Create(TCSSValueID.kContent);
    else
    begin
      Assert(False, 'there is no word for this length');
      Result := nil;
    end;
  end;
end;

constructor TCSSIdentifierValue.CreateNew(ValueID: TCSSValueID; WasQuirky: Boolean);
begin
  inherited Create;
  FValueID := ValueID;
  FWasQuirky := WasQuirky;
end;

function TCSSIdentifierValue.Equals_(Other: TCSSValue): Boolean;
begin
  Result := FValueID = TCSSIdentifierValue(Other).FValueID;
end;

function TCSSIdentifierValue.CssText: UnicodeString;
begin
  Result := GetCSSValueName(FValueID);
end;

{ TCSSCustomIdentValue }

{ A name that the page made up, or that of a property. }
constructor TCSSCustomIdentValue.Create(const Value: TAtomicString);
begin
  inherited Create;
  FValue := Value;
  FPropertyID := TCSSPropertyID.kInvalid;
end;

constructor TCSSCustomIdentValue.Create(PropertyID: TCSSPropertyID);
begin
  inherited Create;
  FPropertyID := PropertyID;
end;

function TCSSCustomIdentValue.IsKnownPropertyID: Boolean;
begin
  Result := FPropertyID <> TCSSPropertyID.kInvalid;
end;

function TCSSCustomIdentValue.Equals_(Other: TCSSValue): Boolean;
begin
  Result := (FPropertyID = TCSSCustomIdentValue(Other).FPropertyID) and (FValue = TCSSCustomIdentValue(Other).FValue);
end;

function TCSSCustomIdentValue.CssText: UnicodeString;
begin
  if IsKnownPropertyID then Result := GetCSSPropertyName(FPropertyID) else Result := SerializeIdentifier(FValue);
end;

{ TCSSStringValue }

constructor TCSSStringValue.Create(const Value: UnicodeString);
begin
  inherited Create;
  FValue := Value;
end;

function TCSSStringValue.Equals_(Other: TCSSValue): Boolean;
begin
  Result := FValue = TCSSStringValue(Other).FValue;
end;

function TCSSStringValue.CssText: UnicodeString;
begin
  Result := SerializeString(FValue);
end;

{ TCSSWideKeywordValue }

class function TCSSWideKeywordValue.Create(Keyword: TCSSWideKeyword): TCSSWideKeywordValue;
begin
  Result := WideKeywords[Keyword].Obj;
  if Result <> nil then Exit;
  Result := TCSSWideKeywordValue.CreateNew(Keyword);
  WideKeywords[Keyword].Obj := Result;
end;

constructor TCSSWideKeywordValue.CreateNew(Keyword: TCSSWideKeyword);
begin
  inherited Create;
  FKeyword := Keyword;
end;

function TCSSWideKeywordValue.Equals_(Other: TCSSValue): Boolean;
begin
  Result := FKeyword = TCSSWideKeywordValue(Other).FKeyword;
end;

function TCSSWideKeywordValue.CssText: UnicodeString;
const
  Names: array[TCSSWideKeyword] of UnicodeString = ('inherit', 'initial', 'unset', 'revert', 'revert-layer',
    'revert-rule');
begin
  Result := Names[FKeyword];
end;

{ TCSSValueList }

constructor TCSSValueList.Create(Separator: TCSSValueListSeparator);
begin
  inherited Create;
  FSeparator := Separator;
end;

class function TCSSValueList.CreateSpaceSeparated: TCSSValueList;
begin
  Result := TCSSValueList.Create(TCSSValueListSeparator.kSpace);
end;

class function TCSSValueList.CreateCommaSeparated: TCSSValueList;
begin
  Result := TCSSValueList.Create(TCSSValueListSeparator.kComma);
end;

class function TCSSValueList.CreateSlashSeparated: TCSSValueList;
begin
  Result := TCSSValueList.Create(TCSSValueListSeparator.kSlash);
end;

{ Those that are nil are left out. }
class function TCSSValueList.SpaceSeparatedOf(const Values: array of TCSSValue): TCSSValueList;
var Value: TCSSValue;
begin
  Result := TCSSValueList.Create(TCSSValueListSeparator.kSpace);
  for Value in Values do
    if Value <> nil then Result.Append(Value);
end;

procedure TCSSValueList.Trace(Visitor: TVisitor);
var I: SizeInt;
begin
  inherited Trace(Visitor);
  for I := 0 to FCount - 1 do Visitor.Trace(FValues[I]);
end;

function TCSSValueList.GetItem(Index: SizeInt): TCSSValue;
begin
  Assert((Index >= 0) and (Index < FCount));
  Result := FValues[Index];
end;

{ The array grows by more than one place, so that long lists do not take long. }
procedure TCSSValueList.Append(Value: TCSSValue);
begin
  if FCount = Length(FValues) then SetLength(FValues, FCount + FCount div 2 + 2);
  FValues[FCount] := Value;
  Inc(FCount);
end;

{ Keeps all the others in their order. True if any was removed. }
function TCSSValueList.RemoveAll(Value: TCSSValue): Boolean;
var I, Kept: SizeInt;
begin
  Kept := 0;
  for I := 0 to FCount - 1 do
    if not Same(FValues[I], Value) then
    begin
      FValues[Kept] := FValues[I];
      Inc(Kept);
    end;
  Result := Kept < FCount;
  FCount := Kept;
end;

function TCSSValueList.HasValue(Value: TCSSValue): Boolean;
var I: SizeInt;
begin
  for I := 0 to FCount - 1 do
    if Same(FValues[I], Value) then Exit(True);
  Result := False;
end;

{ It is made in the class of this object, as there are other lists that come from this one. }
function TCSSValueList.Mapped(Map: TCSSValueMap): TCSSValue;
type TListClass = class of TCSSValueList;
var
  List: TCSSValueList;
  I: SizeInt;
begin
  List := TListClass(ClassType).Create(FSeparator);
  SetLength(List.FValues, FCount);
  List.FCount := FCount;
  for I := 0 to FCount - 1 do List.FValues[I] := Map.Map(FValues[I]);
  List.TakeFrom(Self, Map);
  if List.Equals_(Self) then Result := Self else Result := List;
end;

function TCSSValueList.Copy: TCSSValueList;
begin
  Result := TCSSValueList.Create(FSeparator);
  Result.FValues := System.Copy(FValues, 0, FCount);
  Result.FCount := FCount;
end;

function TCSSValueList.Equals_(Other: TCSSValue): Boolean;
var
  List: TCSSValueList;
  I: SizeInt;
begin
  List := TCSSValueList(Other);
  if (FSeparator <> List.FSeparator) or (FCount <> List.FCount) then Exit(False);
  for I := 0 to FCount - 1 do
    if not Same(FValues[I], List.FValues[I]) then Exit(False);
  Result := True;
end;

function TCSSValueList.CssText: UnicodeString;
const Separators: array[TCSSValueListSeparator] of UnicodeString = (#32, ', ', ' / ');
var I: SizeInt;
begin
  Result := '';
  for I := 0 to FCount - 1 do
  begin
    if Result <> '' then Result := Result + Separators[FSeparator];
    Result := Result + FValues[I].CssText;
  end;
end;

function TCSSValueList.HasRandomFunctions: Boolean;
var I: SizeInt;
begin
  for I := 0 to FCount - 1 do
    if FValues[I].HasRandomFunctions then Exit(True);
  Result := False;
end;

function TCSSValueList.MayContainUrl: Boolean;
var I: SizeInt;
begin
  for I := 0 to FCount - 1 do
    if FValues[I].MayContainUrl then Exit(True);
  Result := False;
end;

{ TCSSFunctionValue }

constructor TCSSFunctionValue.Create(FunctionType: TCSSValueID; Separator: TCSSValueListSeparator);
begin
  inherited Create(Separator);
  FFunctionType := FunctionType;
end;

procedure TCSSFunctionValue.TakeFrom(Source: TCSSValue; Map: TCSSValueMap);
begin
  inherited TakeFrom(Source, Map);
  FFunctionType := TCSSFunctionValue(Source).FFunctionType;
end;

function TCSSFunctionValue.Equals_(Other: TCSSValue): Boolean;
begin
  Result := (FFunctionType = TCSSFunctionValue(Other).FFunctionType) and inherited Equals_(Other);
end;

function TCSSFunctionValue.CssText: UnicodeString;
begin
  Result := GetCSSValueName(FFunctionType) + '(' + inherited CssText + ')';
end;

{ TCSSCompoundValue }

{ Values with a fixed number of parts, any of which may be nil. }
constructor TCSSCompoundValue.CreateOf(const Parts: array of TCSSValue);
var I: SizeInt;
begin
  inherited Create;
  SetLength(FParts, Length(Parts));
  for I := 0 to High(Parts) do FParts[I] := Parts[I];
end;

function TCSSCompoundValue.Mapped(Map: TCSSValueMap): TCSSValue;
type TCompoundClass = class of TCSSCompoundValue;
var
  Parts: TCSSValues;
  I: SizeInt;
begin
  Parts := nil;
  SetLength(Parts, Length(FParts));
  for I := 0 to High(Parts) do Parts[I] := Map.Map(FParts[I]);
  Result := TCompoundClass(ClassType).CreateOf(Parts);
  Result.TakeFrom(Self, Map);
  if Result.Equals_(Self) then Result := Self;
end;

function TCSSCompoundValue.GetPart(Index: LongInt): TCSSValue;
begin
  Result := FParts[Index];
end;

procedure TCSSCompoundValue.SetPart(Index: LongInt; Value: TCSSValue);
begin
  FParts[Index] := Value;
end;

function TCSSCompoundValue.Equals_(Other: TCSSValue): Boolean;
var I: SizeInt; Others: TCSSValues;
begin
  Others := TCSSCompoundValue(Other).FParts;
  if Length(FParts) <> Length(Others) then Exit(False);
  for I := 0 to High(FParts) do
    if not Same(FParts[I], Others[I]) then Exit(False);
  Result := True;
end;

{ All parts are kept as long as this is. }
procedure TCSSCompoundValue.Trace(Visitor: TVisitor);
var Part: TCSSValue;
begin
  for Part in FParts do Visitor.Trace(Part);
end;

function TCSSCompoundValue.HasRandomFunctions: Boolean;
var Part: TCSSValue;
begin
  for Part in FParts do
    if (Part <> nil) and Part.HasRandomFunctions then Exit(True);
  Result := False;
end;

{ TCSSValuePair }

constructor TCSSValuePair.Create(First, Second: TCSSValue; Policy: TIdenticalValuesPolicy);
begin
  inherited Create;
  Assert((First <> nil) and (Second <> nil));
  FFirst := First;
  FSecond := Second;
  FPolicy := Policy;
end;

procedure TCSSValuePair.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(FFirst);
  Visitor.Trace(FSecond);
end;

function TCSSValuePair.Mapped(Map: TCSSValueMap): TCSSValue;
var A, B: TCSSValue;
begin
  A := Map.Map(FFirst);
  B := Map.Map(FSecond);
  if (A = FFirst) and (B = FSecond) then Result := Self else Result := TCSSValuePair.Create(A, B, FPolicy);
end;

function TCSSValuePair.Equals_(Other: TCSSValue): Boolean;
begin
  Result := Same(FFirst, TCSSValuePair(Other).FFirst) and Same(FSecond, TCSSValuePair(Other).FSecond) and
    (FPolicy = TCSSValuePair(Other).FPolicy);
end;

{ Two that are the same are written once, unless Policy says that both matter. }
function TCSSValuePair.CssText: UnicodeString;
var Text: UnicodeString;
begin
  Result := FFirst.CssText;
  Text := FSecond.CssText;
  if (FPolicy = TIdenticalValuesPolicy.kKeepIdenticalValues) or (Result <> Text) then Result := Result + #32 + Text;
end;

function TCSSValuePair.HasRandomFunctions: Boolean;
begin
  Result := FFirst.HasRandomFunctions or FSecond.HasRandomFunctions;
end;

end.
