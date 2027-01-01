# Other people's work in BLAISE

BLAISE is a port of [Chromium](https://www.chromium.org/) 150.0.7871.323, and so a work derived from it. A file that is ported keeps the original's copyright notice and licence, says at its top which files it comes from, and gets a line here.

| File here | From Chromium | Licence |
| --- | --- | --- |
| `src/base/base.auto_reset.pas`, `base.bits.pas`, `base.observer_list.pas`, `base.run_loop.pas` | those of the same names in `base/`: `.h`, and `run_loop.cc` | BSD, see `LICENSE` |
| `src/base/base.base64.pas` | `base/base64.h`, `.cc` | BSD |
| `src/base/base.pickle.pas` | `base/pickle.h`, `.cc` | BSD |
| `src/base/base.rand_util.pas` | `base/rand_util.h`, `.cc` | BSD |
| `src/base/base.token.pas`, `base.unguessable_token.pas` | `base/token.h`, `.cc`, `base/unguessable_token.h`, `.cc` | BSD |
| `src/base/containers/base.containers.span.pas` | `base/containers/span.h` | BSD |
| `src/base/containers/base.containers.flat_tree.pas` | `base/containers/flat_tree.h`, `flat_set.h`, `flat_map.h` | BSD |
| `src/base/containers/base.containers.linked_list.pas`, `base.containers.lru_cache.pas`, `base.containers.span_reader.pas`, `base.containers.span_writer.pas` | `base/containers/linked_list.h`, `lru_cache.h`, `span_reader.h`, `span_writer.h` | BSD |
| `src/base/functional/base.functional.callback.pas` | `base/functional/callback.h`, `callback_helpers.h`, `base/cancelable_callback.h`, `base/barrier_closure.h`, `.cc` | BSD |
| `src/base/hash/base.hash.hash.pas` | `base/hash/hash.h`, `.cc` | BSD |
| `src/base/third_party/superfasthash/superfasthash.pas` | `base/third_party/superfasthash/superfasthash.c` | Paul Hsieh's, a BSD one: `licences/superfasthash.txt` |
| `src/base/memory/base.memory.scoped_refptr.pas` | `base/memory/ref_counted.h`, `base/memory/scoped_refptr.h` | BSD |
| `src/base/memory/base.memory.weak_ptr.pas` | `base/memory/weak_ptr.h`, `.cc` | BSD |
| `src/base/strings/base.strings.string_number_conversions.*` | `base/strings/string_number_conversions.h`, `.cc`, `string_number_conversions_internal.h` | BSD |
| `src/base/strings/base.strings.string_split.*` | `base/strings/string_split.h`, `.cc`, `string_split_internal.h` | BSD |
| `src/base/strings/base.strings.string_util.*` | `base/strings/string_util.h`, `.cc`, `string_util_constants.cc`, `string_util_impl_helpers.h` | BSD |
| `src/base/strings/base.strings.utf_string_conversions.pas` | `base/strings/utf_string_conversions.h`, `.cc` | BSD |
| `src/base/strings/base.strings.utf_string_conversion_utils.pas` | `base/strings/utf_string_conversion_utils.h`, `.cc`; `base/third_party/icu/icu_utf.h` | BSD; the last one ICU's, see below |
| `src/base/numerics/base.numerics.clamped_math.pas`, `base.numerics.checked_math.pas`, `base.numerics.safe_conversions.pas` | those of the same names in `base/numerics/`: `.h` and `_impl.h` | BSD |
| `src/base/time/base.time.time.pas`, `base.time.time_base.inc`, `base.time.time_override.pas` | `base/time/time.h`, `.cc`, `time_exploded_posix.cc`, `time_conversion_posix.cc`, `time_now_posix.cc`, `time_override.h`, `.cc` | BSD |
| `src/base/task/base.task.sequenced_task_runner.pas`, `base.task.single_thread_task_executor.pas` | `base/task/sequenced_task_runner.h`, `.cc`, `single_thread_task_runner.h`, `delayed_task_handle.h`, `single_thread_task_executor.h` | BSD |
| `src/base/timer/base.timer.timer.pas`, `base.timer.elapsed_timer.pas` | `base/timer/timer.h`, `.cc`, `elapsed_timer.h`, `.cc` | BSD |
| `src/base/third_party/nspr/base.third_party.nspr.prtime.pas` | `base/third_party/nspr/prtime.h`, `.cc` | Mozilla's, MPL 2.0: `licences/nspr.txt` |
| `src/cc/paint/cc.paint_image.pas` | `cc/paint/draw_image.cc`, `paint_op.cc`, `paint_flags.cc`, `paint_shader.cc`, `cc/tiles/mipmap_util.cc`, `software_image_decode_cache.cc`, `software_image_decode_cache_utils.cc`, `cc/raster/task_graph_work_queue.cc` | BSD |
| `src/cc/paint/cc.paint_op_buffer.pas` | `cc/paint/paint_op.cc`, `paint_op_buffer.cc`, `paint_op_buffer_iterator.cc`, `paint_flags.cc`, `paint_shader.cc`, `scoped_raster_flags.cc`, `draw_looper.cc`, `display_item_list.cc`; and Skia's `src/shaders/SkPictureShader.cpp`: `licences/skia.txt` | BSD |
| `src/cc/paint/cc.paint_filter.pas` | `cc/paint/paint_filter.cc`; and Skia's `src/effects/imagefilters/SkPictureImageFilter.cpp`, `SkImageImageFilter.cpp`, `src/core/SkImageFilterTypes.cpp`: `licences/skia.txt` | BSD |
| `src/cc/animation/cc.scroll_offset_animation_curve.pas` | `cc/animation/scroll_offset_animation_curve.*`, `scroll_offset_animation_curve_factory.cc`, some numbers of `cc/base/features.cc` | BSD |
| `src/third_party/modp_b64/modp_b64.pas` | `third_party/modp_b64/modp_b64.h`, `.cc` | Nick Galbreath's, a BSD one: `licences/modp_b64.txt` |
| `src/third_party/brotli/brotli.common.pas`, `brotli.dictionary.inc`, `brotli.decode.pas` | `third_party/brotli/common/*`; `include/brotli/decode.h`, `dec/*` | the Brotli Authors', MIT: `licences/brotli.txt` |
| `src/third_party/zstd/zstd.decompress.pas` | `lib/decompress/zstd_decompress*.c`, `huf_decompress.c`, `lib/common/entropy_common.c`, `xxhash.h`, `doc/educational_decoder/zstd_decompress.c` of zstd | Meta's, BSD: `licences/zstd.txt` |
| `src/third_party/zlib/zlib.zutil.pas`, `zlib.inflate.pas`, `zlib.deflate.pas` | `third_party/zlib/zlib.h`, `zutil.*`, `adler32.c`, `crc32.c`; `inflate.*`, `inftrees.*`, `inffast.*`, `uncompr.c`; `deflate.*`, `trees.c`, `compress.c`, `contrib/optimizations/insert_string.h` | zlib's: `licences/zlib.txt` |
| `src/third_party/skia/skia.skcms.pas`, `skia.color.pas` | Skia 530bf5f: `modules/skcms/skcms.cc`, `include/core/SkColorSpace.h`, `SkColor.h`, `src/core/SkColor.cpp`; and Chromium's `skia/ext/skcms_ext.cc` | BSD: `licences/skia.txt` |
| `src/third_party/libjpeg_turbo/jpeg.decoder.pas` | libjpeg-turbo 3: `src/jd*.c`, `jidctint.c`, `jidctred.c`, `jstdhuff.c`, `jutils.c`; and Blink's `platform/image-decoders/jpeg/jpeg_image_decoder.cc` | the Independent JPEG Group's and a BSD one: `licences/libjpeg-turbo.txt` |
| `src/third_party/libwebp/webp.lossless.pas`, `webp.lossy.pas`, `webp.demux.pas`, `webp.tables.inc` | libwebp c00d83f: `src/dec/*`, `src/dsp/*`, `src/utils/*`, `src/demux/demux.c`; and Blink's `platform/image-decoders/webp/webp_image_decoder.cc` | the WebM Project's, a BSD one: `licences/libwebp.txt` |
| `src/third_party/png/png.decoder.pas` | the Rust crate png 0.18, and Skia's `src/codec/SkPngRustCodec.cpp`, `experimental/rust_png/ffi/FFI.rs` | the PNG Rust Project Developers', MIT: `licences/png.txt`; BSD: `licences/skia.txt` |
| `src/third_party/wuffs/wuffs.gif.pas` | Wuffs 0.3: `std/gif/decode_gif.wuffs`, `std/lzw/decode_lzw.wuffs` | the Wuffs Authors', MIT: `licences/wuffs.txt` |
| `src/third_party/zlib/google/compression_utils.pas`, `compression_utils_portable.pas` | `third_party/zlib/google/compression_utils.h`, `.cc`, `compression_utils_portable.h`, `.cc` | BSD |
| `src/url/url.url_constants.pas` | `url/url_constants.h` | BSD |
| `src/url/url.url_parse.*` | `url/third_party/mozilla/url_parse.h`, `.cc`, `url/url_parse_file.cc`, `url_parse_internal.h`, `url_file.h` | BSD, and Mozilla's, see below |
| `src/url/url.url_canon*` | `url/url_canon.h`, `url_canon*.cc`, `url_canon_internal.h`, `url_canon_ip.h`, `url_features.cc` | BSD |
| `src/url/url.url_canon_icu.pas` | `url/url_canon_icu.h`, `.cc` | BSD |
| `src/url/url.url_idna.pas` | `url/url_idna_icu.cc` | BSD |
| `src/url/url.url_util.*` | `url/url_util.h`, `.cc` | BSD |
| `src/url/url.gurl.pas` | `url/gurl.h`, `.cc` | BSD |
| `src/url/url.scheme_host_port.pas` | `url/scheme_host_port.h`, `.cc` | BSD |
| `src/url/url.origin.pas` | `url/origin.h`, `.cc` | BSD |
| `tests/file_url_unittest.pas` (some) | `net/base/filename_util_unittest.cc`, `mime_util_unittest.cc` | BSD |
| `tests/scoped_refptr_unittest.pas` | `base/memory/ref_counted_unittest.cc` | BSD |
| `tests/auto_reset_unittest.pas`, `bits_unittest.pas`, `observer_list_unittest.pas` | those of the same names in `base/` | BSD |
| `tests/callback_unittest.pas` | `base/functional/callback_unittest.cc`, `callback_helpers_unittest.cc`, `base/cancelable_callback_unittest.cc`, `base/barrier_closure_unittest.cc` | BSD |
| `tests/flat_tree_unittest.pas`, `linked_list_unittest.pas`, `lru_cache_unittest.pas`, `span_reader_unittest.pas`, `span_writer_unittest.pas` | those of the same names in `base/containers/`, and `flat_set_unittest.cc`, `flat_map_unittest.cc` | BSD |
| `tests/run_loop_unittest.pas`, `base.test.task_environment.pas` | `base/run_loop_unittest.cc`, `base/task/sequenced_task_runner_unittest.cc`, `single_thread_task_runner_unittest.cc`, `sequence_manager/sequence_manager_impl_unittest.cc`, `base/test/task_environment.h`, `task_environment_unittest.cc` | BSD |
| `tests/safe_numerics_unittest.pas`, `weak_ptr_unittest.pas` | those of the same names in `base/` and `base/memory/` | BSD |
| `tests/timer_unittest.pas` | `base/timer/timer_unittest.cc`, `elapsed_timer_unittest.cc` | BSD |
| `tests/string_number_conversions_unittest.pas`, `string_split_unittest.pas`, `string_util_unittest.pas`, `utf_string_conversions_unittest.pas` | those of the same names in `base/strings/`, and `utf_string_conversion_utils_unittest.cc` | BSD |
| `tests/time_unittest.pas`, `pr_time_unittest.pas` | those of the same names in `base/time/` | BSD |
| `tests/base64_unittest.pas`, `hash_unittest.pas`, `pickle_unittest.pas`, `rand_util_unittest.pas`, `token_unittest.pas`, `unguessable_token_unittest.pas` | those of the same names in `base/` and `base/hash/` | BSD |
| `tests/url_parse_unittest.pas`, `url_canon_unittest.pas`, `url_canon_icu_unittest.pas`, `url_util_unittest.pas`, `scheme_host_port_unittest.pas`, `origin_unittest.pas`, `gurl_unittest.pas` | those of the same names in `url/`, `origin_abstract_tests.h` and `gurl_abstract_tests.h` | BSD |
| `src/ui/gfx/geometry/gfx.geometry.pas` | `ui/gfx/geometry/point*`, `vector2d*`, `size*`, `rect*`, `insets*`, `outsets*` | BSD |
| `src/ui/gfx/geometry/gfx.transform.pas` | `ui/gfx/geometry/transform.*`, `matrix44.*`, `axis_transform2d.h`, `sin_cos_degrees.h`, `skia_conversions.cc` | BSD |
| `src/ui/gfx/geometry/gfx.cubic_bezier.pas` | `ui/gfx/geometry/cubic_bezier.*` | BSD |
| `src/ui/gfx/geometry/gfx.decomposed_transform.pas` | `ui/gfx/geometry/decomposed_transform.*`, `quaternion.*`, and parts of `matrix44.cc`, `transform.cc` and `transform_util.cc` | BSD |
| `src/ui/gfx/gfx.color_conversions.pas` | `ui/gfx/color_conversions.*` | BSD |
| `src/ui/gfx/gfx.color_utils.pas` | parts of `ui/gfx/color_utils.*` | BSD |
| `src/ui/native_theme/ui.native_theme.pas` | `ui/native_theme/native_theme.cc`, `native_theme_base.*`, `native_theme_aura.*`, and the colours of `ui/color/` | BSD |
| `tests/utils_unittest.pas`, `compression_utils_unittest.pas` | `third_party/zlib/contrib/tests/utils_unittest.cc`, `third_party/zlib/google/compression_utils_unittest.cc` | BSD |
| `tests/infcover.pas` | `third_party/zlib/contrib/tests/infcover.cc` | zlib's |

`url_parse` is based on a file of Mozilla's, and is under the Mozilla Public License 1.1, or the GNU GPL 2 or LGPL 2.1 or later: `licences/mozilla_url_parse.txt`.

Chromium has parts of its own from others. These come from [ICU](https://icu.unicode.org/) 78.3, Unicode's library, and are under the Unicode licence: `licences/icu.txt`.

| File here | From ICU |
| --- | --- |
| `src/third_party/icu/icu.punycode.pas` | `source/common/punycode.cpp` |
| `src/third_party/icu/icu.timezone.pas`, `icu.timezone_data.inc` | `source/i18n/olsontz.cpp`, `simpletz.cpp`, `timezone.cpp`, `tznames_impl.cpp`; the tables from `source/data/misc/zoneinfo64.txt` and `source/data/zone/en.txt` |
| `src/third_party/icu/icu.uresbund.pas` | `source/common/uresdata.cpp`, `uresbund.cpp` |
| `src/third_party/icu/icu.uresbund_data.inc` | Taken by `tools/locales.py` from the `icudtl.dat` that comes with Chromium, which has the data of [CLDR](https://cldr.unicode.org/) 48 |
| `src/third_party/icu/icu.uloc.pas` | `source/common/locid.cpp`, `uloc_tag.cpp`, `uloc_keytype.cpp`, `loclikelysubtags.cpp`, `localebuilder.cpp`, `uresbund.cpp` |
| `src/third_party/icu/icu.decimal_quantity.pas` | `source/i18n/number_decimalquantity.cpp` |
| `src/third_party/icu/icu.plurrule.pas` | `source/i18n/plurrule.cpp`, `plurranges` |
| `src/third_party/icu/icu.number_format.pas` | `source/i18n/number_*.cpp`, `numrange_impl.cpp`, `dcfmtsym.cpp`, `formatted_string_builder.cpp`, `ucurr.cpp` |
| `src/third_party/icu/icu.calendar.pas` | `source/i18n/calendar.cpp`, `ucal.cpp`, `dtptngen.cpp`, `timezone.cpp`, `zonemeta.cpp`; `source/common/loclikely.cpp` |
| `src/third_party/icu/icu.dtptngen.pas` | `source/i18n/dtptngen.cpp` |
| `src/third_party/icu/icu.dtfmtsym.pas` | `source/i18n/dtfmtsym.cpp`, `dayperiodrules.cpp` |
| `src/third_party/icu/icu.smpdtfmt.pas` | `source/i18n/smpdtfmt.cpp`, `datefmt.cpp` |
| `src/third_party/icu/icu.dtitvfmt.pas` | `source/i18n/dtitvfmt.cpp`, `dtitvinf.cpp`, `formattedval_iterimpl.cpp` |
| `src/third_party/icu/icu.tzfmt.pas` | `source/i18n/tzfmt.cpp`, `tzgnames.cpp`, `tznames.cpp`, `tznames_impl.cpp`, `zonemeta.cpp` |
| `src/third_party/icu/icu.listformatter.pas` | `source/i18n/listformatter.cpp`, `formattedval_sbimpl.cpp` |
| `src/third_party/icu/icu.reldatefmt.pas` | `source/i18n/reldatefmt.cpp` |
| `src/third_party/icu/icu.locdspnm.pas` | `source/common/locdspnm.cpp`, `locresdata.cpp` |
| `src/third_party/icu/icu.collation.pas` | `source/i18n/collation.h`, `collationdata.*`, `collationdatareader.*`, `collationiterator.*`, `collationcompare.*`, `collationsettings.*`, `collationfcd.*`, `rulebasedcollator.cpp`, `ucol_res.cpp`; `source/common/ucharstrie.*`, `utrie2.*` |
| `src/third_party/icu/icu.calendar_fields.pas` | `source/i18n/calendar.cpp`, `gregocal.cpp`, `chnsecal.cpp`, `erarules.cpp` and the other calendars |
| `src/third_party/icu/icu.uts46.pas` | `source/common/uts46.cpp` |
| `src/third_party/icu/icu.uchar.pas`, `icu.normalizer2.pas`, `icu.uniset.pas` | Written for BLAISE, to answer as `uchar.h`, `normalizer2.h` and `uniset.h` do |
| `src/third_party/icu/icu.uscript.pas` | Written for BLAISE, to answer as `uscript.h` does |
| `src/third_party/icu/icu.uchar_data.inc`, `icu.normalizer2_data.inc`, `icu.uscript_data.inc`, `icu.ucase_data.inc` | Made by `tools/icu.sh` from `icu4c/source/data/unidata/ppucd.txt`, `norm2/nfc.txt` and `norm2/uts46.txt` |
| `src/third_party/icu/icu.ublock_codes.inc`, `icu.uscript_codes.inc` | Made by `tools/icu.sh` from `source/common/unicode/uchar.h` and `uscript.h` |
| `src/third_party/icu/icu.ucase.pas` | `source/common/ucase.cpp` |
| `src/third_party/icu/icu.casemap.pas`, `icu.casemap_greek.inc` | `source/common/ustrcase.cpp`, `edits.h` |
| `src/third_party/icu/icu.ubidi.pas` | `source/common/ubidi.cpp`, `ubidiln.cpp` |
| `src/third_party/icu/icu.brkiter.pas` | `source/common/rbbi.cpp`, `rbbi_cache.cpp`, `brkiter.cpp`, `dictbe.cpp`, `brkeng.cpp`, `dictionarydata.cpp`, `ucptrie.cpp`, `bytestrie.cpp` |
| `src/third_party/icu/icu.brkiter_rules.inc`, `icu.brkiter_dictionaries.inc` | Taken by `tools/breaks.sh` from the `icudtl.dat` that comes with Chromium. The Lao and Burmese dictionaries, and some words of the test, have licences of their own, which are in the same file |

`src/third_party/icu/icu.ucnv.pas` was written for BLAISE as well. Its tables, `icu.ucnv_data.inc`, are made by `tools/encodings.sh` from the indexes of the [WHATWG's Encoding Standard](https://encoding.spec.whatwg.org/), under a BSD licence: `licences/whatwg_encoding.txt`.

Letters are read from fonts by [skrifa](https://github.com/googlefonts/fontations) 0.42.1 and read-fonts 0.39.2, which are under the MIT or the Apache licence. The first is used here: `licences/fontations.txt`.

| File here | From Fontations |
| --- | --- |
| `src/third_party/skrifa/skrifa.bitmap.pas` | `read-fonts/src/tables/bitmap.rs`, `cbdt.rs`, `cblc.rs`, `sbix.rs`, `skrifa/src/bitmap.rs`; and Skia's `src/ports/fontations/src/bitmap.rs` |
| `src/third_party/skrifa/skrifa.cff.pas` | `read-fonts/src/ps/cs.rs`, `num.rs`, `transform.rs`, `encoding.rs`, `read-fonts/src/ps/cff/`, `skrifa/src/outline/cff/mod.rs` |
| `src/third_party/skrifa/skrifa.font_data.pas` | parts of `font-types/src/fixed.rs` and `read-fonts/src/font_data.rs` |
| `src/third_party/skrifa/skrifa.font.pas` | `skrifa/src/charmap.rs`, `metrics.rs`, `read-fonts/src/lib.rs`, `tables/cmap.rs`, `hmtx.rs` |
| `src/third_party/skrifa/skrifa.outline.pas` | `skrifa/src/outline/glyf/`, `outline/path.rs`, `read-fonts/src/tables/glyf.rs` |
| `src/third_party/skrifa/skrifa.variations.pas` | `skrifa/src/variation.rs`, `outline/glyf/deltas.rs`, `read-fonts/src/tables/avar.rs`, `fvar.rs`, `gvar.rs`, `hvar.rs`, `mvar.rs`, `variations.rs` |

Temporal, the dates and times of JavaScript, is [temporal_rs](https://github.com/boa-dev/temporal), as in Chromium, which has 0.2.3 with two corrections that came out as 0.2.4. It and timezone_provider 0.2.3 are under the MIT or the Apache licence, of which the first is used here: `licences/temporal_rs.txt`. It stands on [ICU4X](https://github.com/unicode-org/icu4x): icu_calendar 2.2.1 and ixdtf 0.6.5, `licences/icu4x.txt`, and calendrical_calculations 0.2.4, which is under the Apache licence 2.0, `licences/apache-2.0.txt`, and was changed when it was put into Pascal.

| File here | From |
| --- | --- |
| `src/third_party/icu_calendar/icu_calendar.pas` | icu_calendar's `src/calendar_arithmetic.rs`, `src/any_calendar.rs`, `src/cal/`; calendrical_calculations' `src/` |
| `src/third_party/icu_calendar/icu_calendar_data.inc` | Written by `tools/calendars.py` from the tables in icu_calendar's `src/cal/east_asian_traditional/` and `src/cal/hijri/` |
| `src/third_party/temporal_rs/ixdtf.pas` | ixdtf's `src/` |
| `src/third_party/temporal_rs/temporal_rs.builtins.pas` | `src/builtins/core/` |
| `src/third_party/temporal_rs/temporal_rs.calendar.pas` | `src/builtins/core/calendar.rs`, `calendar/` |
| `src/third_party/temporal_rs/temporal_rs.duration.pas` | `src/builtins/core/duration.rs`, `duration/date.rs`, `duration/normalized.rs` |
| `src/third_party/temporal_rs/temporal_rs.int128.pas` | Written for BLAISE: whole numbers of 128 bits, which Rust has |
| `src/third_party/temporal_rs/temporal_rs.iso.pas` | `src/iso.rs`, timezone_provider's `src/utils.rs` |
| `src/third_party/temporal_rs/temporal_rs.options.pas` | `src/options.rs`, `src/options/`, `src/rounding.rs`, `src/error.rs` |
| `src/third_party/temporal_rs/temporal_rs.parsers.pas` | `src/parsers.rs` |
| `src/third_party/temporal_rs/temporal_rs.relative.pas` | `src/builtins/core/duration/normalized.rs` |
| `src/third_party/temporal_rs/temporal_rs.time_zone.pas` | `src/builtins/core/time_zone.rs`, `src/parsers/time_zone.rs`, timezone_provider's `src/zoneinfo64.rs` |
| `src/third_party/temporal_rs/timezone_provider.normalizer.pas` | timezone_provider's `src/tzdb.rs` |
| `src/third_party/temporal_rs/timezone_provider.normalizer_data.inc` | Written by `tools/zone_links.py` from timezone_provider's `src/data/iana_normalizer.rs.data` |

Font files are found and measured as [Skia](https://skia.org/) does, of the commit that is in `versions.sh`, under a BSD licence: `licences/skia.txt`.

| File here | From Skia |
| --- | --- |
| `src/third_party/skia/skia.typeface.pas` | `include/core/SkFontStyle.h`, `SkTypeface.h`, `src/ports/SkTypeface_fontations.cpp` |
| `src/third_party/skia/skia.font.pas` | `src/core/SkFont.cpp`, `SkStrikeSpec.cpp`, `SkScalerContext.cpp`, `src/ports/SkTypeface_fontations.cpp` |
| `src/third_party/skia/skia.font_manager.pas` | `src/ports/SkFontConfigInterface_direct.cpp`, and Chromium's `ui/gfx/font_fallback_linux.cc` |

Shapes are drawn as Skia's own software drawing does it, of the same commit and under the same licence.

| File here | From Skia |
| --- | --- |
| `src/third_party/skia/skia.rect.pas` | `include/core/SkPoint.h`, `SkRect.h`, `include/private/base/SkFixed.h`, `SkFloatingPoint.h`, `SkMath.h`, `src/core/SkPoint.cpp`, `SkRect.cpp`, `SkFDot6.h` |
| `src/third_party/skia/skia.matrix.pas` | `include/core/SkMatrix.h`, `src/core/SkMatrix.cpp` |
| `src/third_party/skia/skia.geometry.pas` | `src/core/SkGeometry.*`, `src/base/SkBezierCurves.cpp`, `SkCubics.cpp`, `SkQuads.cpp` |
| `src/third_party/skia/skia.rrect.pas` | `include/core/SkRRect.h`, `src/core/SkRRect.cpp`, `SkScaleToSides.h` |
| `src/third_party/skia/skia.path.pas` | `include/core/SkPath.h`, `SkPathBuilder.h`, `SkPathIter.h`, `src/core/SkPath*.cpp`, `SkPathPriv.*`, `SkPathRaw.*`, `SkPathRawShapes.*`, `SkPathMakers.h` |
| `src/third_party/skia/skia.edge_clipper.pas` | `src/core/SkEdgeClipper.*`, `SkLineClipper.*` |
| `src/third_party/skia/skia.edge.pas` | `src/core/SkEdge.*`, `SkAnalyticEdge.*`, `SkEdgeBuilder.*`, `src/base/SkTSort.h` |
| `src/third_party/skia/skia.blitter.pas` | `src/core/SkBlitter.*`, `SkAlphaRuns.*`, `SkMask.h`, `SkScanPriv.h` |
| `src/third_party/skia/skia.scan.pas` | `src/core/SkScan_Path.cpp`, `SkScan_AAAPath.cpp`, `SkScan_AntiPath.cpp` |
| `src/third_party/skia/skia.scan_hair.pas` | `src/core/SkScan_Hairline.cpp`, `SkScan_Antihair.cpp`, `SkScan.cpp` |
| `src/third_party/skia/skia.aaclip.pas` | `src/core/SkAAClip.*` |
| `src/third_party/skia/skia.raster_clip.pas` | `src/core/SkRasterClip.*` |
| `src/third_party/skia/skia.opts.pas`, `x64/skia.opts_x64.inc`, `arm64/skia.opts_arm64.inc` | `src/opts/SkBlitMask_opts.h`, `SkBlitRow_opts.h` |
| `src/third_party/skia/skia.lanes.pas`, `x64/skia.lanes_x64.inc`, `arm64/skia.lanes_arm64.inc` | `src/opts/SkRasterPipeline_opts.h`, `src/core/SkBlurEngine.cpp` |
| `src/third_party/skia/skia.pixmap.pas` | `include/core/SkPixmap.h`, `src/core/SkColorPriv.h`, `SkColorData.h`, `SkBlitRow_D32.cpp`, `src/opts/SkBlitRow_opts.h` |
| `src/third_party/skia/skia.argb32_blitter.pas` | `src/core/SkBlitter_ARGB32.cpp`, `src/opts/SkBlitMask_opts.h` |
| `src/third_party/skia/skia.stroke.pas` | `include/core/SkStrokeRec.h`, `src/core/SkStroke.*`, `SkStrokerPriv.*`, `SkStrokeRec.cpp` |
| `src/third_party/skia/skia.path_measure.pas` | `include/core/SkContourMeasure.h`, `SkPathMeasure.h`, `src/core/SkContourMeasure.cpp`, `SkPathMeasure.cpp` |
| `src/third_party/skia/skia.corner_path.pas` | `src/effects/SkCornerPathEffect.cpp` |
| `src/third_party/skia/skia.dash.pas` | `src/utils/SkDashPath.cpp`, `src/effects/SkDashPathEffect.cpp` |
| `src/third_party/skia/skia.blend_mode.pas` | `include/core/SkBlendMode.h`, `src/core/SkBlendMode.cpp` |
| `src/third_party/skia/skia.paint.pas` | `include/core/SkPaint.h`, `src/core/SkPaint.cpp` |
| `src/third_party/skia/skia.raster_pipeline.pas`, `skia.raster_pipeline_high.pas`, `skia.raster_pipeline_low.pas` | `src/core/SkRasterPipeline.*`, `SkRasterPipelineOpList.h`, `SkRasterPipelineOpContexts.h`, `src/opts/SkRasterPipeline_opts.h` |
| `src/third_party/skia/skia.color_space.pas` | `include/core/SkColorSpace.h`, `src/core/SkColorSpace.cpp`, `SkColorSpaceXformSteps.*` |
| `src/third_party/skia/skia.icc.pas` | `modules/skcms/skcms.cc`, `src/core/SkColorSpace.cpp`; and Chromium's `platform/image-decoders/image_decoder.cc` | BSD: `licences/skia.txt` |
| `src/third_party/skia/skia.region.pas` | parts of `src/core/SkRegion.cpp`, `SkRegion_path.cpp` |
| `src/third_party/skia/skia.color_filter.pas` | `src/core/SkColorFilter.cpp`, `src/effects/colorfilters/*`, `src/effects/SkColorMatrix.cpp` |
| `src/third_party/skia/skia.shader.pas` | `src/shaders/SkShaderBase.*`, `SkColorShader.cpp`, `SkEmptyShader.cpp`, `SkLocalMatrixShader.*` |
| `src/third_party/skia/skia.gradient.pas` | `include/effects/SkGradient.h`, `src/shaders/gradients/` |
| `src/third_party/skia/skia.image.pas` | `include/core/SkImage.h`, `SkSamplingOptions.h`, `src/image/SkImage_Raster.cpp`, `src/core/SkSamplingPriv.h`, `src/core/SkMipmap.*`, `SkMipmapHQDownSampler.cpp`, `SkMipmapAccessor.*` |
| `src/third_party/skia/skia.image_shader.pas` | `src/shaders/SkImageShader.*` |
| `src/third_party/skia/skia.bitmap_context.pas` | `src/core/SkBitmapProcState.*`, `SkBitmapProcState_matrixProcs.cpp`, `src/opts/SkBitmapProcState_opts.h`, `src/shaders/SkBitmapProcShader.*` |
| `src/third_party/skia/skia.sprite_blitter.pas` | `src/core/SkBlitter_Sprite.cpp`, `SkSpriteBlitter_ARGB32.cpp` |
| `src/third_party/skia/skia.pipeline_blitter.pas` | `src/core/SkRasterPipelineBlitter.cpp` |
| `src/third_party/skia/skia.draw.pas` | `src/core/SkDraw.*`, `SkDrawProcs.h`, `SkPathUtils.cpp`, `SkBlitter.cpp` |
| `src/third_party/skia/skia.a8_blitter.pas` | `src/core/SkBlitter_A8.cpp` |
| `src/third_party/skia/skia.strike.pas` | `src/core/SkScalerContext.*`, `SkStrike*.cpp`, `SkGlyph.*`, `SkGlyphRunPainter.cpp`, `SkDraw_text.cpp`, `SkMaskGamma.*`, `SkTextBlob.cpp`, `src/utils/SkMatrix22.cpp`, `src/ports/SkTypeface_fontations.cpp` |
| `src/third_party/skia/skia.mask_blur.pas` | `src/core/SkMaskBlurFilter.cpp`, `SkBlurMask.cpp`, `SkBlurMaskFilterImpl.cpp`, `SkMaskFilterBase.cpp`, `SkGaussFilter.cpp` |
| `src/third_party/skia/skia.canvas.pas` | `src/core/SkCanvas.cpp`, `SkDevice.cpp`, `SkBitmapDevice.cpp`, `SkRasterClipStack.h`; and Chromium's `components/viz/service/display/software_renderer.cc` for backdrops. BSD |
| `src/third_party/skia/skia.m44.pas` | `include/core/SkM44.h`, `src/core/SkM44.cpp`, `SkMatrixInvert.cpp` |
| `src/third_party/skia/skia.effect_shaders.pas` | `src/shaders/SkBlendShader.cpp`, `SkPerlinNoiseShaderImpl.*`, `src/core/SkKnownRuntimeEffects.cpp`, `src/sksl/sksl_rt_shader.sksl`, `src/opts/SkRasterPipeline_opts.h` |
| `src/third_party/skia/skia.blur_engine.pas` | `src/core/SkBlurEngine.*` |
| `src/third_party/skia/skia.image_filter_types.pas` | `src/core/SkImageFilterTypes.*`, `SkImageFilter_Base.h`, `SkSpecialImage.cpp`, `SkRect.cpp`, `SkMatrixPriv.h` |
| `src/third_party/skia/skia.image_filters.pas` | `src/effects/imagefilters/*.cpp`, `src/core/SkImageFilter.cpp` |
| `tests/skia_path_unittest.pas` | `tests/PathTest.cpp`, `PathMeasureTest.cpp`, `DashPathEffectTest.cpp`, `GeometryTest.cpp` |
| `tests/skia_aaclip_unittest.pas` | `tests/AAClipTest.cpp` |

The sines, powers and so on of single numbers are the same to the last bit as those of the GNU C library, on which Chromium runs under Linux: they are of [Arm's optimized-routines](https://github.com/ARM-software/optimized-routines) v24.01 under the MIT licence, Sun's fdlibm as it is in [glibc](https://sourceware.org/glibc/) 2.39, and one of glibc itself under LGPL 2.1 or later: `licences/libm.txt`.

| File here | From there |
| --- | --- |
| `src/third_party/libm/libm.singles.pas` | `math/powf.c`, `logf.c`, `log2f.c`, `sinf.c`, `cosf.c`, `sincosf.h` and their tables; glibc's `sysdeps/ieee754/flt-32/s_atanf.c`, `e_atan2f.c`, `e_acosf.c`, `k_tanf.c`, `s_tanf.c`, `s_cbrtf.c` |

The compressed fonts of web pages are unpacked as by [woff2](https://github.com/google/woff2), of which Chromium has a copy, under the MIT licence: `licences/woff2.txt`. Every font of a page is looked through as by the [OpenType Sanitizer](https://github.com/khaledhosny/ots), commit 46bea987, under a BSD licence: `licences/ots.txt`.

| File here | From there |
| --- | --- |
| `src/third_party/woff2/woff2.woff2_dec.pas` | `src/woff2_dec.cc`, `table_tags.cc`, `variable_length.cc`, `woff2_common.cc` |
| `src/third_party/ots/ots.ots.pas` | parts of `src/ots.cc` |

They are put beside each other by [HarfBuzz](https://harfbuzz.github.io/), of the commit that is in `versions.sh`, under its own MIT licence: `licences/harfbuzz.txt`.

| File here, in `src/third_party/harfbuzz/` | From HarfBuzz's `src/` |
| --- | --- |
| `harfbuzz.unicode.pas` | `hb-unicode.*`, `hb-common.cc`, `hb-icu.cc` |
| `harfbuzz.buffer.pas` | `hb-buffer.*`, `hb-set-digest.hh`, a part of `hb-ot-layout.hh` |
| `harfbuzz.layout.pas` | `hb-ot-layout-common.hh`, `hb-ot-layout.*`, `OT/Layout/Common/`, `OT/Layout/GDEF/`, `hb-font.hh` |
| `harfbuzz.apply.pas` | `hb-ot-layout-gsubgpos.hh`, `hb-ot-layout.cc`, `OT/Layout/GSUB/`, `OT/Layout/GPOS/` |
| `harfbuzz.base.pas` | `hb-ot-layout-base-table.hh` |
| `harfbuzz.tag.pas` | `hb-ot-tag.cc` |
| `harfbuzz.map.pas` | `hb-ot-map.*` |
| `harfbuzz.kern.pas` | `hb-kern.hh`, `hb-ot-kern-table.hh` |
| `harfbuzz.normalize.pas`, `harfbuzz.fallback.pas` | `hb-ot-shape-normalize.*`, `hb-ot-shape-fallback.*` |
| `harfbuzz.shaper.pas`, `harfbuzz.shape.pas`, `harfbuzz.shaper_list.pas` | `hb-ot-shape.*`, `hb-ot-shaper.hh`, `hb-ot-shaper-default.cc` |
| `harfbuzz.shaper_*.pas` | the `hb-ot-shaper-*` of the same names |
| `harfbuzz.*_data.inc` | Made by `tools/harfbuzz.py` from the tables and state machines of `src/` |

`tests/font_data.inc` is made by `tools/test_font.py`, and its font is BLAISE's own. `tests/shaping_fonts.inc` has some letters of Arimo, DejaVu Sans, Lohit Devanagari, M+ 1p and Ahem, taken by `tools/shaping_fonts.py` from the fonts of Chromium's tests: `licences/test-fonts.txt`.

## Blink

Blink came from WebKit, and that from KHTML. Its files are under a BSD licence, `licences/blink-apple.txt`, or under the GNU Library or Lesser General Public License: version 2 or later, `licences/lgpl-2.txt`, or 2.1, `licences/lgpl-2.1.txt`. The head of each file names its own, and those who wrote it. The LGPL asks that whoever gets a program with these files also gets their source and may change it; all of BLAISE is public, which does that.

| File here, in `src/third_party/blink/renderer/` | From Chromium, in the same folder |
| --- | --- |
| `src/third_party/blink/renderer/platform/heap/blink.heap.pas`, `platform/wtf/blink.vector.pas`, `blink.hash_map.pas`, `blink.optional.pas`, `platform/wtf/text/blink.atomic_string.pas`, `blink.string_functions.pas`, `blink.literal_buffer.pas` | Written for BLAISE, to do what `heap/` and `wtf/` do |
| `platform/text/blink.segmented_string.pas` | `platform/text/segmented_string.h`, `.cc`. LGPL |
| `platform/text/blink.text_direction.pas` | `platform/text/text_direction.h`, `bidi_paragraph.*`. BSD |
| `platform/fonts/blink.font.pas` | `platform/fonts/font.*`, `font_fallback_list.*`, `font_fallback_map.*`, `font_fallback_iterator.*`, `font_selector.*`, `segmented_font_data.*`, `font_data_for_range_set.*`, `platform/text/tab_size.h`. LGPL 2, BSD |
| `platform/fonts/blink.font_cache.pas` | `platform/fonts/font_cache.*`, `skia/font_cache_skia.cc`, `linux/font_cache_linux.cc`, `font_platform_data_cache.*`, `font_data_cache.*`, `alternate_font_family.h`, `generic_font_family_settings.*`. BSD |
| `platform/fonts/blink.font_custom_platform_data.pas` | `platform/fonts/font_custom_platform_data.*`, `web_font_decoder.*`. BSD: `licences/blink-apple.txt` |
| `platform/fonts/blink.font_description.pas` | `platform/fonts/font_description.*`, `font_family.*`, `resolved_font_features.*`, `opentype/font_settings.*`, `shaping/font_features.*` and small ones named in it. LGPL 2, BSD |
| `platform/fonts/blink.font_metrics.pas` | `platform/fonts/font_metrics.*`, `font_height.*`, `font_baseline.h`. BSD |
| `platform/fonts/blink.font_selection_types.pas` | `platform/fonts/font_selection_types.*`, `font_selection_algorithm.*`. BSD |
| `platform/fonts/blink.run_segmenter.pas` | `platform/fonts/shaping/run_segmenter.*`, `script_run_iterator.*`, `orientation_iterator.*`, `small_caps_iterator.*`, `symbols_iterator.*`, `utf16_ragel_iterator.*`. BSD. The scanner of pictures is that of [emoji-segmenter](https://github.com/google/emoji-segmenter), Apache licence: `licences/emoji-segmenter.txt` |
| `platform/fonts/blink.simple_font_data.pas` | `platform/fonts/simple_font_data.*`, `font_platform_data.*`, `font_metrics.*`, `shaping/harfbuzz_face.*`, `opentype/open_type_vertical_data.*`, `open_type_baseline_metrics.*` and small ones named in it. BSD |
| `platform/fonts/blink.unicode_range_set.pas` | `platform/fonts/unicode_range_set.*`. BSD |
| `platform/fonts/shaping/blink.han_kerning.pas`, `blink.harfbuzz_shaper.pas`, `blink.shape_result.pas`, `blink.shape_result_spacing.pas`, `blink.shaping_line_breaker.pas` | the files with these names, and those named at the top of each. BSD |
| `platform/geometry/blink.length_functions.pas` | `platform/geometry/length_functions.*`. LGPL 2 |
| `platform/text/blink.character.pas`, `blink.character_data.inc` | `platform/text/character.*`, `character_emoji.cc`, `character_variation_sequences.*`. BSD. The table is made by `tools/characters.sh`, after `character_property_data_generator.cc` |
| `platform/text/blink.character_break_iterator.pas`, `blink.text_break_iterator.pas` | `platform/text/character_break_iterator.*`, `text_break_iterator.*`, `text_break_iterator_icu.cc`. LGPL 2 |
| `platform/text/blink.hyphenation.pas`, `blink.justification_opportunity.pas`, `blink.layout_locale.pas` | the files with these names, and `locale_to_script_mapping.*`. BSD |
| `tests/character_unittest.pas`, `font_description_unittest.pas`, `harfbuzz_shaper_unittest.pas`, `layout_locale_unittest.pas`, `run_segmenter_unittest.pas`, `shape_result_unittest.pas`, `shaping_line_breaker_unittest.pas`, `text_break_iterator_unittest.pas` | the tests of the same parts in `platform/`, named at the top of each. BSD |
| `core/dom/blink.qualified_name.pas`, `blink.qualified_name_lists.inc` | `core/dom/qualified_name.h`, `.cc`. LGPL. The lists are made by `tools/names.py` |
| `core/dom/blink.attribute.pas` | `core/dom/attribute.h`, `attribute_collection.h`. LGPL |
| `core/dom/blink.dom.pas` | parts of `core/dom/node.h`, `container_node.h`, `element.h`, `document.h`, `character_data.h` and others named in it. LGPL |
| `core/html/blink.html_elements.pas` | parts of `core/html/`. BSD |
| `core/html/blink.element_language.pas` | parts of `core/dom/element.*` and `core/html/html_element.*`. LGPL 2 |
| `core/html/forms/blink.autofocus.pas` | parts of `dom/document.cc`, `dom/element.cc`, `html/forms/html_form_control_element.cc`. LGPL 2 |
| `core/html/forms/blink.form_state.pas` | parts of the elements in `core/html/forms/`, named at its top. LGPL 2, BSD |
| `core/frame/blink.embedded_page.pas` | parts of `html/html_frame_element_base.*`, `html_iframe_element.*`, `image_document.cc`, `text_document.cc` and `paint/embedded_content_painter.cc`. LGPL 2, BSD |
| `core/html/blink.embedded_content.pas` | parts of `html_plugin_element.*`, `html_object_element.*`, `html_embed_element.*`, `html_image_element.*`. LGPL 2 |
| `core/svg/` | the files of the same names in `core/svg/`, `svg_length_context.*`, `svg_rect.*`, `svg_path_*`, `svg_path.*`, `svg_transform_list.*`, `svg_preserve_aspect_ratio.*`, `svg_point_list.*`, `svg_fit_to_view_box.*`, `svg_view_spec.*`, and part of `layout/svg/layout_svg_root.*`. LGPL 2 |
| `core/svg/graphics/blink.svg_image.pas` | `core/svg/graphics/svg_image.*`, `svg_image_for_container.*`, `isolated_svg_document_host.*`. BSD: `licences/blink-apple.txt` |
| `core/xml/parser/blink.xml_document_parser.pas` | `core/xml/parser/xml_document_parser.*`, `xml_errors.*`, `xhtml_subset.*`. LGPL 2. And what these use of `third_party/libxml/src/parser.c`, MIT: `licences/libxml.txt` |
| `core/layout/svg/` | `core/layout/svg/`: `layout_svg_*`, `svg_layout_support.*`, `svg_resources.*`, `layout_svg_resource_{container,gradient,pattern}.*` and those of the two kinds of gradients, `svg_content_container.*`, `svg_text_layout_attributes_builder.*`, `svg_text_layout_algorithm.*`, `svg_character_data.h`, `svg_inline_node_data.h`, `layout_svg_text*`, `transform_helper.*`, `svg_marker_data.*`; `core/svg/svg_length_functions.*`, `svg_*_element.cc`. LGPL 2 |
| `platform/transforms/blink.affine_transform.pas` | `platform/transforms/affine_transform.*`. BSD |
| `core/html/shadow/` | `html/shadow/shadow_element_*`, `html/html_image_fallback_helper.*`, and parts of the elements and their types in `html/` and `html/forms/`, named at the top of each. LGPL 2, BSD |
| `core/css/resolver/blink.shadow_part_styles.pas` | `html/shadow/progress_shadow_element.*`, `layout/layout_theme_default.*`, and parts of `html/forms/`, named at its top. LGPL 2, BSD |
| `core/html/parser/blink.text_resource_decoder.pas` | `text_resource_decoder.*`, `html_meta_charset_parser.*`. LGPL 2 |
| `core/html/parser/blink.html_srcset_parser.pas` | `html_srcset_parser.*`. BSD |
| `platform/wtf/text/blink.text_encoding.pas` | `platform/wtf/text/text_encoding.*`, `text_encoding_registry.*`, `text_codec_utf16.*`. BSD: `licences/blink-apple.txt` |
| `core/html/parser/blink.html_entity_parser.pas`, `blink.html_entity_table.inc` | `html_entity_parser.h`, `.cc`, `html_entity_search.cc`, `html_entity_names.json5`. BSD |
| `core/html/parser/blink.html_tokenizer.pas` | `html_token.h`, `html_tokenizer.h`, `.cc`, `input_stream_preprocessor.h`. BSD |
| `core/html/parser/blink.atomic_html_token.pas`, `blink.html_element_stack.pas`, `blink.html_construction_site.pas`, `blink.html_tree_builder.pas`, `blink.html_document_parser.pas` | the files with these names, `html_stack_item.h`, `html_formatting_element_list.h`, `.cc`. BSD |
| `platform/wtf/text/blink.string_view.pas` | Written for BLAISE, to do what `string_view.h` does |
| `core/css/blink.css_value_keywords*`, `blink.css_property_*`, `blink.css_unit_type*`, `core/css/parser/blink.at_rule_descriptors*`, `blink.css_parser_mode.pas` | The tables are made by `tools/css.py` from the `.json5` files of `core/css/`; the rest is after `css_primitive_value.h` (LGPL), `css_parser_mode.h`, `css_property_parser.cc` and what Chromium's build makes. BSD |
| `core/css/blink.css_markup.pas` | `core/css/css_markup.h`, `.cc`, `core/css/parser/css_parser_idioms.h`. BSD |
| `core/css/parser/blink.css_tokenizer.pas` | `css_parser_token.h`, `.cc`, `css_tokenizer.h`, `.cc`, `css_tokenizer_input_stream.h`, `.cc`, `css_parser_token_stream.h`, `.cc`, `css_parser_save_point.h`, `css_parser_idioms.cc`. BSD |
| `core/css/parser/blink.css_parser_context.pas` | `core/css/parser/css_parser_context.h`, `.cc`, and the namespaces of `core/css/style_sheet_contents.h`, `.cc`. LGPL 2 |
| `core/css/parser/blink.css_selector_parser.pas` | `css_selector_parser.h`, `.cc`. BSD |
| `core/css/blink.css_selector.pas` | `css_selector.h`, `.cc`, `css_selector_list.h`, `.cc`, `parser/css_nesting_type.h`. LGPL 2 |
| `core/style/blink.computed_style_constants.pas` | the pseudo-elements of `computed_style_constants.h`. LGPL 2 |
| `platform/geometry/blink.math_functions.pas` | `platform/geometry/math_functions.h`, `.cc`. BSD |
| `platform/geometry/blink.layout_unit.pas` | `platform/geometry/layout_unit.h`, `.cc`. BSD |
| `platform/geometry/blink.length.pas` | `platform/geometry/length.h`, `.cc`, `calculation_value.h`, `.cc`, `calculation_expression_node.h`, `.cc`, `evaluation_input.h`, `color_channel_keyword.h`. LGPL 2 |
| `platform/graphics/blink.color.pas`, `blink.color_names.inc` | `platform/graphics/color.h`, `.cc`; the names are made by `tools/css.py` from `platform/color_data.gperf`. BSD: `licences/blink-apple.txt` |
| `platform/graphics/blink.gradient.pas` | `platform/graphics/gradient.h`, `.cc`. BSD: `licences/blink-apple.txt` |
| `platform/graphics/blink.graphics_context.pas` | `platform/graphics/graphics_context.*`. BSD: `licences/blink-apple.txt` |
| `platform/graphics/blink.image.pas` | `platform/graphics/image.cc`, `bitmap_image.cc`, `generated_image.cc`, `gradient_generated_image.cc`, `image_orientation.cc`. BSD: `licences/blink-apple.txt` |
| `platform/graphics/paint/blink.paint_property_nodes.pas` | `platform/graphics/paint/` `*_paint_property_node.*`, `property_tree_state.*`, `geometry_mapper.cc`, `geometry_mapper_transform_cache.cc`. BSD |
| `platform/graphics/paint/blink.paint_artifact.pas` | `platform/graphics/paint/paint_chunker.cc`, `paint_controller.cc`, `drawing_display_item.h`, `platform/graphics/compositing/paint_chunks_to_cc_layer.cc`, `chunk_to_layer_mapper.cc`. BSD |
| `platform/graphics/paint/blink.cull_rect.pas` | `platform/graphics/paint/cull_rect.*`. BSD |
| `platform/graphics/compositing/blink.pending_layer.pas` | `platform/graphics/compositing/pending_layer.*`, the class Layerizer of `paint_artifact_compositor.cc`. BSD |
| `platform/graphics/compositing/blink.property_tree_manager.pas` | `platform/graphics/compositing/property_tree_manager.*`, `paint_artifact_compositor.cc`, `content_layer_client_impl.cc`, `adjust_mask_layer_geometry.cc`. BSD |
| `platform/graphics/compositing/blink.layer_drawing.pas` | `cc/trees/draw_property_utils.cc`, `cc/layers/picture_layer_impl.cc`, `solid_color_layer_impl.cc`, `render_surface_impl.cc`, `tile_based_layer_impl.h`, `cc/tiles/picture_layer_tiling.cc`, `tile_size_calculator.cc`, `tiling_coverage_iterator.h`, `cc/base/tiling_data.cc`, `cc/raster/raster_source.cc`, `components/viz/service/display/software_renderer.cc`. BSD |
| `core/paint/blink.compositing_reason_finder.pas` | `paint/compositing/compositing_reason_finder.*` and parts of `paint/paint_layer.cc`. LGPL 2, BSD |
| `platform/geometry/blink.float_rounded_rect.pas` | `platform/geometry/float_rounded_rect.*`, `infinite_int_rect.h`. BSD |
| `platform/fonts/shaping/blink.shape_result_bloberizer.pas` | `platform/fonts/shaping/shape_result_bloberizer.cc`, `platform/fonts/font.cc`. LGPL 2 |
| `platform/fonts/shaping/blink.shape_cache.pas` | written for this port, in the place of `platform/fonts/shaping/shape_cache.h`. BSD |
| `core/css/blink.css_length_resolver.pas` | `css_length_resolver.h`, `.cc`, `css_value_clamping_utils.h`, `.cc`, and the units of `css_primitive_value.h`, `.cc`. LGPL 2, BSD |
| `core/css/blink.css_value.pas` | `css_value.h`, `.cc`, `css_identifier_value.*`, `css_custom_ident_value.*`, `css_string_value.*`, `css_value_list.*`, `css_value_pair.*`, `css_function_value.h`, `css_inherited_value.*` and the like, `css_value_pool.h`. LGPL 2 |
| `core/css/blink.css_primitive_value.pas` | `css_primitive_value.h`, `.cc`, `css_numeric_literal_value.*`, `css_math_function_value.*`, `css_math_expression_node.*`, `css_math_operator.*`. LGPL 2, BSD |
| `core/css/blink.css_math_expression_node_parser.pas` | the parser in `css_math_expression_node.cc`. BSD |
| `core/css/blink.css_path_values.pas` | `css/css_path_value.*`, `css/css_shape_value.*`. BSD |
| `core/css/blink.css_basic_shape_values.pas` | `css/css_basic_shape_values.h` and `.cc`. BSD: `licences/blink-apple.txt` |
| `core/css/blink.css_color_value.pas` | `css/css_color.*`, `css_unresolved_color_value.*`, `css_relative_color_value.*`, `css_color_mix_value.*`, `css_contrast_color_value.*`, `css_initial_color_value.*`, `css_light_dark_value_pair.*`, `color_function.h` and `properties/css_color_function_parser.*`. BSD |
| `core/css/blink.css_grid_values.pas` | `css/css_bracketed_value_list.*`, `css_grid_auto_repeat_value.*`, `css_grid_integer_repeat_value.*` and `css_grid_template_areas_value.*`. BSD: `licences/blink-apple.txt` |
| `core/css/blink.css_image_values.pas` | `css/css_url_data.*`, `css_uri_value.*`, `css_image_value.*`, `css_cursor_image_value.*`, `css_image_set_value.*`, `css_image_set_option_value.*`, `css_image_set_type_value.*`, `css_crossfade_value.*`, `css_image_generator_value.*` and `css_gradient_value.*`. LGPL 2 |
| `core/css/blink.css_gradient_image.pas` | `css/css_gradient_value.cc`. BSD: `licences/blink-apple.txt` |
| `core/css/blink.css_property_value.pas` | `css/css_property_value.h`, `css_pending_system_font_value.*` and `css_initial_value.*`. LGPL 2 |
| `core/css/blink.css_syntax_definition.pas` | `css/css_syntax_component.h`, `css/css_syntax_definition.*`, `css/css_syntax_string_parser.*` and `css/css_attr_type.*`. BSD |
| `core/css/blink.css_unparsed_values.pas` | `css/css_variable_data.*`, `css/css_unparsed_declaration_value.*`, `css/css_pending_substitution_value.*`, `css/css_invalid_variable_value.*` and `css/css_cyclic_variable_value.*`. BSD |
| `core/css/blink.css_values.pas` | `css/css_quad_value.*`, `css_counter_value.*`, `css_counter_content_value.*`, `css_content_distribution_value.*`, `css_repeat_style_value.*`, `css_border_image_slice_value.*`, `css_reflect_value.*`, `css_ratio_value.*`, `css_shadow_value.*`, `css_superellipse_value.*`, `css_font_family_value.*`, `css_font_feature_value.*`, `css_font_variation_value.*`, `css_font_style_range_value.*`, `css_palette_mix_value.*`, `css_axis_value.*`, `css_repeat_value.*` and `css_timing_function_value.*`. LGPL 2 |
| `core/css/blink.conditional_exp_node.pas` | `css/conditional_exp_node.*`, `css/kleene_value.h`. BSD |
| `core/css/blink.container_query.pas` | `css/container_query.*`, `css/container_query_set.*`, `css/container_selector.*` and `css/parser/container_query_parser.*`. BSD |
| `core/css/blink.css_font_face_values.pas` | `css/css_font_face_src_value.*` and `css/css_unicode_range_value.*`. BSD: `licences/blink-apple.txt`; LGPL 2 |
| `core/css/blink.css_property_value_set.pas` | `css/css_property_value_set.*` and part of `css/parser/css_parser_impl.cc`. LGPL 2 |
| `core/css/blink.media_query.pas` | `css/media_query_exp.*`, `css/media_query.*`, `css/media_query_set.h` and `css/media_list.*`. BSD, LGPL 2 |
| `core/css/blink.media_query_evaluator.pas` | `css/media_query_evaluator.*`. BSD: `licences/blink-apple.txt` |
| `core/css/blink.css_font_face.pas` | `css/font_face.*`, `css_font_face.*`, `css_font_face_source.*`, `local_font_face_source.*`, `remote_font_face_source.*`, `css_custom_font_data.h`, `css_segmented_font_face.*`. BSD: `licences/blink-apple.txt` |
| `core/css/blink.css_font_selector.pas`, `blink.font_face_cache.pas` | `css/css_font_selector.*`, `css_font_selector_base.*`, `font_face_cache.*`. BSD: `licences/blink-apple.txt` |
| `core/css/blink.font_size_functions.pas` | a part of `css/font_size_functions.*`. BSD |
| `core/css/resolver/blink.font_builder.pas` | `css/resolver/font_builder.*`, and parts of `style_builder_converter.cc` and `core/style/computed_style.cc`. LGPL 2, BSD |
| `tests/page_fonts_unittest.pas` | `css/font_face_cache_test.cc`, `font_size_functions_test.cc`. BSD |
| `core/css/blink.media_values.pas` | `css/media_values.*` and `css/media_values_cached.*`. BSD |
| `core/css/blink.rule_feature_set.pas` | `css/rule_feature_set.*` and `css/invalidation/`. LGPL 2 |
| `core/css/blink.selector_checker.pas` | `css/selector_checker.*`, `css/nth_index_cache.*` and `css/style_scope_frame.*`. LGPL 2 |
| `core/css/blink.style_rule.pas` | `css/style_rule*`, `css/style_scope.*`, `css/style_sheet_contents.*` and the text of `css/css_import_rule.cc` and its like. LGPL 2, BSD |
| `core/css/parser/blink.at_rule_descriptor_parser.pas` | `css/parser/at_rule_descriptor_parser.*`, `css/parser/at_rule_counter_style_descriptor_parser.cc` and `css/properties/css_parsing_utils.cc`. BSD |
| `core/css/parser/blink.conditional_parser.pas` | `css/parser/conditional_parser.*`. BSD |
| `core/css/parser/blink.css_at_rule_id.pas` | `css/parser/css_at_rule_id.*`. BSD |
| `core/css/parser/blink.css_parser.pas` | `css/parser/css_parser.*`, `css/parser/css_parser_impl.*` and `css/style_scope.cc`. BSD |
| `core/css/parser/blink.css_supports_parser.pas` | `css/parser/css_supports_parser.*` and `css/properties/css_parsing_utils.cc`. BSD |
| `core/css/parser/blink.media_query_parser.pas` | `css/parser/media_query_parser.*`, `css/parser/container_query_parser.*` and `css/media_query_exp.cc`. BSD |
| `core/css/blink.ua_counter_style_map.pas` | `css/ua_counter_style_map.cc`. BSD |
| `core/css/parser/blink.css_parser_fast_paths.pas` | `css/parser/css_parser_fast_paths.h` and `.cc`. BSD |
| `core/css/parser/blink.css_property_parser.pas` | `css/parser/css_property_parser.*`. BSD |
| `core/css/parser/blink.css_variable_parser.pas` | `css/parser/css_variable_parser.*`. BSD |
| `core/css/properties/blink.css_longhands.pas` | `css/properties/longhands/longhands_custom.cc` and `css/properties/css_parsing_utils.cc`. BSD |
| `core/css/properties/blink.css_parsing_utils.pas` | `css/properties/css_parsing_utils.h` and `.cc` and `css_color_function_parser.h` and `.cc`. BSD |
| `core/css/properties/blink.css_parsing_utils_effects.pas` | `css/properties/css_parsing_utils.h` and `.cc`. BSD |
| `core/css/properties/blink.css_parsing_utils_images.pas` | `css/properties/css_parsing_utils.h` and `.cc`. BSD |
| `core/css/properties/blink.css_parsing_utils_layout.pas` | `css/properties/css_parsing_utils.h` and `.cc`. BSD |
| `core/css/properties/blink.css_parsing_utils_paths.pas` | `css/properties/css_parsing_utils.h` and `.cc`. BSD |
| `core/css/properties/blink.css_parsing_utils_text.pas` | `css/properties/css_parsing_utils.h` and `.cc` and `css/parser/font_variant_*_parser.*`. BSD |
| `core/css/properties/blink.css_shorthands.pas` | `css/properties/shorthands/shorthands_custom.cc`, `css/properties/css_parsing_utils.cc` and the InitialValue functions of `css/properties/longhands/longhands_custom.cc`. BSD |
| `core/css/blink.cascade_layer.pas` | `css/cascade_layer.*` and `css/cascade_layer_map.*`. BSD |
| `core/css/blink.computed_style_text.pas` | `css/properties/computed_style_utils.*`, `css/properties/longhands/longhands_custom.cc` and `css/css_computed_style_declaration.*`. BSD |
| `core/css/blink.computed_value.pas` | `css/resolver/style_builder_converter.cc`. LGPL 2 |
| `core/css/blink.css_default_style_sheets.pas`, `.inc` | `css/css_default_style_sheets.*`, and the browser's own style sheets in `html/resources/` and `css/`, taken over by `tools/css.py`. LGPL 2, BSD |
| `core/css/blink.css_direction_aware_resolver.pas` | `css/properties/css_direction_aware_resolver.*`. BSD |
| `core/css/blink.element_rule_collector.pas` | `css/element_rule_collector.*`, `css/resolver/match_result.*` and `css/resolver/cascade_origin.h`. LGPL 2 |
| `core/css/blink.property_registration.pas` | `css/property_registration.*`, `css/property_registry.*` and `css/style_initial_data.*`. BSD |
| `core/css/blink.rule_set.pas` | `css/rule_set.*`. LGPL 2 |
| `core/css/blink.selector_filter.pas` | `css/selector_filter.*`. LGPL 2 |
| `core/css/blink.style_color.pas` | `css/style_color.*`, `dom/text_link_colors.*` and parts of `layout/layout_theme.cc` and `css/resolver/style_builder_converter.cc`. LGPL 2, BSD |
| `core/css/blink.style_engine.pas` | `css/style_engine.*`, `dom/style_element.*` and `html/link_style.*`. LGPL 2 |
| `core/css/parser/blink.css_if_parser.pas` | `css/parser/css_if_parser.*` and `css/if_condition.*`. BSD |
| `core/css/resolver/blink.style_adjuster.pas` | `css/resolver/style_adjuster.*`, and parts of `layout/layout_theme*`, `layout/list/list_marker.*` and `style/fill_layer.*`. LGPL 2 |
| `core/css/resolver/blink.style_builder.pas` | `css/resolver/style_builder.*`, `css/resolver/style_builder_converter.*`, `css/properties/longhands/longhands_custom.cc` and `custom_property.cc`. LGPL 2, BSD |
| `core/css/resolver/blink.style_cascade.pas` | `css/resolver/style_cascade.*`, `cascade_map.*`, `cascade_priority.h`, `cascade_resolver.*`, `cascade_expansion.*` and `cascade_filter.h`. BSD |
| `core/css/resolver/blink.style_resolver.pas` | `css/resolver/style_resolver.*`. LGPL 2 |
| `core/css/resolver/blink.style_resolver_state.pas` | `css/resolver/style_resolver_state.*`, `css/resolver/font_builder.*`, `css/font_size_functions.*` and `css/css_to_length_conversion_data.*`. LGPL 2, BSD |
| `core/html/blink.presentation_attributes.pas` | `CollectStyleForPresentationAttribute` of `dom/element.cc`, `html/`, `svg/svg_element.cc` and `mathml/mathml_element.cc`. LGPL 2 |
| `core/html/parser/blink.html_parser_idioms.pas` | `html/parser/html_parser_idioms.*` and `html/html_dimension.*`. BSD: `licences/blink-apple.txt` |
| `core/style/blink.computed_style.pas`, `.inc` | `style/computed_style.*`, `computed_style_base_constants.h`, `style_variables.*` and its like. The fields are made by `tools/css.py`. LGPL 2 |
| `core/style/blink.grid_area.pas` | `style/grid_area.h`. BSD: `licences/blink-apple.txt` |
| `core/style/blink.grid_track_list.pas` | `style/grid_track_size.h`, `grid_track_list.*`, `grid_position.h`, `computed_grid_track_list.h`, `computed_grid_template_areas.*`, and parts of `css/resolver/style_builder_converter.cc`. BSD: `licences/blink-apple.txt` |
| `core/style/blink.layout_style.pas` | `style/computed_style.*` and `computed_style_constants.h`. LGPL 2 |
| `platform/text/blink.writing_mode.pas` | `platform/text/writing_mode.h`, `writing_direction_mode.h`, `writing_mode_utils.h`. BSD |
| `core/layout/geometry/blink.layout_geometry.pas` | `layout/geometry/`, and `layout/min_max_sizes.h`. BSD |
| `core/layout/exclusions/blink.exclusion_space.pas` | `layout/exclusions/`. BSD |
| `core/css/blink.counter_style.pas`, `blink.ua_counter_styles.inc` | `css/counter_style.*`, `css/counter_style_map.*`; the styles are taken over by `tools/css.py` from `css/ua_counter_style_map.cc`. BSD |
| `core/css/blink.counters_attachment_context.pas` | `css/counters_attachment_context.*`, `style/counter_directives.*` and `html/list_item_ordinal.*`. BSD |
| `core/layout/blink.layout_object.pas` | `layout/layout_object.*`, `layout_box*`, `layout_block*`, `layout_inline.*`, `layout_text*`, `layout_view.*`, `layout_replaced.*`, `layout_quote.*`, `layout_counter.*` and the boxes of `layout/flex/`, `grid/`, `list/` and `table/`. LGPL 2, BSD |
| `core/layout/blink.constraint_space.pas`, `blink.layout_result.pas`, `blink.fragment_builder.pas` | `layout/constraint_space*`, `layout_result.*`, `physical_*fragment.*`, `box_fragment_builder.*`, `line_box_fragment_builder.*`, `fragment_builder.*`. BSD |
| `core/layout/blink.length_utils.pas`, `blink.absolute_utils.pas`, `blink.floats_utils.pas` | the files with these names in `layout/`. BSD |
| `core/layout/blink.block_node.pas`, `blink.block_layout_algorithm.pas`, `blink.replaced_layout_algorithm.pas`, `blink.out_of_flow_layout_part.pas` | the files with these names in `layout/`, `layout_input_node.*` and `inline/inline_containing_block_utils.*`. BSD |
| `core/layout/inline/` | the files with these names in `layout/inline/`, and `line_box_fragment_builder.*`, `logical_line_item.*`, `inline_child_layout_context.*`. BSD |
| `core/layout/flex/`, `core/layout/blink.baseline_utils.pas`, `core/layout/geometry/blink.layout_unit_diffuser.pas` | `layout/flex/`, `layout/baseline_utils.h`, `logical_box_fragment.h` and `geometry/layout_unit_diffuser.h`. BSD |
| `core/layout/forms/`, `core/layout/blink.text_utils.pas` | `layout/forms/`, `layout/text_utils.*`, `platform/fonts/plain_text_node.*`, and parts of `layout/layout_box.cc` and `layout/layout_theme*.cc`. LGPL 2, BSD |
| `core/layout/grid/` | `layout/grid/`. BSD |
| `core/layout/table/` | the files with these names in `layout/table/`, and `table_section_layout_algorithm.*`, `table_row_layout_algorithm.*`, `table_node.*`, `table_child_iterator.*`, `table_constraint_space_data.h`, `table_fragment_data.h`, `table_column_location.h` and `layout_table_column_visitor.h`. BSD, LGPL 2 |
| `tests/table_layout_utils_unittest.pas` | `layout/table/table_layout_utils_test.cc`, `layout_table_test.cc`. BSD |
| `core/layout/list/blink.list_marker.pas` | `layout/list/`. BSD, LGPL 2 |
| `core/layout/blink.scrollable_overflow.pas` | `layout/scrollable_overflow_calculator.*`, `transform_utils.cc` and parts of `layout_box.cc`. BSD, LGPL 2 |
| `core/style/blink.style_alignment.pas` | `style/style_self_alignment_data.h`, `style_content_alignment_data.h`, and parts of `computed_style.*`. BSD |
| `core/style/blink.fill_layer.pas` | `style/fill_layer.*`, `css/resolver/css_to_style_map.cc`. LGPL 2 |
| `core/style/blink.shadow.pas` | `style/shadow_data.*`, `shadow_list.*`. LGPL 2 |
| `core/style/blink.style_image.pas` | `style/style_image.h`, `style_fetched_image.cc`, `style_generated_image.cc`. LGPL 2 |
| `core/paint/blink.background_geometry.pas` | `paint/background_image_geometry.*`, `box_background_paint_context.*`. LGPL 2 |
| `core/paint/blink.box_border_painter.pas` | `paint/box_border_painter.*`, `contoured_border_geometry.*`, `style/border_edge.*`, `platform/graphics/styled_stroke_data.cc`. BSD |
| `core/paint/blink.box_decoration_painter.pas` | `paint/box_fragment_painter.cc`, `box_decoration_data.h`, `table_painters.cc`, `fieldset_painter.cc`, `fieldset_paint_info.cc`, `inline_box_fragment_painter.cc`. BSD |
| `core/paint/blink.box_painter.pas` | `paint/box_painter_base.*`, `box_decoration_data.*`, `rounded_inner_rect_clipper.*`. BSD |
| `core/paint/blink.clip_path.pas` | `paint/clip_path_clipper.cc`, `paint/geometry_box_utils.cc`, `style/basic_shapes.cc`, `css/basic_shape_functions.cc`, `layout/svg/layout_svg_resource_clipper.cc`. LGPL 2, BSD |
| `core/paint/blink.filter_effect_builder.pas` | `paint/filter_effect_builder.cc`, `box_reflection_utils.cc`, `paint_layer.cc`, `layout/svg/svg_resources.cc`, `style/filter_operations.cc`, `platform/graphics/box_reflection.cc`, `filters/paint_filter_builder.cc`. LGPL 2, BSD |
| `core/paint/blink.visual_overflow.pas` | `layout/ink_overflow.cc`, `physical_box_fragment.cc`, `inline/fragment_item.cc`, `layout_inline.cc`, `svg/layout_svg_root.cc`, `paint/paint_layer.cc`. LGPL 2, BSD |
| `core/svg/graphics/filters/blink.svg_filter_builder.pas` | `svg/graphics/filters/svg_filter_builder.cc`, `svg_fe_image.cc`, `svg/svg_filter_element.cc`, `svg_filter_primitive_standard_attributes.cc`, `svg_fe_*_element.cc`. LGPL 2 |
| `platform/graphics/filters/blink.filter_effect.pas` | `platform/graphics/filters/`, `platform/graphics/interpolation_space.cc`. LGPL 2, BSD |
| `platform/graphics/blink.compositor_filter_operations.pas` | `platform/graphics/compositor_filter_operations.*`, `cc/paint/filter_operation.cc`, `filter_operations.cc`, `render_surface_filters.cc`. BSD |
| `tests/test_paint_artifact.pas` | `platform/testing/test_paint_artifact.*`, `paint_property_test_helpers.*`. BSD |
| `tests/pending_layer_unittest.pas` | `platform/graphics/compositing/pending_layer_test.cc`. BSD |
| `tests/paint_artifact_compositor_unittest.pas` | `platform/graphics/compositing/paint_artifact_compositor_test.cc`. BSD |
| `tests/compositing_reason_finder_unittest.pas` | `paint/compositing/compositing_reason_finder_test.cc`. BSD |
| `tests/rect_unittest.pas` | `ui/gfx/geometry/rect_unittest.cc`, `rect_f_unittest.cc`. BSD |
| `tests/animation_unittest.pas` | `ui/gfx/geometry/cubic_bezier_unittest.cc`, `third_party/blink/renderer/platform/animation/timing_function_test.cc`. BSD |
| `tests/scroll_animator_unittest.pas` | `cc/animation/scroll_offset_animation_curve_unittest.cc`. BSD |
| `tests/filters_unittest.pas` | `cc/paint/filter_operations_unittest.cc`, `platform/graphics/filters/fe_composite_test.cc`. BSD |
| `core/paint/blink.fragment_painter.pas` | `paint/box_fragment_painter.cc`, `inline_box_fragment_painter.cc`, `paint_layer_painter.cc`, `scoped_paint_state.cc`, `replaced_painter.cc`, `view_painter.cc`. BSD: `licences/blink-apple.txt` |
| `core/paint/blink.nine_piece_image_grid.pas`, `blink.nine_piece_image_painter.pas` | `paint/nine_piece_image_grid.*`, `nine_piece_image_painter.cc`, `css/resolver/css_to_style_map.cc`, `style/nine_piece_image.*`. BSD, LGPL 2 |
| `core/paint/blink.outline_painter.pas` | `paint/outline_painter.cc`, `fragment_painter.cc`, `platform/graphics/platform_focus_ring.cc`. BSD |
| `core/paint/blink.paint_layer.pas` | `paint/paint_layer.*`, `paint_layer_stacking_node.*`, `fragment_data.h`. LGPL 2 |
| `core/paint/blink.sticky_position.pas` | `page/scrolling/sticky_position_scrolling_constraints.*` and parts of `layout/layout_box_model_object.cc`. LGPL 2, BSD |
| `core/paint/blink.paint_property_builder.pas` | `paint/paint_property_tree_builder.cc`. BSD |
| `core/paint/blink.replaced_painter.pas` | `paint/image_painter.cc`, `layout/layout_replaced.cc`. LGPL 2 |
| `core/paint/blink.style_transform.pas` | `css/resolver/transform_builder.cc`, `style/style_*_transform_operation.h`, `platform/transforms/*_operation.cc`. LGPL 2 |
| `core/paint/blink.svg_painter.pas` | `paint/svg_*_painter.cc`, `paint/scoped_svg_paint_state.cc`, `paint/clip_path_clipper.cc`, `layout/svg/layout_svg_resource_{clipper,masker,pattern}.cc`. LGPL 2, BSD |
| `core/paint/blink.text_decoration_painter.pas` | `paint/text_decoration_info.cc`, `text_decoration_painter.cc`, `decoration_line_painter.cc`, `inline_paint_context.cc`, `layout/text_decoration_offset.cc`. BSD |
| `core/paint/blink.theme_painter.pas` | `paint/theme_painter.*`, `theme_painter_default.*`, `scrollable_area_painter.cc`, `paint_layer_scrollable_area.cc`, `layout/layout_progress.cc`, `layout/layout_theme_default.cc`. LGPL 2, BSD |
| `core/paint/blink.text_painter.pas` | `paint/text_fragment_painter.cc`, `text_painter.cc`, `line_relative_rect.cc`. BSD |
| `modules/media_controls/blink.media_controls.pas` | `modules/media_controls/media_controls_impl.*`, `media_controls_shared_helper.*` and `elements/`, `core/html/media/media_controls.*`. BSD, parts of it as in `licences/blink-apple.txt`. The style sheet and pictures of `modules/media_controls/resources/` are taken over by `tools/css.py`. BSD |
| `core/html/media/blink.media_resource.pas` | parts of `core/html/media/html_media_element.cc`. BSD: `licences/blink-apple.txt` |
| `src/media/base/media.mime_util.pas` | in place of Chromium's `media/base/mime_util_internal.cc`. BSD |
| `src/media/formats/media.file_info.pas` | written for BLAISE, in place of FFmpeg as asked by Chromium's `media/filters/ffmpeg_demuxer.cc`. BSD |
| `src/media/formats/media.mpeg_audio.pas` | Chromium's `media/formats/mpeg/mpeg1_audio_stream_parser.cc`, `mpeg_audio_stream_parser_base.cc`. BSD |
| `tests/media_controls_unittest.pas` | `modules/media_controls/media_controls_impl_test.cc`. BSD |
| `core/loader/blink.image_resource.pas` | `loader/resource/image_resource_content.*`, `svg/graphics/svg_image.*`, `style/style_image.h`. LGPL 2 |
| `core/loader/blink.icons.inc` | the pictures of `third_party/blink/public/default_100_percent/blink/`, by `tools/icons.py`. BSD |
| `platform/image-decoders/blink.image_decoder.pas` | `platform/image-decoders/`. BSD |
| `platform/image-decoders/blink.bmp_image_reader.pas` | `platform/image-decoders/bmp/bmp_image_reader.*`. BSD |
| `platform/network/blink.network_utils.pas` | `platform/network/network_utils.*`, `net/base/data_url.cc`. BSD |
| `tests/block_layout_algorithm_unittest.pas` | `layout/block_layout_algorithm_test.cc`, `out_of_flow_layout_part_test.cc`. BSD |
| `tests/fieldset_layout_algorithm_unittest.pas` | `layout/forms/fieldset_layout_algorithm_test.cc`, `layout_text_control_inner_editor_test.cc`. BSD |
| `tests/text_resource_decoder_unittest.pas` | `core/html/parser/text_resource_decoder_test.cc`, `platform/wtf/text/text_encoding_test.cc`. BSD |
| `tests/svg_parser_utilities_unittest.pas` | `core/svg/svg_parser_utilities_test.cc`. BSD |
| `tests/affine_transform_unittest.pas` | `platform/transforms/affine_transform_test.cc`. BSD |
| `tests/svg_layout_unittest.pas` | the tests in `core/layout/svg/` and `core/svg/` that are named at its top. BSD |
| `tests/svg_path_unittest.pas` | `core/svg/svg_path_parser_test.cc`. BSD |
| `tests/html_srcset_parser_unittest.pas` | `core/html/parser/html_srcset_parser_test.cc`, `core/css/parser/sizes_attribute_parser_test.cc`. BSD |
| `core/dom/blink.layout_tree_builder.pas` | `dom/layout_tree_builder.*`, parts of `dom/element.cc`, `text.cc`, `pseudo_element.cc`, `first_letter_pseudo_element.cc`, `layout/list/list_marker.*`, `style/content_data.*`, `css/resolver/style_resolver.cc` and `html/html_html_element.cc`. LGPL 2, BSD |
| `tests/css_variable_parser_unittest.pas` | `core/css/parser/css_variable_parser_test.cc`, `core/css/css_syntax_definition_test.cc`, `core/css/css_attr_type_test.cc`. BSD |
| `core/css/parser/blink.sizes_attribute_parser.pas` | `sizes_attribute_parser.*`. BSD |
| `tests/css_parser_unittest.pas`, `tests/media_query_unittest.pas` | the tests of the same parts in `core/css/`, named at the top of each. BSD |
| `tests/selector_checker_unittest.pas` | written for BLAISE, after `core/css/selector_checker_test.cc` and `core/css/selector_filter_test.cc`. BSD. Its data is made by `tools/selector_matching.py` |
| `tests/counter_style_unittest.pas`, `layout_geometry_unittest.pas`, `layout_tree_unittest.pas`, `layout_test_page.pas` | the tests of the same parts in `core/css/`, `core/dom/` and `core/layout/`, named at the top of each. BSD |
| `tests/outline_painter_unittest.pas` | written for BLAISE, after `core/paint/outline_painter_test.cc`, `core/html/forms/` and Skia's `tests/`. BSD |
| `tests/scrolled_boxes_unittest.pas` | the tests of the same parts in `core/layout/`: `layout_box_test.cc` and `layout_box_model_object_test.cc`. BSD |
| `tests/style_cascade_unittest.pas`, `cascade_layer_unittest.pas`, `css_if_parser_unittest.pas` | the tests of the same parts in `core/css/`, named at the top of each. BSD |
| `tests/styles/declarations.txt` | declarations from `css/` of the web-platform-tests: `licences/web-platform-tests.txt`. `tests/computed_styles_data.inc` is made from it and from pages written for BLAISE by `tools/computed_styles.py` |
| `tests/css_values_data.inc` | declarations from `css/` of the web-platform-tests: `licences/web-platform-tests.txt`. Made by `tools/css_values.py` |
| `tests/html5lib_unittest.pas`, `html5lib_data.inc` | `html/syntax/parsing/` of the web-platform-tests: `licences/web-platform-tests.txt`. The data is from html5lib, made by `tools/html5lib.py`: `licences/html5lib-tests.txt` |
| `platform/scheduler/blink.event_loop.pas` | platform/scheduler. BSD |
| `platform/bindings/blink.script_wrappable.pas` | `platform/bindings/script_wrappable.h` and `dom_data_store.h`. BSD |
| `platform/bindings/blink.unified_heap.pas` | written for BLAISE. BSD |
| `platform/loader/blink.fetcher.pas` | platform/loader/fetch. BSD |
| `bindings/core/v8/blink.idl.pas` | written for BLAISE. BSD |
| `bindings/core/v8/blink.v8_binding.pas` | bindings/core/v8/ of Blink, Chromium 150.0.7871.323: `v8_binding_for_core.*`, `idl_types.h`, `native_value_traits_impl.h`, v8_interface_*, `script_state.*` and what bind_gen writes. BSD |
| `bindings/core/v8/blink.script_controller.pas` | `bindings/core/v8/script_controller.*`, `v8_script_runner.*`, `v8_initializer.*`, `js_event_handler_for_content_attribute.*`, `rejected_promises.*` and `core/execution_context/execution_context.*`. BSD |
| `bindings/core/v8/serialization/blink.serialized_value.pas` | `v8/src/objects/value-serializer.*` and bindings/core/v8/serialization. BSD |
| `bindings/core/v8/serialization/blink.structured_clone.pas` | bindings/core/v8/serialization, `v8/src/objects/value-serializer.*` and the HTML standard. BSD |
| `core/blink.core_initializer.pas` | `core/core_initializer.*`. BSD |
| `core/html/blink.html_frame_elements.pas` | `core/html/html_frame_element_base.*`, `html_iframe_element.*`, `html_frame_owner_element.*` and `html_frame_element.*`. LGPL |
| `core/html/custom/blink.custom_element.pas` | `core/html/custom/custom_element.*`, `custom_element_registry.*`, `custom_element_definition.*`, `script_custom_element_definition*.*` and `custom_element_reaction*.*` and `bindings/core/v8/v8_html_constructor.*`. BSD |
| `core/html/shadow/blink.shadow_trees.pas` | core/html/: `html_details_element.*`, `html_meter_element.*`, `html_progress_element.*`, `html_image_fallback_helper.*` and, below forms/, `text_field_input_type.*`, `search_input_type.*`, `range_input_type.*`, `file_input_type.*`, `color_input_type.*`, `multiple_fields_temporal_input_type_view.*`, `date_time_edit_element.*`, `date_time_field_elements.*`, `html_text_area_element.*`, `select_type.*`, `html_option_element.*` and html_opt_group_element.*. (C) 1999-2001 Lars Knoll, Antti Koivisto, Dirk Mueller,. LGPL |
| `core/html/shadow/blink.shadow_elements.pas` | core/html/shadow/: `shadow_element_names.*`, `shadow_element_utils.*`, and those classes of core/html/forms/ that are made for such a part, as `slider_thumb_element.h` and `text_control_inner_elements.h`. LGPL |
| `core/editing/serializers/blink.markup.pas` | `core/editing/serializers/markup_accumulator.*` and `markup_formatter.*`. BSD, Apple |
| `core/dom/blink.mutation_observer.pas` | core/dom/ `mutation_observer.*`, `mutation_observer_registration.*`, `mutation_record.*` and `mutation_observer_interest_group.*`. BSD |
| `core/dom/blink.node_iterator.pas` | `core/dom/node_iterator.*`, `node_iterator_base.*` and `tree_walker.*`. LGPL |
| `core/dom/blink.range.pas` | `core/dom/range.*`, `static_range.*`, `abstract_range.*` and `range_boundary_point.h`. LGPL |
| `core/dom/blink.node_list.pas` | `core/dom/live_node_list.*`, `static_node_list.h`, `child_node_list.*`, `dom_token_list.*`, `named_node_map.*`, `dataset_dom_string_map.*` and `core/html/html_collection.*`. LGPL |
| `core/dom/blink.reflection.pas` | bindings/scripts/bind_gen/interface.py and what `core/dom/element.*` has for it,. LGPL |
| `core/dom/blink.names.pas` | `core/dom/document.cc` and `core/html/custom/custom_element.*`. LGPL |
| `core/dom/blink.dom_methods.pas` | `core/dom/node.*`, `element.*`, `document.*`, `dom_implementation.*`, `parent_node.*`, `child_node.*`, `character_data.*` and `shadow_root.*` and `core/xml/dom_parser.*`. LGPL |
| `core/dom/events/blink.event.pas` | `core/dom/events/event.*`, `event_target.*`, `event_dispatcher.*`, `event_path.*`, `event_listener_map.*`, `registered_event_listener.*`, `core/dom/abort_signal.*` and `abort_controller.*`. LGPL |
| `core/frame/blink.dom_window.pas` | `core/frame/local_dom_window.*`, `dom_window.*`, `location.*`, `history.*`, `navigator.*`, `screen.*`, `dom_timer.*`, `core/dom/document.*`, `core/timing/performance.*` and `scripted_animation_controller.*`. LGPL |
| `core/frame/blink.local_frame.pas` | `core/frame/local_frame.*`, `local_dom_window.*`, `core/loader/document_loader.*`, `frame_loader.*`, `core/dom/document.*` and the HTML standard. LGPL |
| `core/url/blink.dom_url.pas` | `core/url/dom_url.*`, `dom_url_utils.*`, `url_search_params.*` and `platform/network/form_data_encoder.*`. BSD |
| `core/svg/blink.svg_view_spec.pas` | core/svg/: `svg_view_spec.cc`, and part of `svg_svg_element.cc`. LGPL |
| `core/svg/blink.svg_parser_utilities.pas` | `core/svg/svg_parser_utilities.*`. LGPL |
| `core/svg/blink.svg_preserve_aspect_ratio.pas` | core/svg/: `svg_preserve_aspect_ratio.*` and `svg_fit_to_view_box.*`. LGPL |
| `core/svg/blink.svg_length.pas` | core/svg/: `svg_length.*`, `svg_length_context.*`, `svg_rect.*` and `svg_fit_to_view_box.*`. LGPL |
| `core/svg/blink.svg_path.pas` | core/svg/: `svg_path_data.h`, `svg_path_string_source.*`, `svg_path_parser.*`, `svg_path_builder.*` and `svg_point_list.*`. LGPL |
| `core/svg/blink.svg_transform_list.pas` | core/svg/: `svg_transform_list.*` and `svg_transform.*`. LGPL |
| `core/layout/svg/blink.svg_paint_servers.pas` | written for BLAISE. BSD |
| `core/layout/svg/blink.svg_layout_data.pas` | fields of the classes in Chromium 150's core/layout/svg/. LGPL |
| `core/layout/svg/blink.svg_marker_data.pas` | `core/layout/svg/svg_marker_data.*`. LGPL |
| `core/layout/svg/blink.svg_text_layout_attributes_builder.pas` | core/layout/svg/ `svg_text_layout_attributes_builder.*`, and FindSvgTextChunks in `core/layout/inline/inline_node.cc`. BSD |
| `core/layout/svg/blink.svg_text_layout_algorithm.pas` | `core/layout/svg/svg_text_layout_algorithm.*` and `layout_svg_text_path.*`, and those parts of `core/layout/inline/fragment_item.cc` that turn and stretch letters. LGPL |
| `core/layout/svg/blink.svg_text_data.pas` | `core/layout/svg/svg_character_data.h`, `svg_inline_node_data.h`, `resolved_text_layout_attributes_iterator.h`, and the text fragment data in `core/layout/inline/fragment_item.h`. BSD |
| `core/layout/svg/blink.svg_layout.pas` | core/: layout/svg/ (`layout_svg_*.cc`, `svg_content_container.cc`, `svg_layout_support.cc`, `transform_helper.cc`) and svg/ (`svg_length_functions.cc`, `svg_*_element.cc`). LGPL |
| `core/layout/inline/blink.initial_letter_utils.pas` | `core/layout/inline/initial_letter_utils.*`. BSD |
| `core/layout/inline/blink.justification_utils.pas` | `core/layout/inline/justification_utils.*`. BSD |
| `core/layout/inline/blink.logical_line_builder.pas` | `core/layout/inline/logical_line_builder.*`. BSD |
| `core/layout/inline/blink.inline_item.pas` | `core/layout/inline/inline_item.*`, `inline_items_data.*`, `inline_node_data.h` and `inline_item_text_index.h`. BSD |
| `core/layout/inline/blink.line_truncator.pas` | `core/layout/inline/line_truncator.*`. BSD |
| `core/layout/inline/blink.inline_layout_algorithm.pas` | `core/layout/inline/inline_layout_algorithm.*` and `line_box_fragment_builder.*`. BSD |
| `core/layout/inline/blink.line_breaker.pas` | `core/layout/inline/line_breaker.*`, `leading_floats.h` and `line_break_point.h`. BSD |
| `core/layout/inline/blink.inline_box_state.pas` | `core/layout/inline/inline_box_state.*`, `logical_line_item.*` and `line_utils.*`. BSD |
| `core/layout/inline/blink.inline_items_builder.pas` | `core/layout/inline/inline_items_builder.*`, `inline_item_segment.*`, `text_auto_space.*`, and that part of `inline_node.cc`. BSD |
| `core/layout/inline/blink.line_info.pas` | `core/layout/inline/line_info.*`, `inline_item_result.*` and `hyphen_result.*`. BSD |
| `core/layout/inline/blink.fragment_items_builder.pas` | `core/layout/inline/fragment_items_builder.*` and `fragment_item.*`. BSD |
| `core/layout/inline/blink.inline_node.pas` | `core/layout/inline/inline_node.*` and `inline_child_layout_context.*`. BSD |
| `core/layout/flex/blink.flex_line_breaker.pas` | `core/layout/flex/flex_item.h`, `flex_line_breaker.*`, `line_flexer.*` and `flex_child_iterator.*`. BSD |
| `core/layout/flex/blink.flex_layout_algorithm.pas` | `core/layout/flex/flex_layout_algorithm.*` and `flex_line.h`. BSD |
| `core/layout/grid/blink.grid_data.pas` | `core/layout/grid/grid_data.h`, `grid_item.*`, `grid_sizing_tree.*` and `grid_subtree.h`. BSD |
| `core/layout/grid/blink.grid_placement.pas` | `core/layout/grid/grid_placement.*`, and GridPlacementData of `grid_data.h`. BSD |
| `core/layout/grid/blink.grid_layout_algorithm.pas` | `core/layout/grid/grid_layout_algorithm.*` and parts of `grid_layout_utils.*` and `grid_node.cc`. BSD |
| `core/layout/grid/blink.grid_line_resolver.pas` | `core/layout/grid/grid_line_resolver.*` and `grid_named_line_collection.*`. BSD |
| `core/layout/grid/blink.grid_node.pas` | `core/layout/grid/grid_node.*`, `layout_grid.*`, `subgrid_min_max_sizes_cache.h` and part of `grid_layout_utils.h`. BSD |
| `core/layout/grid/blink.grid_layout_utils.pas` | `core/layout/grid/grid_layout_utils.*` and `grid_baseline_accumulator.h`, and AlignmentOffset of `core/layout/layout_utils.cc`. BSD |
| `core/layout/grid/blink.grid_track_collection.pas` | `core/layout/grid/grid_track_collection.*`. BSD |
| `core/layout/grid/blink.grid_track_sizing_algorithm.pas` | `core/layout/grid/grid_track_sizing_algorithm.*`. BSD |
| `core/layout/table/blink.table_layout_algorithm.pas` | `core/layout/table/table_layout_algorithm.*`, `table_section_layout_algorithm.*` and `table_row_layout_algorithm.*`. BSD |
| `core/layout/table/blink.table_borders.pas` | `core/layout/table/table_borders.*`. BSD |
| `core/layout/table/blink.table_layout_utils.pas` | `core/layout/table/table_layout_utils.*` and `table_node.*`. BSD |
| `core/layout/table/blink.table_types.pas` | `core/layout/table/table_layout_algorithm_types.*`, `table_constraint_space_data.h`, `table_fragment_data.h`, `table_column_location.h`, `layout_table_column_visitor.h`, `table_child_iterator.*` and the tabulator of `table_layout_utils.*`. BSD |
| `core/layout/forms/blink.control_sizes.pas` | `core/layout/layout_box.cc` (the DefaultIntrinsicContent... functions), `layout/forms/layout_text_control.*`, `layout/layout_theme*.cc` and `html/forms/number_input_type.cc`. LGPL |
| `core/layout/forms/blink.fieldset_layout_algorithm.pas` | `core/layout/forms/fieldset_layout_algorithm.*`. BSD |
| `core/messaging/blink.message_port.pas` | core/messaging, `core/events/message_event.*` and LocalDOMWindow::postMessage. BSD |
| `core/css/blink.selector_query.pas` | `core/css/selector_query.*` and `core/dom/container_node.*`. BSD, Apple |
| `core/css/blink.css_property_names.pas` | build/scripts/core/css/templates/ css_property_names.h.tmpl, `core/css/properties/css_property.h` and `css_unresolved_property.h`, and a part of core/css/parser/ `css_property_parser.cc`. BSD, Apple |
| `core/script/blink.modulator.pas` | `core/script/modulator_impl_base.*`, `import_map.*` and core/loader/modulescript. BSD |
| `core/script/blink.script_loader.pas` | `core/script/script_loader.*`, `script_runner.*`, `html_parser_script_runner.*`, `core/html/html_script_element.*` and `core/svg/svg_script_element.*`. LGPL |
| `platform/text/blink.date_components.pas` | `platform/text/date_components.*`. BSD |
| `core/page/blink.focus_controller.pas` | `core/page/focus_controller.*`, and what core/dom/ `document.*`, `element.*`, `tree_scope.*` and `core/html/html_element.*` have for it. LGPL |
| `core/html/blink.html_dialogs.pas` | core/html/: `html_dialog_element.*`, `html_details_element.*`, `html_summary_element.*`, the popovers of `html_element.*`, `popover_data.h`, `closewatcher/close_watcher.*` and the buttons of `forms/html_form_control_element.*`. LGPL |
| `core/html/blink.html_methods.pas` | core/html/: `html_element.*`, `html_hyperlink_element_utils.*`, `html_anchor_element.*`, `html_area_element.*`, `html_table_element.*`, `html_table_section_element.*`, `html_table_row_element.*`, `html_table_cell_element.*`, `html_table_rows_collection.*`, `html_olist_element.*`, `html_base_element.*`, `html_title_element.*`, `html_map_element.*`, `html_marquee_element.*` and core/dom/ `dom_url_utils.*`. LGPL |
| `core/html/blink.html_style_elements.pas` | `core/html/html_style_element.*`, `html_link_element.*`, `link_style.*`, `link_resource.*` and `core/css/style_element.*`. BSD |
| `core/html/forms/blink.form_controls.pas` | core/html/forms/: `html_input_element.*`, `html_text_area_element.*`, `text_control_element.*`, `html_select_element.*`, `html_option_element.*`, `html_options_collection.*`, `html_button_element.*`, `html_label_element.*`, `html_field_set_element.*`, `html_legend_element.*`, `html_output_element.*`, `html_data_list_element.*`, `html_form_controls_collection.*`, `radio_node_list.*`, `listed_element.*`, `validity_state.*`, core/html/ `html_meter_element.*`, `html_progress_element.*` and core/html/custom/ `element_internals.*`, `custom_state_set.*`. LGPL |
| `core/html/forms/blink.form_data.pas` | core/html/forms/: `form_data.*`, `form_data_event.*`, `html_form_element.*`, `form_submission.*`, `submit_event.*` and `platform/network/form_data_encoder.*`, and the HTML standard. LGPL |
| `core/editing/blink.element_inner_text.pas` | `core/editing/element_inner_text.cc`. BSD |
| `core/dom/blink.element_geometry.pas` | core/: `dom/element.cc`, `html/html_element.cc`, `dom/tree_scope.cc`, `frame/local_dom_window.cc`, `frame/dom_visual_viewport.cc`, `css/media_query_list.*`, `css/dom_window_css.cc`, `layout/layout_box_model_object.cc` and `scroll/scroll_into_view_util.cc`. LGPL |
| `core/frame/blink.page_layout.pas` | core/: `dom/document.cc` (UpdateStyleAndLayout), `layout/layout_object.cc` (quads), `paint/paint_layer.cc` (hit tests) and `scroll/scrollable_area.cc`. LGPL |
| `core/fileapi/blink.blob.pas` | core/fileapi/: `blob.*`, `file.*`, `file_list.*`, `file_reader.*`, `public_url_manager.*`, and of the File API what these leave to other parts of Chromium. BSD |
| `core/geometry/blink.dom_geometry.pas` | `core/geometry/dom_point*.*`, `dom_rect*.*`, `dom_quad.*` and `dom_matrix*.*`. BSD |
| `core/input/blink.keyboard_event_manager.pas` | `core/input/keyboard_event_manager.*`, FocusController::AdvanceFocus of core/page/, the ways of core/html/forms/ `*_input_type*.cc`, `html_button_element.cc` and `html_form_element.cc` (SubmitImplicitly), and `core/events/keyboard_event.*`. LGPL |
| `core/input/blink.event_handler.pas` | core/input/ `event_handler.*`, `mouse_event_manager.*`, `pointer_event_manager.*`, `touch_event_manager.*`, `boundary_event_dispatcher.*`, `mouse_wheel_event_manager.*`, and core/events/ `pointer_event_factory.*`, `mouse_event.*`, `touch.*`, `touch_list.*`. LGPL |
| `core/css/blink.style_property_serializer.pas` | `core/css/style_property_serializer.cc`, `css/cssom_utils.cc` and the reading part of `css/css_property_value_set.cc`. BSD |
| `core/css/blink.css_style_sheet.pas` | `core/css/css_style_sheet.*`, `css_rule.*`, `css_grouping_rule.*` and the units for each kind of rule, `css_rule_list.h`, `media_list.*`, `style_sheet_list.*`. BSD |
| `core/css/blink.css_style_declaration.pas` | `core/css/css_style_declaration.*`, `abstract_property_set_css_style_declaration.*`, `inline_css_style_declaration.*` and `style_rule_css_style_declaration.*`. BSD |
| `core/css/blink.computed_style_declaration.pas` | core/css/: `css_computed_style_declaration.*`, `properties/computed_style_utils.*` and the functions CSSValueFromComputedStyleInternal that ask for the layout. LGPL |
| `core/css/parser/blink.css_value_text.pas` | ParseSingleValue, ParseColor and ParseSystemColor of Chromium 150's `core/css/parser/css_parser.*`. BSD |
| `modules/canvas/imagebitmap/blink.image_bitmap_factories.pas` | `modules/canvas/imagebitmap/image_bitmap_factories.*`, `core/imagebitmap/image_bitmap.cc` and `image_bitmap_source.*`. BSD |
| `modules/canvas/imagebitmap/blink.image_bitmap_rendering_context.pas` | `modules/canvas/imagebitmap/image_bitmap_rendering_context.*`. BSD |
| `modules/canvas/canvas2d/blink.base_rendering_context_2d.pas` | `modules/canvas/canvas2d/canvas_2d_recorder_context.*`, `base_rendering_context_2d.*`, `canvas_rendering_context_2d.*`, `modules/canvas/offscreencanvas2d/offscreen_canvas_rendering_context_2d.*` and their `.idl` files. BSD, Apple |
| `modules/canvas/canvas2d/blink.canvas_style.pas` | `modules/canvas/canvas2d/canvas_style.*`, `canvas_gradient.*`, `canvas_pattern.*`, their `.idl` files and `v8_canvas_style.*`. BSD, Apple |
| `modules/canvas/canvas2d/blink.canvas_state.pas` | `modules/canvas/canvas2d/canvas_rendering_context_2d_state.*`. BSD |
| `modules/canvas/canvas2d/blink.canvas_path.pas` | `modules/canvas/canvas2d/canvas_path.*`, `path_2d.*` and `platform/geometry/path_builder.cc`. BSD |
| `platform/image-encoders/blink.image_encoder.pas` | `platform/image-encoders/image_encoder.*`. BSD |
| `platform/fonts/blink.plain_text_painter.pas` | `platform/fonts/plain_text_painter.*` and `plain_text_node.*`. BSD |
| `platform/graphics/blink.path_hit_test.pas` | written for BLAISE. BSD |
| `platform/loader/blink.cookie_jar.pas` | new, over `src/net/cookies/`. BSD |
| `bindings/core/v8/serialization/blink.structured_clone_objects.pas` | `bindings/core/v8/serialization/v8_script_value_serializer.cc` and `v8_script_value_deserializer.cc`. BSD |
| `core/html/blink.html_meta_element.pas` | `core/html/html_meta_element.cc`. LGPL |
| `core/html/blink.html_image_element.pas` | `core/html/html_image_element.*`, `html_image_element.idl`, `html_source_element.*` and `core/loader/image_loader.*`. LGPL |
| `core/html/canvas/blink.canvas_font_cache.pas` | `core/html/canvas/canvas_font_cache.*` and `modules/canvas/canvas2d/canvas_rendering_context_2d.cc` (ResolveFont). BSD |
| `core/html/canvas/blink.canvas_rendering_context_host.pas` | `core/html/canvas/canvas_rendering_context_host.*` and `platform/graphics/canvas_resource_provider.*`. BSD |
| `core/html/canvas/blink.canvas_image_source.pas` | `core/html/canvas/canvas_image_source.*`, `modules/canvas/canvas2d/canvas_image_source_util.*` and GetSourceImageForCanvas of those that are one,. BSD |
| `core/html/canvas/blink.text_metrics.pas` | `core/html/canvas/text_metrics.*`. BSD |
| `core/html/canvas/blink.html_canvas_element.pas` | `core/html/canvas/html_canvas_element.*`, `modules/canvas/htmlcanvas/html_canvas_element_module.*` and their `.idl` files. BSD, Apple |
| `core/html/canvas/blink.image_data.pas` | `core/html/canvas/image_data.*` and `core/html/canvas/predefined_color_space.*`. BSD |
| `core/html/canvas/blink.canvas_rendering_context.pas` | `core/html/canvas/canvas_rendering_context_factory.h` and parts of `html_canvas_element.cc` and `offscreen_canvas.cc`. BSD |
| `core/xmlhttprequest/blink.xml_http_request.pas` | `core/xmlhttprequest/xml_http_request.cc`, `.h`, `.idl` and `xml_http_request_upload.h`. LGPL |
| `core/fetch/blink.fetch_request.pas` | `core/fetch/request.cc`, `fetch_request_data.cc` and `request.idl`. BSD |
| `core/streams/blink.miscellaneous_operations.pas` | `core/streams/miscellaneous_operations.*`, `queue_with_sizes.*`, `promise_handler.*` and the base classes of sources, sinks and transformers there. BSD |
| `core/streams/blink.readable_stream.pas` | `core/streams/readable_stream*.cc`, `readable_byte_stream_controller.cc` and `bindings/core/v8/async_iterable.cc`. BSD |
| `core/streams/blink.writable_stream.pas` | `core/streams/writable_stream*.cc`. BSD |
| `core/streams/blink.transform_stream.pas` | `core/streams/transform_stream*.cc`. BSD |
| `core/streams/blink.tee_engine.pas` | `core/streams/tee_engine.*` and `byte_stream_tee_engine.*`. BSD |
| `core/streams/blink.pipe_to_engine.pas` | `core/streams/pipe_to_engine.*` and `pipe_options.*`. BSD |
| `core/streams/blink.queuing_strategy_common.pas` | `core/streams/queuing_strategy_common.*`, `byte_length_queuing_strategy.*` and `count_queuing_strategy.*`. BSD |
| `core/streams/blink.generic_transform_stream.pas` | `.idl` files of core/streams, modules/encoding and modules/compression. BSD |
| `modules/encoding/blink.text_decoder_stream.pas` | `modules/encoding/text_decoder_stream.cc`, `text_encoder_stream.cc` and `core/streams/text_decoder_transformer.cc`. BSD |
| `modules/compression/blink.compression_stream.pas` | modules/compression. BSD |
| `core/fetch/blink.body_stream_buffer.pas` | `core/fetch/body_stream_buffer.*` and `readable_stream_bytes_consumer.*`. BSD |
| `core/fetch/blink.fetch_body.pas` | `core/fetch/body.cc`, `fetch_data_loader.cc` and `multipart_parser.cc`. BSD |
| `core/fetch/blink.fetch_headers.pas` | `core/fetch/headers.cc`, `fetch_header_list.cc` and `headers.idl`. BSD |
| `core/fetch/blink.fetch_response.pas` | `core/fetch/response.cc`, `fetch_response_data.cc`, `fetch_manager.cc`, `global_fetch.cc` and `response.idl`. BSD |
| `core/offscreencanvas/blink.offscreen_canvas.pas` | `core/offscreencanvas/offscreen_canvas.*`, `modules/canvas/offscreencanvas/offscreen_canvas_module.*` and their `.idl` files. BSD |
| `core/imagebitmap/blink.image_bitmap.pas` | `core/imagebitmap/image_bitmap.h`, `.cc` and `image_bitmap.idl`. BSD |
| `core/workers/blink.dedicated_worker.pas` | `core/workers/abstract_worker.*`, `dedicated_worker.*`, `shared_worker.*`. BSD, Apple |
| `core/workers/blink.worker_global_scope.pas` | `core/workers/worker_global_scope.*`, `dedicated_worker_global_scope.*`, `shared_worker_global_scope.*`. BSD, Apple |
| `core/html/track/blink.text_track.pas` | `core/html/track/text_track.*`, `text_track_cue.*`, `text_track_cue_list.*`, `text_track_list.*`, `cue_timeline.*` and `automatic_track_selection.*`. BSD, Apple |
| `core/html/track/vtt/blink.vtt_parser.pas` | `core/html/track/vtt/vtt_parser.*` and `buffered_line_reader.*`. BSD |
| `core/html/track/vtt/blink.vtt_cue.pas` | `core/html/track/vtt/vtt_cue.*`, `vtt_scanner.*`, `vtt_tokenizer.*`, `vtt_element.*` and the tree builder of `vtt_parser.cc`. BSD |
| `modules/storage/blink.dom_window_storage.pas` | modules/storage. BSD, Apple |
| `core/html/media/blink.html_media_element.pas` | `core/html/media/html_media_element.*`, `html_video_element.*`, `html_audio_element.*`, `media_error.h`, `media_fragment_uri_parser.*` and `core/html/time_ranges.*`. BSD, Apple |
| `core/html/track/blink.html_track_element.pas` | `core/html/html_track_element.*`, `core/html/track/loadable_text_track.*` and `core/loader/text_track_loader.*`. BSD |
| `core/intersection_observer/blink.intersection_observer.pas` | core/intersection_observer of Blink, Chromium 150.0.7871.323, and `core/html/media/lazy_load_media_observer.cc`. BSD |
| `core/dom/blink.observable.pas` | `core/dom/observable.cc`, `subscriber.cc` and the part of `core/dom/events/event_target.cc` for when(). BSD |
| `core/layout/blink.scroll_anchor.pas` | `layout/scroll_anchor.*` and parts of `frame/local_frame_view.cc` and `layout/layout_object.cc`. BSD, LGPL 2 |
| `core/resize_observer/blink.resize_observer.pas` | core/resize_observer. BSD |
| `core/timing/blink.performance.pas` | core/timing: `performance.*`, `performance_user_timing.*`, `performance_entry.*`, `performance_mark.*`, `performance_measure.*`, `performance_observer.*`, `performance_timing.*` and `performance_navigation_timing.*`. BSD |
| `core/page/blink.drag_controller.pas` | core/page/: `drag_controller.*`, `drag_state.*`, and what core/input/ has for it in `event_handler.cc` and `mouse_event_manager.cc`. BSD, Apple |
| `core/clipboard/blink.data_transfer.pas` | core/clipboard/: `data_transfer.*`, `data_transfer_item.*`, `data_transfer_item_list.*`, `data_object.*`, `data_object_item.*` and `clipboard_utilities.*`. BSD, Apple |
| `core/clipboard/blink.clipboard_commands.pas` | core/editing/commands/ `clipboard_commands.*`, `editor_command.*` and modules/clipboard/ `clipboard.*`, `clipboard_promise.*`. LGPL and BSD |
| `core/animation/blink.timing.pas` | core/animation/: `timing.*`, `timing_calculations.h`; platform/animation/: `timing_function.*`. BSD |
| `core/animation/blink.interpolation.pas` | core/animation/: `*_interpolation_type.*`, `list_interpolation_functions.*`, `interpolation*.*`; platform/transforms/ `transform_operations.*`. BSD |
| `core/animation/blink.animation.pas` | core/animation/: `animation.*`, `keyframe_effect.*`, `keyframe.*`, `effect_stack.*`, `document_animations.*`, `document_timeline.*`. BSD |
| `core/animation/blink.css_animations.pas` | core/animation/css/: `css_animations.*`, `css_animation_data.*`, `css_transition_data.*`, `css_timing_data.*`. BSD |
| `core/animation/blink.element_animation.pas` | core/animation/: `animatable.*`, `animation.*`, `animation_effect.*`, `keyframe_effect.*`, `effect_input.*`, `timing_input.*`, `css/css_animation.*`, `css/css_transition.*`. BSD |
| `core/scroll/blink.scroll_animator.pas` | core/scroll/: `scroll_animator.*`, `scroll_animator_base.*`, `programmatic_scroll_animator.*`, `scroll_animator_compositor_coordinator.*`, parts of `scrollable_area.cc`. BSD |
| `core/editing/blink.text_places.pas` | core/layout/inline/ `offset_mapping.*`, `inline_caret_position.*`, `fragment_item.*` and core/editing/ `local_caret_rect.*`, `visible_units.*`. LGPL and BSD |
| `core/editing/blink.page_editing.pas` | core/editing/commands/: `typing_command.*`, `insert_text_command.*`, `insert_line_break_command.*`, `insert_paragraph_separator_command.*`, `delete_selection_command.*`, `replace_selection_command.*`, `composite_edit_command.*`, and `editing_utilities.*`. LGPL and BSD, Apple |
| `core/editing/commands/blink.undo_stack.pas` | `core/editing/commands/undo_stack.*` and `undo_step.*`. BSD, Apple and Google |
| `core/editing/finder/blink.text_finder.pas` | `core/editing/finder/text_finder.cc` and `find_buffer.cc`. BSD, Google |
| `core/editing/blink.selection.pas` | core/editing/: `dom_selection.*`, `frame_selection.*`, `selection_controller.*`, `selection_modifier.*`, `visible_units_word.cc`. LGPL and BSD, Apple |
| `core/scroll/blink.scrollbar.pas` | core/scroll/ `scrollbar.*`, `scrollbar_theme_overlay_mobile.*` and core/paint/ `paint_layer_scrollable_area.*`. BSD, Apple |
| `core/frame/blink.web_frame_widget.pas` | core/frame/ `web_frame_widget_impl.*`. BSD |
| `core/html/forms/blink.control_mouse.pas` | core/html/forms/: `select_type.cc`, `slider_thumb_element.cc`, `spin_button_element.cc`, `text_control_inner_elements.cc`. LGPL, Apple |
| `core/html/forms/blink.date_time_edit.pas` | `core/html/forms/date_time_edit_element.*`, `date_time_field_element.*`, `date_time_numeric_field_element.*`, `date_time_symbolic_field_element.*` and `multiple_fields_temporal_input_type_view.*`. BSD, Google |
| `core/page/scrolling/blink.element_fragment_anchor.pas` | core/: `page/scrolling/element_fragment_anchor.*`, `dom/tree_scope.cc`, `loader/frame_loader.cc` and `display_lock/display_lock_utilities.cc`. LGPL |
| `core/url/blink.dom_origin.pas` | `core/url/dom_origin.*`, `platform/weborigin/security_origin.*` and `net/base/schemeful_site.cc`. BSD, Apple |
| `core/html/parser/blink.html_preload_scanner.pas` | `core/html/parser/html_preload_scanner.cc`. BSD, Apple, Google and others |
| `core/html/parser/blink.html_document_parser_fastpath.pas` | `core/html/parser/html_document_parser_fastpath.*`. BSD |
| `modules/encoding/blink.text_encoder.pas` | `modules/encoding/text_encoder.cc`, `text_decoder.cc`. BSD |
| `modules/crypto/blink.crypto.pas` | `modules/crypto/crypto.cc`, a part of `subtle_crypto.cc`. BSD |
| `core/loader/blink.session_history.pas` | `content/browser/renderer_host/navigation_controller_impl.*`, `navigation_entry_impl.*`, `frame_navigation_entry.*` and `core/loader/history_item.*`. BSD, Apple |
| `modules/websockets/blink.dom_websocket.pas` | `modules/websockets/dom_websocket.*`, `websocket_common.*`, `websocket_channel_impl.cc` in idea, and `websocket.idl`. BSD |
| `modules/eventsource/blink.event_source.pas` | `modules/eventsource/event_source.*`, `event_source.idl` and `event_source_parser.*`. BSD, Ericsson (`licences/ericsson.txt`) |
| `core/html/blink.html_plugin_element.pas` | `core/html/html_plugin_element.*`, `html_object_element.*` and `html_embed_element.*`. LGPL |

## V8

V8 is in Chromium's folder `v8`, under its own BSD licence: `licences/v8.txt`. The `.inc` files beside these units are parts of them, or lists that `tools/v8.py` makes from V8's own.

| File here, in `src/v8/src/` | From V8's `src/` |
| --- | --- |
| `ast/v8.ast.pas` | `ast/ast.*`, `variables.*`, `scopes.*` |
| `ast/v8.ast_function_literal_id_reindexer.pas` | `ast/ast-function-literal-id-reindexer.*` |
| `ast/v8.ast_traversal_visitor.pas` | `ast/ast-traversal-visitor.h` |
| `ast/v8.ast_value_factory.pas` | `ast/ast-value-factory.*` |
| `ast/v8.call_printer.pas` | CallPrinter in `ast/prettyprinter.*` |
| `ast/v8.modules.pas` | `ast/modules.*` and `parsing/import-attributes.*` |
| `ast/v8.prettyprinter.pas` | `ast/prettyprinter.*` and the printing part of `scopes.cc` |
| `builtins/v8.array_sort.pas` | `v8/third_party/v8/builtins/array-sort.tq`, which follows Python's `listobject.c`: `licences/python.txt` |
| `builtins/v8.builtins.pas` | `builtins/builtins.*` and `builtins-utils.h` |
| `builtins/v8.builtins_array.pas` | `builtins/builtins-array.cc`, `builtins-array-gen.cc` and `array-*.tq` |
| `builtins/v8.builtins_array_buffer.pas` | `builtins/builtins-arraybuffer.cc`, `arraybuffer.tq`, `data-view.tq`, `builtins-dataview.cc`, `builtins-sharedarraybuffer.cc` and `builtins-sharedarraybuffer-gen.cc`, and `execution/futex-emulation.cc` |
| `builtins/v8.builtins_async.pas` | `builtins/builtins-async-gen.cc`, `builtins-async-function-gen.cc`, `builtins-async-generator-gen.cc`, `builtins-async-iterator-gen.cc`, `array-from-async.tq` and `iterator.tq` |
| `builtins/v8.builtins_callsite.pas` | `builtins/builtins-callsite.cc` |
| `builtins/v8.builtins_collections.pas` | `builtins/builtins-collections-gen.cc`, `collections.tq`, `map-groupby.tq`, `set-*.tq`, `weak-ref.tq`, `finalization-registry.tq` and `builtins-weak-refs.cc` |
| `builtins/v8.builtins_console.pas` | `builtins/builtins-console.cc` and debug/ `interface-types.h` |
| `builtins/v8.builtins_date.pas` | `builtins/builtins-date.cc` and `builtins-date-gen.cc` |
| `builtins/v8.builtins_disposable_stack.pas` | `builtins/builtins-disposable-stack.cc`, `builtins-async-disposable-stack.cc`, `objects/js-disposable-stack*` and parts of `runtime/runtime-scopes.cc` |
| `builtins/v8.builtins_error.pas` | `builtins/builtins-error.cc` and `suppressed-error.tq` |
| `builtins/v8.builtins_function.pas` | `builtins/builtins-function.cc`, `function.tq` and `builtins-function-gen.cc` |
| `builtins/v8.builtins_intl.pas` | `builtins/builtins-intl.cc` and `init/bootstrapper.cc` |
| `builtins/v8.builtins_iterator.pas` | `builtins/iterator-helpers.tq`, `iterator-from.tq`, `iterator.tq` and `builtins-generator-gen.cc` |
| `builtins/v8.builtins_json.pas` | `json/json-parser.*`, `json-stringifier.*`, `objects/js-raw-json.cc` and `builtins/builtins-json.cc` |
| `builtins/v8.builtins_math.pas` | `builtins/math.tq`, `builtins-math-gen.cc` and `numbers/math-random.cc` |
| `builtins/v8.builtins_number.pas` | `builtins/builtins-number.cc`, `number.tq`, `boolean.tq`, `builtins-bigint.cc` and `builtins-global.cc` |
| `builtins/v8.builtins_object.pas` | `builtins/builtins-object.cc`, `builtins-object-gen.cc`, `object.tq`, `object-fromentries.tq` and `object-groupby.tq` |
| `builtins/v8.builtins_promise.pas` | `builtins/promise-constructor.tq`, `promise-then.tq`, `promise-all.tq`, `promise-all-element-closure.tq`, `promise-any.tq`, `promise-race.tq`, `promise-finally.tq`, `promise-try.tq`, `promise-withresolvers.tq` and `promise-misc.tq` |
| `builtins/v8.builtins_reflect.pas` | `builtins/builtins-reflect.cc`, `reflect.tq`, `proxy-constructor.tq`, `proxy-revocable.tq` and `proxy-revoke.tq` |
| `builtins/v8.builtins_regexp.pas` | `builtins/builtins-regexp.cc`, `builtins-regexp-gen.cc`, `regexp.tq`, `regexp-*.tq` and `runtime/runtime-regexp.cc` |
| `builtins/v8.builtins_string.pas` | `builtins/builtins-string.cc`, `builtins-string.tq`, `string-*.tq` and `builtins-intl.cc` |
| `builtins/v8.builtins_symbol.pas` | `builtins/builtins-symbol.cc` and `symbol.tq` |
| `builtins/v8.builtins_temporal.pas` | `objects/js-temporal-objects.cc`, `builtins/builtins-temporal.cc` and InitializeTemporal of `init/bootstrapper.cc` |
| `builtins/v8.builtins_typed_array.pas` | `builtins/typed-array*.tq`, `builtins-typed-array.cc` and `builtins-typed-array-gen.cc`, and `objects/elements.cc` |
| `builtins/v8.builtins_uri.pas` | `strings/uri.cc` and `builtins/builtins-global.cc` |
| `builtins/v8.iterator.pas` | `builtins/iterator.tq`, `builtins-iterator-gen.cc` and `builtins-array-gen.cc` (%ArrayIteratorPrototype%.next) |
| `codegen/v8.compilation_cache.pas` | `codegen/compilation-cache.*`, the part for scripts |
| `codegen/v8.compiler.pas` | `codegen/compiler.*`, and parts of `objects/shared-function-info.*`, `ast/ast.cc`, `objects/literal-objects.*` and `interpreter/interpreter.cc` |
| `common/v8.globals.pas` | `common/globals.h`, `objects/function-kind.h`, `function-syntax-kind.h`, `include/v8-callbacks.h` |
| `common/v8.message_template.pas` | `common/message-template.h` |
| `date/v8.date.pas` | `date/date.cc` and `date.h`, and ICUTimezoneCache of `objects/intl-objects.cc` |
| `date/v8.dateparser.pas` | `date/dateparser.cc`, `dateparser.h` and `dateparser-inl.h` |
| `execution/v8.execution.pas` | `execution/execution.*` |
| `execution/v8.frames.pas` | `execution/frames.*`, `frame-constants.h` and parts of `isolate.cc` |
| `execution/v8.isolate.pas` | `execution/isolate.*`, `stack-guard.*` and `api/api-inl.h` |
| `execution/v8.messages.pas` | `execution/messages.*`, `objects/call-site-info.*`, and parts of `objects/objects.cc` and `objects/script.*` |
| `heap/v8.heap.pas` | `heap/heap.*`, `mark-compact.*`, `sweeper.*`, `conservative-stack-visitor.*` and `paged-spaces.*` |
| `heap/v8.roots.pas` | `roots/roots.*`, `heap/factory.*`, `factory-base.*` and `setup-heap-internal.cc` |
| `ic/v8.ic.pas` | `ic/*` |
| `baseline/v8.baseline_compiler.pas` | `baseline/baseline-compiler.*`, `baseline-batch-compiler.*`, `bytecode-offset-iterator.*`, `execution/tiering-manager.*`, `builtins/<processor>/builtins-<processor>.cc` |
| `codegen/v8.macro_assembler.pas`, `codegen/x64/v8.macro_assembler_x64.inc`, `codegen/arm64/v8.macro_assembler_arm64.inc` | `codegen/assembler.*`, `macro-assembler.*`, `label.h`, `codegen/x64/*`, `codegen/arm64/*`, `baseline/baseline-assembler.h` |
| `init/v8.bootstrapper.pas` | `init/bootstrapper.cc` |
| `init/v8.install.pas` | `init/bootstrapper.cc` |
| `interpreter/v8.bytecode_array_builder.pas` | `interpreter/bytecode-array-builder.*` and `bytecode-jump-table.h` |
| `interpreter/v8.bytecode_array_writer.pas` | `interpreter/bytecode-array-writer.*`, `constant-array-builder.*`, `handler-table-builder.*`, `bytecode-source-info.*`, `bytecode-node.*`, `bytecode-label.*` and `codegen/source-position-table.*` |
| `interpreter/v8.bytecode_generator.pas` | `interpreter/bytecode-generator.*` and `control-flow-builders.*` |
| `interpreter/v8.bytecode_register_optimizer.pas` | `interpreter/bytecode-register-optimizer.*` and `bytecode-register-allocator.h` |
| `interpreter/v8.bytecodes.pas` | `interpreter/bytecodes.*`, `bytecode-operands.*`, `bytecode-register.*` and `bytecode-flags-and-tokens.*` |
| `interpreter/v8.interpreter.pas` | `interpreter/interpreter.*`, `interpreter-generator.cc`, `interpreter-assembler.*`, `builtins/<processor>/builtins-<processor>.cc` (calls), `execution/execution.cc` and `builtins/proxy-apply.tq` and `proxy-construct.tq` |
| `numbers/v8.conversions.pas` | `numbers/conversions.*` |
| `numbers/v8.dtoa.pas` | `numbers/conversions.cc`, `base/numbers/bignum-dtoa.cc` and `fixed-dtoa.cc` |
| `numbers/v8.ieee754.pas` | `numbers/ieee754.*` and `base/ieee754.*` |
| `objects/v8.bigint.pas` | `objects/bigint.*` and `bigint/*` |
| `objects/v8.call_site_info.pas` | `objects/call-site-info.*`, and ErrorUtils in `execution/messages.cc` |
| `objects/v8.contexts.pas` | `objects/contexts.*` |
| `objects/v8.dictionary.pas` | `objects/dictionary.*`, `hash-table.*` and `property-details.h` |
| `objects/v8.elements_kind.pas` | `objects/elements-kind.*` |
| `objects/v8.feedback_vector.pas` | the kinds of slots of `objects/feedback-vector.*` |
| `objects/v8.js_array_buffer.pas` | `objects/js-array-buffer.*`, `backing-store.*` and the typed parts of `elements.cc` |
| `objects/v8.js_collator.pas` | `objects/js-collator.*` and StringLocaleCompare of `objects/intl-objects.cc` |
| `objects/v8.intl_objects.pas` | `objects/intl-objects.*` |
| `objects/v8.js_locale.pas` | `objects/js-locale.*` |
| `objects/v8.js_modules.pas` | `objects/module.*` |
| `objects/v8.js_date_time_format.pas` | `objects/js-date-time-format.*` |
| `objects/v8.js_display_names.pas` | `objects/js-display-names.*` |
| `objects/v8.js_duration_format.pas` | `objects/js-duration-format.*` |
| `objects/v8.js_list_format.pas` | `objects/js-list-format.*`, and StringListFromIterable of `builtins/iterator.tq` |
| `objects/v8.js_number_format.pas` | `objects/js-number-format.*` and `js-plural-rules.*` |
| `objects/v8.js_objects.pas` | `objects/js-objects.*`, `objects.*`, `lookup.*`, `elements.*`, `keys.*`, `js-proxy.h`, `js-array.*`, `js-function.*`, `property-descriptor.*`, `arguments.*` and `accessors.*` |
| `objects/v8.js_relative_time_format.pas` | `objects/js-relative-time-format.*` |
| `objects/v8.js_segmenter.pas` | `objects/js-segmenter.*`, `js-segments.*`, `js-segment-iterator.*` and `js-break-iterator.*` |
| `objects/v8.map.pas` | `objects/map.*`, `descriptor-array.*`, `transitions.*`, `lookup-cache.*` and `map-updater.*` |
| `objects/v8.object_.pas` | `objects/objects.*`, `builtins/conversion.tq`, `numbers/conversions.*` and `strings/string-case.*` |
| `objects/v8.objects.pas` | `objects/*.h`, `instance-type.h`, `smi.h`, `tagged.h`, `map.h`, `js-objects.h`, `contexts.h` and others |
| `objects/v8.option_utils.pas` | `objects/option-utils.h` and `.cc` |
| `objects/v8.ordered_hash_table.pas` | `objects/ordered-hash-table.*`, `js-collection.*` and `hash-table.*` |
| `objects/v8.promise.pas` | `builtins/promise-abstract-operations.tq`, `promise-resolve.tq`, `promise-reaction-job.tq`, `promise-jobs.tq` and `execution/microtask-queue.cc` |
| `objects/v8.scope_info.pas` | `objects/scope-info.*`, and module-request parts of `source-text-module.*` |
| `objects/v8.source_text_module.pas` | `objects/module.cc`, `source-text-module.cc`, `synthetic-module.cc`, `runtime/runtime-module.cc` and parts of `execution/isolate.cc` |
| `objects/v8.string_.pas` | `objects/string.*`, `string-table.*`, `string-comparator.*` and `strings/string-builder.*`, `string-search.h` |
| `parsing/v8.func_name_inferrer.pas` | `parsing/func-name-inferrer.*` |
| `parsing/v8.parser.pas` | `parsing/parser-base.h`, `parser.*`, `expression-scope.h` and `parse-info.*` |
| `parsing/v8.pending_compilation_error_handler.pas` | `parsing/pending-compilation-error-handler.*` |
| `parsing/v8.rewriter.pas` | `parsing/rewriter.*` |
| `parsing/v8.scanner.pas` | `parsing/scanner.h`, `scanner-inl.h`, `scanner.cc`, `literal-buffer.*` and `scanner-character-streams.*` |
| `parsing/v8.token.pas` | `parsing/token.h` and `keywords-gen.h` |
| `regexp/v8.regexp.pas` | `regexp/regexp.cc`, `regexp-utils.cc` and `objects/js-regexp.cc` |
| `regexp/v8.regexp_ast.pas` | `regexp/regexp-ast.h`, `regexp-ast.cc`, `special-case.h` and the part of `regexp-compiler-tonode.cc` about CharacterRange |
| `regexp/v8.regexp_bytecodes.pas` | written for BLAISE, in place of `regexp/regexp-bytecodes.h` |
| `regexp/v8.regexp_compiler.pas` | written for BLAISE, in place of `regexp/regexp-compiler.cc` and `regexp-compiler-tonode.cc` |
| `regexp/v8.regexp_error.pas` | `regexp/regexp-error.h` |
| `regexp/v8.regexp_flags.pas` | `regexp/regexp-flags.h` |
| `regexp/v8.regexp_interpreter.pas` | written for BLAISE, in place of `regexp/regexp-interpreter.cc` |
| `regexp/v8.regexp_parser.pas` | `regexp/regexp-parser.cc` |
| `runtime/v8.runtime.pas` | `runtime/runtime.h` and `runtime.cc` |
| `runtime/v8.runtime_functions.pas` | `runtime/runtime.cc`, `runtime-internal.cc`, `runtime-object.cc`, `runtime-compiler.cc` (eval) and `runtime-generator.cc` |
| `runtime/v8.runtime_literals.pas` | `runtime/runtime-literals.cc`, `runtime-classes.cc` and `objects/literal-objects.cc`, `template-objects.cc` |
| `runtime/v8.runtime_object.pas` | `runtime/runtime-object.cc`, `runtime-operators.cc`, `runtime-forin.cc` and parts of `codegen/code-stub-assembler.cc` |
| `runtime/v8.runtime_scopes.pas` | `runtime/runtime-scopes.cc` and `objects/contexts.cc` (Context::Lookup) |
| `runtime/v8.runtime_test.pas` | `runtime/runtime-test.cc`, `runtime-futex.cc` and `runtime-typedarray.cc` |
| `strings/v8.char_predicates.pas` | `strings/char-predicates.*` |
| `utils/v8.sha_256.pas` | `utils/sha-256.*` |
| `zone/v8.zone.pas` | `zone/zone.*`, `zone-list.*` |

`tests/scanner_unittest.pas`, `tests/parsing_unittest.pas`, `tests/v8_numbers_unittest.pas`, `tests/bytecodes_unittest.pas`, `tests/bytecode_array_writer_unittest.pas`, `tests/bytecode_register_optimizer_unittest.pas`, `tests/constant_array_builder_unittest.pas` and `tests/parsing_data.inc`, which `tools/parsing_tests.py` makes, are from V8's tests in `test/unittests/` and `test/mjsunit/`, named at the top of each.

## BoringSSL

BoringSSL is Chromium's library for everything that is secret, in `third_party/boringssl`, at the commit that `versions.sh` names. All of it that is here is under the Apache License 2.0: `licences/apache-2.0.txt`. It contains work of the OpenSSL Project, of Oracle and of others, whom the head of each file names. The files are in `src/third_party/boringssl/`.

| File here | From BoringSSL |
| --- | --- |
| `boringssl.internal.pas` | parts of `crypto/internal.h`, `crypto/mem.cc` |
| `boringssl.digest.pas` | `crypto/fipsmodule/sha/sha1.cc.inc`, `sha256.cc.inc`, `sha512.cc.inc`, `crypto/fipsmodule/digest/` |
| `boringssl.hmac.pas` | `crypto/fipsmodule/hmac/hmac.cc.inc`, `hkdf/hkdf.cc.inc`, `tls/kdf.cc.inc` |
| `boringssl.aes.pas` | `crypto/fipsmodule/aes/aes_nohw.cc.inc`, `gcm_nohw.cc.inc`, `gcm.cc.inc` |
| `boringssl.chacha.pas` | `crypto/chacha/chacha.cc`, `crypto/poly1305/poly1305.cc` |
| `boringssl.aead.pas` | parts of `crypto/fipsmodule/cipher/aead.cc.inc`, `e_aes.cc.inc`, `crypto/cipher/e_chacha20poly1305.cc` |
| `boringssl.curve25519.pas` | X25519 of `crypto/curve25519/curve25519.cc` |
| `boringssl.mlkem.pas` | `crypto/fipsmodule/mlkem/mlkem.cc.inc`, `crypto/fipsmodule/keccak/keccak.cc.inc` |
| `boringssl.bn.pas` | parts of `crypto/fipsmodule/bn/` |
| `boringssl.bytestring.pas` | `crypto/bytestring/cbs.cc`, `cbb.cc` |
| `boringssl.rsa.pas` | parts of `crypto/fipsmodule/rsa/` |
| `boringssl.ec.pas` | parts of `crypto/fipsmodule/ec/`, `crypto/fipsmodule/ecdsa/ecdsa.cc.inc`, `crypto/ecdsa/ecdsa_asn1.cc` |
| `boringssl.evp.pas` | parts of `crypto/evp/evp_asn1.cc`, `p_rsa_asn1.cc`, `p_ec_asn1.cc`, `p_rsa.cc.inc`, `pki/signature_algorithm.cc`, `verify_signed_data.cc` |
| `boringssl.ssl.pas` | the client's part of `ssl/`: `handshake_client.cc`, `tls13_client.cc`, `tls13_both.cc`, `tls13_enc.cc`, `t1_enc.cc`, `extensions.cc`, `tls_record.cc`, `s3_both.cc`, `s3_pkt.cc`, `ssl_aead_ctx.cc`, `ssl_key_share.cc`, `ssl_transcript.cc`, `ssl_privkey.cc`, `ssl_cert.cc` |
| `boringssl.pki.errors.pas` | `pki/cert_errors.cc`, `cert_error_params.cc`, `common_cert_errors.cc` |
| `boringssl.pki.der.pas` | `pki/parse_values.cc`, `ip_util.cc`, and parts of `parse_certificate.h`, `certificate_policies.h`, `extended_key_usage.h` |
| `boringssl.pki.names.pas` | `pki/parse_name.cc`, `verify_name_match.cc`, `general_names.cc`, `name_constraints.cc` |
| `boringssl.pki.certificate.pas` | `pki/parse_certificate.cc`, `certificate_policies.cc`, `extended_key_usage.cc` |
| `boringssl.pki.verify.pas` | `pki/verify_certificate_chain.cc`, `path_builder.cc`, `simple_path_builder_delegate.cc`, `trust_store.cc`, `trust_store_in_memory.cc` |
| `tests/bogo_shim.pas` | the client's part of `ssl/test/bssl_shim.cc`, `test_config.cc` |
| `tests/file_test.pas`, `tests/boringssl_unittest.pas` | `crypto/test/file_test.*`, and the tests beside the files above |
| `tests/crypto_data.inc` | test vectors of BoringSSL and of Wycheproof (Google, Apache License 2.0), made by `tools/crypto_tests.py` |

`tests/boringssl_pki_unittest.pas` and `tests/cert_data.inc` are tests and certificates from BoringSSL's `pki/`, made by `tools/cert_tests.py`. Among them is the Public Key Interoperability Test Suite of the National Institute of Standards and Technology of the United States, which is in the public domain.

## Chromium's network

These come from `net/` of Chromium and are under its own licence, a BSD one: see `LICENSE`.

| File here | From Chromium |
| --- | --- |
| `src/net/base/net.net_errors.pas`, `net.net_error_list.inc` | `net/base/net_errors.cc`, `net_error_list.h` |
| `src/net/base/net.mime_util.pas` | `net/base/mime_util.cc` |
| `src/net/base/net.filename_util.pas` | `net/base/filename_util.cc` |
| `src/net/base/net.directory_listing.pas` | `net/base/directory_listing.cc`, `dir_header.html` |
| `src/content/browser/loader/content.file_url_loader_factory.pas` | `content/browser/loader/file_url_loader_factory.cc`, `net/base/mime_sniffer.cc` |
| `src/content/browser/content.child_process_security_policy.pas` | `content/browser/child_process_security_policy_impl.*`, `site_info.*`, `renderer_host/ancestor_throttle.cc` |
| `src/content/browser/content.frame_tree.pas` | in place of `content/browser/renderer_host/frame_tree.*`, `frame_tree_node.*` and `render_frame_proxy_host.*` |
| `src/content/browser/content.page_compositor.pas` | in place of `components/viz/service/display/surface_aggregator.*` |
| `src/content/browser/content.page_host.pas` | in place of `content/browser/renderer_host/render_process_host_impl.*`, `render_frame_host_impl.*` and `loader/navigation_url_loader_impl.*` |
| `src/content/browser/content.web_contents.pas` | in place of `content/browser/web_contents/web_contents_impl.*`, `renderer_host/navigation_controller_impl.*` and `render_frame_host_manager.*` |
| `src/content/common/content.page_messages.pas` | in place of the interfaces in `content/common/*.mojom` |
| `src/content/renderer/content.page_process.pas` | in place of `content/renderer/renderer_main.cc`, `render_thread_impl.*` and `render_frame_impl.*` |
| `src/services/network/orb/network.orb.pas` | `services/network/orb/orb_impl.*`, `orb_mimetypes.*`, `orb_sniffers.*`, `net/base/mime_sniffer.cc` |
| `src/net/base/net.ip_address.pas` | `net/base/ip_address.h`, `.cc` |
| `src/net/base/net.url_util.pas` | parts of `net/base/url_util.h`, `.cc` |
| `src/net/base/net.registry_controlled_domain.pas` | `net/base/registry_controlled_domains/registry_controlled_domain.cc` |
| `src/net/cert/net.x509_certificate.pas` | parts of `net/cert/x509_certificate.cc`, and BoringSSL's `pki/pem.cc` |
| `src/net/cert/net.trust_store_chrome.pas`, `net.chrome_root_store.inc` | `net/cert/internal/trust_store_chrome.cc`, `net/data/ssl/chrome_root_store/` |
| `src/net/cert/net.cert_verify_proc.pas` | parts of `net/cert/cert_verify_proc.cc`, `cert_verify_proc_builtin.cc`, `cert_status_flags.cc` |
| `src/net/http/net.http_util.pas` | `net/http/http_util.*`, and a part of `net/base/mime_util.cc` |
| `src/net/http/net.http_response_headers.pas` | `net/http/http_response_headers.*` |
| `src/net/http/net.http_chunked_decoder.pas` | `net/http/http_chunked_decoder.*`, partly Netscape's: see below |
| `src/net/http/net.http_stream.pas` | `net/http/http_stream.h`, `http_stream_parser.cc` |
| `src/net/http/net.http_network_session.pas` | `net/http/http_network_session.cc`, `http_network_transaction.cc`, `http_stream_factory.cc`, `http_proxy_connect_job.cc`, `net/socket/client_socket_pool.cc`, `transport_client_socket_pool.cc`, `transport_connect_job.cc`, `ssl_connect_job.cc`, `net/spdy/spdy_session_pool.cc` |
| `src/net/http/net.http_cache.pas` | `net/http/http_cache.cc`, `http_cache_transaction.cc`, a part of `http_vary_data.cc` |
| `src/net/http/net.transport_security_state.pas` | a part of `net/http/transport_security_state.cc`, `http_security_headers.cc` |
| `src/net/websockets/net.websocket_frame.pas` | `net/websockets/websocket_frame.*`, `websocket_frame_parser.*`, `websocket_errors.*`, and the reading of close frames in `websocket_channel.cc` |
| `src/net/websockets/net.websocket_extension.pas` | `net/websockets/websocket_extension.*`, `websocket_extension_parser.*`, `websocket_deflate_parameters.*` |
| `src/net/websockets/net.websocket_deflate_stream.pas` | `net/websockets/websocket_deflate_stream.*`, `websocket_deflater.*`, `websocket_inflater.*` |
| `src/net/websockets/net.websocket_channel.pas` | `net/websockets/websocket_channel.*`, `websocket_basic_handshake_stream.cc`, `websocket_handshake_challenge.cc`, `websocket_stream.cc` |
| `src/net/filter/net.filter_source_stream.pas` | `net/filter/filter_source_stream.cc`, `gzip_source_stream.cc`, `brotli_source_stream.cc`, `zstd_source_stream.cc` |
| `src/net/url_request/net.url_request_http_job.pas` | parts of `net/url_request/url_request_http_job.cc`, `url_request_context.h` |
| `src/services/network/network.url_loader.pas` | in place of `services/network/url_loader.cc` |
| `src/net/socket/net.stream_socket.pas` | `net/socket/stream_socket.h`, `tcp_client_socket.cc`, `ssl_client_socket_impl.cc`, `net/http/http_proxy_client_socket.cc`, `net/ssl/openssl_ssl_util.cc` |
| `src/net/dns/net.host_resolver.pas` | `net/dns/`: `host_resolver.cc`, `host_resolver_manager.cc`, `dns_transaction.cc`, `dns_query.cc`, `dns_response.cc`, `dns_hosts.cc`, `dns_config_service_posix.cc` |
| `src/net/proxy_resolution/net.proxy_config.pas` | `net/proxy_resolution/proxy_host_matching_rules.cc`, a part of `proxy_config_service_linux.cc`, `net/base/scheme_host_port_matcher_rule.cc` |
| `src/net/spdy/net.spdy_session.pas` | `net/spdy/spdy_session.cc`, `spdy_stream.cc`, `spdy_http_stream.cc`, `spdy_http_utils.cc` |
| `src/net/spdy/net.hpack.pas`, `net.hpack_tables.inc` | `http2/hpack/` of QUICHE, https://github.com/google/quiche, at the commit that `versions.sh` names, under the same licence |
| `src/net/cookies/net.cookie_monster.pas` | `net/cookies/cookie_monster.cc`, `canonical_cookie.cc`, `cookie_base.cc`, `cookie_util.cc`, partly Netscape's: see below |
| `src/net/cookies/net.parsed_cookie.pas` | `net/cookies/parsed_cookie.cc`, `cookie_constants.cc`, partly Netscape's: see below |
| `tests/net_unittest.pas`, `net_http_unittest.pas`, `net_dns_unittest.pas`, `net_spdy_unittest.pas`, `net_cookies_unittest.pas`, `net_session_unittest.pas`, `net_data.inc`, `hpack_data.inc` | the tests beside these files; `tools/net_tests.py` makes the last two |

Parts of the cookies and of the chunked decoder come from Mozilla: copyright 2001 to 2003 Netscape Communications Corporation, by Darin Fisher and others, under the MPL 1.1, the GPL 2 or the LGPL 2.1. Chromium takes the last, and so does BLAISE: `licences/lgpl-2.1.txt`.

`src/net/base/net.effective_tld_names.inc` is made by `tools/net.py` from the Public Suffix List, https://publicsuffix.org, which is under the Mozilla Public License 2.0: `licences/mpl-2.0.txt`. The list itself is at the address and version that Chromium 150.0.7871.323 has in `net/base/registry_controlled_domains/effective_tld_names.dat`.

## Chromium's browser

These are under Chromium's own licence, in `LICENSE`. They follow what the original does more than how it is written, since there it is spread over many processes and the windows of each system.

| File here | In place of, in Chromium |
| --- | --- |
| `src/ui/platform_window/ui.platform_window.pas` | `ui/platform_window/platform_window.h`, `platform_window_delegate.h` |
| `src/ui/events/keycodes/ui.keycode_converter.pas` | `ui/events/keycodes/dom/keycode_converter.cc`, `keysym_to_unicode.cc`, `keyboard_code_conversion_xkb.cc` |
| `src/ui/events/keycodes/ui.key_tables.inc` | made by `tools/keys.py` from `ui/events/keycodes/dom/dom_code_data.inc`, `dom_key_data.inc`, `keysym_to_unicode.cc` and `keyboard_code_conversion_xkb.cc` |
| `src/chrome/browser/ui/chrome.browser.pas` | `chrome/browser/ui/browser.*`, `tabs/tab_strip_model.*`, `views/frame/browser_view.*` |
| `src/chrome/browser/ui/chrome.toolbar.pas` | `chrome/browser/ui/views/tabs/tab_strip.*`, `toolbar/toolbar_view.*`, `location_bar/location_bar_view.*` |
| `src/chrome/browser/ui/chrome.popup.pas` | `third_party/blink/renderer/core/page/web_page_popup_impl.*`, `core/html/forms/internal_popup_menu.*`, `chrome/browser/ui/views/status_bubble_views.*` |
| `src/chrome/browser/ui/chrome.popup_contents.pas` | `components/renderer_context_menu/`, `chrome/browser/file_select_helper.*` |
| `src/chrome/browser/download/chrome.downloads.pas` | `chrome/browser/download/download_target_determiner.*`, `net/base/filename_util.*` |
| `src/platform/windows/blaise.window.pas` | `ui/views/win/hwnd_message_handler.cc`, `ui/events/keycodes/platform_key_map_win.cc` |
| `src/platform/macos/blaise.window.pas` | `components/remote_cocoa/app_shim/bridged_content_view.mm`, `ui/events/keycodes/keyboard_code_conversion_mac.mm` |
| `src/components/omnibox/browser/components.autocomplete_input.pas` | `components/omnibox/browser/autocomplete_input.*`, `components/url_formatter/url_fixer.*` |
| `src/components/error_page/common/components.localized_error.pas` | `components/error_page/common/localized_error.*` and the texts in `components/error_page_strings.grdp` |

## The rest

This software is based in part on the work of the Independent JPEG Group.

`tests/expected/` holds what Chromium makes of our own test pages. The pictures in `tests/pages/pictures.html` are from Willem van Schaik's PngSuite: "Permission to use, copy, modify and distribute these images for any purpose and without fee is hereby granted. (c) Willem van Schaik, 1996, 2011". Chromium itself and the font Ahem are fetched for the comparison and are not part of BLAISE.

`tools/fpc.patch` changes some lines of Free Pascal's compiler, and is under its licence, the GNU GPL 2 or later. The compiler makes BLAISE but is not part of it.

BLAISE is not made, endorsed or supported by the Chromium project or Google.
