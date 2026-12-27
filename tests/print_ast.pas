{ print_ast - reads scripts and writes their syntax trees and scopes, to be compared with V8's by tools/syntax.py:
    print_ast FILE...
  FILE is a module if its name ends in .mjs. After a line with "# " and the name come the scopes, and then each function
  after a line with "--- AST ---", or else a line with "error", where it is and what it is. Copyright (c) 2026
  telperion2025. BSD licence, see LICENSE. }
program print_ast;

{$mode delphi}{$H+}{$scopedenums on}

uses
  SysUtils, base.strings.utf_string_conversions, blaise.platform, v8.zone, v8.ast, v8.ast_traversal_visitor,
  v8.parser, v8.prettyprinter;

const
  kStackSize = 4 shl 20;

type
  TFunctionPrinter = class(TAstTraversalVisitor)
  protected
    procedure VisitChildren(Node: TAstNode); override;
  end;

var
  Printer: TAstPrinter;
  StackLimit: PtrUInt;

procedure Write_(const S: UnicodeString);
begin
  Write(UTF16ToUTF8(S));
end;

procedure TFunctionPrinter.VisitChildren(Node: TAstNode);
begin
  if Node.NodeType = TNodeType.kFunctionLiteral then
  begin
    WriteLn('--- AST ---');
    Write_(Printer.PrintProgram(TFunctionLiteral(Node)));
  end;
  inherited VisitChildren(Node);
end;

procedure PrintFile(const Name: string);
var
  Bytes: RawByteString;
  Info: TParseInfo;
  Parser: TParser;
  Functions: TFunctionPrinter;
begin
  WriteLn('# ', Name);
  if not PlatformFile(Name, 64 shl 20, Bytes) then
  begin
    WriteLn('missing');
    Exit;
  end;
  Info := TParseInfo.Create;
  Info.IsModule := ExtractFileExt(Name) = '.mjs';
  Info.AllowNativesSyntax := True;
  Info.IsEager := True;
  Info.StackLimit := StackLimit;
  Parser := TParser.Create(UTF8ToUTF16(Bytes), Info);
  Parser.ParseProgram;
  if Info.Literal = nil then
    if Info.Errors.HasStackOverflow then
      WriteLn('error 0 0 stack')
    else
    begin
      Write('error ', Info.Errors.Start, ' ', Info.Errors.Stop, ' ');
      Write_(Info.Errors.Text);
      WriteLn;
    end
  else
  begin
    Write_(Printer.PrintScope(Info.Literal.Scope));
    Functions := TFunctionPrinter.Create(StackLimit);
    Functions.Visit(Info.Literal);
    Functions.Free;
  end;
  Parser.Free;
  Info.Free;
end;

var
  I: LongInt;
begin
  StackLimit := PtrUInt(Get_Frame) - kStackSize;
  Printer := TAstPrinter.Create;
  for I := 1 to ParamCount do
    PrintFile(ParamStr(I));
  Printer.Free;
end.
