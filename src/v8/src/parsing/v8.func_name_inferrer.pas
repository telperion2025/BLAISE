{ v8.func_name_inferrer - finds names for functions that have none: those of what they are assigned to. After Chromium
  150's v8/src/parsing/func-name-inferrer.*. Copyright 2011 the V8 project authors. Pascal version copyright (c) 2026
  telperion2025. BSD licence, see licences/v8.txt. }
unit v8.func_name_inferrer;

{$mode delphi}{$H+}{$scopedenums on}
{$excessprecision off}{$minfpconstprec 64}

interface

uses
  icu.uchar, v8.ast, v8.ast_value_factory, v8.zone;

type
  TNameType = (kEnclosingConstructorName, kLiteralName, kVariableName);

  TInferredNamePart = record
    Name: TAstRawString;
    NameType: TNameType;
  end;

  TFuncNameInferrer = class
  private
    FFactory: TAstValueFactory;
    FNames: TZoneList<TInferredNamePart>;
    FFunctions: TZoneList<TFunctionLiteral>;
    FDepth: LongInt;
    procedure Push(Name: TAstRawString; NameType: TNameType);
    function MakeNameFromStack: TAstConsString;
  public
    constructor Create(Factory: TAstValueFactory);
    { names count until Leave, which gets what Enter returned }
    function Enter: LongInt;
    procedure Leave(Mark: LongInt);
    procedure PushEnclosingName(Name: TAstRawString);
    procedure PushLiteralName(Name: TAstRawString);
    procedure PushVariableName(Name: TAstRawString);
    procedure AddFunction(Func: TFunctionLiteral);
    { it has no name, as it is called at once and what it returns is assigned }
    procedure RemoveLastFunction;
    { async was no name, but began an arrow function }
    procedure RemoveAsyncKeywordFromEnd;
    procedure Infer;
  end;

implementation

constructor TFuncNameInferrer.Create(Factory: TAstValueFactory);
begin
  inherited Create;
  FFactory := Factory;
end;

function TFuncNameInferrer.Enter: LongInt;
begin
  Inc(FDepth);
  Result := FNames.Count;
end;

procedure TFuncNameInferrer.Leave(Mark: LongInt);
begin
  { it has less already if async was taken away }
  if FNames.Count > Mark then
    FNames.Rewind(Mark);
  Dec(FDepth);
end;

procedure TFuncNameInferrer.Push(Name: TAstRawString; NameType: TNameType);
var
  Part: TInferredNamePart;
begin
  Part.Name := Name;
  Part.NameType := NameType;
  FNames.Add(Part);
end;

procedure TFuncNameInferrer.PushEnclosingName(Name: TAstRawString);
begin
  { a function whose name begins with a large letter is probably a constructor }
  if not Name.IsEmpty and u_isupper(Ord(Name.FirstCharacter)) then
    Push(Name, TNameType.kEnclosingConstructorName);
end;

procedure TFuncNameInferrer.PushLiteralName(Name: TAstRawString);
begin
  if (FDepth > 0) and (Name <> FFactory[TAstString.kPrototypeString]) then
    Push(Name, TNameType.kLiteralName);
end;

procedure TFuncNameInferrer.PushVariableName(Name: TAstRawString);
begin
  if (FDepth > 0) and (Name <> FFactory[TAstString.kDotResultString]) then
    Push(Name, TNameType.kVariableName);
end;

procedure TFuncNameInferrer.AddFunction(Func: TFunctionLiteral);
begin
  if FDepth > 0 then
    FFunctions.Add(Func);
end;

procedure TFuncNameInferrer.RemoveLastFunction;
begin
  if (FDepth > 0) and (FFunctions.Count > 0) then
    FFunctions.Rewind(FFunctions.Count - 1);
end;

procedure TFuncNameInferrer.RemoveAsyncKeywordFromEnd;
begin
  if FDepth > 0 then
    FNames.Rewind(FNames.Count - 1);
end;

function TFuncNameInferrer.MakeNameFromStack: TAstConsString;
var
  I: LongInt;
begin
  if FNames.Count = 0 then
    Exit(FFactory.EmptyConsString);
  Result := FFactory.NewConsString;
  for I := 0 to FNames.Count - 1 do
  begin
    { of var a = b = function the name is b }
    if (I + 1 < FNames.Count) and (FNames[I].NameType = TNameType.kVariableName) and
      (FNames[I + 1].NameType = TNameType.kVariableName) then
      Continue;
    if not Result.IsEmpty then
      Result.AddString(FFactory.OneCharacterString(Ord('.')));
    Result.AddString(FNames[I].Name);
  end;
end;

procedure TFuncNameInferrer.Infer;
var
  Name: TAstConsString;
  I: LongInt;
begin
  if FFunctions.Count = 0 then
    Exit;
  Name := MakeNameFromStack;
  for I := 0 to FFunctions.Count - 1 do
    FFunctions[I].InferredName := Name;
  FFunctions.Rewind(0);
end;

end.
