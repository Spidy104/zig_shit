const std = @import("std");
const testing = std.testing;
const Io = std.Io;
const Complex = @import("fft.zig").Complex;

const plot_width: f64 = 800;
const plot_height: f64 = 300;
const margin_left: f64 = 70;
const margin_right: f64 = 20;
const margin_top: f64 = 20;
const margin_bottom: f64 = 50;
const svg_width: f64 = margin_left + plot_width + margin_right;
const svg_height: f64 = margin_top + plot_height + margin_bottom;

const num_x_ticks = 6;
const num_y_ticks = 5;

pub fn write(io: Io, dir: Io.Dir, path: []const u8, spectrum: []const Complex, sample_rate: f64) !void {
    const file = try dir.createFile(io, path, .{});
    defer file.close(io);

    var buf: [16384]u8 = undefined;
    var file_writer = file.writer(io, &buf);
    const w = &file_writer.interface;

    const n = spectrum.len;
    const half = n / 2;
    const nyquist = sample_rate / 2.0;
    const amplitude_scale = 2.0 / @as(f64, @floatFromInt(n));

    var max_mag: f64 = 0;
    for (spectrum[0..half]) |c| max_mag = @max(max_mag, c.magnitude());
    if (max_mag == 0) max_mag = 1;

    try w.print(
        "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 {d} {d}\" font-family=\"sans-serif\">\n",
        .{ svg_width, svg_height },
    );
    try w.print("<rect width=\"{d}\" height=\"{d}\" fill=\"white\"/>\n", .{ svg_width, svg_height });

    var yt: usize = 0;
    while (yt <= num_y_ticks) : (yt += 1) {
        const frac = @as(f64, @floatFromInt(yt)) / num_y_ticks;
        const mag_value = frac * max_mag * amplitude_scale;
        const y = margin_top + plot_height - frac * plot_height;
        try w.print(
            "<line x1=\"{d}\" y1=\"{d}\" x2=\"{d}\" y2=\"{d}\" stroke=\"#ddd\" stroke-width=\"1\"/>\n",
            .{ margin_left, y, margin_left + plot_width, y },
        );
        try w.print(
            "<text x=\"{d}\" y=\"{d}\" font-size=\"11\" text-anchor=\"end\" dominant-baseline=\"middle\">{d:.1}</text>\n",
            .{ margin_left - 6, y, mag_value },
        );
    }

    var xt: usize = 0;
    while (xt <= num_x_ticks) : (xt += 1) {
        const frac = @as(f64, @floatFromInt(xt)) / num_x_ticks;
        const freq_value = frac * nyquist;
        const x = margin_left + frac * plot_width;
        try w.print(
            "<text x=\"{d}\" y=\"{d}\" font-size=\"11\" text-anchor=\"middle\">{d:.0}</text>\n",
            .{ x, margin_top + plot_height + 16, freq_value },
        );
    }

    try w.print(
        "<line x1=\"{d}\" y1=\"{d}\" x2=\"{d}\" y2=\"{d}\" stroke=\"black\" stroke-width=\"1.5\"/>\n",
        .{ margin_left, margin_top, margin_left, margin_top + plot_height },
    );
    try w.print(
        "<line x1=\"{d}\" y1=\"{d}\" x2=\"{d}\" y2=\"{d}\" stroke=\"black\" stroke-width=\"1.5\"/>\n",
        .{ margin_left, margin_top + plot_height, margin_left + plot_width, margin_top + plot_height },
    );

    try w.print(
        "<text x=\"{d}\" y=\"{d}\" font-size=\"12\" text-anchor=\"middle\">Frequency (Hz)</text>\n",
        .{ margin_left + plot_width / 2, svg_height - 8 },
    );
    try w.print(
        "<text x=\"{d}\" y=\"14\" font-size=\"12\" text-anchor=\"middle\" " ++
            "transform=\"rotate(-90 14 {d})\">Magnitude</text>\n",
        .{ margin_top + plot_height / 2, margin_top + plot_height / 2 },
    );

    try w.writeAll("<polyline fill=\"none\" stroke=\"blue\" stroke-width=\"1\" points=\"");
    for (spectrum[0..half], 0..) |c, k| {
        const x = margin_left + (@as(f64, @floatFromInt(k)) / @as(f64, @floatFromInt(half - 1))) * plot_width;
        const mag_norm = c.magnitude() / max_mag;
        const y = margin_top + plot_height - mag_norm * plot_height;
        try w.print("{d},{d} ", .{ x, y });
    }
    try w.writeAll("\"/>\n</svg>\n");

    try w.flush();
}

test "write produces a well-formed SVG document with axes" {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();

    const spectrum = [_]Complex{
        Complex.init(1, 0),
        Complex.init(0, 3),
        Complex.init(-1, 0),
        Complex.init(0, -1),
    };
    try write(testing.io, tmp.dir, "spectrum.svg", &spectrum, 8.0);

    const file = try tmp.dir.openFile(testing.io, "spectrum.svg", .{});
    defer file.close(testing.io);

    var read_buf: [4096]u8 = undefined;
    var file_reader = file.reader(testing.io, &read_buf);
    const r = &file_reader.interface;

    var contents_buf: [4096]u8 = undefined;
    const n = try r.readSliceShort(&contents_buf);
    const contents = contents_buf[0..n];

    try testing.expect(std.mem.startsWith(u8, contents, "<svg "));
    try testing.expect(std.mem.indexOf(u8, contents, "<polyline") != null);
    try testing.expect(std.mem.indexOf(u8, contents, "Frequency (Hz)") != null);
    try testing.expect(std.mem.indexOf(u8, contents, "Magnitude") != null);
    try testing.expect(std.mem.count(u8, contents, "<line ") >= num_x_ticks);
    try testing.expect(std.mem.endsWith(u8, contents, "</svg>\n"));
}
