{ blink.core_initializer - makes scripts and pages ready, once. After Chromium 150's
  third_party/blink/renderer/core/core_initializer.*. Copyright 2008, 2012 Google Inc., The Chromium Authors. Pascal
  version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE. }
unit blink.core_initializer;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

procedure InitializeCore;
{ one task, and what belongs behind it. False if there is none }
function RunTask: Boolean;

implementation

uses
  blaise.platform, v8.bootstrapper, v8.compilation_cache, v8.heap, blink.heap,
  blink.block_node, blink.computed_style, blink.constraint_space, blink.exclusion_space, blink.font,
  blink.fragment_builder, blink.grid_data, blink.grid_line_resolver, blink.grid_node, blink.grid_placement,
  blink.grid_track_collection, blink.inline_box_state, blink.inline_item, blink.inline_node, blink.layout_object,
  blink.layout_result, blink.line_info, blink.shape_result, blink.svg_layout_data, blink.svg_text_data,
  blink.table_borders, blink.table_types, blink.base_rendering_context_2d, blink.blob, blink.canvas_path,
    blink.canvas_style,
  blink.custom_element, blink.css_style_declaration, blink.undo_stack, blink.css_style_sheet, blink.dom_geometry,
  blink.element_geometry, blink.event_handler, blink.element_inner_text, blink.html_style_elements, blink.page_layout,
  blink.dom_methods, blink.dom_url, blink.dom_origin, blink.dom_window, blink.event, blink.event_loop,
  blink.focus_controller, blink.form_controls, blink.form_data, blink.html_canvas_element, blink.html_media_element,
  blink.html_track_element, blink.intersection_observer, blink.miscellaneous_operations,
  blink.observable, blink.pipe_to_engine, blink.queuing_strategy_common, blink.readable_stream, blink.tee_engine,
  blink.transform_stream, blink.writable_stream, blink.resize_observer, blink.scroll_anchor, blink.performance,
  blink.text_track,
  blink.vtt_cue, blink.html_dialogs, blink.html_elements, blink.html_image_element, blink.html_meta_element,
  blink.html_methods, blink.html_frame_elements, blink.html_plugin_element, blink.font_face, blink.fetch_headers,
  blink.fetch_body, blink.fetch_request, blink.fetch_response, blink.xml_http_request, blink.worker_global_scope,
  blink.structured_clone_objects, blink.dedicated_worker, blink.image_bitmap, blink.image_bitmap_factories,
  blink.image_bitmap_rendering_context, blink.image_data, blink.local_frame, blink.message_port, blink.data_transfer,
  blink.dom_window_storage, blink.drag_controller, blink.element_fragment_anchor, blink.modulator,
  blink.mutation_observer, blink.node_iterator, blink.node_list, blink.offscreen_canvas, blink.range,
  blink.reflection, blink.selection, blink.page_editing, blink.clipboard_commands, blink.control_mouse,
  blink.script_controller,
  blink.script_loader, blink.text_metrics, blink.unified_heap,
  blink.event_source, blink.dom_websocket, blink.html_preload_scanner,
  blink.animation, blink.css_animations, blink.element_animation, blink.scroll_animator,
  blink.compression_stream, blink.text_decoder_stream,
  blink.text_encoder, blink.crypto;

{ Each unit tells the bindings here which operations of the IDL files it carries out, and hangs its procedures into the
  places where units further down call them. The order matters in a few places: engine and heaps come first, frames and
  scripts last. Called once, when the program starts. }
{ Styles and all that is made while a page is laid out. A script that has this done again and again without ending leaves
  them behind by the million, and blink.heap may throw them away then. Those that only one unit knows are named there. }
procedure NameLayoutClasses;
begin
  AddLayoutClasses([
    TConstraintSpace, TConstraintSpaceData, TBoxData, TBoxFragmentBuilder, TDerivedGeometry, TExclusionArea,
    TExclusionShapeData, TExclusionSpaceData, TFragmentItem, TFragmentItems, TFragmentItemsBuilderBase, TGridCache,
    TGridItem, TGridItems, TGridLayoutData, TGridLayoutTree, TGridLineResolver, TGridPlacementData, TGridSizingTree,
    TGridTrackBaselines, TGridTrackCollectionBase, TInlineBoxState, TInlineBreakToken, TInlineChildLayoutContext,
    TInlineItem, TInlineItemResult, TInlineItemsData, TInlineLayoutStateStack, TLayoutAlgorithm, TLayoutObject,
    TLayoutResult, TLineInfo, TListItemData, TLogicalLineItem, TLogicalLineItems, TMarkerData, TPhysicalFragment,
    TSVGInlineNodeData, TSVGLayoutData, TSVGTextFragment, TSectionFragmentData, TTableBorders, TTableFragmentData,
    TTableSpaceData, TComputedStyle, TFont, TFontDataForRangeSet, TShapeResultBase, TShapeResultRun, TStyleGroup]);
end;

procedure InitializeCore;
begin
  InitializeV8;
  { From here on the garbage collectors of V8 and of Blink work as one. }
  JoinHeaps;
  RegisterEvents;
  RegisterReflection;
  RegisterNodeLists;
  RegisterDOMMethods;
  RegisterRanges;
  RegisterTraversals;
  RegisterMutationObservers;
  RegisterCustomElements;
  RegisterScriptElements;
  RegisterFrameElements;
  RegisterPluginElements;
  RegisterBlobs;
  RegisterFormData;
  RegisterFormControls;
  RegisterHTMLMethods;
  RegisterDialogs;
  RegisterMessaging;
  RegisterUrls;
  RegisterOrigins;
  RegisterWindows;
  RegisterStorage;
  RegisterStyleDeclarations;
  RegisterStyleSheets;
  RegisterStyleElements;
  RegisterGeometry;
  RegisterElementGeometry;
  RegisterFocus;
  RegisterAnimations;
  RegisterCSSAnimations;
  RegisterElementAnimations;
  RegisterFragmentAnchors;
  RegisterInput;
  RegisterSelection;
  RegisterPageEditing;
  RegisterClipboard;
  RegisterControlMouse;
  RegisterDataTransfer;
  RegisterDrag;
  RegisterImageElements;
  RegisterTextTracks;
  RegisterVTTCues;
  RegisterTrackElements;
  RegisterMediaElements;
  { sizes are told before what is in sight }
  RegisterObservables;
  InitializeStreamObjects;
  RegisterQueuingStrategies;
  RegisterReadableStreams;
  RegisterWritableStreams;
  RegisterTransformStreams;
  RegisterTee;
  RegisterPipes;
  RegisterResizeObservers;
  RegisterScrollAnchors;
  RegisterPerformance;
  RegisterIntersectionObservers;
  RegisterMetaElements;
  RegisterCanvasElements;
  RegisterOffscreenCanvases;
  RegisterCanvasPaths;
  RegisterCanvasStyles;
  RegisterTextMetrics;
  RegisterImageData;
  RegisterImageBitmaps;
  RegisterBitmapFactories;
  RegisterBitmapRenderer;
  RegisterFontFaces;
  RegisterHeaders;
  RegisterBodies;
  RegisterRequests;
  RegisterResponses;
  RegisterXMLHttpRequests;
  RegisterEventSources;
  RegisterWebSockets;
  RegisterWorkerScopes;
  RegisterEncoding;
  RegisterEncodingStreams;
  RegisterCompressionStreams;
  RegisterCrypto;
  RegisterCloneOfObjects;
  RegisterWorkers;
  RegisterContext2D;
  { Units about the tree do not know the layout. They call these variables, which without a layout do something simpler.
    }
  InnerTextOf := SeenText;
  IsRendered := IsFocusableByStyle;
  RegisterUndo;
  RegisterScrolling;
  InitializeFrames;
  RegisterPreloadScanner;
  InitializeScripts;
  InitializeModulator;
  NameLayoutClasses;
  { A script that wants more than its share of the memory is stopped before the computer runs out of it. }
  if (MemoryOfMachine > 0) and (MemoryOfMachine div 4 < HeapMaximum) then
    HeapMaximum := MemoryOfMachine div 4;
  HeapStep := ShareOfMemory(16 * 1024 * 1024, 64 * 1024 * 1024, 128);
  { scripts that may be needed again. What they are compiled to takes some times as much as their text }
  if (MemoryOfMachine > 0) and (MemoryOfMachine div 512 < CompilationCacheLimit) then
    CompilationCacheLimit := MemoryOfMachine div 512;
end;

{ What the program calls over and over. Between two tasks nothing is on the stack that holds objects, which makes it the
  best moment to collect garbage. }
function RunTask: Boolean;
begin
  Result := RunNextTask;
  CollectBothIfNeeded;
end;

end.
