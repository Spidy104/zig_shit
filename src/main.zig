const std = @import("std");
const Io = std.Io;

const fft = @import("fft.zig");
const signal = @import("signal.zig");
const wav = @import("wav.zig");
const csv = @import("csv.zig");
const svg = @import("svg.zig");

const Complex = fft.Complex;

const sample_rate_hz: f64 = 44100.0;
const duration_secs: f64 = 1.0;
const tones = [_]signal.Tone{
    .{ .freq_hz = 440.0, .amplitude = 0.5 },
    .{ .freq_hz = 880.0, .amplitude = 0.3 },
};

pub fn main(init: std.process.Init) !void {
    const allocator = std.heap.smp_allocator;
    const io = init.io;
    const cwd = Io.Dir.cwd();

    const requested_samples: usize = @intFromFloat(sample_rate_hz * duration_secs);
    const sample_count = try std.math.ceilPowerOfTwo(usize, requested_samples);

    const samples = try signal.generate(allocator, &tones, sample_rate_hz, sample_count);
    defer allocator.free(samples);
    try wav.write(io, cwd, "output.wav", samples, @intFromFloat(sample_rate_hz));

    const spectrum = try allocator.alloc(Complex, sample_count);
    defer allocator.free(spectrum);
    for (spectrum, samples) |*c, s| c.* = Complex.init(s, 0);
    try fft.fft(allocator, spectrum);

    try csv.write(io, cwd, "spectrum.csv", spectrum, sample_rate_hz);
    try svg.write(io, cwd, "spectrum.svg", spectrum, sample_rate_hz);

    var stdout_buf: [1024]u8 = undefined;
    var stdout_writer: Io.File.Writer = .init(.stdout(), io, &stdout_buf);
    const stdout = &stdout_writer.interface;
    try stdout.print(
        "wrote output.wav, spectrum.csv, spectrum.svg ({d} samples at {d} Hz)\n",
        .{ sample_count, sample_rate_hz },
    );
    try stdout.flush();
}

test {
    _ = @import("fft.zig");
    _ = @import("signal.zig");
    _ = @import("wav.zig");
    _ = @import("csv.zig");
    _ = @import("svg.zig");
}
