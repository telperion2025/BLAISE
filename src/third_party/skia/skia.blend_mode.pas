{ skia.blend_mode - the ways to mix a colour with what is in a picture. After
  include/core/SkBlendMode.h and src/core/SkBlendMode.cpp of the Skia that is in
  Chromium 150. Copyright 2006 The Android Open Source Project. Pascal version copyright
  (c) 2026 Andrew Christison. BSD licence, see licences/skia.txt. }
unit skia.blend_mode;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

type
  TSkBlendMode = (kSkBlendClear, kSkBlendSrc, kSkBlendDst, kSkBlendSrcOver, kSkBlendDstOver,
    kSkBlendSrcIn, kSkBlendDstIn, kSkBlendSrcOut, kSkBlendDstOut, kSkBlendSrcATop,
    kSkBlendDstATop, kSkBlendXor, kSkBlendPlus, kSkBlendModulate, kSkBlendScreen,
    kSkBlendOverlay, kSkBlendDarken, kSkBlendLighten, kSkBlendColorDodge, kSkBlendColorBurn,
    kSkBlendHardLight, kSkBlendSoftLight, kSkBlendDifference, kSkBlendExclusion,
    kSkBlendMultiply, kSkBlendHue, kSkBlendSaturation, kSkBlendColor, kSkBlendLuminosity);

{ a pixel that is covered in part can be drawn as one that shines through }
function SkBlendSupportsCoverageAsAlpha(Mode: TSkBlendMode): Boolean;
{ it changes what is there even where nothing is drawn }
function SkBlendAffectsTransparentBlack(Mode: TSkBlendMode): Boolean;

implementation

{ in these the colour can simply be made weaker by what is covered }
function SkBlendSupportsCoverageAsAlpha(Mode: TSkBlendMode): Boolean;
begin
  Result := Mode in [kSkBlendDst, kSkBlendDstOver, kSkBlendPlus, kSkBlendDstOut, kSkBlendSrcATop,
    kSkBlendSrcOver, kSkBlendXor];
end;

{ in these the area around the shape changes too }
function SkBlendAffectsTransparentBlack(Mode: TSkBlendMode): Boolean;
begin
  Result := Mode in [kSkBlendClear, kSkBlendSrc, kSkBlendSrcIn, kSkBlendDstIn, kSkBlendSrcOut,
    kSkBlendDstATop, kSkBlendModulate];
end;

end.
