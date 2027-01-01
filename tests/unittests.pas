{ unittests - all unit tests in one program: unittests [part of a name ...]
  Copyright (c) 2026 telperion2025. BSD licence, see LICENSE. }
program unittests;

{$mode delphi}{$H+}

uses
  blaise.testing, base.allocator.small_blocks, affine_transform_unittest, animation_unittest,
    scroll_animator_unittest, auto_reset_unittest,
    base64_unittest, bits_unittest, content.page_process, isolation_unittest, page_channel_unittest,
    web_contents_unittest,
  block_layout_algorithm_unittest, boringssl_unittest, boringssl_pki_unittest, boringssl_ssl_unittest, net_unittest,
  net_websockets_unittest,
  net_dns_unittest, net_http_unittest, net_spdy_unittest, net_cookies_unittest, net_session_unittest,
  net_filter_unittest, brotli_unittest, browser_unittest, file_url_unittest, bytecode_array_writer_unittest,
    bytecode_generator_unittest,
  bytecode_register_optimizer_unittest, bytecodes_unittest, callback_unittest, cascade_layer_unittest,
  character_unittest, color_unittest, compositing_reason_finder_unittest, compression_utils_unittest,
  constant_array_builder_unittest, counter_style_unittest, css_if_parser_unittest, css_math_expression_node_unittest,
  css_parser_token_stream_unittest, css_parser_unittest, css_selector_parser_unittest, css_selector_unittest,
  css_tokenizer_unittest, css_value_unittest, css_values_unittest, css_variable_parser_unittest,
  fieldset_layout_algorithm_unittest, filters_unittest, flat_tree_unittest, flex_layout_algorithm_unittest,
  font_description_unittest, font_manager_unittest, grid_layout_algorithm_unittest, grid_track_collection_unittest,
  gurl_unittest, harfbuzz_shaper_unittest, harfbuzz_unittest, hash_unittest, heap_unittest, html5lib_unittest,
  html_srcset_parser_unittest, html_tokenizer_unittest, icu_brkiter_unittest, icu_ubidi_unittest, icu_uchar_unittest,
  icu_ucnv_unittest, image_decoder_unittest, layout_geometry_unittest, layout_locale_unittest, layout_tree_unittest,
  layout_unit_unittest, length_unittest, libm_unittest, linked_list_unittest, lru_cache_unittest,
  media_controls_unittest, media_query_unittest, nine_piece_image_grid_unittest, observer_list_unittest,
  origin_unittest, outline_painter_unittest, page_fonts_unittest, page_scripts_unittest,
  paint_artifact_compositor_unittest, parsing_unittest, pending_layer_unittest, pickle_unittest, platform_unittest,
  processes_unittest,
  pr_time_unittest, rand_util_unittest, rect_unittest, run_loop_unittest, run_segmenter_unittest,
  safe_numerics_unittest, scanner_unittest, scheme_host_port_unittest, scoped_refptr_unittest, scripts_unittest,
  scrolled_boxes_unittest,
  selector_checker_unittest, selector_query_unittest, shape_result_unittest, shaping_line_breaker_unittest,
    skia_aaclip_unittest, skia_mask_blur_unittest, skia_opts_unittest, worker_pool_unittest,
  skia_path_unittest, skia_region_unittest, skia_shapes_unittest, skrifa_bitmap_unittest, skrifa_cff_unittest,
  skrifa_unittest, small_blocks_unittest, span_reader_unittest, span_writer_unittest,
  string_number_conversions_unittest,
  string_split_unittest, string_unittest, string_util_unittest, style_cascade_unittest, style_engine_unittest,
  svg_image_unittest, svg_layout_unittest, svg_parser_utilities_unittest, svg_path_unittest,
  table_layout_utils_unittest, text_break_iterator_unittest, text_resource_decoder_unittest, time_unittest,
  time_zone_unittest, timer_unittest, token_unittest, unguessable_token_unittest, url_canon_icu_unittest,
  url_canon_unittest, url_parse_unittest, url_util_unittest, utf_string_conversions_unittest, utils_unittest,
  v8.intl_unittest, v8.source_text_module_unittest, v8_numbers_unittest, weak_ptr_unittest, wtf_unittest,
  xml_document_parser_unittest;

begin
  { blocks of up to 512 bytes come from a manager of their own from now on }
  UseSmallBlocks;
  { it was started by one of its own tests, as another process }
  if processes_unittest.RunAsChild then Exit;
  RunIfPageProcess;
  web_contents_unittest.RunIfHostile;
  { each unit says which tests it has, and then they run }
  platform_unittest.RegisterTests;
  processes_unittest.RegisterTests;
  affine_transform_unittest.RegisterTests;
  animation_unittest.RegisterTests;
  scroll_animator_unittest.RegisterTests;
  auto_reset_unittest.RegisterTests;
  bits_unittest.RegisterTests;
  block_layout_algorithm_unittest.RegisterTests;
  boringssl_unittest.RegisterTests;
  boringssl_pki_unittest.RegisterTests;
  boringssl_ssl_unittest.RegisterTests;
  net_unittest.RegisterTests;
  net_websockets_unittest.RegisterTests;
  net_dns_unittest.RegisterTests;
  net_http_unittest.RegisterTests;
  net_spdy_unittest.RegisterTests;
  net_cookies_unittest.RegisterTests;
  net_session_unittest.RegisterTests;
  net_filter_unittest.RegisterTests;
  bytecode_array_writer_unittest.RegisterTests;
  bytecode_generator_unittest.RegisterTests;
  bytecode_register_optimizer_unittest.RegisterTests;
  bytecodes_unittest.RegisterTests;
  callback_unittest.RegisterTests;
  cascade_layer_unittest.RegisterTests;
  character_unittest.RegisterTests;
  color_unittest.RegisterTests;
  compositing_reason_finder_unittest.RegisterTests;
  constant_array_builder_unittest.RegisterTests;
  counter_style_unittest.RegisterTests;
  css_if_parser_unittest.RegisterTests;
  css_math_expression_node_unittest.RegisterTests;
  css_parser_token_stream_unittest.RegisterTests;
  css_parser_unittest.RegisterTests;
  css_selector_parser_unittest.RegisterTests;
  css_selector_unittest.RegisterTests;
  css_tokenizer_unittest.RegisterTests;
  css_value_unittest.RegisterTests;
  css_values_unittest.RegisterTests;
  css_variable_parser_unittest.RegisterTests;
  fieldset_layout_algorithm_unittest.RegisterTests;
  filters_unittest.RegisterTests;
  flat_tree_unittest.RegisterTests;
  browser_unittest.RegisterTests;
  file_url_unittest.RegisterTests;
  flex_layout_algorithm_unittest.RegisterTests;
  font_description_unittest.RegisterTests;
  font_manager_unittest.RegisterTests;
  grid_layout_algorithm_unittest.RegisterTests;
  grid_track_collection_unittest.RegisterTests;
  harfbuzz_shaper_unittest.RegisterTests;
  harfbuzz_unittest.RegisterTests;
  heap_unittest.RegisterTests;
  html5lib_unittest.RegisterTests;
  html_srcset_parser_unittest.RegisterTests;
  html_tokenizer_unittest.RegisterTests;
  icu_uchar_unittest.RegisterTests;
  icu_ucnv_unittest.RegisterTests;
  icu_brkiter_unittest.RegisterTests;
  icu_ubidi_unittest.RegisterTests;
  image_decoder_unittest.RegisterTests;
  layout_geometry_unittest.RegisterTests;
  layout_locale_unittest.RegisterTests;
  layout_tree_unittest.RegisterTests;
  layout_unit_unittest.RegisterTests;
  length_unittest.RegisterTests;
  libm_unittest.RegisterTests;
  linked_list_unittest.RegisterTests;
  lru_cache_unittest.RegisterTests;
  media_controls_unittest.RegisterTests;
  media_query_unittest.RegisterTests;
  nine_piece_image_grid_unittest.RegisterTests;
  observer_list_unittest.RegisterTests;
  outline_painter_unittest.RegisterTests;
  page_fonts_unittest.RegisterTests;
  page_scripts_unittest.RegisterTests;
  browser_unittest.RegisterPageTests;
  file_url_unittest.RegisterPageTests;
  scroll_animator_unittest.RegisterPageTests;
  paint_artifact_compositor_unittest.RegisterTests;
  parsing_unittest.RegisterTests;
  pending_layer_unittest.RegisterTests;
  rect_unittest.RegisterTests;
  run_loop_unittest.RegisterTests;
  run_segmenter_unittest.RegisterTests;
  scanner_unittest.RegisterTests;
  scoped_refptr_unittest.RegisterTests;
  scripts_unittest.RegisterTests;
  scrolled_boxes_unittest.RegisterTests;
  selector_checker_unittest.RegisterTests;
  selector_query_unittest.RegisterTests;
  shape_result_unittest.RegisterTests;
  shaping_line_breaker_unittest.RegisterTests;
  skia_aaclip_unittest.RegisterTests;
  skia_mask_blur_unittest.RegisterTests;
  skia_opts_unittest.RegisterTests;
  worker_pool_unittest.RegisterTests;
  skia_path_unittest.RegisterTests;
  skia_region_unittest.RegisterTests;
  skia_shapes_unittest.RegisterTests;
  skrifa_bitmap_unittest.RegisterTests;
  skrifa_cff_unittest.RegisterTests;
  skrifa_unittest.RegisterTests;
  small_blocks_unittest.RegisterTests;
  span_reader_unittest.RegisterTests;
  span_writer_unittest.RegisterTests;
  string_number_conversions_unittest.RegisterTests;
  string_split_unittest.RegisterTests;
  string_unittest.RegisterTests;
  string_util_unittest.RegisterTests;
  style_cascade_unittest.RegisterTests;
  style_engine_unittest.RegisterTests;
  svg_image_unittest.RegisterTests;
  svg_layout_unittest.RegisterTests;
  svg_parser_utilities_unittest.RegisterTests;
  svg_path_unittest.RegisterTests;
  table_layout_utils_unittest.RegisterTests;
  text_break_iterator_unittest.RegisterTests;
  text_resource_decoder_unittest.RegisterTests;
  timer_unittest.RegisterTests;
  utf_string_conversions_unittest.RegisterTests;
  hash_unittest.RegisterTests;
  base64_unittest.RegisterTests;
  rand_util_unittest.RegisterTests;
  time_zone_unittest.RegisterTests;
  time_unittest.RegisterTests;
  pr_time_unittest.RegisterTests;
  pickle_unittest.RegisterTests;
  token_unittest.RegisterTests;
  unguessable_token_unittest.RegisterTests;
  utils_unittest.RegisterTests;
  compression_utils_unittest.RegisterTests;
  brotli_unittest.RegisterTests;
  url_parse_unittest.RegisterTests;
  url_canon_unittest.RegisterTests;
  url_canon_icu_unittest.RegisterTests;
  url_util_unittest.RegisterTests;
  safe_numerics_unittest.RegisterTests;
  scheme_host_port_unittest.RegisterTests;
  origin_unittest.RegisterTests;
  gurl_unittest.RegisterTests;
  v8.intl_unittest.RegisterTests;
  v8.source_text_module_unittest.RegisterTests;
  v8_numbers_unittest.RegisterTests;
  weak_ptr_unittest.RegisterTests;
  wtf_unittest.RegisterTests;
  xml_document_parser_unittest.RegisterTests;
  isolation_unittest.RegisterTests;
  page_channel_unittest.RegisterTests;
  web_contents_unittest.RegisterTests;
  RUN_ALL_TESTS;
end.
