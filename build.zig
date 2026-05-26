const std = @import("std");

const VERSION = "20260516";

const DepInfo = struct {
    name: []const u8,
    deps: []const []const u8,
};

const DokanInfo = struct {
    root: []const u8,
    include_dir: []const u8,
    lib_dir: []const u8,
    library_name: []const u8,
};

const DokanCandidate = struct {
    root: []const u8,
    library_name: []const u8,
};

const dependency_libs = [_]DepInfo{
    .{ .name = "libcerror", .deps = &[_][]const u8{} },
    .{ .name = "libcthreads", .deps = &[_][]const u8{"libcerror"} },
    .{ .name = "libcdata", .deps = &[_][]const u8{"libcerror"} },
    .{ .name = "libcdatetime", .deps = &[_][]const u8{"libcerror"} },
    .{ .name = "libclocale", .deps = &[_][]const u8{"libcerror"} },
    .{ .name = "libcnotify", .deps = &[_][]const u8{"libcerror"} },
    .{ .name = "libcsplit", .deps = &[_][]const u8{ "libcerror", "libcnotify" } },
    .{ .name = "libuna", .deps = &[_][]const u8{"libcerror"} },
    .{ .name = "libcpath", .deps = &[_][]const u8{ "libcerror", "libclocale", "libcnotify", "libuna" } },
    .{ .name = "libcfile", .deps = &[_][]const u8{ "libcerror", "libclocale", "libcnotify", "libuna", "libcpath" } },
    .{ .name = "libfcache", .deps = &[_][]const u8{ "libcerror", "libcthreads" } },
    .{ .name = "libfdatetime", .deps = &[_][]const u8{ "libcerror", "libcthreads" } },
    .{ .name = "libfguid", .deps = &[_][]const u8{"libcerror"} },
    .{ .name = "libhmac", .deps = &[_][]const u8{"libcerror"} },
    .{ .name = "libcaes", .deps = &[_][]const u8{"libcerror"} },
    .{ .name = "libbfio", .deps = &[_][]const u8{ "libcerror", "libcthreads", "libcdata", "libclocale", "libcnotify", "libuna", "libcfile", "libcpath" } },
    .{ .name = "libfdata", .deps = &[_][]const u8{ "libcerror", "libcthreads", "libcdata", "libclocale", "libcnotify", "libuna", "libcfile", "libcpath", "libfcache" } },
    .{ .name = "libfvalue", .deps = &[_][]const u8{ "libcerror", "libcthreads", "libcdata", "libclocale", "libcnotify", "libuna", "libfdatetime", "libfguid" } },
    .{ .name = "libodraw", .deps = &[_][]const u8{ "libcerror", "libcdata", "libcdatetime", "libclocale", "libcnotify", "libcsplit", "libuna", "libcfile", "libcpath", "libbfio", "libfguid" } },
    .{ .name = "libsmdev", .deps = &[_][]const u8{ "libcerror", "libcdata", "libcdatetime", "libclocale", "libcnotify", "libcsplit", "libuna", "libcfile", "libcpath", "libbfio" } },
    .{ .name = "libsmraw", .deps = &[_][]const u8{ "libcerror", "libcdata", "libcdatetime", "libclocale", "libcnotify", "libcsplit", "libuna", "libcfile", "libcpath", "libbfio", "libfguid" } },
};

fn upper(alloc: std.mem.Allocator, s: []const u8) []const u8 {
    var result = std.ArrayList(u8).empty;
    for (s) |c| {
        result.append(alloc, std.ascii.toUpper(c)) catch @panic("OOM");
    }
    return result.toOwnedSlice(alloc) catch @panic("OOM");
}

fn scriptPath(b: *std.Build, script_name: []const u8) []const u8 {
    return b.path(script_name).getPath2(b, null);
}

fn addPowerShellScript(
    b: *std.Build,
    powershell: []const u8,
    script_name: []const u8,
    script_args: []const []const u8,
) *std.Build.Step.Run {
    const argv = b.allocator.alloc([]const u8, 6 + script_args.len) catch @panic("OOM");
    argv[0] = powershell;
    argv[1] = "-NoProfile";
    argv[2] = "-ExecutionPolicy";
    argv[3] = "Bypass";
    argv[4] = "-File";
    argv[5] = scriptPath(b, script_name);
    for (script_args, 0..) |arg, index| {
        argv[6 + index] = arg;
    }
    const run = b.addSystemCommand(argv);
    run.has_side_effects = true;
    return run;
}

fn addSyncSteps(b: *std.Build) void {
    const sync_all_step = b.step("sync", "Synchronize all source dependencies used by the Zig build");
    const sync_libs_step = b.step("sync-libs", "Synchronize local libyal libraries");
    const sync_external_step = b.step("sync-external", "Synchronize external zlib, bzip2, and win_flex_bison dependencies");
    const sync_tools_step = b.step("sync-tools", "Synchronize code-generation tools needed by synced libraries");
    const sync_winflexbison_step = b.step("sync-winflexbison", "Synchronize win_flex_bison into external/win_flex_bison");
    const sync_testdata_step = b.step("sync-testdata", "Synchronize public test data");

    const powershell = b.findProgram(&.{ "powershell.exe", "pwsh.exe" }, &.{}) catch {
        const fail = b.addFail("PowerShell not found; dependency synchronization requires powershell.exe or pwsh.exe");
        sync_all_step.dependOn(&fail.step);
        sync_libs_step.dependOn(&fail.step);
        sync_external_step.dependOn(&fail.step);
        sync_tools_step.dependOn(&fail.step);
        sync_winflexbison_step.dependOn(&fail.step);
        sync_testdata_step.dependOn(&fail.step);
        b.step("sync-zlib", "Synchronize zlib into external/zlib").dependOn(&fail.step);
        b.step("sync-bzip2", "Synchronize bzip2 into external/bzip2").dependOn(&fail.step);
        b.step("fetch-deps", "Alias for sync-libs").dependOn(sync_libs_step);
        b.step("fetch-external", "Alias for sync-external").dependOn(sync_external_step);
        return;
    };

    const sync_winflexbison = addPowerShellScript(b, powershell, "syncwinflexbison.ps1", &.{
        "-DestinationPath",
        "external\\win_flex_bison",
    });
    sync_winflexbison_step.dependOn(&sync_winflexbison.step);
    sync_tools_step.dependOn(&sync_winflexbison.step);

    const sync_zlib_step = b.step("sync-zlib", "Synchronize zlib into external/zlib");
    const sync_zlib = addPowerShellScript(b, powershell, "synczlib.ps1", &.{
        "-DestinationPath",
        "external\\zlib",
    });
    sync_zlib_step.dependOn(&sync_zlib.step);

    const sync_bzip2_step = b.step("sync-bzip2", "Synchronize bzip2 into external/bzip2");
    const sync_bzip2 = addPowerShellScript(b, powershell, "syncbzip2.ps1", &.{
        "-DestinationPath",
        "external\\bzip2",
    });
    sync_bzip2_step.dependOn(&sync_bzip2.step);

    sync_external_step.dependOn(&sync_winflexbison.step);
    sync_external_step.dependOn(&sync_zlib.step);
    sync_external_step.dependOn(&sync_bzip2.step);

    const use_head = b.option(bool, "sync-use-head", "Synchronize libyal libraries from HEAD instead of latest tags") orelse true;
    var sync_lib_args = std.ArrayList([]const u8).empty;
    if (use_head) sync_lib_args.append(b.allocator, "-UseHead") catch @panic("OOM");
    sync_lib_args.appendSlice(b.allocator, &.{
        "-WinFlexBisonPath",
        "external\\win_flex_bison",
    }) catch @panic("OOM");
    const sync_libs = addPowerShellScript(b, powershell, "synclibs.ps1", sync_lib_args.items);
    sync_libs.step.dependOn(&sync_winflexbison.step);
    sync_libs_step.dependOn(&sync_libs.step);

    const sync_testdata = addPowerShellScript(b, powershell, "synctestdata.ps1", &.{});
    sync_testdata_step.dependOn(&sync_testdata.step);

    sync_all_step.dependOn(sync_tools_step);
    sync_all_step.dependOn(sync_external_step);
    sync_all_step.dependOn(sync_libs_step);
    sync_all_step.dependOn(sync_testdata_step);

    const fetch_deps_step = b.step("fetch-deps", "Alias for sync-libs");
    fetch_deps_step.dependOn(sync_libs_step);

    const fetch_external_step = b.step("fetch-external", "Alias for sync-external");
    fetch_external_step.dependOn(sync_external_step);
}

fn canAccessAbsolute(b: *std.Build, path: []const u8) bool {
    std.Io.Dir.accessAbsolute(b.graph.io, path, .{}) catch return false;
    return true;
}

fn makeDokanInfo(b: *std.Build, root: []const u8, library_name: []const u8) DokanInfo {
    const resolved_root = if (std.fs.path.isAbsolute(root)) root else b.pathResolve(&.{ b.graph.cache.cwd, root });
    return .{
        .root = resolved_root,
        .include_dir = b.fmt("{s}\\include\\dokan", .{resolved_root}),
        .lib_dir = b.fmt("{s}\\lib", .{resolved_root}),
        .library_name = library_name,
    };
}

fn dokanInfoExists(b: *std.Build, info: DokanInfo) bool {
    const header = b.fmt("{s}\\dokan.h", .{info.include_dir});
    const lib = b.fmt("{s}\\{s}.lib", .{ info.lib_dir, info.library_name });
    return canAccessAbsolute(b, header) and canAccessAbsolute(b, lib);
}

fn findDokan(b: *std.Build) ?DokanInfo {
    const explicit_root = b.option([]const u8, "dokan-root", "Path to an installed Dokan Library directory");
    if (explicit_root) |root| {
        const dokan2 = makeDokanInfo(b, root, "dokan2");
        if (dokanInfoExists(b, dokan2)) {
            return dokan2;
        }
        const dokan1 = makeDokanInfo(b, root, "dokan1");
        if (dokanInfoExists(b, dokan1)) {
            return dokan1;
        }
        std.debug.panic("Dokan not found under -Ddokan-root={s}. Expected include\\dokan\\dokan.h and lib\\dokan2.lib or lib\\dokan1.lib", .{root});
    }

    const candidates = [_]DokanCandidate{
        .{ .root = "C:\\Program Files\\Dokan\\Dokan Library-2.0.6", .library_name = "dokan2" },
        .{ .root = "C:\\Program Files\\Dokan\\Dokan Library-2.0.5", .library_name = "dokan2" },
        .{ .root = "C:\\Program Files\\Dokan\\Dokan Library-2.0.4", .library_name = "dokan2" },
        .{ .root = "C:\\Program Files\\Dokan\\Dokan Library-2.0.3", .library_name = "dokan2" },
        .{ .root = "C:\\Program Files\\Dokan\\Dokan Library-2.0.2", .library_name = "dokan2" },
        .{ .root = "C:\\Program Files\\Dokan\\Dokan Library-2.0.1", .library_name = "dokan2" },
        .{ .root = "C:\\Program Files\\Dokan\\Dokan Library-2.0.0", .library_name = "dokan2" },
        .{ .root = "C:\\Program Files\\Dokan\\Dokan Library-1.5.0", .library_name = "dokan1" },
        .{ .root = "C:\\Program Files\\Dokan\\Dokan Library-1.4.1", .library_name = "dokan1" },
        .{ .root = "C:\\Program Files\\Dokan\\Dokan Library-1.4.0", .library_name = "dokan1" },
    };
    for (&candidates) |candidate| {
        const info = makeDokanInfo(b, candidate.root, candidate.library_name);
        if (dokanInfoExists(b, info)) {
            return info;
        }
    }
    return null;
}

fn getDepCSources(_: *std.Build, name: []const u8) []const []const u8 {
    // Comptime lookup of source files per dependency library
    const entries = [_]struct { n: []const u8, f: []const []const u8 }{
        .{ .n = "libcerror", .f = &[_][]const u8{ "libcerror.c", "libcerror_error.c", "libcerror_support.c", "libcerror_system.c" } },
        .{ .n = "libcthreads", .f = &[_][]const u8{ "libcthreads.c", "libcthreads_condition.c", "libcthreads_error.c", "libcthreads_lock.c", "libcthreads_mutex.c", "libcthreads_queue.c", "libcthreads_read_write_lock.c", "libcthreads_repeating_thread.c", "libcthreads_support.c", "libcthreads_thread.c", "libcthreads_thread_attributes.c", "libcthreads_thread_pool.c" } },
        .{ .n = "libcdata", .f = &[_][]const u8{ "libcdata.c", "libcdata_array.c", "libcdata_btree.c", "libcdata_btree_node.c", "libcdata_btree_values_list.c", "libcdata_error.c", "libcdata_list.c", "libcdata_list_element.c", "libcdata_range_list.c", "libcdata_range_list_value.c", "libcdata_support.c", "libcdata_tree_node.c" } },
        .{ .n = "libcdatetime", .f = &[_][]const u8{ "libcdatetime.c", "libcdatetime_elements.c", "libcdatetime_error.c", "libcdatetime_support.c", "libcdatetime_timestamp.c" } },
        .{ .n = "libclocale", .f = &[_][]const u8{ "libclocale.c", "libclocale_codepage.c", "libclocale_locale.c", "libclocale_support.c", "libclocale_wide_string.c" } },
        .{ .n = "libcnotify", .f = &[_][]const u8{ "libcnotify.c", "libcnotify_print.c", "libcnotify_stream.c", "libcnotify_support.c", "libcnotify_verbose.c" } },
        .{ .n = "libcsplit", .f = &[_][]const u8{ "libcsplit.c", "libcsplit_error.c", "libcsplit_narrow_split_string.c", "libcsplit_narrow_string.c", "libcsplit_support.c", "libcsplit_wide_split_string.c", "libcsplit_wide_string.c" } },
        .{ .n = "libuna", .f = &[_][]const u8{ "libuna.c", "libuna_base16_stream.c", "libuna_base32_stream.c", "libuna_base64_stream.c", "libuna_byte_stream.c", "libuna_codepage_iso_8859_10.c", "libuna_codepage_iso_8859_13.c", "libuna_codepage_iso_8859_14.c", "libuna_codepage_iso_8859_15.c", "libuna_codepage_iso_8859_16.c", "libuna_codepage_iso_8859_2.c", "libuna_codepage_iso_8859_3.c", "libuna_codepage_iso_8859_4.c", "libuna_codepage_iso_8859_5.c", "libuna_codepage_iso_8859_6.c", "libuna_codepage_iso_8859_7.c", "libuna_codepage_iso_8859_8.c", "libuna_codepage_iso_8859_9.c", "libuna_codepage_koi8_r.c", "libuna_codepage_koi8_u.c", "libuna_codepage_mac_arabic.c", "libuna_codepage_mac_celtic.c", "libuna_codepage_mac_centraleurroman.c", "libuna_codepage_mac_croatian.c", "libuna_codepage_mac_cyrillic.c", "libuna_codepage_mac_dingbats.c", "libuna_codepage_mac_farsi.c", "libuna_codepage_mac_gaelic.c", "libuna_codepage_mac_greek.c", "libuna_codepage_mac_icelandic.c", "libuna_codepage_mac_inuit.c", "libuna_codepage_mac_roman.c", "libuna_codepage_mac_romanian.c", "libuna_codepage_mac_russian.c", "libuna_codepage_mac_symbol.c", "libuna_codepage_mac_thai.c", "libuna_codepage_mac_turkish.c", "libuna_codepage_mac_ukrainian.c", "libuna_codepage_windows_1250.c", "libuna_codepage_windows_1251.c", "libuna_codepage_windows_1252.c", "libuna_codepage_windows_1253.c", "libuna_codepage_windows_1254.c", "libuna_codepage_windows_1255.c", "libuna_codepage_windows_1256.c", "libuna_codepage_windows_1257.c", "libuna_codepage_windows_1258.c", "libuna_codepage_windows_874.c", "libuna_codepage_windows_932.c", "libuna_codepage_windows_936.c", "libuna_codepage_windows_949.c", "libuna_codepage_windows_950.c", "libuna_error.c", "libuna_scsu.c", "libuna_support.c", "libuna_unicode_character.c", "libuna_url_stream.c", "libuna_utf16_stream.c", "libuna_utf16_string.c", "libuna_utf32_stream.c", "libuna_utf32_string.c", "libuna_utf7_stream.c", "libuna_utf8_stream.c", "libuna_utf8_string.c" } },
        .{ .n = "libcpath", .f = &[_][]const u8{ "libcpath.c", "libcpath_error.c", "libcpath_path.c", "libcpath_support.c", "libcpath_system_string.c" } },
        .{ .n = "libcfile", .f = &[_][]const u8{ "libcfile.c", "libcfile_error.c", "libcfile_file.c", "libcfile_notify.c", "libcfile_support.c", "libcfile_system_string.c", "libcfile_winapi.c" } },
        .{ .n = "libfcache", .f = &[_][]const u8{ "libfcache.c", "libfcache_cache.c", "libfcache_cache_value.c", "libfcache_date_time.c", "libfcache_error.c", "libfcache_support.c" } },
        .{ .n = "libfdatetime", .f = &[_][]const u8{ "libfdatetime.c", "libfdatetime_date_time_values.c", "libfdatetime_error.c", "libfdatetime_fat_date_time.c", "libfdatetime_filetime.c", "libfdatetime_floatingtime.c", "libfdatetime_hfs_time.c", "libfdatetime_nsf_timedate.c", "libfdatetime_posix_time.c", "libfdatetime_support.c", "libfdatetime_systemtime.c" } },
        .{ .n = "libfguid", .f = &[_][]const u8{ "libfguid.c", "libfguid_error.c", "libfguid_identifier.c", "libfguid_support.c" } },
        .{ .n = "libhmac", .f = &[_][]const u8{ "libhmac.c", "libhmac_error.c", "libhmac_md5.c", "libhmac_md5_context.c", "libhmac_sha1.c", "libhmac_sha1_context.c", "libhmac_sha224.c", "libhmac_sha224_context.c", "libhmac_sha256.c", "libhmac_sha256_context.c", "libhmac_sha512.c", "libhmac_sha512_context.c", "libhmac_support.c" } },
        .{ .n = "libcaes", .f = &[_][]const u8{ "libcaes.c", "libcaes_context.c", "libcaes_error.c", "libcaes_support.c", "libcaes_tweaked_context.c" } },
        .{ .n = "libbfio", .f = &[_][]const u8{ "libbfio.c", "libbfio_error.c", "libbfio_file.c", "libbfio_file_io_handle.c", "libbfio_file_pool.c", "libbfio_file_range.c", "libbfio_file_range_io_handle.c", "libbfio_handle.c", "libbfio_memory_range.c", "libbfio_memory_range_io_handle.c", "libbfio_pool.c", "libbfio_support.c", "libbfio_system_string.c" } },
        .{ .n = "libfdata", .f = &[_][]const u8{ "libfdata.c", "libfdata_area.c", "libfdata_cache.c", "libfdata_error.c", "libfdata_list.c", "libfdata_list_element.c", "libfdata_mapped_range.c", "libfdata_notify.c", "libfdata_range.c", "libfdata_range_list.c", "libfdata_segments_array.c", "libfdata_stream.c", "libfdata_support.c", "libfdata_vector.c" } },
        .{ .n = "libfvalue", .f = &[_][]const u8{ "libfvalue.c", "libfvalue_binary_data.c", "libfvalue_data_handle.c", "libfvalue_error.c", "libfvalue_filetime.c", "libfvalue_floating_point.c", "libfvalue_integer.c", "libfvalue_split_utf16_string.c", "libfvalue_split_utf8_string.c", "libfvalue_string.c", "libfvalue_support.c", "libfvalue_table.c", "libfvalue_utf16_string.c", "libfvalue_utf8_string.c", "libfvalue_value.c", "libfvalue_value_entry.c", "libfvalue_value_type.c" } },
        .{ .n = "libodraw", .f = &[_][]const u8{ "libodraw.c", "libodraw_cue_parser.c", "libodraw_cue_scanner.c", "libodraw_data_file.c", "libodraw_data_file_descriptor.c", "libodraw_debug.c", "libodraw_error.c", "libodraw_handle.c", "libodraw_io_handle.c", "libodraw_notify.c", "libodraw_sector_range.c", "libodraw_support.c", "libodraw_track_value.c" } },
        .{ .n = "libsmdev", .f = &[_][]const u8{ "libsmdev.c", "libsmdev_ata.c", "libsmdev_debug.c", "libsmdev_error.c", "libsmdev_handle.c", "libsmdev_notify.c", "libsmdev_optical_disc.c", "libsmdev_scsi.c", "libsmdev_sector_range.c", "libsmdev_string.c", "libsmdev_support.c", "libsmdev_track_value.c", "libsmdev_usb.c" } },
        .{ .n = "libsmraw", .f = &[_][]const u8{ "libsmraw.c", "libsmraw_error.c", "libsmraw_filename.c", "libsmraw_handle.c", "libsmraw_information_file.c", "libsmraw_io_handle.c", "libsmraw_notify.c", "libsmraw_support.c" } },
    };
    inline for (entries) |e| {
        if (std.mem.eql(u8, name, e.n)) return e.f;
    }
    return &.{};
}

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const mode = b.standardOptimizeOption(.{});

    addSyncSteps(b);

    const base_cflags = &[_][]const u8{
        "-D_CRT_SECURE_NO_WARNINGS",
        "-D_CRT_NONSTDC_NO_WARNINGS",
        "-Wno-date-time",
    };

    const platform_defines = &[_][]const u8{
        "HAVE_STDARG_H", "HAVE_STRING_H",  "HAVE_STDLIB_H",
        "HAVE_MALLOC",   "HAVE_REALLOC",   "HAVE_FREE",
        "HAVE_MEMCMP",   "HAVE_MEMCPY",    "HAVE_MEMSET",
        "HAVE_STRLEN",   "HAVE_WINDOWS_H", "HAVE_STDINT_H",
    };

    // ========================================
    // Generate headers from .h.in templates
    // ========================================
    const ch_definitions = b.addConfigHeader(.{
        .style = .{ .autoconf_at = b.path("include/libewf/definitions.h.in") },
        .include_path = "libewf/definitions.h",
    }, .{
        .VERSION = b.fmt("{s}", .{VERSION}),
    });

    const ch_features = b.addConfigHeader(.{
        .style = .{ .autoconf_at = b.path("include/libewf/features.h.in") },
        .include_path = "libewf/features.h",
    }, .{
        .HAVE_WIDE_CHARACTER_TYPE = "1",
        .HAVE_MULTI_THREAD_SUPPORT = "1",
        .HAVE_LIBBFIO = "1",
    });

    const ch_types = b.addConfigHeader(.{
        .style = .{ .autoconf_at = b.path("include/libewf/types.h.in") },
        .include_path = "libewf/types.h",
    }, .{
        .HAVE_SYS_TYPES_H = "1",
        .HAVE_INTTYPES_H = "0",
        .HAVE_STDINT_H = "1",
        .HAVE_SIZE32_T = "1",
        .HAVE_SSIZE32_T = "1",
        .HAVE_SIZE64_T = "1",
        .HAVE_SSIZE64_T = "1",
        .HAVE_OFF64_T = "1",
        .HAVE_WCHAR_H = "1",
    });

    const ch_ewf_defs = b.addConfigHeader(.{
        .style = .{ .autoconf_at = b.path("libewf/libewf_definitions.h.in") },
        .include_path = "libewf_definitions.h",
    }, .{
        .VERSION = b.fmt("{s}", .{VERSION}),
    });

    const ch_common_types = b.addConfigHeader(.{
        .style = .{ .autoconf_at = b.path("common/types.h.in") },
        .include_path = "types.h",
    }, .{
        .PACKAGE = "libewf",
    });

    // libewf.h.in has no @TOKENS@, just copy it
    const wf = b.addWriteFiles();
    _ = wf.addCopyFile(b.path("include/libewf.h.in"), "libewf.h");
    const gen_dir = wf.getDirectory();

    // All config headers and generated headers share the generated dir as include path
    const all_gen_headers = &[_]*std.Build.Step.ConfigHeader{
        ch_definitions, ch_features, ch_types, ch_ewf_defs, ch_common_types,
    };

    // ========================================
    // Build dependency libraries
    // ========================================
    const all_dep_names = comptime blk: {
        var names: [dependency_libs.len][]const u8 = undefined;
        for (&dependency_libs, 0..) |dep, i| {
            names[i] = dep.name;
        }
        break :blk names;
    };

    var mod_map = std.StringHashMap(*std.Build.Module).init(b.allocator);
    var lib_map = std.StringHashMap(*std.Build.Step.Compile).init(b.allocator);

    // Compute HAVE_LOCAL_* defines for all deps (everything built locally)
    var all_local_defines: [dependency_libs.len][]const u8 = undefined;
    for (&dependency_libs, 0..) |dep, i| {
        const dep_upper = upper(b.allocator, dep.name);
        all_local_defines[i] = b.fmt("HAVE_LOCAL_{s}", .{dep_upper});
        b.allocator.free(dep_upper);
    }

    for (&dependency_libs) |dep_info| {
        const mod = b.addModule(dep_info.name, .{
            .target = target,
            .optimize = mode,
            .link_libc = true,
        });
        const lib = b.addLibrary(.{
            .name = dep_info.name,
            .root_module = mod,
            .linkage = .static,
        });

        mod.addIncludePath(gen_dir);
        mod.addIncludePath(b.path("include"));
        mod.addIncludePath(b.path("common"));
        mod.addIncludePath(b.path(dep_info.name));
        for (all_dep_names) |dn| {
            mod.addIncludePath(b.path(dn));
        }
        for (all_gen_headers) |ch| {
            mod.addConfigHeader(ch);
        }

        for (platform_defines) |pd| mod.addCMacro(pd, "1");
        for (all_local_defines) |d| mod.addCMacro(d, "1");
        mod.addCMacro("_CRT_SECURE_NO_WARNINGS", "1");
        mod.addCMacro("_CRT_NONSTDC_NO_WARNINGS", "1");

        for (dep_info.deps) |dep_name| {
            if (lib_map.get(dep_name)) |dep_lib| {
                mod.linkLibrary(dep_lib);
            }
        }

        const c_files = getDepCSources(b, dep_info.name);
        if (c_files.len > 0) {
            mod.addCSourceFiles(.{ .root = b.path(dep_info.name), .files = c_files, .flags = base_cflags });
        } else {
            // Add a dummy Zig source to satisfy the linker (empty archives not allowed)
            const dummy = b.addWriteFile(b.fmt("{s}_dummy.zig", .{dep_info.name}),
                \\pub fn _dummy() void {}
            );
            mod.root_source_file = dummy.getDirectory().path(b, b.fmt("{s}_dummy.zig", .{dep_info.name}));
        }

        mod_map.put(dep_info.name, mod) catch unreachable;
        lib_map.put(dep_info.name, lib) catch unreachable;
    }

    // ========================================
    // Build zlib (DLL)
    // ========================================
    const zlib_mod = b.addModule("zlib", .{
        .target = target,
        .optimize = mode,
        .link_libc = true,
    });
    const zlib_lib = b.addLibrary(.{
        .name = "zlib",
        .root_module = zlib_mod,
        .linkage = .static,
    });
    zlib_mod.addIncludePath(b.path("external/zlib"));
    for (platform_defines) |pd| zlib_mod.addCMacro(pd, "1");
    zlib_mod.addCMacro("_CRT_SECURE_NO_WARNINGS", "1");
    zlib_mod.addCMacro("_CRT_NONSTDC_NO_WARNINGS", "1");
    const zlib_sources = &[_][]const u8{
        "adler32.c", "compress.c", "crc32.c",   "deflate.c",
        "gzclose.c", "gzlib.c",    "gzread.c",  "gzwrite.c",
        "infback.c", "inffast.c",  "inflate.c", "inftrees.c",
        "trees.c",   "uncompr.c",  "zutil.c",
    };
    zlib_mod.addCSourceFiles(.{ .root = b.path("external/zlib"), .files = zlib_sources, .flags = base_cflags });

    // ========================================
    // Build bzip2 (DLL)
    // ========================================
    const bzip2_mod = b.addModule("bzip2", .{
        .target = target,
        .optimize = mode,
        .link_libc = true,
    });
    const bzip2_lib = b.addLibrary(.{
        .name = "bzip2",
        .root_module = bzip2_mod,
        .linkage = .static,
    });
    bzip2_mod.addIncludePath(b.path("external/bzip2"));
    for (platform_defines) |pd| bzip2_mod.addCMacro(pd, "1");
    bzip2_mod.addCMacro("_CRT_SECURE_NO_WARNINGS", "1");
    bzip2_mod.addCMacro("_CRT_NONSTDC_NO_WARNINGS", "1");
    const bzip2_sources = &[_][]const u8{
        "blocksort.c",  "bzlib.c",   "compress.c",  "crctable.c",
        "decompress.c", "huffman.c", "randtable.c",
    };
    bzip2_mod.addCSourceFiles(.{ .root = b.path("external/bzip2"), .files = bzip2_sources, .flags = base_cflags });

    const zlib_feature_defines = &[_][]const u8{
        "HAVE_ZLIB",            "HAVE_ZLIB_ADLER32",
        "HAVE_ZLIB_COMPRESS2",  "HAVE_ZLIB_COMPRESSBOUND",
        "HAVE_ZLIB_UNCOMPRESS",
    };
    const bzip2_feature_defines = &[_][]const u8{
        "HAVE_BZLIB",
    };

    // ========================================
    // Build libewf (DLL)
    // ========================================
    const libewf_mod = b.addModule("libewf", .{
        .target = target,
        .optimize = mode,
        .link_libc = true,
    });

    const libewf = b.addLibrary(.{
        .name = "libewf",
        .root_module = libewf_mod,
        .linkage = .dynamic,
    });

    libewf_mod.addIncludePath(gen_dir);
    libewf_mod.addIncludePath(b.path("include"));
    libewf_mod.addIncludePath(b.path("common"));
    libewf_mod.addIncludePath(b.path("libewf"));
    libewf_mod.addIncludePath(b.path("external/zlib"));
    libewf_mod.addIncludePath(b.path("external/bzip2"));
    for (all_dep_names) |dn| {
        libewf_mod.addIncludePath(b.path(dn));
    }
    for (all_gen_headers) |ch| {
        libewf_mod.addConfigHeader(ch);
    }

    for (platform_defines) |pd| libewf_mod.addCMacro(pd, "1");
    for (all_local_defines) |d| libewf_mod.addCMacro(d, "1");
    for (zlib_feature_defines) |d| libewf_mod.addCMacro(d, "1");
    for (bzip2_feature_defines) |d| libewf_mod.addCMacro(d, "1");
    libewf_mod.addCMacro("HAVE_WRITE_SUPPORT", "1");
    libewf_mod.addCMacro("HAVE_MULTI_THREAD_SUPPORT", "1");
    libewf_mod.addCMacro("HAVE_WIDE_CHARACTER_TYPE", "1");
    libewf_mod.addCMacro("LIBEWF_DLL_EXPORT", "1");
    libewf_mod.addCMacro("_CRT_SECURE_NO_WARNINGS", "1");
    libewf_mod.addCMacro("_CRT_NONSTDC_NO_WARNINGS", "1");

    for (all_dep_names) |dn| {
        if (lib_map.get(dn)) |dep_lib| {
            libewf_mod.linkLibrary(dep_lib);
        }
    }
    libewf_mod.linkLibrary(zlib_lib);
    libewf_mod.linkLibrary(bzip2_lib);

    const libewf_sources = &[_][]const u8{
        "libewf.c",                            "libewf_access_control_entry.c",   "libewf_analytical_data.c",
        "libewf_attribute.c",                  "libewf_bit_stream.c",             "libewf_buffer_data_handle.c",
        "libewf_case_data.c",                  "libewf_case_data_section.c",      "libewf_checksum.c",
        "libewf_chunk_data.c",                 "libewf_chunk_descriptor.c",       "libewf_chunk_group.c",
        "libewf_chunk_table.c",                "libewf_compression.c",            "libewf_data_chunk.c",
        "libewf_data_stream.c",                "libewf_date_time.c",              "libewf_date_time_values.c",
        "libewf_debug.c",                      "libewf_deflate.c",                "libewf_device_information.c",
        "libewf_device_information_section.c", "libewf_digest_section.c",         "libewf_error.c",
        "libewf_error2_section.c",             "libewf_filename.c",               "libewf_file_entry.c",
        "libewf_handle.c",                     "libewf_hash_sections.c",          "libewf_hash_values.c",
        "libewf_header_sections.c",            "libewf_header_values.c",          "libewf_huffman_tree.c",
        "libewf_io_handle.c",                  "libewf_lef_extended_attribute.c", "libewf_lef_file_entry.c",
        "libewf_lef_permission.c",             "libewf_lef_source.c",             "libewf_lef_subject.c",
        "libewf_line_reader.c",                "libewf_ltree_section.c",          "libewf_md5_hash_section.c",
        "libewf_media_values.c",               "libewf_notify.c",                 "libewf_permission_group.c",
        "libewf_read_io_handle.c",             "libewf_restart_data.c",           "libewf_section.c",
        "libewf_section_data_handle.c",        "libewf_section_descriptor.c",     "libewf_sector_range.c",
        "libewf_sector_range_list.c",          "libewf_segment_file.c",           "libewf_segment_table.c",
        "libewf_serialized_string.c",          "libewf_session_section.c",        "libewf_sha1_hash_section.c",
        "libewf_single_files.c",               "libewf_single_file_tree.c",       "libewf_source.c",
        "libewf_support.c",                    "libewf_table_section.c",          "libewf_value_reader.c",
        "libewf_value_table.c",                "libewf_volume_section.c",         "libewf_write_io_handle.c",
    };

    libewf_mod.addCSourceFiles(.{ .root = b.path("libewf"), .files = libewf_sources, .flags = base_cflags });
    b.installArtifact(libewf);

    // ========================================
    // Build tools
    // ========================================
    const tool_common_sources = &[_][]const u8{
        "byte_size_string.c",       "digest_hash.c",     "ewfinput.c",
        "ewftools_getopt.c",        "ewftools_output.c", "ewftools_signal.c",
        "ewftools_system_string.c", "guid.c",            "platform.c",
    };

    const tool_defs = &[_]struct {
        name: []const u8,
        extra_srcs: []const []const u8,
        extra_deps: []const []const u8,
    }{
        .{
            .name = "ewfacquire",
            .extra_srcs = &[_][]const u8{ "device_handle.c", "imaging_handle.c", "log_handle.c", "process_status.c", "storage_media_buffer.c", "storage_media_buffer_queue.c", "ewfacquire.c" },
            .extra_deps = &[_][]const u8{ "libbfio", "libcdata", "libcfile", "libcpath", "libcsplit", "libcdatetime", "libfdatetime", "libfdata", "libfguid", "libfvalue", "libodraw", "libsmdev", "libsmraw" },
        },
        .{
            .name = "ewfacquirestream",
            .extra_srcs = &[_][]const u8{ "imaging_handle.c", "log_handle.c", "process_status.c", "storage_media_buffer.c", "storage_media_buffer_queue.c", "ewfacquirestream.c" },
            .extra_deps = &[_][]const u8{ "libcfile", "libuna", "libcsplit", "libcdata", "libcdatetime", "libodraw", "libsmdev", "libsmraw" },
        },
        .{
            .name = "ewfdebug",
            .extra_srcs = &[_][]const u8{ "ewftools_glob.c", "ewfdebug.c" },
            .extra_deps = &[_][]const u8{ "libuna", "libfvalue", "libodraw", "libsmdev", "libsmraw" },
        },
        .{
            .name = "ewfexport",
            .extra_srcs = &[_][]const u8{ "ewftools_glob.c", "export_handle.c", "log_handle.c", "process_status.c", "storage_media_buffer.c", "storage_media_buffer_queue.c", "ewfexport.c" },
            .extra_deps = &[_][]const u8{ "libbfio", "libcdata", "libcfile", "libcpath", "libcsplit", "libcdatetime", "libfdatetime", "libfdata", "libfguid", "libfvalue", "libodraw", "libsmdev", "libsmraw" },
        },
        .{
            .name = "ewfinfo",
            .extra_srcs = &[_][]const u8{ "ewftools_glob.c", "bodyfile.c", "info_handle.c", "path_string.c", "ewfinfo.c" },
            .extra_deps = &[_][]const u8{ "libcsplit", "libfdatetime", "libuna", "libodraw", "libsmdev", "libsmraw" },
        },
        .{
            .name = "ewfmount",
            .extra_srcs = &[_][]const u8{ "ewftools_glob.c", "mount_dokan.c", "mount_file_entry.c", "mount_file_system.c", "mount_fuse.c", "mount_handle.c", "mount_path_string.c", "ewfmount.c" },
            .extra_deps = &[_][]const u8{ "libcpath", "libuna", "libcsplit", "libcthreads", "libodraw", "libsmdev", "libsmraw" },
        },
        .{
            .name = "ewfrecover",
            .extra_srcs = &[_][]const u8{ "ewftools_glob.c", "export_handle.c", "log_handle.c", "process_status.c", "storage_media_buffer.c", "storage_media_buffer_queue.c", "ewfrecover.c" },
            .extra_deps = &[_][]const u8{ "libbfio", "libcdata", "libcfile", "libcpath", "libcsplit", "libcdatetime", "libfdatetime", "libfdata", "libfguid", "libfvalue", "libodraw", "libsmdev", "libsmraw" },
        },
        .{
            .name = "ewfverify",
            .extra_srcs = &[_][]const u8{ "ewftools_glob.c", "log_handle.c", "process_status.c", "storage_media_buffer.c", "storage_media_buffer_queue.c", "verification_handle.c", "ewfverify.c" },
            .extra_deps = &[_][]const u8{ "libcpath", "libuna", "libcsplit", "libcdata", "libcdatetime", "libfdatetime", "libfdata", "libbfio", "libfvalue", "libfguid", "libodraw", "libsmdev", "libsmraw", "libhmac" },
        },
    };

    for (tool_defs) |def| {
        const exe_mod = b.addModule(def.name, .{
            .target = target,
            .optimize = mode,
            .link_libc = true,
        });

        const exe = b.addExecutable(.{
            .name = def.name,
            .root_module = exe_mod,
        });

        exe_mod.linkSystemLibrary("rpcrt4", .{});
        exe_mod.addIncludePath(gen_dir);
        exe_mod.addIncludePath(b.path("include"));
        exe_mod.addIncludePath(b.path("common"));
        exe_mod.addIncludePath(b.path("ewftools"));
        exe_mod.addIncludePath(b.path("libewf"));
        exe_mod.addIncludePath(b.path("external/zlib"));
        exe_mod.addIncludePath(b.path("external/bzip2"));
        for (all_dep_names) |dn| {
            exe_mod.addIncludePath(b.path(dn));
        }
        for (all_gen_headers) |ch| {
            exe_mod.addConfigHeader(ch);
        }

        for (platform_defines) |pd| exe_mod.addCMacro(pd, "1");
        for (all_local_defines) |d| exe_mod.addCMacro(d, "1");
        for (zlib_feature_defines) |d| exe_mod.addCMacro(d, "1");
        for (bzip2_feature_defines) |d| exe_mod.addCMacro(d, "1");
        exe_mod.addCMacro("LIBEWF_DLL_IMPORT", "1");
        exe_mod.addCMacro("_CRT_SECURE_NO_WARNINGS", "1");
        exe_mod.addCMacro("_CRT_NONSTDC_NO_WARNINGS", "1");

        exe_mod.linkLibrary(libewf);

        const common_tool_deps = [_][]const u8{ "libhmac", "libuna", "libcnotify", "libclocale", "libcerror" };
        for (common_tool_deps) |dn| {
            if (lib_map.get(dn)) |dep_lib| {
                exe_mod.linkLibrary(dep_lib);
            }
        }
        for (def.extra_deps) |dn| {
            if (lib_map.get(dn)) |dep_lib| {
                exe_mod.linkLibrary(dep_lib);
            }
        }

        if (std.mem.eql(u8, def.name, "ewfmount")) {
            if (target.result.os.tag == .windows and target.result.abi == .gnu) {
                exe.subsystem = .console;
                exe.mingw_unicode_entry_point = true;
            }
            if (findDokan(b)) |dokan| {
                exe_mod.addIncludePath(.{ .cwd_relative = dokan.include_dir });
                exe_mod.addCMacro("HAVE_LIBDOKAN", "1");
                exe_mod.addCMacro("UNICODE", "1");
                exe_mod.addCMacro("_UNICODE", "1");
                exe_mod.addLibraryPath(.{ .cwd_relative = dokan.lib_dir });
                exe_mod.linkSystemLibrary(dokan.library_name, .{});
            } else {
                std.debug.print("warning: Dokan SDK not found; ewfmount will build without Dokan support. Install Dokan or pass -Ddokan-root=PATH. Dokan is a system dependency and is not synchronized by zig build sync.\n", .{});
            }
        }

        var all_srcs = std.ArrayList([]const u8).empty;
        all_srcs.appendSlice(b.allocator, tool_common_sources) catch @panic("OOM");
        all_srcs.appendSlice(b.allocator, def.extra_srcs) catch @panic("OOM");

        exe_mod.addCSourceFiles(.{ .root = b.path("ewftools"), .files = all_srcs.items, .flags = base_cflags });
        b.installArtifact(exe);
    }
}
