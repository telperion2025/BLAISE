{ page_picture - draws pages, to be compared with Chromium by tools/pictures.py:
    page_picture ROOT LIST FONTS AHEM FOLDER PAGE...
  The first four are as for page_boxes. FOLDER/PAGE.raw gets the picture, 4 bytes for each pixel: blue, green, red and
  alpha. Copyright (c) 2026 telperion2025. BSD licence, see LICENSE. }
program page_picture;

{$mode delphi}{$H+}

uses
  SysUtils, blaise.platform, skia.pixmap, cc.paint_op_buffer, blink.fragment_painter, blink.paint_artifact,
  loaded_page;

type
  TPage = class(TLoadedPage)
  public
    procedure Draw(const FileName: string);
  end;

procedure TPage.Draw(const FileName: string);
var
  Artifact: TPaintArtifact;
  List: TDisplayItemList;
  Bitmap: TSkBitmap;
  F: file;
begin
  Artifact := TPaintArtifact.Create;
  List := nil;
  try
    PaintPage(FView.Obj, FResult.Obj.Box, FEngine.Obj.Images, Artifact);
    List := Artifact.ToDisplayList(Artifact.Trees.Root);
    Bitmap.Allocate(PageWidth, PageHeight);
    RasterInTiles(List, Bitmap.Pixmap);
  finally
    List.Free;
    Artifact.Free;
  end;
  Assign(F, FileName);
  Rewrite(F, 1);
  BlockWrite(F, Bitmap.Pixmap.Pixels^, PageWidth * PageHeight * 4);
  Close(F);
end;

var
  Page: TPage;
  I: LongInt;
begin
  PageRoot := ParamStr(1);
  AhemFile := ParamStr(4);
  PrepareFonts(ParamStr(2), ParamStr(3));
  for I := 6 to ParamCount do
  begin
    WriteLn('# ', ParamStr(I));
    try
      Page := TPage.Create(ParamStr(I));
      try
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
    Flush(Output);
  end;
end.
