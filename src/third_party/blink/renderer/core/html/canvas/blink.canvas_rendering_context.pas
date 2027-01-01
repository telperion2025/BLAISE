{ blink.canvas_rendering_context - what can draw on a canvas: getContext finds it by its name. After
  core/html/canvas/canvas_rendering_context_factory.h and parts of html_canvas_element.cc and offscreen_canvas.cc of
  Blink, Chromium 150.0.7871.323. Copyright (C) 2006, 2007 Apple Inc., 2015 The Chromium Authors. Pascal version
  copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.
  What is different here: WebGL and WebGPU are not there. }
unit blink.canvas_rendering_context;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses
  blink.canvas_rendering_context_host, blink.script_wrappable, blink.v8_binding;

type
  { Settings are what getContext got }
  TContextFactory = function(Host: TCanvasHost; Settings: PIdlValue): TScriptWrappable;

procedure RegisterContextKind(const Name: UnicodeString; Factory: TContextFactory);
{ getContext of both kinds of canvas }
procedure GetContextOf(C: TCall; Host: TCanvasHost);

implementation

type
  TContextKind = record
    Name: UnicodeString;
    Factory: TContextFactory;
  end;

var
  Kinds: array of TContextKind;

{ The units of the kinds of context make themselves known here: "2d" and "bitmaprenderer". WebGL and WebGPU are not
  there, so getContext gives null for them, which pages know how to deal with. }
procedure RegisterContextKind(const Name: UnicodeString; Factory: TContextFactory);
begin
  SetLength(Kinds, Length(Kinds) + 1);
  Kinds[High(Kinds)].Name := Name;
  Kinds[High(Kinds)].Factory := Factory;
end;

{ A canvas has one context for all its life. Asking for the same kind again gives the same object, and asking for
  another kind null. }
procedure GetContextOf(C: TCall; Host: TCanvasHost);
var
  I: LongInt;
begin
  C.ReturnNull;
  for I := 0 to High(Kinds) do
    if Kinds[I].Name = C.Text(0) then
    begin
      if Host.Context = nil then
      begin
        Host.Context := Kinds[I].Factory(Host, C.Args[1]);
        Host.ContextType := Kinds[I].Name;
      end;
      if Host.ContextType = Kinds[I].Name then
        C.Return(Host.Context);
      Exit;
    end;
end;

end.
