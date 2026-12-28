{ Made by tools/css.py from Chromium 150.0.7871.323, css_properties.json5.
  Do not change it by hand. }
function TComputedStyle.Position: TCSSValueID;
begin
  Result := PStyleBaseData(FGroups[TStyleGroupID.kBase].Data).Position;
end;

procedure TComputedStyle.SetPosition(Value: TCSSValueID);
begin
  PStyleBaseData(ForWriting(TStyleGroupID.kBase)).Position := Value;
end;

function TComputedStyle.BoxSizing: TCSSValueID;
begin
  Result := PStyleBaseData(FGroups[TStyleGroupID.kBase].Data).BoxSizing;
end;

procedure TComputedStyle.SetBoxSizing(Value: TCSSValueID);
begin
  PStyleBaseData(ForWriting(TStyleGroupID.kBase)).BoxSizing := Value;
end;

function TComputedStyle.Clear: TCSSValueID;
begin
  Result := PStyleBaseData(FGroups[TStyleGroupID.kBase].Data).Clear;
end;

procedure TComputedStyle.SetClear(Value: TCSSValueID);
begin
  PStyleBaseData(ForWriting(TStyleGroupID.kBase)).Clear := Value;
end;

function TComputedStyle.ContentVisibility: TCSSValueID;
begin
  Result := PStyleBaseData(FGroups[TStyleGroupID.kBase].Data).ContentVisibility;
end;

procedure TComputedStyle.SetContentVisibility(Value: TCSSValueID);
begin
  PStyleBaseData(ForWriting(TStyleGroupID.kBase)).ContentVisibility := Value;
end;

function TComputedStyle.CounterIncrement: TCSSValue;
begin
  Result := PStyleBaseData(FGroups[TStyleGroupID.kBase].Data).CounterIncrement;
end;

procedure TComputedStyle.SetCounterIncrement(Value: TCSSValue);
begin
  PStyleBaseData(ForWriting(TStyleGroupID.kBase)).CounterIncrement := Value;
end;

function TComputedStyle.CounterReset: TCSSValue;
begin
  Result := PStyleBaseData(FGroups[TStyleGroupID.kBase].Data).CounterReset;
end;

procedure TComputedStyle.SetCounterReset(Value: TCSSValue);
begin
  PStyleBaseData(ForWriting(TStyleGroupID.kBase)).CounterReset := Value;
end;

function TComputedStyle.CounterSet: TCSSValue;
begin
  Result := PStyleBaseData(FGroups[TStyleGroupID.kBase].Data).CounterSet;
end;

procedure TComputedStyle.SetCounterSet(Value: TCSSValue);
begin
  PStyleBaseData(ForWriting(TStyleGroupID.kBase)).CounterSet := Value;
end;

function TComputedStyle.Floating: TCSSValueID;
begin
  Result := PStyleBaseData(FGroups[TStyleGroupID.kBase].Data).Floating;
end;

procedure TComputedStyle.SetFloating(Value: TCSSValueID);
begin
  PStyleBaseData(ForWriting(TStyleGroupID.kBase)).Floating := Value;
end;

function TComputedStyle.OverflowAnchor: TCSSValueID;
begin
  Result := PStyleBaseData(FGroups[TStyleGroupID.kBase].Data).OverflowAnchor;
end;

procedure TComputedStyle.SetOverflowAnchor(Value: TCSSValueID);
begin
  PStyleBaseData(ForWriting(TStyleGroupID.kBase)).OverflowAnchor := Value;
end;

function TComputedStyle.OverflowX: TCSSValueID;
begin
  Result := PStyleBaseData(FGroups[TStyleGroupID.kBase].Data).OverflowX;
end;

procedure TComputedStyle.SetOverflowX(Value: TCSSValueID);
begin
  PStyleBaseData(ForWriting(TStyleGroupID.kBase)).OverflowX := Value;
end;

function TComputedStyle.OverflowY: TCSSValueID;
begin
  Result := PStyleBaseData(FGroups[TStyleGroupID.kBase].Data).OverflowY;
end;

procedure TComputedStyle.SetOverflowY(Value: TCSSValueID);
begin
  PStyleBaseData(ForWriting(TStyleGroupID.kBase)).OverflowY := Value;
end;

function TComputedStyle.TableLayout: TCSSValueID;
begin
  Result := PStyleBaseData(FGroups[TStyleGroupID.kBase].Data).TableLayout;
end;

procedure TComputedStyle.SetTableLayout(Value: TCSSValueID);
begin
  PStyleBaseData(ForWriting(TStyleGroupID.kBase)).TableLayout := Value;
end;

function TComputedStyle.TransformBox: TCSSValueID;
begin
  Result := PStyleBaseData(FGroups[TStyleGroupID.kBase].Data).TransformBox;
end;

procedure TComputedStyle.SetTransformBox(Value: TCSSValueID);
begin
  PStyleBaseData(ForWriting(TStyleGroupID.kBase)).TransformBox := Value;
end;

function TComputedStyle.UnicodeBidi: TCSSValueID;
begin
  Result := PStyleBaseData(FGroups[TStyleGroupID.kBase].Data).UnicodeBidi;
end;

procedure TComputedStyle.SetUnicodeBidi(Value: TCSSValueID);
begin
  PStyleBaseData(ForWriting(TStyleGroupID.kBase)).UnicodeBidi := Value;
end;

function TComputedStyle.VerticalAlign: TCSSValue;
begin
  Result := PStyleBaseData(FGroups[TStyleGroupID.kBase].Data).VerticalAlign;
end;

procedure TComputedStyle.SetVerticalAlign(Value: TCSSValue);
begin
  PStyleBaseData(ForWriting(TStyleGroupID.kBase)).VerticalAlign := Value;
end;

function TComputedStyle.Display: TDisplay;
begin
  Result := PStyleBaseData(FGroups[TStyleGroupID.kBase].Data).Display;
end;

procedure TComputedStyle.SetDisplay(Value: TDisplay);
begin
  PStyleBaseData(ForWriting(TStyleGroupID.kBase)).Display := Value;
end;

function TComputedStyle.OriginalDisplay: TDisplay;
begin
  Result := PStyleBaseData(FGroups[TStyleGroupID.kBase].Data).OriginalDisplay;
end;

procedure TComputedStyle.SetOriginalDisplay(Value: TDisplay);
begin
  PStyleBaseData(ForWriting(TStyleGroupID.kBase)).OriginalDisplay := Value;
end;

function TComputedStyle.StyleType: TPseudoId;
begin
  Result := PStyleBaseData(FGroups[TStyleGroupID.kBase].Data).StyleType;
end;

procedure TComputedStyle.SetStyleType(Value: TPseudoId);
begin
  PStyleBaseData(ForWriting(TStyleGroupID.kBase)).StyleType := Value;
end;

function TComputedStyle.PseudoElementStyles: TPseudoIdFlags;
begin
  Result := PStyleBaseData(FGroups[TStyleGroupID.kBase].Data).PseudoElementStyles;
end;

procedure TComputedStyle.SetPseudoElementStyles(Value: TPseudoIdFlags);
begin
  PStyleBaseData(ForWriting(TStyleGroupID.kBase)).PseudoElementStyles := Value;
end;

function TComputedStyle.IsLink: Boolean;
begin
  Result := PStyleBaseData(FGroups[TStyleGroupID.kBase].Data).IsLink;
end;

procedure TComputedStyle.SetIsLink(Value: Boolean);
begin
  PStyleBaseData(ForWriting(TStyleGroupID.kBase)).IsLink := Value;
end;

function TComputedStyle.IsInBlockifyingDisplay: Boolean;
begin
  Result := PStyleBaseData(FGroups[TStyleGroupID.kBase].Data).IsInBlockifyingDisplay;
end;

procedure TComputedStyle.SetIsInBlockifyingDisplay(Value: Boolean);
begin
  PStyleBaseData(ForWriting(TStyleGroupID.kBase)).IsInBlockifyingDisplay := Value;
end;

function TComputedStyle.IsInInlinifyingDisplay: Boolean;
begin
  Result := PStyleBaseData(FGroups[TStyleGroupID.kBase].Data).IsInInlinifyingDisplay;
end;

procedure TComputedStyle.SetIsInInlinifyingDisplay(Value: Boolean);
begin
  PStyleBaseData(ForWriting(TStyleGroupID.kBase)).IsInInlinifyingDisplay := Value;
end;

function TComputedStyle.IsFlexOrGridItem: Boolean;
begin
  Result := PStyleBaseData(FGroups[TStyleGroupID.kBase].Data).IsFlexOrGridItem;
end;

procedure TComputedStyle.SetIsFlexOrGridItem(Value: Boolean);
begin
  PStyleBaseData(ForWriting(TStyleGroupID.kBase)).IsFlexOrGridItem := Value;
end;

function TComputedStyle.IsEnsuredInDisplayNone: Boolean;
begin
  Result := PStyleBaseData(FGroups[TStyleGroupID.kBase].Data).IsEnsuredInDisplayNone;
end;

procedure TComputedStyle.SetIsEnsuredInDisplayNone(Value: Boolean);
begin
  PStyleBaseData(ForWriting(TStyleGroupID.kBase)).IsEnsuredInDisplayNone := Value;
end;

function TComputedStyle.ForcesStackingContext: Boolean;
begin
  Result := PStyleBaseData(FGroups[TStyleGroupID.kBase].Data).ForcesStackingContext;
end;

procedure TComputedStyle.SetForcesStackingContext(Value: Boolean);
begin
  PStyleBaseData(ForWriting(TStyleGroupID.kBase)).ForcesStackingContext := Value;
end;

function TComputedStyle.HasAuthorBackground: Boolean;
begin
  Result := PStyleBaseData(FGroups[TStyleGroupID.kBase].Data).HasAuthorBackground;
end;

procedure TComputedStyle.SetHasAuthorBackground(Value: Boolean);
begin
  PStyleBaseData(ForWriting(TStyleGroupID.kBase)).HasAuthorBackground := Value;
end;

function TComputedStyle.HasAuthorBorder: Boolean;
begin
  Result := PStyleBaseData(FGroups[TStyleGroupID.kBase].Data).HasAuthorBorder;
end;

procedure TComputedStyle.SetHasAuthorBorder(Value: Boolean);
begin
  PStyleBaseData(ForWriting(TStyleGroupID.kBase)).HasAuthorBorder := Value;
end;

function TComputedStyle.HasAuthorBorderRadius: Boolean;
begin
  Result := PStyleBaseData(FGroups[TStyleGroupID.kBase].Data).HasAuthorBorderRadius;
end;

procedure TComputedStyle.SetHasAuthorBorderRadius(Value: Boolean);
begin
  PStyleBaseData(ForWriting(TStyleGroupID.kBase)).HasAuthorBorderRadius := Value;
end;

function TComputedStyle.AnimatedKinds: TAnimatedKinds;
begin
  Result := PStyleBaseData(FGroups[TStyleGroupID.kBase].Data).AnimatedKinds;
end;

procedure TComputedStyle.SetAnimatedKinds(Value: TAnimatedKinds);
begin
  PStyleBaseData(ForWriting(TStyleGroupID.kBase)).AnimatedKinds := Value;
end;

function TComputedStyle.AllowsZIndex: Boolean;
begin
  Result := PStyleBaseData(FGroups[TStyleGroupID.kBase].Data).AllowsZIndex;
end;

procedure TComputedStyle.SetAllowsZIndex(Value: Boolean);
begin
  PStyleBaseData(ForWriting(TStyleGroupID.kBase)).AllowsZIndex := Value;
end;

function TComputedStyle.EffectiveAppearance: TAppearance;
begin
  Result := PStyleBaseData(FGroups[TStyleGroupID.kBase].Data).EffectiveAppearance;
end;

procedure TComputedStyle.SetEffectiveAppearance(Value: TAppearance);
begin
  PStyleBaseData(ForWriting(TStyleGroupID.kBase)).EffectiveAppearance := Value;
end;

function TComputedStyle.IgnoresOverflowForBaseline: Boolean;
begin
  Result := PStyleBaseData(FGroups[TStyleGroupID.kBase].Data).IgnoresOverflowForBaseline;
end;

procedure TComputedStyle.SetIgnoresOverflowForBaseline(Value: Boolean);
begin
  PStyleBaseData(ForWriting(TStyleGroupID.kBase)).IgnoresOverflowForBaseline := Value;
end;

function TComputedStyle.BaselineEdge: TBaselineEdge;
begin
  Result := PStyleBaseData(FGroups[TStyleGroupID.kBase].Data).BaselineEdge;
end;

procedure TComputedStyle.SetBaselineEdge(Value: TBaselineEdge);
begin
  PStyleBaseData(ForWriting(TStyleGroupID.kBase)).BaselineEdge := Value;
end;

function TComputedStyle.BaselineSource: TCSSValueID;
begin
  Result := PStyleBoxData(FGroups[TStyleGroupID.kBox].Data).BaselineSource;
end;

procedure TComputedStyle.SetBaselineSource(Value: TCSSValueID);
begin
  PStyleBoxData(ForWriting(TStyleGroupID.kBox)).BaselineSource := Value;
end;

function TComputedStyle.BorderBottomStyle: TCSSValueID;
begin
  Result := PStyleBoxData(FGroups[TStyleGroupID.kBox].Data).BorderBottomStyle;
end;

procedure TComputedStyle.SetBorderBottomStyle(Value: TCSSValueID);
begin
  PStyleBoxData(ForWriting(TStyleGroupID.kBox)).BorderBottomStyle := Value;
end;

function TComputedStyle.BorderBottomWidth: Single;
begin
  Result := PStyleBoxData(FGroups[TStyleGroupID.kBox].Data).BorderBottomWidth;
end;

procedure TComputedStyle.SetBorderBottomWidth(Value: Single);
begin
  PStyleBoxData(ForWriting(TStyleGroupID.kBox)).BorderBottomWidth := Value;
end;

function TComputedStyle.BorderLeftStyle: TCSSValueID;
begin
  Result := PStyleBoxData(FGroups[TStyleGroupID.kBox].Data).BorderLeftStyle;
end;

procedure TComputedStyle.SetBorderLeftStyle(Value: TCSSValueID);
begin
  PStyleBoxData(ForWriting(TStyleGroupID.kBox)).BorderLeftStyle := Value;
end;

function TComputedStyle.BorderLeftWidth: Single;
begin
  Result := PStyleBoxData(FGroups[TStyleGroupID.kBox].Data).BorderLeftWidth;
end;

procedure TComputedStyle.SetBorderLeftWidth(Value: Single);
begin
  PStyleBoxData(ForWriting(TStyleGroupID.kBox)).BorderLeftWidth := Value;
end;

function TComputedStyle.BorderRightStyle: TCSSValueID;
begin
  Result := PStyleBoxData(FGroups[TStyleGroupID.kBox].Data).BorderRightStyle;
end;

procedure TComputedStyle.SetBorderRightStyle(Value: TCSSValueID);
begin
  PStyleBoxData(ForWriting(TStyleGroupID.kBox)).BorderRightStyle := Value;
end;

function TComputedStyle.BorderRightWidth: Single;
begin
  Result := PStyleBoxData(FGroups[TStyleGroupID.kBox].Data).BorderRightWidth;
end;

procedure TComputedStyle.SetBorderRightWidth(Value: Single);
begin
  PStyleBoxData(ForWriting(TStyleGroupID.kBox)).BorderRightWidth := Value;
end;

function TComputedStyle.BorderTopStyle: TCSSValueID;
begin
  Result := PStyleBoxData(FGroups[TStyleGroupID.kBox].Data).BorderTopStyle;
end;

procedure TComputedStyle.SetBorderTopStyle(Value: TCSSValueID);
begin
  PStyleBoxData(ForWriting(TStyleGroupID.kBox)).BorderTopStyle := Value;
end;

function TComputedStyle.BorderTopWidth: Single;
begin
  Result := PStyleBoxData(FGroups[TStyleGroupID.kBox].Data).BorderTopWidth;
end;

procedure TComputedStyle.SetBorderTopWidth(Value: Single);
begin
  PStyleBoxData(ForWriting(TStyleGroupID.kBox)).BorderTopWidth := Value;
end;

function TComputedStyle.BoxDecorationBreak: TCSSValueID;
begin
  Result := PStyleBoxData(FGroups[TStyleGroupID.kBox].Data).BoxDecorationBreak;
end;

procedure TComputedStyle.SetBoxDecorationBreak(Value: TCSSValueID);
begin
  PStyleBoxData(ForWriting(TStyleGroupID.kBox)).BoxDecorationBreak := Value;
end;

function TComputedStyle.Height: TLength;
begin
  Result := PStyleBoxData(FGroups[TStyleGroupID.kBox].Data).Height;
end;

procedure TComputedStyle.SetHeight(const Value: TLength);
begin
  PStyleBoxData(ForWriting(TStyleGroupID.kBox)).Height := Value;
end;

function TComputedStyle.MarginBottom: TLength;
begin
  Result := PStyleBoxData(FGroups[TStyleGroupID.kBox].Data).MarginBottom;
end;

procedure TComputedStyle.SetMarginBottom(const Value: TLength);
begin
  PStyleBoxData(ForWriting(TStyleGroupID.kBox)).MarginBottom := Value;
end;

function TComputedStyle.MarginLeft: TLength;
begin
  Result := PStyleBoxData(FGroups[TStyleGroupID.kBox].Data).MarginLeft;
end;

procedure TComputedStyle.SetMarginLeft(const Value: TLength);
begin
  PStyleBoxData(ForWriting(TStyleGroupID.kBox)).MarginLeft := Value;
end;

function TComputedStyle.MarginRight: TLength;
begin
  Result := PStyleBoxData(FGroups[TStyleGroupID.kBox].Data).MarginRight;
end;

procedure TComputedStyle.SetMarginRight(const Value: TLength);
begin
  PStyleBoxData(ForWriting(TStyleGroupID.kBox)).MarginRight := Value;
end;

function TComputedStyle.MarginTop: TLength;
begin
  Result := PStyleBoxData(FGroups[TStyleGroupID.kBox].Data).MarginTop;
end;

procedure TComputedStyle.SetMarginTop(const Value: TLength);
begin
  PStyleBoxData(ForWriting(TStyleGroupID.kBox)).MarginTop := Value;
end;

function TComputedStyle.MaxHeight: TLength;
begin
  Result := PStyleBoxData(FGroups[TStyleGroupID.kBox].Data).MaxHeight;
end;

procedure TComputedStyle.SetMaxHeight(const Value: TLength);
begin
  PStyleBoxData(ForWriting(TStyleGroupID.kBox)).MaxHeight := Value;
end;

function TComputedStyle.MaxWidth: TLength;
begin
  Result := PStyleBoxData(FGroups[TStyleGroupID.kBox].Data).MaxWidth;
end;

procedure TComputedStyle.SetMaxWidth(const Value: TLength);
begin
  PStyleBoxData(ForWriting(TStyleGroupID.kBox)).MaxWidth := Value;
end;

function TComputedStyle.MinHeight: TLength;
begin
  Result := PStyleBoxData(FGroups[TStyleGroupID.kBox].Data).MinHeight;
end;

procedure TComputedStyle.SetMinHeight(const Value: TLength);
begin
  PStyleBoxData(ForWriting(TStyleGroupID.kBox)).MinHeight := Value;
end;

function TComputedStyle.MinWidth: TLength;
begin
  Result := PStyleBoxData(FGroups[TStyleGroupID.kBox].Data).MinWidth;
end;

procedure TComputedStyle.SetMinWidth(const Value: TLength);
begin
  PStyleBoxData(ForWriting(TStyleGroupID.kBox)).MinWidth := Value;
end;

function TComputedStyle.OverflowClipMargin: TCSSValue;
begin
  Result := PStyleBoxData(FGroups[TStyleGroupID.kBox].Data).OverflowClipMargin;
end;

procedure TComputedStyle.SetOverflowClipMargin(Value: TCSSValue);
begin
  PStyleBoxData(ForWriting(TStyleGroupID.kBox)).OverflowClipMargin := Value;
end;

function TComputedStyle.PaddingBottom: TLength;
begin
  Result := PStyleBoxData(FGroups[TStyleGroupID.kBox].Data).PaddingBottom;
end;

procedure TComputedStyle.SetPaddingBottom(const Value: TLength);
begin
  PStyleBoxData(ForWriting(TStyleGroupID.kBox)).PaddingBottom := Value;
end;

function TComputedStyle.PaddingLeft: TLength;
begin
  Result := PStyleBoxData(FGroups[TStyleGroupID.kBox].Data).PaddingLeft;
end;

procedure TComputedStyle.SetPaddingLeft(const Value: TLength);
begin
  PStyleBoxData(ForWriting(TStyleGroupID.kBox)).PaddingLeft := Value;
end;

function TComputedStyle.PaddingRight: TLength;
begin
  Result := PStyleBoxData(FGroups[TStyleGroupID.kBox].Data).PaddingRight;
end;

procedure TComputedStyle.SetPaddingRight(const Value: TLength);
begin
  PStyleBoxData(ForWriting(TStyleGroupID.kBox)).PaddingRight := Value;
end;

function TComputedStyle.PaddingTop: TLength;
begin
  Result := PStyleBoxData(FGroups[TStyleGroupID.kBox].Data).PaddingTop;
end;

procedure TComputedStyle.SetPaddingTop(const Value: TLength);
begin
  PStyleBoxData(ForWriting(TStyleGroupID.kBox)).PaddingTop := Value;
end;

function TComputedStyle.TextBoxTrim: TCSSValueID;
begin
  Result := PStyleBoxData(FGroups[TStyleGroupID.kBox].Data).TextBoxTrim;
end;

procedure TComputedStyle.SetTextBoxTrim(Value: TCSSValueID);
begin
  PStyleBoxData(ForWriting(TStyleGroupID.kBox)).TextBoxTrim := Value;
end;

function TComputedStyle.Width: TLength;
begin
  Result := PStyleBoxData(FGroups[TStyleGroupID.kBox].Data).Width;
end;

procedure TComputedStyle.SetWidth(const Value: TLength);
begin
  PStyleBoxData(ForWriting(TStyleGroupID.kBox)).Width := Value;
end;

function TComputedStyle.ZIndex: LongInt;
begin
  Result := PStyleBoxData(FGroups[TStyleGroupID.kBox].Data).ZIndex;
end;

procedure TComputedStyle.SetZIndex(Value: LongInt);
begin
  PStyleBoxData(ForWriting(TStyleGroupID.kBox)).ZIndex := Value;
end;

function TComputedStyle.HasAutoZIndex: Boolean;
begin
  Result := PStyleBoxData(FGroups[TStyleGroupID.kBox].Data).HasAutoZIndex;
end;

procedure TComputedStyle.SetHasAutoZIndex(Value: Boolean);
begin
  PStyleBoxData(ForWriting(TStyleGroupID.kBox)).HasAutoZIndex := Value;
end;

function TComputedStyle.AspectRatio: TCSSValue;
begin
  Result := PStyleSurroundData(FGroups[TStyleGroupID.kSurround].Data).AspectRatio;
end;

procedure TComputedStyle.SetAspectRatio(Value: TCSSValue);
begin
  PStyleSurroundData(ForWriting(TStyleGroupID.kSurround)).AspectRatio := Value;
end;

function TComputedStyle.BorderBottomColor: TCSSValue;
begin
  Result := PStyleSurroundData(FGroups[TStyleGroupID.kSurround].Data).BorderBottomColor;
end;

procedure TComputedStyle.SetBorderBottomColor(Value: TCSSValue);
begin
  PStyleSurroundData(ForWriting(TStyleGroupID.kSurround)).BorderBottomColor := Value;
end;

function TComputedStyle.BorderBottomLeftRadius: TCSSValue;
begin
  Result := PStyleSurroundData(FGroups[TStyleGroupID.kSurround].Data).BorderBottomLeftRadius;
end;

procedure TComputedStyle.SetBorderBottomLeftRadius(Value: TCSSValue);
begin
  PStyleSurroundData(ForWriting(TStyleGroupID.kSurround)).BorderBottomLeftRadius := Value;
end;

function TComputedStyle.BorderBottomRightRadius: TCSSValue;
begin
  Result := PStyleSurroundData(FGroups[TStyleGroupID.kSurround].Data).BorderBottomRightRadius;
end;

procedure TComputedStyle.SetBorderBottomRightRadius(Value: TCSSValue);
begin
  PStyleSurroundData(ForWriting(TStyleGroupID.kSurround)).BorderBottomRightRadius := Value;
end;

function TComputedStyle.BorderLeftColor: TCSSValue;
begin
  Result := PStyleSurroundData(FGroups[TStyleGroupID.kSurround].Data).BorderLeftColor;
end;

procedure TComputedStyle.SetBorderLeftColor(Value: TCSSValue);
begin
  PStyleSurroundData(ForWriting(TStyleGroupID.kSurround)).BorderLeftColor := Value;
end;

function TComputedStyle.BorderRightColor: TCSSValue;
begin
  Result := PStyleSurroundData(FGroups[TStyleGroupID.kSurround].Data).BorderRightColor;
end;

procedure TComputedStyle.SetBorderRightColor(Value: TCSSValue);
begin
  PStyleSurroundData(ForWriting(TStyleGroupID.kSurround)).BorderRightColor := Value;
end;

function TComputedStyle.BorderTopColor: TCSSValue;
begin
  Result := PStyleSurroundData(FGroups[TStyleGroupID.kSurround].Data).BorderTopColor;
end;

procedure TComputedStyle.SetBorderTopColor(Value: TCSSValue);
begin
  PStyleSurroundData(ForWriting(TStyleGroupID.kSurround)).BorderTopColor := Value;
end;

function TComputedStyle.BorderTopLeftRadius: TCSSValue;
begin
  Result := PStyleSurroundData(FGroups[TStyleGroupID.kSurround].Data).BorderTopLeftRadius;
end;

procedure TComputedStyle.SetBorderTopLeftRadius(Value: TCSSValue);
begin
  PStyleSurroundData(ForWriting(TStyleGroupID.kSurround)).BorderTopLeftRadius := Value;
end;

function TComputedStyle.BorderTopRightRadius: TCSSValue;
begin
  Result := PStyleSurroundData(FGroups[TStyleGroupID.kSurround].Data).BorderTopRightRadius;
end;

procedure TComputedStyle.SetBorderTopRightRadius(Value: TCSSValue);
begin
  PStyleSurroundData(ForWriting(TStyleGroupID.kSurround)).BorderTopRightRadius := Value;
end;

function TComputedStyle.Bottom: TLength;
begin
  Result := PStyleSurroundData(FGroups[TStyleGroupID.kSurround].Data).Bottom;
end;

procedure TComputedStyle.SetBottom(const Value: TLength);
begin
  PStyleSurroundData(ForWriting(TStyleGroupID.kSurround)).Bottom := Value;
end;

function TComputedStyle.ContainIntrinsicHeight: TCSSValue;
begin
  Result := PStyleSurroundData(FGroups[TStyleGroupID.kSurround].Data).ContainIntrinsicHeight;
end;

procedure TComputedStyle.SetContainIntrinsicHeight(Value: TCSSValue);
begin
  PStyleSurroundData(ForWriting(TStyleGroupID.kSurround)).ContainIntrinsicHeight := Value;
end;

function TComputedStyle.ContainIntrinsicWidth: TCSSValue;
begin
  Result := PStyleSurroundData(FGroups[TStyleGroupID.kSurround].Data).ContainIntrinsicWidth;
end;

procedure TComputedStyle.SetContainIntrinsicWidth(Value: TCSSValue);
begin
  PStyleSurroundData(ForWriting(TStyleGroupID.kSurround)).ContainIntrinsicWidth := Value;
end;

function TComputedStyle.CornerBottomLeftShape: TCSSValue;
begin
  Result := PStyleSurroundData(FGroups[TStyleGroupID.kSurround].Data).CornerBottomLeftShape;
end;

procedure TComputedStyle.SetCornerBottomLeftShape(Value: TCSSValue);
begin
  PStyleSurroundData(ForWriting(TStyleGroupID.kSurround)).CornerBottomLeftShape := Value;
end;

function TComputedStyle.CornerBottomRightShape: TCSSValue;
begin
  Result := PStyleSurroundData(FGroups[TStyleGroupID.kSurround].Data).CornerBottomRightShape;
end;

procedure TComputedStyle.SetCornerBottomRightShape(Value: TCSSValue);
begin
  PStyleSurroundData(ForWriting(TStyleGroupID.kSurround)).CornerBottomRightShape := Value;
end;

function TComputedStyle.CornerTopLeftShape: TCSSValue;
begin
  Result := PStyleSurroundData(FGroups[TStyleGroupID.kSurround].Data).CornerTopLeftShape;
end;

procedure TComputedStyle.SetCornerTopLeftShape(Value: TCSSValue);
begin
  PStyleSurroundData(ForWriting(TStyleGroupID.kSurround)).CornerTopLeftShape := Value;
end;

function TComputedStyle.CornerTopRightShape: TCSSValue;
begin
  Result := PStyleSurroundData(FGroups[TStyleGroupID.kSurround].Data).CornerTopRightShape;
end;

procedure TComputedStyle.SetCornerTopRightShape(Value: TCSSValue);
begin
  PStyleSurroundData(ForWriting(TStyleGroupID.kSurround)).CornerTopRightShape := Value;
end;

function TComputedStyle.Left: TLength;
begin
  Result := PStyleSurroundData(FGroups[TStyleGroupID.kSurround].Data).Left;
end;

procedure TComputedStyle.SetLeft(const Value: TLength);
begin
  PStyleSurroundData(ForWriting(TStyleGroupID.kSurround)).Left := Value;
end;

function TComputedStyle.Right: TLength;
begin
  Result := PStyleSurroundData(FGroups[TStyleGroupID.kSurround].Data).Right;
end;

procedure TComputedStyle.SetRight(const Value: TLength);
begin
  PStyleSurroundData(ForWriting(TStyleGroupID.kSurround)).Right := Value;
end;

function TComputedStyle.Top: TLength;
begin
  Result := PStyleSurroundData(FGroups[TStyleGroupID.kSurround].Data).Top;
end;

procedure TComputedStyle.SetTop(const Value: TLength);
begin
  PStyleSurroundData(ForWriting(TStyleGroupID.kSurround)).Top := Value;
end;

function TComputedStyle.BackgroundAttachment: TCSSValue;
begin
  Result := PStyleBackgroundData(FGroups[TStyleGroupID.kBackground].Data).BackgroundAttachment;
end;

procedure TComputedStyle.SetBackgroundAttachment(Value: TCSSValue);
begin
  PStyleBackgroundData(ForWriting(TStyleGroupID.kBackground)).BackgroundAttachment := Value;
end;

function TComputedStyle.BackgroundBlendMode: TCSSValue;
begin
  Result := PStyleBackgroundData(FGroups[TStyleGroupID.kBackground].Data).BackgroundBlendMode;
end;

procedure TComputedStyle.SetBackgroundBlendMode(Value: TCSSValue);
begin
  PStyleBackgroundData(ForWriting(TStyleGroupID.kBackground)).BackgroundBlendMode := Value;
end;

function TComputedStyle.BackgroundClip: TCSSValue;
begin
  Result := PStyleBackgroundData(FGroups[TStyleGroupID.kBackground].Data).BackgroundClip;
end;

procedure TComputedStyle.SetBackgroundClip(Value: TCSSValue);
begin
  PStyleBackgroundData(ForWriting(TStyleGroupID.kBackground)).BackgroundClip := Value;
end;

function TComputedStyle.BackgroundColor: TCSSValue;
begin
  Result := PStyleBackgroundData(FGroups[TStyleGroupID.kBackground].Data).BackgroundColor;
end;

procedure TComputedStyle.SetBackgroundColor(Value: TCSSValue);
begin
  PStyleBackgroundData(ForWriting(TStyleGroupID.kBackground)).BackgroundColor := Value;
end;

function TComputedStyle.BackgroundImage: TCSSValue;
begin
  Result := PStyleBackgroundData(FGroups[TStyleGroupID.kBackground].Data).BackgroundImage;
end;

procedure TComputedStyle.SetBackgroundImage(Value: TCSSValue);
begin
  PStyleBackgroundData(ForWriting(TStyleGroupID.kBackground)).BackgroundImage := Value;
end;

function TComputedStyle.BackgroundOrigin: TCSSValue;
begin
  Result := PStyleBackgroundData(FGroups[TStyleGroupID.kBackground].Data).BackgroundOrigin;
end;

procedure TComputedStyle.SetBackgroundOrigin(Value: TCSSValue);
begin
  PStyleBackgroundData(ForWriting(TStyleGroupID.kBackground)).BackgroundOrigin := Value;
end;

function TComputedStyle.BackgroundPositionX: TCSSValue;
begin
  Result := PStyleBackgroundData(FGroups[TStyleGroupID.kBackground].Data).BackgroundPositionX;
end;

procedure TComputedStyle.SetBackgroundPositionX(Value: TCSSValue);
begin
  PStyleBackgroundData(ForWriting(TStyleGroupID.kBackground)).BackgroundPositionX := Value;
end;

function TComputedStyle.BackgroundPositionY: TCSSValue;
begin
  Result := PStyleBackgroundData(FGroups[TStyleGroupID.kBackground].Data).BackgroundPositionY;
end;

procedure TComputedStyle.SetBackgroundPositionY(Value: TCSSValue);
begin
  PStyleBackgroundData(ForWriting(TStyleGroupID.kBackground)).BackgroundPositionY := Value;
end;

function TComputedStyle.BackgroundRepeat: TCSSValue;
begin
  Result := PStyleBackgroundData(FGroups[TStyleGroupID.kBackground].Data).BackgroundRepeat;
end;

procedure TComputedStyle.SetBackgroundRepeat(Value: TCSSValue);
begin
  PStyleBackgroundData(ForWriting(TStyleGroupID.kBackground)).BackgroundRepeat := Value;
end;

function TComputedStyle.BackgroundSize: TCSSValue;
begin
  Result := PStyleBackgroundData(FGroups[TStyleGroupID.kBackground].Data).BackgroundSize;
end;

procedure TComputedStyle.SetBackgroundSize(Value: TCSSValue);
begin
  PStyleBackgroundData(ForWriting(TStyleGroupID.kBackground)).BackgroundSize := Value;
end;

function TComputedStyle.BorderImageOutset: TCSSValue;
begin
  Result := PStyleBackgroundData(FGroups[TStyleGroupID.kBackground].Data).BorderImageOutset;
end;

procedure TComputedStyle.SetBorderImageOutset(Value: TCSSValue);
begin
  PStyleBackgroundData(ForWriting(TStyleGroupID.kBackground)).BorderImageOutset := Value;
end;

function TComputedStyle.BorderImageRepeat: TCSSValue;
begin
  Result := PStyleBackgroundData(FGroups[TStyleGroupID.kBackground].Data).BorderImageRepeat;
end;

procedure TComputedStyle.SetBorderImageRepeat(Value: TCSSValue);
begin
  PStyleBackgroundData(ForWriting(TStyleGroupID.kBackground)).BorderImageRepeat := Value;
end;

function TComputedStyle.BorderImageSlice: TCSSValue;
begin
  Result := PStyleBackgroundData(FGroups[TStyleGroupID.kBackground].Data).BorderImageSlice;
end;

procedure TComputedStyle.SetBorderImageSlice(Value: TCSSValue);
begin
  PStyleBackgroundData(ForWriting(TStyleGroupID.kBackground)).BorderImageSlice := Value;
end;

function TComputedStyle.BorderImageSource: TCSSValue;
begin
  Result := PStyleBackgroundData(FGroups[TStyleGroupID.kBackground].Data).BorderImageSource;
end;

procedure TComputedStyle.SetBorderImageSource(Value: TCSSValue);
begin
  PStyleBackgroundData(ForWriting(TStyleGroupID.kBackground)).BorderImageSource := Value;
end;

function TComputedStyle.BorderImageWidth: TCSSValue;
begin
  Result := PStyleBackgroundData(FGroups[TStyleGroupID.kBackground].Data).BorderImageWidth;
end;

procedure TComputedStyle.SetBorderImageWidth(Value: TCSSValue);
begin
  PStyleBackgroundData(ForWriting(TStyleGroupID.kBackground)).BorderImageWidth := Value;
end;

function TComputedStyle.MaskClip: TCSSValue;
begin
  Result := PStyleBackgroundData(FGroups[TStyleGroupID.kBackground].Data).MaskClip;
end;

procedure TComputedStyle.SetMaskClip(Value: TCSSValue);
begin
  PStyleBackgroundData(ForWriting(TStyleGroupID.kBackground)).MaskClip := Value;
end;

function TComputedStyle.MaskImage: TCSSValue;
begin
  Result := PStyleBackgroundData(FGroups[TStyleGroupID.kBackground].Data).MaskImage;
end;

procedure TComputedStyle.SetMaskImage(Value: TCSSValue);
begin
  PStyleBackgroundData(ForWriting(TStyleGroupID.kBackground)).MaskImage := Value;
end;

function TComputedStyle.MaskMode: TCSSValue;
begin
  Result := PStyleBackgroundData(FGroups[TStyleGroupID.kBackground].Data).MaskMode;
end;

procedure TComputedStyle.SetMaskMode(Value: TCSSValue);
begin
  PStyleBackgroundData(ForWriting(TStyleGroupID.kBackground)).MaskMode := Value;
end;

function TComputedStyle.MaskOrigin: TCSSValue;
begin
  Result := PStyleBackgroundData(FGroups[TStyleGroupID.kBackground].Data).MaskOrigin;
end;

procedure TComputedStyle.SetMaskOrigin(Value: TCSSValue);
begin
  PStyleBackgroundData(ForWriting(TStyleGroupID.kBackground)).MaskOrigin := Value;
end;

function TComputedStyle.MaskRepeat: TCSSValue;
begin
  Result := PStyleBackgroundData(FGroups[TStyleGroupID.kBackground].Data).MaskRepeat;
end;

procedure TComputedStyle.SetMaskRepeat(Value: TCSSValue);
begin
  PStyleBackgroundData(ForWriting(TStyleGroupID.kBackground)).MaskRepeat := Value;
end;

function TComputedStyle.MaskSize: TCSSValue;
begin
  Result := PStyleBackgroundData(FGroups[TStyleGroupID.kBackground].Data).MaskSize;
end;

procedure TComputedStyle.SetMaskSize(Value: TCSSValue);
begin
  PStyleBackgroundData(ForWriting(TStyleGroupID.kBackground)).MaskSize := Value;
end;

function TComputedStyle.WebkitMaskBoxImageOutset: TCSSValue;
begin
  Result := PStyleBackgroundData(FGroups[TStyleGroupID.kBackground].Data).WebkitMaskBoxImageOutset;
end;

procedure TComputedStyle.SetWebkitMaskBoxImageOutset(Value: TCSSValue);
begin
  PStyleBackgroundData(ForWriting(TStyleGroupID.kBackground)).WebkitMaskBoxImageOutset := Value;
end;

function TComputedStyle.WebkitMaskBoxImageRepeat: TCSSValue;
begin
  Result := PStyleBackgroundData(FGroups[TStyleGroupID.kBackground].Data).WebkitMaskBoxImageRepeat;
end;

procedure TComputedStyle.SetWebkitMaskBoxImageRepeat(Value: TCSSValue);
begin
  PStyleBackgroundData(ForWriting(TStyleGroupID.kBackground)).WebkitMaskBoxImageRepeat := Value;
end;

function TComputedStyle.WebkitMaskBoxImageSlice: TCSSValue;
begin
  Result := PStyleBackgroundData(FGroups[TStyleGroupID.kBackground].Data).WebkitMaskBoxImageSlice;
end;

procedure TComputedStyle.SetWebkitMaskBoxImageSlice(Value: TCSSValue);
begin
  PStyleBackgroundData(ForWriting(TStyleGroupID.kBackground)).WebkitMaskBoxImageSlice := Value;
end;

function TComputedStyle.WebkitMaskBoxImageSource: TCSSValue;
begin
  Result := PStyleBackgroundData(FGroups[TStyleGroupID.kBackground].Data).WebkitMaskBoxImageSource;
end;

procedure TComputedStyle.SetWebkitMaskBoxImageSource(Value: TCSSValue);
begin
  PStyleBackgroundData(ForWriting(TStyleGroupID.kBackground)).WebkitMaskBoxImageSource := Value;
end;

function TComputedStyle.WebkitMaskBoxImageWidth: TCSSValue;
begin
  Result := PStyleBackgroundData(FGroups[TStyleGroupID.kBackground].Data).WebkitMaskBoxImageWidth;
end;

procedure TComputedStyle.SetWebkitMaskBoxImageWidth(Value: TCSSValue);
begin
  PStyleBackgroundData(ForWriting(TStyleGroupID.kBackground)).WebkitMaskBoxImageWidth := Value;
end;

function TComputedStyle.WebkitMaskPositionX: TCSSValue;
begin
  Result := PStyleBackgroundData(FGroups[TStyleGroupID.kBackground].Data).WebkitMaskPositionX;
end;

procedure TComputedStyle.SetWebkitMaskPositionX(Value: TCSSValue);
begin
  PStyleBackgroundData(ForWriting(TStyleGroupID.kBackground)).WebkitMaskPositionX := Value;
end;

function TComputedStyle.WebkitMaskPositionY: TCSSValue;
begin
  Result := PStyleBackgroundData(FGroups[TStyleGroupID.kBackground].Data).WebkitMaskPositionY;
end;

procedure TComputedStyle.SetWebkitMaskPositionY(Value: TCSSValue);
begin
  PStyleBackgroundData(ForWriting(TStyleGroupID.kBackground)).WebkitMaskPositionY := Value;
end;

function TComputedStyle.MaskComposite: TCSSValue;
begin
  Result := PStyleBackgroundData(FGroups[TStyleGroupID.kBackground].Data).MaskComposite;
end;

procedure TComputedStyle.SetMaskComposite(Value: TCSSValue);
begin
  PStyleBackgroundData(ForWriting(TStyleGroupID.kBackground)).MaskComposite := Value;
end;

function TComputedStyle.AlignContent: TCSSValue;
begin
  Result := PStyleItemsData(FGroups[TStyleGroupID.kItems].Data).AlignContent;
end;

procedure TComputedStyle.SetAlignContent(Value: TCSSValue);
begin
  PStyleItemsData(ForWriting(TStyleGroupID.kItems)).AlignContent := Value;
end;

function TComputedStyle.AlignItems: TCSSValue;
begin
  Result := PStyleItemsData(FGroups[TStyleGroupID.kItems].Data).AlignItems;
end;

procedure TComputedStyle.SetAlignItems(Value: TCSSValue);
begin
  PStyleItemsData(ForWriting(TStyleGroupID.kItems)).AlignItems := Value;
end;

function TComputedStyle.AlignSelf: TCSSValue;
begin
  Result := PStyleItemsData(FGroups[TStyleGroupID.kItems].Data).AlignSelf;
end;

procedure TComputedStyle.SetAlignSelf(Value: TCSSValue);
begin
  PStyleItemsData(ForWriting(TStyleGroupID.kItems)).AlignSelf := Value;
end;

function TComputedStyle.ColumnCount: TCSSValue;
begin
  Result := PStyleItemsData(FGroups[TStyleGroupID.kItems].Data).ColumnCount;
end;

procedure TComputedStyle.SetColumnCount(Value: TCSSValue);
begin
  PStyleItemsData(ForWriting(TStyleGroupID.kItems)).ColumnCount := Value;
end;

function TComputedStyle.ColumnFill: TCSSValueID;
begin
  Result := PStyleItemsData(FGroups[TStyleGroupID.kItems].Data).ColumnFill;
end;

procedure TComputedStyle.SetColumnFill(Value: TCSSValueID);
begin
  PStyleItemsData(ForWriting(TStyleGroupID.kItems)).ColumnFill := Value;
end;

function TComputedStyle.ColumnGap: TLength;
begin
  Result := PStyleItemsData(FGroups[TStyleGroupID.kItems].Data).ColumnGap;
end;

procedure TComputedStyle.SetColumnGap(const Value: TLength);
begin
  PStyleItemsData(ForWriting(TStyleGroupID.kItems)).ColumnGap := Value;
end;

function TComputedStyle.ColumnHeight: TCSSValue;
begin
  Result := PStyleItemsData(FGroups[TStyleGroupID.kItems].Data).ColumnHeight;
end;

procedure TComputedStyle.SetColumnHeight(Value: TCSSValue);
begin
  PStyleItemsData(ForWriting(TStyleGroupID.kItems)).ColumnHeight := Value;
end;

function TComputedStyle.ColumnRuleBreak: TCSSValueID;
begin
  Result := PStyleItemsData(FGroups[TStyleGroupID.kItems].Data).ColumnRuleBreak;
end;

procedure TComputedStyle.SetColumnRuleBreak(Value: TCSSValueID);
begin
  PStyleItemsData(ForWriting(TStyleGroupID.kItems)).ColumnRuleBreak := Value;
end;

function TComputedStyle.ColumnRuleColor: TCSSValue;
begin
  Result := PStyleItemsData(FGroups[TStyleGroupID.kItems].Data).ColumnRuleColor;
end;

procedure TComputedStyle.SetColumnRuleColor(Value: TCSSValue);
begin
  PStyleItemsData(ForWriting(TStyleGroupID.kItems)).ColumnRuleColor := Value;
end;

function TComputedStyle.ColumnRuleInsetCapEnd: TLength;
begin
  Result := PStyleItemsData(FGroups[TStyleGroupID.kItems].Data).ColumnRuleInsetCapEnd;
end;

procedure TComputedStyle.SetColumnRuleInsetCapEnd(const Value: TLength);
begin
  PStyleItemsData(ForWriting(TStyleGroupID.kItems)).ColumnRuleInsetCapEnd := Value;
end;

function TComputedStyle.ColumnRuleInsetCapStart: TLength;
begin
  Result := PStyleItemsData(FGroups[TStyleGroupID.kItems].Data).ColumnRuleInsetCapStart;
end;

procedure TComputedStyle.SetColumnRuleInsetCapStart(const Value: TLength);
begin
  PStyleItemsData(ForWriting(TStyleGroupID.kItems)).ColumnRuleInsetCapStart := Value;
end;

function TComputedStyle.ColumnRuleInsetJunctionEnd: TLength;
begin
  Result := PStyleItemsData(FGroups[TStyleGroupID.kItems].Data).ColumnRuleInsetJunctionEnd;
end;

procedure TComputedStyle.SetColumnRuleInsetJunctionEnd(const Value: TLength);
begin
  PStyleItemsData(ForWriting(TStyleGroupID.kItems)).ColumnRuleInsetJunctionEnd := Value;
end;

function TComputedStyle.ColumnRuleInsetJunctionStart: TLength;
begin
  Result := PStyleItemsData(FGroups[TStyleGroupID.kItems].Data).ColumnRuleInsetJunctionStart;
end;

procedure TComputedStyle.SetColumnRuleInsetJunctionStart(const Value: TLength);
begin
  PStyleItemsData(ForWriting(TStyleGroupID.kItems)).ColumnRuleInsetJunctionStart := Value;
end;

function TComputedStyle.ColumnRuleStyle: TCSSValue;
begin
  Result := PStyleItemsData(FGroups[TStyleGroupID.kItems].Data).ColumnRuleStyle;
end;

procedure TComputedStyle.SetColumnRuleStyle(Value: TCSSValue);
begin
  PStyleItemsData(ForWriting(TStyleGroupID.kItems)).ColumnRuleStyle := Value;
end;

function TComputedStyle.ColumnRuleVisibilityItems: TCSSValueID;
begin
  Result := PStyleItemsData(FGroups[TStyleGroupID.kItems].Data).ColumnRuleVisibilityItems;
end;

procedure TComputedStyle.SetColumnRuleVisibilityItems(Value: TCSSValueID);
begin
  PStyleItemsData(ForWriting(TStyleGroupID.kItems)).ColumnRuleVisibilityItems := Value;
end;

function TComputedStyle.ColumnRuleWidth: TCSSValue;
begin
  Result := PStyleItemsData(FGroups[TStyleGroupID.kItems].Data).ColumnRuleWidth;
end;

procedure TComputedStyle.SetColumnRuleWidth(Value: TCSSValue);
begin
  PStyleItemsData(ForWriting(TStyleGroupID.kItems)).ColumnRuleWidth := Value;
end;

function TComputedStyle.ColumnSpan: TCSSValueID;
begin
  Result := PStyleItemsData(FGroups[TStyleGroupID.kItems].Data).ColumnSpan;
end;

procedure TComputedStyle.SetColumnSpan(Value: TCSSValueID);
begin
  PStyleItemsData(ForWriting(TStyleGroupID.kItems)).ColumnSpan := Value;
end;

function TComputedStyle.ColumnWidth: TCSSValue;
begin
  Result := PStyleItemsData(FGroups[TStyleGroupID.kItems].Data).ColumnWidth;
end;

procedure TComputedStyle.SetColumnWidth(Value: TCSSValue);
begin
  PStyleItemsData(ForWriting(TStyleGroupID.kItems)).ColumnWidth := Value;
end;

function TComputedStyle.ColumnWrap: TCSSValueID;
begin
  Result := PStyleItemsData(FGroups[TStyleGroupID.kItems].Data).ColumnWrap;
end;

procedure TComputedStyle.SetColumnWrap(Value: TCSSValueID);
begin
  PStyleItemsData(ForWriting(TStyleGroupID.kItems)).ColumnWrap := Value;
end;

function TComputedStyle.FlexBasis: TLength;
begin
  Result := PStyleItemsData(FGroups[TStyleGroupID.kItems].Data).FlexBasis;
end;

procedure TComputedStyle.SetFlexBasis(const Value: TLength);
begin
  PStyleItemsData(ForWriting(TStyleGroupID.kItems)).FlexBasis := Value;
end;

function TComputedStyle.FlexDirection: TCSSValueID;
begin
  Result := PStyleItemsData(FGroups[TStyleGroupID.kItems].Data).FlexDirection;
end;

procedure TComputedStyle.SetFlexDirection(Value: TCSSValueID);
begin
  PStyleItemsData(ForWriting(TStyleGroupID.kItems)).FlexDirection := Value;
end;

function TComputedStyle.FlexGrow: Single;
begin
  Result := PStyleItemsData(FGroups[TStyleGroupID.kItems].Data).FlexGrow;
end;

procedure TComputedStyle.SetFlexGrow(Value: Single);
begin
  PStyleItemsData(ForWriting(TStyleGroupID.kItems)).FlexGrow := Value;
end;

function TComputedStyle.FlexLineCount: LongInt;
begin
  Result := PStyleItemsData(FGroups[TStyleGroupID.kItems].Data).FlexLineCount;
end;

procedure TComputedStyle.SetFlexLineCount(Value: LongInt);
begin
  PStyleItemsData(ForWriting(TStyleGroupID.kItems)).FlexLineCount := Value;
end;

function TComputedStyle.FlexShrink: Single;
begin
  Result := PStyleItemsData(FGroups[TStyleGroupID.kItems].Data).FlexShrink;
end;

procedure TComputedStyle.SetFlexShrink(Value: Single);
begin
  PStyleItemsData(ForWriting(TStyleGroupID.kItems)).FlexShrink := Value;
end;

function TComputedStyle.FlexWrap: TCSSValue;
begin
  Result := PStyleItemsData(FGroups[TStyleGroupID.kItems].Data).FlexWrap;
end;

procedure TComputedStyle.SetFlexWrap(Value: TCSSValue);
begin
  PStyleItemsData(ForWriting(TStyleGroupID.kItems)).FlexWrap := Value;
end;

function TComputedStyle.GridAutoColumns: TCSSValue;
begin
  Result := PStyleItemsData(FGroups[TStyleGroupID.kItems].Data).GridAutoColumns;
end;

procedure TComputedStyle.SetGridAutoColumns(Value: TCSSValue);
begin
  PStyleItemsData(ForWriting(TStyleGroupID.kItems)).GridAutoColumns := Value;
end;

function TComputedStyle.GridAutoFlow: TCSSValue;
begin
  Result := PStyleItemsData(FGroups[TStyleGroupID.kItems].Data).GridAutoFlow;
end;

procedure TComputedStyle.SetGridAutoFlow(Value: TCSSValue);
begin
  PStyleItemsData(ForWriting(TStyleGroupID.kItems)).GridAutoFlow := Value;
end;

function TComputedStyle.GridAutoRows: TCSSValue;
begin
  Result := PStyleItemsData(FGroups[TStyleGroupID.kItems].Data).GridAutoRows;
end;

procedure TComputedStyle.SetGridAutoRows(Value: TCSSValue);
begin
  PStyleItemsData(ForWriting(TStyleGroupID.kItems)).GridAutoRows := Value;
end;

function TComputedStyle.GridColumnEnd: TCSSValue;
begin
  Result := PStyleItemsData(FGroups[TStyleGroupID.kItems].Data).GridColumnEnd;
end;

procedure TComputedStyle.SetGridColumnEnd(Value: TCSSValue);
begin
  PStyleItemsData(ForWriting(TStyleGroupID.kItems)).GridColumnEnd := Value;
end;

function TComputedStyle.GridColumnStart: TCSSValue;
begin
  Result := PStyleItemsData(FGroups[TStyleGroupID.kItems].Data).GridColumnStart;
end;

procedure TComputedStyle.SetGridColumnStart(Value: TCSSValue);
begin
  PStyleItemsData(ForWriting(TStyleGroupID.kItems)).GridColumnStart := Value;
end;

function TComputedStyle.GridRowEnd: TCSSValue;
begin
  Result := PStyleItemsData(FGroups[TStyleGroupID.kItems].Data).GridRowEnd;
end;

procedure TComputedStyle.SetGridRowEnd(Value: TCSSValue);
begin
  PStyleItemsData(ForWriting(TStyleGroupID.kItems)).GridRowEnd := Value;
end;

function TComputedStyle.GridRowStart: TCSSValue;
begin
  Result := PStyleItemsData(FGroups[TStyleGroupID.kItems].Data).GridRowStart;
end;

procedure TComputedStyle.SetGridRowStart(Value: TCSSValue);
begin
  PStyleItemsData(ForWriting(TStyleGroupID.kItems)).GridRowStart := Value;
end;

function TComputedStyle.GridTemplateAreas: TCSSValue;
begin
  Result := PStyleItemsData(FGroups[TStyleGroupID.kItems].Data).GridTemplateAreas;
end;

procedure TComputedStyle.SetGridTemplateAreas(Value: TCSSValue);
begin
  PStyleItemsData(ForWriting(TStyleGroupID.kItems)).GridTemplateAreas := Value;
end;

function TComputedStyle.GridTemplateColumns: TCSSValue;
begin
  Result := PStyleItemsData(FGroups[TStyleGroupID.kItems].Data).GridTemplateColumns;
end;

procedure TComputedStyle.SetGridTemplateColumns(Value: TCSSValue);
begin
  PStyleItemsData(ForWriting(TStyleGroupID.kItems)).GridTemplateColumns := Value;
end;

function TComputedStyle.GridTemplateRows: TCSSValue;
begin
  Result := PStyleItemsData(FGroups[TStyleGroupID.kItems].Data).GridTemplateRows;
end;

procedure TComputedStyle.SetGridTemplateRows(Value: TCSSValue);
begin
  PStyleItemsData(ForWriting(TStyleGroupID.kItems)).GridTemplateRows := Value;
end;

function TComputedStyle.JustifyContent: TCSSValue;
begin
  Result := PStyleItemsData(FGroups[TStyleGroupID.kItems].Data).JustifyContent;
end;

procedure TComputedStyle.SetJustifyContent(Value: TCSSValue);
begin
  PStyleItemsData(ForWriting(TStyleGroupID.kItems)).JustifyContent := Value;
end;

function TComputedStyle.JustifyItems: TCSSValue;
begin
  Result := PStyleItemsData(FGroups[TStyleGroupID.kItems].Data).JustifyItems;
end;

procedure TComputedStyle.SetJustifyItems(Value: TCSSValue);
begin
  PStyleItemsData(ForWriting(TStyleGroupID.kItems)).JustifyItems := Value;
end;

function TComputedStyle.JustifySelf: TCSSValue;
begin
  Result := PStyleItemsData(FGroups[TStyleGroupID.kItems].Data).JustifySelf;
end;

procedure TComputedStyle.SetJustifySelf(Value: TCSSValue);
begin
  PStyleItemsData(ForWriting(TStyleGroupID.kItems)).JustifySelf := Value;
end;

function TComputedStyle.Order: LongInt;
begin
  Result := PStyleItemsData(FGroups[TStyleGroupID.kItems].Data).Order;
end;

procedure TComputedStyle.SetOrder(Value: LongInt);
begin
  PStyleItemsData(ForWriting(TStyleGroupID.kItems)).Order := Value;
end;

function TComputedStyle.RowGap: TLength;
begin
  Result := PStyleItemsData(FGroups[TStyleGroupID.kItems].Data).RowGap;
end;

procedure TComputedStyle.SetRowGap(const Value: TLength);
begin
  PStyleItemsData(ForWriting(TStyleGroupID.kItems)).RowGap := Value;
end;

function TComputedStyle.RowRuleBreak: TCSSValueID;
begin
  Result := PStyleItemsData(FGroups[TStyleGroupID.kItems].Data).RowRuleBreak;
end;

procedure TComputedStyle.SetRowRuleBreak(Value: TCSSValueID);
begin
  PStyleItemsData(ForWriting(TStyleGroupID.kItems)).RowRuleBreak := Value;
end;

function TComputedStyle.RowRuleColor: TCSSValue;
begin
  Result := PStyleItemsData(FGroups[TStyleGroupID.kItems].Data).RowRuleColor;
end;

procedure TComputedStyle.SetRowRuleColor(Value: TCSSValue);
begin
  PStyleItemsData(ForWriting(TStyleGroupID.kItems)).RowRuleColor := Value;
end;

function TComputedStyle.RowRuleInsetCapEnd: TLength;
begin
  Result := PStyleItemsData(FGroups[TStyleGroupID.kItems].Data).RowRuleInsetCapEnd;
end;

procedure TComputedStyle.SetRowRuleInsetCapEnd(const Value: TLength);
begin
  PStyleItemsData(ForWriting(TStyleGroupID.kItems)).RowRuleInsetCapEnd := Value;
end;

function TComputedStyle.RowRuleInsetCapStart: TLength;
begin
  Result := PStyleItemsData(FGroups[TStyleGroupID.kItems].Data).RowRuleInsetCapStart;
end;

procedure TComputedStyle.SetRowRuleInsetCapStart(const Value: TLength);
begin
  PStyleItemsData(ForWriting(TStyleGroupID.kItems)).RowRuleInsetCapStart := Value;
end;

function TComputedStyle.RowRuleInsetJunctionEnd: TLength;
begin
  Result := PStyleItemsData(FGroups[TStyleGroupID.kItems].Data).RowRuleInsetJunctionEnd;
end;

procedure TComputedStyle.SetRowRuleInsetJunctionEnd(const Value: TLength);
begin
  PStyleItemsData(ForWriting(TStyleGroupID.kItems)).RowRuleInsetJunctionEnd := Value;
end;

function TComputedStyle.RowRuleInsetJunctionStart: TLength;
begin
  Result := PStyleItemsData(FGroups[TStyleGroupID.kItems].Data).RowRuleInsetJunctionStart;
end;

procedure TComputedStyle.SetRowRuleInsetJunctionStart(const Value: TLength);
begin
  PStyleItemsData(ForWriting(TStyleGroupID.kItems)).RowRuleInsetJunctionStart := Value;
end;

function TComputedStyle.RowRuleStyle: TCSSValue;
begin
  Result := PStyleItemsData(FGroups[TStyleGroupID.kItems].Data).RowRuleStyle;
end;

procedure TComputedStyle.SetRowRuleStyle(Value: TCSSValue);
begin
  PStyleItemsData(ForWriting(TStyleGroupID.kItems)).RowRuleStyle := Value;
end;

function TComputedStyle.RowRuleVisibilityItems: TCSSValueID;
begin
  Result := PStyleItemsData(FGroups[TStyleGroupID.kItems].Data).RowRuleVisibilityItems;
end;

procedure TComputedStyle.SetRowRuleVisibilityItems(Value: TCSSValueID);
begin
  PStyleItemsData(ForWriting(TStyleGroupID.kItems)).RowRuleVisibilityItems := Value;
end;

function TComputedStyle.RowRuleWidth: TCSSValue;
begin
  Result := PStyleItemsData(FGroups[TStyleGroupID.kItems].Data).RowRuleWidth;
end;

procedure TComputedStyle.SetRowRuleWidth(Value: TCSSValue);
begin
  PStyleItemsData(ForWriting(TStyleGroupID.kItems)).RowRuleWidth := Value;
end;

function TComputedStyle.WebkitBoxAlign: TCSSValueID;
begin
  Result := PStyleItemsData(FGroups[TStyleGroupID.kItems].Data).WebkitBoxAlign;
end;

procedure TComputedStyle.SetWebkitBoxAlign(Value: TCSSValueID);
begin
  PStyleItemsData(ForWriting(TStyleGroupID.kItems)).WebkitBoxAlign := Value;
end;

function TComputedStyle.WebkitBoxDirection: TCSSValueID;
begin
  Result := PStyleItemsData(FGroups[TStyleGroupID.kItems].Data).WebkitBoxDirection;
end;

procedure TComputedStyle.SetWebkitBoxDirection(Value: TCSSValueID);
begin
  PStyleItemsData(ForWriting(TStyleGroupID.kItems)).WebkitBoxDirection := Value;
end;

function TComputedStyle.WebkitBoxFlex: Single;
begin
  Result := PStyleItemsData(FGroups[TStyleGroupID.kItems].Data).WebkitBoxFlex;
end;

procedure TComputedStyle.SetWebkitBoxFlex(Value: Single);
begin
  PStyleItemsData(ForWriting(TStyleGroupID.kItems)).WebkitBoxFlex := Value;
end;

function TComputedStyle.WebkitBoxOrdinalGroup: LongInt;
begin
  Result := PStyleItemsData(FGroups[TStyleGroupID.kItems].Data).WebkitBoxOrdinalGroup;
end;

procedure TComputedStyle.SetWebkitBoxOrdinalGroup(Value: LongInt);
begin
  PStyleItemsData(ForWriting(TStyleGroupID.kItems)).WebkitBoxOrdinalGroup := Value;
end;

function TComputedStyle.WebkitBoxOrient: TCSSValueID;
begin
  Result := PStyleItemsData(FGroups[TStyleGroupID.kItems].Data).WebkitBoxOrient;
end;

procedure TComputedStyle.SetWebkitBoxOrient(Value: TCSSValueID);
begin
  PStyleItemsData(ForWriting(TStyleGroupID.kItems)).WebkitBoxOrient := Value;
end;

function TComputedStyle.WebkitBoxPack: TCSSValueID;
begin
  Result := PStyleItemsData(FGroups[TStyleGroupID.kItems].Data).WebkitBoxPack;
end;

procedure TComputedStyle.SetWebkitBoxPack(Value: TCSSValueID);
begin
  PStyleItemsData(ForWriting(TStyleGroupID.kItems)).WebkitBoxPack := Value;
end;

function TComputedStyle.WebkitBoxReflect: TCSSValue;
begin
  Result := PStyleItemsData(FGroups[TStyleGroupID.kItems].Data).WebkitBoxReflect;
end;

procedure TComputedStyle.SetWebkitBoxReflect(Value: TCSSValue);
begin
  PStyleItemsData(ForWriting(TStyleGroupID.kItems)).WebkitBoxReflect := Value;
end;

function TComputedStyle.PositionAnchor: TCSSValue;
begin
  Result := PStyleRareData(FGroups[TStyleGroupID.kRare].Data).PositionAnchor;
end;

procedure TComputedStyle.SetPositionAnchor(Value: TCSSValue);
begin
  PStyleRareData(ForWriting(TStyleGroupID.kRare)).PositionAnchor := Value;
end;

function TComputedStyle.Appearance: TCSSValueID;
begin
  Result := PStyleRareData(FGroups[TStyleGroupID.kRare].Data).Appearance;
end;

procedure TComputedStyle.SetAppearance(Value: TCSSValueID);
begin
  PStyleRareData(ForWriting(TStyleGroupID.kRare)).Appearance := Value;
end;

function TComputedStyle.PositionArea: TCSSValue;
begin
  Result := PStyleRareData(FGroups[TStyleGroupID.kRare].Data).PositionArea;
end;

procedure TComputedStyle.SetPositionArea(Value: TCSSValue);
begin
  PStyleRareData(ForWriting(TStyleGroupID.kRare)).PositionArea := Value;
end;

function TComputedStyle.Zoom: Single;
begin
  Result := PStyleRareData(FGroups[TStyleGroupID.kRare].Data).Zoom;
end;

procedure TComputedStyle.SetZoom(Value: Single);
begin
  PStyleRareData(ForWriting(TStyleGroupID.kRare)).Zoom := Value;
end;

function TComputedStyle.AnchorName: TCSSValue;
begin
  Result := PStyleRareData(FGroups[TStyleGroupID.kRare].Data).AnchorName;
end;

procedure TComputedStyle.SetAnchorName(Value: TCSSValue);
begin
  PStyleRareData(ForWriting(TStyleGroupID.kRare)).AnchorName := Value;
end;

function TComputedStyle.AnchorScope: TCSSValue;
begin
  Result := PStyleRareData(FGroups[TStyleGroupID.kRare].Data).AnchorScope;
end;

procedure TComputedStyle.SetAnchorScope(Value: TCSSValue);
begin
  PStyleRareData(ForWriting(TStyleGroupID.kRare)).AnchorScope := Value;
end;

function TComputedStyle.AppRegion: TCSSValueID;
begin
  Result := PStyleRareData(FGroups[TStyleGroupID.kRare].Data).AppRegion;
end;

procedure TComputedStyle.SetAppRegion(Value: TCSSValueID);
begin
  PStyleRareData(ForWriting(TStyleGroupID.kRare)).AppRegion := Value;
end;

function TComputedStyle.BackdropFilter: TCSSValue;
begin
  Result := PStyleRareData(FGroups[TStyleGroupID.kRare].Data).BackdropFilter;
end;

procedure TComputedStyle.SetBackdropFilter(Value: TCSSValue);
begin
  PStyleRareData(ForWriting(TStyleGroupID.kRare)).BackdropFilter := Value;
end;

function TComputedStyle.BackfaceVisibility: TCSSValueID;
begin
  Result := PStyleRareData(FGroups[TStyleGroupID.kRare].Data).BackfaceVisibility;
end;

procedure TComputedStyle.SetBackfaceVisibility(Value: TCSSValueID);
begin
  PStyleRareData(ForWriting(TStyleGroupID.kRare)).BackfaceVisibility := Value;
end;

function TComputedStyle.BorderShape: TCSSValue;
begin
  Result := PStyleRareData(FGroups[TStyleGroupID.kRare].Data).BorderShape;
end;

procedure TComputedStyle.SetBorderShape(Value: TCSSValue);
begin
  PStyleRareData(ForWriting(TStyleGroupID.kRare)).BorderShape := Value;
end;

function TComputedStyle.BoxShadow: TCSSValue;
begin
  Result := PStyleRareData(FGroups[TStyleGroupID.kRare].Data).BoxShadow;
end;

procedure TComputedStyle.SetBoxShadow(Value: TCSSValue);
begin
  PStyleRareData(ForWriting(TStyleGroupID.kRare)).BoxShadow := Value;
end;

function TComputedStyle.BreakAfter: TCSSValueID;
begin
  Result := PStyleRareData(FGroups[TStyleGroupID.kRare].Data).BreakAfter;
end;

procedure TComputedStyle.SetBreakAfter(Value: TCSSValueID);
begin
  PStyleRareData(ForWriting(TStyleGroupID.kRare)).BreakAfter := Value;
end;

function TComputedStyle.BreakBefore: TCSSValueID;
begin
  Result := PStyleRareData(FGroups[TStyleGroupID.kRare].Data).BreakBefore;
end;

procedure TComputedStyle.SetBreakBefore(Value: TCSSValueID);
begin
  PStyleRareData(ForWriting(TStyleGroupID.kRare)).BreakBefore := Value;
end;

function TComputedStyle.BreakInside: TCSSValueID;
begin
  Result := PStyleRareData(FGroups[TStyleGroupID.kRare].Data).BreakInside;
end;

procedure TComputedStyle.SetBreakInside(Value: TCSSValueID);
begin
  PStyleRareData(ForWriting(TStyleGroupID.kRare)).BreakInside := Value;
end;

function TComputedStyle.Clip: TCSSValue;
begin
  Result := PStyleRareData(FGroups[TStyleGroupID.kRare].Data).Clip;
end;

procedure TComputedStyle.SetClip(Value: TCSSValue);
begin
  PStyleRareData(ForWriting(TStyleGroupID.kRare)).Clip := Value;
end;

function TComputedStyle.ClipPath: TCSSValue;
begin
  Result := PStyleRareData(FGroups[TStyleGroupID.kRare].Data).ClipPath;
end;

procedure TComputedStyle.SetClipPath(Value: TCSSValue);
begin
  PStyleRareData(ForWriting(TStyleGroupID.kRare)).ClipPath := Value;
end;

function TComputedStyle.Contain: TCSSValue;
begin
  Result := PStyleRareData(FGroups[TStyleGroupID.kRare].Data).Contain;
end;

procedure TComputedStyle.SetContain(Value: TCSSValue);
begin
  PStyleRareData(ForWriting(TStyleGroupID.kRare)).Contain := Value;
end;

function TComputedStyle.ContainerName: TCSSValue;
begin
  Result := PStyleRareData(FGroups[TStyleGroupID.kRare].Data).ContainerName;
end;

procedure TComputedStyle.SetContainerName(Value: TCSSValue);
begin
  PStyleRareData(ForWriting(TStyleGroupID.kRare)).ContainerName := Value;
end;

function TComputedStyle.ContainerType: TCSSValue;
begin
  Result := PStyleRareData(FGroups[TStyleGroupID.kRare].Data).ContainerType;
end;

procedure TComputedStyle.SetContainerType(Value: TCSSValue);
begin
  PStyleRareData(ForWriting(TStyleGroupID.kRare)).ContainerType := Value;
end;

function TComputedStyle.Content: TCSSValue;
begin
  Result := PStyleRareData(FGroups[TStyleGroupID.kRare].Data).Content;
end;

procedure TComputedStyle.SetContent(Value: TCSSValue);
begin
  PStyleRareData(ForWriting(TStyleGroupID.kRare)).Content := Value;
end;

function TComputedStyle.FieldSizing: TCSSValueID;
begin
  Result := PStyleRareData(FGroups[TStyleGroupID.kRare].Data).FieldSizing;
end;

procedure TComputedStyle.SetFieldSizing(Value: TCSSValueID);
begin
  PStyleRareData(ForWriting(TStyleGroupID.kRare)).FieldSizing := Value;
end;

function TComputedStyle.Filter: TCSSValue;
begin
  Result := PStyleRareData(FGroups[TStyleGroupID.kRare].Data).Filter;
end;

procedure TComputedStyle.SetFilter(Value: TCSSValue);
begin
  PStyleRareData(ForWriting(TStyleGroupID.kRare)).Filter := Value;
end;

function TComputedStyle.InitialLetter: TCSSValue;
begin
  Result := PStyleRareData(FGroups[TStyleGroupID.kRare].Data).InitialLetter;
end;

procedure TComputedStyle.SetInitialLetter(Value: TCSSValue);
begin
  PStyleRareData(ForWriting(TStyleGroupID.kRare)).InitialLetter := Value;
end;

function TComputedStyle.InternalAlignContentBlock: TCSSValueID;
begin
  Result := PStyleRareData(FGroups[TStyleGroupID.kRare].Data).InternalAlignContentBlock;
end;

procedure TComputedStyle.SetInternalAlignContentBlock(Value: TCSSValueID);
begin
  PStyleRareData(ForWriting(TStyleGroupID.kRare)).InternalAlignContentBlock := Value;
end;

function TComputedStyle.Isolation: TCSSValueID;
begin
  Result := PStyleRareData(FGroups[TStyleGroupID.kRare].Data).Isolation;
end;

procedure TComputedStyle.SetIsolation(Value: TCSSValueID);
begin
  PStyleRareData(ForWriting(TStyleGroupID.kRare)).Isolation := Value;
end;

function TComputedStyle.MixBlendMode: TCSSValueID;
begin
  Result := PStyleRareData(FGroups[TStyleGroupID.kRare].Data).MixBlendMode;
end;

procedure TComputedStyle.SetMixBlendMode(Value: TCSSValueID);
begin
  PStyleRareData(ForWriting(TStyleGroupID.kRare)).MixBlendMode := Value;
end;

function TComputedStyle.ObjectFit: TCSSValueID;
begin
  Result := PStyleRareData(FGroups[TStyleGroupID.kRare].Data).ObjectFit;
end;

procedure TComputedStyle.SetObjectFit(Value: TCSSValueID);
begin
  PStyleRareData(ForWriting(TStyleGroupID.kRare)).ObjectFit := Value;
end;

function TComputedStyle.ObjectPosition: TCSSValue;
begin
  Result := PStyleRareData(FGroups[TStyleGroupID.kRare].Data).ObjectPosition;
end;

procedure TComputedStyle.SetObjectPosition(Value: TCSSValue);
begin
  PStyleRareData(ForWriting(TStyleGroupID.kRare)).ObjectPosition := Value;
end;

function TComputedStyle.ObjectViewBox: TCSSValue;
begin
  Result := PStyleRareData(FGroups[TStyleGroupID.kRare].Data).ObjectViewBox;
end;

procedure TComputedStyle.SetObjectViewBox(Value: TCSSValue);
begin
  PStyleRareData(ForWriting(TStyleGroupID.kRare)).ObjectViewBox := Value;
end;

function TComputedStyle.Opacity: Single;
begin
  Result := PStyleRareData(FGroups[TStyleGroupID.kRare].Data).Opacity;
end;

procedure TComputedStyle.SetOpacity(Value: Single);
begin
  PStyleRareData(ForWriting(TStyleGroupID.kRare)).Opacity := Value;
end;

function TComputedStyle.OutlineColor: TCSSValue;
begin
  Result := PStyleRareData(FGroups[TStyleGroupID.kRare].Data).OutlineColor;
end;

procedure TComputedStyle.SetOutlineColor(Value: TCSSValue);
begin
  PStyleRareData(ForWriting(TStyleGroupID.kRare)).OutlineColor := Value;
end;

function TComputedStyle.OutlineOffset: Single;
begin
  Result := PStyleRareData(FGroups[TStyleGroupID.kRare].Data).OutlineOffset;
end;

procedure TComputedStyle.SetOutlineOffset(Value: Single);
begin
  PStyleRareData(ForWriting(TStyleGroupID.kRare)).OutlineOffset := Value;
end;

function TComputedStyle.OutlineStyle: TCSSValueID;
begin
  Result := PStyleRareData(FGroups[TStyleGroupID.kRare].Data).OutlineStyle;
end;

procedure TComputedStyle.SetOutlineStyle(Value: TCSSValueID);
begin
  PStyleRareData(ForWriting(TStyleGroupID.kRare)).OutlineStyle := Value;
end;

function TComputedStyle.OutlineWidth: Single;
begin
  Result := PStyleRareData(FGroups[TStyleGroupID.kRare].Data).OutlineWidth;
end;

procedure TComputedStyle.SetOutlineWidth(Value: Single);
begin
  PStyleRareData(ForWriting(TStyleGroupID.kRare)).OutlineWidth := Value;
end;

function TComputedStyle.Overlay: TCSSValueID;
begin
  Result := PStyleRareData(FGroups[TStyleGroupID.kRare].Data).Overlay;
end;

procedure TComputedStyle.SetOverlay(Value: TCSSValueID);
begin
  PStyleRareData(ForWriting(TStyleGroupID.kRare)).Overlay := Value;
end;

function TComputedStyle.OverscrollBehaviorX: TCSSValueID;
begin
  Result := PStyleRareData(FGroups[TStyleGroupID.kRare].Data).OverscrollBehaviorX;
end;

procedure TComputedStyle.SetOverscrollBehaviorX(Value: TCSSValueID);
begin
  PStyleRareData(ForWriting(TStyleGroupID.kRare)).OverscrollBehaviorX := Value;
end;

function TComputedStyle.OverscrollBehaviorY: TCSSValueID;
begin
  Result := PStyleRareData(FGroups[TStyleGroupID.kRare].Data).OverscrollBehaviorY;
end;

procedure TComputedStyle.SetOverscrollBehaviorY(Value: TCSSValueID);
begin
  PStyleRareData(ForWriting(TStyleGroupID.kRare)).OverscrollBehaviorY := Value;
end;

function TComputedStyle.Page: TCSSValue;
begin
  Result := PStyleRareData(FGroups[TStyleGroupID.kRare].Data).Page;
end;

procedure TComputedStyle.SetPage(Value: TCSSValue);
begin
  PStyleRareData(ForWriting(TStyleGroupID.kRare)).Page := Value;
end;

function TComputedStyle.PageMarginSafety: TCSSValueID;
begin
  Result := PStyleRareData(FGroups[TStyleGroupID.kRare].Data).PageMarginSafety;
end;

procedure TComputedStyle.SetPageMarginSafety(Value: TCSSValueID);
begin
  PStyleRareData(ForWriting(TStyleGroupID.kRare)).PageMarginSafety := Value;
end;

function TComputedStyle.PageOrientation: TCSSValueID;
begin
  Result := PStyleRareData(FGroups[TStyleGroupID.kRare].Data).PageOrientation;
end;

procedure TComputedStyle.SetPageOrientation(Value: TCSSValueID);
begin
  PStyleRareData(ForWriting(TStyleGroupID.kRare)).PageOrientation := Value;
end;

function TComputedStyle.Perspective: TCSSValue;
begin
  Result := PStyleRareData(FGroups[TStyleGroupID.kRare].Data).Perspective;
end;

procedure TComputedStyle.SetPerspective(Value: TCSSValue);
begin
  PStyleRareData(ForWriting(TStyleGroupID.kRare)).Perspective := Value;
end;

function TComputedStyle.PerspectiveOrigin: TCSSValue;
begin
  Result := PStyleRareData(FGroups[TStyleGroupID.kRare].Data).PerspectiveOrigin;
end;

procedure TComputedStyle.SetPerspectiveOrigin(Value: TCSSValue);
begin
  PStyleRareData(ForWriting(TStyleGroupID.kRare)).PerspectiveOrigin := Value;
end;

function TComputedStyle.PositionTryFallbacks: TCSSValue;
begin
  Result := PStyleRareData(FGroups[TStyleGroupID.kRare].Data).PositionTryFallbacks;
end;

procedure TComputedStyle.SetPositionTryFallbacks(Value: TCSSValue);
begin
  PStyleRareData(ForWriting(TStyleGroupID.kRare)).PositionTryFallbacks := Value;
end;

function TComputedStyle.PositionTryOrder: TCSSValueID;
begin
  Result := PStyleRareData(FGroups[TStyleGroupID.kRare].Data).PositionTryOrder;
end;

procedure TComputedStyle.SetPositionTryOrder(Value: TCSSValueID);
begin
  PStyleRareData(ForWriting(TStyleGroupID.kRare)).PositionTryOrder := Value;
end;

function TComputedStyle.PositionVisibility: TCSSValue;
begin
  Result := PStyleRareData(FGroups[TStyleGroupID.kRare].Data).PositionVisibility;
end;

procedure TComputedStyle.SetPositionVisibility(Value: TCSSValue);
begin
  PStyleRareData(ForWriting(TStyleGroupID.kRare)).PositionVisibility := Value;
end;

function TComputedStyle.ReadingFlow: TCSSValueID;
begin
  Result := PStyleRareData(FGroups[TStyleGroupID.kRare].Data).ReadingFlow;
end;

procedure TComputedStyle.SetReadingFlow(Value: TCSSValueID);
begin
  PStyleRareData(ForWriting(TStyleGroupID.kRare)).ReadingFlow := Value;
end;

function TComputedStyle.ReadingOrder: LongInt;
begin
  Result := PStyleRareData(FGroups[TStyleGroupID.kRare].Data).ReadingOrder;
end;

procedure TComputedStyle.SetReadingOrder(Value: LongInt);
begin
  PStyleRareData(ForWriting(TStyleGroupID.kRare)).ReadingOrder := Value;
end;

function TComputedStyle.Resize: TCSSValueID;
begin
  Result := PStyleRareData(FGroups[TStyleGroupID.kRare].Data).Resize;
end;

procedure TComputedStyle.SetResize(Value: TCSSValueID);
begin
  PStyleRareData(ForWriting(TStyleGroupID.kRare)).Resize := Value;
end;

function TComputedStyle.Rotate: TCSSValue;
begin
  Result := PStyleRareData(FGroups[TStyleGroupID.kRare].Data).Rotate;
end;

procedure TComputedStyle.SetRotate(Value: TCSSValue);
begin
  PStyleRareData(ForWriting(TStyleGroupID.kRare)).Rotate := Value;
end;

function TComputedStyle.RuleOverlap: TCSSValueID;
begin
  Result := PStyleRareData(FGroups[TStyleGroupID.kRare].Data).RuleOverlap;
end;

procedure TComputedStyle.SetRuleOverlap(Value: TCSSValueID);
begin
  PStyleRareData(ForWriting(TStyleGroupID.kRare)).RuleOverlap := Value;
end;

function TComputedStyle.Scale: TCSSValue;
begin
  Result := PStyleRareData(FGroups[TStyleGroupID.kRare].Data).Scale;
end;

procedure TComputedStyle.SetScale(Value: TCSSValue);
begin
  PStyleRareData(ForWriting(TStyleGroupID.kRare)).Scale := Value;
end;

function TComputedStyle.ScrollbarGutter: TCSSValue;
begin
  Result := PStyleRareData(FGroups[TStyleGroupID.kRare].Data).ScrollbarGutter;
end;

procedure TComputedStyle.SetScrollbarGutter(Value: TCSSValue);
begin
  PStyleRareData(ForWriting(TStyleGroupID.kRare)).ScrollbarGutter := Value;
end;

function TComputedStyle.ScrollbarWidth: TCSSValueID;
begin
  Result := PStyleRareData(FGroups[TStyleGroupID.kRare].Data).ScrollbarWidth;
end;

procedure TComputedStyle.SetScrollbarWidth(Value: TCSSValueID);
begin
  PStyleRareData(ForWriting(TStyleGroupID.kRare)).ScrollbarWidth := Value;
end;

function TComputedStyle.ShapeImageThreshold: Single;
begin
  Result := PStyleRareData(FGroups[TStyleGroupID.kRare].Data).ShapeImageThreshold;
end;

procedure TComputedStyle.SetShapeImageThreshold(Value: Single);
begin
  PStyleRareData(ForWriting(TStyleGroupID.kRare)).ShapeImageThreshold := Value;
end;

function TComputedStyle.ShapeMargin: TLength;
begin
  Result := PStyleRareData(FGroups[TStyleGroupID.kRare].Data).ShapeMargin;
end;

procedure TComputedStyle.SetShapeMargin(const Value: TLength);
begin
  PStyleRareData(ForWriting(TStyleGroupID.kRare)).ShapeMargin := Value;
end;

function TComputedStyle.ShapeOutside: TCSSValue;
begin
  Result := PStyleRareData(FGroups[TStyleGroupID.kRare].Data).ShapeOutside;
end;

procedure TComputedStyle.SetShapeOutside(Value: TCSSValue);
begin
  PStyleRareData(ForWriting(TStyleGroupID.kRare)).ShapeOutside := Value;
end;

function TComputedStyle.TextDecorationColor: TCSSValue;
begin
  Result := PStyleRareData(FGroups[TStyleGroupID.kRare].Data).TextDecorationColor;
end;

procedure TComputedStyle.SetTextDecorationColor(Value: TCSSValue);
begin
  PStyleRareData(ForWriting(TStyleGroupID.kRare)).TextDecorationColor := Value;
end;

function TComputedStyle.TextDecorationLine: TCSSValue;
begin
  Result := PStyleRareData(FGroups[TStyleGroupID.kRare].Data).TextDecorationLine;
end;

procedure TComputedStyle.SetTextDecorationLine(Value: TCSSValue);
begin
  PStyleRareData(ForWriting(TStyleGroupID.kRare)).TextDecorationLine := Value;
end;

function TComputedStyle.TextDecorationStyle: TCSSValueID;
begin
  Result := PStyleRareData(FGroups[TStyleGroupID.kRare].Data).TextDecorationStyle;
end;

procedure TComputedStyle.SetTextDecorationStyle(Value: TCSSValueID);
begin
  PStyleRareData(ForWriting(TStyleGroupID.kRare)).TextDecorationStyle := Value;
end;

function TComputedStyle.TextDecorationThickness: TCSSValue;
begin
  Result := PStyleRareData(FGroups[TStyleGroupID.kRare].Data).TextDecorationThickness;
end;

procedure TComputedStyle.SetTextDecorationThickness(Value: TCSSValue);
begin
  PStyleRareData(ForWriting(TStyleGroupID.kRare)).TextDecorationThickness := Value;
end;

function TComputedStyle.TextOverflow: TCSSValue;
begin
  Result := PStyleRareData(FGroups[TStyleGroupID.kRare].Data).TextOverflow;
end;

procedure TComputedStyle.SetTextOverflow(Value: TCSSValue);
begin
  PStyleRareData(ForWriting(TStyleGroupID.kRare)).TextOverflow := Value;
end;

function TComputedStyle.TouchAction: TCSSValue;
begin
  Result := PStyleRareData(FGroups[TStyleGroupID.kRare].Data).TouchAction;
end;

procedure TComputedStyle.SetTouchAction(Value: TCSSValue);
begin
  PStyleRareData(ForWriting(TStyleGroupID.kRare)).TouchAction := Value;
end;

function TComputedStyle.Transform: TCSSValue;
begin
  Result := PStyleRareData(FGroups[TStyleGroupID.kRare].Data).Transform;
end;

procedure TComputedStyle.SetTransform(Value: TCSSValue);
begin
  PStyleRareData(ForWriting(TStyleGroupID.kRare)).Transform := Value;
end;

function TComputedStyle.TransformOrigin: TCSSValue;
begin
  Result := PStyleRareData(FGroups[TStyleGroupID.kRare].Data).TransformOrigin;
end;

procedure TComputedStyle.SetTransformOrigin(Value: TCSSValue);
begin
  PStyleRareData(ForWriting(TStyleGroupID.kRare)).TransformOrigin := Value;
end;

function TComputedStyle.TransformStyle: TCSSValueID;
begin
  Result := PStyleRareData(FGroups[TStyleGroupID.kRare].Data).TransformStyle;
end;

procedure TComputedStyle.SetTransformStyle(Value: TCSSValueID);
begin
  PStyleRareData(ForWriting(TStyleGroupID.kRare)).TransformStyle := Value;
end;

function TComputedStyle.Translate: TCSSValue;
begin
  Result := PStyleRareData(FGroups[TStyleGroupID.kRare].Data).Translate;
end;

procedure TComputedStyle.SetTranslate(Value: TCSSValue);
begin
  PStyleRareData(ForWriting(TStyleGroupID.kRare)).Translate := Value;
end;

function TComputedStyle.TriggerScope: TCSSValue;
begin
  Result := PStyleRareData(FGroups[TStyleGroupID.kRare].Data).TriggerScope;
end;

procedure TComputedStyle.SetTriggerScope(Value: TCSSValue);
begin
  PStyleRareData(ForWriting(TStyleGroupID.kRare)).TriggerScope := Value;
end;

function TComputedStyle.WebkitLineClamp: LongInt;
begin
  Result := PStyleRareData(FGroups[TStyleGroupID.kRare].Data).WebkitLineClamp;
end;

procedure TComputedStyle.SetWebkitLineClamp(Value: LongInt);
begin
  PStyleRareData(ForWriting(TStyleGroupID.kRare)).WebkitLineClamp := Value;
end;

function TComputedStyle.WebkitUserDrag: TCSSValueID;
begin
  Result := PStyleRareData(FGroups[TStyleGroupID.kRare].Data).WebkitUserDrag;
end;

procedure TComputedStyle.SetWebkitUserDrag(Value: TCSSValueID);
begin
  PStyleRareData(ForWriting(TStyleGroupID.kRare)).WebkitUserDrag := Value;
end;

function TComputedStyle.WillChange: TCSSValue;
begin
  Result := PStyleRareData(FGroups[TStyleGroupID.kRare].Data).WillChange;
end;

procedure TComputedStyle.SetWillChange(Value: TCSSValue);
begin
  PStyleRareData(ForWriting(TStyleGroupID.kRare)).WillChange := Value;
end;

function TComputedStyle.OutlineStyleIsAuto: Boolean;
begin
  Result := PStyleRareData(FGroups[TStyleGroupID.kRare].Data).OutlineStyleIsAuto;
end;

procedure TComputedStyle.SetOutlineStyleIsAuto(Value: Boolean);
begin
  PStyleRareData(ForWriting(TStyleGroupID.kRare)).OutlineStyleIsAuto := Value;
end;

function TComputedStyle.AnimationComposition: TCSSValue;
begin
  Result := PStyleMotionData(FGroups[TStyleGroupID.kMotion].Data).AnimationComposition;
end;

procedure TComputedStyle.SetAnimationComposition(Value: TCSSValue);
begin
  PStyleMotionData(ForWriting(TStyleGroupID.kMotion)).AnimationComposition := Value;
end;

function TComputedStyle.AnimationDelay: TCSSValue;
begin
  Result := PStyleMotionData(FGroups[TStyleGroupID.kMotion].Data).AnimationDelay;
end;

procedure TComputedStyle.SetAnimationDelay(Value: TCSSValue);
begin
  PStyleMotionData(ForWriting(TStyleGroupID.kMotion)).AnimationDelay := Value;
end;

function TComputedStyle.AnimationDirection: TCSSValue;
begin
  Result := PStyleMotionData(FGroups[TStyleGroupID.kMotion].Data).AnimationDirection;
end;

procedure TComputedStyle.SetAnimationDirection(Value: TCSSValue);
begin
  PStyleMotionData(ForWriting(TStyleGroupID.kMotion)).AnimationDirection := Value;
end;

function TComputedStyle.AnimationDuration: TCSSValue;
begin
  Result := PStyleMotionData(FGroups[TStyleGroupID.kMotion].Data).AnimationDuration;
end;

procedure TComputedStyle.SetAnimationDuration(Value: TCSSValue);
begin
  PStyleMotionData(ForWriting(TStyleGroupID.kMotion)).AnimationDuration := Value;
end;

function TComputedStyle.AnimationFillMode: TCSSValue;
begin
  Result := PStyleMotionData(FGroups[TStyleGroupID.kMotion].Data).AnimationFillMode;
end;

procedure TComputedStyle.SetAnimationFillMode(Value: TCSSValue);
begin
  PStyleMotionData(ForWriting(TStyleGroupID.kMotion)).AnimationFillMode := Value;
end;

function TComputedStyle.AnimationIterationCount: TCSSValue;
begin
  Result := PStyleMotionData(FGroups[TStyleGroupID.kMotion].Data).AnimationIterationCount;
end;

procedure TComputedStyle.SetAnimationIterationCount(Value: TCSSValue);
begin
  PStyleMotionData(ForWriting(TStyleGroupID.kMotion)).AnimationIterationCount := Value;
end;

function TComputedStyle.AnimationName: TCSSValue;
begin
  Result := PStyleMotionData(FGroups[TStyleGroupID.kMotion].Data).AnimationName;
end;

procedure TComputedStyle.SetAnimationName(Value: TCSSValue);
begin
  PStyleMotionData(ForWriting(TStyleGroupID.kMotion)).AnimationName := Value;
end;

function TComputedStyle.AnimationPlayState: TCSSValue;
begin
  Result := PStyleMotionData(FGroups[TStyleGroupID.kMotion].Data).AnimationPlayState;
end;

procedure TComputedStyle.SetAnimationPlayState(Value: TCSSValue);
begin
  PStyleMotionData(ForWriting(TStyleGroupID.kMotion)).AnimationPlayState := Value;
end;

function TComputedStyle.AnimationRangeEnd: TCSSValue;
begin
  Result := PStyleMotionData(FGroups[TStyleGroupID.kMotion].Data).AnimationRangeEnd;
end;

procedure TComputedStyle.SetAnimationRangeEnd(Value: TCSSValue);
begin
  PStyleMotionData(ForWriting(TStyleGroupID.kMotion)).AnimationRangeEnd := Value;
end;

function TComputedStyle.AnimationRangeStart: TCSSValue;
begin
  Result := PStyleMotionData(FGroups[TStyleGroupID.kMotion].Data).AnimationRangeStart;
end;

procedure TComputedStyle.SetAnimationRangeStart(Value: TCSSValue);
begin
  PStyleMotionData(ForWriting(TStyleGroupID.kMotion)).AnimationRangeStart := Value;
end;

function TComputedStyle.AnimationTimeline: TCSSValue;
begin
  Result := PStyleMotionData(FGroups[TStyleGroupID.kMotion].Data).AnimationTimeline;
end;

procedure TComputedStyle.SetAnimationTimeline(Value: TCSSValue);
begin
  PStyleMotionData(ForWriting(TStyleGroupID.kMotion)).AnimationTimeline := Value;
end;

function TComputedStyle.AnimationTimingFunction: TCSSValue;
begin
  Result := PStyleMotionData(FGroups[TStyleGroupID.kMotion].Data).AnimationTimingFunction;
end;

procedure TComputedStyle.SetAnimationTimingFunction(Value: TCSSValue);
begin
  PStyleMotionData(ForWriting(TStyleGroupID.kMotion)).AnimationTimingFunction := Value;
end;

function TComputedStyle.AnimationTrigger: TCSSValue;
begin
  Result := PStyleMotionData(FGroups[TStyleGroupID.kMotion].Data).AnimationTrigger;
end;

procedure TComputedStyle.SetAnimationTrigger(Value: TCSSValue);
begin
  PStyleMotionData(ForWriting(TStyleGroupID.kMotion)).AnimationTrigger := Value;
end;

function TComputedStyle.InterestDelayEnd: TCSSValue;
begin
  Result := PStyleMotionData(FGroups[TStyleGroupID.kMotion].Data).InterestDelayEnd;
end;

procedure TComputedStyle.SetInterestDelayEnd(Value: TCSSValue);
begin
  PStyleMotionData(ForWriting(TStyleGroupID.kMotion)).InterestDelayEnd := Value;
end;

function TComputedStyle.InterestDelayStart: TCSSValue;
begin
  Result := PStyleMotionData(FGroups[TStyleGroupID.kMotion].Data).InterestDelayStart;
end;

procedure TComputedStyle.SetInterestDelayStart(Value: TCSSValue);
begin
  PStyleMotionData(ForWriting(TStyleGroupID.kMotion)).InterestDelayStart := Value;
end;

function TComputedStyle.OffsetAnchor: TCSSValue;
begin
  Result := PStyleMotionData(FGroups[TStyleGroupID.kMotion].Data).OffsetAnchor;
end;

procedure TComputedStyle.SetOffsetAnchor(Value: TCSSValue);
begin
  PStyleMotionData(ForWriting(TStyleGroupID.kMotion)).OffsetAnchor := Value;
end;

function TComputedStyle.OffsetDistance: TLength;
begin
  Result := PStyleMotionData(FGroups[TStyleGroupID.kMotion].Data).OffsetDistance;
end;

procedure TComputedStyle.SetOffsetDistance(const Value: TLength);
begin
  PStyleMotionData(ForWriting(TStyleGroupID.kMotion)).OffsetDistance := Value;
end;

function TComputedStyle.OffsetPath: TCSSValue;
begin
  Result := PStyleMotionData(FGroups[TStyleGroupID.kMotion].Data).OffsetPath;
end;

procedure TComputedStyle.SetOffsetPath(Value: TCSSValue);
begin
  PStyleMotionData(ForWriting(TStyleGroupID.kMotion)).OffsetPath := Value;
end;

function TComputedStyle.OffsetPosition: TCSSValue;
begin
  Result := PStyleMotionData(FGroups[TStyleGroupID.kMotion].Data).OffsetPosition;
end;

procedure TComputedStyle.SetOffsetPosition(Value: TCSSValue);
begin
  PStyleMotionData(ForWriting(TStyleGroupID.kMotion)).OffsetPosition := Value;
end;

function TComputedStyle.OffsetRotate: TCSSValue;
begin
  Result := PStyleMotionData(FGroups[TStyleGroupID.kMotion].Data).OffsetRotate;
end;

procedure TComputedStyle.SetOffsetRotate(Value: TCSSValue);
begin
  PStyleMotionData(ForWriting(TStyleGroupID.kMotion)).OffsetRotate := Value;
end;

function TComputedStyle.ScrollBehavior: TCSSValueID;
begin
  Result := PStyleMotionData(FGroups[TStyleGroupID.kMotion].Data).ScrollBehavior;
end;

procedure TComputedStyle.SetScrollBehavior(Value: TCSSValueID);
begin
  PStyleMotionData(ForWriting(TStyleGroupID.kMotion)).ScrollBehavior := Value;
end;

function TComputedStyle.ScrollInitialTarget: TCSSValueID;
begin
  Result := PStyleMotionData(FGroups[TStyleGroupID.kMotion].Data).ScrollInitialTarget;
end;

procedure TComputedStyle.SetScrollInitialTarget(Value: TCSSValueID);
begin
  PStyleMotionData(ForWriting(TStyleGroupID.kMotion)).ScrollInitialTarget := Value;
end;

function TComputedStyle.ScrollMarginBottom: Single;
begin
  Result := PStyleMotionData(FGroups[TStyleGroupID.kMotion].Data).ScrollMarginBottom;
end;

procedure TComputedStyle.SetScrollMarginBottom(Value: Single);
begin
  PStyleMotionData(ForWriting(TStyleGroupID.kMotion)).ScrollMarginBottom := Value;
end;

function TComputedStyle.ScrollMarginLeft: Single;
begin
  Result := PStyleMotionData(FGroups[TStyleGroupID.kMotion].Data).ScrollMarginLeft;
end;

procedure TComputedStyle.SetScrollMarginLeft(Value: Single);
begin
  PStyleMotionData(ForWriting(TStyleGroupID.kMotion)).ScrollMarginLeft := Value;
end;

function TComputedStyle.ScrollMarginRight: Single;
begin
  Result := PStyleMotionData(FGroups[TStyleGroupID.kMotion].Data).ScrollMarginRight;
end;

procedure TComputedStyle.SetScrollMarginRight(Value: Single);
begin
  PStyleMotionData(ForWriting(TStyleGroupID.kMotion)).ScrollMarginRight := Value;
end;

function TComputedStyle.ScrollMarginTop: Single;
begin
  Result := PStyleMotionData(FGroups[TStyleGroupID.kMotion].Data).ScrollMarginTop;
end;

procedure TComputedStyle.SetScrollMarginTop(Value: Single);
begin
  PStyleMotionData(ForWriting(TStyleGroupID.kMotion)).ScrollMarginTop := Value;
end;

function TComputedStyle.ScrollMarkerGroup: TCSSValue;
begin
  Result := PStyleMotionData(FGroups[TStyleGroupID.kMotion].Data).ScrollMarkerGroup;
end;

procedure TComputedStyle.SetScrollMarkerGroup(Value: TCSSValue);
begin
  PStyleMotionData(ForWriting(TStyleGroupID.kMotion)).ScrollMarkerGroup := Value;
end;

function TComputedStyle.ScrollPaddingBottom: TLength;
begin
  Result := PStyleMotionData(FGroups[TStyleGroupID.kMotion].Data).ScrollPaddingBottom;
end;

procedure TComputedStyle.SetScrollPaddingBottom(const Value: TLength);
begin
  PStyleMotionData(ForWriting(TStyleGroupID.kMotion)).ScrollPaddingBottom := Value;
end;

function TComputedStyle.ScrollPaddingLeft: TLength;
begin
  Result := PStyleMotionData(FGroups[TStyleGroupID.kMotion].Data).ScrollPaddingLeft;
end;

procedure TComputedStyle.SetScrollPaddingLeft(const Value: TLength);
begin
  PStyleMotionData(ForWriting(TStyleGroupID.kMotion)).ScrollPaddingLeft := Value;
end;

function TComputedStyle.ScrollPaddingRight: TLength;
begin
  Result := PStyleMotionData(FGroups[TStyleGroupID.kMotion].Data).ScrollPaddingRight;
end;

procedure TComputedStyle.SetScrollPaddingRight(const Value: TLength);
begin
  PStyleMotionData(ForWriting(TStyleGroupID.kMotion)).ScrollPaddingRight := Value;
end;

function TComputedStyle.ScrollPaddingTop: TLength;
begin
  Result := PStyleMotionData(FGroups[TStyleGroupID.kMotion].Data).ScrollPaddingTop;
end;

procedure TComputedStyle.SetScrollPaddingTop(const Value: TLength);
begin
  PStyleMotionData(ForWriting(TStyleGroupID.kMotion)).ScrollPaddingTop := Value;
end;

function TComputedStyle.ScrollSnapAlign: TCSSValue;
begin
  Result := PStyleMotionData(FGroups[TStyleGroupID.kMotion].Data).ScrollSnapAlign;
end;

procedure TComputedStyle.SetScrollSnapAlign(Value: TCSSValue);
begin
  PStyleMotionData(ForWriting(TStyleGroupID.kMotion)).ScrollSnapAlign := Value;
end;

function TComputedStyle.ScrollSnapStop: TCSSValueID;
begin
  Result := PStyleMotionData(FGroups[TStyleGroupID.kMotion].Data).ScrollSnapStop;
end;

procedure TComputedStyle.SetScrollSnapStop(Value: TCSSValueID);
begin
  PStyleMotionData(ForWriting(TStyleGroupID.kMotion)).ScrollSnapStop := Value;
end;

function TComputedStyle.ScrollSnapType: TCSSValue;
begin
  Result := PStyleMotionData(FGroups[TStyleGroupID.kMotion].Data).ScrollSnapType;
end;

procedure TComputedStyle.SetScrollSnapType(Value: TCSSValue);
begin
  PStyleMotionData(ForWriting(TStyleGroupID.kMotion)).ScrollSnapType := Value;
end;

function TComputedStyle.ScrollTargetGroup: TCSSValueID;
begin
  Result := PStyleMotionData(FGroups[TStyleGroupID.kMotion].Data).ScrollTargetGroup;
end;

procedure TComputedStyle.SetScrollTargetGroup(Value: TCSSValueID);
begin
  PStyleMotionData(ForWriting(TStyleGroupID.kMotion)).ScrollTargetGroup := Value;
end;

function TComputedStyle.ScrollTimelineAxis: TCSSValue;
begin
  Result := PStyleMotionData(FGroups[TStyleGroupID.kMotion].Data).ScrollTimelineAxis;
end;

procedure TComputedStyle.SetScrollTimelineAxis(Value: TCSSValue);
begin
  PStyleMotionData(ForWriting(TStyleGroupID.kMotion)).ScrollTimelineAxis := Value;
end;

function TComputedStyle.ScrollTimelineName: TCSSValue;
begin
  Result := PStyleMotionData(FGroups[TStyleGroupID.kMotion].Data).ScrollTimelineName;
end;

procedure TComputedStyle.SetScrollTimelineName(Value: TCSSValue);
begin
  PStyleMotionData(ForWriting(TStyleGroupID.kMotion)).ScrollTimelineName := Value;
end;

function TComputedStyle.TimelineScope: TCSSValue;
begin
  Result := PStyleMotionData(FGroups[TStyleGroupID.kMotion].Data).TimelineScope;
end;

procedure TComputedStyle.SetTimelineScope(Value: TCSSValue);
begin
  PStyleMotionData(ForWriting(TStyleGroupID.kMotion)).TimelineScope := Value;
end;

function TComputedStyle.TimelineTriggerActivationRangeEnd: TCSSValue;
begin
  Result := PStyleMotionData(FGroups[TStyleGroupID.kMotion].Data).TimelineTriggerActivationRangeEnd;
end;

procedure TComputedStyle.SetTimelineTriggerActivationRangeEnd(Value: TCSSValue);
begin
  PStyleMotionData(ForWriting(TStyleGroupID.kMotion)).TimelineTriggerActivationRangeEnd := Value;
end;

function TComputedStyle.TimelineTriggerActivationRangeStart: TCSSValue;
begin
  Result := PStyleMotionData(FGroups[TStyleGroupID.kMotion].Data).TimelineTriggerActivationRangeStart;
end;

procedure TComputedStyle.SetTimelineTriggerActivationRangeStart(Value: TCSSValue);
begin
  PStyleMotionData(ForWriting(TStyleGroupID.kMotion)).TimelineTriggerActivationRangeStart := Value;
end;

function TComputedStyle.TimelineTriggerActiveRangeEnd: TCSSValue;
begin
  Result := PStyleMotionData(FGroups[TStyleGroupID.kMotion].Data).TimelineTriggerActiveRangeEnd;
end;

procedure TComputedStyle.SetTimelineTriggerActiveRangeEnd(Value: TCSSValue);
begin
  PStyleMotionData(ForWriting(TStyleGroupID.kMotion)).TimelineTriggerActiveRangeEnd := Value;
end;

function TComputedStyle.TimelineTriggerActiveRangeStart: TCSSValue;
begin
  Result := PStyleMotionData(FGroups[TStyleGroupID.kMotion].Data).TimelineTriggerActiveRangeStart;
end;

procedure TComputedStyle.SetTimelineTriggerActiveRangeStart(Value: TCSSValue);
begin
  PStyleMotionData(ForWriting(TStyleGroupID.kMotion)).TimelineTriggerActiveRangeStart := Value;
end;

function TComputedStyle.TimelineTriggerName: TCSSValue;
begin
  Result := PStyleMotionData(FGroups[TStyleGroupID.kMotion].Data).TimelineTriggerName;
end;

procedure TComputedStyle.SetTimelineTriggerName(Value: TCSSValue);
begin
  PStyleMotionData(ForWriting(TStyleGroupID.kMotion)).TimelineTriggerName := Value;
end;

function TComputedStyle.TimelineTriggerSource: TCSSValue;
begin
  Result := PStyleMotionData(FGroups[TStyleGroupID.kMotion].Data).TimelineTriggerSource;
end;

procedure TComputedStyle.SetTimelineTriggerSource(Value: TCSSValue);
begin
  PStyleMotionData(ForWriting(TStyleGroupID.kMotion)).TimelineTriggerSource := Value;
end;

function TComputedStyle.TransitionBehavior: TCSSValue;
begin
  Result := PStyleMotionData(FGroups[TStyleGroupID.kMotion].Data).TransitionBehavior;
end;

procedure TComputedStyle.SetTransitionBehavior(Value: TCSSValue);
begin
  PStyleMotionData(ForWriting(TStyleGroupID.kMotion)).TransitionBehavior := Value;
end;

function TComputedStyle.TransitionDelay: TCSSValue;
begin
  Result := PStyleMotionData(FGroups[TStyleGroupID.kMotion].Data).TransitionDelay;
end;

procedure TComputedStyle.SetTransitionDelay(Value: TCSSValue);
begin
  PStyleMotionData(ForWriting(TStyleGroupID.kMotion)).TransitionDelay := Value;
end;

function TComputedStyle.TransitionDuration: TCSSValue;
begin
  Result := PStyleMotionData(FGroups[TStyleGroupID.kMotion].Data).TransitionDuration;
end;

procedure TComputedStyle.SetTransitionDuration(Value: TCSSValue);
begin
  PStyleMotionData(ForWriting(TStyleGroupID.kMotion)).TransitionDuration := Value;
end;

function TComputedStyle.TransitionProperty: TCSSValue;
begin
  Result := PStyleMotionData(FGroups[TStyleGroupID.kMotion].Data).TransitionProperty;
end;

procedure TComputedStyle.SetTransitionProperty(Value: TCSSValue);
begin
  PStyleMotionData(ForWriting(TStyleGroupID.kMotion)).TransitionProperty := Value;
end;

function TComputedStyle.TransitionTimingFunction: TCSSValue;
begin
  Result := PStyleMotionData(FGroups[TStyleGroupID.kMotion].Data).TransitionTimingFunction;
end;

procedure TComputedStyle.SetTransitionTimingFunction(Value: TCSSValue);
begin
  PStyleMotionData(ForWriting(TStyleGroupID.kMotion)).TransitionTimingFunction := Value;
end;

function TComputedStyle.ViewTimelineAxis: TCSSValue;
begin
  Result := PStyleMotionData(FGroups[TStyleGroupID.kMotion].Data).ViewTimelineAxis;
end;

procedure TComputedStyle.SetViewTimelineAxis(Value: TCSSValue);
begin
  PStyleMotionData(ForWriting(TStyleGroupID.kMotion)).ViewTimelineAxis := Value;
end;

function TComputedStyle.ViewTimelineInset: TCSSValue;
begin
  Result := PStyleMotionData(FGroups[TStyleGroupID.kMotion].Data).ViewTimelineInset;
end;

procedure TComputedStyle.SetViewTimelineInset(Value: TCSSValue);
begin
  PStyleMotionData(ForWriting(TStyleGroupID.kMotion)).ViewTimelineInset := Value;
end;

function TComputedStyle.ViewTimelineName: TCSSValue;
begin
  Result := PStyleMotionData(FGroups[TStyleGroupID.kMotion].Data).ViewTimelineName;
end;

procedure TComputedStyle.SetViewTimelineName(Value: TCSSValue);
begin
  PStyleMotionData(ForWriting(TStyleGroupID.kMotion)).ViewTimelineName := Value;
end;

function TComputedStyle.ViewTransitionClass: TCSSValue;
begin
  Result := PStyleMotionData(FGroups[TStyleGroupID.kMotion].Data).ViewTransitionClass;
end;

procedure TComputedStyle.SetViewTransitionClass(Value: TCSSValue);
begin
  PStyleMotionData(ForWriting(TStyleGroupID.kMotion)).ViewTransitionClass := Value;
end;

function TComputedStyle.ViewTransitionGroup: TCSSValue;
begin
  Result := PStyleMotionData(FGroups[TStyleGroupID.kMotion].Data).ViewTransitionGroup;
end;

procedure TComputedStyle.SetViewTransitionGroup(Value: TCSSValue);
begin
  PStyleMotionData(ForWriting(TStyleGroupID.kMotion)).ViewTransitionGroup := Value;
end;

function TComputedStyle.ViewTransitionName: TCSSValue;
begin
  Result := PStyleMotionData(FGroups[TStyleGroupID.kMotion].Data).ViewTransitionName;
end;

procedure TComputedStyle.SetViewTransitionName(Value: TCSSValue);
begin
  PStyleMotionData(ForWriting(TStyleGroupID.kMotion)).ViewTransitionName := Value;
end;

function TComputedStyle.ViewTransitionScope: TCSSValueID;
begin
  Result := PStyleMotionData(FGroups[TStyleGroupID.kMotion].Data).ViewTransitionScope;
end;

procedure TComputedStyle.SetViewTransitionScope(Value: TCSSValueID);
begin
  PStyleMotionData(ForWriting(TStyleGroupID.kMotion)).ViewTransitionScope := Value;
end;

function TComputedStyle.AlignmentBaseline: TCSSValueID;
begin
  Result := PStyleSvgData(FGroups[TStyleGroupID.kSvg].Data).AlignmentBaseline;
end;

procedure TComputedStyle.SetAlignmentBaseline(Value: TCSSValueID);
begin
  PStyleSvgData(ForWriting(TStyleGroupID.kSvg)).AlignmentBaseline := Value;
end;

function TComputedStyle.BaselineShift: TCSSValue;
begin
  Result := PStyleSvgData(FGroups[TStyleGroupID.kSvg].Data).BaselineShift;
end;

procedure TComputedStyle.SetBaselineShift(Value: TCSSValue);
begin
  PStyleSvgData(ForWriting(TStyleGroupID.kSvg)).BaselineShift := Value;
end;

function TComputedStyle.BufferedRendering: TCSSValueID;
begin
  Result := PStyleSvgData(FGroups[TStyleGroupID.kSvg].Data).BufferedRendering;
end;

procedure TComputedStyle.SetBufferedRendering(Value: TCSSValueID);
begin
  PStyleSvgData(ForWriting(TStyleGroupID.kSvg)).BufferedRendering := Value;
end;

function TComputedStyle.Cx: TLength;
begin
  Result := PStyleSvgData(FGroups[TStyleGroupID.kSvg].Data).Cx;
end;

procedure TComputedStyle.SetCx(const Value: TLength);
begin
  PStyleSvgData(ForWriting(TStyleGroupID.kSvg)).Cx := Value;
end;

function TComputedStyle.Cy: TLength;
begin
  Result := PStyleSvgData(FGroups[TStyleGroupID.kSvg].Data).Cy;
end;

procedure TComputedStyle.SetCy(const Value: TLength);
begin
  PStyleSvgData(ForWriting(TStyleGroupID.kSvg)).Cy := Value;
end;

function TComputedStyle.D: TCSSValue;
begin
  Result := PStyleSvgData(FGroups[TStyleGroupID.kSvg].Data).D;
end;

procedure TComputedStyle.SetD(Value: TCSSValue);
begin
  PStyleSvgData(ForWriting(TStyleGroupID.kSvg)).D := Value;
end;

function TComputedStyle.FloodColor: TCSSValue;
begin
  Result := PStyleSvgData(FGroups[TStyleGroupID.kSvg].Data).FloodColor;
end;

procedure TComputedStyle.SetFloodColor(Value: TCSSValue);
begin
  PStyleSvgData(ForWriting(TStyleGroupID.kSvg)).FloodColor := Value;
end;

function TComputedStyle.FloodOpacity: Single;
begin
  Result := PStyleSvgData(FGroups[TStyleGroupID.kSvg].Data).FloodOpacity;
end;

procedure TComputedStyle.SetFloodOpacity(Value: Single);
begin
  PStyleSvgData(ForWriting(TStyleGroupID.kSvg)).FloodOpacity := Value;
end;

function TComputedStyle.LightingColor: TCSSValue;
begin
  Result := PStyleSvgData(FGroups[TStyleGroupID.kSvg].Data).LightingColor;
end;

procedure TComputedStyle.SetLightingColor(Value: TCSSValue);
begin
  PStyleSvgData(ForWriting(TStyleGroupID.kSvg)).LightingColor := Value;
end;

function TComputedStyle.MaskType: TCSSValueID;
begin
  Result := PStyleSvgData(FGroups[TStyleGroupID.kSvg].Data).MaskType;
end;

procedure TComputedStyle.SetMaskType(Value: TCSSValueID);
begin
  PStyleSvgData(ForWriting(TStyleGroupID.kSvg)).MaskType := Value;
end;

function TComputedStyle.R: TLength;
begin
  Result := PStyleSvgData(FGroups[TStyleGroupID.kSvg].Data).R;
end;

procedure TComputedStyle.SetR(const Value: TLength);
begin
  PStyleSvgData(ForWriting(TStyleGroupID.kSvg)).R := Value;
end;

function TComputedStyle.Rx: TLength;
begin
  Result := PStyleSvgData(FGroups[TStyleGroupID.kSvg].Data).Rx;
end;

procedure TComputedStyle.SetRx(const Value: TLength);
begin
  PStyleSvgData(ForWriting(TStyleGroupID.kSvg)).Rx := Value;
end;

function TComputedStyle.Ry: TLength;
begin
  Result := PStyleSvgData(FGroups[TStyleGroupID.kSvg].Data).Ry;
end;

procedure TComputedStyle.SetRy(const Value: TLength);
begin
  PStyleSvgData(ForWriting(TStyleGroupID.kSvg)).Ry := Value;
end;

function TComputedStyle.StopColor: TCSSValue;
begin
  Result := PStyleSvgData(FGroups[TStyleGroupID.kSvg].Data).StopColor;
end;

procedure TComputedStyle.SetStopColor(Value: TCSSValue);
begin
  PStyleSvgData(ForWriting(TStyleGroupID.kSvg)).StopColor := Value;
end;

function TComputedStyle.StopOpacity: Single;
begin
  Result := PStyleSvgData(FGroups[TStyleGroupID.kSvg].Data).StopOpacity;
end;

procedure TComputedStyle.SetStopOpacity(Value: Single);
begin
  PStyleSvgData(ForWriting(TStyleGroupID.kSvg)).StopOpacity := Value;
end;

function TComputedStyle.VectorEffect: TCSSValueID;
begin
  Result := PStyleSvgData(FGroups[TStyleGroupID.kSvg].Data).VectorEffect;
end;

procedure TComputedStyle.SetVectorEffect(Value: TCSSValueID);
begin
  PStyleSvgData(ForWriting(TStyleGroupID.kSvg)).VectorEffect := Value;
end;

function TComputedStyle.X: TLength;
begin
  Result := PStyleSvgData(FGroups[TStyleGroupID.kSvg].Data).X;
end;

procedure TComputedStyle.SetX(const Value: TLength);
begin
  PStyleSvgData(ForWriting(TStyleGroupID.kSvg)).X := Value;
end;

function TComputedStyle.Y: TLength;
begin
  Result := PStyleSvgData(FGroups[TStyleGroupID.kSvg].Data).Y;
end;

procedure TComputedStyle.SetY(const Value: TLength);
begin
  PStyleSvgData(ForWriting(TStyleGroupID.kSvg)).Y := Value;
end;

function TComputedStyle.CssDominantBaseline: TCSSValueID;
begin
  Result := PStyleSvgData(FGroups[TStyleGroupID.kSvg].Data).CssDominantBaseline;
end;

procedure TComputedStyle.SetCssDominantBaseline(Value: TCSSValueID);
begin
  PStyleSvgData(ForWriting(TStyleGroupID.kSvg)).CssDominantBaseline := Value;
end;

function TComputedStyle.Color: TCSSValue;
begin
  Result := PStyleInheritedData(FGroups[TStyleGroupID.kInherited].Data).Color;
end;

procedure TComputedStyle.SetColor(Value: TCSSValue);
begin
  PStyleInheritedData(ForWriting(TStyleGroupID.kInherited)).Color := Value;
end;

function TComputedStyle.Direction: TCSSValueID;
begin
  Result := PStyleInheritedData(FGroups[TStyleGroupID.kInherited].Data).Direction;
end;

procedure TComputedStyle.SetDirection(Value: TCSSValueID);
begin
  PStyleInheritedData(ForWriting(TStyleGroupID.kInherited)).Direction := Value;
end;

function TComputedStyle.WebkitLocale: TCSSValue;
begin
  Result := PStyleInheritedData(FGroups[TStyleGroupID.kInherited].Data).WebkitLocale;
end;

procedure TComputedStyle.SetWebkitLocale(Value: TCSSValue);
begin
  PStyleInheritedData(ForWriting(TStyleGroupID.kInherited)).WebkitLocale := Value;
end;

function TComputedStyle.WritingMode: TCSSValueID;
begin
  Result := PStyleInheritedData(FGroups[TStyleGroupID.kInherited].Data).WritingMode;
end;

procedure TComputedStyle.SetWritingMode(Value: TCSSValueID);
begin
  PStyleInheritedData(ForWriting(TStyleGroupID.kInherited)).WritingMode := Value;
end;

function TComputedStyle.BorderCollapse: TCSSValueID;
begin
  Result := PStyleInheritedData(FGroups[TStyleGroupID.kInherited].Data).BorderCollapse;
end;

procedure TComputedStyle.SetBorderCollapse(Value: TCSSValueID);
begin
  PStyleInheritedData(ForWriting(TStyleGroupID.kInherited)).BorderCollapse := Value;
end;

function TComputedStyle.CaptionSide: TCSSValueID;
begin
  Result := PStyleInheritedData(FGroups[TStyleGroupID.kInherited].Data).CaptionSide;
end;

procedure TComputedStyle.SetCaptionSide(Value: TCSSValueID);
begin
  PStyleInheritedData(ForWriting(TStyleGroupID.kInherited)).CaptionSide := Value;
end;

function TComputedStyle.CaretAnimation: TCSSValueID;
begin
  Result := PStyleInheritedData(FGroups[TStyleGroupID.kInherited].Data).CaretAnimation;
end;

procedure TComputedStyle.SetCaretAnimation(Value: TCSSValueID);
begin
  PStyleInheritedData(ForWriting(TStyleGroupID.kInherited)).CaretAnimation := Value;
end;

function TComputedStyle.CaretShape: TCSSValueID;
begin
  Result := PStyleInheritedData(FGroups[TStyleGroupID.kInherited].Data).CaretShape;
end;

procedure TComputedStyle.SetCaretShape(Value: TCSSValueID);
begin
  PStyleInheritedData(ForWriting(TStyleGroupID.kInherited)).CaretShape := Value;
end;

function TComputedStyle.Cursor: TCSSValue;
begin
  Result := PStyleInheritedData(FGroups[TStyleGroupID.kInherited].Data).Cursor;
end;

procedure TComputedStyle.SetCursor(Value: TCSSValue);
begin
  PStyleInheritedData(ForWriting(TStyleGroupID.kInherited)).Cursor := Value;
end;

function TComputedStyle.LetterSpacing: TLength;
begin
  Result := PStyleInheritedData(FGroups[TStyleGroupID.kInherited].Data).LetterSpacing;
end;

procedure TComputedStyle.SetLetterSpacing(const Value: TLength);
begin
  PStyleInheritedData(ForWriting(TStyleGroupID.kInherited)).LetterSpacing := Value;
end;

function TComputedStyle.LineHeight: TLength;
begin
  Result := PStyleInheritedData(FGroups[TStyleGroupID.kInherited].Data).LineHeight;
end;

procedure TComputedStyle.SetLineHeight(const Value: TLength);
begin
  PStyleInheritedData(ForWriting(TStyleGroupID.kInherited)).LineHeight := Value;
end;

function TComputedStyle.ListStylePosition: TCSSValueID;
begin
  Result := PStyleInheritedData(FGroups[TStyleGroupID.kInherited].Data).ListStylePosition;
end;

procedure TComputedStyle.SetListStylePosition(Value: TCSSValueID);
begin
  PStyleInheritedData(ForWriting(TStyleGroupID.kInherited)).ListStylePosition := Value;
end;

function TComputedStyle.PointerEvents: TCSSValueID;
begin
  Result := PStyleInheritedData(FGroups[TStyleGroupID.kInherited].Data).PointerEvents;
end;

procedure TComputedStyle.SetPointerEvents(Value: TCSSValueID);
begin
  PStyleInheritedData(ForWriting(TStyleGroupID.kInherited)).PointerEvents := Value;
end;

function TComputedStyle.PrintColorAdjust: TCSSValueID;
begin
  Result := PStyleInheritedData(FGroups[TStyleGroupID.kInherited].Data).PrintColorAdjust;
end;

procedure TComputedStyle.SetPrintColorAdjust(Value: TCSSValueID);
begin
  PStyleInheritedData(ForWriting(TStyleGroupID.kInherited)).PrintColorAdjust := Value;
end;

function TComputedStyle.TextAlign: TCSSValueID;
begin
  Result := PStyleInheritedData(FGroups[TStyleGroupID.kInherited].Data).TextAlign;
end;

procedure TComputedStyle.SetTextAlign(Value: TCSSValueID);
begin
  PStyleInheritedData(ForWriting(TStyleGroupID.kInherited)).TextAlign := Value;
end;

function TComputedStyle.TextEmphasisStyle: TCSSValue;
begin
  Result := PStyleInheritedData(FGroups[TStyleGroupID.kInherited].Data).TextEmphasisStyle;
end;

procedure TComputedStyle.SetTextEmphasisStyle(Value: TCSSValue);
begin
  PStyleInheritedData(ForWriting(TStyleGroupID.kInherited)).TextEmphasisStyle := Value;
end;

function TComputedStyle.TextTransform: TCSSValue;
begin
  Result := PStyleInheritedData(FGroups[TStyleGroupID.kInherited].Data).TextTransform;
end;

procedure TComputedStyle.SetTextTransform(Value: TCSSValue);
begin
  PStyleInheritedData(ForWriting(TStyleGroupID.kInherited)).TextTransform := Value;
end;

function TComputedStyle.TextWrapMode: TCSSValueID;
begin
  Result := PStyleInheritedData(FGroups[TStyleGroupID.kInherited].Data).TextWrapMode;
end;

procedure TComputedStyle.SetTextWrapMode(Value: TCSSValueID);
begin
  PStyleInheritedData(ForWriting(TStyleGroupID.kInherited)).TextWrapMode := Value;
end;

function TComputedStyle.TextWrapStyle: TCSSValueID;
begin
  Result := PStyleInheritedData(FGroups[TStyleGroupID.kInherited].Data).TextWrapStyle;
end;

procedure TComputedStyle.SetTextWrapStyle(Value: TCSSValueID);
begin
  PStyleInheritedData(ForWriting(TStyleGroupID.kInherited)).TextWrapStyle := Value;
end;

function TComputedStyle.Visibility: TCSSValueID;
begin
  Result := PStyleInheritedData(FGroups[TStyleGroupID.kInherited].Data).Visibility;
end;

procedure TComputedStyle.SetVisibility(Value: TCSSValueID);
begin
  PStyleInheritedData(ForWriting(TStyleGroupID.kInherited)).Visibility := Value;
end;

function TComputedStyle.WebkitBorderHorizontalSpacing: Single;
begin
  Result := PStyleInheritedData(FGroups[TStyleGroupID.kInherited].Data).WebkitBorderHorizontalSpacing;
end;

procedure TComputedStyle.SetWebkitBorderHorizontalSpacing(Value: Single);
begin
  PStyleInheritedData(ForWriting(TStyleGroupID.kInherited)).WebkitBorderHorizontalSpacing := Value;
end;

function TComputedStyle.WebkitBorderVerticalSpacing: Single;
begin
  Result := PStyleInheritedData(FGroups[TStyleGroupID.kInherited].Data).WebkitBorderVerticalSpacing;
end;

procedure TComputedStyle.SetWebkitBorderVerticalSpacing(Value: Single);
begin
  PStyleInheritedData(ForWriting(TStyleGroupID.kInherited)).WebkitBorderVerticalSpacing := Value;
end;

function TComputedStyle.WebkitRtlOrdering: TCSSValueID;
begin
  Result := PStyleInheritedData(FGroups[TStyleGroupID.kInherited].Data).WebkitRtlOrdering;
end;

procedure TComputedStyle.SetWebkitRtlOrdering(Value: TCSSValueID);
begin
  PStyleInheritedData(ForWriting(TStyleGroupID.kInherited)).WebkitRtlOrdering := Value;
end;

function TComputedStyle.WhiteSpaceCollapse: TCSSValueID;
begin
  Result := PStyleInheritedData(FGroups[TStyleGroupID.kInherited].Data).WhiteSpaceCollapse;
end;

procedure TComputedStyle.SetWhiteSpaceCollapse(Value: TCSSValueID);
begin
  PStyleInheritedData(ForWriting(TStyleGroupID.kInherited)).WhiteSpaceCollapse := Value;
end;

function TComputedStyle.WordSpacing: TLength;
begin
  Result := PStyleInheritedData(FGroups[TStyleGroupID.kInherited].Data).WordSpacing;
end;

procedure TComputedStyle.SetWordSpacing(const Value: TLength);
begin
  PStyleInheritedData(ForWriting(TStyleGroupID.kInherited)).WordSpacing := Value;
end;

function TComputedStyle.EffectiveZoom: Single;
begin
  Result := PStyleInheritedData(FGroups[TStyleGroupID.kInherited].Data).EffectiveZoom;
end;

procedure TComputedStyle.SetEffectiveZoom(Value: Single);
begin
  PStyleInheritedData(ForWriting(TStyleGroupID.kInherited)).EffectiveZoom := Value;
end;

function TComputedStyle.IsInsideLink: Boolean;
begin
  Result := PStyleInheritedData(FGroups[TStyleGroupID.kInherited].Data).IsInsideLink;
end;

procedure TComputedStyle.SetIsInsideLink(Value: Boolean);
begin
  PStyleInheritedData(ForWriting(TStyleGroupID.kInherited)).IsInsideLink := Value;
end;

function TComputedStyle.InBaseAppearance: Boolean;
begin
  Result := PStyleInheritedData(FGroups[TStyleGroupID.kInherited].Data).InBaseAppearance;
end;

procedure TComputedStyle.SetInBaseAppearance(Value: Boolean);
begin
  PStyleInheritedData(ForWriting(TStyleGroupID.kInherited)).InBaseAppearance := Value;
end;

function TComputedStyle.DarkColorScheme: Boolean;
begin
  Result := PStyleInheritedData(FGroups[TStyleGroupID.kInherited].Data).DarkColorScheme;
end;

procedure TComputedStyle.SetDarkColorScheme(Value: Boolean);
begin
  PStyleInheritedData(ForWriting(TStyleGroupID.kInherited)).DarkColorScheme := Value;
end;

function TComputedStyle.CurrentColor: TColor;
begin
  Result := PStyleInheritedData(FGroups[TStyleGroupID.kInherited].Data).CurrentColor;
end;

procedure TComputedStyle.SetCurrentColor(Value: TColor);
begin
  PStyleInheritedData(ForWriting(TStyleGroupID.kInherited)).CurrentColor := Value;
end;

function TComputedStyle.FontFamily: TCSSValue;
begin
  Result := PStyleFontData(FGroups[TStyleGroupID.kFont].Data).FontFamily;
end;

procedure TComputedStyle.SetFontFamily(Value: TCSSValue);
begin
  PStyleFontData(ForWriting(TStyleGroupID.kFont)).FontFamily := Value;
end;

function TComputedStyle.FontFeatureSettings: TCSSValue;
begin
  Result := PStyleFontData(FGroups[TStyleGroupID.kFont].Data).FontFeatureSettings;
end;

procedure TComputedStyle.SetFontFeatureSettings(Value: TCSSValue);
begin
  PStyleFontData(ForWriting(TStyleGroupID.kFont)).FontFeatureSettings := Value;
end;

function TComputedStyle.FontKerning: TCSSValueID;
begin
  Result := PStyleFontData(FGroups[TStyleGroupID.kFont].Data).FontKerning;
end;

procedure TComputedStyle.SetFontKerning(Value: TCSSValueID);
begin
  PStyleFontData(ForWriting(TStyleGroupID.kFont)).FontKerning := Value;
end;

function TComputedStyle.FontLanguageOverride: TCSSValue;
begin
  Result := PStyleFontData(FGroups[TStyleGroupID.kFont].Data).FontLanguageOverride;
end;

procedure TComputedStyle.SetFontLanguageOverride(Value: TCSSValue);
begin
  PStyleFontData(ForWriting(TStyleGroupID.kFont)).FontLanguageOverride := Value;
end;

function TComputedStyle.FontOpticalSizing: TCSSValueID;
begin
  Result := PStyleFontData(FGroups[TStyleGroupID.kFont].Data).FontOpticalSizing;
end;

procedure TComputedStyle.SetFontOpticalSizing(Value: TCSSValueID);
begin
  PStyleFontData(ForWriting(TStyleGroupID.kFont)).FontOpticalSizing := Value;
end;

function TComputedStyle.FontPalette: TCSSValue;
begin
  Result := PStyleFontData(FGroups[TStyleGroupID.kFont].Data).FontPalette;
end;

procedure TComputedStyle.SetFontPalette(Value: TCSSValue);
begin
  PStyleFontData(ForWriting(TStyleGroupID.kFont)).FontPalette := Value;
end;

function TComputedStyle.FontSize: Single;
begin
  Result := PStyleFontData(FGroups[TStyleGroupID.kFont].Data).FontSize;
end;

procedure TComputedStyle.SetFontSize(Value: Single);
begin
  PStyleFontData(ForWriting(TStyleGroupID.kFont)).FontSize := Value;
end;

function TComputedStyle.FontSizeAdjust: TCSSValue;
begin
  Result := PStyleFontData(FGroups[TStyleGroupID.kFont].Data).FontSizeAdjust;
end;

procedure TComputedStyle.SetFontSizeAdjust(Value: TCSSValue);
begin
  PStyleFontData(ForWriting(TStyleGroupID.kFont)).FontSizeAdjust := Value;
end;

function TComputedStyle.FontStretch: Single;
begin
  Result := PStyleFontData(FGroups[TStyleGroupID.kFont].Data).FontStretch;
end;

procedure TComputedStyle.SetFontStretch(Value: Single);
begin
  PStyleFontData(ForWriting(TStyleGroupID.kFont)).FontStretch := Value;
end;

function TComputedStyle.FontStyle: TCSSValue;
begin
  Result := PStyleFontData(FGroups[TStyleGroupID.kFont].Data).FontStyle;
end;

procedure TComputedStyle.SetFontStyle(Value: TCSSValue);
begin
  PStyleFontData(ForWriting(TStyleGroupID.kFont)).FontStyle := Value;
end;

function TComputedStyle.FontSynthesisSmallCaps: TCSSValueID;
begin
  Result := PStyleFontData(FGroups[TStyleGroupID.kFont].Data).FontSynthesisSmallCaps;
end;

procedure TComputedStyle.SetFontSynthesisSmallCaps(Value: TCSSValueID);
begin
  PStyleFontData(ForWriting(TStyleGroupID.kFont)).FontSynthesisSmallCaps := Value;
end;

function TComputedStyle.FontSynthesisStyle: TCSSValueID;
begin
  Result := PStyleFontData(FGroups[TStyleGroupID.kFont].Data).FontSynthesisStyle;
end;

procedure TComputedStyle.SetFontSynthesisStyle(Value: TCSSValueID);
begin
  PStyleFontData(ForWriting(TStyleGroupID.kFont)).FontSynthesisStyle := Value;
end;

function TComputedStyle.FontSynthesisWeight: TCSSValueID;
begin
  Result := PStyleFontData(FGroups[TStyleGroupID.kFont].Data).FontSynthesisWeight;
end;

procedure TComputedStyle.SetFontSynthesisWeight(Value: TCSSValueID);
begin
  PStyleFontData(ForWriting(TStyleGroupID.kFont)).FontSynthesisWeight := Value;
end;

function TComputedStyle.FontVariantAlternates: TCSSValue;
begin
  Result := PStyleFontData(FGroups[TStyleGroupID.kFont].Data).FontVariantAlternates;
end;

procedure TComputedStyle.SetFontVariantAlternates(Value: TCSSValue);
begin
  PStyleFontData(ForWriting(TStyleGroupID.kFont)).FontVariantAlternates := Value;
end;

function TComputedStyle.FontVariantCaps: TCSSValueID;
begin
  Result := PStyleFontData(FGroups[TStyleGroupID.kFont].Data).FontVariantCaps;
end;

procedure TComputedStyle.SetFontVariantCaps(Value: TCSSValueID);
begin
  PStyleFontData(ForWriting(TStyleGroupID.kFont)).FontVariantCaps := Value;
end;

function TComputedStyle.FontVariantEastAsian: TCSSValue;
begin
  Result := PStyleFontData(FGroups[TStyleGroupID.kFont].Data).FontVariantEastAsian;
end;

procedure TComputedStyle.SetFontVariantEastAsian(Value: TCSSValue);
begin
  PStyleFontData(ForWriting(TStyleGroupID.kFont)).FontVariantEastAsian := Value;
end;

function TComputedStyle.FontVariantEmoji: TCSSValueID;
begin
  Result := PStyleFontData(FGroups[TStyleGroupID.kFont].Data).FontVariantEmoji;
end;

procedure TComputedStyle.SetFontVariantEmoji(Value: TCSSValueID);
begin
  PStyleFontData(ForWriting(TStyleGroupID.kFont)).FontVariantEmoji := Value;
end;

function TComputedStyle.FontVariantLigatures: TCSSValue;
begin
  Result := PStyleFontData(FGroups[TStyleGroupID.kFont].Data).FontVariantLigatures;
end;

procedure TComputedStyle.SetFontVariantLigatures(Value: TCSSValue);
begin
  PStyleFontData(ForWriting(TStyleGroupID.kFont)).FontVariantLigatures := Value;
end;

function TComputedStyle.FontVariantNumeric: TCSSValue;
begin
  Result := PStyleFontData(FGroups[TStyleGroupID.kFont].Data).FontVariantNumeric;
end;

procedure TComputedStyle.SetFontVariantNumeric(Value: TCSSValue);
begin
  PStyleFontData(ForWriting(TStyleGroupID.kFont)).FontVariantNumeric := Value;
end;

function TComputedStyle.FontVariantPosition: TCSSValueID;
begin
  Result := PStyleFontData(FGroups[TStyleGroupID.kFont].Data).FontVariantPosition;
end;

procedure TComputedStyle.SetFontVariantPosition(Value: TCSSValueID);
begin
  PStyleFontData(ForWriting(TStyleGroupID.kFont)).FontVariantPosition := Value;
end;

function TComputedStyle.FontVariationSettings: TCSSValue;
begin
  Result := PStyleFontData(FGroups[TStyleGroupID.kFont].Data).FontVariationSettings;
end;

procedure TComputedStyle.SetFontVariationSettings(Value: TCSSValue);
begin
  PStyleFontData(ForWriting(TStyleGroupID.kFont)).FontVariationSettings := Value;
end;

function TComputedStyle.FontWeight: Single;
begin
  Result := PStyleFontData(FGroups[TStyleGroupID.kFont].Data).FontWeight;
end;

procedure TComputedStyle.SetFontWeight(Value: Single);
begin
  PStyleFontData(ForWriting(TStyleGroupID.kFont)).FontWeight := Value;
end;

function TComputedStyle.TextRendering: TCSSValueID;
begin
  Result := PStyleFontData(FGroups[TStyleGroupID.kFont].Data).TextRendering;
end;

procedure TComputedStyle.SetTextRendering(Value: TCSSValueID);
begin
  PStyleFontData(ForWriting(TStyleGroupID.kFont)).TextRendering := Value;
end;

function TComputedStyle.TextSpacingTrim: TCSSValueID;
begin
  Result := PStyleFontData(FGroups[TStyleGroupID.kFont].Data).TextSpacingTrim;
end;

procedure TComputedStyle.SetTextSpacingTrim(Value: TCSSValueID);
begin
  PStyleFontData(ForWriting(TStyleGroupID.kFont)).TextSpacingTrim := Value;
end;

function TComputedStyle.WebkitFontSmoothing: TCSSValueID;
begin
  Result := PStyleFontData(FGroups[TStyleGroupID.kFont].Data).WebkitFontSmoothing;
end;

procedure TComputedStyle.SetWebkitFontSmoothing(Value: TCSSValueID);
begin
  PStyleFontData(ForWriting(TStyleGroupID.kFont)).WebkitFontSmoothing := Value;
end;

function TComputedStyle.FontKeywordSize: LongInt;
begin
  Result := PStyleFontData(FGroups[TStyleGroupID.kFont].Data).FontKeywordSize;
end;

procedure TComputedStyle.SetFontKeywordSize(Value: LongInt);
begin
  PStyleFontData(ForWriting(TStyleGroupID.kFont)).FontKeywordSize := Value;
end;

function TComputedStyle.FontSpecifiedSize: Single;
begin
  Result := PStyleFontData(FGroups[TStyleGroupID.kFont].Data).FontSpecifiedSize;
end;

procedure TComputedStyle.SetFontSpecifiedSize(Value: Single);
begin
  PStyleFontData(ForWriting(TStyleGroupID.kFont)).FontSpecifiedSize := Value;
end;

function TComputedStyle.FontIsAbsoluteSize: Boolean;
begin
  Result := PStyleFontData(FGroups[TStyleGroupID.kFont].Data).FontIsAbsoluteSize;
end;

procedure TComputedStyle.SetFontIsAbsoluteSize(Value: Boolean);
begin
  PStyleFontData(ForWriting(TStyleGroupID.kFont)).FontIsAbsoluteSize := Value;
end;

function TComputedStyle.ColorScheme: TCSSValue;
begin
  Result := PStyleTextData(FGroups[TStyleGroupID.kText].Data).ColorScheme;
end;

procedure TComputedStyle.SetColorScheme(Value: TCSSValue);
begin
  PStyleTextData(ForWriting(TStyleGroupID.kText)).ColorScheme := Value;
end;

function TComputedStyle.ForcedColorAdjust: TCSSValueID;
begin
  Result := PStyleTextData(FGroups[TStyleGroupID.kText].Data).ForcedColorAdjust;
end;

procedure TComputedStyle.SetForcedColorAdjust(Value: TCSSValueID);
begin
  PStyleTextData(ForWriting(TStyleGroupID.kText)).ForcedColorAdjust := Value;
end;

function TComputedStyle.MathDepth: LongInt;
begin
  Result := PStyleTextData(FGroups[TStyleGroupID.kText].Data).MathDepth;
end;

procedure TComputedStyle.SetMathDepth(Value: LongInt);
begin
  PStyleTextData(ForWriting(TStyleGroupID.kText)).MathDepth := Value;
end;

function TComputedStyle.TextSizeAdjust: TCSSValue;
begin
  Result := PStyleTextData(FGroups[TStyleGroupID.kText].Data).TextSizeAdjust;
end;

procedure TComputedStyle.SetTextSizeAdjust(Value: TCSSValue);
begin
  PStyleTextData(ForWriting(TStyleGroupID.kText)).TextSizeAdjust := Value;
end;

function TComputedStyle.TextOrientation: TCSSValueID;
begin
  Result := PStyleTextData(FGroups[TStyleGroupID.kText].Data).TextOrientation;
end;

procedure TComputedStyle.SetTextOrientation(Value: TCSSValueID);
begin
  PStyleTextData(ForWriting(TStyleGroupID.kText)).TextOrientation := Value;
end;

function TComputedStyle.AccentColor: TCSSValue;
begin
  Result := PStyleTextData(FGroups[TStyleGroupID.kText].Data).AccentColor;
end;

procedure TComputedStyle.SetAccentColor(Value: TCSSValue);
begin
  PStyleTextData(ForWriting(TStyleGroupID.kText)).AccentColor := Value;
end;

function TComputedStyle.CaretColor: TCSSValue;
begin
  Result := PStyleTextData(FGroups[TStyleGroupID.kText].Data).CaretColor;
end;

procedure TComputedStyle.SetCaretColor(Value: TCSSValue);
begin
  PStyleTextData(ForWriting(TStyleGroupID.kText)).CaretColor := Value;
end;

function TComputedStyle.DynamicRangeLimit: TCSSValue;
begin
  Result := PStyleTextData(FGroups[TStyleGroupID.kText].Data).DynamicRangeLimit;
end;

procedure TComputedStyle.SetDynamicRangeLimit(Value: TCSSValue);
begin
  PStyleTextData(ForWriting(TStyleGroupID.kText)).DynamicRangeLimit := Value;
end;

function TComputedStyle.EmptyCells: TCSSValueID;
begin
  Result := PStyleTextData(FGroups[TStyleGroupID.kText].Data).EmptyCells;
end;

procedure TComputedStyle.SetEmptyCells(Value: TCSSValueID);
begin
  PStyleTextData(ForWriting(TStyleGroupID.kText)).EmptyCells := Value;
end;

function TComputedStyle.HyphenateCharacter: TCSSValue;
begin
  Result := PStyleTextData(FGroups[TStyleGroupID.kText].Data).HyphenateCharacter;
end;

procedure TComputedStyle.SetHyphenateCharacter(Value: TCSSValue);
begin
  PStyleTextData(ForWriting(TStyleGroupID.kText)).HyphenateCharacter := Value;
end;

function TComputedStyle.HyphenateLimitChars: TCSSValue;
begin
  Result := PStyleTextData(FGroups[TStyleGroupID.kText].Data).HyphenateLimitChars;
end;

procedure TComputedStyle.SetHyphenateLimitChars(Value: TCSSValue);
begin
  PStyleTextData(ForWriting(TStyleGroupID.kText)).HyphenateLimitChars := Value;
end;

function TComputedStyle.Hyphens: TCSSValueID;
begin
  Result := PStyleTextData(FGroups[TStyleGroupID.kText].Data).Hyphens;
end;

procedure TComputedStyle.SetHyphens(Value: TCSSValueID);
begin
  PStyleTextData(ForWriting(TStyleGroupID.kText)).Hyphens := Value;
end;

function TComputedStyle.ImageOrientation: TCSSValue;
begin
  Result := PStyleTextData(FGroups[TStyleGroupID.kText].Data).ImageOrientation;
end;

procedure TComputedStyle.SetImageOrientation(Value: TCSSValue);
begin
  PStyleTextData(ForWriting(TStyleGroupID.kText)).ImageOrientation := Value;
end;

function TComputedStyle.ImageRendering: TCSSValueID;
begin
  Result := PStyleTextData(FGroups[TStyleGroupID.kText].Data).ImageRendering;
end;

procedure TComputedStyle.SetImageRendering(Value: TCSSValueID);
begin
  PStyleTextData(ForWriting(TStyleGroupID.kText)).ImageRendering := Value;
end;

function TComputedStyle.Interactivity: TCSSValueID;
begin
  Result := PStyleTextData(FGroups[TStyleGroupID.kText].Data).Interactivity;
end;

procedure TComputedStyle.SetInteractivity(Value: TCSSValueID);
begin
  PStyleTextData(ForWriting(TStyleGroupID.kText)).Interactivity := Value;
end;

function TComputedStyle.InternalEmptyLineHeight: TCSSValueID;
begin
  Result := PStyleTextData(FGroups[TStyleGroupID.kText].Data).InternalEmptyLineHeight;
end;

procedure TComputedStyle.SetInternalEmptyLineHeight(Value: TCSSValueID);
begin
  PStyleTextData(ForWriting(TStyleGroupID.kText)).InternalEmptyLineHeight := Value;
end;

function TComputedStyle.InterpolateSize: TCSSValueID;
begin
  Result := PStyleTextData(FGroups[TStyleGroupID.kText].Data).InterpolateSize;
end;

procedure TComputedStyle.SetInterpolateSize(Value: TCSSValueID);
begin
  PStyleTextData(ForWriting(TStyleGroupID.kText)).InterpolateSize := Value;
end;

function TComputedStyle.LineBreak: TCSSValueID;
begin
  Result := PStyleTextData(FGroups[TStyleGroupID.kText].Data).LineBreak;
end;

procedure TComputedStyle.SetLineBreak(Value: TCSSValueID);
begin
  PStyleTextData(ForWriting(TStyleGroupID.kText)).LineBreak := Value;
end;

function TComputedStyle.ListStyleImage: TCSSValue;
begin
  Result := PStyleTextData(FGroups[TStyleGroupID.kText].Data).ListStyleImage;
end;

procedure TComputedStyle.SetListStyleImage(Value: TCSSValue);
begin
  PStyleTextData(ForWriting(TStyleGroupID.kText)).ListStyleImage := Value;
end;

function TComputedStyle.ListStyleType: TCSSValue;
begin
  Result := PStyleTextData(FGroups[TStyleGroupID.kText].Data).ListStyleType;
end;

procedure TComputedStyle.SetListStyleType(Value: TCSSValue);
begin
  PStyleTextData(ForWriting(TStyleGroupID.kText)).ListStyleType := Value;
end;

function TComputedStyle.MathShift: TCSSValueID;
begin
  Result := PStyleTextData(FGroups[TStyleGroupID.kText].Data).MathShift;
end;

procedure TComputedStyle.SetMathShift(Value: TCSSValueID);
begin
  PStyleTextData(ForWriting(TStyleGroupID.kText)).MathShift := Value;
end;

function TComputedStyle.MathStyle: TCSSValueID;
begin
  Result := PStyleTextData(FGroups[TStyleGroupID.kText].Data).MathStyle;
end;

procedure TComputedStyle.SetMathStyle(Value: TCSSValueID);
begin
  PStyleTextData(ForWriting(TStyleGroupID.kText)).MathStyle := Value;
end;

function TComputedStyle.Orphans: LongInt;
begin
  Result := PStyleTextData(FGroups[TStyleGroupID.kText].Data).Orphans;
end;

procedure TComputedStyle.SetOrphans(Value: LongInt);
begin
  PStyleTextData(ForWriting(TStyleGroupID.kText)).Orphans := Value;
end;

function TComputedStyle.OverflowWrap: TCSSValueID;
begin
  Result := PStyleTextData(FGroups[TStyleGroupID.kText].Data).OverflowWrap;
end;

procedure TComputedStyle.SetOverflowWrap(Value: TCSSValueID);
begin
  PStyleTextData(ForWriting(TStyleGroupID.kText)).OverflowWrap := Value;
end;

function TComputedStyle.Quotes: TCSSValue;
begin
  Result := PStyleTextData(FGroups[TStyleGroupID.kText].Data).Quotes;
end;

procedure TComputedStyle.SetQuotes(Value: TCSSValue);
begin
  PStyleTextData(ForWriting(TStyleGroupID.kText)).Quotes := Value;
end;

function TComputedStyle.RubyAlign: TCSSValueID;
begin
  Result := PStyleTextData(FGroups[TStyleGroupID.kText].Data).RubyAlign;
end;

procedure TComputedStyle.SetRubyAlign(Value: TCSSValueID);
begin
  PStyleTextData(ForWriting(TStyleGroupID.kText)).RubyAlign := Value;
end;

function TComputedStyle.RubyPosition: TCSSValueID;
begin
  Result := PStyleTextData(FGroups[TStyleGroupID.kText].Data).RubyPosition;
end;

procedure TComputedStyle.SetRubyPosition(Value: TCSSValueID);
begin
  PStyleTextData(ForWriting(TStyleGroupID.kText)).RubyPosition := Value;
end;

function TComputedStyle.ScrollbarColor: TCSSValue;
begin
  Result := PStyleTextData(FGroups[TStyleGroupID.kText].Data).ScrollbarColor;
end;

procedure TComputedStyle.SetScrollbarColor(Value: TCSSValue);
begin
  PStyleTextData(ForWriting(TStyleGroupID.kText)).ScrollbarColor := Value;
end;

function TComputedStyle.Speak: TCSSValueID;
begin
  Result := PStyleTextData(FGroups[TStyleGroupID.kText].Data).Speak;
end;

procedure TComputedStyle.SetSpeak(Value: TCSSValueID);
begin
  PStyleTextData(ForWriting(TStyleGroupID.kText)).Speak := Value;
end;

function TComputedStyle.TabSize: TCSSValue;
begin
  Result := PStyleTextData(FGroups[TStyleGroupID.kText].Data).TabSize;
end;

procedure TComputedStyle.SetTabSize(Value: TCSSValue);
begin
  PStyleTextData(ForWriting(TStyleGroupID.kText)).TabSize := Value;
end;

function TComputedStyle.TextAlignLast: TCSSValueID;
begin
  Result := PStyleTextData(FGroups[TStyleGroupID.kText].Data).TextAlignLast;
end;

procedure TComputedStyle.SetTextAlignLast(Value: TCSSValueID);
begin
  PStyleTextData(ForWriting(TStyleGroupID.kText)).TextAlignLast := Value;
end;

function TComputedStyle.TextAutospace: TCSSValueID;
begin
  Result := PStyleTextData(FGroups[TStyleGroupID.kText].Data).TextAutospace;
end;

procedure TComputedStyle.SetTextAutospace(Value: TCSSValueID);
begin
  PStyleTextData(ForWriting(TStyleGroupID.kText)).TextAutospace := Value;
end;

function TComputedStyle.TextBoxEdge: TCSSValue;
begin
  Result := PStyleTextData(FGroups[TStyleGroupID.kText].Data).TextBoxEdge;
end;

procedure TComputedStyle.SetTextBoxEdge(Value: TCSSValue);
begin
  PStyleTextData(ForWriting(TStyleGroupID.kText)).TextBoxEdge := Value;
end;

function TComputedStyle.TextCombineUpright: TCSSValueID;
begin
  Result := PStyleTextData(FGroups[TStyleGroupID.kText].Data).TextCombineUpright;
end;

procedure TComputedStyle.SetTextCombineUpright(Value: TCSSValueID);
begin
  PStyleTextData(ForWriting(TStyleGroupID.kText)).TextCombineUpright := Value;
end;

function TComputedStyle.TextDecorationSkipInk: TCSSValueID;
begin
  Result := PStyleTextData(FGroups[TStyleGroupID.kText].Data).TextDecorationSkipInk;
end;

procedure TComputedStyle.SetTextDecorationSkipInk(Value: TCSSValueID);
begin
  PStyleTextData(ForWriting(TStyleGroupID.kText)).TextDecorationSkipInk := Value;
end;

function TComputedStyle.TextEmphasisColor: TCSSValue;
begin
  Result := PStyleTextData(FGroups[TStyleGroupID.kText].Data).TextEmphasisColor;
end;

procedure TComputedStyle.SetTextEmphasisColor(Value: TCSSValue);
begin
  PStyleTextData(ForWriting(TStyleGroupID.kText)).TextEmphasisColor := Value;
end;

function TComputedStyle.TextEmphasisPosition: TCSSValue;
begin
  Result := PStyleTextData(FGroups[TStyleGroupID.kText].Data).TextEmphasisPosition;
end;

procedure TComputedStyle.SetTextEmphasisPosition(Value: TCSSValue);
begin
  PStyleTextData(ForWriting(TStyleGroupID.kText)).TextEmphasisPosition := Value;
end;

function TComputedStyle.TextFit: TCSSValue;
begin
  Result := PStyleTextData(FGroups[TStyleGroupID.kText].Data).TextFit;
end;

procedure TComputedStyle.SetTextFit(Value: TCSSValue);
begin
  PStyleTextData(ForWriting(TStyleGroupID.kText)).TextFit := Value;
end;

function TComputedStyle.TextIndent: TCSSValue;
begin
  Result := PStyleTextData(FGroups[TStyleGroupID.kText].Data).TextIndent;
end;

procedure TComputedStyle.SetTextIndent(Value: TCSSValue);
begin
  PStyleTextData(ForWriting(TStyleGroupID.kText)).TextIndent := Value;
end;

function TComputedStyle.TextJustify: TCSSValueID;
begin
  Result := PStyleTextData(FGroups[TStyleGroupID.kText].Data).TextJustify;
end;

procedure TComputedStyle.SetTextJustify(Value: TCSSValueID);
begin
  PStyleTextData(ForWriting(TStyleGroupID.kText)).TextJustify := Value;
end;

function TComputedStyle.TextShadow: TCSSValue;
begin
  Result := PStyleTextData(FGroups[TStyleGroupID.kText].Data).TextShadow;
end;

procedure TComputedStyle.SetTextShadow(Value: TCSSValue);
begin
  PStyleTextData(ForWriting(TStyleGroupID.kText)).TextShadow := Value;
end;

function TComputedStyle.TextUnderlineOffset: TLength;
begin
  Result := PStyleTextData(FGroups[TStyleGroupID.kText].Data).TextUnderlineOffset;
end;

procedure TComputedStyle.SetTextUnderlineOffset(const Value: TLength);
begin
  PStyleTextData(ForWriting(TStyleGroupID.kText)).TextUnderlineOffset := Value;
end;

function TComputedStyle.TextUnderlinePosition: TCSSValue;
begin
  Result := PStyleTextData(FGroups[TStyleGroupID.kText].Data).TextUnderlinePosition;
end;

procedure TComputedStyle.SetTextUnderlinePosition(Value: TCSSValue);
begin
  PStyleTextData(ForWriting(TStyleGroupID.kText)).TextUnderlinePosition := Value;
end;

function TComputedStyle.UserSelect: TCSSValueID;
begin
  Result := PStyleTextData(FGroups[TStyleGroupID.kText].Data).UserSelect;
end;

procedure TComputedStyle.SetUserSelect(Value: TCSSValueID);
begin
  PStyleTextData(ForWriting(TStyleGroupID.kText)).UserSelect := Value;
end;

function TComputedStyle.WebkitTapHighlightColor: TCSSValue;
begin
  Result := PStyleTextData(FGroups[TStyleGroupID.kText].Data).WebkitTapHighlightColor;
end;

procedure TComputedStyle.SetWebkitTapHighlightColor(Value: TCSSValue);
begin
  PStyleTextData(ForWriting(TStyleGroupID.kText)).WebkitTapHighlightColor := Value;
end;

function TComputedStyle.WebkitTextFillColor: TCSSValue;
begin
  Result := PStyleTextData(FGroups[TStyleGroupID.kText].Data).WebkitTextFillColor;
end;

procedure TComputedStyle.SetWebkitTextFillColor(Value: TCSSValue);
begin
  PStyleTextData(ForWriting(TStyleGroupID.kText)).WebkitTextFillColor := Value;
end;

function TComputedStyle.WebkitTextSecurity: TCSSValueID;
begin
  Result := PStyleTextData(FGroups[TStyleGroupID.kText].Data).WebkitTextSecurity;
end;

procedure TComputedStyle.SetWebkitTextSecurity(Value: TCSSValueID);
begin
  PStyleTextData(ForWriting(TStyleGroupID.kText)).WebkitTextSecurity := Value;
end;

function TComputedStyle.WebkitTextStrokeColor: TCSSValue;
begin
  Result := PStyleTextData(FGroups[TStyleGroupID.kText].Data).WebkitTextStrokeColor;
end;

procedure TComputedStyle.SetWebkitTextStrokeColor(Value: TCSSValue);
begin
  PStyleTextData(ForWriting(TStyleGroupID.kText)).WebkitTextStrokeColor := Value;
end;

function TComputedStyle.WebkitTextStrokeWidth: Single;
begin
  Result := PStyleTextData(FGroups[TStyleGroupID.kText].Data).WebkitTextStrokeWidth;
end;

procedure TComputedStyle.SetWebkitTextStrokeWidth(Value: Single);
begin
  PStyleTextData(ForWriting(TStyleGroupID.kText)).WebkitTextStrokeWidth := Value;
end;

function TComputedStyle.WebkitUserModify: TCSSValueID;
begin
  Result := PStyleTextData(FGroups[TStyleGroupID.kText].Data).WebkitUserModify;
end;

procedure TComputedStyle.SetWebkitUserModify(Value: TCSSValueID);
begin
  PStyleTextData(ForWriting(TStyleGroupID.kText)).WebkitUserModify := Value;
end;

function TComputedStyle.Widows: LongInt;
begin
  Result := PStyleTextData(FGroups[TStyleGroupID.kText].Data).Widows;
end;

procedure TComputedStyle.SetWidows(Value: LongInt);
begin
  PStyleTextData(ForWriting(TStyleGroupID.kText)).Widows := Value;
end;

function TComputedStyle.WordBreak: TCSSValueID;
begin
  Result := PStyleTextData(FGroups[TStyleGroupID.kText].Data).WordBreak;
end;

procedure TComputedStyle.SetWordBreak(Value: TCSSValueID);
begin
  PStyleTextData(ForWriting(TStyleGroupID.kText)).WordBreak := Value;
end;

function TComputedStyle.TextDecorations: TAppliedTextDecorations;
begin
  Result := PStyleTextData(FGroups[TStyleGroupID.kText].Data).TextDecorations;
end;

procedure TComputedStyle.SetTextDecorations(Value: TAppliedTextDecorations);
begin
  PStyleTextData(ForWriting(TStyleGroupID.kText)).TextDecorations := Value;
end;

function TComputedStyle.ClipRule: TCSSValueID;
begin
  Result := PStyleSvgTextData(FGroups[TStyleGroupID.kSvgText].Data).ClipRule;
end;

procedure TComputedStyle.SetClipRule(Value: TCSSValueID);
begin
  PStyleSvgTextData(ForWriting(TStyleGroupID.kSvgText)).ClipRule := Value;
end;

function TComputedStyle.ColorInterpolation: TCSSValueID;
begin
  Result := PStyleSvgTextData(FGroups[TStyleGroupID.kSvgText].Data).ColorInterpolation;
end;

procedure TComputedStyle.SetColorInterpolation(Value: TCSSValueID);
begin
  PStyleSvgTextData(ForWriting(TStyleGroupID.kSvgText)).ColorInterpolation := Value;
end;

function TComputedStyle.ColorInterpolationFilters: TCSSValueID;
begin
  Result := PStyleSvgTextData(FGroups[TStyleGroupID.kSvgText].Data).ColorInterpolationFilters;
end;

procedure TComputedStyle.SetColorInterpolationFilters(Value: TCSSValueID);
begin
  PStyleSvgTextData(ForWriting(TStyleGroupID.kSvgText)).ColorInterpolationFilters := Value;
end;

function TComputedStyle.ColorRendering: TCSSValueID;
begin
  Result := PStyleSvgTextData(FGroups[TStyleGroupID.kSvgText].Data).ColorRendering;
end;

procedure TComputedStyle.SetColorRendering(Value: TCSSValueID);
begin
  PStyleSvgTextData(ForWriting(TStyleGroupID.kSvgText)).ColorRendering := Value;
end;

function TComputedStyle.DominantBaseline: TCSSValueID;
begin
  Result := PStyleSvgTextData(FGroups[TStyleGroupID.kSvgText].Data).DominantBaseline;
end;

procedure TComputedStyle.SetDominantBaseline(Value: TCSSValueID);
begin
  PStyleSvgTextData(ForWriting(TStyleGroupID.kSvgText)).DominantBaseline := Value;
end;

function TComputedStyle.Fill: TCSSValue;
begin
  Result := PStyleSvgTextData(FGroups[TStyleGroupID.kSvgText].Data).Fill;
end;

procedure TComputedStyle.SetFill(Value: TCSSValue);
begin
  PStyleSvgTextData(ForWriting(TStyleGroupID.kSvgText)).Fill := Value;
end;

function TComputedStyle.FillOpacity: Single;
begin
  Result := PStyleSvgTextData(FGroups[TStyleGroupID.kSvgText].Data).FillOpacity;
end;

procedure TComputedStyle.SetFillOpacity(Value: Single);
begin
  PStyleSvgTextData(ForWriting(TStyleGroupID.kSvgText)).FillOpacity := Value;
end;

function TComputedStyle.FillRule: TCSSValueID;
begin
  Result := PStyleSvgTextData(FGroups[TStyleGroupID.kSvgText].Data).FillRule;
end;

procedure TComputedStyle.SetFillRule(Value: TCSSValueID);
begin
  PStyleSvgTextData(ForWriting(TStyleGroupID.kSvgText)).FillRule := Value;
end;

function TComputedStyle.MarkerEnd: TCSSValue;
begin
  Result := PStyleSvgTextData(FGroups[TStyleGroupID.kSvgText].Data).MarkerEnd;
end;

procedure TComputedStyle.SetMarkerEnd(Value: TCSSValue);
begin
  PStyleSvgTextData(ForWriting(TStyleGroupID.kSvgText)).MarkerEnd := Value;
end;

function TComputedStyle.MarkerMid: TCSSValue;
begin
  Result := PStyleSvgTextData(FGroups[TStyleGroupID.kSvgText].Data).MarkerMid;
end;

procedure TComputedStyle.SetMarkerMid(Value: TCSSValue);
begin
  PStyleSvgTextData(ForWriting(TStyleGroupID.kSvgText)).MarkerMid := Value;
end;

function TComputedStyle.MarkerStart: TCSSValue;
begin
  Result := PStyleSvgTextData(FGroups[TStyleGroupID.kSvgText].Data).MarkerStart;
end;

procedure TComputedStyle.SetMarkerStart(Value: TCSSValue);
begin
  PStyleSvgTextData(ForWriting(TStyleGroupID.kSvgText)).MarkerStart := Value;
end;

function TComputedStyle.PaintOrder: TCSSValue;
begin
  Result := PStyleSvgTextData(FGroups[TStyleGroupID.kSvgText].Data).PaintOrder;
end;

procedure TComputedStyle.SetPaintOrder(Value: TCSSValue);
begin
  PStyleSvgTextData(ForWriting(TStyleGroupID.kSvgText)).PaintOrder := Value;
end;

function TComputedStyle.ShapeRendering: TCSSValueID;
begin
  Result := PStyleSvgTextData(FGroups[TStyleGroupID.kSvgText].Data).ShapeRendering;
end;

procedure TComputedStyle.SetShapeRendering(Value: TCSSValueID);
begin
  PStyleSvgTextData(ForWriting(TStyleGroupID.kSvgText)).ShapeRendering := Value;
end;

function TComputedStyle.Stroke: TCSSValue;
begin
  Result := PStyleSvgTextData(FGroups[TStyleGroupID.kSvgText].Data).Stroke;
end;

procedure TComputedStyle.SetStroke(Value: TCSSValue);
begin
  PStyleSvgTextData(ForWriting(TStyleGroupID.kSvgText)).Stroke := Value;
end;

function TComputedStyle.StrokeDasharray: TCSSValue;
begin
  Result := PStyleSvgTextData(FGroups[TStyleGroupID.kSvgText].Data).StrokeDasharray;
end;

procedure TComputedStyle.SetStrokeDasharray(Value: TCSSValue);
begin
  PStyleSvgTextData(ForWriting(TStyleGroupID.kSvgText)).StrokeDasharray := Value;
end;

function TComputedStyle.StrokeDashoffset: TCSSValue;
begin
  Result := PStyleSvgTextData(FGroups[TStyleGroupID.kSvgText].Data).StrokeDashoffset;
end;

procedure TComputedStyle.SetStrokeDashoffset(Value: TCSSValue);
begin
  PStyleSvgTextData(ForWriting(TStyleGroupID.kSvgText)).StrokeDashoffset := Value;
end;

function TComputedStyle.StrokeLinecap: TCSSValueID;
begin
  Result := PStyleSvgTextData(FGroups[TStyleGroupID.kSvgText].Data).StrokeLinecap;
end;

procedure TComputedStyle.SetStrokeLinecap(Value: TCSSValueID);
begin
  PStyleSvgTextData(ForWriting(TStyleGroupID.kSvgText)).StrokeLinecap := Value;
end;

function TComputedStyle.StrokeLinejoin: TCSSValueID;
begin
  Result := PStyleSvgTextData(FGroups[TStyleGroupID.kSvgText].Data).StrokeLinejoin;
end;

procedure TComputedStyle.SetStrokeLinejoin(Value: TCSSValueID);
begin
  PStyleSvgTextData(ForWriting(TStyleGroupID.kSvgText)).StrokeLinejoin := Value;
end;

function TComputedStyle.StrokeMiterlimit: Single;
begin
  Result := PStyleSvgTextData(FGroups[TStyleGroupID.kSvgText].Data).StrokeMiterlimit;
end;

procedure TComputedStyle.SetStrokeMiterlimit(Value: Single);
begin
  PStyleSvgTextData(ForWriting(TStyleGroupID.kSvgText)).StrokeMiterlimit := Value;
end;

function TComputedStyle.StrokeOpacity: Single;
begin
  Result := PStyleSvgTextData(FGroups[TStyleGroupID.kSvgText].Data).StrokeOpacity;
end;

procedure TComputedStyle.SetStrokeOpacity(Value: Single);
begin
  PStyleSvgTextData(ForWriting(TStyleGroupID.kSvgText)).StrokeOpacity := Value;
end;

function TComputedStyle.StrokeWidth: TCSSValue;
begin
  Result := PStyleSvgTextData(FGroups[TStyleGroupID.kSvgText].Data).StrokeWidth;
end;

procedure TComputedStyle.SetStrokeWidth(Value: TCSSValue);
begin
  PStyleSvgTextData(ForWriting(TStyleGroupID.kSvgText)).StrokeWidth := Value;
end;

function TComputedStyle.TextAnchor: TCSSValueID;
begin
  Result := PStyleSvgTextData(FGroups[TStyleGroupID.kSvgText].Data).TextAnchor;
end;

procedure TComputedStyle.SetTextAnchor(Value: TCSSValueID);
begin
  PStyleSvgTextData(ForWriting(TStyleGroupID.kSvgText)).TextAnchor := Value;
end;

