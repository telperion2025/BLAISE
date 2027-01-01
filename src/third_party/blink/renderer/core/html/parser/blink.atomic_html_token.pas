{ blink.atomic_html_token - a token as the tree builder takes it: its names are
  looked up, and no attribute is there twice. Ported from core/html/parser/
  atomic_html_token.h, .cc of Blink, Chromium 150.0.7871.323. Copyright (C) 2013
  Google, Inc.; Pascal version copyright (c) 2026 Andrew Christison. BSD licence,
  see licences/blink-apple.txt. }
unit blink.atomic_html_token;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses blink.vector, blink.atomic_string, blink.qualified_name, blink.attribute, blink.html_tokenizer;

type
  THTMLTokenName = record
    Tag: THTMLTag;
    LocalName: TAtomicString;
    constructor Create(ATag: THTMLTag);
    constructor FromLocalName(const Name: TAtomicString);
    class operator Equal(const A, B: THTMLTokenName): Boolean; inline;
  end;

  TAtomicHTMLToken = record
  public
    TokenType: THTMLTokenType;
    TokenName: THTMLTokenName;
    { the text, the comment, or what is in the processing instruction }
    Data: UnicodeString;
    ProcessingInstructionTarget: UnicodeString;
    PublicIdentifier, SystemIdentifier: UnicodeString;
    ForceQuirks: Boolean;
    SelfClosing, HasDuplicateAttribute, HasEntity: Boolean;
    Attributes: TAttributes;
    { Copies a token from the tokenizer, which uses its own again for the next one. No constructor, as the result of one
      would be copied once more. }
    procedure ReadFrom(Token: THTMLToken);
    constructor Create(AType: THTMLTokenType; Tag: THTMLTag); overload;
    constructor Create(AType: THTMLTokenType; const AName: THTMLTokenName); overload;
    function Name: TAtomicString; inline;
    function HTMLTag: THTMLTag; inline;
    function IsValidHTMLTag: Boolean; inline;
    { nil if there is none }
    function GetAttributeItem(const AttributeName: TQualifiedName): PAttribute;
  private
    procedure Start(AType: THTMLTokenType);
    procedure InitializeAttributes(Token: THTMLToken);
  end;
  PAtomicHTMLToken = ^TAtomicHTMLToken;

implementation

uses blink.hash_map;

constructor THTMLTokenName.Create(ATag: THTMLTag);
begin
  Tag := ATag;
  if ATag <> kUnknownTag then LocalName := HTMLTags[ATag].LocalName else LocalName := NullAtom;
end;

{ Also finds out whether it is one of HTML's own names, so that comparing them later is comparing numbers. }
constructor THTMLTokenName.FromLocalName(const Name: TAtomicString);
begin
  Tag := LookupHTMLTag(Name);
  LocalName := Name;
end;

class operator THTMLTokenName.Equal(const A, B: THTMLTokenName): Boolean;
begin
  Result := A.LocalName = B.LocalName;
end;

procedure TAtomicHTMLToken.Start(AType: THTMLTokenType);
begin
  TokenType := AType;
  TokenName.Tag := kUnknownTag;
  TokenName.LocalName := NullAtom;
  Data := '';
  ProcessingInstructionTarget := '';
  PublicIdentifier := '';
  SystemIdentifier := '';
  ForceQuirks := False;
  SelfClosing := False;
  HasDuplicateAttribute := False;
  HasEntity := False;
  Attributes.Clear;
end;

constructor TAtomicHTMLToken.Create(AType: THTMLTokenType; Tag: THTMLTag);
begin
  Start(AType);
  TokenName := THTMLTokenName.Create(Tag);
end;

constructor TAtomicHTMLToken.Create(AType: THTMLTokenType; const AName: THTMLTokenName);
begin
  Start(AType);
  TokenName := AName;
end;

procedure TAtomicHTMLToken.ReadFrom(Token: THTMLToken);
begin
  Start(Token.TokenType);
  HasEntity := Token.HasEntity;
  case Token.TokenType of
    kDOCTYPE:
      begin
        TokenName.LocalName := Token.Data^.AsAtomicString;
        TokenName.Tag := LookupHTMLTag(TokenName.LocalName);
        ForceQuirks := Token.ForceQuirks;
        PublicIdentifier := Token.PublicIdentifier;
        SystemIdentifier := Token.SystemIdentifier;
      end;
    kStartTag, kEndTag:
      begin
        TokenName.LocalName := Token.Data^.AsAtomicString;
        TokenName.Tag := LookupHTMLTag(TokenName.LocalName);
        SelfClosing := Token.SelfClosing;
        if Token.AttributeCount > 0 then InitializeAttributes(Token);
      end;
    kCharacter, kComment: Data := Token.Data^.AsString;
    kProcessingInstruction:
      begin
        Data := Token.Data^.AsString;
        ProcessingInstructionTarget := Token.ProcessingInstructionTarget^.AsString;
      end;
    kUninitialized, kEndOfFile: ;
  end;
end;

{ Of two attributes with the same name the first one counts. }
procedure TAtomicHTMLToken.InitializeAttributes(Token: THTMLToken);
const
  { from so many on a hash finds doubles sooner than a look at each }
  kMinimumNumAttributesToDedupWithHash = 10;
var Added: THashSet<TAtomicString>; I, J: LongInt; AttributeName: TAtomicString; Double: Boolean;
begin
  Attributes.Reserve(Token.AttributeCount);
  for I := 0 to Token.AttributeCount - 1 do
  begin
    if Token.Attributes[I]^.Name.IsEmpty then Continue;
    AttributeName := Token.Attributes[I]^.Name.AsAtomicString;
    if Token.AttributeCount >= kMinimumNumAttributesToDedupWithHash then Double := not Added.Insert(AttributeName)
    else
    begin
      Double := False;
      for J := 0 to Attributes.Size - 1 do
        if Attributes.Peek(J)^.LocalName = AttributeName then Double := True;
    end;
    if Double then HasDuplicateAttribute := True
    else Attributes.PushBack(TAttribute.Create(TQualifiedName.Create(AttributeName),
      Token.Attributes[I]^.Value.AsAtomicString));
  end;
end;

function TAtomicHTMLToken.Name: TAtomicString;
begin
  Result := TokenName.LocalName;
end;

function TAtomicHTMLToken.HTMLTag: THTMLTag;
begin
  Result := TokenName.Tag;
end;

function TAtomicHTMLToken.IsValidHTMLTag: Boolean;
begin
  Result := TokenName.Tag <> kUnknownTag;
end;

function TAtomicHTMLToken.GetAttributeItem(const AttributeName: TQualifiedName): PAttribute;
begin
  Result := FindAttribute(Attributes, AttributeName);
end;

end.
