{ chrome.download_manager - files that come over the network and go to the disk piece by piece, while somebody reads on.
  For the same purpose as components/download and chrome/browser/download of Chromium 150.0.7871.323, but nothing is
  taken from there. Copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.
  What is different here: there is no list of old downloads, and one that broke off is not taken up again.

  network.url_loader offers every answer that could be a file as soon as its headers are there. If it is one, its job
  is ours from then on. A file has ".part" behind its name until all of it is there. }
unit chrome.download_manager;

{$mode delphi}{$H+}

interface

var
  { something to be told to somebody: a file is on its way, is there, or will not come }
  OnDownloadNews: procedure(const Text: UnicodeString);
  { more of a file is there already, so nobody should wait for the network before the next StepDownloads }
  HasMoreOfDownloads: Boolean;

{ From now on files are taken. }
procedure TakeDownloads;
{ Goes on with all of them, after something has come from the network. }
procedure StepDownloads;
{ how many are on their way }
function CountOfDownloads: LongInt;
{ Gives up those that are not finished, and deletes what there is of them. }
procedure StopDownloads;

implementation

uses
  SysUtils, blaise.platform, net.net_errors, net.url_request_http_job, network.url_loader, blink.fetcher,
  blink.local_frame, chrome.downloads;

const
  { how much is in memory at most, for each }
  kPiece = 1024 * 1024;
  { how often somebody hears how far it is, in microseconds }
  kNewsInterval = 5000000;

type
  TDownload = class
  public
    Job: TURLRequestHttpJob;
    { Path is without the .part }
    Folder, Name, Path: RawByteString;
    { Whole: what the server says. -1 if it says nothing, or if the file comes packed }
    Done, Whole: Int64;
    ToldAt: Int64;
    destructor Destroy; override;
    { writes what has come }
    function Write: Boolean;
    procedure Tell;
  end;

var
  Downloads: array of TDownload;

destructor TDownload.Destroy;
begin
  Job.Free;
  inherited;
end;

procedure News(const Text: UnicodeString);
begin
  if Assigned(OnDownloadNews) then OnDownloadNews(Text);
end;

{ 12.3 MB }
function Size(Bytes: Int64): UnicodeString;
var
  Tenths: Int64;
begin
  Tenths := (Bytes * 10 + 500000) div 1000000;
  Result := UnicodeString(IntToStr(Tenths div 10) + '.' + IntToStr(Tenths mod 10) + ' MB');
end;

function TDownload.Write: Boolean;
var
  Bytes: RawByteString;
begin
  Bytes := Job.TakeBody;
  Inc(Done, Length(Bytes));
  Result := PlatformAppendFile(Path + kUnfinished, Bytes);
end;

procedure TDownload.Tell;
var
  Text: UnicodeString;
begin
  if PlatformMicros - ToldAt < kNewsInterval then Exit;
  ToldAt := PlatformMicros;
  Text := 'Saving ' + UTF8Decode(Name) + ': ' + Size(Done);
  if Whole > 0 then Text := Text + ' of ' + Size(Whole);
  News(Text);
end;

function TakeIt(const Request: TFetchRequest; const Answer: TFetched; Job: TURLRequestHttpJob): Boolean;
var
  Download: TDownload;
begin
  Result := Request.IsForFile or IsDownload(Answer.Header('Content-Disposition')) or not CanShow(Answer.MimeType);
  if not Result or (Answer.Status = 204) or (Answer.Status = 205) then Exit(False);
  Download := TDownload.Create;
  Download.Folder := DownloadFolder;
  Download.Name := UTF8Encode(SuggestedFileName(Answer, Request.FileName));
  if Download.Folder <> '' then Download.Name := FreeFileName(Download.Folder, Download.Name);
  Download.Path := Download.Folder + '/' + Download.Name;
  { the first piece is empty, but shows whether the disk takes it }
  if (Download.Folder = '') or (Download.Name = '') or not PlatformAppendFile(Download.Path + kUnfinished, '') then
  begin
    { the old way: when all is there it is tried once more, and somebody hears that it does not work }
    Download.Free;
    Exit(False);
  end;
  Download.Job := Job;
  Job.MostAtOnce := kPiece;
  Download.Whole := -1;
  if Answer.Header('Content-Encoding') = '' then
    Download.Whole := StrToInt64Def(string(Answer.Header('Content-Length')), -1);
  { small ones are there before anybody has read that they are coming }
  Download.ToldAt := PlatformMicros - kNewsInterval + 500000;
  Insert(Download, Downloads, Length(Downloads));
  HasMoreOfDownloads := True;
end;

{ Moves the file to its name, or says why there is none. }
procedure Finish(Download: TDownload; Error: LongInt);
var
  Text: UnicodeString;
begin
  if Error = OK then
  begin
    if not PlatformRenameFile(Download.Path + kUnfinished, Download.Path) then Error := ERR_FILE_EXISTS;
  end;
  if Error = OK then
  begin
    News('Saved as ' + UTF8Decode(Download.Path));
    Exit;
  end;
  PlatformDeleteFile(Download.Path + kUnfinished);
  Text := 'The file ' + UTF8Decode(Download.Name) + ' could not be saved';
  if Error = ERR_FILE_NO_SPACE then Text := Text + ': the disk does not take any more'
  else Text := Text + ': ' + UTF8Decode(ErrorToShortString(Error));
  News(Text);
end;

procedure StepDownloads;
var
  I: LongInt;
  Error: LongInt;
  Download: TDownload;
begin
  HasMoreOfDownloads := False;
  for I := High(Downloads) downto 0 do
  begin
    Download := Downloads[I];
    Error := Download.Job.Step;
    if ((Error <> ERR_IO_PENDING) or (Length(Download.Job.Body) >= kPiece)) and not Download.Write then
      Error := ERR_FILE_NO_SPACE;
    if Error = ERR_IO_PENDING then
    begin
      if Download.Job.IsHeld then HasMoreOfDownloads := True;
      Download.Tell;
      Continue;
    end;
    Delete(Downloads, I, 1);
    Finish(Download, Error);
    Download.Free;
  end;
end;

function CountOfDownloads: LongInt;
begin
  Result := Length(Downloads);
end;

procedure StopDownloads;
var
  Download: TDownload;
begin
  for Download in Downloads do
  begin
    PlatformDeleteFile(Download.Path + kUnfinished);
    Download.Free;
  end;
  Downloads := nil;
end;

procedure TakeDownloads;
begin
  OnTakeDownload := TakeIt;
end;

end.
