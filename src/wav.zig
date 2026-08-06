const std = @import("std");
const testing = std.testing;
const Io = std.Io;

pub fn write(io: Io, dir: Io.Dir, path: []const u8, samples: []const f64, sample_rate: u32) !void {
    const file = try dir.createFile(io, path, .{});
    defer file.close(io);

    var buf: [4096]u8 = undefined;
    var file_writer = file.writer(io, &buf);
    const w = &file_writer.interface;

    const num_channels: u16 = 1;
    const bits_per_sample: u16 = 16;
    const byte_rate: u32 = sample_rate * num_channels * bits_per_sample / 8;
    const block_align: u16 = num_channels * bits_per_sample / 8;
    const data_size: u32 = @intCast(samples.len * bits_per_sample / 8);
    const riff_size: u32 = 36 + data_size;

    try w.writeAll("RIFF");
    try w.writeInt(u32, riff_size, .little);
    try w.writeAll("WAVE");

    try w.writeAll("fmt ");
    try w.writeInt(u32, 16, .little);
    try w.writeInt(u16, 1, .little);
    try w.writeInt(u16, num_channels, .little);
    try w.writeInt(u32, sample_rate, .little);
    try w.writeInt(u32, byte_rate, .little);
    try w.writeInt(u16, block_align, .little);
    try w.writeInt(u16, bits_per_sample, .little);

    try w.writeAll("data");
    try w.writeInt(u32, data_size, .little);
    for (samples) |s| {
        const clamped = std.math.clamp(s, -1.0, 1.0);
        const int_sample: i16 = @intFromFloat(clamped * 32767.0);
        try w.writeInt(i16, int_sample, .little);
    }

    try w.flush();
}

test "write produces a correctly sized WAV file with a valid header" {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();

    const samples = [_]f64{ 0.0, 0.5, -0.5, 1.0, -1.0 };
    try write(testing.io, tmp.dir, "test.wav", &samples, 44100);

    const file = try tmp.dir.openFile(testing.io, "test.wav", .{});
    defer file.close(testing.io);

    var read_buf: [64]u8 = undefined;
    var file_reader = file.reader(testing.io, &read_buf);
    const r = &file_reader.interface;

    var header: [44]u8 = undefined;
    try r.readSliceAll(&header);

    try testing.expectEqualSlices(u8, "RIFF", header[0..4]);
    try testing.expectEqualSlices(u8, "WAVE", header[8..12]);
    try testing.expectEqualSlices(u8, "fmt ", header[12..16]);
    try testing.expectEqualSlices(u8, "data", header[36..40]);

    const data_size = std.mem.readInt(u32, header[40..44], .little);
    try testing.expectEqual(@as(u32, samples.len * 2), data_size);

    const stat = try tmp.dir.statFile(testing.io, "test.wav", .{});
    try testing.expectEqual(@as(u64, 44 + samples.len * 2), stat.size);
}
