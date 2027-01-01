{ page_picture - draws pages, to be compared with Chromium by tools/pictures.py:
    page_picture ROOT LIST FONTS AHEM FOLDER PAGE...
  The first four are as for page_boxes. FOLDER/PAGE.raw gets the picture, 4 bytes for each pixel: blue, green, red and
  alpha. BLAISE_TIMES=N draws each page N times and writes how long that took, in microseconds: the fastest list of what
  is to be drawn, and the fastest drawing. Nothing is kept from one picture to the next. Copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE. }
program page_picture;

{$mode delphi}{$H+}

uses
  Math, SysUtils, blaise.platform, skia.pixmap, blink.css_animations, blink.fragment_painter, blink.layer_drawing,
    blink.paint_artifact,
  loaded_page;

type
  TPage = class(TLoadedPage)
  public
    procedure Draw(const FileName: string);
  end;

procedure TPage.Draw(const FileName: string);
var
  Artifact: TPaintArtifact;
  Bitmap: TSkBitmap;
  F: file;
  I, Times: LongInt;
  Began, Listed, Prepared, Drawn, BestList, BestDrawing: Int64;
begin
  Times := StrToIntDef(GetEnvironmentVariable('BLAISE_TIMES'), 0);
  BestList := High(Int64);
  BestDrawing := High(Int64);
  for I := 1 to Max(Times, 1) do
  begin
    Began := PlatformMicros;
    { a list of what is to be drawn, and then the drawing }
    Artifact := TPaintArtifact.Create;
    try
      PaintPage(FView.Obj, FResult.Obj.Box, FEngine.Obj.Images, Artifact, True);
      Listed := PlatformMicros;
      { a browser has these all the time, so that they are fresh from the system is not counted }
      Bitmap.Allocate(PageWidth, PageHeight);
      Bitmap.Pixmap.Erase(0);
      Prepared := PlatformMicros;
      DrawArtifact(Artifact, Bitmap.Pixmap);
      Drawn := PlatformMicros;
    finally
      Artifact.Free;
    end;
    BestList := Min(BestList, Listed - Began);
    BestDrawing := Min(BestDrawing, Drawn - Prepared);
  end;
  if Times > 0 then WriteLn(ExtractFileName(FileName), ' list ', BestList, ' drawing ', BestDrawing);
  Assign(F, FileName);
  Rewrite(F, 1);
  { the pixels as they are, line after line }
  BlockWrite(F, Bitmap.Pixmap.Pixels^, PageWidth * PageHeight * 4);
  Close(F);
end;

var
  Page: TPage;
  I: LongInt;
begin
  { a page without scripts stands still, but a picture in it is at the first moment of what moves in it }
  RegisterCSSAnimations;
  PageRoot := ParamStr(1);
  AhemFile := ParamStr(4);
  PrepareFonts(ParamStr(2), ParamStr(3));
  { the pages come after the five that are the same for all }
  for I := 6 to ParamCount do
  begin
    WriteLn('# ', ParamStr(I));
    try
      Page := TPage.Create(ParamStr(I));
      try
        { folders become a part of the name }
        Page.Draw(ParamStr(5) + '/' + StringReplace(ParamStr(I), '/', '_', [rfReplaceAll]) + '.raw');
      finally
        Page.Free;
      end;
    except
      on E: Exception do
      begin
        WriteLn('failed: ', E.ClassName, ': ', E.Message);
        if GetEnvironmentVariable('BLAISE_TRACE') <> '' then
          DumpExceptionBackTrace(Output);
      end;
    end;
    { so that it can be seen how far it has come }
    Flush(Output);
  end;
end.
