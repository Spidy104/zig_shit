const std = @import("std");
const testing = std.testing;

pub const Tone = struct {
    freq_hz: f64,
    amplitude: f64 = 1.0,
};

pub fn generate(
    allocator: std.mem.Allocator,
    tones: []const Tone,
    sample_rate: f64,
    sample_count: usize,
) ![]f64 {
    const samples = try allocator.alloc(f64, sample_count);
    for (samples, 0..) |*s, i| {
        const t = @as(f64, @floatFromInt(i)) / sample_rate;
        var sum: f64 = 0;
        for (tones) |tone| {
            sum += tone.amplitude * @sin(2.0 * std.math.pi * tone.freq_hz * t);
        }
        s.* = sum;
    }
    return samples;
}

test "generate returns the requested number of samples" {
    const allocator = testing.allocator;
    const tones = [_]Tone{.{ .freq_hz = 440.0, .amplitude = 1.0 }};
    const samples = try generate(allocator, &tones, 44100.0, 128);
    defer allocator.free(samples);
    try testing.expectEqual(@as(usize, 128), samples.len);
}

test "single tone peak amplitude matches the tone amplitude" {
    const allocator = testing.allocator;
    const tones = [_]Tone{.{ .freq_hz = 1000.0, .amplitude = 0.7 }};
    const samples = try generate(allocator, &tones, 44100.0, 4096);
    defer allocator.free(samples);

    var peak: f64 = 0;
    for (samples) |s| peak = @max(peak, @abs(s));
    try testing.expectApproxEqAbs(@as(f64, 0.7), peak, 0.01);
}
