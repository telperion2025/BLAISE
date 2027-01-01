{ print_ast - reads scripts and writes their syntax trees and scopes, to be compared with V8's by tools/syntax.py:
    print_ast FILE...
  FILE is a module if its name ends in .mjs. After a line with "# " and the name come the scopes, and then each function
  after a line with "--- AST ---", or else a line with "error", where it is and what it is. Copyright (c) 2026
  Andrew Christison. BSD licence, see LICENSE. }
program print_ast;

{$mode delphi}{$H+}{$scopedenums on}

uses
  SysUtils, base.strings.utf_string_conversions, blaise.platform, v8.zone, v8.ast, v8.ast_traversal_visitor,
  v8.parser, v8.prettyprinter;

{ how deep the parser may go before it gives up }
const
  kStackSize = 4 shl 20;

type
  { finds the functions, wherever they are within others }
  TFunctionPrinter = class(TAstTraversalVisitor)
  protected
    procedure VisitChildren(Node: TAstNode); override;
  end;

var
  Printer: TAstPrinter;
  StackLimit: PtrUInt;

{ the console wants UTF-8 }
procedure Write_(const S: UnicodeString);
begin
  Write(UTF16ToUTF8(S));
end;

procedure TFunctionPrinter.VisitChildren(Node: TAstNode);
begin
  { each function gets a tree of its own, as V8 prints it }
  if Node.NodeType = TNodeType.kFunctionLiteral then
  begin
    WriteLn('--- AST ---');
    Write_(Printer.PrintProgram(TFunctionLiteral(Node)));
  end;
  { there may be functions within this one }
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
  { the tests of V8 use names that begin with a percent sign }
  Info.AllowNativesSyntax := True;
  { all functions are read at once, and none is left for later }
  Info.IsEager := True;
  Info.StackLimit := StackLimit;
  Parser := TParser.Create(UTF8ToUTF16(Bytes), Info);
  Parser.ParseProgram;
  { without a tree there was an error }
  if Info.Literal = nil then
    if Info.Errors.HasStackOverflow then
      WriteLn('error 0 0 stack')
    else
    begin
      { where it begins, where it ends, and what it is }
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
  { measured from here downwards }
  StackLimit := PtrUInt(Get_Frame) - kStackSize;
  Printer := TAstPrinter.Create;
  for I := 1 to ParamCount do
    PrintFile(ParamStr(I));
  Printer.Free;
end.
