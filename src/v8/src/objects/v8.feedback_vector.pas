{ v8.feedback_vector - the places in which bytecode remembers what it met. After Chromium 150's
  v8/src/objects/feedback-vector.*. Copyright 2012 the V8 project authors. Pascal version copyright (c) 2026
  Andrew Christison. BSD licence, see licences/v8.txt.
  What is different here: only the list of the places that a function needs is there yet. }
unit v8.feedback_vector;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}
{$excessprecision off}{$minfpconstprec 64}

interface

uses
  v8.zone;

type
  { what the bytecode at a place does, and so what there is to remember }
  TFeedbackSlotKind = (
    { the second place of the ones that need two }
    kInvalid,
    { sloppy and strict are apart }
    kStoreGlobalSloppy, kSetNamedSloppy, kSetKeyedSloppy,
    kCall, kLoadProperty, kLoadGlobalNotInsideTypeof, kLoadGlobalInsideTypeof, kLoadKeyed, kHasKeyed,
    kStoreGlobalStrict, kSetNamedStrict, kDefineNamedOwn, kDefineKeyedOwn, kSetKeyedStrict, kStoreInArrayLiteral,
    kBinaryOp, kCompareOp, kDefineKeyedOwnPropertyInLiteral, kLiteral, kForIn, kInstanceOf, kTypeOf, kCloneObject,
    kStringAddAndInternalize, kJumpLoop);

  TFeedbackVectorSpec = class(TZoneObject)
  private
    FKinds: TZoneList<TFeedbackSlotKind>;
    FClosures: TZoneList<Word>;
  public
    { the number of the first place }
    function AddSlot(Kind: TFeedbackSlotKind): LongInt;
    { closures are counted on their own }
    function AddClosure(ParameterCount: Word): LongInt;
    property Kinds: TZoneList<TFeedbackSlotKind> read FKinds;
    property Closures: TZoneList<Word> read FClosures;
  end;

const
  { of JumpLoop: how deep a loop can be }
  kMaxOsrUrgency = 6;

{ one or two places }
function FeedbackSlotSize(Kind: TFeedbackSlotKind): LongInt;

implementation

function FeedbackSlotSize(Kind: TFeedbackSlotKind): LongInt;
begin
  { a small number is enough for these. The others also need a map }
  if Kind in [TFeedbackSlotKind.kForIn, TFeedbackSlotKind.kInstanceOf, TFeedbackSlotKind.kTypeOf,
    TFeedbackSlotKind.kCompareOp, TFeedbackSlotKind.kBinaryOp, TFeedbackSlotKind.kLiteral,
    TFeedbackSlotKind.kJumpLoop] then
    Result := 1
  else
    Result := 2;
end;

function TFeedbackVectorSpec.AddSlot(Kind: TFeedbackSlotKind): LongInt;
begin
  Result := FKinds.Count;
  FKinds.Add(Kind);
  { the second place only takes up room }
  if FeedbackSlotSize(Kind) = 2 then
    FKinds.Add(TFeedbackSlotKind.kInvalid);
end;

function TFeedbackVectorSpec.AddClosure(ParameterCount: Word): LongInt;
begin
  Result := FClosures.Count;
  FClosures.Add(ParameterCount);
end;

end.
