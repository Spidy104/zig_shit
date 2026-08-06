const std = @import("std");
const testing = std.testing;
const Io = std.Io;
const Complex = @import("fft.zig").Complex;

pub fn write(io: Io, dir: Io.Dir, path: []const u8, spectrum: []const Complex, sample_rate: f64) !void {
    const file = try dir.createFile(io, path, .{});
    defer file.close(io);

    var buf: [4096]u8 = undefined;
    var file_writer = file.writer(io, &buf);
    const w = &file_writer.interface;

    try w.writeAll("frequency_hz,magnitude,phase\n");

    const n = spectrum.len;
    const half = n / 2;
    const n_f: f64 = @floatFromInt(n);
    const amplitude_scale = 2.0 / n_f;
    for (spectrum[0..half], 0..) |c, k| {
        const freq = @as(f64, @floatFromInt(k)) * sample_rate / n_f;
        try w.print("{d},{d},{d}\n", .{ freq, c.magnitude() * amplitude_scale, std.math.atan2(c.im, c.re) });
    }

    try w.flush();
}

test "write emits a header and one row per positive-frequency bin" {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();

    const spectrum = [_]Complex{
        Complex.init(1, 0),
        Complex.init(0, 1),
        Complex.init(-1, 0),
        Complex.init(0, -1),
    };
    try write(testing.io, tmp.dir, "spectrum.csv", &spectrum, 8.0);

    const file = try tmp.dir.openFile(testing.io, "spectrum.csv", .{});
    defer file.close(testing.io);

    var read_buf: [512]u8 = undefined;
    var file_reader = file.reader(testing.io, &read_buf);
    const r = &file_reader.interface;

    var contents_buf: [512]u8 = undefined;
    const n = try r.readSliceShort(&contents_buf);
    const contents = contents_buf[0..n];

    try testing.expect(std.mem.startsWith(u8, contents, "frequency_hz,magnitude,phase\n"));

    var line_count: usize = 0;
    var it = std.mem.splitScalar(u8, contents, '\n');
    while (it.next()) |line| {
        if (line.len > 0) line_count += 1;
    }

    try testing.expectEqual(@as(usize, 1 + spectrum.len / 2), line_count);
}
