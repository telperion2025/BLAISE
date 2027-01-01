{ live_picture - like page_picture, but the pages run their scripts, as in the browser itself. For what only scripts can
  make, such as a drawing on a <canvas>. For tools/pictures.py --scripts:
    live_picture ROOT LIST FONTS AHEM FOLDER PAGE...
  Copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE. }
program live_picture;

{$mode delphi}{$H+}

uses
  SysUtils, base.strings.string_view, blaise.platform, net.mime_util, skia.pixmap, url.gurl, url.url_util,
  blink.core_initializer, blink.fetcher, blink.heap, blink.local_frame,
  blink.page_layout, blink.web_frame_widget, loaded_page;

const
  kHost = 'page.test';
  { milliseconds }
  kRest = 2000;

{ From the folder with the pages. Ahem is there for all of them, wherever they look for it. }
function Serve(const Request: TFetchRequest; out Answer: TFetched): Boolean;
var
  Path: string;
begin
  if Request.Url.Host <> kHost then
    Exit(False);
  Path := PageRoot + UTF8Encode(DecodeUrlEscapeSequences(SV(Request.Url.Path), TDecodeUrlMode.kUtf8OrIsomorphic));
  if not FileExists(Path) and (ExtractFileName(Path) = 'Ahem.ttf') then
    Path := AhemFile;
  Answer.Status := 200;
  if not PlatformFile(Path, 100 * 1024 * 1024, Answer.Body) then
    Answer.Status := 404;
  AddHeader(Answer.Headers, 'Content-Type', GetMimeTypeFromFile(Path));
  Result := True;
end;

var
  { held from here, since a variable of a procedure does not keep anything between two tasks }
  Held: TPersistent<TWebFrameWidget>;
  IsOver: Boolean;

{ If nothing at all was to be done at that time, the loop would sleep until the next thing, which may be an hour away. }
procedure EndRest(Window: TDOMWindow);
begin
  IsOver := True;
end;

{ The page as it is once all is loaded. }
procedure Draw(const Name, FileName: string);
var
  Frame: TFrame;
  Widget: TWebFrameWidget;
  Bitmap: TSkBitmap;
  F: file;
begin
  Frame := NewPage;
  Widget := TWebFrameWidget.Create(Frame);
  Held.Obj := Widget;
  Bitmap.Allocate(PageWidth, PageHeight);
  Widget.Resize(PageWidth, PageHeight);
  Frame.Navigate(TGURL.Create(SV('http://' + kHost + '/' + Name)));
  repeat
  until not RunTask or not Frame.Window.IsInitial and Frame.Window.IsLoadDone;
  { Much on a page only happens then, and what moves needs a while to get where it is going. Chromium gets the same time,
    see tools/reference.py. }
  IsOver := False;
  Frame.Window.Post(EndRest, kRest);
  while not IsOver and RunTask do
    if Widget.NeedsPaint then
      Widget.Paint(Bitmap.Pixmap);
  Widget.Paint(Bitmap.Pixmap);
  Frame.Detach;
  Held.Obj := nil;
  Assign(F, FileName);
  Rewrite(F, 1);
  BlockWrite(F, Bitmap.Pixmap.Pixels^, PageWidth * PageHeight * 4);
  Close(F);
end;

var
  I: LongInt;
begin
  PageRoot := ParamStr(1);
  AhemFile := ParamStr(4);
  PrepareFonts(ParamStr(2), ParamStr(3));
  InitializeCore;
  OnFetch := Serve;
  { the pages come after the five that are the same for all }
  for I := 6 to ParamCount do
  begin
    WriteLn('# ', ParamStr(I));
    try
      Draw(ParamStr(I), ParamStr(5) + '/' + StringReplace(ParamStr(I), '/', '_', [rfReplaceAll]) + '.raw');
    except
      on E: Exception do
        WriteLn('failed: ', E.ClassName, ': ', E.Message);
    end;
    Flush(Output);
  end;
end.
