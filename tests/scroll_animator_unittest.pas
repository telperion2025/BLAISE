{ scroll_animator_unittest - the curve of smooth scrolling, and what a page notices of it. The tests of the curve are
  those of Chromium 150's cc/animation/scroll_offset_animation_curve_unittest.cc. Copyright 2013 The Chromium Authors.
  The others are written for BLAISE. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE. }
unit scroll_animator_unittest;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

procedure RegisterTests;
{ those that need the core of Blink }
procedure RegisterPageTests;

implementation

uses
  SysUtils, gfx.geometry, cc.scroll_offset_animation_curve, blink.scroll_animator, blink.dom,
  blink.element_geometry, blink.event_loop, blink.core_initializer, blink.html_document_parser,
  blink.local_frame, blink.page_layout,
  blink.event_handler, page_scripts_unittest, blaise.testing;

procedure Near(Wanted, Got: Double; Error: Double = 0.0002);
begin
  EXPECT_TRUE(Abs(Wanted - Got) <= Error, Format('%.6g and not %.6g', [Got, Wanted]));
end;

function Curve(X, Y, TargetX, TargetY: Single; AType: TScrollType = TScrollType.kProgrammatic):
  TScrollOffsetAnimationCurve;
begin
  Result := TScrollOffsetAnimationCurve.Create(TPointF.Create(X, Y), TPointF.Create(TargetX, TargetY), AType);
end;

{ of what a script scrolls: the longer the way the longer it takes, but not for ever }
procedure DeltaBasedDuration;
begin
  Near(0, Curve(100, 200, 100, 200).Duration);
  Near(0.1, Curve(136, 200, 100, 200).Duration);
  Near(0.15, Curve(19, 200, 100, 200).Duration);
  Near(0.2, Curve(100, 344, 100, 200).Duration);
  Near(0.05, Curve(100, 191, 100, 200).Duration);
  Near(1.5, Curve(32500, 500, 100, 200).Duration);
  Near(0.15, Curve(150, 119, 100, 200).Duration);
  Near(1.5, Curve(0, 14600, 100, 200).Duration);
  Near(0.05, Curve(95, 191, 100, 200).Duration);
end;

procedure Values;
var
  C: TScrollOffsetAnimationCurve;

  procedure Check(X, Y: Double; Time: Double; Error: Double = 0.00025);
  begin
    Near(X, C.ValueAt(Time).X, Error);
    Near(Y, C.ValueAt(Time).Y, Error);
  end;

begin
  C := Curve(2, 40, 10, 20);
  EXPECT_TRUE((C.Duration > 0) and (C.Duration < 0.1));
  Check(2, 40, -1);
  Check(2, 40, 0);
  Check(8.8921, 22.7697, C.Duration * 0.5);
  { Chromium counts in whole microseconds, so that a quarter of the time is a little less there }
  Check(5.2583, 31.8541, C.Duration * 0.25, 0.001);
  Check(10, 20, C.Duration);
  Check(10, 20, C.Duration + 1);
end;

{ of the wheel: the longer the way the faster }
procedure InverseDeltaDuration;
var
  C: TScrollOffsetAnimationCurve;
  Small, Medium, Large: Double;
begin
  C := Curve(0, 0, 0, 100, TScrollType.kMouseWheel);
  Small := C.Duration;
  Near(0.2, Small);
  C.UpdateTarget(0.01, TPointF.Create(0, 300));
  Medium := C.Duration;
  C.UpdateTarget(0.01, TPointF.Create(0, 500));
  Large := C.Duration;
  EXPECT_TRUE((Small > Medium) and (Medium > Large));
  C.UpdateTarget(0.01, TPointF.Create(0, 5000));
  Near(Large, C.Duration);
end;

{ A new target while it moves: neither the place nor the speed jumps. }
procedure UpdateTarget;
const
  kMoment = 1E-4;
var
  C: TScrollOffsetAnimationCurve;
  Half, Before, After: Double;
begin
  C := Curve(0, 0, 0, 3600, TScrollType.kKeyboard);
  Near(0.15, C.Duration);
  Half := C.Duration / 2;
  Near(1800, C.ValueAt(Half).Y, 0.01);
  Before := (C.ValueAt(Half).Y - C.ValueAt(Half - kMoment).Y) / kMoment;
  C.UpdateTarget(Half, TPointF.Create(0, 9900));
  Near(0.225, C.Duration);
  Near(1800, C.ValueAt(Half).Y, 0.01);
  After := (C.ValueAt(Half + kMoment).Y - C.ValueAt(Half).Y) / kMoment;
  EXPECT_TRUE(Abs(After / Before - 1) < 0.05);
  Near(9900, C.ValueAt(0.225).Y);
  { the same target once more changes nothing }
  C.UpdateTarget(0.1, TPointF.Create(0, 9900));
  Near(0.225, C.Duration);
end;

{ scrollTo() with "smooth" tells of itself more than once, and comes to the right place }
procedure FromScripts;
const
  kPage = 'document.body = document.createElement("body"); document.body.style.height = "5000px"; let count = 0;' +
    'document.addEventListener("scroll", () => count++); let ends = 0;' +
    'document.addEventListener("scrollend", () => ends++);';
begin
  { However slow the computer is, it takes its time. How many steps there are in between depends on the computer. }
  ExpectScript('0 100 false 1 true true',
    kPage + 'const began = performance.now(); const done = scrollTo({ top: 100, behavior: "smooth" });' +
    'let text = String(scrollY); const answer = await done; const took = performance.now() - began;' +
    'text += " " + scrollY + " " + answer.interrupted; await new Promise(f => setTimeout(f, 50));' +
    'return text + " " + ends + " " + (count > 0) + " " + (took > 90);');
  { without the word it is there at once }
  ExpectScript('100 1 1',
    kPage + 'scrollTo(0, 100); let text = String(scrollY); await new Promise(f => setTimeout(f, 50));' +
    'return text + " " + count + " " + ends;');
  { the style says it, and a script that wants it at once takes over }
  ExpectScript('0 300 true',
    kPage + 'document.documentElement.style.scrollBehavior = "smooth"; const done = scrollTo(0, 2000);' +
    'let text = String(scrollY); scrollTo({ top: 300, behavior: "instant" }); text += " " + scrollY;' +
    'return text + " " + (await done).interrupted;');
end;

{ A listener for the scrolling of a frame may take the frame out of the page. }
procedure FrameGoes;
begin
  ExpectScript('gone',
    'const f = document.createElement("iframe"); document.documentElement.append(f); const w = f.contentWindow;' +
    'w.document.body.style.height = "5000px"; let text = "nothing"; w.requestAnimationFrame(() => text = "too late");' +
    'w.addEventListener("scroll", () => { f.remove(); text = "gone"; }); w.scrollTo(0, 10);' +
    'await new Promise(done => setTimeout(done, 60)); return text;');
end;

{ what start and end are depends on the direction of the text, and margins and padding for scrolling count }
procedure IntoView;
const
  kStyle = 'document.head.innerHTML = "<style>body { margin: 0 } #s { width: 300px; height: 300px; overflow: auto }' +
    ' #c { width: 900px; height: 900px } #t { position: relative; left: 200px; top: 300px; width: 100px;' +
    ' height: 100px }</style>"; document.body = document.createElement("body");' +
    'document.body.innerHTML = "<div id=s><div id=c><div id=t></div></div></div>";' +
    'const go = (o, style = "", outer = "") => { t.style = style; s.style = outer; s.scrollTo(0, 0);' +
    't.scrollIntoView(o); return s.scrollLeft + "," + s.scrollTop; };';
begin
  ExpectScript('0,300 200,300 0,100 100,200',
    kStyle + 'return [go(), go({ inline: "start" }), go({ block: "end", inline: "end" }), ' +
    'go({ block: "center", inline: "center" })].join(" ");');
  { from right to left the start is on the right; in lines from top to bottom block is the way across }
  ExpectScript('0,300 200,100',
    kStyle + 'return [go({ inline: "start" }, "direction: rtl"), go({ block: "start", inline: "end" },' +
    '"writing-mode: vertical-lr")].join(" ");');
  ExpectScript('180,290 170,240',
    kStyle + 'const o = { inline: "start", block: "start" };' +
    'return [go(o, "scroll-margin: 10px 0 0 20px"), go(o, "", "scroll-padding: 20% 0 0 30px")].join(" ");');
  { a box that stays where it is in the window does not move the page }
  ExpectScript('0',
    kStyle + 's.remove(); document.body.style.height = "5000px"; document.body.innerHTML = ' +
    '"<div id=f style=\"position: fixed; top: 2000px\">x</div>"; f.scrollIntoView(); return String(scrollY);');
end;

{ a flex box that fills itself from its end, like the window of a chat, is scrolled upwards }
procedure FromTheEnd;
begin
  ExpectScript('0 1000 -900 -900 0',
    'const e = document.createElement("div"); e.style = "display: flex; flex-direction: column-reverse;' +
    'height: 100px; overflow: auto"; e.innerHTML = "<p style=\"height: 1000px; margin: 0; flex: none\"></p>";' +
    'document.documentElement.append(e); const all = [e.scrollTop, e.scrollHeight]; e.scrollTop = -5000;' +
    'all.push(e.scrollTop); e.scrollTop = -900; all.push(e.scrollTop); e.scrollTop = 50; all.push(e.scrollTop);' +
    'return all.join(" ");');
end;

{ two turns of the wheel go twice as far, also if the second one comes before the first is over }
procedure WithTheWheel;
var
  Frame: TFrame;
  Document: TDocument;

  procedure RunAll;
  begin
    while RunTask do
      ;
  end;

begin
  PrepareCore;
  Frame := TFrame.Create(nil, nil, '');
  Frame.LeaveGroup;
  Frame.Width := 400;
  Frame.Height := 300;
  Document := Frame.Window.Document;
  Document.ReplaceAll(nil);
  OpenDocument(Frame.Window);
  Frame.Window.Parser.Append('<!DOCTYPE html><style>body { margin: 0; height: 1000px }' +
    'div { height: 100px; overflow: auto } p { height: 150px; margin: 0 }</style><div><p></p></div>');
  Frame.Window.Parser.Finish;
  PersonScrollsSmoothly := True;
  try
    WheelTurns(Frame, 200, 200, 0, 50, []);
    Near(0, ScrollPositionOf(Document).Y);
    WheelTurns(Frame, 200, 200, 0, 50, []);
    RunAll;
    Near(100, ScrollPositionOf(Document).Y);
    WheelTurns(Frame, 200, 200, 0, -5000, []);
    RunAll;
    Near(0, ScrollPositionOf(Document).Y);
    { The box is 50 pixels from its end. What is too much does not move the page as long as the box moves. }
    WheelTurns(Frame, 200, 50, 0, 60, []);
    WheelTurns(Frame, 200, 50, 0, 60, []);
    RunAll;
    Near(0, ScrollPositionOf(Document).Y);
    WheelTurns(Frame, 200, 50, 0, 60, []);
    RunAll;
    Near(60, ScrollPositionOf(Document).Y);
    { a touch pad is as smooth as the fingers are }
    WheelTurns(Frame, 200, 200, 0, 3, [], True);
    Near(63, ScrollPositionOf(Document).Y);
  finally
    PersonScrollsSmoothly := False;
  end;
end;

procedure RegisterTests;
begin
  TEST('ScrollOffsetAnimationCurveTest', 'DeltaBasedDuration', DeltaBasedDuration);
  TEST('ScrollOffsetAnimationCurveTest', 'Values', Values);
  TEST('ScrollOffsetAnimationCurveTest', 'InverseDeltaDuration', InverseDeltaDuration);
  TEST('ScrollOffsetAnimationCurveTest', 'UpdateTarget', UpdateTarget);
end;

{ What is read stays where it is in the window when something above it grows, unless the page says otherwise, or it is
  something in it that is given another place. }
procedure HoldsStill;
const
  kPage = 'document.documentElement.innerHTML = "<body style=\"margin: 0; height: 9000px\"><div id=a style=\"' +
    'height: 100px\"></div><div id=b style=\"height: 100px\"></div><div id=c>text</div>";' +
    'const all = []; const say = () => all.push(scrollY);';
begin
  { b is on top; it grows, it shrinks, and after more scrolling what is on top then holds it }
  ExpectScript('250 120 175 205', kPage +
    'scrollTo(0, 150); a.style.height = "200px"; say(); a.style.height = "70px"; say();' +
    'scrollTo(0, 175); say(); b.style.height = "130px"; say(); return all.join(" ");');
  { the start of a page is its start }
  ExpectScript('0', kPage + 'a.before(document.createElement("hr")); a.style.height = "300px"; say(); return all[0];');
  { what must not be the anchor }
  ExpectScript('150 150', kPage +
    'document.body.style.overflowAnchor = "none"; scrollTo(0, 150); a.style.height = "200px"; say();' +
    'document.body.style.overflowAnchor = ""; b.style.marginTop = "9px"; say(); return all.join(" ");');
  { in a box that scrolls, and with a picture before the text }
  ExpectScript('90 0', kPage +
    'b.style.overflow = "auto"; b.innerHTML = "<p style=\"height: 50px; margin: 0\"></p>' +
    '<p style=\"height: 900px; margin: 0\">x</p>"; b.scrollTop = 60; b.firstChild.style.height = "80px";' +
    'return b.scrollTop + " " + scrollY;');
end;

{ A transition that is shorter than the time between two frames comes to its end, and does not begin again. }
procedure TransitionEndsOnce;
begin
  { what the tests before have painted would make it wait }
  WorkMicros := 0;
  ExpectScript('1 1 30px',
    'const e = document.createElement("div"); e.style = "position: absolute; left: 10px; transition: left 5ms";' +
    'document.documentElement.append(e); let runs = 0, ends = 0; e.ontransitionrun = () => runs++;' +
    'e.ontransitionend = () => ends++; e.getBoundingClientRect(); e.style.left = "30px";' +
    'for (let i = 0; i < 12; i++) { await new Promise(requestAnimationFrame); getComputedStyle(e).left; }' +
    'return [runs, ends, getComputedStyle(e).left].join(" ");');
end;

procedure RegisterPageTests;
begin
  TEST('ScrollAnchorTest', 'HoldsStill', HoldsStill);
  TEST('CSSTransitionTest', 'EndsOnce', TransitionEndsOnce);
  TEST('ScrollAnimatorTest', 'FromScripts', FromScripts);
  TEST('ScrollAnimatorTest', 'FrameGoes', FrameGoes);
  TEST('ScrollAnimatorTest', 'IntoView', IntoView);
  TEST('ScrollAnimatorTest', 'FromTheEnd', FromTheEnd);
  TEST('ScrollAnimatorTest', 'WithTheWheel', WithTheWheel);
end;

end.
