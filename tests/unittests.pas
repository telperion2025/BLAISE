{ unittests - all unit tests in one program: unittests [part of a name ...]
  Copyright (c) 2026 telperion2025. BSD licence, see LICENSE. }
program unittests;

{$mode delphi}{$H+}

uses
  blaise.testing, base64_unittest, brotli_unittest, compression_utils_unittest, gurl_unittest, hash_unittest,
  icu_brkiter_unittest, icu_ubidi_unittest, icu_uchar_unittest, icu_ucnv_unittest, origin_unittest, pickle_unittest,
  pr_time_unittest, platform_unittest, rand_util_unittest, scheme_host_port_unittest, scoped_refptr_unittest,
  string_number_conversions_unittest, string_util_unittest, time_unittest, time_zone_unittest, token_unittest,
  unguessable_token_unittest, url_canon_icu_unittest, url_canon_unittest, url_parse_unittest, url_util_unittest,
  utf_string_conversions_unittest, utils_unittest;

begin
  platform_unittest.RegisterTests;
  icu_uchar_unittest.RegisterTests;
  icu_ucnv_unittest.RegisterTests;
  icu_brkiter_unittest.RegisterTests;
  icu_ubidi_unittest.RegisterTests;
  scoped_refptr_unittest.RegisterTests;
  string_number_conversions_unittest.RegisterTests;
  string_util_unittest.RegisterTests;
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
  scheme_host_port_unittest.RegisterTests;
  origin_unittest.RegisterTests;
  gurl_unittest.RegisterTests;
  RUN_ALL_TESTS;
end.
