{ unittests - all unit tests in one program: unittests [part of a name ...]
  Copyright (c) 2026 telperion2025. BSD licence, see LICENSE. }
program unittests;

{$mode delphi}{$H+}

uses
  blaise.testing, auto_reset_unittest, base64_unittest, bits_unittest, brotli_unittest, callback_unittest,
  cascade_layer_unittest, color_unittest, compression_utils_unittest, css_if_parser_unittest,
  css_math_expression_node_unittest, css_parser_token_stream_unittest, css_parser_unittest,
  css_selector_parser_unittest, css_selector_unittest, css_tokenizer_unittest, css_value_unittest,
  css_values_unittest, css_variable_parser_unittest, flat_tree_unittest, gurl_unittest, harfbuzz_unittest,
  hash_unittest, html5lib_unittest, html_tokenizer_unittest, icu_brkiter_unittest, icu_ubidi_unittest,
  icu_uchar_unittest, icu_ucnv_unittest, layout_unit_unittest, length_unittest, linked_list_unittest,
  lru_cache_unittest, media_query_unittest, observer_list_unittest, origin_unittest, pickle_unittest,
  platform_unittest, pr_time_unittest, rand_util_unittest, run_loop_unittest, safe_numerics_unittest,
  scheme_host_port_unittest, scoped_refptr_unittest, selector_checker_unittest, skrifa_unittest, span_reader_unittest,
  span_writer_unittest, string_number_conversions_unittest, string_split_unittest, string_util_unittest,
  style_cascade_unittest, style_engine_unittest, time_unittest, time_zone_unittest, timer_unittest, token_unittest,
  unguessable_token_unittest, url_canon_icu_unittest, url_canon_unittest, url_parse_unittest, url_util_unittest,
  utf_string_conversions_unittest, utils_unittest, weak_ptr_unittest, wtf_unittest;

begin
  platform_unittest.RegisterTests;
  auto_reset_unittest.RegisterTests;
  bits_unittest.RegisterTests;
  callback_unittest.RegisterTests;
  cascade_layer_unittest.RegisterTests;
  color_unittest.RegisterTests;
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
  flat_tree_unittest.RegisterTests;
  harfbuzz_unittest.RegisterTests;
  html5lib_unittest.RegisterTests;
  html_tokenizer_unittest.RegisterTests;
  icu_uchar_unittest.RegisterTests;
  icu_ucnv_unittest.RegisterTests;
  icu_brkiter_unittest.RegisterTests;
  icu_ubidi_unittest.RegisterTests;
  layout_unit_unittest.RegisterTests;
  length_unittest.RegisterTests;
  linked_list_unittest.RegisterTests;
  lru_cache_unittest.RegisterTests;
  media_query_unittest.RegisterTests;
  observer_list_unittest.RegisterTests;
  run_loop_unittest.RegisterTests;
  scoped_refptr_unittest.RegisterTests;
  selector_checker_unittest.RegisterTests;
  skrifa_unittest.RegisterTests;
  span_reader_unittest.RegisterTests;
  span_writer_unittest.RegisterTests;
  string_number_conversions_unittest.RegisterTests;
  string_split_unittest.RegisterTests;
  string_util_unittest.RegisterTests;
  style_cascade_unittest.RegisterTests;
  style_engine_unittest.RegisterTests;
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
  weak_ptr_unittest.RegisterTests;
  wtf_unittest.RegisterTests;
  RUN_ALL_TESTS;
end.
